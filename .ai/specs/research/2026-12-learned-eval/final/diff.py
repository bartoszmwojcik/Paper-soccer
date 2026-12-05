#!/usr/bin/env python3
"""Elo differences between two bots, with a 95% bootstrap interval over seeds.

    diff.py BOT OTHER [OTHER ...] -- FILE.csv ...

`bot-tune elo` gives every bot's interval against the anchor, which says little
about two bots that both played the same openings. This is the same fit
(Bradley-Terry, half a win added each way per pair that met, degenerate seeds
dropped), resampled over seeds, on the difference. Standard library only.
"""
import csv
import math
import random
import sys
from collections import Counter, defaultdict


def fit(bots, games):
    """Elo per bot from {(winner, loser): wins}."""
    n, w = Counter(), Counter()
    for (a, b), k in games.items():
        n[a, b] += k
        n[b, a] += k
        w[a] += k
    for a, b in {tuple(sorted(p)) for p in games}:
        n[a, b] += 1
        n[b, a] += 1
        w[a] += 0.5
        w[b] += 0.5
    s = dict.fromkeys(bots, 1.0)
    for _ in range(300):
        s = {a: w[a] / sum(n[a, b] / (s[a] + s[b]) for b in bots if n[a, b]) for a in bots}
        m = math.exp(sum(map(math.log, s.values())) / len(s))
        s = {a: v / m for a, v in s.items()}
    return {a: 400 * math.log10(v) for a, v in s.items()}


def main(argv):
    cut = argv.index("--")
    bot, others, files = argv[0], argv[1:cut], argv[cut + 1:]
    by_seed, long = defaultdict(Counter), set()
    for f in files:
        for r in csv.DictReader(open(f)):
            if r["winner"] == "none":
                sys.exit(f"{f}: a game cut off, not supported")
            by_seed[r["seed"]][r["winner"], r["b"] if r["winner"] == r["a"] else r["a"]] += 1
            if int(r["moves"]) > 1:
                long.add(r["seed"])
    seeds = sorted(long)
    bots = sorted({b for s in seeds for p in by_seed[s] for b in p})

    def elo(sample):
        total = Counter()
        for s in sample:
            total.update(by_seed[s])
        return fit(bots, total)

    point, rng = elo(seeds), random.Random(1)
    boots = [elo(rng.choices(seeds, k=len(seeds))) for _ in range(1000)]
    print(f"{len(seeds)} seeds, 1000 resamples")
    for o in others:
        d = sorted(b[bot] - b[o] for b in boots)
        above = sum(x > 0 for x in d) / len(d)
        print(f"{bot} - {o}: {point[bot] - point[o]:+.0f} (95% {d[25]:+.0f} to {d[974]:+.0f}), above in {above:.1%} of the resamples")


main(sys.argv[1:])
