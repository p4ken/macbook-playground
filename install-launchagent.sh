#!/usr/bin/env bash
set -euo pipefail

APP_NAME="DimFloor.app"
SOURCE_APP="$(cd "$(dirname "$0")" && pwd)/build/$APP_NAME"
APP_DIR="$HOME/Applications/$APP_NAME"
PLIST="$HOME/Library/LaunchAgents/local.dimfloor.plist"
LABEL="local.dimfloor"
DOMAIN="gui/$(id -u)"

uninstall() {
  if launchctl print "$DOMAIN/$LABEL" >/dev/null 2>&1; then
    launchctl bootout "$DOMAIN/$LABEL"
  fi
  rm -f "$PLIST"
  rm -rf "$APP_DIR"
  echo "Uninstalled DimFloor."
}

if [[ "${1:-}" == "uninstall" ]]; then
  uninstall
  exit 0
fi

if [[ $# -ne 0 ]]; then
  echo "Usage: $0 [uninstall]" >&2
  exit 2
fi

if [[ ! -d "$SOURCE_APP" ]]; then
  echo "Built app not found at $SOURCE_APP; run ./build.sh first." >&2
  exit 1
fi

mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents"
if launchctl print "$DOMAIN/$LABEL" >/dev/null 2>&1; then
  launchctl bootout "$DOMAIN/$LABEL"
fi
rm -rf "$APP_DIR"
ditto "$SOURCE_APP" "$APP_DIR"

cat > "$PLIST" <<PLIST_CONTENT
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$LABEL</string>
    <key>ProgramArguments</key>
    <array>
        <string>$APP_DIR/Contents/MacOS/DimFloor</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <dict>
        <key>SuccessfulExit</key>
        <false/>
    </dict>
</dict>
</plist>
PLIST_CONTENT

launchctl bootstrap "$DOMAIN" "$PLIST"
echo "Installed and started DimFloor from $APP_DIR."
