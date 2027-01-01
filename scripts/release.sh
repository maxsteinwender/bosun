#!/bin/zsh
# Builds the download: a universal, stripped Bosun.app inside a disk image, and the feed for updates in the app.
#   scripts/release.sh   →  build.noindex/release/Bosun-<version>.dmg and appcast.xml
#
# Both files belong to the GitHub release v<version>. Installed copies read the appcast.xml of the latest release.
# The feed and the disk image are signed with Sparkle's private key. It comes from the environment variable
# SPARKLE_PRIVATE_KEY, otherwise from the keychain (account "bosun"). The public key is in Bosun/Config/Info.plist.
#
# With a "Developer ID Application" certificate the app is signed with it, and notarized if the keychain
# profile "bosun-notary" exists (xcrun notarytool store-credentials bosun-notary).
# Without one it is signed ad hoc: users then have to allow the first launch in System Settings.
#
# The installer window is laid out by dmgbuild, which runs through uv (brew install uv).
# Its background is scripts/dmg/background.png, 1320 × 800 pixels.
set -euo pipefail

repo="${0:A:h:h}"
out="$repo/build.noindex/release"
archive="$out/Bosun.xcarchive"
stage="$out/stage"

command -v uvx > /dev/null || { echo "✗ uv is missing. Install it with: brew install uv" >&2; exit 1; }

plist="$repo/Bosun/Config/Info.plist"
[[ -n "$(/usr/libexec/PlistBuddy -c "Print :SUPublicEDKey" "$plist")" ]] \
  || { echo "✗ SUPublicEDKey in $plist is empty. Updates would not work." >&2; exit 1; }

rm -rf "$out"
mkdir -p "$stage"

identity=$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: .*\)"/\1/p' | head -1)
echo "→ Building Bosun (universal) …"
if ! xcodebuild archive \
    -project "$repo/Bosun/Bosun.xcodeproj" \
    -scheme Bosun \
    -configuration Release \
    -destination 'generic/platform=macOS' \
    -archivePath "$archive" \
    -derivedDataPath "$out/derived" \
    CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= \
    CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
    > "$out/build.log" 2>&1; then
  echo "✗ Build failed. Details: $out/build.log" >&2
  grep -E "error:" "$out/build.log" | head -20 >&2 || true
  exit 1
fi

app="$stage/Bosun.app"
ditto "$archive/Products/Applications/Bosun.app" "$app"
version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$app/Contents/Info.plist")
dmg="$out/Bosun-$version.dmg"

# Without a team ID the hardened runtime would refuse to load Sparkle, so it is only on with a Developer ID.
if [[ -n "$identity" ]]; then
  echo "→ Signing with $identity …"
  sign=(codesign --force --options runtime --timestamp --sign "$identity")
else
  echo "→ No Developer ID certificate found, signing ad hoc …"
  sign=(codesign --force --sign -)
fi
# From the inside out. The XPC services are only for sandboxed apps.
sparkle="$app/Contents/Frameworks/Sparkle.framework"
rm -rf "$sparkle/XPCServices" "$sparkle/Versions/B/XPCServices"
"${sign[@]}" "$sparkle/Versions/B/Autoupdate"
"${sign[@]}" "$sparkle/Versions/B/Updater.app"
"${sign[@]}" "$sparkle"
"${sign[@]}" "$app"
codesign --verify --deep --strict "$app"

echo "→ Creating the disk image …"
# One file with both resolutions, so that the background is sharp on every display.
sips --resampleWidth 660 "$repo/scripts/dmg/background.png" --out "$out/background.png" > /dev/null
sips -s dpiWidth 144 -s dpiHeight 144 "$repo/scripts/dmg/background.png" --out "$out/background@2x.png" > /dev/null
sips -s dpiWidth 72 -s dpiHeight 72 "$out/background.png" > /dev/null
tiffutil -cathidpicheck "$out/background.png" "$out/background@2x.png" -out "$out/background.tiff" 2> /dev/null
uvx --quiet --from dmgbuild==2.0.0 dmgbuild -s "$repo/scripts/dmg/settings.py" \
  -D app="$app" -D background="$out/background.tiff" "Bosun" "$dmg" > "$out/dmg.log"

# The signature has to survive the packing, so check the app inside the image.
mount=$(mktemp -d)
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$mount" "$dmg"
signed=0
codesign --verify --deep --strict "$mount/Bosun.app" || signed=$?
hdiutil detach -quiet "$mount"
(( signed == 0 )) || { echo "✗ The app inside the disk image has a broken signature." >&2; exit 1; }

if [[ -n "$identity" ]]; then
  codesign --force --timestamp --sign "$identity" "$dmg"
  if xcrun notarytool history --keychain-profile bosun-notary > /dev/null 2>&1; then
    echo "→ Notarizing …"
    xcrun notarytool submit "$dmg" --keychain-profile bosun-notary --wait
    xcrun stapler staple "$dmg"
  else
    echo "  Not notarized: keychain profile \"bosun-notary\" is missing."
  fi
fi

echo "→ Writing the update feed …"
feed="$out/feed"
mkdir "$feed"
cp "$dmg" "$feed/"
# What is new: the section of this version from the changelog.
changelog="$repo/docs/CHANGELOG.public.md"
[[ -f "$changelog" ]] || changelog="$repo/CHANGELOG.md"
awk -v version="$version" '/^## /{on = ($2 == version); next} on' "$changelog" > "$feed/Bosun-$version.md"
grep -q '[^[:space:]]' "$feed/Bosun-$version.md" || { echo "✗ $changelog has no section for $version." >&2; exit 1; }

feed_options=(--embed-release-notes --maximum-deltas 0
  --link "https://github.com/maxsteinwender/bosun"
  --download-url-prefix "https://github.com/maxsteinwender/bosun/releases/download/v$version/")
generate="$out/derived/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_appcast"
if [[ -n "${SPARKLE_PRIVATE_KEY:-}" ]]; then
  print -r -- "$SPARKLE_PRIVATE_KEY" | "$generate" --ed-key-file - "${feed_options[@]}" "$feed" > "$out/appcast.log" 2>&1
else
  "$generate" --account bosun "${feed_options[@]}" "$feed" > "$out/appcast.log" 2>&1
fi || { echo "✗ The feed could not be written. Details: $out/appcast.log" >&2; exit 1; }
grep -q 'sparkle:edSignature=' "$feed/appcast.xml" \
  || { echo "✗ The update is not signed. Does the private key match SUPublicEDKey? Details: $out/appcast.log" >&2; exit 1; }
mv "$feed/appcast.xml" "$out/appcast.xml"

echo "✓ $dmg"
echo "✓ $out/appcast.xml"
echo "  $(lipo -archs "$app/Contents/MacOS/Bosun"), app $(du -sh "$app" | cut -f1 | tr -d ' '), download $(du -h "$dmg" | cut -f1 | tr -d ' ')"
echo "  SHA-256 $(shasum -a 256 "$dmg" | cut -d' ' -f1)"
