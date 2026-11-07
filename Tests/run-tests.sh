#!/bin/zsh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

echo "==> Build"
./build.sh

echo "==> Self-test"
"$ROOT/CleanMyDevice.app/Contents/MacOS/CleanMyDevice" --self-test

echo "==> CLI JSON"
"$ROOT/CleanMyDevice.app/Contents/MacOS/CleanMyDevice" --scan-cli --json > /tmp/cleanmydevice-cli.json
python3 -m json.tool /tmp/cleanmydevice-cli.json > /dev/null

echo "==> OK"
