#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"
APP_NAME="SubScreen"
BUNDLE_ID="io.github.amazingjie666.subscreen"
VERSION="1.3.0"
BUILD_DIR="build"
DIST_DIR="dist"
APP_BUNDLE="${BUILD_DIR}/${APP_NAME}.app"
CONTENTS="${APP_BUNDLE}/Contents"
DEFAULT_LOCAL_CERT="SubScreen Local Dev"
LOGIN_KEYCHAIN="${HOME}/Library/Keychains/login.keychain-db"

find_local_cert_sha1() {
  security find-identity -v -p codesigning 2>/dev/null \
    | awk -v cert="\"${DEFAULT_LOCAL_CERT}\"" '$0 ~ cert {print $2; exit}'
}

setup_local_cert() {
  local existing_sha1
  existing_sha1="$(find_local_cert_sha1 || true)"
  if [ -n "${existing_sha1}" ]; then
    echo "Persistent local certificate '${DEFAULT_LOCAL_CERT}' already exists and is trusted (${existing_sha1})."
    return 0
  fi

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

  # Import private key + certificate into login keychain and allow codesign to access without repeated prompts
  security import "${TMP_DIR}/cert.p12" -k "${LOGIN_KEYCHAIN}" -P subscreen -T /usr/bin/codesign -T /usr/bin/security >/dev/null
  # Trust certificate for Code Signing in login keychain (prompts user once via macOS native dialog)
  security add-trusted-cert -r trustRoot -p codeSign -k "${LOGIN_KEYCHAIN}" "${TMP_DIR}/cert.pem"

  local sha1
  sha1="$(find_local_cert_sha1 || true)"
  if [ -n "${sha1}" ]; then
    echo "Ready! Persistent certificate '${DEFAULT_LOCAL_CERT}' trusted (${sha1})."
    echo "Future rebuilds & updates will keep macOS permissions automatically."
  else
    echo "Imported '${DEFAULT_LOCAL_CERT}'. If trust was cancelled, open Keychain Access -> '${DEFAULT_LOCAL_CERT}' -> Trust -> Code Signing: Always Trust."
  fi
}

sign_app_bundle() {
  local target_app="$1"
  local sign_id="${CODESIGN_IDENTITY:-}"

  if [ -n "${sign_id}" ]; then
    echo "Signing '${target_app}' with explicit identity: ${sign_id}"
    codesign --force --deep --options runtime --sign "${sign_id}" "${target_app}"
    return 0
  fi

  local cert_sha1
  cert_sha1="$(find_local_cert_sha1 || true)"
  if [ -n "${cert_sha1}" ]; then
    echo "Signing '${target_app}' with persistent local cert: ${DEFAULT_LOCAL_CERT} (${cert_sha1})"
    # Designated Requirement bound to Bundle ID + Leaf Certificate Hash (NOT binary cdhash),
    # so macOS TCC preserves Accessibility / Screen Recording permissions across updates!
    codesign --force --deep --sign "${cert_sha1}" \
      --requirements "=designated => identifier \"${BUNDLE_ID}\" and certificate leaf = H\"${cert_sha1}\"" \
      "${target_app}"
  else
    echo "Signing '${target_app}' with ad-hoc identity (run './build.sh --setup-local-cert' once to keep permissions across updates)"
    codesign --force --deep --sign - "${target_app}"
  fi
}

if [ "${1:-}" = "--setup-local-cert" ]; then
  setup_local_cert
  exit 0
fi

if [ "${1:-}" = "--resign" ]; then
  TARGET_APP="${2:-/Applications/${APP_NAME}.app}"
  setup_local_cert
  xattr -dr com.apple.quarantine "${TARGET_APP}" 2>/dev/null || true
  sign_app_bundle "${TARGET_APP}"
  codesign -dr - "${TARGET_APP}" 2>&1 || true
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

sign_app_bundle "${APP_BUNDLE}"
echo "Built: ${APP_BUNDLE}"

if [ "${1:-}" = "--install" ]; then
  echo "Installing to /Applications/${APP_NAME}.app..."
  pkill -x "${APP_NAME}" 2>/dev/null || true
  sleep 0.4
  rm -rf "/Applications/${APP_NAME}.app"
  ditto "${APP_BUNDLE}" "/Applications/${APP_NAME}.app"
  xattr -dr com.apple.quarantine "/Applications/${APP_NAME}.app" 2>/dev/null || true
  open "/Applications/${APP_NAME}.app"
  echo "Installed & launched /Applications/${APP_NAME}.app"
fi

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
