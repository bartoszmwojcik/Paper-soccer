#!/usr/bin/env python3
"""Load self-play rows written by `bot-tune selfplay` (E29, spec
.ai/specs/2026-12-01-learned-eval-bot.md, S1, S2, M3).

A self-play file is gzip CSV: a header naming the columns
(seed, ply, side, seal, the features in `PaperSoccer.Features` order, result),
then one row per position. Each game is its own gzip member, which Python's
gzip module reads as one stream. The features are never recomputed here (F1).

As a script it is measurement M3: it loads the files given (an iteration
window, W = 3 in T1) and prints rows, games, bytes and the load time.

    python3 learn/load.py DATA.csv.gz [DATA.csv.gz ...]
"""

from __future__ import annotations

import gzip
import io
import os
import sys
import time

import numpy as np

FIXED = ["seed", "ply", "side", "seal"]


def load(paths: list[str]) -> tuple[list[str], int, np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
    """Rows of every file: (feature names, games with rows, seeds, seal states, features, results).

    Games are counted per file, so files that share seeds (other models or
    budgets) still count every game.

    Every file must carry the same header. Features are int32, results float32.
    """
    names: list[str] | None = None
    blocks = []
    games = 0
    for path in paths:
        with gzip.open(path, "rt", newline="") as f:
            header = f.readline().strip().split(",")
            if header[:4] != FIXED or header[-1] != "result":
                raise ValueError(f"{path}: not a self-play file (header {header[:4]} ... {header[-1:]})")
            if names is None:
                names = header[4:-1]
            elif header[4:-1] != names:
                raise ValueError(f"{path}: the features differ from {paths[0]}")
            text = f.read()
        if text.strip():
            block = np.loadtxt(io.StringIO(text), delimiter=",", dtype=np.float64, ndmin=2)
            games += len(np.unique(block[:, 0]))
            blocks.append(block)
    if names is None:
        raise ValueError("no files")
    data = np.concatenate(blocks) if blocks else np.zeros((0, len(names) + 5))
    seeds = data[:, 0].astype(np.int64)
    seal = data[:, 3].astype(np.int8)
    x = data[:, 4:-1].astype(np.int32)
    y = data[:, -1].astype(np.float32)
    return names, games, seeds, seal, x, y


def main(argv: list[str]) -> int:
    if not argv:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    t0 = time.perf_counter()
    names, games, seeds, seal, x, y = load(argv)
    dt = time.perf_counter() - t0
    size = sum(os.path.getsize(p) for p in argv)
    per_state = [int((seal == s).sum()) for s in range(4)]
    print(f"{len(argv)} files, {size} bytes, {games} games, {len(y)} rows ({len(y) / max(1, games):.1f} per game), {len(names)} features")
    print(f"rows per seal state (neither, own, attacked, both): {per_state}")
    print(f"loaded in {dt:.2f} s ({dt / max(1, games) * 1000:.2f} s per 1000 games, {size / max(1, games) * 1000 / 1e6:.2f} MB per 1000 games)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
