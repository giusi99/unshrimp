#!/bin/zsh

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PROJECT="$ROOT_DIR/Unshrimp/Unshrimp.xcodeproj"
OUTPUT_DIR="${OUTPUT_DIR:-$ROOT_DIR/Unshrimp/.build/release}"
ARCHIVE_PATH="${ARCHIVE_PATH:-$OUTPUT_DIR/unshrimp.xcarchive}"

if [[ -z "${DEVELOPMENT_TEAM:-}" ]]; then
    echo "Set DEVELOPMENT_TEAM to the Apple Developer team ID used for this release." >&2
    exit 1
fi

mkdir -p "$OUTPUT_DIR"

xcodebuild \
    -project "$PROJECT" \
    -scheme Unshrimp \
    -configuration Release \
    -destination "generic/platform=macOS" \
    -archivePath "$ARCHIVE_PATH" \
    -allowProvisioningUpdates \
    DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM" \
    CODE_SIGN_STYLE=Automatic \
    archive

echo "Created archive: $ARCHIVE_PATH"
