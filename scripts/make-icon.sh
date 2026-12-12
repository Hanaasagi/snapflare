#!/usr/bin/env bash
# Rebuilds the app icon, Resources/AppIcon/AppIcon.icns, from the drawing in
# Resources/AppIcon/logo.png:
#
#   scripts/make-icon.sh
#
# logo.png is the drawing alone, on a transparent ground. scripts/make-icon.swift sets it on the
# rounded plate a macOS icon is, as a 1024 x 1024 master; this script cuts the master down to the
# ten sizes an .icns holds and packs them with iconutil. Only what comes with macOS is used. The
# result is committed, so scripts/build.sh needs none of this: run it when the drawing or
# the plate changes, and commit the new AppIcon.icns.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SOURCE="$ROOT/Resources/AppIcon/logo.png"
OUTPUT="$ROOT/Resources/AppIcon/AppIcon.icns"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

swiftc -O "$ROOT/scripts/make-icon.swift" -o "$WORK/make-icon"
"$WORK/make-icon" "$SOURCE" "$WORK/master.png"

ICONSET="$WORK/AppIcon.iconset"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$WORK/master.png" \
        --out "$ICONSET/icon_${size}x${size}.png" > /dev/null
    sips -z "$((size * 2))" "$((size * 2))" "$WORK/master.png" \
        --out "$ICONSET/icon_${size}x${size}@2x.png" > /dev/null
done
iconutil -c icns "$ICONSET" -o "$OUTPUT"

echo "Wrote $OUTPUT"
