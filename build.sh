#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"
APP="build/DimFloor.app"
mkdir -p "$APP/Contents/MacOS"

swiftc -swift-version 5 -O -target arm64-apple-macos14 \
  -framework AppKit \
  -framework IOKit \
  -framework ApplicationServices \
  Sources/*.swift \
  -o "$APP/Contents/MacOS/DimFloor"

cp Resources/Info.plist "$APP/Contents/Info.plist"

if [[ -n "${SIGN_ID:-}" ]]; then
  codesign --force --sign "$SIGN_ID" "$APP"
else
  codesign --force --sign - "$APP"
  echo "Warning: ad-hoc signing is used; Accessibility permission may be lost after every rebuild."
fi

open "$APP"
