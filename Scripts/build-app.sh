#!/usr/bin/env zsh
set -euo pipefail

SCRIPT_DIR="${0:A:h}"
REPO_ROOT="${SCRIPT_DIR:h}"
APP_NAME="CleanOrbit"
OUT_DIR="${OUT_DIR:-${REPO_ROOT}/build}"
APP_BUNDLE="${OUT_DIR}/${APP_NAME}.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

# Identidad opcional de Apple Developer ID (por defecto firma local ad-hoc "-")
SIGN_IDENTITY="${CODESIGN_IDENTITY:--}"

# UNIVERSAL=1 compila para Apple Silicon e Intel. Sin ella, solo para este Mac.
BUILD_ARGS=(-c release --package-path "${REPO_ROOT}" --product "${APP_NAME}")
if [[ "${UNIVERSAL:-0}" == "1" ]]; then
    BUILD_ARGS+=(--arch arm64 --arch x86_64)
fi

echo "==> Compilando ${APP_NAME} en modo Release (Swift 6)..."
swift build "${BUILD_ARGS[@]}"

BIN_PATH="$(swift build "${BUILD_ARGS[@]}" --show-bin-path)/${APP_NAME}"

echo "==> Ensamblando paquete nativo ${APP_BUNDLE}..."
rm -rf "${APP_BUNDLE}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

cp "${BIN_PATH}" "${MACOS_DIR}/${APP_NAME}"
cp "${REPO_ROOT}/Resources/Info.plist" "${CONTENTS_DIR}/Info.plist"
if [[ -f "${REPO_ROOT}/Resources/AppIcon.icns" ]]; then
    cp "${REPO_ROOT}/Resources/AppIcon.icns" "${RESOURCES_DIR}/AppIcon.icns"
fi
xcrun xcstringstool compile "${REPO_ROOT}/Resources/Localizable.xcstrings" --output-directory "${RESOURCES_DIR}"
printf "APPL????" > "${CONTENTS_DIR}/PkgInfo"

echo "==> Firmando paquete (${SIGN_IDENTITY})..."
if [[ "${SIGN_IDENTITY}" == "-" ]]; then
    codesign --force --deep --sign - "${APP_BUNDLE}"
else
    codesign --force --deep --options runtime \
        --entitlements "${REPO_ROOT}/Resources/CleanOrbit.entitlements" \
        --sign "${SIGN_IDENTITY}" "${APP_BUNDLE}"
fi

echo "==> Aplicación creada en: ${APP_BUNDLE}"
