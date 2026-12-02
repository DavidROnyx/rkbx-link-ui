#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="${0:A:h}"
PROJECT_DIR="${SCRIPT_DIR:h}"
APP_DIR="${1:-$PROJECT_DIR/dist/RKBX Link UI.app}"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

if [[ ! -d "$APP_DIR" ]]; then
    echo "Application bundle not found: $APP_DIR" >&2
    exit 1
fi

if [[ ! -f "$APP_DIR/Contents/Resources/AppIcon.icns" ]]; then
    echo "AppIcon.icns is missing from the application bundle" >&2
    exit 1
fi

# Change both resource and bundle modification dates before re-registering it.
touch "$APP_DIR/Contents/Resources/AppIcon.icns"
touch "$APP_DIR/Contents/Info.plist"
touch "$APP_DIR"

"$LSREGISTER" -u "$APP_DIR" 2>/dev/null || true
"$LSREGISTER" -f "$APP_DIR"

# These per-user services restart automatically and rebuild their icon views.
killall iconservicesagent 2>/dev/null || true
killall Dock 2>/dev/null || true
killall Finder 2>/dev/null || true

echo "macOS icon cache refreshed for: $APP_DIR"
