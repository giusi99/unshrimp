#!/bin/zsh

set -euo pipefail

if [[ $# -ne 1 ]]; then
    echo "Usage: $0 path/to/unshrimp.dmg" >&2
    exit 1
fi

DMG_PATH="$1"
MOUNT_DIR="$(mktemp -d /tmp/unshrimp-verify.XXXXXX)"
IS_MOUNTED=0

cleanup() {
    if [[ "$IS_MOUNTED" -eq 1 ]]; then
        hdiutil detach "$MOUNT_DIR" >/dev/null
    fi
    rmdir "$MOUNT_DIR" 2>/dev/null || true
}
trap cleanup EXIT

if [[ ! -f "$DMG_PATH" ]]; then
    echo "Disk image not found: $DMG_PATH" >&2
    exit 1
fi

hdiutil verify "$DMG_PATH"
codesign --verify --strict --verbose=2 "$DMG_PATH"
spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG_PATH"
xcrun stapler validate "$DMG_PATH"

hdiutil attach \
    "$DMG_PATH" \
    -nobrowse \
    -readonly \
    -mountpoint "$MOUNT_DIR" >/dev/null
IS_MOUNTED=1

APP_PATH="$MOUNT_DIR/unshrimp.app"
if [[ ! -d "$APP_PATH" ]]; then
    echo "unshrimp.app is missing from the disk image." >&2
    exit 1
fi

BUNDLE_ID="$(plutil -extract CFBundleIdentifier raw "$APP_PATH/Contents/Info.plist")"
if [[ "$BUNDLE_ID" != "com.unshrimp.app" ]]; then
    echo "Unexpected bundle identifier: $BUNDLE_ID" >&2
    exit 1
fi

codesign --verify --deep --strict --verbose=2 "$APP_PATH"
spctl --assess --type execute --verbose=2 "$APP_PATH"

SIGNATURE_INFO="$(codesign --display --verbose=4 "$APP_PATH" 2>&1)"
if [[ "$SIGNATURE_INFO" != *"Authority=Developer ID Application"* ]]; then
    echo "The app is not signed with a Developer ID Application certificate." >&2
    exit 1
fi
if [[ "$SIGNATURE_INFO" != *"runtime"* ]]; then
    echo "The app signature does not enable Hardened Runtime." >&2
    exit 1
fi

echo "Release verification passed: $DMG_PATH"
