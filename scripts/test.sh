#!/usr/bin/env bash
# Menjalankan tes NailCore. Tanpa Swift terpasang, memakai image Docker resmi.
set -euo pipefail
cd "$(dirname "$0")/.."
# CommandLineTools tidak membawa plugin makro swift-testing, jadi pakai Xcode saat ada.
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
if command -v swift >/dev/null 2>&1; then
  exec swift test "$@"
fi
exec docker run --rm -v "$PWD:/w" -w /w swift:6.4 swift test "$@"
