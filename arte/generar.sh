#!/bin/bash
# Rebuilds models/*.res. BLENDER must have the MPFB add-on; GODOT is the editor binary.
set -e
cd "$(dirname "$0")/.."
OUT=$(mktemp -d)
"${BLENDER:-blender}" -b --python arte/jugadores.py -- "$OUT" 2>&1 | grep -E "^(MODELO|Trace|  File|[A-Za-z]*Error)" || true
"${GODOT:-godot}" --headless --path . --script arte/empaquetar.gd -- "$OUT" 2>&1 | grep -E "guardar|ERROR|JOINTS"
rm -r "$OUT"
