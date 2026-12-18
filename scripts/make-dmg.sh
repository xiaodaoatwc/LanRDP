#!/bin/bash
# Build a styled LanRDP DMG with only LanRDP.app and an Applications shortcut.
#
# Usage:
#   ./scripts/make-dmg.sh <app-bundle> <output-dmg> [volume-name]
#
# Finder automation is used to position the icons. macOS may ask for
# permission to control Finder the first time.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="${1:-$ROOT/build/LanRDP-universal.app}"
OUT="${2:-$ROOT/build/LanRDP.dmg}"
VOLUME="${3:-LanRDP}"

if [[ ! -d "$APP" ]]; then
    echo "App bundle not found: $APP" >&2
    exit 1
fi

MOUNT="/Volumes/$VOLUME"
if [[ -e "$MOUNT" ]]; then
    echo "Volume already mounted: $MOUNT" >&2
    echo "Eject it first, or pass a different volume name." >&2
    exit 1
fi

STAGE="$(mktemp -d /tmp/lanrdp-dmg-stage.XXXXXX)"
RW="$(mktemp -u /tmp/lanrdp-dmg-rw.XXXXXX.dmg)"
DISK=""

cleanup() {
    if [[ -n "$DISK" ]]; then
        hdiutil detach "$DISK" >/dev/null 2>&1 || true
    fi
    rm -rf "$STAGE" "$RW"
}
trap cleanup EXIT

mkdir -p "$STAGE/.background"
chmod 755 "$STAGE"
cp -R "$APP" "$STAGE/LanRDP.app"
ln -s /Applications "$STAGE/Applications"
cp "$ROOT/Resources/DMGBackground.png" "$STAGE/.background/background.png"
cp "$ROOT/Resources/AppIcon.icns" "$STAGE/.VolumeIcon.icns"

# Build the DMG directly; no Finder automation so this never disturbs open Finder windows.
rm -f "$OUT"
hdiutil create -volname "$VOLUME" -srcfolder "$STAGE" -ov -format UDZO -imagekey zlib-level=9 "$OUT" >/dev/null
echo "$OUT"
