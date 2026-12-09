#!/bin/zsh
# Produces a distributable .dmg for MagneticPockets.
#
# Signing / notarization are opt-in through environment variables:
#   CODESIGN_IDENTITY  e.g. "Developer ID Application: Your Name (TEAMID)"
#   NOTARY_PROFILE     keychain profile created once with:
#                        xcrun notarytool store-credentials
#
# Without them the bundle stays ad-hoc signed (fine for local use) and the
# notarization step is skipped.
#
# After the .dmg, generate the Sparkle appcast with the Sparkle release
# tools (generate_appcast / sign_update) using your EdDSA key, then point
# SUFeedURL in Resources/Info.plist at the hosted appcast.xml.
set -euo pipefail

cd "$(dirname "$0")/.."

./Scripts/build-app.sh release

APP="build/MagneticPockets.app"
VERSION=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "${APP}/Contents/Info.plist")
DMG="build/MagneticPockets-${VERSION}.dmg"

if [ -n "${CODESIGN_IDENTITY:-}" ]; then
    echo "▶ Developer ID signing (hardened runtime)"
    codesign --force --deep --options runtime --timestamp \
        --sign "${CODESIGN_IDENTITY}" "$APP"
fi

echo "▶ building dmg → ${DMG}"
rm -f "$DMG"
# Stage a folder containing the .app so the image root holds the bundle
# (diskutil images the folder tree; pointing it at the .app flattens it).
STAGE_DIR=$(mktemp -d "${TMPDIR:-/tmp}/mp-release.XXXXXX")
trap 'rm -rf "$STAGE_DIR"' EXIT
cp -R "$APP" "$STAGE_DIR/"
ln -s /Applications "$STAGE_DIR/Applications"
# Modern API first (hdiutil's legacy syntax is deprecated on current macOS);
# fall back to hdiutil for older systems.
if ! diskutil image create from --format UDZO --volumeName "MagneticPockets" "$STAGE_DIR" "$DMG" 2>/dev/null; then
    hdiutil create -volname "MagneticPockets" -srcfolder "$STAGE_DIR" -ov -format UDZO "$DMG"
fi

if [ -n "${CODESIGN_IDENTITY:-}" ] && [ -n "${NOTARY_PROFILE:-}" ]; then
    echo "▶ notarizing"
    xcrun notarytool submit "$DMG" --keychain-profile "${NOTARY_PROFILE}" --wait
    xcrun stapler staple "$DMG"
    echo "✔ notarized and stapled"
else
    echo "ℹ︎ Skipping notarization (set CODESIGN_IDENTITY and NOTARY_PROFILE)."
    echo "  First-time setup: xcrun notarytool store-credentials"
fi

echo "✔ ${DMG}"
