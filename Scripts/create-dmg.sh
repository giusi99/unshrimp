#!/bin/zsh

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
OUTPUT_DIR="${OUTPUT_DIR:-$ROOT_DIR/Unshrimp/.build/release}"
APP_PATH="${APP_PATH:-$OUTPUT_DIR/export/unshrimp.app}"

if [[ ! -d "$APP_PATH" ]]; then
    echo "Exported app not found: $APP_PATH" >&2
    echo "Run Scripts/export.sh first." >&2
    exit 1
fi

if [[ -z "${DEVELOPER_IDENTITY:-}" ]]; then
    echo "Set DEVELOPER_IDENTITY to the full Developer ID Application identity." >&2
    echo "Example: Developer ID Application: Publisher Name (TEAMID)" >&2
    exit 1
fi

codesign --verify --deep --strict --verbose=2 "$APP_PATH"

VERSION="$(plutil -extract CFBundleShortVersionString raw "$APP_PATH/Contents/Info.plist")"
DMG_PATH="${DMG_PATH:-$OUTPUT_DIR/unshrimp-$VERSION.dmg}"
STAGING_DIR="$(mktemp -d /tmp/unshrimp-dmg.XXXXXX)"

cleanup() {
    rm -rf "$STAGING_DIR"
}
trap cleanup EXIT

ditto "$APP_PATH" "$STAGING_DIR/unshrimp.app"
ln -s /Applications "$STAGING_DIR/Applications"
mkdir -p "$(dirname "$DMG_PATH")"

hdiutil create \
    -volname "unshrimp" \
    -srcfolder "$STAGING_DIR" \
    -format UDZO \
    -ov \
    "$DMG_PATH"

codesign \
    --force \
    --timestamp \
    --sign "$DEVELOPER_IDENTITY" \
    "$DMG_PATH"

echo "Created signed disk image: $DMG_PATH"
