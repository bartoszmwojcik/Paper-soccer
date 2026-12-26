#!/usr/bin/env python3
"""The measures and the verdict of the grading-stability experiment.

Training mode, step 1: brief
.ai/specs/briefs/2026-12-26-training-mode-grading-stability.md, research note
.ai/specs/research/2026-12-26-grading-stability/README.md (the decision rule
there was committed before the run). Standard library only.

    python3 learn/grading_stability.py LOW.csv HIGH.csv \
        --times LOW-times.csv HIGH-times.csv [--json report.json]

LOW.csv and HIGH.csv are `bot-tune grade` outputs of the same games file at
the two budgets (200 000 and 1 000 000 nodes); the times files are their
`--times` outputs.
"""

import argparse
import csv
import json
import math
import sys
from pathlib import Path

GRADES = ("best", "good", "inaccuracy", "mistake", "blunder", "missed-win")
UNGRADED = ("lost", "single")
PHASES = ("early", "middle", "late")
# the rule of the research note
FLIP_LIMIT = 0.20
MIN_PHASE_MOVES = 30
# reported only: three coarse classes
COARSE = {"best": "ok", "good": "ok", "inaccuracy": "inaccuracy", "mistake": "bad", "blunder": "bad", "missed-win": "bad"}


def phase_of(k):
    """Early: complete moves 0-9, middle 10-29, late 30 on (both sides counted)."""
    if k < 10:
        return "early"
    if k < 30:
        return "middle"
    return "late"


def read_grades(path):
    with open(path, newline="") as f:
        rows = list(csv.DictReader(f))
    out = {}
    for r in rows:
        key = (r["game"], int(r["k"]))
        if key in out:
            raise ValueError(f"{path}: move {key} twice")
        if r["verdict"] not in GRADES + UNGRADED:
            raise ValueError(f"{path}: unknown verdict {r['verdict']!r}")
        out[key] = r
    return out


def read_times(path):
    with open(path, newline="") as f:
        return list(csv.DictReader(f))


def grade(r):
    """The move's grade, or None when it is not graded."""
    return r["verdict"] if r["verdict"] in GRADES else None


def wilson(k, n, z=1.96):
    if n == 0:
        return (0.0, 0.0)
    p = k / n
    d = 1 + z * z / n
    c = (p + z * z / (2 * n)) / d
    h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / d
    return (max(0.0, c - h), min(1.0, c + h))


def who_kind(r):
    return "human" if r["who"] == "human" else "bot"


def measures(pairs):
    """The measures over a list of (low row, high row) of one move each."""
    n = len(pairs)
    either = [(a, b) for a, b in pairs if grade(a) is not None or grade(b) is not None]
    flips = [(a, b) for a, b in either if grade(a) != grade(b)]
    both = [(a, b) for a, b in either if grade(a) is not None and grade(b) is not None]
    coarse_flips = [(a, b) for a, b in both if COARSE[grade(a)] != COARSE[grade(b)]]
    only_low = sum(a["only"] == "1" for a, _ in pairs)
    only_high = sum(b["only"] == "1" for _, b in pairs)
    only_both = sum(a["only"] == "1" and b["only"] == "1" for a, b in pairs)
    only_either = sum(a["only"] == "1" or b["only"] == "1" for a, b in pairs)
    bril_low = sum(a["brilliant"] == "1" for a, _ in pairs)
    bril_high = sum(b["brilliant"] == "1" for _, b in pairs)
    bril_both = sum(a["brilliant"] == "1" and b["brilliant"] == "1" for a, b in pairs)
    bril_either = sum(a["brilliant"] == "1" or b["brilliant"] == "1" for a, b in pairs)
    lo, hi = wilson(len(flips), len(either))
    return {
        "moves": n,
        "graded_either": len(either),
        "graded_low": sum(grade(a) is not None for a, _ in pairs),
        "graded_high": sum(grade(b) is not None for _, b in pairs),
        "graded_share_low": share(sum(grade(a) is not None for a, _ in pairs), n),
        "graded_share_high": share(sum(grade(b) is not None for _, b in pairs), n),
        "flips": len(flips),
        "flip_share": share(len(flips), len(either)),
        "flip_interval": [lo, hi],
        "graded_both": len(both),
        "coarse_flips": len(coarse_flips),
        "coarse_flip_share": share(len(coarse_flips), len(both)),
        "only_low": only_low,
        "only_high": only_high,
        "only_both": only_both,
        "only_agree": share(only_both, only_either),
        "brilliant_low": bril_low,
        "brilliant_high": bril_high,
        "brilliant_both": bril_both,
        "brilliant_agree": share(bril_both, bril_either),
        "exact_low": sum(a["exact"] == "1" and grade(a) is not None for a, _ in pairs),
        "exact_high": sum(b["exact"] == "1" and grade(b) is not None for _, b in pairs),
    }


def share(k, n):
    return k / n if n else None


def transitions(pairs):
    """How the grades at the low budget become those at the high one."""
    t = {}
    for a, b in pairs:
        key = f"{grade(a) or a['verdict']}->{grade(b) or b['verdict']}"
        t[key] = t.get(key, 0) + 1
    return dict(sorted(t.items(), key=lambda kv: -kv[1]))


def cpu(times):
    secs = [float(t["seconds"]) for t in times]
    moves = [int(t["rows"]) for t in times]
    nodes = [int(t["nodes"]) for t in times]
    secs_sorted = sorted(secs)
    m = len(secs)
    return {
        "games": m,
        "seconds_total": sum(secs),
        "seconds_mean": sum(secs) / m if m else None,
        "seconds_median": (secs_sorted[(m - 1) // 2] + secs_sorted[m // 2]) / 2 if m else None,
        "seconds_max": max(secs) if m else None,
        "seconds_per_move": sum(secs) / sum(moves) if sum(moves) else None,
        "nodes_per_second": sum(nodes) / sum(secs) if sum(secs) else None,
    }


def verdict(by_phase):
    """The rule: every phase with at least MIN_PHASE_MOVES moves graded at
    either budget flips at most FLIP_LIMIT; smaller phases are reported, not
    decided."""
    decided = {p: m for p, m in by_phase.items() if m["graded_either"] >= MIN_PHASE_MOVES}
    failing = [p for p, m in decided.items() if m["flip_share"] > FLIP_LIMIT]
    if not decided:
        return {"pass": None, "decided": [], "failing": [], "why": "no phase has enough graded moves"}
    return {"pass": not failing, "decided": sorted(decided, key=PHASES.index), "failing": sorted(failing, key=PHASES.index)}


def report(low, high, low_times=None, high_times=None):
    if set(low) != set(high):
        missing = sorted(set(low) ^ set(high))[:5]
        raise ValueError(f"the two files grade different moves, e.g. {missing}")
    keys = sorted(low)
    pairs = [(low[k], high[k]) for k in keys]
    by_phase = {p: measures([(a, b) for a, b in pairs if phase_of(int(a["k"])) == p]) for p in PHASES}
    out = {
        "overall": measures(pairs),
        "phases": by_phase,
        "who": {w: measures([(a, b) for a, b in pairs if who_kind(a) == w]) for w in ("human", "bot")},
        "transitions": transitions(pairs),
        "rule": {"flip_limit": FLIP_LIMIT, "min_phase_moves": MIN_PHASE_MOVES, **verdict(by_phase)},
    }
    if low_times is not None and high_times is not None:
        out["cpu"] = {"low": cpu(low_times), "high": cpu(high_times)}
    return out


def pct(x):
    return "-" if x is None else f"{100 * x:.1f}%"


def print_report(r, f=sys.stdout):
    cols = ("moves", "graded_either", "flips", "flip_share", "flip_interval", "graded_share_low", "graded_share_high", "coarse_flip_share", "only_low", "only_high", "only_both", "brilliant_low", "brilliant_high", "brilliant_both")
    print("group," + ",".join(cols), file=f)
    rows = [("overall", r["overall"])] + [(p, r["phases"][p]) for p in PHASES] + [(w, r["who"][w]) for w in ("human", "bot")]
    for name, m in rows:
        vals = []
        for c in cols:
            v = m[c]
            if c == "flip_interval":
                vals.append(f"{pct(v[0])}-{pct(v[1])}")
            elif c.endswith("share"):
                vals.append(pct(v))
            else:
                vals.append(str(v))
        print(name + "," + ",".join(vals), file=f)
    rule = r["rule"]
    state = {True: "PASS", False: "FAIL", None: "UNDECIDED"}[rule["pass"]]
    print(f"rule: flips <= {pct(rule['flip_limit'])} in every phase with >= {rule['min_phase_moves']} graded moves: {state} (decided: {', '.join(rule['decided']) or '-'}; failing: {', '.join(rule['failing']) or '-'})", file=f)
    if "cpu" in r:
        for b in ("low", "high"):
            c = r["cpu"][b]
            print(f"cpu {b}: {c['games']} games, mean {c['seconds_mean']:.1f} s, median {c['seconds_median']:.1f} s, max {c['seconds_max']:.1f} s per game; {c['seconds_per_move']:.2f} s per move; {c['nodes_per_second']:.0f} nodes/s", file=f)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("low")
    ap.add_argument("high")
    ap.add_argument("--times", nargs=2, metavar=("LOW_TIMES", "HIGH_TIMES"))
    ap.add_argument("--json")
    a = ap.parse_args(argv)
    lt, ht = (read_times(a.times[0]), read_times(a.times[1])) if a.times else (None, None)
    r = report(read_grades(a.low), read_grades(a.high), lt, ht)
    print_report(r)
    if a.json:
        Path(a.json).write_text(json.dumps(r, indent=2, sort_keys=True) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
