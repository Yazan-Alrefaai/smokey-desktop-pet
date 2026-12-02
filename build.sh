#!/bin/bash
# Builds Smokey.app next to this script. Double-click the result to run it.
set -euo pipefail

cd "$(dirname "$0")"

APP="Smokey.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"

SOURCES=(Cat.swift Persistence.swift SystemWatch.swift WorkCompanion.swift
         QuickActions.swift Personality.swift main.swift)
FRAMEWORKS=(-framework Cocoa -framework ServiceManagement -framework IOKit
            -framework Network)
VERSION="${VERSION:-2.0}"

if [[ "${UNIVERSAL:-0}" == "1" ]]; then
  # One binary for Apple silicon and Intel Macs. This is what releases ship.
  SLICES="$(mktemp -d)"
  for arch in arm64 x86_64; do
    swiftc -swift-version 5 -O -target "$arch-apple-macos12.0" \
      "${SOURCES[@]}" "${FRAMEWORKS[@]}" -o "$SLICES/Smokey-$arch"
  done
  lipo -create "$SLICES/Smokey-arm64" "$SLICES/Smokey-x86_64" \
    -output "$APP/Contents/MacOS/Smokey"
  rm -rf "$SLICES"
else
  swiftc -swift-version 5 -O "${SOURCES[@]}" "${FRAMEWORKS[@]}" \
    -o "$APP/Contents/MacOS/Smokey"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>              <string>Smokey</string>
    <key>CFBundleDisplayName</key>       <string>Smokey</string>
    <key>CFBundleExecutable</key>        <string>Smokey</string>
    <key>CFBundleIdentifier</key>        <string>local.smokey.pet</string>
    <key>CFBundleVersion</key>           <string>${VERSION}</string>
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>CFBundlePackageType</key>       <string>APPL</string>
    <key>LSMinimumSystemVersion</key>    <string>12.0</string>
    <key>LSUIElement</key>               <true/>
</dict>
</plist>
PLIST

# Ad-hoc signature keeps Gatekeeper quiet for a locally built app.
codesign --force --sign - "$APP" 2>/dev/null || true

echo "Built $PWD/$APP"
