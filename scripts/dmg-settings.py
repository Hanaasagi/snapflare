# The settings of the installer disk image of SnapFlare (F-016), read by dmgbuild:
#
#   dmgbuild -s scripts/dmg-settings.py -D app=<SnapFlare.app> -D background=<picture> \
#            -D icon=<volume icon> SnapFlare <image>.dmg
#
# scripts/make-dmg.sh runs it, and then reads the image back with scripts/check-dmg.py, which
# knows the numbers below on its own: a change here that the check does not know about fails it.
#
# The window has no words in it. Finder draws the two icons and their names where this file says;
# the picture behind them (Resources/DMG/background@2x.png) has the arrow and nothing to read.
import os

# dmgbuild puts `defines` in the namespace of this file.
app = defines["app"]  # noqa: F821
background = defines["background"]  # noqa: F821
icon = defines["icon"]  # noqa: F821  (the icon of the volume)

app_name = os.path.basename(app)

# ULFO is lzfse: small, and quick to open. The oldest macOS the app runs on (14) reads it.
format = "ULFO"
filesystem = "HFS+"

files = [app]
symlinks = {"Applications": "/Applications"}
# There is no `hide_extensions` for the app: it writes Finder information onto the bundle, and an
# app with that on it fails `codesign --verify --strict`, as does every copy of it. Finder hides
# the ".app" by itself unless "Show all filename extensions" is on.

# 640 x 428 points: the 400 points of the picture and the 28 of the title bar of macOS 14 and 15.
# (The title bar of macOS 26 is 32 points, so the last 4 points of the picture fall off the
# bottom; the picture keeps that strip empty.) dmgbuild can only place the window at a fixed
# place, and Finder keeps it on the screen.
window_rect = ((200, 200), (640, 428))
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False

arrange_by = None
icon_size = 128
text_size = 12
label_pos = "bottom"

# The centers of the icons, in points from the top left of the area under the title bar: the
# arrow of the picture runs between them.
icon_locations = {app_name: (170, 190), "Applications": (470, 190)}
