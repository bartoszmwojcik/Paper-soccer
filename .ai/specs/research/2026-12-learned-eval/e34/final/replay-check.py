#!/usr/bin/env python3
"""The replay check of the E34 final tournament: E33's games of seeds
1002-1004, played again with this build, must have the same winner and length.

    python3 replay-check.py REPLAY.csv E33.csv ...
"""
import csv
import sys

key = lambda r: (r["a"], r["b"], r["seed"])
new = {key(r): (r["winner"], r["moves"]) for r in csv.DictReader(open(sys.argv[1]))}
old = {}
for f in sys.argv[2:]:
    for r in csv.DictReader(open(f)):
        if key(r) in new:
            old[key(r)] = (r["winner"], r["moves"])
missing = sorted(set(new) - set(old))
diff = sorted(k for k in old if old[k] != new[k])
print(f"{len(new)} games replayed, {len(old)} found in the E33 files, {len(diff)} differ, {len(missing)} not found")
for k in diff:
    print("differs:", k, "E33", old[k], "now", new[k])
for k in missing[:10]:
    print("not found:", k)
sys.exit(1 if diff or missing else 0)
