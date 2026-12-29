#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
stage=$(mktemp -d)
app="$stage/Tests.app"
mkdir -p "$app/Contents/MacOS"
sed 's/local.zheye.paper/local.zheye.shelftest/' Resources/Info.plist > "$app/Contents/Info.plist"
xcrun swiftc -swift-version 5 -D TESTING Sources/*.swift Tests/ShelfTrashTests.swift -o "$app/Contents/MacOS/Paper"
codesign --force --sign - --entitlements Resources/Local.entitlements "$app"
"$app/Contents/MacOS/Paper"
