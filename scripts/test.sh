#!/usr/bin/env bash
# Menjalankan tes NailCore. Tanpa Swift terpasang, memakai image Docker resmi.
set -euo pipefail
cd "$(dirname "$0")/.."
if command -v swift >/dev/null 2>&1; then
  exec swift test "$@"
fi
exec docker run --rm -v "$PWD:/w" -w /w swift:6.4 swift test "$@"
