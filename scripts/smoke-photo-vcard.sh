#!/bin/zsh
set -euo pipefail

ROOT_DIR="${0:A:h:h}"
TMP_DIR="$ROOT_DIR/tmp"
OUTPUT_PATH="${1:-$TMP_DIR/smoke-photo.vcf}"
BIN_PATH="$TMP_DIR/smoke-photo-vcard"

mkdir -p "$TMP_DIR"

swiftc \
  -o "$BIN_PATH" \
  "$ROOT_DIR/ContactShare/ContactModels.swift" \
  "$ROOT_DIR/ContactShare/VCardDocument.swift" \
  "$ROOT_DIR/scripts/SmokePhotoVCardMain.swift"

"$BIN_PATH" "$OUTPUT_PATH"

echo
echo "Preview:"
sed -n '1,40p' "$OUTPUT_PATH"
