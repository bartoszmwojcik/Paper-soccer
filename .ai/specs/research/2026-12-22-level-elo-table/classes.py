#!/usr/bin/env python3
"""D3 of the opening confirmation (E50-S01b, #274; reused by E50-S01d, #278): how many different games a
tournament file holds, by the proxy of S01 (#267).

A class is (the id playing First, the winner, the complete moves). Prints the
number of games and classes, the largest classes and their share, and the
deep side's share of the classes counted once (each class one game; a game cut
off counts half), with its Elo. Standard library only.

usage: python3 classes.py oc.csv [DEEP_ID]
"""
import csv
import math
import sys
from collections import Counter


def main():
    path = sys.argv[1]
    with open(path, newline="") as f:
        rows = list(csv.DictReader(f))
    ids = sorted({r["a"] for r in rows} | {r["b"] for r in rows})
    deep = sys.argv[2] if len(sys.argv) > 2 else next(i for i in ids if "+open:" in i)
    classes = Counter((r["first"], r["winner"], int(r["moves"])) for r in rows)
    n = len(rows)
    print(f"{n} games, {len(classes)} distinct (seat, winner, length) classes")
    top = classes.most_common(5)
    for (first, winner, moves), c in top:
        seat = "deep first" if first == deep else "plain first"
        who = "deep" if winner == deep else ("none" if winner == "none" else "plain")
        print(f"  {c:4d} games ({100 * c / n:.1f}%): {seat}, {who} wins in {moves}")
    largest = top[0][1] if top else 0
    print(f"largest class: {largest} games, {100 * largest / max(1, n):.1f}% (validity (b): at most 5%: {'yes' if largest <= 0.05 * n else 'no'})")
    won = sum(1.0 if w == deep else (0.5 if w == "none" else 0.0) for (_, w, _) in classes)
    share = won / len(classes)
    elo = 400 * math.log10(share / (1 - share)) if 0 < share < 1 else float("nan")
    print(f"classes counted once: deep side wins {won:g} of {len(classes)} ({share:.3f}), about {elo:+.0f} Elo")


if __name__ == "__main__":
    main()
