#!/usr/bin/env python3
"""The summary of E49-S02's blind-spot diagnostic (#298): reads the files of
`bot-tune blindspots` (PaperSoccer.BlindSpots) and prints how often the
deeper search's move differs from the move level 5 played, and, among those,
how often its refutation of the move played sat at rank >= 4 of the old
`evaluate` order (subject to late-move reductions at an inner node; a
refutation that scores at once is left out, the generator returns it alone),
its own move's rank at the root (the root has no reductions; for reference
only), how far the deeper search reached, how often `soFirst` had dropped the leaf threat check, and how often
each search variant changes the move or finds the deeper one. Standard
library only.

usage: python3 probe.py p-*.csv
"""
import csv
import sys

WIN = 1000000
MATE = WIN - 10000  # Search.isMate: beyond this a score is a win or a loss


def lost(v):
    return v is not None and v < -MATE


def num(x):
    return int(x) if x != "" else None


def pct(a, b):
    return f"{a}/{b} ({100.0 * a / b:.0f}%)" if b else f"{a}/0"


def main():
    rows = []
    for path in sys.argv[1:]:
        with open(path, newline="") as f:
            rows.extend(csv.DictReader(f))
    n = len(rows)
    if n == 0:
        print("no rows")
        return
    print(f"{n} positions (the 500k side's last moves of its lost games)")
    print(f"replayed to the move played:        {pct(sum(r['replayed'] == '1' for r in rows), n)}")
    print(f"first iteration passed soFirst:     {pct(sum(r['first_cut'] == '1' for r in rows), n)}")
    depths = sorted(int(r["depth"]) for r in rows)
    print(f"500k depth: median {depths[n // 2]}, >= 4 in {pct(sum(d >= 4 for d in depths), n)}")
    deeper = sorted(int(r["deep_depth"]) for r in rows)
    print(f"deep depth: median {deeper[n // 2]}, deeper than 500k in {pct(sum(int(r['deep_depth']) > int(r['depth']) for r in rows), n)}")
    lost_already = [r for r in rows if lost(num(r["deep_score"]))]
    print(f"deep search: proven loss whatever is played: {pct(len(lost_already), n)}")

    groups = [
        ("differ", [r for r in rows if r["differ"] == "1"]),
        ("differ, deep not lost", [r for r in rows if r["differ"] == "1" and not lost(num(r["deep_score"]))]),
        (
            "proven blunder",
            [r for r in rows if r["differ"] == "1" and not lost(num(r["deep_score"])) and lost(num(r["played_value"]))],
        ),
    ]
    groups.append(("proven blunder, deep deeper", [r for r in groups[2][1] if int(r["deep_depth"]) > int(r["depth"])]))
    print()
    print("| group | positions | refutation rank >= 4 | ... and 500k depth >= 4 | refutation scores at once | deep move rank >= 4 (root, no LMR) | soFirst fired | +lmr:off changes / finds deep | +order:leaf changes / finds deep |")
    print("|---|---|---|---|---|---|---|---|---|")
    for name, g in groups:
        k = len(g)
        with_ref = [r for r in g if r["ref_rank"] != "" and r["ref_wins"] != "1"]
        ref4 = [r for r in with_ref if int(r["ref_rank"]) >= 4]
        ref4d = [r for r in ref4 if int(r["depth"]) >= 4]
        wins = sum(r["ref_wins"] == "1" for r in g)
        deep4 = sum(r["deep_rank"] != "" and int(r["deep_rank"]) >= 4 for r in g)
        cut = sum(r["first_cut"] == "1" for r in g)
        nc = sum(r["nolmr_changes"] == "1" for r in g)
        nd = sum(r["nolmr_deep"] == "1" for r in g)
        lc = sum(r["leaforder_changes"] == "1" for r in g)
        ld = sum(r["leaforder_deep"] == "1" for r in g)
        print(
            f"| {name} | {k} | {pct(len(ref4), len(with_ref))} | {pct(len(ref4d), len(with_ref))} | {pct(wins, k)}"
            f" | {pct(deep4, k)} | {pct(cut, k)} | {pct(nc, k)} / {pct(nd, k)} | {pct(lc, k)} / {pct(ld, k)} |"
        )
    print()
    print("ranks of the refutation by evaluate (all differing positions with one that does not score at once):")
    ranks = [int(r["ref_rank"]) for r in groups[0][1] if r["ref_rank"] != "" and r["ref_wins"] != "1"]
    for lo, hi in [(1, 1), (2, 3), (4, 10), (11, 50), (51, 10 ** 9)]:
        print(f"  {lo}-{hi if hi < 10 ** 9 else '...'}: {sum(lo <= x <= hi for x in ranks)}")
    leaf = [int(r["ref_rank_leaf"]) for r in groups[0][1] if r["ref_rank_leaf"] != "" and r["ref_wins"] != "1"]
    print(f"refutation rank >= 4 by the MLP instead: {pct(sum(x >= 4 for x in leaf), len(leaf))}")


if __name__ == "__main__":
    main()
