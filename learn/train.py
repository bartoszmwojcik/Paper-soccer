#!/usr/bin/env python3
"""Fit the linear model to self-play rows (E31-S01-T01, #145; spec
.ai/specs/2026-12-01-learned-eval-bot.md, T1-T3).

    python3 learn/train.py --iteration I --out MODEL.json --log LOG.csv \\
        [--l2 10] [--prev MODEL.json] DATA.csv.gz [DATA.csv.gz ...]

DATA is the window: the self-play files of the last W iterations (W = 3; the
loop picks them). One logistic regression per seal state with cross-entropy
and L2, by Newton's method, numpy only. A game cut off at 300 moves counts as
half a win for both sides. 10% of the games, picked by a hash of the seed, are
held out of the fit and give the held-out log-loss.

The penalty is l2/2 times the squared length of the weights over standardised
features (never the bias), against the summed cross-entropy. So it matters in
the rare seal states and hardly at all in the common one. A state without rows
keeps the set of --prev (zeros without one).

Writes the model file the engine reads (`PaperSoccer.Learned`, M3) and one line
in the log, which is created with its header. A line of the same iteration is
replaced. The same files give the same bytes: the rows are put in seed order
first and the numbers are rounded to ten digits. Rows outside the training
seeds (100000-499999, S3) are refused, so control, gate and measurement games
can never be trained on.
"""

from __future__ import annotations

import os

# one BLAS thread: the sums, and so the model, do not depend on the core count
for _v in ("OPENBLAS_NUM_THREADS", "OMP_NUM_THREADS", "MKL_NUM_THREADS"):
    os.environ[_v] = "1"

import argparse
import csv
import json
import sys

import numpy as np

import load

STATES = ["neither", "own", "attacked", "both"]  # by the CSV's seal column
TRAIN_FIRST, TRAIN_LAST = 100000, 499999  # S3: 100000 + 10000 i + j, i < 40
HELD_OUT = 10  # one game in ten
LOG_HEADER = (
    ["iteration", "games", "rows"]
    + [f"rows_{s}" for s in STATES]
    + ["train_log_loss", "held_log_loss"]
    + [f"norm_{s}" for s in STATES]
    + ["l2", "seeds"]
)


def held_out(seeds: np.ndarray) -> np.ndarray:
    """Which rows belong to held-out games: a fixed hash of the seed. Not the
    seed modulo ten: the openings are chosen by the seed modulo small numbers."""
    h = seeds.astype(np.uint64) * np.uint64(0x9E3779B97F4A7C15)
    h ^= h >> np.uint64(32)
    h *= np.uint64(0xBF58476D1CE4E5B9)
    h ^= h >> np.uint64(29)
    return h % np.uint64(HELD_OUT) == 0


def log_loss(z: np.ndarray, y: np.ndarray) -> float:
    """The summed cross-entropy of the logits z against the results y."""
    return float(np.sum(np.logaddexp(0.0, z) - y * z))


def fit(x: np.ndarray, y: np.ndarray, l2: float) -> tuple[float, np.ndarray, float]:
    """The L2 logistic regression of y on x: (bias, weights for the raw
    features, the length of the standardised weights). A feature that is
    constant in x gets weight 0."""
    mean, sd = x.mean(axis=0), x.std(axis=0)
    live = sd > 1e-9
    a = np.column_stack([np.ones(len(y)), (x[:, live] - mean[live]) / sd[live]])
    pen = np.full(a.shape[1], l2)
    pen[0] = 1e-6  # only so that a state with one result only stays finite

    def loss(w: np.ndarray) -> float:
        return log_loss(a @ w, y) + 0.5 * float(np.sum(pen * w * w))

    w = np.zeros(a.shape[1])
    now = loss(w)
    for _ in range(100):
        p = 1.0 / (1.0 + np.exp(-np.clip(a @ w, -500, 500)))
        grad = a.T @ (p - y) + pen * w
        hess = (a * (p * (1 - p))[:, None]).T @ a + np.diag(pen)
        step = np.linalg.solve(hess, grad)
        t = 1.0
        while (new := loss(w - t * step)) > now and t > 1e-10:
            t /= 2
        if new >= now:
            break
        w, gain, now = w - t * step, now - new, new
        if gain < 1e-12 * max(1.0, now):
            break
    weights = np.zeros(x.shape[1])
    weights[live] = w[1:] / sd[live]
    return float(w[0] - weights @ mean), weights, float(np.linalg.norm(w[1:]))


def tidy(v: float) -> float:
    return float(f"{v:.10g}") + 0.0  # + 0.0 turns -0 into 0


def train(paths: list[str], iteration: int, l2: float, prev: dict | None) -> tuple[dict, list]:
    """(the model as JSON, the log line)"""
    names, games, seeds, seal, x, y = load.load(sorted(paths))
    if len(y) == 0:
        raise ValueError("no rows to train on")
    if seeds.min() < TRAIN_FIRST or seeds.max() > TRAIN_LAST:
        bad = sorted(set(seeds[(seeds < TRAIN_FIRST) | (seeds > TRAIN_LAST)].tolist()))
        raise ValueError(f"seeds outside the training range {TRAIN_FIRST}-{TRAIN_LAST}: {bad[:5]} (S3)")
    if prev is not None and prev["features"] != names:
        raise ValueError("the previous model has other features than the data")
    order = np.argsort(seeds, kind="stable")  # the files' split does not matter
    seeds, seal, x, y = seeds[order], seal[order], x[order].astype(np.float64), y[order].astype(np.float64)
    held = held_out(seeds)
    sets, norms, rows = {}, [], []
    loss = {True: 0.0, False: 0.0}
    for s, state in enumerate(STATES):
        here = seal == s
        rows.append(int(here.sum()))
        fitted = here & ~held
        if fitted.any():
            bias, weights, norm = fit(x[fitted], y[fitted], l2)
        elif prev is not None:
            old = prev["sets"][state]
            bias, weights, norm = old["bias"], np.array(old["weights"], dtype=np.float64), float("nan")
        else:
            bias, weights, norm = 0.0, np.zeros(len(names)), 0.0
        bias, weights = tidy(bias), [tidy(w) for w in weights]
        sets[state] = {"bias": bias, "weights": weights}
        norms.append(norm)
        # the losses of the model as written
        for part in (True, False):
            at = here & (held == part)
            loss[part] += log_loss(bias + x[at] @ np.array(weights), y[at])
    mean = {part: loss[part] / n if (n := int((held == part).sum())) else None for part in (True, False)}
    ranges = describe(seeds)
    model = {
        "format": 1,
        "features": names,
        "sets": sets,
        "training": {"iteration": iteration, "seeds": ranges, "log_loss": None if mean[True] is None else tidy(mean[True])},
    }
    num = lambda v: "" if v is None or v != v else f"{v:.5f}"
    line = [iteration, games, len(y), *rows, num(mean[False]), num(mean[True]), *map(num, norms), f"{l2:g}", ranges]
    return model, line


def describe(seeds: np.ndarray) -> str:
    """The seeds by iteration block of 10000, e.g. `100000-104999 110001-114998`."""
    out = []
    for block in np.unique(seeds // 10000):
        s = seeds[seeds // 10000 == block]
        out.append(f"{s.min()}-{s.max()}")
    return " ".join(out)


def replace_file(path: str, text: str) -> None:
    """Through a rename, so a kill never leaves half a file."""
    with open(path + ".tmp", "w", newline="") as f:
        f.write(text)
    os.replace(path + ".tmp", path)


def write_log(path: str, line: list) -> None:
    rows = []
    if os.path.exists(path):
        with open(path, newline="") as f:
            rows = list(csv.reader(f))
        if not rows or rows[0] != LOG_HEADER:
            raise ValueError(f"{path}: not a training log")
        rows = [r for r in rows[1:] if r[0] != str(line[0])]
    rows.append([str(v) for v in line])
    rows.sort(key=lambda r: int(r[0]))
    replace_file(path, "".join(",".join(r) + "\n" for r in [LOG_HEADER, *rows]))


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description="Fit the linear model to self-play rows.")
    ap.add_argument("data", nargs="+")
    ap.add_argument("--iteration", type=int, required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--log", required=True)
    ap.add_argument("--l2", type=float, default=10.0)
    ap.add_argument("--prev")
    o = ap.parse_args(argv)
    if not o.l2 > 0:
        ap.error("--l2 must be positive")
    try:
        prev = None
        if o.prev:
            with open(o.prev) as f:
                prev = json.load(f)
        model, line = train(o.data, o.iteration, o.l2, prev)
        write_log(o.log, line)
        replace_file(o.out, json.dumps(model, allow_nan=False) + "\n")
    except ValueError as e:
        print(f"train.py: {e}", file=sys.stderr)
        return 1
    print(", ".join(f"{k} {v}" for k, v in zip(LOG_HEADER, line)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
