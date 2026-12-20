#!/usr/bin/env zsh
# Crea dist/CleanOrbit-<versión>.dmg para Apple Silicon e Intel.
#
# Para distribuirlo sin avisos de macOS hace falta una cuenta de Apple Developer:
#   CODESIGN_IDENTITY="Developer ID Application: …" NOTARY_PROFILE="perfil" ./Scripts/make-dmg.sh
# El perfil se crea una vez con `xcrun notarytool store-credentials`.
set -euo pipefail

SCRIPT_DIR="${0:A:h}"
REPO_ROOT="${SCRIPT_DIR:h}"
DIST_DIR="${REPO_ROOT}/dist"
VERSION="$(plutil -extract CFBundleShortVersionString raw "${REPO_ROOT}/Resources/Info.plist")"
DMG="${DIST_DIR}/CleanOrbit-${VERSION}.dmg"
VOLUME="CleanOrbit ${VERSION}"

WORK="$(mktemp -d)"
MOUNT=""
cleanup() {
    if [[ -n "${MOUNT}" ]]; then hdiutil detach "${MOUNT}" -force -quiet || true; fi
    rm -rf "${WORK}"
}
trap cleanup EXIT

# La app se monta en una carpeta aparte para no tocar la de build/.
UNIVERSAL=1 OUT_DIR="${WORK}/app" "${SCRIPT_DIR}/build-app.sh"
APP="${WORK}/app/CleanOrbit.app"
codesign --verify --strict "${APP}"

echo "==> Creando el instalador..."
mkdir -p "${WORK}/contents" "${DIST_DIR}"
ditto "${APP}" "${WORK}/contents/CleanOrbit.app"
ln -s /Applications "${WORK}/contents/Applications"
hdiutil create -quiet -volname "${VOLUME}" -srcfolder "${WORK}/contents" -fs HFS+ -format UDRW "${WORK}/draft.dmg"

MOUNT="$(hdiutil attach "${WORK}/draft.dmg" -readwrite -noverify -noautoopen | awk -F'\t' '/\/Volumes\// {print $3}')"
# La colocación de los iconos depende de Finder. Si no se permite controlarlo, el instalador funciona igual.
osascript >/dev/null <<OSA || echo "==> Aviso: Finder no pudo colocar los iconos."
with timeout of 30 seconds
    tell application "Finder"
        set theDisk to disk "${MOUNT:t}"
        open theDisk
        set theWindow to container window of theDisk
        set current view of theWindow to icon view
        set toolbar visible of theWindow to false
        set statusbar visible of theWindow to false
        set bounds of theWindow to {300, 200, 840, 540}
        set arrangement of icon view options of theWindow to not arranged
        set icon size of icon view options of theWindow to 112
        set position of item "CleanOrbit.app" of theDisk to {140, 150}
        set position of item "Applications" of theDisk to {400, 150}
        update theDisk without registering applications
        delay 1
        close theWindow
    end tell
end timeout
OSA
rm -rf "${MOUNT}/.fseventsd" "${MOUNT}/.Trashes"
sync
hdiutil detach "${MOUNT}" -quiet || { sleep 3; hdiutil detach "${MOUNT}" -force -quiet; }
MOUNT=""

rm -f "${DMG}"
hdiutil convert -quiet "${WORK}/draft.dmg" -format ULFO -o "${DMG}"

if [[ "${CODESIGN_IDENTITY:--}" != "-" ]]; then
    codesign --sign "${CODESIGN_IDENTITY}" "${DMG}"
    if [[ -n "${NOTARY_PROFILE:-}" ]]; then
        echo "==> Enviando a Apple para su revisión automática..."
        xcrun notarytool submit "${DMG}" --keychain-profile "${NOTARY_PROFILE}" --wait
        xcrun stapler staple "${DMG}"
    fi
else
    echo "==> Sin Developer ID: macOS pedirá permiso para abrir la app si se descarga de internet."
fi

hdiutil verify -quiet "${DMG}"
(cd "${DIST_DIR}" && shasum -a 256 "${DMG:t}" > "${DMG:t}.sha256")
echo "==> Instalador creado en: ${DMG}"
