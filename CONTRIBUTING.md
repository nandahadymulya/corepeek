# Contributing

Please follow the [Code of Conduct](CODE_OF_CONDUCT.md).

## Pull requests

Fork the repository, make your change on a branch and open a pull request. Keep it to one topic and say what it changes and why. Only the maintainer reviews and merges.

## Build

Needs macOS 26 and Xcode 26 or its command line tools. The whole app is in `Sources/CorePeek/CorePeek.swift`.

```sh
./build.sh
open CorePeek.app
```

## Tests come first

1. Write a test for the change in `Tests` and see it fail.
2. Change the code until the test passes.
3. Clean up, and run everything again:

```sh
swift test
Tests/install-test.sh
swift format lint --strict --recursive Package.swift Sources Tests
```

`swift format -i --recursive Package.swift Sources Tests` fixes the layout. For a bug, the first test is one that shows the bug. GitHub Actions runs all of this on every pull request, and also checks that the app stays under 700 KB.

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

<sub>Claude and its logo are trademarks of Anthropic. CorePeek is not affiliated with Anthropic.</sub>
