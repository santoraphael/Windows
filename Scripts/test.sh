#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
exec xcodebuild -project Rectangle.xcodeproj -scheme Rectangle \
  -destination 'platform=macOS' -derivedDataPath "${DERIVED_DATA:-$PWD/.build/Tests}" \
  CODE_SIGN_IDENTITY=- test "$@"
