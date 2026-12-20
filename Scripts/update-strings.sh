#!/usr/bin/env zsh
# Actualiza Resources/Localizable.xcstrings con los textos del código. Conserva las traducciones que ya existen.
set -euo pipefail

REPO_ROOT="${0:A:h:h}"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "${WORK_DIR}"' EXIT

swift build --package-path "${REPO_ROOT}" --scratch-path "${WORK_DIR}/build" \
    -Xswiftc -emit-localized-strings

CATALOG="${REPO_ROOT}/Resources/Localizable.xcstrings"
[[ -f "${CATALOG}" ]] || print '{"sourceLanguage":"es","strings":{},"version":"1.0"}' > "${CATALOG}"

args=()
for file in "${WORK_DIR}"/**/*.stringsdata(N); do args+=(--stringsdata "${file}"); done
(( ${#args} )) || { print -u2 "No se extrajo ningún texto."; exit 1; }
xcrun xcstringstool sync "${CATALOG}" "${args[@]}"
