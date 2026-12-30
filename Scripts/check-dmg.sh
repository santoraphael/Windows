#!/bin/bash
set -euo pipefail
dmg="$1"
team='anchor apple generic and certificate leaf[subject.OU] = "7HKPC39KG5"'
codesign --verify --strict -R="$team and identifier \"local.janelinhas.windows.installer\"" "$dmg"
if [[ "${2:-}" == --notarized ]]; then
    xcrun stapler validate "$dmg"
    spctl -a -vv --type open --context context:primary-signature "$dmg"
fi
mount="$(mktemp -d -t windows-verify)"
trap 'hdiutil detach "$mount" -quiet && rmdir "$mount"' EXIT
hdiutil attach "$dmg" -quiet -nobrowse -readonly -mountpoint "$mount"
app="$mount/Windows.app"
codesign --verify --strict --deep -R="$team and identifier \"local.janelinhas.windows\"" "$app"
test "$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")" = 0.2.22
archs="$(lipo -archs "$app/Contents/MacOS/Windows")"
[[ " $archs " == *" arm64 "* && " $archs " == *" x86_64 "* ]]
if [[ "${2:-}" == --notarized ]]; then
    spctl -a -vv --type execute "$app"
fi
