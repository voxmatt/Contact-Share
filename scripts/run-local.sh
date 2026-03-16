#!/bin/zsh
set -euo pipefail

ROOT_DIR="${0:A:h:h}"
PROJECT_PATH="$ROOT_DIR/ContactShare.xcodeproj"

xcodebuild build \
  -project "$PROJECT_PATH" \
  -scheme "ContactShare" \
  -destination "platform=macOS"

APP_PATH="$(find "$HOME/Library/Developer/Xcode/DerivedData" -path '*ContactShare.app' -type d | sort | tail -n 1)"

if [[ -z "$APP_PATH" ]]; then
  echo "Built app not found."
  exit 1
fi

open "$APP_PATH"
