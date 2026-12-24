#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
build="${DERIVED_DATA:-$PWD/.build/Windows}"
xcodebuild -project Rectangle.xcodeproj -scheme Rectangle -configuration Release -destination 'generic/platform=macOS' -derivedDataPath "$build" ARCHS='arm64 x86_64' ONLY_ACTIVE_ARCH=NO CODE_SIGN_IDENTITY=- CODE_SIGNING_ALLOWED=YES build
# Strip debug paths in a staging copy. Keep Xcode's signed product and dSYM intact.
stage="$(mktemp -d -t windows-package)"
trap 'swift -e "import Foundation; try FileManager.default.removeItem(atPath:CommandLine.arguments[1])" "$stage"' EXIT
app="$stage/Windows.app"
ditto --noextattr --norsrc "$build/Build/Products/Release/Windows.app" "$app"
xcrun strip -S "$app/Contents/MacOS/Windows"
codesign --force --sign - --entitlements Rectangle/RectangleRelease.entitlements "$app"
package="$build/Windows-0.1.0-universal.zip"
ditto --noextattr --norsrc -c -k --keepParent "$app" "$package"
Scripts/verify.sh "$package"
echo "$package"
