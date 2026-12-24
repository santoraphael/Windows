# Contributing to Windows for macOS

## Report an issue

Check [existing issues](https://github.com/santoraphael/Windows/issues) for the same behavior. Include your macOS and app versions, the app you were moving, the number and arrangement of displays, and the smallest sequence that reproduces the problem. Use fictional window names. See [Security](SECURITY.md) for private reports.

## Propose a change

1. Start from the `windows` branch. Describe the user action and expected result in your pull request.
2. Keep geometry and matching logic testable without moving real windows. Use synthetic displays and fictional apps in fixtures.
3. Run `Scripts/test.sh` and `Scripts/build.sh`. The latter verifies the universal package and license notices.
4. For a UI change, include the macOS version, display setup, and manual checks performed. Distinguish simulated display changes from physical reconnections.
5. Update the English and Brazilian Portuguese instructions if behavior changed.

Do not commit personal layout exports, signing identities, build products, or local Xcode settings. Contributions are covered by the [MIT License](LICENSE).
