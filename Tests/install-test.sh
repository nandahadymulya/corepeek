#!/bin/sh
# Runs install.sh against a fake release, with fake system commands, in a temporary folder.
# shellcheck disable=SC2016 # The fake commands expand their variables when they run.
set -eu
repo=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin" "$tmp/release" "$tmp/new"
failed=0

fake() { printf '#!/bin/sh\n%s\n' "$2" > "$tmp/bin/$1"; chmod +x "$tmp/bin/$1"; }
fake open :
fake pkill :
fake pgrep 'exit 1'
fake mdfind '[ -z "${FOUND:-}" ] || echo "$FOUND"'
fake ps '[ -z "${RUNNING:-}" ] || echo "$RUNNING/Contents/MacOS/CorePeek"'
fake sw_vers 'echo "${MACOS:-26.0}"'

app=$tmp/new/CorePeek.app
mkdir -p "$app/Contents/MacOS"
cp "$repo/Info.plist" "$app/Contents/"
cp /usr/bin/true "$app/Contents/MacOS/CorePeek"
codesign --force --sign - "$app" 2>/dev/null
ditto -ck --keepParent "$app" "$tmp/release/CorePeek.zip"
(cd "$tmp/release" && shasum -a 256 CorePeek.zip > CorePeek.zip.sha256)

old_copy() { mkdir -p "$1/Contents"; echo old > "$1/Contents/old"; }

# Starts with an empty Mac: $mac holds its Applications and home folders.
new_mac() { mac=$tmp/mac; rm -rf "$mac"; mkdir -p "$mac/Applications" "$mac/home/Applications" "$mac/Tools"; }

install() {
  sed -e "s#^  url=https.*#  url=file://$tmp/release#" -e "s#=/Applications#=$mac/Applications#" \
    -e "s# /Applications/CorePeek# $mac/Applications/CorePeek#" "$repo/install.sh" > "$tmp/install.sh"
  HOME=$mac/home PATH=$tmp/bin:$PATH sh "$tmp/install.sh" >"$tmp/log" 2>&1
}

# check <name> <folder>: exactly one CorePeek, in that folder, and it is the new one
check() {
  copies=$(find "$mac" -name CorePeek.app)
  if [ "$copies" = "$mac/$2/CorePeek.app" ] && [ ! -e "$copies/Contents/old" ] && [ -x "$copies/Contents/MacOS/CorePeek" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1"; echo "$copies"; cat "$tmp/log"; failed=1
  fi
}

new_mac; install; check "installs into Applications" Applications

new_mac; old_copy "$mac/Applications/CorePeek.app"; install; check "repairs the copy in Applications" Applications

new_mac; old_copy "$mac/home/Applications/CorePeek.app"; install; check "repairs the copy in the home folder" home/Applications

new_mac; old_copy "$mac/Tools/CorePeek.app"; RUNNING=$mac/Tools/CorePeek.app; export RUNNING; install; unset RUNNING
check "repairs the copy that runs now" Tools

new_mac; old_copy "$mac/Tools/CorePeek.app"; FOUND=$mac/Tools/CorePeek.app; export FOUND; install; unset FOUND
check "repairs a copy that Spotlight knows" Tools

# refuses <name>: the installer stops and leaves the old copy alone
refuses() {
  if install; then echo "FAIL $1: did not stop"; failed=1
  elif [ -e "$mac/Applications/CorePeek.app/Contents/old" ]; then echo "ok   $1"
  else echo "FAIL $1: the old copy is gone"; failed=1; fi
}

new_mac; old_copy "$mac/Applications/CorePeek.app"; MACOS=15.6; export MACOS; refuses "stops on macOS 15"; unset MACOS

echo damaged >> "$tmp/release/CorePeek.zip"
new_mac; old_copy "$mac/Applications/CorePeek.app"; refuses "stops when the download is damaged"

exit $failed
