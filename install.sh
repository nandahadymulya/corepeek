#!/bin/sh
# Installs or updates CorePeek from the latest GitHub release.
set -eu

main() {
  url=https://github.com/nandahadymulya/corepeek/releases/latest/download
  [ "$(uname)" = Darwin ] || fail "CorePeek only runs on macOS."
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 26 ] || fail "CorePeek needs macOS 26 or later."

  dir=/Applications
  [ -w "$dir" ] || { dir=$HOME/Applications; mkdir -p "$dir"; }
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT

  echo "Downloading CorePeek..."
  cd "$tmp"
  curl -fsSLO "$url/CorePeek.zip"
  curl -fsSLO "$url/CorePeek.zip.sha256"
  shasum -a 256 -c CorePeek.zip.sha256 >/dev/null || fail "The download is damaged. Please try again."
  ditto -xk CorePeek.zip .
  codesign --verify --strict CorePeek.app || fail "The app is damaged. Please try again."

  pkill -x CorePeek || true
  rm -rf "$dir/CorePeek.app"
  mv CorePeek.app "$dir/"
  open "$dir/CorePeek.app"
  echo "CorePeek is in $dir and runs in your menu bar."
}

fail() {
  echo "$1" >&2
  exit 1
}

main
