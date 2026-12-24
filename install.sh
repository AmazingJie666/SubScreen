#!/usr/bin/env bash
set -euo pipefail

# SubScreen 一键安装 / 升级脚本（自动配置本机持久化签名证书，升级后免重新授权）
APP_NAME="SubScreen"
BUNDLE_ID="io.github.amazingjie666.subscreen"
REPO="AmazingJie666/SubScreen"
CERT_NAME="SubScreen Local Dev"
LOGIN_KEYCHAIN="${HOME}/Library/Keychains/login.keychain-db"
TARGET_APP="/Applications/${APP_NAME}.app"

find_cert_sha1() {
  security find-identity -v -p codesigning 2>/dev/null \
    | awk -v cert="\"${CERT_NAME}\"" '$0 ~ cert {print $2; exit}'
}

ensure_local_cert() {
  local sha1
  sha1="$(find_cert_sha1 || true)"
  if [ -n "${sha1}" ]; then
    echo "✔ 已检测到持久化本地签名证书：${CERT_NAME} (${sha1})"
    return 0
  fi

  echo "→ 首次安装：正在创建本机持久化签名证书（此后升级 SubScreen 无需再次授权）..."
  local tmp_dir
  tmp_dir="$(mktemp -d)"
  trap 'rm -rf "${tmp_dir}"' RETURN
  cat > "${tmp_dir}/cert.cnf" <<'EOF'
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
    -keyout "${tmp_dir}/key.pem" \
    -out "${tmp_dir}/cert.pem" \
    -config "${tmp_dir}/cert.cnf" >/dev/null 2>&1
  openssl pkcs12 -export -legacy -passout pass:subscreen \
    -inkey "${tmp_dir}/key.pem" \
    -in "${tmp_dir}/cert.pem" \
    -out "${tmp_dir}/cert.p12" >/dev/null 2>&1 || \
  openssl pkcs12 -export -passout pass:subscreen \
    -inkey "${tmp_dir}/key.pem" \
    -in "${tmp_dir}/cert.pem" \
    -out "${tmp_dir}/cert.p12" >/dev/null 2>&1

  security import "${tmp_dir}/cert.p12" -k "${LOGIN_KEYCHAIN}" -P subscreen -T /usr/bin/codesign -T /usr/bin/security >/dev/null
  security add-trusted-cert -r trustRoot -p codeSign -k "${LOGIN_KEYCHAIN}" "${tmp_dir}/cert.pem"
}

resign_app() {
  local app_path="$1"
  local sha1
  sha1="$(find_cert_sha1 || true)"
  xattr -dr com.apple.quarantine "${app_path}" 2>/dev/null || true
  if [ -n "${sha1}" ]; then
    codesign --force --deep --sign "${sha1}" \
      --requirements "=designated => identifier \"${BUNDLE_ID}\" and certificate leaf = H\"${sha1}\"" \
      "${app_path}"
    echo "✔ 已用本机持久化证书签名（升级不掉辅助功能权限）"
  else
    codesign --force --deep --sign - "${app_path}"
    echo "⚠ 未检测到受信任的本地证书，已回退为临时签名"
  fi
}

ensure_local_cert

# If a local .app or .dmg path is passed, install from it; otherwise download latest GitHub Release DMG
SOURCE_ARG="${1:-}"
WORK_DIR="$(mktemp -d)"
MOUNT_DIR=""
cleanup() {
  if [ -n "${MOUNT_DIR}" ] && [ -d "${MOUNT_DIR}" ]; then
    hdiutil detach "${MOUNT_DIR}" -quiet 2>/dev/null || true
  fi
  rm -rf "${WORK_DIR}"
}
trap cleanup EXIT

if [ -n "${SOURCE_ARG}" ] && [ -d "${SOURCE_ARG}" ]; then
  APP_SRC="${SOURCE_ARG}"
else
  if [ -n "${SOURCE_ARG}" ] && [ -f "${SOURCE_ARG}" ]; then
    DMG_FILE="${SOURCE_ARG}"
  else
    echo "→ 正在获取 GitHub 最新版 ${REPO}..."
    DMG_URL="$(curl -fsSL "https://api.github.com/repos/${REPO}/releases/latest" \
      | /usr/bin/python3 -c 'import json,sys; d=json.load(sys.stdin); print(next((a["browser_download_url"] for a in d.get("assets",[]) if a["name"].endswith(".dmg")), ""))')"
    if [ -z "${DMG_URL}" ]; then
      echo "错误：未能找到最新 Release 的 DMG 下载链接。" >&2
      exit 1
    fi
    DMG_FILE="${WORK_DIR}/SubScreen.dmg"
    echo "→ 下载 ${DMG_URL}"
    curl -fL --progress-bar "${DMG_URL}" -o "${DMG_FILE}"
  fi

  MOUNT_DIR="${WORK_DIR}/mnt"
  mkdir -p "${MOUNT_DIR}"
  hdiutil attach "${DMG_FILE}" -nobrowse -quiet -mountpoint "${MOUNT_DIR}"
  APP_SRC="${MOUNT_DIR}/${APP_NAME}.app"
fi

echo "→ 安装到 ${TARGET_APP}..."
pkill -x "${APP_NAME}" 2>/dev/null || true
sleep 0.4
rm -rf "${TARGET_APP}"
ditto "${APP_SRC}" "${TARGET_APP}"
resign_app "${TARGET_APP}"
open "${TARGET_APP}"
echo "✅ ${APP_NAME} 已就绪！首次使用授权一次后，以后用本脚本升级均无需重新授权。"
