#!/usr/bin/env python3
"""Measurement 2b's cause profile: 250k's win rate at each k, averaged over
the losses (each loss weighs equally), 95% bootstrap over losses (10 000
resamples, fixed seed), against the baseline 0.335. The cause point C is the
first k whose mean is more than 5 points below the baseline with the whole
interval below it. Usage: profile.py FILE.csv..."""
import csv, sys, random
from collections import defaultdict
BASE, BAR = 0.335, 0.05
g = defaultdict(list)   # (loss, k) -> results
for f in sys.argv[1:]:
    for r in csv.DictReader(open(f)):
        g[(r["seed"] + ("a" if r["a"].endswith(":250000") else "b"), int(r["k"]))].append(float(r["result"]))
losses = sorted({l for l, _ in g})
ks = sorted({k for _, k in g})
print(f"losses {len(losses)}, games {sum(map(len, g.values()))}, ks {ks}, baseline {BASE}")
rng = random.Random(20261215)
C = None
print("k    losses  mean   95% CI          vs baseline")
for k in ks:
    per = {l: sum(v) / len(v) for (l, kk), v in g.items() if kk == k}
    ls = sorted(per)
    m = sum(per.values()) / len(per)
    boot = sorted(sum(per[rng.choice(ls)] for _ in ls) / len(ls) for _ in range(10000))
    lo, hi = boot[249], boot[9749]
    hit = m < BASE - BAR and hi < BASE
    if hit and C is None:
        C = k
    print(f"{k:<4} {len(ls):6}  {m:.3f}  {lo:.3f} … {hi:.3f}   {m-BASE:+.3f} {'*' if hit else ''}")
print(f"cause point C = {C}")
