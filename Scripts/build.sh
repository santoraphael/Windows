#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
build="${DERIVED_DATA:-$PWD/.build/Windows}"
xcodebuild -project Rectangle.xcodeproj -scheme Rectangle -configuration Release -destination 'generic/platform=macOS' -derivedDataPath "$build" ARCHS='arm64 x86_64' ONLY_ACTIVE_ARCH=NO CODE_SIGN_IDENTITY=- CODE_SIGNING_ALLOWED=YES build
app="$build/Build/Products/Release/Windows.app"
codesign --verify --strict --deep "$app"
archs="$(lipo -archs "$app/Contents/MacOS/Windows")"
[[ " $archs " == *" arm64 "* && " $archs " == *" x86_64 "* ]]
test "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" = local.janelinhas.windows
test ! -d "$app/Contents/Frameworks/Sparkle.framework"
echo "$app"
