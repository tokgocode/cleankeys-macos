#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
SOURCE="$PWD/Resources/AppIcon.png"
OUTPUT="${1:-$PWD/dist/AppIcon.icns}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
ICONSET="$TMP/AppIcon.iconset"
mkdir -p "$ICONSET" "$(dirname "$OUTPUT")"

# Generate the standard 1x and 2x macOS icon representations.
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$SOURCE" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
    retina=$((size * 2))
    sips -z "$retina" "$retina" "$SOURCE" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done

if ! iconutil -c icns "$ICONSET" -o "$TMP/AppIcon.icns" 2>/dev/null; then
    swiftc -module-cache-path "$TMP/module-cache" scripts/pack-icon.swift -o "$TMP/pack-icon"
    "$TMP/pack-icon" "$ICONSET" "$TMP/AppIcon.icns"
fi
cp "$TMP/AppIcon.icns" "$OUTPUT"
echo "Built app icon: $OUTPUT"
