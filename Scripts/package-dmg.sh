#!/usr/bin/env bash
set -euo pipefail

APP_PATH="${1:-}"
VERSION="${2:-0.1.0}"
OUT_DIR="${3:-dist}"

if [ -z "${APP_PATH}" ] || [ ! -d "${APP_PATH}" ]; then
  echo "Usage: $0 /path/to/Mobby.app [version] [output-dir]" >&2
  exit 1
fi

mkdir -p "${OUT_DIR}"
STAGE_DIR="$(mktemp -d)"
DMG_PATH="${OUT_DIR}/Mobby-${VERSION}.dmg"
SHA_PATH="${DMG_PATH}.sha256"

cleanup() {
  rm -rf "${STAGE_DIR}"
}
trap cleanup EXIT

ditto "${APP_PATH}" "${STAGE_DIR}/Mobby.app"
ln -s /Applications "${STAGE_DIR}/Applications"

rm -f "${DMG_PATH}" "${SHA_PATH}"
hdiutil create -volname "Mobby" -srcfolder "${STAGE_DIR}" -ov -format UDZO "${DMG_PATH}"
shasum -a 256 "${DMG_PATH}" | tee "${SHA_PATH}"
echo "Created ${DMG_PATH}"
