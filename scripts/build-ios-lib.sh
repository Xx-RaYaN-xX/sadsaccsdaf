#!/usr/bin/env bash
# build-ios-lib.sh — construye la libreria Rust para iOS y regenera los bindings Swift.
#
# Uso (solo macOS, desde cualquier cwd):
#   scripts/build-ios-lib.sh [target-triplet]     # por defecto aarch64-apple-ios
#
# Salidas:
#   apps/ios/libs/libvice_ffi.a
#   apps/ios/VICELife/Generated/vice_ffi.swift (+ vice_ffiFFI.h / .modulemap)
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TARGET="${1:-aarch64-apple-ios}"
LIB_NAME="libvice_ffi.a"
OUT_LIB_DIR="${REPO_ROOT}/apps/ios/libs"
GEN_DIR="${REPO_ROOT}/apps/ios/VICELife/Generated"
BUILT_LIB="${REPO_ROOT}/target/${TARGET}/release/${LIB_NAME}"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "error: este script compila para iOS y requiere macOS con Xcode." >&2
  exit 1
fi

if ! command -v cargo >/dev/null 2>&1; then
  echo "error: no se encontro cargo en PATH (instala Rust: https://rustup.rs)." >&2
  exit 1
fi

# El toolchain del destino debe estar instalado (rustup target add aarch64-apple-ios).
if ! rustup target list --installed | grep -qx "${TARGET}"; then
  echo "error: falta el toolchain '${TARGET}'. Ejecuta: rustup target add ${TARGET}" >&2
  exit 1
fi

echo "==> cargo build --release -p vice-ffi --target ${TARGET}"
cargo build --release -p vice-ffi --target "${TARGET}"

if [[ ! -f "${BUILT_LIB}" ]]; then
  echo "error: no se genero ${BUILT_LIB}" >&2
  exit 1
fi

mkdir -p "${OUT_LIB_DIR}" "${GEN_DIR}"
cp "${BUILT_LIB}" "${OUT_LIB_DIR}/${LIB_NAME}"
echo "==> copiado ${LIB_NAME} -> ${OUT_LIB_DIR}"

# vice-bindgen expone el binario uniffi-bindgen (uniffi 0.29 como libreria).
echo "==> generando bindings Swift en ${GEN_DIR}"
cargo run -p vice-bindgen -- generate \
  --library "${OUT_LIB_DIR}/${LIB_NAME}" \
  --language swift \
  --out-dir "${GEN_DIR}"

echo "==> listo. Ahora: cd apps/ios && xcodegen generate"
