#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
swiftc -swift-version 5 -module-cache-path "$TMP/module-cache" \
    Sources/Countdown.swift Sources/CleaningInterface.swift Tests/Preview/main.swift \
    -framework AppKit -framework QuartzCore -o "$TMP/previews"
"$TMP/previews" "$PWD/dist/previews" "$@"
echo "Previews: $PWD/dist/previews"
