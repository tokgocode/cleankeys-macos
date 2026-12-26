#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
APP="$PWD/dist/CleanKeys.app"
ARCHS="${ARCHS:-$(uname -m)}"
SDK="$(xcrun --sdk macosx --show-sdk-path)"
BUILD_DIR="$(mktemp -d)"
trap 'rm -rf "$BUILD_DIR"' EXIT
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/Info.plist"
./scripts/build-icon.sh "$APP/Contents/Resources/AppIcon.icns"
binaries=()
for arch in $ARCHS; do
    case "$arch" in arm64|x86_64) ;; *) echo "Unsupported architecture: $arch" >&2; exit 1 ;; esac
    swiftc -target "$arch-apple-macosx13.0" -sdk "$SDK" \
        -module-cache-path "$BUILD_DIR/module-cache-$arch" -swift-version 5 -O \
        Sources/Countdown.swift Sources/MenuPlacement.swift Sources/CleaningInterface.swift Sources/main.swift -o "$BUILD_DIR/CleanKeys-$arch" \
        -framework AppKit -framework CoreGraphics -framework ApplicationServices -framework Carbon
    binaries+=("$BUILD_DIR/CleanKeys-$arch")
done
if [[ ${#binaries[@]} -eq 1 ]]; then
    cp "${binaries[0]}" "$APP/Contents/MacOS/CleanKeys"
else
    lipo -create "${binaries[@]}" -output "$APP/Contents/MacOS/CleanKeys"
fi
chmod +x "$APP/Contents/MacOS/CleanKeys"
codesign --force --sign - "$APP"
codesign --verify --strict --verbose=2 "$APP"
lipo -archs "$APP/Contents/MacOS/CleanKeys"
echo "Built: $APP"
