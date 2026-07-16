#!/bin/zsh

set -euo pipefail

if [[ $# -ne 1 ]]; then
    echo "Usage: NOTARY_PROFILE=unshrimp-notary $0 path/to/unshrimp.dmg" >&2
    exit 1
fi

DMG_PATH="$1"
NOTARY_PROFILE="${NOTARY_PROFILE:-unshrimp-notary}"

if [[ ! -f "$DMG_PATH" ]]; then
    echo "Disk image not found: $DMG_PATH" >&2
    exit 1
fi

xcrun notarytool submit \
    "$DMG_PATH" \
    --keychain-profile "$NOTARY_PROFILE" \
    --wait

xcrun stapler staple "$DMG_PATH"
xcrun stapler validate "$DMG_PATH"

echo "Notarized and stapled: $DMG_PATH"
