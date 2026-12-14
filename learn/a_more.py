#!/usr/bin/env python3
"""A-more: model A refitted on more of the self-play games already on disk,
then with positions of other bots' games (E44, #227; research note
.ai/specs/research/2026-12-13-a-more/README.md).

    python3 learn/a_more.py cache OUT.npz BASE.npz DATA_DIR [--bots BOTROWS.csv ...]
    python3 learn/a_more.py fit CACHE.npz HIDDEN OUT.npz --iterations A-B [--bots] [--epochs 30] [--json MODEL.json]
    python3 learn/a_more.py extend CACHE.npz PRED.npz MODEL.json OUT.npz
    python3 learn/a_more.py report CACHE.npz PRED.npz [...] [--boot 2000] [--early DIR] [--ranking DIR NAME=SCORES.csv ...] [--json OUT.json]

- cache: the rows of every self-play iteration under DATA_DIR (`itNN/*.csv.gz`,
  the columns of `bot-tune selfplay`) in one file, with BASE, the cache of
  #204 (`matrix_compare.py cache` over the replayed iterations 6-8), as the
  frame: the games of iterations 6-8 are exactly BASE's (its seeds, its
  split: train, validation, test), and every saved row of them must equal
  BASE's row, else the cache stops. The other iterations' games are all
  train rows; a game identical to an earlier one (every saved column but the
  seed; earlier: a BASE game, then the lower seed) is dropped. `--bots`
  adds the rows of `bot-tune botrows` (#234): their label is the search
  score `p`, never the game's result; each game (a, b, seed) gets its own
  id from 9 000 000 on. The games of seeds ending in 0 are held out (part
  3: a test of the bot positions, reported only), the rest are train rows.
- fit: model A of #204 (matrix_compare.py's `fit ... A HIDDEN`, every
  setting the same: the linear part per seal state and one hidden layer
  over the 15 features, Adam, 30 epochs, the epoch with the lowest
  validation log-loss kept, mirroring on, so every train row counts twice),
  fitted on the train rows of the iterations A-B (and with `--bots` the bot
  rows too). Validation is always the validation tenth of iterations 6-8.
  With `--json` also the model in format 2 (learn/mlp.py: raw features), so
  `bot-tune score --static` can rank children with it.
- extend: a fit of a cache without bot rows (S01's) carried to the same
  cache with them: the bot rows come last (their ids are above every seed),
  so the fit's logits are kept and the bot rows get the model file's
  (learn/mlp.py, float64).
- report: test log-loss per model, the paired differences against the base
  of the same size (A fitted on iterations 6-8) and of S02's fit against
  its A-more, with 95% intervals from a bootstrap over test games; the same
  on the early test rows (k 0-19); log-loss by phase
  (early_positions.phases); with `--early` (#205's folder) the correlation
  and mean distance from 50% on its early and late positions
  (early_positions.report); with `--ranking` (E43's folder and the static
  scores of each model's children) the ranking tau (early_positions.ranking);
  the bot positions' held-out cross-entropy; and the verdicts of the
  research note's two decision rules.

numpy for everything but `fit`, which needs torch. Tests:
learn/test_a_more.py.
"""

from __future__ import annotations

import os

for _v in ("OPENBLAS_NUM_THREADS", "OMP_NUM_THREADS", "MKL_NUM_THREADS"):
    os.environ[_v] = "1"

import argparse
import csv
import glob
import gzip
import hashlib
import json
import re
import sys
import time

import numpy as np

import early_positions as ep
import matrix_compare as mc
import mlp
import train

FEATURES = mlp.FEATURES
NF = len(FEATURES)
SAVED = ["seed", "ply", "side", "seal", *FEATURES, "result"]
BASE_ITERATIONS = (6, 7, 8)  # #204's window, the one it08 was trained on
BOTS = 100  # the source code of the bot rows
BOT_ID = 9_000_000  # first game id of the bot rows
MARGIN = 0.00283  # #204's delta: a third of the linear-to-MLP gap, about 35 Elo
EARLY = 20  # k 0-19: the early rows of #205


# Rows ---------------------------------------------------------------------------------------


def read_selfplay(path: str) -> np.ndarray:
    """A self-play file as float64 rows (seed, ply, side, seal, features, result)."""
    with gzip.open(path, "rt", newline="") as f:
        head = f.readline().strip().split(",")
        if head != SAVED:
            raise ValueError(f"{path}: not a self-play file of this build's features")
        text = f.read()
    if not text.strip():
        return np.zeros((0, len(SAVED)))
    return np.loadtxt(text.splitlines(), delimiter=",", dtype=np.float64, ndmin=2)


def iteration_files(data_dir: str) -> dict[int, list[str]]:
    out: dict[int, list[str]] = {}
    for d in sorted(glob.glob(os.path.join(data_dir, "it[0-9][0-9]"))):
        files = sorted(glob.glob(os.path.join(d, "*.csv.gz")))
        if files:
            out[int(os.path.basename(d)[2:])] = files
    if not out:
        raise ValueError(f"{data_dir}: no itNN/*.csv.gz")
    return out


def game_keys(rows: np.ndarray) -> dict[int, bytes]:
    """Per seed, the hash of its rows without the seed column (rows sorted by seed)."""
    seeds = rows[:, 0]
    starts = np.flatnonzero(np.r_[True, seeds[1:] != seeds[:-1]])
    ends = np.r_[starts[1:], len(rows)]
    return {int(seeds[a]): hashlib.sha256(np.ascontiguousarray(rows[a:b, 1:]).tobytes()).digest() for a, b in zip(starts, ends)}


def read_bots(paths: list[str]) -> tuple[np.ndarray, list[str]]:
    """The rows of `bot-tune botrows`: (game id, ply, side, seal, features,
    label p) and the games' keys, ordered by file, then by game and ply."""
    want = ["a", "b", "seed", "ply", "side", "mover", "seal", *FEATURES, "score", "p", "forced", "result"]
    games: dict[str, int] = {}
    out = []
    for path in paths:
        with open(path, newline="") as f:
            rd = csv.reader(f)
            if next(rd) != want:
                raise ValueError(f"{path}: not a botrows file of this build's features")
            for r in rd:
                key = ",".join(r[:3])
                gid = games.setdefault(key, BOT_ID + len(games))
                # the label is the search score, never the result (#234)
                out.append([gid, int(r[3]), int(r[4]), int(r[6]), *map(int, r[7 : 7 + NF]), float(r[7 + NF + 1])])
    a = np.array(out, dtype=np.float64).reshape(-1, len(SAVED))
    a = a[np.lexsort((a[:, 1], a[:, 0]))]
    return a, sorted(games, key=games.get)


def build_cache(base: dict, files: dict[int, list[str]], bots: list[str] | None = None, say=print) -> dict:
    """The cache's arrays and a summary (see the module docstring)."""
    bseed = base["seed"]
    bgames = np.unique(bseed)
    blocks, srcs, info = [], [], {"iterations": {}}
    base_rows = None
    for it, paths in sorted(files.items()):
        t0 = time.monotonic()
        rows = np.concatenate([read_selfplay(p) for p in paths])
        rows = rows[np.argsort(rows[:, 0], kind="stable")]
        n_games = len(np.unique(rows[:, 0]))
        if it in BASE_ITERATIONS:
            keep = np.isin(rows[:, 0], bgames)
            info["iterations"][it] = {"games": n_games, "kept": int(len(np.unique(rows[keep, 0]))), "rows": int(keep.sum())}
            base_rows = rows[keep] if base_rows is None else np.concatenate([base_rows, rows[keep]])
        else:
            blocks.append(rows)
            srcs.append(np.full(len(rows), it, dtype=np.int16))
            info["iterations"][it] = {"games": n_games}
        say(f"it{it:02d}: {n_games} games, {len(rows)} rows ({time.monotonic() - t0:.0f} s)")
    if base_rows is None:
        raise ValueError("no data of iterations 6-8: BASE cannot be checked")
    base_rows = base_rows[np.argsort(base_rows[:, 0], kind="stable")]
    # every saved row of BASE's games must equal BASE's row
    if len(base_rows) != len(bseed) or not (
        np.array_equal(base_rows[:, 0].astype(np.int64), bseed)
        and np.array_equal(base_rows[:, 3].astype(np.int64), base["seal"].astype(np.int64))
        and np.array_equal(base_rows[:, 4 : 4 + NF].astype(np.int64), base["x"].astype(np.int64))
        and np.array_equal(np.rint(base_rows[:, 4 + NF] * 2).astype(np.int64), base["y2"].astype(np.int64))
    ):
        raise ValueError(f"the saved rows of iterations 6-8 differ from BASE ({len(base_rows)} rows against {len(bseed)})")
    if len(np.unique(base_rows[:, 0])) != len(bgames):
        raise ValueError("some of BASE's games are missing from iterations 6-8")
    # the other iterations: identical games dropped (BASE's games first, then the lowest seed)
    seen = set(game_keys(base_rows).values())
    other = np.concatenate(blocks) if blocks else np.zeros((0, len(SAVED)))
    osrc = np.concatenate(srcs) if srcs else np.zeros(0, np.int16)
    order = np.argsort(other[:, 0], kind="stable")
    other, osrc = other[order], osrc[order]
    keys = game_keys(other) if len(other) else {}
    keep_seed, dropped = [], 0
    for sd in sorted(keys):
        if keys[sd] in seen:
            dropped += 1
            continue
        seen.add(keys[sd])
        keep_seed.append(sd)
    keep = np.isin(other[:, 0], np.array(keep_seed, dtype=np.float64))
    other, osrc = other[keep], osrc[keep]
    info["other_duplicates_dropped"] = dropped
    bsrc = np.zeros(len(base_rows), np.int16)
    for it in BASE_ITERATIONS:  # seeds 1000000 + 10000 it + j
        bsrc[(base_rows[:, 0] >= 1_000_000 + 10_000 * it) & (base_rows[:, 0] < 1_010_000 + 10_000 * it)] = it
    parts = [base["part"].astype(np.int8), np.zeros(len(other), np.int8)]
    all_rows = [base_rows, other]
    all_src = [bsrc, osrc]
    if bots:
        brows, bkeys = read_bots(bots)
        held = np.array([int(k.split(",")[2]) % 10 == 0 for k in bkeys])
        bpart = np.where(held[(brows[:, 0] - BOT_ID).astype(np.int64)], 3, 0).astype(np.int8)
        all_rows.append(brows)
        all_src.append(np.full(len(brows), BOTS, np.int16))
        parts.append(bpart)
        info["bots"] = {"games": len(bkeys), "rows": len(brows), "held_out_rows": int((bpart == 3).sum())}
        info["bot_games"] = bkeys
    rows = np.concatenate(all_rows)
    src = np.concatenate(all_src)
    part = np.concatenate(parts)
    order = np.argsort(rows[:, 0], kind="stable")
    rows, src, part = rows[order], src[order], part[order]
    _, k, _ = ep.game_index(rows[:, 0].astype(np.int64))
    info["rows"] = {str(s): int((src == s).sum()) for s in np.unique(src)}
    info["games"] = {str(s): int(len(np.unique(rows[src == s, 0]))) for s in np.unique(src)}
    return {
        "seed": rows[:, 0].astype(np.int64),
        "k": k.astype(np.int16),
        "src": src,
        "seal": rows[:, 3].astype(np.int8),
        "x": rows[:, 4 : 4 + NF].astype(np.int16),
        "y": rows[:, 4 + NF].astype(np.float32),
        "part": part,
    }, info


def load_cache(path: str) -> dict:
    with np.load(path) as z:
        d = {k: z[k] for k in z.files}
    d["y"] = d["y"].astype(np.float64)
    return d


def parse_iterations(text: str) -> list[int]:
    m = re.fullmatch(r"(\d+)-(\d+)", text)
    if not m or int(m.group(1)) > int(m.group(2)):
        raise ValueError(f"expected iterations A-B, got {text!r}")
    return list(range(int(m.group(1)), int(m.group(2)) + 1))


def train_mask(d: dict, iterations: list[int], bots: bool) -> np.ndarray:
    m = (d["part"] == 0) & np.isin(d["src"], iterations)
    if bots:
        m |= (d["part"] == 0) & (d["src"] == BOTS)
    return m


# The fit (torch): matrix_compare.fit_net for model A, on a chosen set of train rows ---------


def fit_a(d: dict, tr_mask: np.ndarray, hidden: int, epochs: int = mc.EPOCHS, say=print) -> dict:
    """Model A of #204 fitted on the rows of tr_mask, with mc.fit_net's
    settings and arithmetic (A: the network on the 15 features, mirroring
    on, so every train row enters twice). Returns the logits of every row
    at the kept epoch, that epoch, the validation curve and the parameters
    in the standardised space."""
    import torch

    torch.set_num_threads(1)
    torch.use_deterministic_algorithms(True)
    t = lambda a: torch.from_numpy(np.ascontiguousarray(a))
    seal, part = d["seal"].astype(np.int64), d["part"]
    lin = d["x"].astype(np.float32)
    nviews = 2  # the mirror of A's rows is the row itself
    tr = np.flatnonzero(tr_mask)
    if not len(tr):
        raise ValueError("no train rows")
    mu_s, sd_s = np.zeros((4, NF), np.float32), np.ones((4, NF), np.float32)
    for s in range(4):
        here = lin[tr][seal[tr] == s]
        if len(here):
            mu_s[s], sd = here.mean(0), here.std(0)
            sd_s[s] = np.where(sd > 1e-6, sd, 1.0)
    acc, acc2, cnt = 0.0, 0.0, 0
    for _ in range(nviews):
        for k in range(0, len(tr), 50000):
            a = lin[tr[k : k + 50000]].astype(np.float64)
            acc, acc2, cnt = acc + a.sum(0), acc2 + (a * a).sum(0), cnt + len(a)
    mu = acc / cnt
    sd = np.sqrt(np.maximum(acc2 / cnt - mu * mu, 0.0))
    sd = np.where(sd > 1e-6, sd, 1.0).astype(np.float32)
    mu = mu.astype(np.float32)

    class Net(torch.nn.Module):
        def __init__(self) -> None:
            super().__init__()
            torch.manual_seed(mc.SEED)
            self.bias = torch.nn.Parameter(torch.zeros(4))
            self.v = torch.nn.Parameter(torch.zeros(4, NF))
            self.l1 = torch.nn.Linear(NF + 4, hidden)
            self.l2 = torch.nn.Linear(hidden, 1)
            torch.nn.init.zeros_(self.l2.weight)
            torch.nn.init.zeros_(self.l2.bias)
            self.mu_s, self.sd_s, self.mu, self.sd = t(mu_s), t(sd_s), t(mu), t(sd)

        def forward(self, s, xl):
            a = (xl - self.mu_s[s]) / self.sd_s[s]
            linear = self.bias[s] + (a * self.v[s]).sum(1)
            h = torch.cat([(xl - self.mu) / self.sd, torch.nn.functional.one_hot(s, 4).float()], 1)
            return linear + self.l2(torch.relu(self.l1(h)))[:, 0]

    netm = Net()
    tseal, tlin, ty = t(seal), t(lin), t(d["y"].astype(np.float32))
    ex_row = t(np.tile(tr, nviews))
    ex_view = np.repeat(np.arange(nviews), len(tr))
    n = len(ex_row)
    opt = torch.optim.Adam(
        [{"params": [netm.l1.weight, netm.l2.weight], "weight_decay": mc.DECAY},
         {"params": [netm.bias, netm.v, netm.l1.bias, netm.l2.bias], "weight_decay": 0.0}],
        lr=mc.LR,
    )  # fmt: skip
    gen = torch.Generator().manual_seed(mc.SEED)

    def logits(rows: np.ndarray) -> np.ndarray:
        with torch.no_grad():
            r = t(rows)
            parts = [netm(tseal[r[k : k + 65536]], tlin[r[k : k + 65536]]) for k in range(0, len(r), 65536)]
            z = torch.cat(parts).double().numpy() if parts else np.zeros(0)
            return np.mean([z, z], axis=0)  # the row and its mirror

    val = np.flatnonzero(part == 1)
    yv = d["y"][val]
    val_loss = lambda z: float(mc.row_loss(z, yv).mean())
    state = lambda: {k: v.detach().clone() for k, v in netm.state_dict().items()}
    z = logits(val)
    best, best_epoch, best_state, curve = val_loss(z), 0, state(), [val_loss(z)]
    for epoch in range(1, epochs + 1):
        t0 = time.monotonic()
        order = torch.randperm(n, generator=gen)
        for k in range(0, n, mc.BATCH):
            at = order[k : k + mc.BATCH]
            rows = ex_row[at]
            views_at = ex_view[at.numpy()]
            parts, ys = [], []
            for v in range(nviews):
                sel = torch.from_numpy(np.flatnonzero(views_at == v))
                if len(sel):
                    parts.append(netm(tseal[rows[sel]], tlin[rows[sel]]))
                    ys.append(ty[rows[sel]])
            opt.zero_grad()
            loss = torch.nn.functional.binary_cross_entropy_with_logits(torch.cat(parts), torch.cat(ys)) + mc.L2 / (2 * n) * (netm.v**2).sum()
            loss.backward()
            opt.step()
        now = val_loss(logits(val))
        curve.append(now)
        say(f"A{hidden} epoch {epoch}: validation {now:.5f} ({time.monotonic() - t0:.0f} s)")
        if now < best:
            best, best_epoch, best_state = now, epoch, state()
    netm.load_state_dict(best_state)
    zall = logits(np.arange(len(seal)))
    params = {k: v.double().numpy() for k, v in best_state.items()}
    params.update(mu_s=mu_s, sd_s=sd_s, mu=mu, sd=sd)
    return {"z": zall, "epoch": best_epoch, "curve": np.array(curve), "params": params}


def export_model(params: dict, note: str) -> dict:
    """The fitted model in format 2 (learn/mlp.py): the standardisation folded
    into the weights, so the file takes the raw features."""
    mu_s, sd_s, mu, sd = (params[k].astype(np.float64) for k in ("mu_s", "sd_s", "mu", "sd"))
    v, bias = params["v"], params["bias"]
    w1, b1, w2, b2 = params["l1.weight"], params["l1.bias"], params["l2.weight"], params["l2.bias"]
    sets = {}
    for s, state in enumerate(mlp.STATES):
        w = v[s] / sd_s[s]
        sets[state] = {"bias": mlp.tidy(bias[s] - float(np.dot(mu_s[s], w))), "weights": [mlp.tidy(x) for x in w]}
    wx = w1[:, :NF] / sd
    first = np.column_stack([wx, w1[:, NF:]])
    fb = b1 - wx @ mu
    return {
        "format": mlp.FORMAT,
        "features": FEATURES,
        "sets": sets,
        "layers": [
            {"weights": [[mlp.tidy(x) for x in row] for row in first], "bias": [mlp.tidy(x) for x in fb]},
            {"weights": [[mlp.tidy(x) for x in w2[0]]], "bias": [mlp.tidy(float(b2[0]))]},
        ],
        "training": {"iteration": 0, "seeds": note, "log_loss": None},
    }


def extend(d: dict, z: np.ndarray, model: dict) -> np.ndarray:
    """The logits of a fit of the cache without its bot rows, carried to it."""
    n = len(z)
    if n > len(d["seed"]) or (d["src"][:n] == BOTS).any() or (d["src"][n:] != BOTS).any():
        raise ValueError(f"the fit has {n} rows; the cache has {int((d['src'] != BOTS).sum())} self-play rows, then {int((d['src'] == BOTS).sum())} bot rows")
    return np.concatenate([z, mlp.logits(model, d["seal"][n:], d["x"][n:])])


# The report ---------------------------------------------------------------------------------


def name_parts(name: str) -> tuple[str, int]:
    """'more3-22+bots/64' -> ('more3-22+bots', 64)."""
    a, _, h = name.rpartition("/")
    return a, int(h)


def early_report(d: dict, preds: dict, playouts: list[dict], positions: list[tuple[int, int, str]], boot: int) -> dict:
    """#205's measures for each model: early_positions.report with the model's
    probability at each position (seed, k) of its sample."""
    at = {(int(s), int(k)): i for i, (s, k) in enumerate(zip(d["seed"], d["k"]))}
    rows = [at.get((s, k)) for s, k, _ in positions]
    if any(r is None for r in rows):
        missing = [p for p, r in zip(positions, rows) if r is None]
        raise ValueError(f"{len(missing)} of #205's positions are not in the cache, e.g. {missing[0]}")
    out = {}
    for name, p in preds.items():
        prob = 1 / (1 + np.exp(-p["z"][rows]))
        meta = {"seed": [s for s, _, _ in positions], "k": [k for _, k, _ in positions], "p": prob}
        r = ep.report(playouts, meta, boot)
        out[name] = {
            g: {"correlation": r[g]["a128_correlation"], "correlation_interval": r[g]["a128_correlation_interval"], "mean_abs_prediction": r[g]["a128_mean_abs_prediction"]}
            for g in ep.GROUPS
            if g in r
        }
    return out


def verdict(diff: dict) -> str:
    if diff["high"] < 0:
        return "better, worth control matches" if diff["diff"] <= -MARGIN else "better, small"
    if diff["low"] > 0:
        return "worse"
    return "no gain"


def report(d: dict, preds: dict[str, dict], boot: int) -> dict:
    """Test log-loss per model; the paired differences of each A-more fit
    against the base of its size, and of the bot fit against its A-more;
    the same on the early rows; the verdicts of the two rules."""
    seeds, y, part, k = d["seed"], d["y"], d["part"], d["k"]
    test, val, held = part == 2, part == 1, part == 3
    early = test & (k < EARLY)
    loss = {n: mc.row_loss(p["z"], y) for n, p in preds.items()}
    out: dict = {
        "rows": {"test": int(test.sum()), "validation": int(val.sum()), "early_test": int(early.sum()), "bots_held_out": int(held.sum())},
        "games": {"test": int(len(np.unique(seeds[test]))), "validation": int(len(np.unique(seeds[val])))},
        "models": {},
        "differences": {},
    }
    for n, p in preds.items():
        m = {"validation": float(loss[n][val].mean()), "test": float(loss[n][test].mean()), "early_test": float(loss[n][early].mean()), "epoch": p.get("epoch"), "train_rows": p.get("train_rows")}
        if held.any():
            m["bots_held_out"] = float(loss[n][held].mean())
        out["models"][n] = m
    i = 0

    def cmp(a: str, b: str) -> dict:
        nonlocal i
        i += 1
        whole = mc.paired(seeds[test], loss[a][test], loss[b][test], boot, seed=100 + i)
        e = mc.paired(seeds[early], loss[a][early], loss[b][early], boot, seed=200 + i)
        res = {"test": whole, "early": e}
        if held.any():
            res["bots_held_out"] = mc.paired(seeds[held], loss[a][held], loss[b][held], boot, seed=300 + i)
        return res

    names = sorted(preds)
    for n in names:
        src, h = name_parts(n)
        if src.startswith("more") and "+bots" not in src and f"base/{h}" in preds:
            out["differences"][f"{n} - base/{h}"] = cmp(f"base/{h}", n)
        if src.endswith("+bots") and f"{src[: -len('+bots')]}/{h}" in preds:
            out["differences"][f"{n} - {src[: -len('+bots')]}/{h}"] = cmp(f"{src[: -len('+bots')]}/{h}", n)
    out["verdict"] = rules(out)
    return out


def rules(out: dict) -> dict:
    """The research note's decision rules, at 64 units (it08's size)."""
    res: dict = {}
    more = [n for n in out["models"] if n.startswith("more") and "+bots" not in n and n.endswith("/64")]
    if "base/64" in out["models"] and more:
        chosen = min(more, key=lambda n: out["models"][n]["validation"])
        diff = out["differences"][f"{chosen} - base/64"]
        res["s01"] = {"chosen": chosen, "result": verdict(diff["test"]), "early": "improves" if diff["early"]["high"] < 0 else "worse" if diff["early"]["low"] > 0 else "no change", "diff": diff["test"]["diff"], "interval": [diff["test"]["low"], diff["test"]["high"]]}
        key = f"{chosen[: -len('/64')]}+bots/64 - {chosen}"
        if key in out["differences"]:
            diff = out["differences"][key]
            res["s02"] = {"base": chosen, "result": verdict(diff["test"]), "early": "improves" if diff["early"]["high"] < 0 else "worse" if diff["early"]["low"] > 0 else "no change", "diff": diff["test"]["diff"], "interval": [diff["test"]["low"], diff["test"]["high"]]}
    return res


# Command line -------------------------------------------------------------------------------


def read_csv(path: str) -> list[dict]:
    with open(path, newline="") as f:
        return list(csv.DictReader(f))


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description="A-more: model A on more self-play games, then other bots' positions.")
    sub = ap.add_subparsers(dest="cmd", required=True)
    c = sub.add_parser("cache")
    c.add_argument("out")
    c.add_argument("base")
    c.add_argument("data_dir")
    c.add_argument("--bots", nargs="+")
    f = sub.add_parser("fit")
    f.add_argument("cache")
    f.add_argument("hidden", type=int)
    f.add_argument("out")
    f.add_argument("--iterations", required=True)
    f.add_argument("--bots", action="store_true")
    f.add_argument("--epochs", type=int, default=mc.EPOCHS)
    f.add_argument("--json")
    f.add_argument("--name", help="the model's name in the report (default: base, moreA-B, with +bots)")
    e = sub.add_parser("extend")
    e.add_argument("cache")
    e.add_argument("pred")
    e.add_argument("model")
    e.add_argument("out")
    r = sub.add_parser("report")
    r.add_argument("cache")
    r.add_argument("preds", nargs="+")
    r.add_argument("--boot", type=int, default=2000)
    r.add_argument("--early", help="#205's folder: early/playouts.csv and early/positions.txt")
    r.add_argument("--ranking", nargs="+", metavar="DIR|NAME=SCORES.csv", help="E43's folder, then NAME=SCORES.csv per model (bot-tune score --static --arms 6)")
    r.add_argument("--json")
    o = ap.parse_args(argv)
    say = lambda s: print(s, flush=True)
    try:
        if o.cmd == "cache":
            with np.load(o.base) as z:
                base = {k: z[k] for k in ("seed", "seal", "x", "y2", "part")}
            arrays, info = build_cache(base, iteration_files(o.data_dir), o.bots, say)
            np.savez_compressed(o.out, **arrays)
            say(json.dumps({k: v for k, v in info.items() if k != "bot_games"}))
        elif o.cmd == "fit":
            d = load_cache(o.cache)
            its = parse_iterations(o.iterations)
            mask = train_mask(d, its, o.bots)
            name = o.name or (("base" if its == list(BASE_ITERATIONS) else f"more{o.iterations}") + ("+bots" if o.bots else ""))
            res = fit_a(d, mask, o.hidden, o.epochs, say)
            np.savez(o.out, name=f"{name}/{o.hidden}", z=res["z"], epoch=res["epoch"], curve=res["curve"], train_rows=int(mask.sum()))
            if o.json:
                model = export_model(res["params"], f"a_more.py fit, iterations {o.iterations}{' + bots' if o.bots else ''}, A{o.hidden}, epoch {res['epoch']}")
                mlp.check(model)
                train.replace_file(o.json, json.dumps(model, allow_nan=False) + "\n")
        elif o.cmd == "extend":
            d = load_cache(o.cache)
            with np.load(o.pred) as z:
                got = {k: z[k] for k in z.files}
            with open(o.model) as fh:
                model = json.load(fh)
            got["z"] = extend(d, got["z"], model)
            np.savez(o.out, **got)
        else:
            d = load_cache(o.cache)
            preds = {}
            for p in o.preds:
                with np.load(p) as z:
                    preds[str(z["name"])] = {"z": z["z"], "epoch": int(z["epoch"]), "train_rows": int(z["train_rows"])}
            res = report(d, preds, o.boot)
            res["phases"] = ep.phases(d, {n: p["z"] for n, p in preds.items()})
            if o.early:
                positions = []
                with open(os.path.join(o.early, "positions.txt")) as fh:
                    for line in fh:
                        if line.strip():
                            s, k, g = line.strip().split(",")
                            positions.append((int(s), int(k), g))
                res["early_205"] = early_report(d, preds, read_csv(os.path.join(o.early, "playouts.csv")), positions, o.boot)
            if o.ranking:
                folder, specs = o.ranking[0], o.ranking[1:]
                scores = []
                for spec in specs:
                    name, sep, path = spec.partition("=")
                    if not sep or not name:
                        raise ValueError(f"expected NAME=SCORES.csv, got {spec}")
                    scores.append((name, read_csv(path)))
                rk = ep.ranking(read_csv(os.path.join(folder, "playouts.csv")), scores, 200, o.boot)
                res["ranking"] = {"positions": rk["positions"], "ceiling": rk["ceiling"], "ceiling_interval": rk["ceiling_interval"], "scorers": rk["scorers"]}
            text = json.dumps(res, indent=1)
            if o.json:
                train.replace_file(o.json, text + "\n")
            say(text)
    except (ValueError, KeyError) as e:
        print(f"a_more.py: {e}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
