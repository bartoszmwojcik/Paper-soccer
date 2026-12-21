#!/usr/bin/env python3
"""E49-S02 (#298): a match's score by seat and by game length, and the time
per move of each side (avg / median / p95, ms), from its tournament files.
Reported beside the rule, never part of it. Standard library only.

usage: python3 split.py VARIANT_ID FILE.csv ...
"""
import csv
import statistics
import sys


def main():
    var = sys.argv[1]
    rows = []
    for path in sys.argv[2:]:
        with open(path, newline="") as f:
            rows.extend(csv.DictReader(f))

    def pts(r):
        return 1.0 if r["winner"] == var else (0.5 if r["winner"] == "none" else 0.0)

    print(f"{len(rows)} games, {var}: {sum(pts(r) for r in rows):g}")
    first = [r for r in rows if r["first"] == var]
    second = [r for r in rows if r["first"] != var]
    print(f"by seat: moves first {sum(map(pts, first)):g}/{len(first)}, moves second {sum(map(pts, second)):g}/{len(second)}")
    for lo, hi in [(0, 29), (30, 44), (45, 10 ** 6)]:
        g = [r for r in rows if lo <= int(r["moves"]) <= hi]
        label = f"{lo}-{hi}" if hi < 10 ** 6 else f"{lo}+"
        if g:
            print(f"length {label}: {sum(map(pts, g)):g}/{len(g)} ({100 * sum(map(pts, g)) / len(g):.0f}%)")
    times = {}
    for r in rows:
        for side in ("a", "b"):
            ms = [int(x) for x in r[f"{side}_ms_list"].split()]
            times.setdefault(r[side], []).extend(ms)
    for who, ms in sorted(times.items()):
        ms.sort()
        print(f"time per move {who}: avg {statistics.mean(ms):.0f}, median {statistics.median(ms):.0f}, p95 {ms[int(0.95 * (len(ms) - 1))]}, moves {len(ms)}")


if __name__ == "__main__":
    main()
