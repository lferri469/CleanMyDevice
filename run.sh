#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"
if [[ ! -d "CleanMyDevice.app" ]]; then
  ./build.sh
fi
open "CleanMyDevice.app"
