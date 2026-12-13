#!/usr/bin/env python3
"""The offline comparison of the move-distance features of #206 (research note
.ai/specs/research/2026-12-12-move-distance-features/README.md).

    python3 learn/move_features.py fidelity REPLAYED.csv.gz SAVED_DIR
    python3 learn/move_features.py cache OUT.npz REPLAYED.csv.gz [...] [--keep-seeds FILE]
    python3 learn/move_features.py linear CACHE.npz SET OUT.npz
    python3 learn/move_features.py hand CACHE.npz OUT.npz [--set N|NQ]
    python3 learn/move_features.py fit CACHE.npz SET HIDDEN OUT.npz [--epochs 30]
    python3 learn/move_features.py weights CACHE.npz OUT.txt [--set N|NQ]
    python3 learn/move_features.py report CACHE.npz PRED.npz [...] [--boot 2000] [--json OUT.json]

The rows are those of `bot-tune moverows`: the columns of a self-play file
(seed, ply, side, seal, the 15 features, result), then k5_own, k5_attacked,
m_own, m_attacked, dp_own, dp_attacked (the distances in moves and passes,
uncapped, 0 when sealed), free_points and free_field (#209: the free points
of the whole field, n of q = m / n).

The feature SETs:
    A: today's 15 features;
    N: the six of #206: k5_own, k5_attacked, m_own, m_attacked (capped at
       20), r_own, r_attacked (r = m / dp, 0 when sealed);
    AN: both, 21 columns;
    NB: N with progress and centre, the ball's place (8 columns).
  #209 (research note .ai/specs/research/2026-12-13-relative-distance-m-over-n/):
    NQ: k5_own, k5_attacked, m_own, m_attacked (capped at 20), q_own,
        q_attacked (q = m / n, n = free_field, m uncapped; 0 when sealed or
        n = 0), progress, centre (8 columns);
    NQR: NQ with n = free_points, the free points the ball can reach;
    AQ: A with k5, m and q (21 columns).

- fidelity, cache, the split, the bootstrap: those of matrix_compare.py (#204),
  so the split and the test games are the same as there.
- linear: train.py's model (one logistic regression per seal state, L2 10)
  on a set; `linear CACHE A` is #204's linear model.
- hand: the logit of the hand-made weights of `search-moves` (Haskell
  MoveFeatures.handMovesWeights, repeated here as HAND); with --set NQ those
  of `search-moveq` (handMoveQWeights, HAND_Q), named hand-NQ.
- fit: matrix_compare.fit_net's model A (linear part and a one-hidden-layer
  network on the set's columns, the seal state one hot, the same settings),
  on the set's columns. For set A it is #204's A64 / A128.
- weights: the linear model on set N (or NQ), as a weights file for
  `bot-tune ... search-moves:N@FILE` (or `search-moveq:N@FILE`).
- report: test log-loss per model, the paired differences with 95% intervals
  over test games, and the verdict of the research note's decision rule.

numpy for everything but `fit`, which needs torch. Tests:
learn/test_move_features.py.
"""

from __future__ import annotations

import os

for _v in ("OPENBLAS_NUM_THREADS", "OMP_NUM_THREADS", "MKL_NUM_THREADS"):
    os.environ[_v] = "1"

import argparse
import glob
import gzip
import json
import sys

import numpy as np

import matrix_compare as mc
import train

FEATURES = mc.FEATURES
NF = len(FEATURES)
LEADING = mc.LEADING
MOVE_COLS = ["k5_own", "k5_attacked", "m_own", "m_attacked", "dp_own", "dp_attacked", "free_points", "free_field"]
N_NAMES = ["k5_own", "k5_attacked", "m_own", "m_attacked", "r_own", "r_attacked"]
NQ_NAMES = ["k5_own", "k5_attacked", "m_own", "m_attacked", "q_own", "q_attacked", "progress", "centre"]
SETS = {
    "A": "15 features",
    "N": "the six of #206",
    "AN": "15 + 6",
    "NB": "the six + progress, centre (the ball)",
    "NQ": "k5, m, q = m / n (n the free points of the field), progress, centre (#209)",
    "NQR": "NQ with n the free points the ball can reach (#209)",
    "AQ": "15 + k5, m, q (#209)",
}
COL_FREE_POINTS, COL_FREE_FIELD = MOVE_COLS.index("free_points"), MOVE_COLS.index("free_field")
BALL_COLS = [FEATURES.index("progress"), FEATURES.index("centre")]
MOVES_CAP = 20
SEALS = ["neither", "own", "attacked", "both"]
# MoveFeatures.handMovesWeights: (bias, weights on N_NAMES) per seal state
_OPEN = [-0.3, 0.3, 0.25, -0.25, 1.0, -1.0]
HAND = [(0.0, _OPEN), (4.0, _OPEN), (-4.0, _OPEN), (-2.0, _OPEN)]
# MoveFeatures.handMoveQWeights: the same on NQ_NAMES
_OPEN_Q = [-0.3, 0.3, 0.25, -0.25, 3.0, -3.0, 0.05, 0.05]
HAND_Q = [(0.0, _OPEN_Q), (4.0, _OPEN_Q), (-4.0, _OPEN_Q), (-2.0, _OPEN_Q)]


def header() -> list[str]:
    return ["seed", "ply", "side", "seal", *FEATURES, "result", *MOVE_COLS]


# Fidelity and rows ------------------------------------------------------------------------


def fidelity(replayed: str, saved: list[str]) -> dict:
    """The leading columns of a replayed file against the saved rows, line
    for line (matrix_compare.fidelity for this file's header)."""
    rep = mc._lines(replayed)
    if next(rep).split(",") != header():
        raise ValueError(f"{replayed}: not a move rows file")
    want = ["seed", "ply", "side", "seal", *FEATURES, "result"]
    saved_rows = (line for path in saved for k, line in enumerate(mc._lines(path)) if k > 0)
    rows = same = 0
    first: list[str] = []
    for a, b in mc.zip_longest(rep, saved_rows):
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


def read_rows(paths: list[str]) -> np.ndarray:
    """Every row as one int32 array, the result doubled (0, 1, 2)."""
    blocks = []
    for path in paths:
        with gzip.open(path, "rt", newline="") as f:
            if f.readline().strip().split(",") != header():
                raise ValueError(f"{path}: not a move rows file")
            text = f.read()
        if not text.strip():
            continue
        a = np.loadtxt(text.splitlines(), delimiter=",", dtype=np.float64, ndmin=2)
        a[:, LEADING - 1] *= 2
        blocks.append(np.rint(a).astype(np.int32))
    if not blocks:
        raise ValueError("no rows")
    return np.concatenate(blocks)


def save_cache(out: str, paths: list[str], keep: np.ndarray | None = None) -> dict:
    """The rows parsed once. Without `keep`, identical games are dropped as
    in #204 (matrix_compare.dedupe). With `keep`, exactly the games of those
    seeds are kept, every one of which must be present: #204's games. The six
    features cannot tell apart games #204's matrix rows could (mirror images,
    for one), so a dedupe on these columns drops more games than #204's."""
    rows = read_rows(paths)
    n0 = len(np.unique(rows[:, 0]))
    if keep is None:
        rows, dropped = mc.dedupe(rows)
    else:
        keep = np.unique(keep)
        missing = np.setdiff1d(keep, rows[:, 0])
        if len(missing):
            raise ValueError(f"{len(missing)} seeds to keep are not in the files, e.g. {missing[:3].tolist()}")
        rows = rows[np.isin(rows[:, 0], keep)]
        rows = rows[np.argsort(rows[:, 0], kind="stable")]
        dropped = n0 - len(keep)
    np.savez_compressed(
        out,
        seed=rows[:, 0].astype(np.int64),
        ply=rows[:, 1].astype(np.int32),
        seal=rows[:, 3].astype(np.int8),
        x=rows[:, 4 : 4 + NF].astype(np.int16),
        y2=rows[:, LEADING - 1].astype(np.int8),
        mv=rows[:, LEADING:].astype(np.int16),
        part=mc.split(rows[:, 0]),
    )
    return {"games": n0, "duplicates_dropped": dropped, "rows": len(rows)}


def load_cache(path: str) -> dict:
    return mc.load_cache(path)


# The feature sets -------------------------------------------------------------------------


def n_features(mv: np.ndarray) -> np.ndarray:
    """The six features of #206 from the move columns, as in
    MoveFeatures.moveFeatures: m capped at 20, r = m / dp from the uncapped
    distances (0 when sealed)."""
    mv = mv.astype(np.float64)
    k, m, dp = mv[:, 0:2], mv[:, 2:4], mv[:, 4:6]
    r = np.divide(m, dp, out=np.zeros_like(m), where=dp > 0)
    return np.concatenate([k, np.minimum(m, MOVES_CAP), r], axis=1)


def q_features(mv: np.ndarray, n_col: int = COL_FREE_FIELD) -> np.ndarray:
    """k5, m and q = m / n of #209, as in MoveFeatures.moveQFeatures: m
    capped at 20, q from the uncapped m, 0 when the goal is sealed (m is 0
    there) or n is 0. n is the column n_col: free_field (the whole field) or
    free_points (the points the ball can reach)."""
    mv = mv.astype(np.float64)
    k, m, n = mv[:, 0:2], mv[:, 2:4], mv[:, n_col : n_col + 1]
    q = np.divide(m, n, out=np.zeros_like(m), where=n > 0)
    return np.concatenate([k, np.minimum(m, MOVES_CAP), q], axis=1)


def features(d: dict, name: str) -> np.ndarray:
    if name == "A":
        return d["x"].astype(np.float64)
    if name == "N":
        return n_features(d["mv"])
    if name == "AN":
        return np.concatenate([d["x"].astype(np.float64), n_features(d["mv"])], axis=1)
    if name == "NB":
        return np.concatenate([n_features(d["mv"]), d["x"][:, BALL_COLS].astype(np.float64)], axis=1)
    if name in ("NQ", "NQR"):
        n_col = COL_FREE_FIELD if name == "NQ" else COL_FREE_POINTS
        return np.concatenate([q_features(d["mv"], n_col), d["x"][:, BALL_COLS].astype(np.float64)], axis=1)
    if name == "AQ":
        return np.concatenate([d["x"].astype(np.float64), q_features(d["mv"])], axis=1)
    raise ValueError(f"unknown feature set {name}")


# Models -----------------------------------------------------------------------------------


def fit_linear(d: dict, name: str) -> tuple[np.ndarray, list]:
    """train.py's model on the train rows of a set: the logit of every row
    and the (bias, weights) per seal state (zeros for a state without rows)."""
    x, seal, y, part = features(d, name), d["seal"], d["y"], d["part"]
    z = np.zeros(len(y))
    ws = []
    for s in range(4):
        here = seal == s
        fitted = here & (part == 0)
        if not fitted.any():
            ws.append((0.0, np.zeros(x.shape[1])))
            continue
        bias, w, _ = train.fit(x[fitted], y[fitted], mc.L2)
        z[here] = bias + x[here] @ w
        ws.append((float(bias), w))
    return z, ws


def hand_logits(d: dict, name: str = "N") -> np.ndarray:
    x, seal = features(d, name), d["seal"]
    hand = {"N": HAND, "NQ": HAND_Q}[name]
    z = np.zeros(len(seal))
    for s, (b, w) in enumerate(hand):
        here = seal == s
        z[here] = b + x[here] @ np.array(w)
    return z


def render_weights(ws: list, name: str = "N") -> str:
    """A weights file for MoveFeatures.parseMovesWeights (set N or NQ)."""
    level, names = {"N": ("search-moves", N_NAMES), "NQ": ("search-moveq", NQ_NAMES)}[name]
    if any(len(w) != len(names) for _, w in ws):
        raise ValueError(f"set {name} has {len(names)} weights per state")
    lines = [f"# {level} weights: STATE bias " + " ".join(names)]
    for name, (b, w) in zip(SEALS, ws):
        lines.append(" ".join([name, repr(float(b)), *(repr(float(v)) for v in w)]))
    return "\n".join(lines) + "\n"


def fit_set(d: dict, name: str, hidden: int, epochs: int = mc.EPOCHS, say=print) -> dict:
    """matrix_compare.fit_net's model A on the set's columns: the same
    settings and code as #204, so set A gives #204's A64 / A128. fit_net
    reads the feature count from mc.NF and wants matrix columns it ignores
    for model A (zeros here; the mirror of zeros is zeros)."""
    x = features(d, name)
    dd = dict(d)
    dd["x"] = x.astype(np.float32)
    dd["m"] = np.zeros((len(x), 1), dtype=np.uint8)
    dd["ball"] = np.zeros(len(x), dtype=np.int16)
    old_nf, old_mirror = mc.NF, mc.MIRROR
    mc.NF, mc.MIRROR = x.shape[1], np.zeros(mc.POINTS, dtype=np.int64)
    try:
        return mc.fit_net(dd, "A", hidden, epochs, True, say)
    finally:
        mc.NF, mc.MIRROR = old_nf, old_mirror


# The report -------------------------------------------------------------------------------


def best_of(out: dict, prefix: str, preds: dict) -> str | None:
    # exact prefix: "N" must not pick "NB64"
    sizes = [k for k in preds if k.startswith(prefix) and k[len(prefix) :].isdigit()]
    if not sizes:
        return None
    return min(sizes, key=lambda k: out["models"][k]["validation"])


def report(d: dict, preds: dict[str, dict], boot: int) -> dict:
    """The decision rule of the research note: calibration (linear-A against
    A64, as #204), then N against A, linear-N against linear-A, AN against A."""
    seeds, y, part = d["seed"], d["y"], d["part"]
    test, val = part == 2, part == 1
    loss = {k: mc.row_loss(p["z"], y) for k, p in preds.items()}
    out: dict = {
        "rows": {"train": int((part == 0).sum()), "validation": int(val.sum()), "test": int(test.sum())},
        "games": {name: int(len(np.unique(seeds[part == k]))) for k, name in enumerate(["train", "validation", "test"])},
        "models": {k: {"validation": float(loss[k][val].mean()), "test": float(loss[k][test].mean()), "epoch": preds[k].get("epoch")} for k in preds},
    }
    st = seeds[test]
    cmp = lambda a, b, i: mc.paired(st, loss[a][test], loss[b][test], boot, seed=i)
    margin = None
    if "linear-A" in preds and "A64" in preds:
        cal = cmp("A64", "linear-A", 1)
        cal["passes"] = bool(cal["low"] > 0)
        margin = cal["diff"] / 3 if cal["passes"] else None
        cal["margin"] = margin
        out["calibration"] = cal
    chosen = {s: best_of(out, s, preds) for s in ("A", "N", "AN")}
    out["chosen"] = chosen
    verdict: dict = {}
    if chosen["A"] and chosen["N"]:
        c = cmp(chosen["A"], chosen["N"], 20)
        c["holds"] = None if margin is None else bool(c["high"] <= margin)
        verdict[f"{chosen['N']}-{chosen['A']}"] = c
    if "linear-A" in preds and "linear-N" in preds:
        c = cmp("linear-A", "linear-N", 21)
        c["holds"] = None if margin is None else bool(c["high"] <= margin)
        verdict["linear-N-linear-A"] = c
    if chosen["A"] and chosen["AN"]:
        c = cmp(chosen["A"], chosen["AN"], 22)
        c["adds"] = bool(c["high"] < 0)
        verdict[f"{chosen['AN']}-{chosen['A']}"] = c
    out["primary"] = verdict
    extra = {}
    for i, (a, b) in enumerate([("A64", "N64"), ("A128", "N128"), ("A64", "AN64"), ("A128", "AN128"), ("linear-N", "hand"), ("linear-A", "linear-AN")]):
        if a in preds and b in preds:
            extra[f"{b}-{a}"] = cmp(a, b, 30 + i)
    out["reported"] = extra
    # the follow-up (research note, "Follow-up: the ball's position"): NB against A
    if chosen.get("A") and best_of(out, "NB", preds):
        nb = best_of(out, "NB", preds)
        c = cmp(chosen["A"], nb, 40)
        c["holds"] = None if margin is None else bool(c["high"] <= margin)
        out["followup"] = {f"{nb}-{chosen['A']}": c}
        if chosen.get("N"):
            out["followup"][f"{nb}-{chosen['N']}"] = cmp(chosen["N"], nb, 41)
        if "linear-A" in preds and "linear-NB" in preds:
            c = cmp("linear-A", "linear-NB", 42)
            c["holds"] = None if margin is None else bool(c["high"] <= margin)
            out["followup"]["linear-NB-linear-A"] = c
    if any(best_of(out, s, preds) for s in ("NQ", "NQR", "AQ")) or any(f"linear-{s}" in preds for s in ("NQ", "NQR", "AQ")):
        out["q"] = q_report(out, preds, cmp, margin)
    holds = [v.get("holds") for k, v in verdict.items() if k.startswith("N") or k.startswith("linear-N")]
    adds = [v.get("adds") for k, v in verdict.items() if k.startswith("AN")]
    out["promising"] = bool(any(h for h in holds if h is not None) or any(adds))
    return out


def q_report(out: dict, preds: dict, cmp, margin: float | None) -> dict:
    """The decision rule of #209 (research note
    .ai/specs/research/2026-12-13-relative-distance-m-over-n/): NQ and NQR
    hold against A (MLP, linear), AQ adds to A, and, reported, NQ against
    NB (#206's m / d with the ball's place) and NQR, AQ against AN."""
    best = {s: best_of(out, s, preds) for s in ("A", "N", "AN", "NB", "NQ", "NQR", "AQ")}
    res: dict = {"chosen": best, "verdicts": {}, "reported": {}}
    v, r = res["verdicts"], res["reported"]

    def holds(a: str, b: str, i: int) -> None:
        c = cmp(a, b, i)
        c["holds"] = None if margin is None else bool(c["high"] <= margin)
        v[f"{b}-{a}"] = c

    for i, s in enumerate(("NQ", "NQR")):
        if best["A"] and best[s]:
            holds(best["A"], best[s], 50 + 2 * i)
        if f"linear-{s}" in preds and "linear-A" in preds:
            holds("linear-A", f"linear-{s}", 51 + 2 * i)
    if best["A"] and best["AQ"]:
        c = cmp(best["A"], best["AQ"], 54)
        c["adds"] = bool(c["high"] < 0)
        v[f"{best['AQ']}-{best['A']}"] = c
    for i, (a, b) in enumerate(
        [
            (best["NB"], best["NQ"]),
            ("linear-NB", "linear-NQ"),
            (best["NQ"], best["NQR"]),
            (best["AN"], best["AQ"]),
            ("linear-A", "linear-AQ"),
            ("linear-NQ", "hand-NQ"),
        ]
    ):
        if a in preds and b in preds:
            r[f"{b}-{a}"] = cmp(a, b, 60 + i)
    nq = [c.get("holds") for k, c in v.items() if k.split("-")[0] in ("NQ64", "NQ128") or k.startswith("linear-NQ-")]
    res["nq_holds"] = bool(any(h for h in nq if h))
    res["aq_adds"] = bool(any(c.get("adds") for c in v.values()))
    res["matches"] = res["nq_holds"] or res["aq_adds"]
    return res


# Command line -----------------------------------------------------------------------------


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description="The offline comparison of the move-distance features (#206).")
    sub = ap.add_subparsers(dest="cmd", required=True)
    f = sub.add_parser("fidelity")
    f.add_argument("replayed")
    f.add_argument("saved_dir")
    c = sub.add_parser("cache")
    c.add_argument("out")
    c.add_argument("files", nargs="+")
    c.add_argument("--keep-seeds", help="a file of seeds, one per line (gzip if it ends in .gz): keep exactly these games")
    li = sub.add_parser("linear")
    li.add_argument("cache")
    li.add_argument("set", choices=sorted(SETS))
    li.add_argument("out")
    h = sub.add_parser("hand")
    h.add_argument("cache")
    h.add_argument("out")
    h.add_argument("--set", default="N", choices=["N", "NQ"])
    fi = sub.add_parser("fit")
    fi.add_argument("cache")
    fi.add_argument("set", choices=sorted(SETS))
    fi.add_argument("hidden", type=int)
    fi.add_argument("out")
    fi.add_argument("--epochs", type=int, default=mc.EPOCHS)
    w = sub.add_parser("weights")
    w.add_argument("cache")
    w.add_argument("out")
    w.add_argument("--set", default="N", choices=["N", "NQ"])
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
            keep = None
            if o.keep_seeds:
                opener = gzip.open if o.keep_seeds.endswith(".gz") else open
                with opener(o.keep_seeds, "rt") as f:
                    keep = np.array([int(l) for l in f if l.strip()], dtype=np.int64)
            say(json.dumps(save_cache(o.out, o.files, keep)))
        elif o.cmd == "linear":
            z, _ = fit_linear(load_cache(o.cache), o.set)
            np.savez(o.out, name=f"linear-{o.set}", z=z, epoch=-1)
        elif o.cmd == "hand":
            name = "hand" if o.set == "N" else f"hand-{o.set}"
            np.savez(o.out, name=name, z=hand_logits(load_cache(o.cache), o.set), epoch=-1)
        elif o.cmd == "fit":
            res = fit_set(load_cache(o.cache), o.set, o.hidden, o.epochs, say)
            np.savez(o.out, name=f"{o.set}{o.hidden}", z=res["z"], epoch=res["epoch"], curve=res["curve"])
        elif o.cmd == "weights":
            _, ws = fit_linear(load_cache(o.cache), o.set)
            train.replace_file(o.out, render_weights(ws, o.set))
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
        print(f"move_features.py: {e}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
