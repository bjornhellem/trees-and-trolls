"""Adds up the bot duels: python3 tests/table.py fighters.json parts..."""
import json, sys
F = [f["name"] for f in json.load(open(sys.argv[1]))]
win = {}; secs = games = 0
for p in sys.argv[2:]:
    for l in open(p):
        if l.startswith("duels"):
            x, y, a, b, t = map(int, l.split()[1:])
            win[x, y], win[y, x] = a / (a + b), b / (a + b); secs += t; games += a + b
n = len(F); bad = len(win) != n * (n - 1)
for x in range(n):
    r = [win.get((x, y)) for y in range(n)]
    m = sum(v for v in r if v is not None) / (n - 1)
    bad |= not .33 <= m <= .67
    print(f"{F[x]:15}{m:5.0%}   " + " ".join("  - " if v is None else f"{v:4.0%}" for v in r))
print(f"{games} bot duels, {secs / max(1, games):.0f} s each"); print("FAIL  balance" if bad else "ok    everyone wins between 33 and 67 percent")
sys.exit(bad)
