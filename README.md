# CorePeek

A small native macOS menu bar monitor for CPU, memory, swap and storage, in the style of Control Center.

- Memory counts like "Memory Used" in Activity Monitor: app, wired and compressed memory, without the file cache.
- The icons have one color. They turn orange at 85% and red at 95%.
- The numbers refresh every two seconds. The app needs no special permissions.

## Install

Needs macOS 26 or later. Paste this in Terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/nandahadymulya/corepeek/main/install.sh | sh
```

CorePeek opens in your menu bar. Run the same line again to update it. You can [read the script](install.sh) first.

- **Open at login:** add CorePeek in System Settings > General > Login Items.
- **Uninstall:** quit CorePeek from its panel, then move it from Applications to the Trash.

The app is not notarized by Apple, so macOS blocks a copy that you download from the releases page in a browser. The line above avoids that.

## Build it yourself

Needs Xcode 26 or its command line tools.

```sh
./build.sh
open CorePeek.app
```

## Before you commit

[gitleaks](https://github.com/gitleaks/gitleaks) checks every commit for secrets. Turn the hook on once per clone:

```sh
brew install gitleaks
git config core.hooksPath .githooks
```

## Release

Push a tag such as `v0.1.0`. GitHub Actions builds the app and publishes it.

## Built with

- Swift, in one file and without dependencies
- SwiftUI for the panel, with Liquid Glass
- AppKit for the menu bar item
- Mach and `sysctl` calls for the numbers
- gitleaks and GitHub Actions to keep secrets out

## License

[MIT](LICENSE)
