#!/usr/bin/env python3
"""Are early positions decided? The follow-up of the node-matrix comparison
(#204; research note
.ai/specs/research/2026-12-11-node-matrix-offline-comparison/README.md,
section "Follow-up: are early positions decided?").

    python3 learn/early_positions.py phases CACHE.npz PRED.npz [...]
    python3 learn/early_positions.py sample CACHE.npz PRED-A128.npz OUT.txt OUT.npz [--early 100] [--late 50]
    python3 learn/early_positions.py report PLAYOUTS.csv SAMPLE.npz [--boot 2000] [--json OUT.json]
    python3 learn/early_positions.py teacher PLAYOUTS.csv BASELINE.json NODES=SCORES.csv [...] [--boot 2000] [--json OUT.json]
    python3 learn/early_positions.py ranking PLAYOUTS.csv NAME=SCORES.csv [...] [--splits 200] [--boot 2000] [--json OUT.json]

- phases: test log-loss of each model (and of a coin) by the move's place in
  the game, counted from the start and from the end.
- sample: one position per test game, from the games of data iterations 7
  and 8 (played by it06, so one model replays them): `early` from the
  first 20 searched moves (k 0-19), `late` from k 30-44, the control. Games,
  then k, drawn with a fixed seed. Writes `seed,k,group` lines for
  `bot-tune playouts` and the A128 prediction of each position.
- report: per position the win rate of the side to move over its playouts,
  per arm (the bot's own first move, or one random first move); per group
  the spread of the positions' true win rates (tau: the standard deviation
  across positions once the binomial noise of the playouts is taken out),
  the mean value of the bot's first move over the random one, and how well
  A128 tracks the win rates. 95% intervals by a bootstrap over positions.
- teacher: step 0 of the search-score labels (#218, research note
  .ai/specs/research/2026-12-13-search-score-step0/README.md): per node
  count and group, how well `sigmoid(score / 1000)` of `bot-tune score`
  tracks the playouts' win rate (BotFirst arm): the correlation and the
  mean distance from 50%, against A128's in BASELINE (the `report` JSON of
  #205). A depth passes when, on the early group, both are above A128's;
  the cheapest passing depth is chosen, none passing means stop.
- ranking: step 1 of the search-score follow-up (#232, research note
  .ai/specs/research/2026-12-13-move-ranking/README.md): per position, Kendall's
  tau-b between the scores of its children (`bot-tune score --arms N`) and
  their win rates over the playouts of `bot-tune playouts --arms N`, averaged
  over positions, against the split-half noise ceiling (the same tau between
  two random halves of each child's playouts). The rule's measure compares
  like with like: a scorer against one half, the ceiling half against half.
  The verdict: no ranking gap, a gap the search closes, a gap in both, or
  inconclusive.

numpy only. Tests: learn/test_early_positions.py.
"""

from __future__ import annotations

import argparse
import csv
import json
import sys

import numpy as np

import matrix_compare as mc
import train

GROUPS = {"early": (0, 20), "late": (30, 45)}


def game_index(seeds: np.ndarray) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Per row: the game's number, the row's index k in its game (k = 0 is
    the first searched move), and the rows left after it."""
    starts = np.r_[True, seeds[1:] != seeds[:-1]]
    gid = np.cumsum(starts) - 1
    first = np.flatnonzero(starts)
    k = np.arange(len(seeds)) - first[gid]
    n = np.bincount(gid)[gid]
    return gid, k, n - 1 - k


def phases(d: dict, preds: dict[str, np.ndarray]) -> dict:
    _, k, left = game_index(d["seed"])
    test = d["part"] == 2
    y = d["y"]
    models = {"coin": np.zeros(len(y)), **preds}

    def table(pos: np.ndarray, buckets) -> list[dict]:
        out = []
        for a, b in buckets:
            m = test & (pos >= a) & (pos < b)
            out.append({"from": a, "to": b - 1, "rows": int(m.sum()), **{name: float(mc.row_loss(z[m], y[m]).mean()) for name, z in models.items()}})
        return out

    return {
        "by_move": table(k, [(0, 5), (5, 10), (10, 20), (20, 30), (30, 45), (45, 10**6)]),
        "by_moves_left": table(left, [(0, 1), (1, 3), (3, 6), (6, 10), (10, 20), (20, 30), (30, 10**6)]),
    }


def sample(d: dict, z: np.ndarray, early: int, late: int, seed: int = 20261212) -> list[tuple[int, int, str, float]]:
    """(seed, k, group, A128's win probability) per sampled position, one
    position per game, games of seeds 1070000-1089999 in the test part."""
    seeds = d["seed"]
    gid, k, _ = game_index(seeds)
    rng = np.random.default_rng(seed)
    ok = (d["part"] == 2) & (seeds >= 1070000) & (seeds < 1090000)
    games = np.unique(gid[ok])
    rng.shuffle(games)
    out, used = [], set()
    for group, want in (("early", early), ("late", late)):
        a, b = GROUPS[group]
        got = 0
        for g in games:
            if got == want:
                break
            if g in used:
                continue
            rows = np.flatnonzero((gid == g) & (k >= a) & (k < b))
            if len(rows) == 0:
                continue
            r = rows[rng.integers(len(rows))]
            used.add(g)
            out.append((int(seeds[r]), int(k[r]), group, float(1 / (1 + np.exp(-z[r])))))
            got += 1
        if got < want:
            raise ValueError(f"only {got} {group} positions available")
    return out


def tau(w: np.ndarray, n: int) -> float:
    """The standard deviation of the true win rates behind observed rates w,
    each from n playouts: var(w) minus the binomial part, mean(w(1-w))/(n-1)."""
    t2 = np.var(w, ddof=1) - np.mean(w * (1 - w)) / (n - 1)
    return float(np.sqrt(max(t2, 0.0)))


def interval(stat, x: list[np.ndarray], boot: int, seed: int) -> tuple[float, float]:
    rng = np.random.default_rng(seed)
    m = len(x[0])
    vals = [stat(*[a[at] for a in x]) for at in (rng.integers(0, m, m) for _ in range(boot))]
    lo, hi = np.percentile(vals, [2.5, 97.5])
    return float(lo), float(hi)


def report(rows: list[dict], meta: dict, boot: int) -> dict:
    """The statistics of the decision rule (research note)."""
    by = {}
    for r in rows:
        key = (int(r["seed"]), int(r["k"]))
        by.setdefault(key, {"group": r["group"], "BotFirst": [], "RandomFirst": []})[r["arm"]].append(float(r["result"]))
    pred = {(int(s), int(k)): p for s, k, p in zip(meta["seed"], meta["k"], meta["p"])}
    out = {}
    for gi, group in enumerate(GROUPS):
        keys = [key for key, v in by.items() if v["group"] == group]
        if not keys:
            continue
        n = min(len(by[key]["BotFirst"]) for key in keys)
        wb = np.array([np.mean(by[key]["BotFirst"][:n]) for key in keys])
        wr = np.array([np.mean(by[key]["RandomFirst"][:n]) for key in keys])
        p = np.array([pred[key] for key in keys])
        diff = wb - wr
        res = {
            "positions": len(keys),
            "playouts_per_arm": n,
            "mean_win_rate_bot_first": float(wb.mean()),
            "tau": tau(wb, n),
            "tau_interval": interval(lambda a: tau(a, n), [wb], boot, 10 + gi),
            "noise_sd_one_position": float(np.sqrt(0.25 / n)),
            "first_move_value": float(diff.mean()),
            "first_move_interval": interval(lambda a: float(a.mean()), [diff], boot, 20 + gi),
            "a128_correlation": float(np.corrcoef(p, wb)[0, 1]) if np.std(p) > 0 and np.std(wb) > 0 else None,
            "a128_correlation_interval": interval(lambda a, b: float(np.corrcoef(a, b)[0, 1]) if np.std(a) > 0 and np.std(b) > 0 else 0.0, [p, wb], boot, 30 + gi),
            "a128_mean_abs_prediction": float(np.mean(np.abs(p - 0.5))),
        }
        out[group] = res
    e, late = out.get("early"), out.get("late")
    verdict = {}
    if late is not None:
        verdict["control_detects_spread"] = bool(late["tau_interval"][0] > 0.10)
    if e is not None:
        lo, hi = e["tau_interval"]
        verdict["early_positions"] = "balanced" if hi <= 0.10 else "decided" if lo >= 0.10 else "inconclusive"
        lo, hi = e["first_move_interval"]
        verdict["early_first_move"] = "changes nothing" if (lo >= -0.05 and hi <= 0.05) else "matters" if lo > 0.05 else "inconclusive"
        if late is not None and not verdict["control_detects_spread"]:
            verdict["early_positions"] = "inconclusive (the control shows no spread)"
    out["verdict"] = verdict
    return out


def corr(a: np.ndarray, b: np.ndarray) -> float | None:
    return float(np.corrcoef(a, b)[0, 1]) if len(a) > 1 and np.std(a) > 0 and np.std(b) > 0 else None


def win_rates(rows: list[dict]) -> dict[tuple[int, int], tuple[str, float]]:
    """Per position (seed, k): its group and the BotFirst win rate of the
    side to move, over the same number of playouts for every position."""
    by: dict[tuple[int, int], dict] = {}
    for r in rows:
        if r["arm"] == "BotFirst":
            by.setdefault((int(r["seed"]), int(r["k"])), {"group": r["group"], "w": []})["w"].append(float(r["result"]))
    if not by:
        raise ValueError("no BotFirst playouts")
    n = min(len(v["w"]) for v in by.values())
    return {key: (v["group"], float(np.mean(v["w"][:n]))) for key, v in by.items()}


def teacher(rows: list[dict], baseline: dict, scores: list[tuple[int, list[dict]]], boot: int, a128: dict | None = None) -> dict:
    """The statistics and the verdict of step 0 (the rule of the research
    note): per node count and group, the correlation of the teacher's
    probability with the win rate and its mean distance from 50%, with
    95% bootstrap intervals over positions, and the same without the forced
    rows (reported only). With `a128` (per (seed, k) A128's probability,
    from #205's SAMPLE.npz), A128's numbers on the same positions without
    the teacher's forced ones too (reported only)."""
    wr = win_rates(rows)
    out: dict = {"baseline": {g: {"a128_correlation": baseline[g]["a128_correlation"], "a128_mean_abs_prediction": baseline[g]["a128_mean_abs_prediction"]} for g in GROUPS if g in baseline}}
    depths = []
    for di, (nodes, srows) in enumerate(sorted(scores, key=lambda x: x[0])):
        pred = {}
        for r in srows:
            key = (int(r["seed"]), int(r["k"]))
            if key in pred:
                raise ValueError(f"{nodes} nodes: position {key} scored twice")
            pred[key] = (float(r["p"]), r["forced"] == "1", int(r["nodes"]), r["group"])
        missing = sorted(set(wr) - set(pred))
        if missing:
            raise ValueError(f"{nodes} nodes: {len(missing)} positions not scored, e.g. {missing[0]}")
        res: dict = {"nodes": nodes}
        for gi, group in enumerate(GROUPS):
            keys = sorted(k for k, (g, _) in wr.items() if g == group)
            if not keys:
                continue
            for k in keys:
                if pred[k][3] != group:
                    raise ValueError(f"{nodes} nodes: position {k} is {pred[k][3]} in the scores, {group} in the playouts")
            w = np.array([wr[k][1] for k in keys])
            p = np.array([pred[k][0] for k in keys])
            forced = np.array([pred[k][1] for k in keys])
            open_ = ~forced
            res[group] = {
                "positions": len(keys),
                "forced": int(forced.sum()),
                "correlation": corr(p, w),
                "correlation_interval": interval(lambda a, b: corr(a, b) or 0.0, [p, w], boot, 40 + 10 * di + gi),
                "mean_abs_prediction": float(np.mean(np.abs(p - 0.5))),
                "mean_abs_interval": interval(lambda a: float(np.mean(np.abs(a - 0.5))), [p], boot, 45 + 10 * di + gi),
                "correlation_without_forced": corr(p[open_], w[open_]),
                "mean_abs_without_forced": float(np.mean(np.abs(p[open_] - 0.5))) if open_.any() else None,
                "mean_nodes": float(np.mean([pred[k][2] for k in keys])),
            }
            if a128 is not None:
                pa = np.array([a128[k] for k in keys])
                res[group]["a128_correlation_without_forced"] = corr(pa[open_], w[open_])
                res[group]["a128_mean_abs_without_forced"] = float(np.mean(np.abs(pa[open_] - 0.5))) if open_.any() else None
        e, b = res.get("early"), out["baseline"].get("early")
        res["passes"] = bool(
            e is not None
            and b is not None
            and e["correlation"] is not None
            and e["correlation"] > b["a128_correlation"]
            and e["mean_abs_prediction"] > b["a128_mean_abs_prediction"]
        )
        depths.append(res)
    out["depths"] = depths
    passing = [d["nodes"] for d in depths if d["passes"]]
    out["verdict"] = {"chosen_nodes": min(passing) if passing else None, "stage1": "pass" if passing else "stop"}
    return out


# Ranking (#232) ----------------------------------------------------------------

CLOSE = 0.75  # a scorer within this fraction of the ceiling ranks "close to" it
CLOSES = 0.25  # the deep search closes a gap when it gains this much of the ceiling
MIN_CEILING = 0.10  # below this (or an interval reaching 0) the set cannot order children


def kendall_tau_b(x, y) -> float:
    """Kendall's tau-b of two equally long sequences; 0 when either is
    constant (no order to agree with)."""
    x = np.asarray(x, dtype=float)
    y = np.asarray(y, dtype=float)
    i, j = np.triu_indices(len(x), 1)
    dx = np.sign(x[i] - x[j])
    dy = np.sign(y[i] - y[j])
    nx = np.count_nonzero(dx)
    ny = np.count_nonzero(dy)
    if nx == 0 or ny == 0:
        return 0.0
    return float(np.sum(dx * dy) / np.sqrt(nx * ny))


def arm_playouts(rows: list[dict]) -> dict[tuple[int, int], dict]:
    """Per position (seed, k): its group and, per arm, the results of its
    playouts in playout order."""
    by: dict[tuple[int, int], dict] = {}
    for r in rows:
        key = (int(r["seed"]), int(r["k"]))
        v = by.setdefault(key, {"group": r["group"], "arms": {}})
        v["arms"].setdefault(r["arm"], []).append((int(r["playout"]), float(r["result"])))
    for key, v in by.items():
        arms = v["arms"]
        ns = {len(a) for a in arms.values()}
        if len(arms) < 3 or len(ns) != 1:
            raise ValueError(f"position {key}: needs at least 3 arms with the same number of playouts, got {({a: len(x) for a, x in arms.items()})}")
        v["arms"] = {a: np.array([res for _, res in sorted(x)]) for a, x in arms.items()}
    return by


def ranking(rows: list[dict], scores: list[tuple[str, list[dict]]], splits: int, boot: int, seed: int = 20261213) -> dict:
    """The statistics and the verdict of step 1 (the rule of the research note
    .ai/specs/research/2026-12-13-move-ranking/README.md)."""
    by = arm_playouts(rows)
    arms_of = {key: sorted(v["arms"]) for key, v in by.items()}
    # positions whose children all have the same win rate give no order: dropped
    keys = sorted(k for k, v in by.items() if len({float(x.mean()) for x in v["arms"].values()}) > 1)
    dropped = sorted(set(by) - set(keys))
    sc: dict[str, dict] = {}
    for name, srows in scores:
        d: dict = {}
        for r in srows:
            key = (int(r["seed"]), int(r["k"]))
            if (key, r["arm"]) in d:
                raise ValueError(f"{name}: child {key} {r['arm']} scored twice")
            d[(key, r["arm"])] = (int(r["score"]), r["forced"] == "1")
        for key in keys:
            for a in arms_of[key]:
                if (key, a) not in d:
                    raise ValueError(f"{name}: child {key} {a} not scored")
        sc[name] = d
    rng = np.random.default_rng(seed)
    gain_rng = np.random.default_rng(seed + 1)
    gains: list[float] = []
    per: dict = {"ceiling": [], "ceiling_full": []}
    for name in sc:
        per[name] = []
        per[name + "_full"] = []
    for key in keys:
        arms = arms_of[key]
        res = np.stack([by[key]["arms"][a] for a in arms])
        n = res.shape[1]
        half = n // 2
        full = res.mean(axis=1)
        hh = []
        sh: dict[str, list[float]] = {name: [] for name in sc}
        for _ in range(splits):
            perm = np.argsort(rng.random(res.shape), axis=1)
            a = np.take_along_axis(res, perm[:, :half], axis=1).mean(axis=1)
            b = np.take_along_axis(res, perm[:, half : 2 * half], axis=1).mean(axis=1)
            hh.append(kendall_tau_b(a, b))
            for name, d in sc.items():
                s = [d[(key, arm)][0] for arm in arms]
                sh[name].append((kendall_tau_b(s, a) + kendall_tau_b(s, b)) / 2)
        per["ceiling"].append(float(np.mean(hh)))
        # reported only: the child best by one half, measured on the other half,
        # against the bot's child (no selection bias from reusing the same games)
        if "BotFirst" in arms:
            bi = arms.index("BotFirst")
            g = []
            for _ in range(splits):
                perm = np.argsort(gain_rng.random(res.shape), axis=1)
                a = np.take_along_axis(res, perm[:, :half], axis=1).mean(axis=1)
                b = np.take_along_axis(res, perm[:, half : 2 * half], axis=1).mean(axis=1)
                g.append((b[int(np.argmax(a))] - b[bi] + a[int(np.argmax(b))] - a[bi]) / 2)
            gains.append(float(np.mean(g)))
        for name, d in sc.items():
            s = [d[(key, arm)][0] for arm in arms]
            per[name].append(float(np.mean(sh[name])))
            per[name + "_full"].append(kendall_tau_b(s, full))
    arr = {k: np.array(v) for k, v in per.items()}
    c = float(arr["ceiling"].mean()) if keys else 0.0

    def ci(x, s):
        return interval(lambda a: float(a.mean()), [x], boot, s) if len(x) else (0.0, 0.0)

    out: dict = {
        "positions": len(keys),
        "dropped_all_equal": [list(k) for k in dropped],
        "children_per_position": sorted({len(a) for a in arms_of.values()}),
        "playouts_per_child": sorted({len(x) for v in by.values() for x in v["arms"].values()}),
        "splits": splits,
        "ceiling": c,
        "ceiling_interval": ci(arr["ceiling"], 60),
        "scorers": {},
    }
    if keys:
        # reported only: the ceiling against all the playouts, from the split-half
        # tau via r = sin(pi tau / 2) and Spearman-Brown (bivariate normal)
        r = np.sin(np.pi * max(c, 0.0) / 2)
        rel = 2 * r / (1 + r)
        out["ceiling_full_estimate"] = float(2 / np.pi * np.arcsin(np.sqrt(rel)))
        out["ceiling_vs_half_estimate"] = float(2 / np.pi * np.arcsin(np.sqrt(r)))
    for i, name in enumerate(sc):
        t = float(arr[name].mean()) if keys else 0.0
        diff = arr[name] - arr["ceiling"]
        ratio_boot = interval(lambda a, b: float(a.mean() / b.mean()) if b.mean() > 0 else 0.0, [arr[name], arr["ceiling"]], boot, 70 + i) if keys else (0.0, 0.0)
        forced_children = sum(1 for key in keys for a in arms_of[key] if sc[name][(key, a)][1])
        bot_best = sum(1 for key in keys if max(arms_of[key], key=lambda a: (sc[name][(key, a)][0], a == "BotFirst")) == "BotFirst")
        out["scorers"][name] = {
            "tau": t,
            "tau_interval": ci(arr[name], 61 + i),
            "ratio_to_ceiling": t / c if c > 0 else None,
            "ratio_interval": ratio_boot,
            "minus_ceiling_interval": ci(diff, 80 + i),
            "tau_full": float(arr[name + "_full"].mean()) if keys else 0.0,
            "tau_full_interval": ci(arr[name + "_full"], 90 + i),
            "forced_children": forced_children,
            "positions_bot_move_ranked_first": bot_best,
        }
    # reported only: how the bot's own move does against the random ones
    if keys:
        bot = np.array([by[k]["arms"]["BotFirst"].mean() for k in keys])
        rnd = np.array([np.mean([by[k]["arms"][a].mean() for a in arms_of[k] if a != "BotFirst"]) for k in keys])
        best = sum(1 for k in keys if by[k]["arms"]["BotFirst"].mean() >= max(by[k]["arms"][a].mean() for a in arms_of[k]))
        out["bot_move"] = {
            "mean_win_rate": float(bot.mean()),
            "mean_random_win_rate": float(rnd.mean()),
            "value_over_random": float((bot - rnd).mean()),
            "value_interval": ci(bot - rnd, 99),
            "positions_best_by_playouts": best,
        }
        if gains:
            ga = np.array(gains)
            out["bot_move"]["best_child_gain"] = float(ga.mean())
            out["bot_move"]["best_child_gain_interval"] = ci(ga, 98)
    out["verdict"] = ranking_verdict(out)
    return out


def ranking_verdict(out: dict) -> dict:
    """The rule (point estimates; intervals reported only): see the module
    constants and the research note."""
    c = out["ceiling"]
    lo = out["ceiling_interval"][0]
    sc = out["scorers"]
    if not {"static", "200k"} <= set(sc):
        # other scorers only (E44's models, #233): the measures, no verdict
        return {"result": "not applicable (the rule needs static and 200k)"}
    if c < MIN_CEILING or lo <= 0:
        return {"result": "inconclusive", "e46": "not started", "why": f"ceiling {c:.3f} (interval from {lo:.3f}): the playouts cannot order the children"}
    rs = sc["static"]["tau"] / c
    rd = sc["200k"]["tau"] / c
    if rs >= CLOSE:
        return {"result": "no ranking gap", "e46": "not started", "static_ratio": rs, "deep_ratio": rd}
    if rd >= CLOSE or rd - rs >= CLOSES:
        return {"result": "ranking gap, the search closes it", "e46": "may start", "static_ratio": rs, "deep_ratio": rd}
    return {"result": "ranking gap in both", "e46": "not started", "static_ratio": rs, "deep_ratio": rd}


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description="Are early positions decided?")
    sub = ap.add_subparsers(dest="cmd", required=True)
    ph = sub.add_parser("phases")
    ph.add_argument("cache")
    ph.add_argument("preds", nargs="+")
    s = sub.add_parser("sample")
    s.add_argument("cache")
    s.add_argument("pred")
    s.add_argument("out_txt")
    s.add_argument("out_npz")
    s.add_argument("--early", type=int, default=100)
    s.add_argument("--late", type=int, default=50)
    r = sub.add_parser("report")
    r.add_argument("playouts")
    r.add_argument("sample")
    r.add_argument("--boot", type=int, default=2000)
    r.add_argument("--json")
    t = sub.add_parser("teacher")
    t.add_argument("playouts")
    t.add_argument("baseline")
    t.add_argument("scores", nargs="+", help="NODES=SCORES.csv, the output of bot-tune score")
    t.add_argument("--boot", type=int, default=2000)
    t.add_argument("--sample", help="#205's SAMPLE.npz: A128 without the forced positions too")
    t.add_argument("--json")
    g = sub.add_parser("ranking")
    g.add_argument("playouts")
    g.add_argument("scores", nargs="+", help="NAME=SCORES.csv, the output of bot-tune score --arms N; the rule needs static= and 200k=")
    g.add_argument("--splits", type=int, default=200)
    g.add_argument("--boot", type=int, default=2000)
    g.add_argument("--json")
    o = ap.parse_args(argv)
    try:
        if o.cmd == "phases":
            d = mc.load_cache(o.cache)
            preds = {}
            for p in o.preds:
                with np.load(p) as z:
                    preds[str(z["name"])] = z["z"]
            print(json.dumps(phases(d, preds), indent=1))
        elif o.cmd == "sample":
            d = mc.load_cache(o.cache)
            with np.load(o.pred) as z:
                pz = z["z"]
            got = sample(d, pz, o.early, o.late)
            with open(o.out_txt, "w") as f:
                f.write("".join(f"{sd},{k},{g}\n" for sd, k, g, _ in got))
            np.savez(o.out_npz, seed=[g[0] for g in got], k=[g[1] for g in got], group=[g[2] for g in got], p=[g[3] for g in got])
            print(f"{len(got)} positions")
        elif o.cmd == "ranking":
            with open(o.playouts, newline="") as f:
                rows = list(csv.DictReader(f))
            scores = []
            for spec in o.scores:
                name, sep, path = spec.partition("=")
                if not sep or not name:
                    raise ValueError(f"expected NAME=SCORES.csv, got {spec}")
                with open(path, newline="") as f:
                    scores.append((name, list(csv.DictReader(f))))
            if not {"static", "200k"} <= {n for n, _ in scores}:
                raise ValueError("the rule needs static=SCORES.csv and 200k=SCORES.csv")
            res = ranking(rows, scores, o.splits, o.boot)
            text = json.dumps(res, indent=1)
            if o.json:
                train.replace_file(o.json, text + "\n")
            print(text)
        elif o.cmd == "teacher":
            with open(o.playouts, newline="") as f:
                rows = list(csv.DictReader(f))
            with open(o.baseline) as f:
                baseline = json.load(f)
            scores = []
            for spec in o.scores:
                nodes, sep, path = spec.partition("=")
                if not sep or not nodes.isdigit():
                    raise ValueError(f"expected NODES=SCORES.csv, got {spec}")
                with open(path, newline="") as f:
                    scores.append((int(nodes), list(csv.DictReader(f))))
            a128 = None
            if o.sample:
                with np.load(o.sample) as z:
                    a128 = {(int(sd), int(k)): float(p) for sd, k, p in zip(z["seed"], z["k"], z["p"])}
            res = teacher(rows, baseline, scores, o.boot, a128)
            text = json.dumps(res, indent=1)
            if o.json:
                train.replace_file(o.json, text + "\n")
            print(text)
        else:
            with open(o.playouts, newline="") as f:
                rows = list(csv.DictReader(f))
            with np.load(o.sample) as z:
                meta = {k: z[k] for k in z.files}
            res = report(rows, meta, o.boot)
            text = json.dumps(res, indent=1)
            if o.json:
                train.replace_file(o.json, text + "\n")
            print(text)
    except (ValueError, KeyError) as e:
        print(f"early_positions.py: {e}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
