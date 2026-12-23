#!/bin/bash
# Builds "Background Countdown.app", a .zip and a .dmg in dist/. Needs a Mac with Xcode (GitHub's macOS runners have it).
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${VERSION:-0.1.0}"
BUILD="${BUILD:-1}"
APP="dist/Background Countdown.app"

rm -rf dist
mkdir -p dist

echo "== Compiling (Apple Silicon and Intel)"
swift build -c release --arch arm64 --arch x86_64
BIN_DIR="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"

echo "== Assembling the app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/BackgroundCountdown" "$APP/Contents/MacOS/BackgroundCountdown"
sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD/" packaging/Info.plist > "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist"

if swift scripts/make-icon.swift dist/AppIcon.iconset && iconutil -c icns dist/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"; then
  echo "Icon added"
else
  echo "Icon skipped (the app still works)"
fi
rm -rf dist/AppIcon.iconset

echo "== Signing (ad hoc: no Apple developer account, so macOS will ask once before opening it)"
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"
lipo -info "$APP/Contents/MacOS/BackgroundCountdown"

echo "== Packaging"
ditto -c -k --sequesterRsrc --keepParent "$APP" "dist/Background-Countdown.zip"
STAGE="dist/dmg-stage"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Background Countdown" -srcfolder "$STAGE" -ov -format UDZO "dist/Background-Countdown.dmg"
rm -rf "$STAGE"

ls -lh dist
