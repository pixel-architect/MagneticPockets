#!/bin/zsh
# Builds MagneticPockets and assembles a launchable .app bundle.
# Usage: Scripts/build-app.sh [debug|release]   (default: release)
set -euo pipefail

cd "$(dirname "$0")/.."

CONFIGURATION="${1:-release}"
BINARY=".build/${CONFIGURATION}/MagneticPockets"
FRAMEWORK_SRC=".build/${CONFIGURATION}/Sparkle.framework"

echo "▶ swift build (${CONFIGURATION})"
swift build -c "${CONFIGURATION}"

APP="build/MagneticPockets.app"
rm -rf "${APP}"
mkdir -p "${APP}/Contents/MacOS" "${APP}/Contents/Frameworks" "${APP}/Contents/Resources"
cp "${BINARY}" "${APP}/Contents/MacOS/MagneticPockets"
cp Resources/Info.plist "${APP}/Contents/Info.plist"
if [ -f "Resources/AppIcon.icns" ]; then
    cp "Resources/AppIcon.icns" "${APP}/Contents/Resources/AppIcon.icns"
fi

# Embed Sparkle (a dynamic framework) and point the binary's rpath at the
# bundle's Frameworks directory.
cp -R "${FRAMEWORK_SRC}" "${APP}/Contents/Frameworks/"
BIN="${APP}/Contents/MacOS/MagneticPockets"
if ! otool -l "$BIN" | grep -q "@executable_path/../Frameworks"; then
    install_name_tool -add_rpath "@executable_path/../Frameworks" "$BIN"
fi

echo "▶ ad-hoc codesign"
codesign --force --deep --sign - "${APP}/Contents/Frameworks/Sparkle.framework"
codesign --force --deep --sign - "${APP}"

echo "✔ ${APP}"
echo "  Launch with: open ${APP}"
