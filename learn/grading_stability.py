#!/usr/bin/env python3
"""The measures and the verdict of the grading-stability experiment.

Training mode, step 1: brief
.ai/specs/briefs/2026-12-26-training-mode-grading-stability.md, research note
.ai/specs/research/2026-12-26-grading-stability/README.md (the decision rule
there was committed before the run). Standard library only.

    python3 learn/grading_stability.py LOW.csv HIGH.csv \
        --times LOW-times.csv HIGH-times.csv [--json report.json] [--scheme 1b|2] \
        [--versus OTHER-LOW.csv OTHER-HIGH.csv --versus-scheme 1b]

--scheme 1b (step 1b, .ai/specs/research/2026-12-26-grading-stability-1b/):
a flip is a change of class (fine / inaccuracy / mistake or worse); early
moves are graded only by exact verdicts; a brilliant move is an only move
that the public level 4 (rung 4, search-access:200000) misses; the rule
decides on the middle and late phases.

--scheme 2 (#400, .ai/specs/research/2026-12-28-grading-stability-2/): the
same measures and the same rule as 1b. Scheme 2 changes only how
`bot-tune grade` computes the drop (the chance after the engine's move minus
the chance after the played one), so the rows are read as 1b's.

--versus: the same games graded under another scheme at the same two budgets
(e.g. 1b): its measures beside these, and per budget how many moves change
grade and class from the other scheme to this one, with examples.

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


# step 1b: the rung of the public level 4 in the rungs column
LEVEL4_RUNG = 3
PHASES_1B = ("middle", "late")
# schemes read with step 1b's measures and rule
SCHEMES_1B = ("1b", "2")
VERSUS_EXAMPLES = 8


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


def grade_1b(r):
    """Step 1b: the grade, except that an early move is graded only by an
    exact verdict."""
    g = grade(r)
    if g is not None and phase_of(int(r["k"])) == "early" and r["exact"] != "1":
        return None
    return g


def coarse_1b(r):
    g = grade_1b(r)
    return None if g is None else COARSE[g]


def brilliant_1b(r):
    return r["only"] == "1" and len(r["rungs"]) > LEVEL4_RUNG and r["rungs"][LEVEL4_RUNG] == "0"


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


def measures(pairs, scheme="1"):
    """The measures over a list of (low row, high row) of one move each."""
    if scheme in SCHEMES_1B:
        return measures_1b(pairs)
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


def measures_1b(pairs):
    """Step 1b: flips of class over moves graded (1b) at either budget."""
    n = len(pairs)
    either = [(a, b) for a, b in pairs if grade_1b(a) is not None or grade_1b(b) is not None]
    flips = [(a, b) for a, b in either if coarse_1b(a) != coarse_1b(b)]
    fine_flips = [(a, b) for a, b in either if grade_1b(a) != grade_1b(b)]
    serious = [(a, b) for a, b in either if {coarse_1b(a), coarse_1b(b)} == {"ok", "bad"}]
    lo, hi = wilson(len(flips), len(either))
    only_either = sum(a["only"] == "1" or b["only"] == "1" for a, b in pairs)
    only_both = sum(a["only"] == "1" and b["only"] == "1" for a, b in pairs)
    bl = [brilliant_1b(a) for a, _ in pairs]
    bh = [brilliant_1b(b) for _, b in pairs]
    b_both = sum(x and y for x, y in zip(bl, bh))
    b_either = sum(x or y for x, y in zip(bl, bh))
    return {
        "moves": n,
        "graded_either": len(either),
        "graded_low": sum(grade_1b(a) is not None for a, _ in pairs),
        "graded_high": sum(grade_1b(b) is not None for _, b in pairs),
        "graded_share_low": share(sum(grade_1b(a) is not None for a, _ in pairs), n),
        "graded_share_high": share(sum(grade_1b(b) is not None for _, b in pairs), n),
        "flips": len(flips),
        "flip_share": share(len(flips), len(either)),
        "flip_interval": [lo, hi],
        "fine_flips": len(fine_flips),
        "fine_flip_share": share(len(fine_flips), len(either)),
        "serious_flips": len(serious),
        "serious_flip_share": share(len(serious), len(either)),
        "missed_win_low": sum(grade_1b(a) == "missed-win" for a, _ in pairs),
        "missed_win_high": sum(grade_1b(b) == "missed-win" for _, b in pairs),
        "only_low": sum(a["only"] == "1" for a, _ in pairs),
        "only_high": sum(b["only"] == "1" for _, b in pairs),
        "only_both": only_both,
        "only_agree": share(only_both, only_either),
        "brilliant_low": sum(bl),
        "brilliant_high": sum(bh),
        "brilliant_both": b_both,
        "brilliant_agree": share(b_both, b_either),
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


def verdict_1b(by_phase):
    """Step 1b's rule: the middle and late phases, each with at least
    MIN_PHASE_MOVES moves graded at either budget, flip class at most
    FLIP_LIMIT; a phase with fewer moves does not decide; early is reported."""
    decided = {p: by_phase[p] for p in PHASES_1B if by_phase[p]["graded_either"] >= MIN_PHASE_MOVES}
    failing = [p for p, m in decided.items() if m["flip_share"] > FLIP_LIMIT]
    if not decided:
        return {"pass": None, "decided": [], "failing": [], "why": "no deciding phase has enough graded moves"}
    return {"pass": not failing, "decided": sorted(decided, key=PHASES.index), "failing": sorted(failing, key=PHASES.index)}


def verdict(by_phase):
    """The rule: every phase with at least MIN_PHASE_MOVES moves graded at
    either budget flips at most FLIP_LIMIT; smaller phases are reported, not
    decided."""
    decided = {p: m for p, m in by_phase.items() if m["graded_either"] >= MIN_PHASE_MOVES}
    failing = [p for p, m in decided.items() if m["flip_share"] > FLIP_LIMIT]
    if not decided:
        return {"pass": None, "decided": [], "failing": [], "why": "no phase has enough graded moves"}
    return {"pass": not failing, "decided": sorted(decided, key=PHASES.index), "failing": sorted(failing, key=PHASES.index)}


def report(low, high, low_times=None, high_times=None, scheme="1", groups=None):
    if set(low) != set(high):
        missing = sorted(set(low) ^ set(high))[:5]
        raise ValueError(f"the two files grade different moves, e.g. {missing}")
    keys = sorted(low)
    pairs = [(low[k], high[k]) for k in keys]
    by_phase = {p: measures([(a, b) for a, b in pairs if phase_of(int(a["k"])) == p], scheme) for p in PHASES}
    rule = verdict_1b(by_phase) if scheme in SCHEMES_1B else verdict(by_phase)
    out = {
        "scheme": scheme,
        "overall": measures(pairs, scheme),
        "phases": by_phase,
        "who": {w: measures([(a, b) for a, b in pairs if who_kind(a) == w], scheme) for w in ("human", "bot")},
        "transitions": transitions(pairs),
        "rule": {"flip_limit": FLIP_LIMIT, "min_phase_moves": MIN_PHASE_MOVES, **rule},
    }
    if groups:
        # reported only: the same measures per group of games (e.g. held-out
        # matches and step 1's people's games), each with its own rule reading
        out["groups"] = {}
        for name, ids in groups.items():
            sub = [(a, b) for a, b in pairs if a["game"] in ids]
            ph = {p: measures([(a, b) for a, b in sub if phase_of(int(a["k"])) == p], scheme) for p in PHASES}
            out["groups"][name] = {"overall": measures(sub, scheme), "phases": ph, "rule": verdict_1b(ph) if scheme in SCHEMES_1B else verdict(ph)}
    if low_times is not None and high_times is not None:
        out["cpu"] = {"low": cpu(low_times), "high": cpu(high_times)}
    return out


def pct(x):
    return "-" if x is None else f"{100 * x:.1f}%"


def print_report(r, f=sys.stdout):
    if r.get("scheme") in SCHEMES_1B:
        return print_report_1b(r, f)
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


def print_report_1b(r, f=sys.stdout):
    cols = ("moves", "graded_either", "flips", "flip_share", "flip_interval", "fine_flip_share", "serious_flip_share", "graded_share_low", "graded_share_high", "missed_win_low", "missed_win_high", "only_low", "only_high", "only_both", "brilliant_low", "brilliant_high", "brilliant_both")
    print("group," + ",".join(cols), file=f)
    rows = [("overall", r["overall"])] + [(p, r["phases"][p]) for p in PHASES] + [(w, r["who"][w]) for w in ("human", "bot")]
    for gname, g in (r.get("groups") or {}).items():
        rows += [(f"{gname}:overall", g["overall"])] + [(f"{gname}:{p}", g["phases"][p]) for p in PHASES]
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
    label = "rule 1b" if r["scheme"] == "1b" else f"rule 1b (scheme {r['scheme']})"
    print(f"{label}: class flips <= {pct(rule['flip_limit'])} in middle and late, each with >= {rule['min_phase_moves']} graded moves: {state} (decided: {', '.join(rule['decided']) or '-'}; failing: {', '.join(rule['failing']) or '-'})", file=f)
    for gname, g in (r.get("groups") or {}).items():
        gs_ = {True: "pass", False: "fail", None: "undecided"}[g["rule"]["pass"]]
        print(f"  group {gname} (reported only): {gs_}", file=f)
    if "cpu" in r:
        for b in ("low", "high"):
            c = r["cpu"][b]
            print(f"cpu {b}: {c['games']} games, mean {c['seconds_mean']:.1f} s, median {c['seconds_median']:.1f} s, max {c['seconds_max']:.1f} s per game; {c['seconds_per_move']:.2f} s per move", file=f)
    if "versus" in r:
        print_versus(r["versus"], r["scheme"], f)


def print_versus(v, scheme, f=sys.stdout):
    o = v["scheme"]
    print(f"versus scheme {o} on the same games (its class flip share beside this one's):", file=f)
    for name in ("overall",) + PHASES:
        a = v["this"][name]
        b = v["other"][name]
        print(f"  {name}: scheme {scheme} {a['flips']}/{a['graded_either']} {pct(a['flip_share'])}, scheme {o} {b['flips']}/{b['graded_either']} {pct(b['flip_share'])}", file=f)
    for gname, g in (v.get("groups") or {}).items():
        for p in PHASES_1B:
            a = g["this"][p]
            b = g["other"][p]
            print(f"  {gname}:{p}: scheme {scheme} {a['flips']}/{a['graded_either']} {pct(a['flip_share'])}, scheme {o} {b['flips']}/{b['graded_either']} {pct(b['flip_share'])}", file=f)
    for b in ("low", "high"):
        c = v["changes"][b]
        print(f"  {b} budget, {o} -> {scheme}: grade changed {c['grade_changed']}/{c['moves']} ({pct(c['grade_changed_share'])}), class changed {c['class_changed']} ({pct(c['class_changed_share'])}); by phase {c['class_changed_by_phase']}", file=f)
        for e in c["examples"]:
            print(f"    {e['game']} k={e['k']} {e['who']}: {e['other']} -> {e['this']} (drop {e['other_drop']} -> {e['this_drop']})", file=f)


def drop_of(r, scheme):
    """The drop the row's band was taken from, as a string for the examples:
    before - after (1b), suggested - after (2, when the engine's move differs)."""
    try:
        after = float(r["after"])
        ref = float(r["suggested"]) if scheme == "2" and r.get("suggested") not in (None, "") else float(r["before"])
    except (KeyError, ValueError):
        return "?"
    return f"{max(0.0, ref - after):.3f}" if scheme == "2" else f"{ref - after:.3f}"


def scheme_changes(this, other, scheme, other_scheme):
    """Moves whose grade (1b reading, early exact only) differs between two
    schemes' rows at one budget."""
    if set(this) != set(other):
        missing = sorted(set(this) ^ set(other))[:5]
        raise ValueError(f"the two schemes grade different moves, e.g. {missing}")
    keys = sorted(this)
    changed = [k for k in keys if grade_1b(this[k]) != grade_1b(other[k])]
    cls = [k for k in changed if coarse_1b(this[k]) != coarse_1b(other[k])]
    t = {}
    for k in changed:
        key = f"{grade_1b(other[k]) or other[k]['verdict']}->{grade_1b(this[k]) or this[k]['verdict']}"
        t[key] = t.get(key, 0) + 1
    # the examples: class changes first, then by game and move
    ex = sorted(changed, key=lambda k: (k not in cls, k))[:VERSUS_EXAMPLES]
    return {
        "moves": len(keys),
        "grade_changed": len(changed),
        "grade_changed_share": share(len(changed), len(keys)),
        "class_changed": len(cls),
        "class_changed_share": share(len(cls), len(keys)),
        "class_changed_by_phase": {p: sum(phase_of(k[1]) == p for k in cls) for p in PHASES},
        "transitions": dict(sorted(t.items(), key=lambda kv: (-kv[1], kv[0]))),
        "examples": [
            {"game": k[0], "k": k[1], "who": this[k]["who"], "other": grade_1b(other[k]) or other[k]["verdict"], "this": grade_1b(this[k]) or this[k]["verdict"], "other_drop": drop_of(other[k], other_scheme), "this_drop": drop_of(this[k], scheme)}
            for k in ex
        ],
    }


def versus(r, low, high, olow, ohigh, scheme, other_scheme, groups=None):
    """The other scheme's report beside this one, and the moves that change
    from the other scheme to this one at each budget."""
    o = report(olow, ohigh, scheme=other_scheme, groups=groups)
    v = {
        "scheme": other_scheme,
        "this": {"overall": r["overall"], **r["phases"]},
        "other": {"overall": o["overall"], **o["phases"]},
        "other_rule": o["rule"],
        "changes": {"low": scheme_changes(low, olow, scheme, other_scheme), "high": scheme_changes(high, ohigh, scheme, other_scheme)},
    }
    if groups:
        v["groups"] = {}
        for name, ids in groups.items():
            v["groups"][name] = {
                "this": r["groups"][name]["phases"],
                "other": o["groups"][name]["phases"],
                "other_rule": o["groups"][name]["rule"],
                "changes": {
                    "low": scheme_changes({k: x for k, x in low.items() if k[0] in ids}, {k: x for k, x in olow.items() if k[0] in ids}, scheme, other_scheme),
                    "high": scheme_changes({k: x for k, x in high.items() if k[0] in ids}, {k: x for k, x in ohigh.items() if k[0] in ids}, scheme, other_scheme),
                },
            }
    return v


def read_groups(specs):
    """NAME=FILE pairs: each FILE lists game ids, one per line."""
    out = {}
    for spec in specs or []:
        name, _, path = spec.partition("=")
        out[name] = {l.strip() for l in Path(path).read_text().splitlines() if l.strip()}
    return out


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("low")
    ap.add_argument("high")
    ap.add_argument("--times", nargs=2, metavar=("LOW_TIMES", "HIGH_TIMES"))
    ap.add_argument("--json")
    ap.add_argument("--scheme", choices=("1", "1b", "2"), default="1")
    ap.add_argument("--group", action="append", metavar="NAME=IDS", help="reported only: the measures for the games listed in IDS (one id per line)")
    ap.add_argument("--versus", nargs=2, metavar=("OTHER_LOW", "OTHER_HIGH"), help="the same games under another scheme at the same budgets")
    ap.add_argument("--versus-scheme", choices=SCHEMES_1B, default="1b")
    a = ap.parse_args(argv)
    if a.versus and a.scheme not in SCHEMES_1B:
        ap.error("--versus needs --scheme 1b or 2")
    lt, ht = (read_times(a.times[0]), read_times(a.times[1])) if a.times else (None, None)
    low, high = read_grades(a.low), read_grades(a.high)
    groups = read_groups(a.group)
    r = report(low, high, lt, ht, a.scheme, groups)
    if a.versus:
        r["versus"] = versus(r, low, high, read_grades(a.versus[0]), read_grades(a.versus[1]), a.scheme, a.versus_scheme, groups)
    print_report(r, sys.stdout)
    if a.json:
        Path(a.json).write_text(json.dumps(r, indent=2, sort_keys=True) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
