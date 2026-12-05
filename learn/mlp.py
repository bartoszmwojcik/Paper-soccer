#!/usr/bin/env python3
"""The MLP model file of E34 (#161; spec .ai/specs/2026-12-01-learned-eval-bot.md,
E34 addendum N1-N6, V1, V2): the reference forward pass in numpy, the start
models of the two variants, and the fixture that `cabal test` checks the
Haskell forward pass against.

    python3 learn/mlp.py start zero|g3 OUT.json [--hidden 64] [--layers 1] [--seed 0] [--output-scale 0]
    python3 learn/mlp.py fixture MODEL.json OUT.csv [--rows 200] [--seed 1]
    python3 learn/mlp.py logit MODEL.json SEAL X1 ... X15

A format 2 file is a format 1 file (M3) plus `layers`: dense layers in order,
each `{"weights": [one row per output, one number per input], "bias": [...]}`.
The first layer takes 19 inputs: the 15 raw features, then the seal state one
hot (neither, own, attacked, both). ReLU follows every layer but the last,
which has one output. The logit for the side to move is the linear part of
the seal state plus the network's output (N2); the leaf score is round(1000
logit), clamped to +-100 000 (M2).

numpy only. Tests: python3 learn/test_mlp.py
"""

from __future__ import annotations

import argparse
import json
import math
import os
import sys

import numpy as np

FORMAT = 2
FEATURE_COUNT = 15
STATES = ["neither", "own", "attacked", "both"]  # by the CSV's seal column
INPUTS = FEATURE_COUNT + len(STATES)
MAX_HIDDEN, MAX_UNITS = 2, 256
HERE = os.path.dirname(os.path.abspath(__file__))
G3_FILE = os.path.join(HERE, "runs", "g3-sanity", "models", "it02.json")
FEATURES = [
    "progress", "centre", "mobility", "reply_best", "reply_average", "few_replies", "all_own_half",
    "own_goal_density", "their_goal_density", "k_own", "k_attacked", "d_own", "d_attacked", "space", "space_parity",
]  # fmt: skip
# Rough spreads of the raw features in self-play rows (E32), so the random
# hidden layer of a start model sees inputs of about unit size.
SCALE = [10, 5, 1, 10, 5, 1, 1, 5, 5, 1, 1, 5, 5, 100, 1]


class BadModel(ValueError):
    """Not a format 2 model; the message says why."""


def check(model: dict) -> list[tuple[np.ndarray, np.ndarray]]:
    """The layers as (weights out x in, bias) arrays; `BadModel` with the
    reason when the file is not a format 2 model the engine would load (N5)."""
    if model.get("format") != FORMAT:
        raise BadModel(f"model format {model.get('format')!r}, expected {FORMAT}")
    if model.get("features") != FEATURES:
        raise BadModel("the model's features differ from PaperSoccer.Features")
    for s in STATES:
        ws = model["sets"][s]
        if len(ws["weights"]) != FEATURE_COUNT:
            raise BadModel(f"the weight set {s!r} has {len(ws['weights'])} weights")
    raw = model.get("layers")
    if not isinstance(raw, list) or not 2 <= len(raw) <= MAX_HIDDEN + 1:
        raise BadModel("layers must hold one or two hidden layers and the output layer")
    layers, inputs = [], INPUTS
    for k, layer in enumerate(raw):
        try:
            w = np.array(layer["weights"], dtype=np.float64)
            b = np.array(layer["bias"], dtype=np.float64)
        except ValueError as e:
            raise BadModel(f"layer {k}: the rows differ in length, or a value is not a number ({e})") from e
        if w.ndim != 2 or w.shape[1] != inputs:
            raise BadModel(f"layer {k} takes {w.shape[-1] if w.ndim else 0} inputs, expected {inputs}")
        if b.shape != (w.shape[0],):
            raise BadModel(f"layer {k} has {b.size} biases for {w.shape[0]} outputs")
        last = k == len(raw) - 1
        if last and w.shape[0] != 1:
            raise BadModel(f"the last layer has {w.shape[0]} outputs, expected 1")
        if not last and not 1 <= w.shape[0] <= MAX_UNITS:
            raise BadModel(f"layer {k} has {w.shape[0]} units, expected 1-{MAX_UNITS}")
        if not (np.isfinite(w).all() and np.isfinite(b).all()):
            raise BadModel(f"layer {k} has a number that is not finite")
        layers.append((w, b))
        inputs = w.shape[0]
    return layers


def logits(model: dict, seal: np.ndarray, x: np.ndarray) -> np.ndarray:
    """The logit of each row (N2): seal is (n,) in 0-3, x is (n, 15) raw features."""
    layers = check(model)
    seal = np.asarray(seal, dtype=np.int64)
    x = np.asarray(x, dtype=np.float64).reshape(len(seal), FEATURE_COUNT)
    bias = np.array([model["sets"][s]["bias"] for s in STATES], dtype=np.float64)
    weights = np.array([model["sets"][s]["weights"] for s in STATES], dtype=np.float64)
    linear = bias[seal] + np.einsum("ij,ij->i", weights[seal], x)
    h = np.column_stack([x, np.eye(len(STATES))[seal]])
    for k, (w, b) in enumerate(layers):
        h = h @ w.T + b
        if k < len(layers) - 1:
            h = np.maximum(h, 0.0)
    return linear + h[:, 0]


def leaf(z: float) -> int:
    """The leaf score of a logit (M2)."""
    v = max(-100000.0, min(100000.0, 1000.0 * z))
    return int(math.floor(v + 0.5)) if v >= 0 else -int(math.floor(-v + 0.5))


def tidy(v: float) -> float:
    return float(f"{v:.10g}") + 0.0


def start(variant: str, hidden: int, nlayers: int, seed: int, output_scale: float) -> dict:
    """The start model of a variant (V1, V2): the linear part zero (a) or G3's
    sets (b); hidden layers random from the seed; the output layer
    `output_scale` times random, 0 by default, so the network adds nothing and
    the model plays exactly as its linear part."""
    if variant == "zero":
        sets = {s: {"bias": 0.0, "weights": [0.0] * FEATURE_COUNT} for s in STATES}
        source = "zero"
    elif variant == "g3":
        with open(G3_FILE) as f:
            g3 = json.load(f)
        if g3["features"] != FEATURES:
            raise BadModel("G3's features differ")
        sets = g3["sets"]
        source = "g3: " + os.path.relpath(G3_FILE, os.path.dirname(HERE))
    else:
        raise BadModel(f"unknown variant {variant!r}")
    rng = np.random.default_rng(seed)
    scale = np.array(SCALE + [1] * len(STATES), dtype=np.float64)
    layers, inputs, first = [], INPUTS, True
    for _ in range(nlayers):
        bound = 1 / math.sqrt(inputs)
        w = rng.uniform(-bound, bound, (hidden, inputs))
        if first:
            w = w / scale  # raw inputs: undo their spread
            first = False
        b = rng.uniform(-bound, bound, hidden)
        layers.append({"weights": [[tidy(v) for v in row] for row in w], "bias": [tidy(v) for v in b]})
        inputs = hidden
    bound = output_scale / math.sqrt(inputs)
    out_w = rng.uniform(-bound, bound, (1, inputs)) if output_scale else np.zeros((1, inputs))
    layers.append({"weights": [[tidy(v) for v in out_w[0]]], "bias": [0.0]})
    return {
        "format": FORMAT,
        "features": FEATURES,
        "sets": sets,
        "layers": layers,
        "training": {"iteration": 0, "seeds": f"start {source}, hidden {nlayers}x{hidden}, seed {seed}", "log_loss": None},
    }


def sample_rows(n: int, seed: int) -> tuple[np.ndarray, np.ndarray]:
    """Feature vectors in the ranges self-play produces (F1), every seal state."""
    rng = np.random.default_rng(seed)
    seal = np.arange(n) % len(STATES)
    hi = [12, 8, 1, 40, 30, 1, 1, 12, 12, 4, 4, 21, 21, 256, 2]
    lo = [-12, -8, 0, -40, -30, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    x = np.column_stack([rng.integers(a, b, n) for a, b in zip(lo, hi)])
    return seal, x


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description="The MLP model file of E34.")
    sub = ap.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("start")
    s.add_argument("variant", choices=["zero", "g3"])
    s.add_argument("out")
    s.add_argument("--hidden", type=int, default=64)
    s.add_argument("--layers", type=int, default=1, choices=[1, 2])
    s.add_argument("--seed", type=int, default=0)
    s.add_argument("--output-scale", type=float, default=0.0)
    f = sub.add_parser("fixture")
    f.add_argument("model")
    f.add_argument("out")
    f.add_argument("--rows", type=int, default=200)
    f.add_argument("--seed", type=int, default=1)
    g = sub.add_parser("logit")
    g.add_argument("model")
    g.add_argument("seal", type=int)
    g.add_argument("x", type=int, nargs=FEATURE_COUNT)
    o = ap.parse_args(argv)
    try:
        if o.cmd == "start":
            if not 1 <= o.hidden <= MAX_UNITS:
                ap.error(f"--hidden must be 1-{MAX_UNITS}")
            with open(o.out, "w") as fh:
                fh.write(json.dumps(start(o.variant, o.hidden, o.layers, o.seed, o.output_scale), allow_nan=False) + "\n")
        elif o.cmd == "fixture":
            with open(o.model) as fh:
                model = json.load(fh)
            seal, x = sample_rows(o.rows, o.seed)
            z = logits(model, seal, x)
            with open(o.out, "w") as fh:
                fh.write("seal," + ",".join(FEATURES) + ",logit\n")
                for si, xi, zi in zip(seal, x, z):
                    fh.write(f"{si}," + ",".join(str(int(v)) for v in xi) + f",{float(zi)!r}\n")
        else:
            with open(o.model) as fh:
                model = json.load(fh)
            z = float(logits(model, np.array([o.seal]), np.array([o.x]))[0])
            print(f"{z!r} {leaf(z)}")
    except (BadModel, KeyError, TypeError) as e:
        print(f"mlp.py: {e}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
