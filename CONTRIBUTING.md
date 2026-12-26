# Contributing

Please follow the [Code of Conduct](CODE_OF_CONDUCT.md).

## Pull requests

Fork the repository, make your change on a branch and open a pull request. Keep it to one topic and say what it changes and why. Only the maintainer reviews and merges.

## Build

Needs macOS 26 and Xcode 26 or its command line tools. The whole app is in `CorePeek.swift`.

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

GitHub Actions scans the whole history on every push, except when only Markdown files changed. The hook checks those too.

## Release

Push a version tag. GitHub Actions builds the app and publishes it, and the install command picks it up.

```sh
git tag v0.2.0
git push origin v0.2.0
```

## License

Contributions are released under the [MIT license](LICENSE).
