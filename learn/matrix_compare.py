#!/usr/bin/env python3
"""The offline node-matrix comparison (#204; brief
.ai/specs/briefs/2026-12-11-node-matrix-offline-comparison.md, research note
.ai/specs/research/2026-12-11-node-matrix-offline-comparison/README.md).

    python3 learn/matrix_compare.py fidelity REPLAYED.csv.gz SAVED_DIR
    python3 learn/matrix_compare.py cache OUT.npz REPLAYED.csv.gz [...]
    python3 learn/matrix_compare.py linear CACHE.npz OUT.npz
    python3 learn/matrix_compare.py fit CACHE.npz A|B|C HIDDEN OUT.npz [--epochs 30] [--no-mirror]
    python3 learn/matrix_compare.py report CACHE.npz PRED.npz [...] [--boot 2000] [--json OUT.json]

The rows are those of `bot-tune matrixrows`: the columns of a self-play file
(seed, ply, side, seal, the 15 features, result), then the ball's index and
the 99 values of the node matrix, both from the side to move's view.

- fidelity: the leading columns of a replayed file must equal, line for
  line, the saved self-play rows of the same iteration (SAVED_DIR holds its
  chunk files, read in name order).
- cache: the rows parsed once. Identical games (the same rows apart from the
  seed) are kept once, under the lowest seed, before any split.
- split, by a hash of the seed (train.held_out's): test is the loop's held-out
  tenth, validation the next tenth, the rest is fitted.
- linear: today's linear model (train.fit, one logistic regression per seal
  state on the 15 features, L2 10) fitted on the train rows.
- fit: one model, all with the same settings, those of train_mlp.py: logit =
  linear part per seal state + a network with one hidden layer (ReLU) over the
  standardised inputs and the seal state one hot. Adam 1e-3, batches of 1024,
  weight decay 1e-4 on the network's weights, L2 10 on the linear part, 30
  epochs, the epoch with the lowest validation log-loss kept. float32, one
  torch thread, fixed seeds.
    A: linear part and network on the 15 features (today's MLP at 64 units);
    B: linear part on k_own, k_attacked; network on the matrix inputs and
       k_own, k_attacked;
    C: as B with d_own, d_attacked too.
  The matrix inputs: the 99 values, the 99 bounce flags (value under 8), the
  ball one hot (99). Mirroring (default on): every train row also enters
  mirrored left to right, and a row's prediction is the mean of the logits of
  the row and its mirror. The 15 features are mirror-symmetric, so for A the
  mirror only doubles the rows.
- report: test log-loss per model, the paired differences with 95% intervals
  from a bootstrap over test games (never rows), and the verdict of the
  decision rule of the research note.

numpy for everything but `fit`, which needs torch. Tests:
learn/test_matrix_compare.py.
"""

from __future__ import annotations

import os

for _v in ("OPENBLAS_NUM_THREADS", "OMP_NUM_THREADS", "MKL_NUM_THREADS"):
    os.environ[_v] = "1"

import argparse
import glob
import gzip
import hashlib
import json
import sys
import time

import numpy as np

import mlp
import train

FEATURES = mlp.FEATURES
NF = len(FEATURES)
WIDTH, LENGTH = 8, 10  # 10x8 only (brief: no 8x8 matrix model)
COLS = WIDTH + 1
POINTS = COLS * (LENGTH + 1)  # 99
LEADING = 4 + NF + 1  # seed, ply, side, seal, features, result
K_COLS = [FEATURES.index("k_own"), FEATURES.index("k_attacked")]
D_COLS = [FEATURES.index("d_own"), FEATURES.index("d_attacked")]
MODELS = {"A": "15 features", "B": "matrix + k", "C": "matrix + k + d"}
L2 = 10.0
LR, BATCH, EPOCHS, DECAY = 1e-3, 1024, 30, 1e-4
SEED = 20261211


def header() -> list[str]:
    return ["seed", "ply", "side", "seal", *FEATURES, "result", "ball", *[f"m{i}" for i in range(POINTS)]]


# Fidelity ---------------------------------------------------------------------------------


def _lines(path: str):
    with gzip.open(path, "rt", newline="") as f:
        for line in f:
            yield line.rstrip("\n")


def fidelity(replayed: str, saved: list[str]) -> dict:
    """Compare the leading columns of a replayed file with the saved rows,
    line for line. Returns counts and the first mismatches."""
    rep = _lines(replayed)
    want = ["seed", "ply", "side", "seal", *FEATURES, "result"]
    head = next(rep).split(",")
    if head != header():
        raise ValueError(f"{replayed}: not a matrix rows file")
    saved_rows = (line for path in saved for k, line in enumerate(_lines(path)) if k > 0)
    rows = same = 0
    first: list[str] = []
    for a, b in zip_longest(rep, saved_rows):
        rows += 1
        lead = None if a is None else ",".join(a.split(",", LEADING)[:LEADING])
        if lead == b:
            same += 1
        elif len(first) < 5:
            first.append(f"row {rows}: replayed {lead!r} saved {b!r}")
    for path in saved:
        with gzip.open(path, "rt") as f:
            if f.readline().strip().split(",") != want:
                raise ValueError(f"{path}: not a self-play file of this build's features")
    return {"rows": rows, "identical": same, "mismatches": rows - same, "first": first}


def zip_longest(a, b):
    sentinel = object()
    ia, ib = iter(a), iter(b)
    while True:
        x, y = next(ia, sentinel), next(ib, sentinel)
        if x is sentinel and y is sentinel:
            return
        yield (None if x is sentinel else x), (None if y is sentinel else y)


# Rows -------------------------------------------------------------------------------------


def read_rows(paths: list[str]) -> np.ndarray:
    """Every row of the files as one int32 array; the result column (0, 0.5,
    1) is stored doubled (0, 1, 2)."""
    blocks = []
    for path in paths:
        with gzip.open(path, "rt", newline="") as f:
            head = f.readline().strip().split(",")
            if head != header():
                raise ValueError(f"{path}: not a matrix rows file (10x8)")
            text = f.read()
        if not text.strip():
            continue
        a = np.loadtxt(text.splitlines(), delimiter=",", dtype=np.float64, ndmin=2)
        a[:, LEADING - 1] *= 2
        blocks.append(np.rint(a).astype(np.int32))
    if not blocks:
        raise ValueError("no rows")
    return np.concatenate(blocks)


def dedupe(rows: np.ndarray) -> tuple[np.ndarray, int]:
    """Keep each game once (a game: the rows of one seed; identical when every
    column but the seed is equal), under its lowest seed. Returns the rows in
    seed order and the number of games dropped."""
    rows = rows[np.argsort(rows[:, 0], kind="stable")]
    seeds = rows[:, 0]
    starts = np.flatnonzero(np.r_[True, seeds[1:] != seeds[:-1]])
    ends = np.r_[starts[1:], len(rows)]
    seen, keep, dropped = set(), [], 0
    for a, b in zip(starts, ends):
        key = hashlib.sha256(np.ascontiguousarray(rows[a:b, 1:]).tobytes()).digest()
        if key in seen:
            dropped += 1
            continue
        seen.add(key)
        keep.append(np.arange(a, b))
    return rows[np.concatenate(keep)], dropped


def split(seeds: np.ndarray) -> np.ndarray:
    """0 train, 1 validation, 2 test. Test is train.held_out (the loop's
    held-out tenth); validation the next residue of the same hash."""
    h = seeds.astype(np.uint64) * np.uint64(0x9E3779B97F4A7C15)
    h ^= h >> np.uint64(32)
    h *= np.uint64(0xBF58476D1CE4E5B9)
    h ^= h >> np.uint64(29)
    r = h % np.uint64(train.HELD_OUT)
    part = np.zeros(len(seeds), dtype=np.int8)
    part[r == 1] = 1
    part[r == 0] = 2
    return part


def save_cache(out: str, paths: list[str]) -> dict:
    rows = read_rows(paths)
    n0 = len(np.unique(rows[:, 0]))
    rows, dropped = dedupe(rows)
    np.savez_compressed(
        out,
        seed=rows[:, 0].astype(np.int64),
        seal=rows[:, 3].astype(np.int8),
        x=rows[:, 4 : 4 + NF].astype(np.int16),
        y2=rows[:, LEADING - 1].astype(np.int8),
        ball=rows[:, LEADING].astype(np.int16),
        m=rows[:, LEADING + 1 :].astype(np.uint8),
        part=split(rows[:, 0]),
    )
    return {"games": n0, "duplicates_dropped": dropped, "rows": len(rows)}


def load_cache(path: str) -> dict:
    with np.load(path) as z:
        d = {k: z[k] for k in z.files}
    d["y"] = d["y2"].astype(np.float64) / 2
    return d


# Mirroring --------------------------------------------------------------------------------

MIRROR = np.array([y * COLS + (WIDTH - x) for y in range(LENGTH + 1) for x in range(COLS)])


def mirror(m: np.ndarray, ball: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """The matrix and the ball index mirrored left to right (x -> 8 - x)."""
    return m[:, MIRROR], MIRROR[ball]


# Losses and the bootstrap -----------------------------------------------------------------


def row_loss(z: np.ndarray, y: np.ndarray) -> np.ndarray:
    return np.logaddexp(0.0, z) - y * z


def per_game(seeds: np.ndarray, values: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Sums of values per game, and the rows per game, in seed order."""
    u, inv = np.unique(seeds, return_inverse=True)
    return np.bincount(inv, weights=values, minlength=len(u)), np.bincount(inv, minlength=len(u)).astype(np.float64)


def paired(seeds: np.ndarray, loss_a: np.ndarray, loss_b: np.ndarray, boot: int, seed: int = 0) -> dict:
    """The mean log-loss difference b - a per row, with a 95% interval from
    resampling games (with all their rows) with replacement."""
    diff, n = per_game(seeds, loss_b - loss_a)
    est = diff.sum() / n.sum()
    rng = np.random.default_rng(seed)
    stats = np.empty(boot)
    for k in range(boot):
        at = rng.integers(0, len(n), len(n))
        stats[k] = diff[at].sum() / n[at].sum()
    lo, hi = np.percentile(stats, [2.5, 97.5]) if boot else (np.nan, np.nan)
    return {"diff": float(est), "low": float(lo), "high": float(hi), "games": int(len(n))}


# The linear model -------------------------------------------------------------------------


def fit_linear(d: dict) -> np.ndarray:
    """train.py's model on the train rows; returns the logit of every row."""
    x, seal, y, part = d["x"].astype(np.float64), d["seal"], d["y"], d["part"]
    z = np.zeros(len(y))
    for s in range(4):
        here = seal == s
        fitted = here & (part == 0)
        if not fitted.any():
            continue
        bias, w, _ = train.fit(x[fitted], y[fitted], L2)
        z[here] = bias + x[here] @ w
    return z


# The networks (torch) ---------------------------------------------------------------------


def lin_cols(model: str) -> list[int]:
    """The features of the linear part (and, for B and C, the network's
    feature inputs next to the matrix)."""
    if model == "A":
        return list(range(NF))
    return K_COLS + (D_COLS if model == "C" else [])


def net_inputs(model: str, m: np.ndarray, ball: np.ndarray, lin: np.ndarray) -> np.ndarray:
    """The network's inputs before standardisation and the seal one hot,
    float32: A the 15 features; B and C the 99 values, the 99 bounce flags,
    the ball one hot and the k (and d) features."""
    if model == "A":
        return lin.astype(np.float32)
    onehot = np.zeros((len(ball), POINTS), dtype=np.float32)
    onehot[np.arange(len(ball)), ball] = 1
    return np.concatenate([m.astype(np.float32), (m < 8).astype(np.float32), onehot, lin.astype(np.float32)], axis=1)


def fit_net(d: dict, model: str, hidden: int, epochs: int = EPOCHS, use_mirror: bool = True, say=print) -> dict:
    """One model fitted on the train rows; the logit of every row (the mean
    over the row and its mirror with mirroring), the epoch kept and the
    validation loss by epoch (epoch 0: the start, the linear part 0)."""
    import torch

    torch.set_num_threads(1)
    torch.use_deterministic_algorithms(True)
    t = lambda a: torch.from_numpy(np.ascontiguousarray(a))
    seal, part = d["seal"].astype(np.int64), d["part"]
    lin = d["x"][:, lin_cols(model)].astype(np.float32)
    views = [(d["m"], d["ball"].astype(np.int64))]
    if use_mirror:
        mm, mb = mirror(d["m"], d["ball"])
        views.append((mm, mb.astype(np.int64)))
    tr = np.flatnonzero(part == 0)
    nl = lin.shape[1]
    # standardisation over the train rows: the linear part per seal state,
    # the network over all of them and every view (train_mlp.py)
    mu_s, sd_s = np.zeros((4, nl), np.float32), np.ones((4, nl), np.float32)
    for s in range(4):
        here = lin[tr][seal[tr] == s]
        if len(here):
            mu_s[s], sd = here.mean(0), here.std(0)
            sd_s[s] = np.where(sd > 1e-6, sd, 1.0)
    acc, acc2, cnt = 0.0, 0.0, 0
    for vm, vb in views:
        for k in range(0, len(tr), 50000):
            at = tr[k : k + 50000]
            a = net_inputs(model, vm[at], vb[at], lin[at]).astype(np.float64)
            acc, acc2, cnt = acc + a.sum(0), acc2 + (a * a).sum(0), cnt + len(a)
    mu = acc / cnt
    sd = np.sqrt(np.maximum(acc2 / cnt - mu * mu, 0.0))
    sd = np.where(sd > 1e-6, sd, 1.0).astype(np.float32)
    mu = mu.astype(np.float32)
    width = len(mu)

    class Net(torch.nn.Module):
        def __init__(self) -> None:
            super().__init__()
            torch.manual_seed(SEED)
            self.bias = torch.nn.Parameter(torch.zeros(4))
            self.v = torch.nn.Parameter(torch.zeros(4, nl))
            self.l1 = torch.nn.Linear(width + 4, hidden)
            self.l2 = torch.nn.Linear(hidden, 1)
            torch.nn.init.zeros_(self.l2.weight)
            torch.nn.init.zeros_(self.l2.bias)
            self.mu_s, self.sd_s, self.mu, self.sd = t(mu_s), t(sd_s), t(mu), t(sd)

        def forward(self, s, xl, m, b):
            a = (xl - self.mu_s[s]) / self.sd_s[s]
            linear = self.bias[s] + (a * self.v[s]).sum(1)
            if model == "A":
                xn = xl
            else:
                mf = m.float()
                xn = torch.cat([mf, (m < 8).float(), torch.nn.functional.one_hot(b, POINTS).float(), xl], 1)
            h = torch.cat([(xn - self.mu) / self.sd, torch.nn.functional.one_hot(s, 4).float()], 1)
            return linear + self.l2(torch.relu(self.l1(h)))[:, 0]

    netm = Net()
    tseal, tlin, ty = t(seal), t(lin), t(d["y"].astype(np.float32))
    tviews = [(t(vm), t(vb)) for vm, vb in views]
    # a train example: (row, view)
    ex_row = t(np.tile(tr, len(views)))
    ex_view = np.repeat(np.arange(len(views)), len(tr))
    n = len(ex_row)
    opt = torch.optim.Adam(
        [{"params": [netm.l1.weight, netm.l2.weight], "weight_decay": DECAY},
         {"params": [netm.bias, netm.v, netm.l1.bias, netm.l2.bias], "weight_decay": 0.0}],
        lr=LR,
    )  # fmt: skip
    gen = torch.Generator().manual_seed(SEED)

    def batch(rows, view: int):
        vm, vb = tviews[view]
        return netm(tseal[rows], tlin[rows], vm[rows], vb[rows])

    def logits() -> np.ndarray:
        with torch.no_grad():
            zs = []
            for v in range(len(views)):
                parts = [batch(torch.arange(k, min(k + 65536, len(ty))), v) for k in range(0, len(ty), 65536)]
                zs.append(torch.cat(parts).double().numpy())
            return np.mean(zs, axis=0)

    val = part == 1

    def val_loss(z: np.ndarray) -> float:
        return float(row_loss(z[val], d["y"][val]).mean())

    z = logits()
    best, best_epoch, best_z, curve = val_loss(z), 0, z, [val_loss(z)]
    for epoch in range(1, epochs + 1):
        t0 = time.monotonic()
        order = torch.randperm(n, generator=gen)
        for k in range(0, n, BATCH):
            at = order[k : k + BATCH]
            rows = ex_row[at]
            views_at = ex_view[at.numpy()]
            parts, ys = [], []
            for v in range(len(views)):
                sel = torch.from_numpy(np.flatnonzero(views_at == v))
                if len(sel):
                    parts.append(batch(rows[sel], v))
                    ys.append(ty[rows[sel]])
            opt.zero_grad()
            loss = torch.nn.functional.binary_cross_entropy_with_logits(torch.cat(parts), torch.cat(ys)) + L2 / (2 * n) * (netm.v**2).sum()
            loss.backward()
            opt.step()
        z = logits()
        now = val_loss(z)
        curve.append(now)
        say(f"{model}{hidden} epoch {epoch}: validation {now:.5f} ({time.monotonic() - t0:.0f} s)")
        if now < best:
            best, best_epoch, best_z = now, epoch, z
    return {"z": best_z, "epoch": best_epoch, "curve": np.array(curve)}


# The report -------------------------------------------------------------------------------


def report(d: dict, preds: dict[str, dict], boot: int) -> dict:
    """Test log-loss per model, the calibration and the comparison, and the
    verdict of the decision rule (research note, section Decision rule)."""
    seeds, y, part = d["seed"], d["y"], d["part"]
    test, val = part == 2, part == 1
    loss = {k: row_loss(p["z"], y) for k, p in preds.items()}
    out: dict = {
        "rows": {"train": int((part == 0).sum()), "validation": int(val.sum()), "test": int(test.sum())},
        "games": {name: int(len(np.unique(seeds[part == k]))) for k, name in enumerate(["train", "validation", "test"])},
        "models": {k: {"validation": float(loss[k][val].mean()), "test": float(loss[k][test].mean()), "epoch": preds[k].get("epoch")} for k in preds},
    }
    st = seeds[test]
    cmp = lambda a, b, i: paired(st, loss[a][test], loss[b][test], boot, seed=i)
    if "linear" in preds and "A64" in preds:
        cal = cmp("A64", "linear", 1)  # linear minus MLP: positive when the MLP is better
        cal["passes"] = bool(cal["low"] > 0)
        cal["margin"] = cal["diff"] / 3 if cal["passes"] else None
        out["calibration"] = cal
    best = {}
    for name in MODELS:
        sizes = [k for k in preds if k[0] == name and k[1:].isdigit()]
        if sizes:
            best[name] = min(sizes, key=lambda k: out["models"][k]["validation"])
    out["chosen"] = best
    out["per_size"] = {
        f"{x}{h}-A{h}": cmp(f"A{h}", f"{x}{h}", 10 + i)
        for i, (x, h) in enumerate((x, h) for x in "BC" for h in (64, 128))
        if f"{x}{h}" in preds and f"A{h}" in preds
    }
    if "A" in best:
        out["primary"] = {}
        for i, x in enumerate("BC"):
            if x not in best:
                continue
            c = cmp(best["A"], best[x], 20 + i)
            margin = out.get("calibration", {}).get("margin")
            c["holds"] = None if margin is None else bool(c["high"] <= margin)
            out["primary"][f"{best[x]}-{best['A']}"] = c
    return out


# Command line -----------------------------------------------------------------------------


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description="The offline node-matrix comparison.")
    sub = ap.add_subparsers(dest="cmd", required=True)
    f = sub.add_parser("fidelity")
    f.add_argument("replayed")
    f.add_argument("saved_dir")
    c = sub.add_parser("cache")
    c.add_argument("out")
    c.add_argument("files", nargs="+")
    li = sub.add_parser("linear")
    li.add_argument("cache")
    li.add_argument("out")
    fi = sub.add_parser("fit")
    fi.add_argument("cache")
    fi.add_argument("model", choices=sorted(MODELS))
    fi.add_argument("hidden", type=int)
    fi.add_argument("out")
    fi.add_argument("--epochs", type=int, default=EPOCHS)
    fi.add_argument("--no-mirror", action="store_true")
    r = sub.add_parser("report")
    r.add_argument("cache")
    r.add_argument("preds", nargs="+")
    r.add_argument("--boot", type=int, default=2000)
    r.add_argument("--json")
    o = ap.parse_args(argv)
    say = lambda s: print(s, flush=True)
    try:
        if o.cmd == "fidelity":
            saved = sorted(glob.glob(os.path.join(o.saved_dir, "*.csv.gz")))
            res = fidelity(o.replayed, saved)
            say(json.dumps(res, indent=1))
            return 0 if res["mismatches"] == 0 else 1
        if o.cmd == "cache":
            say(json.dumps(save_cache(o.out, o.files)))
        elif o.cmd == "linear":
            d = load_cache(o.cache)
            np.savez(o.out, name="linear", z=fit_linear(d), epoch=-1)
        elif o.cmd == "fit":
            d = load_cache(o.cache)
            res = fit_net(d, o.model, o.hidden, o.epochs, not o.no_mirror, say)
            np.savez(o.out, name=f"{o.model}{o.hidden}", z=res["z"], epoch=res["epoch"], curve=res["curve"])
        else:
            d = load_cache(o.cache)
            preds = {}
            for p in o.preds:
                with np.load(p) as z:
                    preds[str(z["name"])] = {"z": z["z"], "epoch": int(z["epoch"])}
            res = report(d, preds, o.boot)
            text = json.dumps(res, indent=1)
            if o.json:
                train.replace_file(o.json, text + "\n")
            say(text)
    except (ValueError, KeyError) as e:
        print(f"matrix_compare.py: {e}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
