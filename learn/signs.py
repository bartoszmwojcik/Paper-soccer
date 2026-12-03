#!/usr/bin/env python3
"""The sanity check's first half (G3, E31-S03, #139; spec
.ai/specs/2026-12-01-learned-eval-bot.md): does a trained model know that a
sealed own goal is good and a sealed attacked goal is bad?

    python3 learn/signs.py MODEL.json DATA.csv.gz [DATA.csv.gz ...]

The seal state picks the weight set, so the knowledge is in how the sets
compare. Two things are checked, in chances to win of the side to move:

1. The same position, scored by each set: the average position of all rows
   with one sealed goal must be above one half for "own" and below one half for
   "attacked". Only its goal access differs: 0 for the sealed goal, as it is
   behind a seal, and the average of that state's rows for the open one.
2. The held-out positions themselves (never fitted on): the average chance and
   the actual result must lie on the same side, above one half for "own" and
   below for "attacked".

It also prints the weights of k, the paths to each goal, where both are open:
more paths to the own goal should count against the side to move, more to the
attacked goal for it. Exits with 1 when a check fails.
"""

from __future__ import annotations

import json
import sys

import train  # first: it sets the BLAS threads

import numpy as np

import load


def sigmoid(z):
    return 1.0 / (1.0 + np.exp(-np.clip(z, -500, 500)))


def check(model: dict, names: list[str], seeds, seal, x, y) -> tuple[bool, list[str]]:
    """(passed, the report)"""
    if model["features"] != names:
        raise ValueError("the model has other features than the data")
    logit = lambda state, v: model["sets"][state]["bias"] + v @ np.array(model["sets"][state]["weights"])
    held = train.held_out(seeds)
    ok, out = True, []

    def verdict(what: str, good: bool) -> None:
        nonlocal ok
        ok = ok and bool(good)
        out.append(f"{'pass' if good else 'FAIL'}: {what}")

    sealed = (seal == 1) | (seal == 2)
    if not sealed.any():
        raise ValueError("no position with one sealed goal")
    access = [names.index(n) for n in ("k_own", "k_attacked", "d_own", "d_attacked")]
    same = {}
    for s, state in ((1, "own"), (2, "attacked")):
        mean = x[sealed].mean(axis=0)
        # the sealed goal's are 0 in every row of the state
        mean[access] = x[seal == s][:, access].mean(axis=0) if (seal == s).any() else 0
        same[state] = float(sigmoid(logit(state, mean)))
    for state, good in (("own", same["own"] > 0.5), ("attacked", same["attacked"] < 0.5)):
        verdict(f"the average sealed position, scored as {state} goal sealed: {same[state]:.3f}", good)
    for s, state in ((1, "own"), (2, "attacked")):
        at = held & (seal == s)
        if not at.any():
            verdict(f"no held-out position with the {state} goal sealed", False)
            continue
        p, real = float(sigmoid(logit(state, x[at])).mean()), float(y[at].mean())
        good = min(p, real) > 0.5 if state == "own" else max(p, real) < 0.5
        verdict(f"{int(at.sum())} held-out positions, {state} goal sealed: model {p:.3f}, result {real:.3f}", good)
    w = dict(zip(names, model["sets"]["neither"]["weights"]))
    out.append(f"both goals open: k_own {w['k_own']:+.3f} (expected below 0), k_attacked {w['k_attacked']:+.3f} (expected above 0)")
    return ok, out


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    with open(argv[0]) as f:
        model = json.load(f)
    names, _, seeds, seal, x, y = load.load(sorted(argv[1:]))
    ok, out = check(model, names, seeds, seal, x.astype(np.float64), y)
    print("\n".join(out))
    print("the known signs are learned" if ok else "G3 FAILS: the known signs are not learned")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
