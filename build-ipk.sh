#!/usr/bin/env bash
# Local build of the webOS .ipk (needs Node 18+ and internet).
set -euo pipefail
cd "$(dirname "$0")/my-cast-tv"
node setup_assets.js
test "$(wc -c < app/qrcode.min.js)" -gt 2000
command -v ares-package >/dev/null || npm install -g @webos-tools/cli
mkdir -p dist
ares-package ./app ./service -o ./dist
ls -la dist
