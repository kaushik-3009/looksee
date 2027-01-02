#!/bin/bash
# Build a Release copy of Looksee and package it as a compressed DMG.
# Usage: ./scripts/package.sh
set -euo pipefail

cd "$(dirname "$0")/.."

./scripts/build.sh Release

APP="build/Build/Products/Release/Looksee.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "${APP}/Contents/Info.plist")"
STAGE="build/dmg"
DMG="build/Looksee-${VERSION}.dmg"

rm -rf "${STAGE}"
mkdir -p "${STAGE}"
cp -R "${APP}" "${STAGE}/Looksee.app"
ln -s /Applications "${STAGE}/Applications"

rm -f "${DMG}"
if diskutil image create from --help >/dev/null 2>&1; then
  diskutil image create from --format UDZO --volumeName "Looksee ${VERSION}" "${STAGE}" "${DMG}" >/dev/null 2>&1
else
  hdiutil create -volname "Looksee ${VERSION}" -srcfolder "${STAGE}" -ov -format UDZO "${DMG}" >/dev/null
fi

echo "Packaged: ${DMG}"
