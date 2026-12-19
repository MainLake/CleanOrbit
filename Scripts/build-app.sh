#!/usr/bin/env zsh
set -euo pipefail

SCRIPT_DIR="${0:A:h}"
REPO_ROOT="${SCRIPT_DIR:h}"
APP_NAME="CleanOrbit"
OUT_DIR="${REPO_ROOT}/build"
APP_BUNDLE="${OUT_DIR}/${APP_NAME}.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

# Identidad opcional de Apple Developer ID (por defecto firma local ad-hoc "-")
SIGN_IDENTITY="${CODESIGN_IDENTITY:--}"

echo "==> Compilando ${APP_NAME} en modo Release (Swift 6)..."
swift build -c release --package-path "${REPO_ROOT}" --product "${APP_NAME}"

BIN_PATH="$(swift build -c release --package-path "${REPO_ROOT}" --show-bin-path)/${APP_NAME}"

echo "==> Ensamblando paquete nativo ${APP_BUNDLE}..."
rm -rf "${APP_BUNDLE}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

cp "${BIN_PATH}" "${MACOS_DIR}/${APP_NAME}"
cp "${REPO_ROOT}/Resources/Info.plist" "${CONTENTS_DIR}/Info.plist"
if [[ -f "${REPO_ROOT}/Resources/AppIcon.icns" ]]; then
    cp "${REPO_ROOT}/Resources/AppIcon.icns" "${RESOURCES_DIR}/AppIcon.icns"
fi
printf "APPL????" > "${CONTENTS_DIR}/PkgInfo"

echo "==> Firmando paquete (${SIGN_IDENTITY})..."
if [[ "${SIGN_IDENTITY}" == "-" ]]; then
    codesign --force --deep --sign - "${APP_BUNDLE}"
else
    codesign --force --deep --options runtime \
        --entitlements "${REPO_ROOT}/Resources/CleanOrbit.entitlements" \
        --sign "${SIGN_IDENTITY}" "${APP_BUNDLE}"
fi

echo "==> ¡Listo! Aplicación creada en: ${APP_BUNDLE}"
