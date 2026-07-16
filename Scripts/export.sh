#!/bin/zsh

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
OUTPUT_DIR="${OUTPUT_DIR:-$ROOT_DIR/Unshrimp/.build/release}"
ARCHIVE_PATH="${ARCHIVE_PATH:-$OUTPUT_DIR/unshrimp.xcarchive}"
EXPORT_PATH="${EXPORT_PATH:-$OUTPUT_DIR/export}"
EXPORT_OPTIONS="$ROOT_DIR/Distribution/ExportOptions.plist"

if [[ ! -d "$ARCHIVE_PATH" ]]; then
    echo "Archive not found: $ARCHIVE_PATH" >&2
    echo "Run Scripts/archive.sh first." >&2
    exit 1
fi

xcodebuild \
    -exportArchive \
    -archivePath "$ARCHIVE_PATH" \
    -exportPath "$EXPORT_PATH" \
    -exportOptionsPlist "$EXPORT_OPTIONS" \
    -allowProvisioningUpdates

echo "Exported app: $EXPORT_PATH/unshrimp.app"
