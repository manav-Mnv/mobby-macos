#!/usr/bin/env bash
set -euo pipefail

# Fetches and builds ungive/mediaremote-adapter (BSD-3-Clause) into Vendor/mediaremote-adapter/
# Run on macOS (local Mac or GitHub Actions macos-latest).

REPO_URL="${MEDIAREMOTE_ADAPTER_REPO:-https://github.com/ungive/mediaremote-adapter.git}"
REF="${MEDIAREMOTE_ADAPTER_REF:-master}"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VENDOR_DIR="${ROOT_DIR}/Vendor/mediaremote-adapter"
WORK_DIR="$(mktemp -d)"

cleanup() {
  rm -rf "${WORK_DIR}"
}
trap cleanup EXIT

echo "Cloning ${REPO_URL} (${REF})..."
git clone --depth 1 --branch "${REF}" "${REPO_URL}" "${WORK_DIR}/src"

mkdir -p "${VENDOR_DIR}"

if command -v cmake >/dev/null 2>&1; then
  echo "Building MediaRemoteAdapter.framework via CMake..."
  cmake -S "${WORK_DIR}/src" -B "${WORK_DIR}/build" -DCMAKE_BUILD_TYPE=Release
  cmake --build "${WORK_DIR}/build" --config Release
else
  echo "ERROR: cmake is required to build mediaremote-adapter (brew install cmake)." >&2
  exit 1
fi

# Locate script and built framework bundle
SCRIPT_PATH="$(find "${WORK_DIR}/src" -maxdepth 3 -name 'mediaremote-adapter.pl' | head -n 1 || true)"
FRAMEWORK_PATH="$(find "${WORK_DIR}/build" -maxdepth 4 -name 'MediaRemoteAdapter.framework' -type d | head -n 1 || true)"

if [ -z "${SCRIPT_PATH}" ] || [ -z "${FRAMEWORK_PATH}" ]; then
  echo "ERROR: Could not locate mediaremote-adapter.pl or built MediaRemoteAdapter.framework." >&2
  exit 1
fi

cp -f "${SCRIPT_PATH}" "${VENDOR_DIR}/mediaremote-adapter.pl"
chmod +x "${VENDOR_DIR}/mediaremote-adapter.pl"
rm -rf "${VENDOR_DIR}/MediaRemoteAdapter.framework"
ditto "${FRAMEWORK_PATH}" "${VENDOR_DIR}/MediaRemoteAdapter.framework"

echo "Bundled mediaremote-adapter into ${VENDOR_DIR}"
