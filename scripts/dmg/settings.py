# Layout of the installer window, read by dmgbuild (see scripts/release.sh).
# Positions are the centers of the icons, in points. The background is drawn for exactly this size.
import os

app = defines["app"]  # noqa: F821 (provided by dmgbuild)
background = defines["background"]  # noqa: F821

format = "ULFO"
filesystem = "APFS"
files = [app]
symlinks = {"Applications": "/Applications"}
icon = os.path.join(app, "Contents/Resources/AppIcon.icns")

default_view = "icon-view"
show_toolbar = False
show_status_bar = False
show_pathbar = False
show_sidebar = False
show_tab_view = False
window_rect = ((240, 240), (660, 432))  # 400 for the background, 32 for the title bar
icon_size = 128
text_size = 13
icon_locations = {"Bosun.app": (180, 120), "Applications": (480, 120)}
# No hide_extensions here: it adds a Finder attribute to the app, and that breaks its signature.
