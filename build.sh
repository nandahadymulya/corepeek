#!/bin/sh
# Builds CorePeek.app for Apple silicon and Intel. Usage: ./build.sh [version]
set -eu
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

for arch in arm64 x86_64; do
  swiftc -parse-as-library -O -target "$arch-apple-macos26.0" CorePeek.swift \
    -o "$tmp/$arch" -framework AppKit -framework SwiftUI
done

mkdir -p CorePeek.app/Contents/MacOS CorePeek.app/Contents/Resources
cp Info.plist CorePeek.app/Contents/
cp assets/AppIcon.icns CorePeek.app/Contents/Resources/
[ $# -eq 0 ] || plutil -replace CFBundleShortVersionString -string "$1" CorePeek.app/Contents/Info.plist
lipo -create "$tmp/arm64" "$tmp/x86_64" -output "$tmp/CorePeek"
mv -f "$tmp/CorePeek" CorePeek.app/Contents/MacOS/CorePeek
codesign --force --sign - CorePeek.app
