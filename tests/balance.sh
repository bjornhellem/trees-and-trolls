#!/bin/bash
# Only the balance table (about half a minute): tests/balance.sh [duels per pair]
cd "$(dirname "$0")/.." || exit 1
G=${GODOT:-godot}; L=$(mktemp -d)
for i in 0 1 2 3; do "$G" --headless --fixed-fps 60 --quit-after 400000 --path . tests/suite.tscn -- --fresh --part=$i --duels=${1:-12} --seed=${SEED:-$((i + 1))} >"$L/$i" 2>&1 & done; wait
grep -h "SCRIPT ERROR" -A3 "$L"/* | head -8
python3 -I tests/table.py data/fighters.json "$L"/?
