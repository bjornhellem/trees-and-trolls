#!/bin/bash
# Sculpts the fighters again after a change to sculpt.cpp: tools/bake_models.sh [fighter, thing, or props]
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d); mkdir -p "$T/out"
clang++ -std=c++17 -O3 -ffast-math -o "$T/sculpt" tools/sculpt.cpp || exit 1
"$T/sculpt" "$T/out" "$1" && "${GODOT:-godot}" --headless --path . -s tools/bake_models.gd -- "$T/out" 2>&1 | grep -v "^Godot\|^$"
rm -rf "$T"; ls -lh models/*.res | awk '{print $5, $9}'
