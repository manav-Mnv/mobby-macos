#!/usr/bin/env bash
set -euo pipefail

# Inside-out code signing helper.
# Defaults to ad-hoc ("-") signing for open-source CI builds.
# Set SIGN_IDENTITY="Developer ID Application: ..." for notarized releases.

APP_PATH="${1:-}"
IDENTITY="${SIGN_IDENTITY:--}"
ENTITLEMENTS="${2:-Config/Mobby.entitlements}"

if [ -z "${APP_PATH}" ] || [ ! -d "${APP_PATH}" ]; then
  echo "Usage: $0 /path/to/Mobby.app [entitlements.plist]" >&2
  exit 1
fi

SIGN_ARGS=(--force --sign "${IDENTITY}")
if [ "${IDENTITY}" != "-" ]; then
  SIGN_ARGS+=(--options runtime --timestamp)
fi

# 1. Sign nested MediaRemoteAdapter.framework BEFORE the outer app bundle.
NESTED_FW="${APP_PATH}/Contents/Frameworks/MediaRemoteAdapter.framework"
if [ -d "${NESTED_FW}" ]; then
  echo "Signing nested framework: ${NESTED_FW}"
  codesign "${SIGN_ARGS[@]}" --deep "${NESTED_FW}"
fi

# 2. Sign outer application bundle with entitlements.
echo "Signing app bundle: ${APP_PATH} (identity: ${IDENTITY})"
codesign "${SIGN_ARGS[@]}" --entitlements "${ENTITLEMENTS}" "${APP_PATH}"

# 3. Verify signature structure.
codesign --verify --deep --strict --verbose=2 "${APP_PATH}"
echo "Signature verified."
