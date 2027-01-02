#!/bin/zsh
# Builds a release version of Bosun and installs it into ~/Applications.
#   scripts/install.sh
set -euo pipefail

repo="${0:A:h:h}"
build_dir="$repo/build.noindex"
app_source="$build_dir/Build/Products/Release/Bosun.app"
app_target="$HOME/Applications/Bosun.app"

mkdir -p "$build_dir"
# Xcode keeps files of older builds in the bundle, even when they are no longer part of the project.
rm -rf "$app_source"
echo "→ Building Bosun (release) …"
if ! xcodebuild \
    -project "$repo/Bosun/Bosun.xcodeproj" \
    -scheme Bosun \
    -configuration Release \
    -destination 'platform=macOS' \
    -derivedDataPath "$build_dir" \
    -allowProvisioningUpdates \
    build > "$build_dir/install.log" 2>&1; then
  echo "✗ Build failed. Details: $build_dir/install.log" >&2
  grep -E "error:" "$build_dir/install.log" | head -20 >&2 || true
  exit 1
fi

echo "→ Quitting the running Bosun …"
pkill -x Bosun 2>/dev/null || true
sleep 0.5

echo "→ Installing to $app_target …"
mkdir -p "$HOME/Applications"
rm -rf "$app_target"
ditto "$app_source" "$app_target"

# The Dock and Spotlight remember icons. Register again so that a changed icon shows up right away.
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
touch "$app_target"
"$lsregister" -f "$app_target" 2>/dev/null || true
mdimport "$app_target" 2>/dev/null || true

echo "→ Starting Bosun …"
open "$app_target"
version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$app_target/Contents/Info.plist" 2>/dev/null || echo "?")
build=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$app_target/Contents/Info.plist" 2>/dev/null || echo "?")
echo "✓ Done. Bosun $version ($build) is in ~/Applications."
