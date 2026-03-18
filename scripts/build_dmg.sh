#!/bin/zsh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

APP_PATH="${APP_PATH:-$REPO_ROOT/build/GlassSplit.xcarchive/Products/Applications/GlassSplit.app}"
VERSION="${VERSION:-1.0}"
VOLNAME="${VOLNAME:-GlassSplit}"
OUTPUT_DIR="${OUTPUT_DIR:-$REPO_ROOT/build}"
RW_DMG="$OUTPUT_DIR/GlassSplit-layout.dmg"
FINAL_DMG="${DMG_PATH:-$OUTPUT_DIR/GlassSplit-$VERSION.dmg}"
STAGING_DIR="$OUTPUT_DIR/dmg-stage"
BACKGROUND_DIR="$STAGING_DIR/.background"
BACKGROUND_PNG="$BACKGROUND_DIR/background.png"
MOUNT_POINT="/Volumes/$VOLNAME"
SIGN_IDENTITY="${SIGN_IDENTITY:-}"
NOTARY_PROFILE="${NOTARY_PROFILE:-}"

if [[ ! -d "$APP_PATH" ]]; then
  echo "App bundle not found at: $APP_PATH" >&2
  echo "Set APP_PATH=/path/to/GlassSplit.app or archive the app first." >&2
  exit 1
fi

mkdir -p "$OUTPUT_DIR"
rm -rf "$STAGING_DIR"
mkdir -p "$BACKGROUND_DIR"

"$SCRIPT_DIR/render_dmg_background.swift" "$BACKGROUND_PNG"

cp -R "$APP_PATH" "$STAGING_DIR/"
ln -s /Applications "$STAGING_DIR/Applications"

if [[ -d "$MOUNT_POINT" ]]; then
  hdiutil detach "$MOUNT_POINT" -quiet || true
fi

rm -f "$RW_DMG" "$FINAL_DMG"

hdiutil create \
  -volname "$VOLNAME" \
  -srcfolder "$STAGING_DIR" \
  -fs HFS+ \
  -format UDRW \
  -ov \
  "$RW_DMG" \
  > /dev/null

hdiutil attach "$RW_DMG" -noverify -readwrite -quiet

cleanup() {
  if [[ -d "$MOUNT_POINT" ]]; then
    hdiutil detach "$MOUNT_POINT" -quiet || true
  fi
}

trap cleanup EXIT

osascript <<APPLESCRIPT
tell application "Finder"
  tell disk "$VOLNAME"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set bounds of container window to {160, 110, 880, 550}
    set theViewOptions to the icon view options of container window
    set arrangement of theViewOptions to not arranged
    set icon size of theViewOptions to 124
    set text size of theViewOptions to 15
    set background picture of theViewOptions to file ".background:background.png"
    set position of item "GlassSplit.app" of container window to {184, 208}
    set position of item "Applications" of container window to {536, 208}
    update without registering applications
    delay 1
    close
    open
    delay 1
  end tell
end tell
APPLESCRIPT

sync
hdiutil detach "$MOUNT_POINT" -quiet
trap - EXIT

hdiutil convert "$RW_DMG" \
  -format UDZO \
  -ov \
  -o "$FINAL_DMG" \
  > /dev/null

if [[ -n "$SIGN_IDENTITY" ]]; then
  codesign --force --timestamp --sign "$SIGN_IDENTITY" "$FINAL_DMG"
fi

if [[ -n "$NOTARY_PROFILE" ]]; then
  xcrun notarytool submit "$FINAL_DMG" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$FINAL_DMG"
fi

echo "Created DMG at: $FINAL_DMG"
