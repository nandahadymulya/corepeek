#!/bin/sh
# Usage: ./build.sh [version]
set -eu
cd "$(dirname "$0")"
if [ -e .git ] && ! git config core.hooksPath >/dev/null; then
  git config core.hooksPath .githooks
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

for arch in arm64 x86_64; do
  swift build -c release --arch "$arch" --product CorePeek -Xswiftc -Osize -Xlinker -dead_strip
  cp "$(swift build -c release --arch "$arch" --show-bin-path)/CorePeek" "$tmp/$arch"
done

mkdir -p CorePeek.app/Contents/MacOS CorePeek.app/Contents/Resources
cp Info.plist CorePeek.app/Contents/
cp assets/AppIcon.icns CorePeek.app/Contents/Resources/
[ $# -eq 0 ] || plutil -replace CFBundleShortVersionString -string "$1" CorePeek.app/Contents/Info.plist
lipo -create "$tmp/arm64" "$tmp/x86_64" -output "$tmp/CorePeek"
strip -rSTx "$tmp/CorePeek"
mv -f "$tmp/CorePeek" CorePeek.app/Contents/MacOS/CorePeek
codesign --force --sign - CorePeek.app
