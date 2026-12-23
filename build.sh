#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"
APP_NAME="SubScreen"
VERSION="1.0.0"
BUILD_DIR="build"
DIST_DIR="dist"
APP_BUNDLE="${BUILD_DIR}/${APP_NAME}.app"
CONTENTS="${APP_BUNDLE}/Contents"

rm -rf "${BUILD_DIR}"
mkdir -p "${CONTENTS}/MacOS" "${CONTENTS}/Resources"

swiftc \
  -O \
  -swift-version 5 \
  -parse-as-library \
  -target arm64-apple-macosx14.0 \
  Sources/*.swift \
  -o "${CONTENTS}/MacOS/${APP_NAME}" \
  -framework AppKit \
  -framework SwiftUI \
  -framework CoreGraphics \
  -framework ApplicationServices \
  -framework ScreenCaptureKit \
  -framework Carbon

cp Info.plist "${CONTENTS}/Info.plist"
if [ -f "Resources/AppIcon.icns" ]; then
  cp "Resources/AppIcon.icns" "${CONTENTS}/Resources/AppIcon.icns"
fi

codesign --force --deep --sign - "${APP_BUNDLE}"
echo "Built: ${APP_BUNDLE}"

if [ "${1:-}" = "--dmg" ]; then
  rm -rf "${DIST_DIR}"
  mkdir -p "${DIST_DIR}/dmg-root"
  ditto "${APP_BUNDLE}" "${DIST_DIR}/dmg-root/${APP_NAME}.app"
  ln -s /Applications "${DIST_DIR}/dmg-root/Applications"
  DMG_PATH="${DIST_DIR}/${APP_NAME}-${VERSION}-arm64.dmg"
  hdiutil create -volname "SubScreen 副屏小窗" \
    -srcfolder "${DIST_DIR}/dmg-root" \
    -ov -format UDZO \
    "${DMG_PATH}" >/dev/null
  rm -rf "${DIST_DIR}/dmg-root"
  shasum -a 256 "${DMG_PATH}" > "${DMG_PATH}.sha256"
  echo "Packaged: ${DMG_PATH}"
  cat "${DMG_PATH}.sha256"
fi
