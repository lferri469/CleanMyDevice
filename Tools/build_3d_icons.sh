#!/bin/zsh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BLENDER="/Applications/Blender.app/Contents/MacOS/Blender"
if [[ ! -x "$BLENDER" ]]; then
  echo "Blender non trovato in $BLENDER" >&2
  exit 1
fi
"$BLENDER" -b --python "$ROOT/Tools/blender_icons_objects.py"
python3 "$ROOT/Tools/trim_icons.py" "$ROOT"
echo "Icone 3D aggiornate in Resources/web/icons"
