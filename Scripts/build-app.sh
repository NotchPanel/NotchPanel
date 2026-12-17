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

# Brand icon from logo/ (Luminous Glass UI). Prefer logo/AppIcon.png, else logo/icon.png.
ICON_SRC="logo/AppIcon.png"
if [[ ! -f "$ICON_SRC" ]]; then
  ICON_SRC="logo/icon.png"
fi
if [[ ! -f "$ICON_SRC" ]]; then
  echo "Missing logo/AppIcon.png — place the NotchPanel logo under logo/" >&2
  exit 1
fi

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
rm -rf "$ICONSET"

# Ad-hoc signature so Gatekeeper can see a bundle. A Developer ID + notarized
# build is what you want for frictionless Gatekeeper; see the README.
codesign --force --deep --sign - --options runtime "$APP"

# Distribution DMG: classic Finder window (app + arrow + Applications).
ROOT="$(pwd)"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist" 2>/dev/null || echo "1.0")"
DMG="$ROOT/dist/NotchPanel-${VERSION}.dmg"
RW_DMG="$ROOT/dist/.NotchPanel-rw.dmg"
BG_PNG="$ROOT/logo/dmg-background.png"
BG_TIFF="$ROOT/logo/dmg-background.tiff"
STAGE="$(mktemp -d /tmp/notchpanel-dmg.XXXXXX)"

rm -f "$DMG" "$RW_DMG" "$ROOT/dist/NotchPanel.dmg" "$ROOT/site/NotchPanel.dmg" \
  "$ROOT/site/NotchPanel.zip" "$ROOT/site/MacSound.zip" \
  "$ROOT/dist/NotchPanel.zip" "$ROOT/dist/NotchPanel-${VERSION}.zip"

python3 "$ROOT/Scripts/make-dmg-background.py" "$BG_PNG"

cp -R "$APP" "$STAGE/NotchPanel.app"
ln -s /Applications "$STAGE/Applications"
mkdir -p "$STAGE/.background"
cp "$BG_TIFF" "$STAGE/.background/background.tiff"

# Friendly Finder title. Detach leftovers so /Volumes/$VOLNAME is exact (no " 1" suffix).
VOLNAME="Install NotchPanel"
VOL="/Volumes/$VOLNAME"
if [[ -d "$VOL" ]]; then
  hdiutil detach "$VOL" -force >/dev/null 2>&1 || true
fi
# Also clear a numbered duplicate from a crashed prior run.
if [[ -d "${VOL} 1" ]]; then
  hdiutil detach "${VOL} 1" -force >/dev/null 2>&1 || true
fi

# Writable image so Finder can stamp .DS_Store (icon positions + background).
hdiutil create \
  -volname "$VOLNAME" \
  -srcfolder "$STAGE" \
  -ov \
  -format UDRW \
  -fs HFS+ \
  -size 40m \
  "$RW_DMG" >/dev/null

ATTACH_OUT="$(hdiutil attach -readwrite -noverify -noautoopen "$RW_DMG")"
DEV="$(echo "$ATTACH_OUT" | awk 'NR==1 {print $1}')"
# Wait briefly for Finder to see the volume.
for _ in 1 2 3 4 5 6 7 8 9 10; do
  [[ -d "$VOL/NotchPanel.app" ]] && break
  sleep 0.2
done
[[ -d "$VOL/NotchPanel.app" ]] || { echo "DMG mount failed: $VOL" >&2; echo "$ATTACH_OUT" >&2; exit 1; }
[[ -f "$VOL/.DS_Store" ]] && rm -f "$VOL/.DS_Store" || true

# Classic drag-to-Applications layout. Keep .background visible until Finder
# stamps the background picture, then hide it.
# Relative HFS path is required; POSIX aliases often fail on modern macOS.
SetFile -c icnC "$VOL/.background/background.tiff" 2>/dev/null || true
osascript <<EOF
tell application "Finder"
  activate
  tell disk "$VOLNAME"
    open
    delay 1
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set bounds of container window to {200, 120, 860, 548}
    set theViewOptions to the icon view options of container window
    set arrangement of theViewOptions to not arranged
    set icon size of theViewOptions to 128
    set text size of theViewOptions to 12
    set background picture of theViewOptions to file ".background:background.tiff"
    set position of item "NotchPanel.app" of container window to {180, 190}
    set position of item "Applications" of container window to {480, 190}
    update without registering applications
    delay 1
    close
    open
    delay 1
    set bounds of container window to {200, 120, 860, 548}
    close
  end tell
end tell
EOF

# Hide support folder after layout is written.
if [[ -d "$VOL/.background" ]]; then
  SetFile -a V "$VOL/.background" 2>/dev/null || chflags hidden "$VOL/.background" || true
fi

sync
# Detach cleanly; force if Finder still holds the volume briefly.
hdiutil detach "$VOL" >/dev/null 2>&1 || hdiutil detach "$DEV" -force >/dev/null
# Compact + compress for distribution.
hdiutil convert "$RW_DMG" -format UDZO -imagekey zlib-level=9 -o "$DMG" >/dev/null
rm -f "$RW_DMG"
rm -rf "$STAGE"

cp "$DMG" "$ROOT/dist/NotchPanel.dmg"
cp "$DMG" "$ROOT/site/NotchPanel.dmg"

echo "Built $APP"
echo "Packaged $DMG → site/NotchPanel.dmg"
