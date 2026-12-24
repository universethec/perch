#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=build/Perch.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build/Perch.iconset
export MACOSX_DEPLOYMENT_TARGET=14.0
swiftc -module-cache-path build/cache Sources/Model.swift Sources/Activity.swift Sources/LiveStatus.swift Sources/Guidance.swift Sources/CodexTurns.swift Tests/main.swift -o build/tests
build/tests
swiftc -module-cache-path build/cache tools/Art.swift -o build/art
build/art
iconutil -c icns build/Perch.iconset -o "$app/Contents/Resources/Perch.icns"
cp Info.plist "$app/Contents/"
cp LICENSE "$app/Contents/Resources/"
plutil -lint "$app/Contents/Info.plist"
swiftc -module-cache-path build/cache -O -whole-module-optimization Sources/*.swift -o "$app/Contents/MacOS/Perch"
codesign --force --sign - "$app"
codesign --verify --strict --verbose=2 "$app"
echo "Built $app for $(uname -m)"
