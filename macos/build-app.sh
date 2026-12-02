#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="${0:A:h}"
PROJECT_DIR="${SCRIPT_DIR:h}"
APP_DIR="$PROJECT_DIR/dist/RKBX Link UI.app"
BUILD_VERSION="$(date +%Y%m%d%H%M%S)"

cd "$PROJECT_DIR"
cargo build --release
cd "$SCRIPT_DIR"
swift build -c release

# Always recreate the bundle so Finder cannot reuse stale resources or signing data.
if [[ -d "$APP_DIR" ]]; then
    rm -rf "$APP_DIR"
fi
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources/engine/data" "$APP_DIR/Contents/Resources/tools"
cp ".build/release/RkbxLinkMac" "$APP_DIR/Contents/MacOS/RkbxLinkMac"
cp "$SCRIPT_DIR/Assets/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"
cp "$PROJECT_DIR/target/release/rkbx-link-ui" "$APP_DIR/Contents/Resources/engine/rkbx-link-ui"
cp "$PROJECT_DIR/config" "$APP_DIR/Contents/Resources/engine/config"
cp "$PROJECT_DIR/data/offsets-macos" "$APP_DIR/Contents/Resources/engine/data/offsets-macos"
cp "$PROJECT_DIR/resign_rekordbox.sh" "$APP_DIR/Contents/Resources/tools/resign_rekordbox-original.sh"

cat > "$APP_DIR/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>RkbxLinkMac</string>
<key>CFBundleIdentifier</key><string>com.davidroge.rkbx-link-ui</string>
<key>CFBundleName</key><string>RKBX Link UI</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>AppIcon.icns</string>
<key>CFBundleShortVersionString</key><string>1.2.0</string>
<key>CFBundleVersion</key><string>$BUILD_VERSION</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST

codesign --force --deep --sign - "$APP_DIR"
touch "$APP_DIR"
echo "Application created: $APP_DIR"
echo "If Finder still shows an old icon, run: $SCRIPT_DIR/refresh-icon-cache.sh"
