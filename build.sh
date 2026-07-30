#!/bin/bash
# Builds Smokey.app next to this script. Double-click the result to run it.
set -euo pipefail

cd "$(dirname "$0")"

APP="Smokey.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"

mkdir -p .build/module-cache
swiftc -swift-version 5 -module-cache-path .build/module-cache \
    -O Cat.swift main.swift -o "$APP/Contents/MacOS/Smokey"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>              <string>Smokey</string>
    <key>CFBundleDisplayName</key>       <string>Smokey</string>
    <key>CFBundleExecutable</key>        <string>Smokey</string>
    <key>CFBundleIdentifier</key>        <string>local.smokey.pet</string>
    <key>CFBundleVersion</key>           <string>1.1</string>
    <key>CFBundleShortVersionString</key><string>1.1</string>
    <key>CFBundlePackageType</key>       <string>APPL</string>
    <key>LSMinimumSystemVersion</key>    <string>12.0</string>
    <key>LSUIElement</key>               <true/>
</dict>
</plist>
PLIST

# Ad-hoc signature keeps Gatekeeper quiet for a locally built app.
codesign --force --sign - "$APP" 2>/dev/null || true

echo "Built $PWD/$APP"
