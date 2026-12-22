#!/bin/bash
# Builds dist/TimeCard.dmg. Needs macOS with Xcode.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="1.0.0"
APP="dist/dmg/TimeCard.app"

rm -rf dist
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swift build -c release --arch arm64 --arch x86_64
cp "$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/TimeCard" "$APP/Contents/MacOS/"

swift scripts/make_icon.swift dist/AppIcon.iconset
iconutil -c icns dist/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>TimeCard</string>
  <key>CFBundleIdentifier</key><string>local.timecard.app</string>
  <key>CFBundleName</key><string>TimeCard</string>
  <key>CFBundleDisplayName</key><string>TimeCard</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleDevelopmentRegion</key><string>ja</string>
  <key>CFBundleLocalizations</key><array><string>ja</string></array>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

# Ad-hoc signature: required to run on Apple silicon, but not notarized by Apple.
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"

ln -s /Applications dist/dmg/Applications
hdiutil create -volname "TimeCard" -srcfolder dist/dmg -format UDZO -ov dist/TimeCard.dmg
hdiutil verify dist/TimeCard.dmg
