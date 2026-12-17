#!/bin/bash
# Installs NotchPanel.app into /Applications and launches it.
# Clears download quarantine so macOS Gatekeeper allows the ad-hoc signed build to open.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
SRC="$HERE/NotchPanel.app"
DEST="/Applications/NotchPanel.app"

if [[ ! -d "$SRC" ]]; then
  osascript -e 'display alert "NotchPanel.app not found" message "Keep this installer next to NotchPanel.app inside the unzipped folder, then try again." as critical' >/dev/null 2>&1 || true
  echo "NotchPanel.app not found next to this installer." >&2
  exit 1
fi

# Drop quarantine flags from the downloaded copy.
xattr -cr "$SRC" 2>/dev/null || true

# Replace any previous install.
rm -rf "$DEST"
ditto "$SRC" "$DEST"
xattr -cr "$DEST" 2>/dev/null || true

# Refresh ad-hoc signature on the Applications copy.
codesign --force --deep --sign - --options runtime "$DEST" 2>/dev/null || true

open "$DEST"

osascript -e 'display notification "NotchPanel is installed in Applications." with title "NotchPanel"' >/dev/null 2>&1 || true
echo "Installed to $DEST"
