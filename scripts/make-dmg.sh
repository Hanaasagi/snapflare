#!/usr/bin/env bash
# Makes the installer disk image of SnapFlare (F-016, ADR-050) from the app that scripts/build.sh
# built:
#
#   make dmg                      release build, image in .build/dmg/SnapFlare-<version>.dmg
#   CONFIG=debug make dmg         from a debug build
#
# The image has the app, a link to the Applications folder, and a picture behind them that shows
# where to drag: nothing in it is words. It is made with dmgbuild, which `uv` fetches into a
# temporary environment for the run (nothing is installed); the version is fixed below. When it is
# made, the image is mounted read-only and hidden from Finder, and read back by scripts/check-dmg.py;
# the image is kept only if that passes, so a half-made image is never left in .build/dmg.
#
# The file itself, in Finder, wears the icon of the app, and not the generic icon of disk images:
# scripts/set-file-icon.swift gives it the icon after the read-back, and looks for it again in the
# kept file after the move. The icon goes where the file goes on this Mac; a download or an upload
# does not carry it.
#
# The image is not signed and not notarized (the owner has no Developer ID yet), so it is for this
# Mac and for tests. The script never opens a Finder window and never asks for a permission.
#
# Two variables are for the checks of the script itself: SNAPFLARE_DMG_APP (the app to put in the
# image) and SNAPFLARE_DMG_OUT_DIR (where the image goes).
set -euo pipefail

DMGBUILD_VERSION="2.0.0"
VOLUME_NAME="SnapFlare"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
APP="${SNAPFLARE_DMG_APP:-$ROOT/.build/app/SnapFlare.app}"
OUT_DIR="${SNAPFLARE_DMG_OUT_DIR:-$ROOT/.build/dmg}"
BACKGROUND="$ROOT/Resources/DMG/background@2x.png"
ICON="$ROOT/Resources/AppIcon/AppIcon.icns"
ICON_TOOL="$ROOT/scripts/set-file-icon.swift"

fail() {
    echo "error: $*" >&2
    exit 1
}

command -v uv > /dev/null || fail "uv is needed to run dmgbuild. Install it (brew install uv) and run this again."
command -v swiftc > /dev/null || fail "swiftc is needed to give the image its icon. Install the command line tools (xcode-select --install)."
[[ -d "$APP" ]] || fail "$APP does not exist. Run \`make dmg\`, which builds it first."
[[ -f "$BACKGROUND" ]] || fail "$BACKGROUND is missing. Run \`uv run scripts/make-dmg-background.py\`."
[[ -f "$ICON" ]] || fail "$ICON is missing."
[[ -f "$ICON_TOOL" ]] || fail "$ICON_TOOL is missing."
codesign --verify --deep --strict "$APP" ||
    fail "$APP is not a complete signed app. Run \`make app\` again."

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")" ||
    fail "$APP has no CFBundleShortVersionString."
[[ -n "$VERSION" ]] || fail "the version of $APP is empty."

WORK="$(mktemp -d "${TMPDIR:-/tmp}/snapflare-dmg.XXXXXX")"
MOUNT="$WORK/mount"
IMAGE="$WORK/$VOLUME_NAME.dmg"
mkdir -p "$MOUNT"

# Set while the image is attached, so that whatever goes wrong, it is detached before the folder it
# is mounted in is removed.
ATTACHED=""
cleanup() {
    if [[ -n "$ATTACHED" ]]; then
        hdiutil detach "$MOUNT" -quiet || hdiutil detach "$MOUNT" -force -quiet || true
    fi
    rm -rf "$WORK"
}
trap cleanup EXIT

swiftc -O "$ICON_TOOL" -o "$WORK/set-file-icon" || fail "$ICON_TOOL did not compile."

uv run --no-project --with "dmgbuild==$DMGBUILD_VERSION" dmgbuild \
    -s "$ROOT/scripts/dmg-settings.py" \
    -D "app=$APP" -D "background=$BACKGROUND" -D "icon=$ICON" \
    "$VOLUME_NAME" "$IMAGE"

# Read it back: attached read-only, hidden from Finder, at a place of its own, so no window opens.
hdiutil attach "$IMAGE" -nobrowse -readonly -noautoopen -mountpoint "$MOUNT" > /dev/null ||
    fail "the image could not be mounted to be checked."
ATTACHED=1
uv run --script "$ROOT/scripts/check-dmg.py" "$MOUNT" --background "$BACKGROUND" ||
    fail "the image is not as it should be, so it was not kept."
hdiutil detach "$MOUNT" -quiet || fail "the image could not be unmounted."
ATTACHED=""

# The icon of the file, which is not in the image but on it. It is set here, in the temporary
# folder, and looked for again in the kept file once it has been moved.
"$WORK/set-file-icon" set "$ICON" "$IMAGE" ||
    fail "the image could not be given its icon, so it was not kept."

mkdir -p "$OUT_DIR"
DEST="$OUT_DIR/SnapFlare-$VERSION.dmg"
mv -f "$IMAGE" "$DEST"
if ! "$WORK/set-file-icon" verify "$ICON" "$DEST"; then
    rm -f "$DEST"
    fail "the image does not carry its icon, so it was not kept."
fi
echo "Built: $DEST ($(du -h "$DEST" | cut -f1))"
