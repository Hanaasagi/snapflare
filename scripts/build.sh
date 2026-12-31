#!/usr/bin/env bash
# Builds SnapFlare.app from the SwiftPM products and signs it with a stable identity.
#
#   scripts/build.sh                              debug build, signed with the local identity
#   CONFIG=release scripts/build.sh               release build
#   SNAPFLARE_SIGN_IDENTITY=- scripts/build.sh    ad-hoc signature, for structure checks only
#   SNAPFLARE_LINK_SDK=1 scripts/build.sh         record the SDK the app was built with, so that
#                                                 macOS draws it in its current look (see below)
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
# The icon that CFBundleIconFile in Info.plist names. It is made by scripts/make-icon.sh and
# committed, so building the app does not need to make it.
cp "$ROOT/Resources/AppIcon/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

# The exact source this build came from, for traceability. The build number (CFBundleVersion)
# stays a plain integer; the commit is extra provenance, shown small on the About page. A scratch
# copy made by `git archive` has no .git, so this is skipped there. A dirty working tree is marked,
# since the binary may include uncommitted work.
COMMIT="$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || true)"
if [[ -n "$COMMIT" ]]; then
    if [[ -n "$(git -C "$ROOT" status --porcelain 2>/dev/null)" ]]; then
        COMMIT="$COMMIT-dirty"
    fi
    /usr/libexec/PlistBuddy -c "Add :SnapFlareGitCommit string $COMMIT" "$APP/Contents/Info.plist" \
        > /dev/null 2>&1 \
        || /usr/libexec/PlistBuddy -c "Set :SnapFlareGitCommit $COMMIT" "$APP/Contents/Info.plist"
fi

# SwiftPM links with the deployment target as the SDK version (sdk 14.0 although the SDK is a
# newer one), and macOS 26 and later draw a binary like that in the compatibility look they keep
# for apps built before them: smaller traffic lights, a shorter title bar, older controls.
# SNAPFLARE_LINK_SDK=1 records the SDK the binary was really built with, which is what linking in
# Xcode does, so the app is drawn like one built there. It has to come before the signing, which
# covers the executable (vtool warns that the old signature is invalid; the signing below
# replaces it).
if [[ "${SNAPFLARE_LINK_SDK:-0}" == "1" ]]; then
    EXECUTABLE="$APP/Contents/MacOS/SnapFlare"
    MIN_OS="$(vtool -show-build "$EXECUTABLE" | awk '$1 == "minos" { print $2 }')"
    SDK_VERSION="$(xcrun --sdk macosx --show-sdk-version)"
    if [[ -z "$MIN_OS" || -z "$SDK_VERSION" ]]; then
        echo "error: could not read the minimum macOS version or the SDK version." >&2
        exit 1
    fi
    vtool -set-build-version macos "$MIN_OS" "$SDK_VERSION" -replace \
        -output "$EXECUTABLE.stamped" "$EXECUTABLE"
    mv "$EXECUTABLE.stamped" "$EXECUTABLE"
    echo "Recorded SDK $SDK_VERSION (minimum macOS $MIN_OS) in the executable."
fi

plutil -lint "$APP/Contents/Info.plist" > /dev/null

codesign --force --sign "$IDENTITY" "$APP"
codesign --verify --deep --strict "$APP"

echo "Built and signed: $APP"
codesign -d -r- "$APP" 2>&1 | sed -n 's/^[# ]*designated => /Designated requirement: /p'
