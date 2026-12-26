# CorePeek

A small native macOS menu bar monitor for CPU, memory, swap and storage, in the style of Control Center.

- Memory counts like "Memory Used" in Activity Monitor: app, wired and compressed memory, without the file cache.
- The icons have one color. They turn orange at 85% and red at 95%.
- The numbers refresh every two seconds. The app needs no special permissions.

Needs macOS 26 or later.

## Build and launch

```sh
mkdir -p CorePeek.app/Contents/MacOS
cp Info.plist CorePeek.app/Contents/
swiftc -parse-as-library -O -target arm64-apple-macos26.0 CorePeek.swift -o CorePeek.app/Contents/MacOS/CorePeek -framework AppKit -framework SwiftUI
open CorePeek.app
```

## Before you commit

[gitleaks](https://github.com/gitleaks/gitleaks) checks every commit for secrets. Turn the hook on once per clone:

```sh
brew install gitleaks
git config core.hooksPath .githooks
```

## Built with

- Swift, in one file and without dependencies
- SwiftUI for the panel, with Liquid Glass
- AppKit for the menu bar item
- Mach and `sysctl` calls for the numbers
- gitleaks and GitHub Actions to keep secrets out

## License

[MIT](LICENSE)
