#!/usr/bin/env python3
"""Extra targets on the it08 window (E45-S02, #236; research note README.md in
this folder).

    python3 extra.py prepare DATA.npz DIR [DIR ...] [--check CACHE.npz]
    python3 extra.py fit DATA.npz START.json LAMBDA OUTDIR [--iteration 8] [--epochs 30]
    python3 extra.py report DATA.npz OUTDIR --early205 PLAYOUTS.csv POSITIONS.txt [--forced SCORE200K.csv] \\
        --ranking PLAYOUTS.csv NAME=SCORES.csv [...] [--boot 2000] [--json OUT.json]

- prepare: the saved self-play rows of the directories (each one data
  iteration's chunk files), identical games kept once under the lowest seed
  and the split of #204 (matrix_compare.split: test the loop's held-out
  tenth, validation the next tenth). The rows must alternate sides within a
  game (train_mlp.extra_targets checks it). With --check, the games are
  those of #204's cache (its duplicates were identical in the node matrix
  too, so in their moves) and every row must equal it (seed, seal, features,
  result, part); without it, matrix_compare.dedupe on the saved columns.
- fit: train_mlp.fit on the train and validation rows (the epoch chosen by
  the validation log-loss of the value), the extra targets at weight LAMBDA
  (0: none, today's fit). Writes OUTDIR/model-L{LAMBDA}.json (the format 2
  file the engine loads), pred-L{LAMBDA}.npz (the logit of every row) and
  fit-L{LAMBDA}.json.
- report: the measures of the note, for every pred-*.npz in OUTDIR against
  L0, and the verdict of its decision rule.

Uses the repository's learn/ (LEARN, default four levels up) and torch for
fit only.
"""

from __future__ import annotations

import os

for _v in ("OPENBLAS_NUM_THREADS", "OMP_NUM_THREADS", "MKL_NUM_THREADS"):
    os.environ[_v] = "1"

import argparse
import csv
import glob
import gzip
import io
import json
import sys
import time
from pathlib import Path

import numpy as np

sys.path.insert(0, os.environ.get("LEARN") or str(Path(__file__).resolve().parents[4] / "learn"))

import early_positions as ep  # noqa: E402
import matrix_compare as mc  # noqa: E402
import mlp  # noqa: E402
import train  # noqa: E402

NF = mlp.FEATURE_COUNT
L2 = 10.0
MARGIN = 0.00283  # #204: a third of the linear-to-MLP gap, roughly 35 Elo
EARLY = 20  # k 0-19: #205's early group


def read(paths: list[str]) -> np.ndarray:
    """seed, ply, side, seal, the 15 features, the result doubled (0, 1, 2)."""
    want = ["seed", "ply", "side", "seal", *mlp.FEATURES, "result"]
    blocks = []
    for path in paths:
        with gzip.open(path, "rt", newline="") as f:
            if f.readline().strip().split(",") != want:
                raise ValueError(f"{path}: not a self-play file of these features")
            text = f.read()
        if text.strip():
            a = np.loadtxt(io.StringIO(text), delimiter=",", dtype=np.float64, ndmin=2)
            a[:, -1] *= 2
            blocks.append(np.rint(a).astype(np.int64))
    return np.concatenate(blocks)


def prepare(out: str, dirs: list[str], check: str | None) -> dict:
    import train_mlp  # the targets' check; torch is imported but not used

    paths = [p for d in dirs for p in sorted(glob.glob(os.path.join(d, "*.csv.gz")))]
    rows = read(paths)
    games = len(np.unique(rows[:, 0]))
    rows = rows[np.argsort(rows[:, 0], kind="stable")]
    # the saved rows hold no moves, so games equal in every saved column but
    # different in their moves look identical here; reported only
    _, feature_dups = mc.dedupe(rows)
    if check:
        # #204's games: its duplicates were identical in the node matrix too,
        # that is in their moves; every row must equal its cache
        c = mc.load_cache(check)
        rows = rows[np.isin(rows[:, 0], c["seed"])]
    else:
        rows, _ = mc.dedupe(rows)
    seeds, side, seal = rows[:, 0], rows[:, 2], rows[:, 3]
    x = rows[:, 4 : 4 + NF]
    cls, _ = train_mlp.extra_targets(seeds, seal, x, side=side)  # refuses rows that do not alternate
    part = mc.split(seeds)
    res = {
        "files": len(paths),
        "games": games,
        "duplicates_dropped": games - len(np.unique(seeds)),
        "identical_in_the_saved_columns": feature_dups,
        "rows": len(rows),
        "games_by_part": {n: int(len(np.unique(seeds[part == k]))) for k, n in enumerate(["train", "validation", "test"])},
        "rows_by_part": {n: int((part == k).sum()) for k, n in enumerate(["train", "validation", "test"])},
        "targets_present": {f"{t}_h{h}": float((cls[:, 3 * j + i] >= 0).mean()) for j, h in enumerate((2, 6)) for i, t in enumerate(("k_own", "k_attacked", "seal"))},
    }
    if check:
        same = all(np.array_equal(a, b) for a, b in ((c["seed"], seeds), (c["seal"], seal), (c["x"], x), (c["y2"], rows[:, -1]), (c["part"], part)))
        res["equals_204_cache"] = bool(same)
        if not same:
            raise ValueError(f"the rows differ from {check}")
    np.savez_compressed(out, seed=seeds, ply=rows[:, 1], side=side, seal=seal.astype(np.int8), x=x.astype(np.int16), y2=rows[:, -1].astype(np.int8), part=part)
    return res


def load(path: str) -> dict:
    with np.load(path) as z:
        d = {k: z[k] for k in z.files}
    d["y"] = d["y2"].astype(np.float64) / 2
    return d


def name_of(lam: float) -> str:
    return f"L{lam:g}"


def fit(data: str, start_path: str, lam: float, outdir: str, iteration: int, epochs: int) -> dict:
    import train_mlp

    d = load(data)
    with open(start_path) as f:
        start = json.load(f)
    mlp.check(start)
    seeds, seal, x, y, part = d["seed"], d["seal"].astype(np.int64), d["x"].astype(np.float64), d["y"], d["part"]
    cls, left = train_mlp.extra_targets(seeds, seal, x)
    m = part != 2  # the test games are never seen
    t0 = time.monotonic()
    model, epoch = train_mlp.fit(start, seal[m], x[m], y[m], part[m] == 1, iteration, L2, epochs, (cls[m], left[m]), lam)
    secs = time.monotonic() - t0
    sets, layers = model.export()
    name = name_of(lam)
    out = {
        "format": mlp.FORMAT,
        "features": mlp.FEATURES,
        "sets": sets,
        "layers": layers,
        "training": {"iteration": iteration, "seeds": f"it06-it08 of mlp-a, duplicates dropped, test held out; extra targets lambda {lam:g}", "log_loss": None},
    }
    z = mlp.logits(out, seal, x)
    loss = mc.row_loss(z, y)
    out["training"]["log_loss"] = train.tidy(float(loss[part == 1].mean()))
    os.makedirs(outdir, exist_ok=True)
    train.replace_file(os.path.join(outdir, f"model-{name}.json"), json.dumps(out, allow_nan=False) + "\n")
    np.savez(os.path.join(outdir, f"pred-{name}.npz"), name=name, z=z, epoch=epoch, curve=np.array(model.curve))
    res = {
        "name": name,
        "lambda": lam,
        "epoch": epoch,
        "seconds": round(secs),
        "validation": float(loss[part == 1].mean()),
        "test": float(loss[part == 2].mean()),
        "validation_curve": model.curve,
        "extra_validation_losses": model.extra_held,
        "extra_loss_names": [f"{t}_h{h}" for h in (2, 6) for t in ("k_own", "k_attacked", "seal")] + ["moves_left"],
    }
    train.replace_file(os.path.join(outdir, f"fit-{name}.json"), json.dumps(res, indent=1) + "\n")
    return res


def early205(d: dict, preds: dict[str, np.ndarray], playouts: str, positions: str, boot: int, forced: str | None = None) -> dict:
    """#205's numbers for each model: on the sampled positions, the correlation
    of the model's win probability with the playouts' win rate (BotFirst) and
    its mean distance from 50%, per group, as early_positions.report gives them
    for A128. With `forced` (step 0's score-200k.csv), the same on the
    positions its search did not prove forced (reported as step 0 did)."""
    gid, k, _ = ep.game_index(d["seed"])
    at = {(int(s), int(kk)): i for i, (s, kk) in enumerate(zip(d["seed"], k))}
    pos = [line.strip().split(",") for line in open(positions) if line.strip()]
    rows_at = []
    for s, kk, _g in pos:
        if (int(s), int(kk)) not in at:
            raise ValueError(f"#205 position {s},{kk} is not in the rows")
        rows_at.append(at[(int(s), int(kk))])
    with open(playouts, newline="") as f:
        rows = list(csv.DictReader(f))
    wr = ep.win_rates(rows)
    proved = set()
    if forced:
        with open(forced, newline="") as f:
            proved = {(int(r["seed"]), int(r["k"])) for r in csv.DictReader(f) if r["forced"] == "1"}
    out = {}
    for name, z in preds.items():
        p = 1 / (1 + np.exp(-z[rows_at]))
        meta = {"seed": np.array([int(a[0]) for a in pos]), "k": np.array([int(a[1]) for a in pos]), "p": p}
        r = ep.report(rows, meta, boot)
        out[name] = {
            g: {
                "positions": r[g]["positions"],
                "correlation": r[g]["a128_correlation"],
                "correlation_interval": r[g]["a128_correlation_interval"],
                "mean_abs_prediction": r[g]["a128_mean_abs_prediction"],
            }
            for g in ep.GROUPS
            if g in r
        }
        if forced:
            for g in ep.GROUPS:
                at_g = [i for i, a in enumerate(pos) if a[2] == g and (int(a[0]), int(a[1])) not in proved]
                w = np.array([wr[(int(pos[i][0]), int(pos[i][1]))][1] for i in at_g])
                out[name][g]["open_positions"] = len(at_g)
                out[name][g]["correlation_without_forced"] = ep.corr(p[at_g], w)
                out[name][g]["mean_abs_without_forced"] = float(np.mean(np.abs(p[at_g] - 0.5))) if at_g else None
    return out


def verdict(d: dict, losses: dict[str, np.ndarray], fits: dict[str, dict], boot: int) -> dict:
    """The decision rule of the note: the lambda > 0 with the lowest validation
    log-loss against L0 on the test games."""
    test = d["part"] == 2
    st = d["seed"][test]
    tried = [n for n in fits if n != "L0"]
    if "L0" not in fits or not tried:
        raise ValueError("needs L0 and at least one lambda > 0")
    chosen = min(tried, key=lambda n: fits[n]["validation"])
    c = mc.paired(st, losses["L0"][test], losses[chosen][test], boot, seed=1)
    if c["high"] < 0:
        result = "extra targets help" if c["diff"] <= -MARGIN else "extra targets help, below the control-match margin"
    elif c["low"] > 0:
        result = "extra targets hurt"
    else:
        result = "no measurable effect"
    return {"chosen": chosen, "difference": c, "margin": MARGIN, "result": result}


def report(data: str, outdir: str, e205: tuple[str, str] | None, ranking: tuple[str, list[str]] | None, boot: int,
           forced: str | None = None) -> dict:
    d = load(data)
    preds, fits = {}, {}
    for p in sorted(glob.glob(os.path.join(outdir, "pred-*.npz"))):
        with np.load(p) as z:
            preds[str(z["name"])] = z["z"]
        with open(p.replace("pred-", "fit-").replace(".npz", ".json")) as f:
            fits[str(np.load(p)["name"])] = json.load(f)
    order = sorted(preds, key=lambda n: float(n[1:]))
    y, part, seeds = d["y"], d["part"], d["seed"]
    test = part == 2
    _, k, _ = ep.game_index(seeds)
    losses = {n: mc.row_loss(preds[n], y) for n in order}
    out: dict = {
        "rows": {n: int((part == i).sum()) for i, n in enumerate(["train", "validation", "test"])},
        "games": {n: int(len(np.unique(seeds[part == i]))) for i, n in enumerate(["train", "validation", "test"])},
        "models": {},
    }
    early = test & (k < EARLY)
    for i, n in enumerate(order):
        m = {
            "lambda": fits[n]["lambda"],
            "epoch": fits[n]["epoch"],
            "validation": float(losses[n][part == 1].mean()),
            "test": float(losses[n][test].mean()),
            "test_early": float(losses[n][early].mean()),
            "extra_validation_losses": dict(zip(fits[n]["extra_loss_names"], fits[n]["extra_validation_losses"] or [])),
        }
        if n != "L0":
            m["minus_L0"] = mc.paired(seeds[test], losses["L0"][test], losses[n][test], boot, seed=10 + i)
            m["minus_L0_early"] = mc.paired(seeds[early], losses["L0"][early], losses[n][early], boot, seed=30 + i)
        out["models"][n] = m
    # what the extra losses would be without the position: each class target's
    # train frequencies, scored on the validation rows (cross-entropy), and the
    # moves left's validation variance in the train rows' standard units
    import train_mlp

    cls, left = train_mlp.extra_targets(seeds, d["seal"].astype(np.int64), d["x"].astype(np.int64))
    tr, va = part == 0, part == 1
    base = {}
    for j, nm in enumerate(fits["L0"]["extra_loss_names"][:-1]):
        c = cls[:, j]
        freq = np.bincount(c[tr & (c >= 0)], minlength=train_mlp.CLASSES) / max(int((tr & (c >= 0)).sum()), 1)
        v = c[va & (c >= 0)]
        base[nm] = float(-np.log(np.maximum(freq[v], 1e-12)).mean()) if len(v) else None
    base["moves_left"] = float(((left[va] - left[tr].mean()) ** 2).mean() / left[tr].var())
    out["extra_baselines"] = base
    out["phases"] = ep.phases({"seed": seeds, "part": part, "y": y}, {n: preds[n] for n in order})
    if e205:
        out["early205"] = early205(d, {n: preds[n] for n in order}, e205[0], e205[1], boot, forced)
    if ranking:
        with open(ranking[0], newline="") as f:
            rows = list(csv.DictReader(f))
        scores = []
        for spec in ranking[1]:
            name, sep, path = spec.partition("=")
            if not sep:
                raise ValueError(f"expected NAME=SCORES.csv, got {spec}")
            with open(path, newline="") as f:
                scores.append((name, list(csv.DictReader(f))))
        r = ep.ranking(rows, scores, 200, boot)
        r.pop("verdict", None)  # #232's rule, not this note's
        out["ranking"] = r
    out["verdict"] = verdict(d, losses, fits, boot)
    return out


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description="Extra targets on the it08 window (#236).")
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("prepare")
    p.add_argument("out")
    p.add_argument("dirs", nargs="+")
    p.add_argument("--check")
    f = sub.add_parser("fit")
    f.add_argument("data")
    f.add_argument("start")
    f.add_argument("lam", type=float)
    f.add_argument("outdir")
    f.add_argument("--iteration", type=int, default=8)
    f.add_argument("--epochs", type=int, default=30)
    r = sub.add_parser("report")
    r.add_argument("data")
    r.add_argument("outdir")
    r.add_argument("--early205", nargs=2, metavar=("PLAYOUTS", "POSITIONS"))
    r.add_argument("--forced", help="step 0's score-200k.csv: #205's numbers without its forced positions too")
    r.add_argument("--ranking", nargs="+", metavar="PLAYOUTS NAME=SCORES")
    r.add_argument("--boot", type=int, default=2000)
    r.add_argument("--json")
    o = ap.parse_args(argv)
    try:
        if o.cmd == "prepare":
            res = prepare(o.out, o.dirs, o.check)
        elif o.cmd == "fit":
            res = fit(o.data, o.start, o.lam, o.outdir, o.iteration, o.epochs)
            res = {k: v for k, v in res.items() if k != "validation_curve"}
        else:
            rk = (o.ranking[0], o.ranking[1:]) if o.ranking else None
            res = report(o.data, o.outdir, tuple(o.early205) if o.early205 else None, rk, o.boot, o.forced)
            if o.json:
                train.replace_file(o.json, json.dumps(res, indent=1) + "\n")
        print(json.dumps(res, indent=1))
    except (ValueError, KeyError) as e:
        print(f"extra.py: {e}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
