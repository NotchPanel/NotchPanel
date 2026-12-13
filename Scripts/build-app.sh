#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."

echo "Building NotchPanel…"
swift build -c release

BIN=".build/release/NotchPanel"
APP="dist/NotchPanel.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# The running app locks the binary. Quit it before replacing.
killall NotchPanel MacSound 2>/dev/null || true
sleep 0.2

cp "$BIN" "$APP/Contents/MacOS/NotchPanel"
cp Info.plist "$APP/Contents/Info.plist"

# Optional worldwide-share upload secret (never commit this file).
if [[ -f ShareSecret.txt ]]; then
  cp ShareSecret.txt "$APP/Contents/Resources/ShareSecret.txt"
elif [[ -f /tmp/notchpanel-upload-secret.txt ]]; then
  cp /tmp/notchpanel-upload-secret.txt "$APP/Contents/Resources/ShareSecret.txt"
fi

ICON_SRC="$(mktemp /tmp/notchpanel-icon.XXXXXX.png)"
swiftc -framework AppKit -o /tmp/notchpanel-make-icon Scripts/make-icon.swift
/tmp/notchpanel-make-icon "$ICON_SRC"

ICONSET="$(mktemp -d /tmp/notchpanel-iconset.XXXXXX)"
mkdir -p "$ICONSET/AppIcon.iconset"
sips -z 16 16 "$ICON_SRC" --out "$ICONSET/AppIcon.iconset/icon_16x16.png" >/dev/null
sips -z 32 32 "$ICON_SRC" --out "$ICONSET/AppIcon.iconset/icon_16x16@2x.png" >/dev/null
sips -z 32 32 "$ICON_SRC" --out "$ICONSET/AppIcon.iconset/icon_32x32.png" >/dev/null
sips -z 64 64 "$ICON_SRC" --out "$ICONSET/AppIcon.iconset/icon_32x32@2x.png" >/dev/null
sips -z 128 128 "$ICON_SRC" --out "$ICONSET/AppIcon.iconset/icon_128x128.png" >/dev/null
sips -z 256 256 "$ICON_SRC" --out "$ICONSET/AppIcon.iconset/icon_128x128@2x.png" >/dev/null
sips -z 256 256 "$ICON_SRC" --out "$ICONSET/AppIcon.iconset/icon_256x256.png" >/dev/null
sips -z 512 512 "$ICON_SRC" --out "$ICONSET/AppIcon.iconset/icon_256x256@2x.png" >/dev/null
sips -z 512 512 "$ICON_SRC" --out "$ICONSET/AppIcon.iconset/icon_512x512.png" >/dev/null
sips -z 1024 1024 "$ICON_SRC" --out "$ICONSET/AppIcon.iconset/icon_512x512@2x.png" >/dev/null
iconutil -c icns "$ICONSET/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$ICON_SRC" "$ICONSET"

# Ad-hoc signature so Gatekeeper can see a bundle. A Developer ID signature
# is what you want before selling; see the README.
codesign --force --sign - --options runtime "$APP"

echo "Built $APP"
