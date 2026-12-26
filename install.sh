#!/bin/sh
# Installs, updates or repairs CorePeek.
set -eu

main() {
  url=https://github.com/nandahadymulya/corepeek/releases/latest/download
  [ "$(uname)" = Darwin ] || fail "CorePeek only runs on macOS."
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 26 ] || fail "CorePeek needs macOS 26 or later."

  app=$(installed_app)
  if [ -z "$app" ]; then
    dir=/Applications
    [ -w "$dir" ] || { dir=$HOME/Applications; mkdir -p "$dir"; }
    app=$dir/CorePeek.app
  fi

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
  for _ in 1 2 3 4 5; do pgrep -x CorePeek >/dev/null || break; sleep 1; done
  [ ! -e "$app" ] || mv "$app" "$tmp/old.app"
  mv CorePeek.app "$app"
  open "$app"
  echo "CorePeek is in $(dirname "$app") and runs in your menu bar."
}

installed_app() {
  {
    ps -axo comm= | sed -n 's#/Contents/MacOS/CorePeek$##p'
    printf '%s\n' /Applications/CorePeek.app "$HOME/Applications/CorePeek.app"
    mdfind "kMDItemCFBundleIdentifier == 'local.corepeek.app'" 2>/dev/null || true
  } | while IFS= read -r found; do
    if [ -d "$found" ] && [ -w "$(dirname "$found")" ]; then
      echo "$found"
      break
    fi
  done
}

fail() {
  echo "$1" >&2
  exit 1
}

main
