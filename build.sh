#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"
APP="build/DimFloor.app"
mkdir -p "$APP/Contents/MacOS"

if pgrep -x "DimFloor" >/dev/null; then
  osascript -e 'tell application id "local.dimfloor" to quit'
  for _ in {1..50}; do
    if ! pgrep -x "DimFloor" >/dev/null; then
      break
    fi
    sleep 0.1
  done
  if pgrep -x "DimFloor" >/dev/null; then
    echo "Error: DimFloor did not quit; refusing to replace the running app." >&2
    exit 1
  fi
fi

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
  echo "Warning: ad-hoc signing is used. Set SIGN_ID to use a stable signing identity."
fi

open "$APP"
