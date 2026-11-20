#!/usr/bin/env bash
# Builds SnapFlare.app from the SwiftPM products and signs it with a stable identity.
#
#   scripts/build.sh                              debug build, signed with the local identity
#   CONFIG=release scripts/build.sh               release build
#   SNAPFLARE_SIGN_IDENTITY=- scripts/build.sh    ad-hoc signature, for structure checks only
#
# macOS ties the Screen Recording permission to the code-signing identity. An ad-hoc signature
# changes with every build, so macOS forgets the permission each time. Day-to-day builds must use
# the identity created by scripts/setup-signing.sh (or any other stable code-signing identity).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG="${CONFIG:-debug}"
IDENTITY="${SNAPFLARE_SIGN_IDENTITY:-SnapFlare Local Development}"
APP="$ROOT/.build/app/SnapFlare.app"
RESOURCE_BUNDLE="SnapFlare_SnapFlare.bundle"

cd "$ROOT"

if [[ "$IDENTITY" != "-" ]] && ! security find-identity -p codesigning | grep -Fq "\"$IDENTITY\""; then
    echo "error: code-signing identity \"$IDENTITY\" not found." >&2
    echo "Run scripts/setup-signing.sh once, or set SNAPFLARE_SIGN_IDENTITY." >&2
    exit 1
fi

swift build -c "$CONFIG"
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/SnapFlare" "$APP/Contents/MacOS/SnapFlare"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
cp -R "$BIN_DIR/$RESOURCE_BUNDLE" "$APP/Contents/Resources/$RESOURCE_BUNDLE"

plutil -lint "$APP/Contents/Info.plist" > /dev/null

codesign --force --sign "$IDENTITY" "$APP"
codesign --verify --deep --strict "$APP"

echo "Built and signed: $APP"
codesign -d -r- "$APP" 2>&1 | sed -n 's/^[# ]*designated => /Designated requirement: /p'
