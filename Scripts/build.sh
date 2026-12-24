#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
build="${DERIVED_DATA:-$PWD/.build/Windows}"
xcodebuild -project Rectangle.xcodeproj -scheme Rectangle -configuration Release -destination 'generic/platform=macOS' -derivedDataPath "$build" ARCHS='arm64 x86_64' ONLY_ACTIVE_ARCH=NO CODE_SIGN_IDENTITY=- CODE_SIGNING_ALLOWED=YES build
app="$build/Build/Products/Release/Windows.app"
package="$build/Windows-0.1.0-universal.zip"
ditto --noextattr --norsrc -c -k --keepParent "$app" "$package"
Scripts/verify.sh "$package"
echo "$package"
