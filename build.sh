#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"
APP_NAME="SubScreen"
VERSION="1.2.0"
BUILD_DIR="build"
DIST_DIR="dist"
APP_BUNDLE="${BUILD_DIR}/${APP_NAME}.app"
CONTENTS="${APP_BUNDLE}/Contents"
DEFAULT_LOCAL_CERT="SubScreen Local Dev"

if [ "${1:-}" = "--setup-local-cert" ]; then
  echo "Generating persistent self-signed code-signing certificate: ${DEFAULT_LOCAL_CERT}"
  TMP_DIR="$(mktemp -d)"
  trap 'rm -rf "${TMP_DIR}"' EXIT
  cat > "${TMP_DIR}/cert.cnf" <<'EOF'
[ req ]
distinguished_name = dn
prompt = no
x509_extensions = v3_ext

[ dn ]
CN = SubScreen Local Dev

[ v3_ext ]
basicConstraints = critical,CA:FALSE
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
EOF
  openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -keyout "${TMP_DIR}/key.pem" \
    -out "${TMP_DIR}/cert.pem" \
    -config "${TMP_DIR}/cert.cnf" >/dev/null 2>&1
  openssl pkcs12 -export -legacy -passout pass:subscreen \
    -inkey "${TMP_DIR}/key.pem" \
    -in "${TMP_DIR}/cert.pem" \
    -out "${TMP_DIR}/cert.p12" >/dev/null 2>&1 || \
  openssl pkcs12 -export -passout pass:subscreen \
    -inkey "${TMP_DIR}/key.pem" \
    -in "${TMP_DIR}/cert.pem" \
    -out "${TMP_DIR}/cert.p12" >/dev/null 2>&1
  security import "${TMP_DIR}/cert.p12" -k "${HOME}/Library/Keychains/login.keychain-db" -P subscreen -T /usr/bin/codesign
  echo "Imported '${DEFAULT_LOCAL_CERT}' into your login keychain."
  echo "Next: open Keychain Access -> double-click '${DEFAULT_LOCAL_CERT}' -> Trust -> Code Signing: Always Trust."
  echo "After that, running ./build.sh will automatically reuse it so macOS keeps your permissions across rebuilds."
  exit 0
fi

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

# Prefer explicit CODESIGN_IDENTITY, then persistent local cert, finally ad-hoc fallback
SIGN_ID="${CODESIGN_IDENTITY:-}"
if [ -z "${SIGN_ID}" ] && security find-identity -v -p codesigning 2>/dev/null | grep -q "\"${DEFAULT_LOCAL_CERT}\""; then
  SIGN_ID="${DEFAULT_LOCAL_CERT}"
fi

if [ -n "${SIGN_ID}" ]; then
  echo "Signing with persistent identity: ${SIGN_ID}"
  codesign --force --deep --sign "${SIGN_ID}" "${APP_BUNDLE}"
else
  echo "Signing with ad-hoc identity (run './build.sh --setup-local-cert' once to keep permissions across rebuilds)"
  codesign --force --deep --sign - "${APP_BUNDLE}"
fi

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
