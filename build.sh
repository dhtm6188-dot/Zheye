#!/bin/bash
# Build and ad-hoc sign a self-contained Apple silicon app in a clean staging directory.
set -euo pipefail
cd "$(dirname "$0")"
out="$PWD/build"
mkdir -p "$out"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
bundle="折页.app"
app="$stage/$bundle"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp -X Resources/Info.plist "$app/Contents/"
cp -X Resources/Book.icns Resources/Sample.pdf "$app/Contents/Resources/"
ditto --norsrc Resources/Chinese "$app/Contents/Resources/Chinese"
xcrun swiftc -target arm64-apple-macosx14.0 -swift-version 5 -O Sources/*.swift -o "$app/Contents/MacOS/Paper"
codesign --force --sign - --entitlements Resources/Local.entitlements "$app"
codesign --verify --strict "$app"
ditto -c -k --norsrc --keepParent "$app" "$stage/Zheye-macOS-arm64.zip"
mv "$stage/Zheye-macOS-arm64.zip" "$out/"
ditto "$app" "$out/$bundle"
codesign --verify "$out/$bundle"
printf 'Built %s\n' "$out/$bundle"
