#!/usr/bin/env bash
# Build an UNSIGNED IPA for VICE LIFE (macOS only) to be signed later
# on-device (e.g. with Feather). No Apple account, certificate or profile
# is required.
#
# Usage: bash scripts/build-ipa.sh [output-dir]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/dist}"

echo "==> 1/5 Rust staticlib (aarch64-apple-ios)"
cargo build --release -p vice-ffi --target aarch64-apple-ios --manifest-path "$ROOT/Cargo.toml"
mkdir -p "$ROOT/apps/ios/libs"
cp "$ROOT/target/aarch64-apple-ios/release/libvice_ffi.a" "$ROOT/apps/ios/libs/"

echo "==> 2/5 Swift bindings"
cargo run --manifest-path "$ROOT/Cargo.toml" -p vice-bindgen -- generate \
  --library "$ROOT/target/aarch64-apple-ios/release/libvice_ffi.a" \
  --language swift \
  --out-dir "$ROOT/apps/ios/VICELife/Generated"

echo "==> 3/5 Xcode project"
(cd "$ROOT/apps/ios" && xcodegen generate --spec project.yml)

echo "==> 4/5 Build (unsigned)"
BUILD_DIR="$OUT/build"
rm -rf "$BUILD_DIR"
xcodebuild build \
  -project "$ROOT/apps/ios/VICELife.xcodeproj" \
  -scheme VICELife \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$BUILD_DIR" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGN_IDENTITY=- \
  CODE_SIGNING_REQUIRED=NO

echo "==> 5/5 Package IPA"
APP_PATH=$(find "$BUILD_DIR" -type d -name "VICELife.app" | head -n1)
WORK="$OUT/payload"
rm -rf "$WORK"; mkdir -p "$WORK/Payload"
cp -R "$APP_PATH" "$WORK/Payload/"
(cd "$WORK" && zip -qry "$OUT/VICELife-unsigned.ipa" Payload)
echo "Done: $OUT/VICELife-unsigned.ipa"
echo "Sign it on your device with Feather (or any signing tool)."
