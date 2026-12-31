#!/bin/bash
# All tests in two rounds, so they do not crowd the computer: rules, feel, maps and LAN games, then balance.
cd "$(dirname "$0")/.." || exit 1
G=${GODOT:-godot}; L=$(mktemp -d); fail=0
"$G" --headless --path . --import >/dev/null 2>&1
suite() { "$G" --headless --fixed-fps 60 --quit-after 400000 --path . tests/suite.tscn -- --fresh "$@"; }
lan() {
  local n=2 P=$((27990 + $1)) c=() r=0; [ "$1" = 0 ] && n=4
  "$G" --headless --path . -- --fresh --host --port=$P --mode=$(($1 % 4 == 3 ? 3 : $1 % 3)) --map=$(($1 == 3 ? 6 : $1 % 3 + 2)) --size=4 --check=host --expect=$n $([ $1 = 4 ] && echo --go=1 --late --over=12 || echo --go=$n) --time=17 2>&1 & local h=$!
  sleep 1.5
  for i in $(seq 2 $n); do "$G" --headless --path . -- --fresh --join=127.0.0.1:$P --name=P$i --fighter=1 --check=client --expect=$n $([ $1 = 4 ] && echo --over=0) --time=12 2>&1 & c+=($!); done
  for p in "${c[@]}" $h; do wait $p || r=1; done
  return $r
}
suite >"$L/rules" 2>&1 & jobs_=($!)
"$G" --headless --fixed-fps 60 --quit-after 8000 --path . tests/feel.tscn -- --fresh >"$L/feel" 2>&1 & jobs_+=($!)
"$G" --headless --path . tests/update.tscn -- --fresh >"$L/update" 2>&1 & jobs_+=($!)
for m in 1 2 3 4 6; do suite --maps=$m >"$L/map$m" 2>&1 & jobs_+=($!); done
for m in 0 1 2 3 4; do lan $m >"$L/lan$m" 2>&1 & jobs_+=($!); done
(sleep 4; "$G" --headless --path . tests/find.tscn -- --fresh) >"$L/find" 2>&1 & jobs_+=($!)
for j in "${jobs_[@]}"; do wait $j || fail=1; done
jobs_=()
for i in 0 1 2 3 4 5; do suite --part=$i --duels=${DUELS:-24} --seed=$((i + 1)) >"$L/bal$i" 2>&1 & jobs_+=($!); done
for j in "${jobs_[@]}"; do wait $j || fail=1; done
grep -hE "ok  |FAIL" "$L/rules" "$L/feel" "$L/update" "$L"/map?
grep -E "PASS|FAIL" "$L/find"
for m in 0 1 2 3 4; do echo "LAN game $m"; grep -E "PASS|FAIL" "$L/lan$m"; done
grep -h "SCRIPT ERROR" -A3 "$L"/* && fail=1
python3 -I tests/table.py data/fighters.json "$L"/bal? || fail=1
[ $fail = 0 ] && echo "ALL PASSED" || echo "SOMETHING FAILED (logs in $L)"
exit $fail
