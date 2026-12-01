#!/bin/sh
# Claude TOPBAR — compila build/Claude TOPBAR.app
set -e
cd "$(dirname "$0")"
APP="build/Claude TOPBAR.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
swiftc -O -suppress-warnings -o "$APP/Contents/MacOS/ClaudeTopBar" Sources/*.swift -framework Cocoa
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Claude TOPBAR</string>
  <key>CFBundleDisplayName</key><string>Claude TOPBAR</string>
  <key>CFBundleIdentifier</key><string>com.ofabiodomiciano.claudetopbar</string>
  <key>CFBundleExecutable</key><string>ClaudeTopBar</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSUIElement</key><true/>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
</dict></plist>
PLIST
codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "Pronto: $APP"
