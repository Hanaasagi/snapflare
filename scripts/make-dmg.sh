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

fail() {
    echo "error: $*" >&2
    exit 1
}

command -v uv > /dev/null || fail "uv is needed to run dmgbuild. Install it (brew install uv) and run this again."
[[ -d "$APP" ]] || fail "$APP does not exist. Run \`make dmg\`, which builds it first."
[[ -f "$BACKGROUND" ]] || fail "$BACKGROUND is missing. Run \`uv run scripts/make-dmg-background.py\`."
[[ -f "$ICON" ]] || fail "$ICON is missing."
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

mkdir -p "$OUT_DIR"
DEST="$OUT_DIR/SnapFlare-$VERSION.dmg"
mv -f "$IMAGE" "$DEST"
echo "Built: $DEST ($(du -h "$DEST" | cut -f1))"
