#!/usr/bin/env bash
# Build a signed Ad Hoc IPA for VICE LIFE (macOS only).
#
# Prerequisites (see docs/IOS_BUILD.md and docs/ENVIRONMENT.md):
#   - Xcode 16+, XcodeGen, Rust toolchain with aarch64-apple-ios target
#   - Signing material configured in Xcode (certificate + Ad Hoc provisioning
#     profile matching the bundle id com.vice-life.VICELife). Never commit these.
#
# Usage: bash scripts/build-ipa.sh [output-dir]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/dist}"
BUNDLE_ID="com.vice-life.VICELife"

echo "==> 1/6 Rust staticlib (aarch64-apple-ios)"
cargo build --release -p vice-ffi --target aarch64-apple-ios --manifest-path "$ROOT/Cargo.toml"
mkdir -p "$ROOT/apps/ios/libs"
cp "$ROOT/target/aarch64-apple-ios/release/libvice_ffi.a" "$ROOT/apps/ios/libs/"

echo "==> 2/6 Swift bindings"
cargo run --manifest-path "$ROOT/Cargo.toml" -p vice-bindgen -- generate \
  --library "$ROOT/target/aarch64-apple-ios/release/libvice_ffi.a" \
  --language swift \
  --out-dir "$ROOT/apps/ios/VICELife/Generated"

echo "==> 3/6 Xcode project"
(cd "$ROOT/apps/ios" && xcodegen generate --spec project.yml)

echo "==> 4/6 Archive"
mkdir -p "$OUT"
ARCHIVE="$OUT/VICELife.xcarchive"
xcodebuild archive \
  -project "$ROOT/apps/ios/VICELife.xcodeproj" \
  -scheme VICELife \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE" \
  -allowProvisioningUpdates \
  CODE_SIGN_STYLE=Manual \
  PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID"

echo "==> 5/6 Export options"
EXPORT_PLIST="$ROOT/scripts/exportOptions.plist"
if [[ ! -f "$EXPORT_PLIST" ]]; then
  echo "ERROR: $EXPORT_PLIST missing. Copy exportOptions.plist.example and fill"
  echo "       your team id / provisioning profile name (never commit secrets)."
  exit 1
fi

echo "==> 6/6 Export IPA"
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportOptionsPlist "$EXPORT_PLIST" \
  -exportPath "$OUT"

echo "Done: $OUT/$BUNDLE_ID.ipa"
