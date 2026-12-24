#!/bin/bash
# Verify a clean extraction outside synchronized Documents. File Provider
# attaches FinderInfo to bundles there even when the ZIP has no xattrs.
set -euo pipefail
dir="$(mktemp -d -t windows-check)"
trap 'swift -e "import Foundation; try FileManager.default.removeItem(atPath:CommandLine.arguments[1])" "$dir"' EXIT
ditto -x -k "$1" "$dir"
app="$dir/Windows.app"
codesign --verify --verbose=2 --strict --deep "$app"
archs="$(lipo -archs "$app/Contents/MacOS/Windows")"
[[ " $archs " == *" arm64 "* && " $archs " == *" x86_64 "* ]]
test "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" = local.janelinhas.windows
test ! -d "$app/Contents/Frameworks/Sparkle.framework"
echo "$archs"
