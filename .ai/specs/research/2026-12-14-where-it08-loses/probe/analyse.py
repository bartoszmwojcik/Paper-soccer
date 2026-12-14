#!/usr/bin/env python3
"""Reads clock-nodes CSVs and answers: which node budget N makes the node-count
search reach the same depth as level 5 on its 1 s clock? For each move, the
node search at N completes every iteration whose cumulative nodes are <= N (the
first always completes), so its depth is compared with the depth the clock
completed. Moves with a single iteration (one legal move or an immediate win)
are skipped. Usage: analyse.py FILE.csv..."""
import csv, sys, statistics as st

moves = []
for f in sys.argv[1:]:
    for r in csv.DictReader(open(f)):
        its = [tuple(map(int, x.split(":"))) for x in r["iterations"].replace("nothreat ", "").split()]
        moves.append((int(r["seed"]), int(r["move"]), int(r["played_depth"]), int(r["played_nodes"]), int(r["played_ms"]), its))
real = [m for m in moves if len(m[5]) > 1]
print(f"moves {len(moves)}, games {len({m[0] for m in moves})}, searched moves (more than one iteration) {len(real)}")
q = lambda v: " / ".join(f"{st.quantiles(v, n=10)[i]:,.0f}" for i in (0, 4, 8))
pn = [m[3] for m in real]
print(f"nodes of the played (last in-time) iteration p10/50/90: {q(pn)}; mean {st.mean(pn):,.0f}")
print(f"played depth p10/50/90: {q([m[2] for m in real])}")
rates = [m[3] / m[4] * 1000 for m in real if m[4] >= 100]
print(f"node rate (nodes/s, iterations >= 100 ms) p10/50/90: {q(rates)}")
print("\nnode budget N vs the clock's depth (share of searched moves where the node search is shallower / same / deeper):")
print("N          shallower  same   deeper")
for N in (75_000, 100_000, 150_000, 200_000, 300_000, 450_000, 600_000, 1_200_000):
    lo = same = hi = 0
    for _, _, d, _, _, its in real:
        dn = its[0][0]
        for depth, nodes, _ in its:
            if nodes <= N:
                dn = depth
        if dn < d:
            lo += 1
        elif dn == d:
            same += 1
        else:
            # deeper than the clock: only countable if that iteration was observed
            hi += 1
    n = len(real)
    print(f"{N:>9,}  {lo/n:8.1%}  {same/n:5.1%}  {hi/n:6.1%}")
