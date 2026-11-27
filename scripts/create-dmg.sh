#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="MT760 Companion"
VERSION="${VERSION:-1.0.0}"
DIST_DIR="${ROOT_DIR}/dist"
APP_BUNDLE="${DIST_DIR}/${APP_NAME}.app"
DMG_PATH="${DIST_DIR}/MT760-Companion-${VERSION}.dmg"
STAGING_DIR="$(mktemp -d)"

cleanup() {
    rm -rf "${STAGING_DIR}"
}
trap cleanup EXIT

if [[ ! -d "${APP_BUNDLE}" ]]; then
    echo "==> App bundle not found; running build-app.sh first..."
    "${ROOT_DIR}/scripts/build-app.sh"
fi

echo "==> Staging DMG contents..."
cp -R "${APP_BUNDLE}" "${STAGING_DIR}/"
ln -s /Applications "${STAGING_DIR}/Applications"

rm -f "${DMG_PATH}"
echo "==> Creating ${DMG_PATH}..."
hdiutil create \
    -volname "${APP_NAME} ${VERSION}" \
    -srcfolder "${STAGING_DIR}" \
    -ov \
    -format UDZO \
    "${DMG_PATH}"

echo "==> Created: ${DMG_PATH}"
