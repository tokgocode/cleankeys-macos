#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)"
if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Invalid app version: $VERSION" >&2
    exit 1
fi
ARCHS="arm64 x86_64" ./scripts/build.sh
actual_archs="$(lipo -archs dist/CleanKeys.app/Contents/MacOS/CleanKeys)"
for arch in arm64 x86_64; do
    if [[ " $actual_archs " != *" $arch "* ]]; then
        echo "Missing architecture: $arch" >&2
        exit 1
    fi
done
cd dist
PACKAGE="CleanKeys-${VERSION}-macOS-universal.zip"
ditto -c -k --sequesterRsrc --keepParent CleanKeys.app "$PACKAGE"
unzip -tq "$PACKAGE"
shasum -a 256 "$PACKAGE" > "$PACKAGE.sha256"
shasum -a 256 -c "$PACKAGE.sha256"
echo "Packaged: $PWD/$PACKAGE"
