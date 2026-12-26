#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
swiftc -module-cache-path "$TMP/module-cache" Sources/Countdown.swift Sources/MenuPlacement.swift Tests/main.swift -o "$TMP/tests"
"$TMP/tests"
