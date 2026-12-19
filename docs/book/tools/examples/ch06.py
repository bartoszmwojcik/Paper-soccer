"""Worked examples of chapter 6 (self-play and reinforcement learning).

    python3 docs/book/tools/worked.py 6.4            # one example
    python3 docs/book/tools/examples/ch06.py figures # writes docs/book/figures/06-*.svg
"""

import csv
import math
import os
import sys
from collections import defaultdict

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from worked import binomial_se, elo_from_score, example, score_from_elo

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", ".."))
RUNS = os.path.join(ROOT, "learn/runs")
LEDGER = os.path.join(ROOT, "learn/runpod-hours.csv")
CH = "06-self-play.md"


# ------------------------------------------------------------------ helpers
def binom_tail(n, k, p):
    """P(X >= k) for X ~ Binomial(n, p)."""
    return sum(math.comb(n, j) * p ** j * (1 - p) ** (n - j) for j in range(k, n + 1))


def need(n, percent):
    """The smallest whole number of points that is at least percent% of n (loop.promoted)."""
    return math.ceil(percent * n / 100)


def sp(n):
    """An integer with a space between groups of three digits, as the book writes it."""
    return f"{n:,}".replace(",", " ")


def read(path):
    with open(path, encoding="utf-8") as f:
        return list(csv.DictReader(f))


def linear_hours():
    rows = read(LEDGER)
    return sum(float(r["hours"]) for r in rows if r["block"] in ("R2", "R3", "R4", "R5"))


# ------------------------------------------------------------------ examples
@example("6.1", CH, "Monte Carlo targets of one short game")
def _():
    # a toy game of five complete moves after the random ones; the first player
    # moves at plies 0, 2, 4 and wins
    labels = [1 if ply % 2 == 0 else 0 for ply in range(5)]
    log = read(os.path.join(RUNS, "mlp-a/log.csv"))
    it0 = log[0]
    games, rows = int(it0["games"]), int(it0["rows"])
    return [
        ("labels", ", ".join(map(str, labels))),
        ("rows per game", f"{sp(rows)} rows from {sp(games)} games, {rows / games:.1f} rows per game"),
    ]


@example("6.2", CH, "A Monte Carlo estimate of a value, and its standard error")
def _():
    # learn/runs/g3-sanity/signs.txt via the research README:203-234, own goal sealed
    n, actual, model = 2212, 0.977, 0.970
    se = binomial_se(actual, n)
    return [
        ("SE", f"{se:.4f}"),
        ("interval", f"{actual - 1.96 * se:.3f} to {actual + 1.96 * se:.3f}"),
        ("gap", f"{actual - model:.3f}"),
    ]


@example("6.10", CH, "TD(0) against Monte Carlo on a toy chain (theory)")
def _():
    eta = 0.1
    v = {"A": 0.5, "B": 0.5, "C": 0.5}
    mc = {s: v[s] + eta * (1 - v[s]) for s in v}
    out = [("Monte Carlo after one game", f"A {mc['A']:.3f}, B {mc['B']:.3f}, C {mc['C']:.3f}")]
    chain = ["A", "B", "C"]
    for game in (1, 2, 3):
        for i, s in enumerate(chain):
            nxt = v[chain[i + 1]] if i + 1 < len(chain) else None
            target = nxt if nxt is not None else 1.0  # reward 1 at the end, terminal value 0
            v[s] = v[s] + eta * (target - v[s])
        out.append((f"TD(0) after game {game}", f"A {v['A']:.4f}, B {v['B']:.4f}, C {v['C']:.4f}"))
    return out


@example("6.11", CH, "The two-player TD target")
def _():
    v_next, r = 0.60, 0
    target = r + (1 - v_next)
    v_now, eta = 0.45, 0.1
    delta = target - v_now
    return [
        ("target", f"{target:.2f}"),
        ("TD error", f"{delta:.2f}".replace("-", "\u2212")),
        ("new value", f"{v_now + eta * delta:.3f}"),
    ]


@example("6.3", CH, "The gate of 100 games at 55% as a test")
def _():
    n, k = 100, need(100, 55)
    se = binomial_se(0.5, n)
    out = [
        ("points needed", f"{k} of {n}"),
        ("SE at p = 0.5", f"{se:.3f}"),
        ("z of the bar", f"{(k / n - 0.5) / se:.1f}"),
        ("bar in Elo", f"{elo_from_score(k / n):+.1f}"),
    ]
    for p in (0.50, 0.55, 0.60, 0.65):
        out.append((f"P(pass) at p = {p:.2f}", f"{binom_tail(n, k, p):.4f}"))
    lucky = binom_tail(n, k, 0.5)
    out.append(("lucky champions in 24 gates", f"{24 * lucky:.2f}"))
    # from iteration 12 (13 gates) a candidate also needed 50 of 100 against the previous champion
    older = binom_tail(100, need(100, 50), 0.5)
    out.append(("with the older-champion rule", f"{11 * lucky + 13 * lucky * older:.2f}"))
    # promotions after iteration 0 in the linear run
    gates = read(os.path.join(RUNS, "linear/gates.csv"))
    promoted = [g["candidate"] for g in gates if g["promoted"] == "1" and g["iteration"] != "0"]
    out.append(("linear promotions after iteration 0", f"{len(promoted)}: {', '.join(promoted)}"))
    return out


@example("6.4", CH, "The stricter gate: 400 games at 54%, older champions at 50%")
def _():
    n, k, k_old = 400, need(400, 54), need(400, 50)
    se = binomial_se(0.5, n)
    out = [
        ("points needed", f"{k} of {n}"),
        ("against each older champion", f"{k_old} of {n}"),
        ("SE at p = 0.5", f"{se:.3f}"),
        ("z of the bar", f"{(k / n - 0.5) / se:.1f}"),
        ("bar in Elo", f"{elo_from_score(k / n):+.1f}"),
    ]
    for p in (0.50, 0.55, 0.60, 0.65):
        out.append((f"P(pass the champion) at p = {p:.2f}", f"{binom_tail(n, k, p):.4f}"))
    old = binom_tail(n, k_old, 0.5)
    out.append(("P(at least 200 of 400) at p = 0.5", f"{old:.4f}"))
    out.append(("all three equal, independent", f"{binom_tail(n, k, 0.5) * old * old:.4f}"))
    return out


@example("6.5", CH, "Three gate results that no Elo scale fits")
def _():
    d1 = elo_from_score(0.57)  # it16 against it10 (mlp-a gate 16)
    d2 = elo_from_score(0.60)  # it18 against it16 (gate 18)
    pred = score_from_elo(d1 + d2)
    se = binomial_se(0.46, 100)
    return [
        ("it16 over it10", f"{d1:+.1f}"),
        ("it18 over it16", f"{d2:+.1f}"),
        ("predicted it18 over it10", f"{d1 + d2:+.1f}"),
        ("predicted score", f"{pred:.3f}"),
        ("observed", "0.46"),
        ("SE of 0.46", f"{se:.3f}"),
        ("gap in SE", f"{(pred - 0.46) / se:.1f}"),
    ]


@example("6.6", CH, "The fall from the eighth champion to the sixteenth")
def _():
    ctrl = {r["model"]: r for r in read(os.path.join(RUNS, "mlp-a/control.csv"))}
    a, b = float(ctrl["it08"]["elo"]), float(ctrl["it16"]["elo"])
    return [
        ("difference", f"{b - a:+.0f}".replace("-", "\u2212")),
        ("expected score of it16 against it08", f"{score_from_elo(b - a):.3f}"),
        ("gap between the intervals", f"{float(ctrl['it08']['elo_low']) - float(ctrl['it16']['elo_high']):.0f}"),
    ]


@example("6.7", CH, "How much of a window is different games")
def _():
    out = []
    for label, played, different in (("2 random moves", 14645, 5783), ("4 random moves", 13856, 12970)):
        out.append((label, f"{sp(different)} of {sp(played)} = {100 * different / played:.1f}%"))
    return out


@example("6.9", CH, "The compute budget from the ledger")
def _():
    rows = read(LEDGER)
    hours = sum(float(r["hours"]) for r in rows)
    cost = sum(float(r["hours"]) * float(r["usd_per_h"]) for r in rows)
    blocks = defaultdict(float)
    for r in rows:
        blocks[r["block"].split("-")[0]] += float(r["hours"])
    linear = sum(blocks[b] for b in ("R2", "R3", "R4", "R5"))
    mlp = sum(blocks[b] for b in ("A1", "B1", "A2"))
    zero = sum(1 for r in rows if float(r["hours"]) == 0)
    a1 = blocks["A1"]
    return [
        ("rows", f"{len(rows)} rows, {zero} of them with 0 hours"),
        ("total hours", f"{hours:.3f} h of 30"),
        ("left", f"{30 - hours:.3f} h"),
        ("total cost", f"${cost:.2f}"),
        ("linear loop, hours", f"{linear:.3f}"),
        ("network runs, hours", f"{mlp:.3f}"),
        ("A1 per iteration", f"{60 * a1 / 10:.1f} min, ${a1 * 0.48 / 10:.2f}"),
    ]


@example("6.8", CH, "Self-play speed: the development machine against the rented machine")
def _():
    games = 5000
    home, pod = 7060, 63080  # split layout, 10 000 nodes, zero weights (README:131-135)
    return [
        ("one iteration at home", f"{60 * games / home:.1f} min"),
        ("one iteration on the pod", f"{60 * games / pod:.1f} min"),
        ("ratio", f"{pod / home:.1f}"),
        ("games per dollar on the pod", sp(round(pod / 0.48))),
        ("the linear loop's pod hours, at home", f"{linear_hours() * pod / home:.0f} h"),
    ]


@example("6.12", CH, "One PUCT choice by hand (theory)")
def _():
    c, parent = 1.5, 100
    children = {"a": (0.60, 0.20, 40), "b": (0.50, 0.50, 10)}  # Q, prior P, visits
    out = []
    for name, (q, p, n) in children.items():
        u = c * p * math.sqrt(parent) / (1 + n)
        out.append((name, f"{q:.2f} + {u:.3f} = {q + u:.3f}"))
    return out


# ------------------------------------------------------------------ figures
def _svg(path, w, h, body):
    with open(path, "w", encoding="utf-8") as f:
        f.write(f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}" '
                f'font-family="sans-serif" font-size="13">\n<rect width="{w}" height="{h}" fill="white"/>\n')
        f.write("\n".join(body))
        f.write("\n</svg>\n")


def figure_control(path):
    """Control Elo of each champion with its 95% interval, by iteration, three runs."""
    W, H, L, R, T, B = 680, 420, 60, 170, 20, 50
    x = lambda i: L + i / 25 * (W - L - R)
    y = lambda e: T + (500 - e) / 400 * (H - T - B)
    body = [f'<line x1="{L}" y1="{H - B}" x2="{W - R}" y2="{H - B}" stroke="black"/>',
            f'<line x1="{L}" y1="{T}" x2="{L}" y2="{H - B}" stroke="black"/>']
    for i in range(0, 26, 5):
        body.append(f'<line x1="{x(i):.1f}" y1="{H - B}" x2="{x(i):.1f}" y2="{H - B + 5}" stroke="black"/>')
        body.append(f'<text x="{x(i):.1f}" y="{H - B + 20}" text-anchor="middle">{i}</text>')
    for e in range(100, 501, 50):
        body.append(f'<line x1="{L - 5}" y1="{y(e):.1f}" x2="{L}" y2="{y(e):.1f}" stroke="black"/>')
        body.append(f'<text x="{L - 8}" y="{y(e) + 4:.1f}" text-anchor="end">{e:+d}</text>')
        body.append(f'<line x1="{L}" y1="{y(e):.1f}" x2="{W - R}" y2="{y(e):.1f}" stroke="#ddd"/>')
    body.append(f'<text x="{(L + W - R) / 2}" y="{H - 10}" text-anchor="middle">iteration of the champion</text>')
    body.append(f'<text x="15" y="{(T + H - B) / 2}" transform="rotate(-90 15 {(T + H - B) / 2})" text-anchor="middle">control Elo (guard-only bot = 0)</text>')
    for e, name in ((237, "goal-access search"), (139, "trap-aware search")):  # README:261
        body.append(f'<line x1="{L}" y1="{y(e):.1f}" x2="{W - R}" y2="{y(e):.1f}" stroke="#888" stroke-dasharray="6 4"/>')
        body.append(f'<text x="{W - R + 5}" y="{y(e) + 4:.1f}" fill="#555">{name}</text>')
    runs = [("linear", "#1f77b4", -0.15, "linear model"), ("mlp-a", "#d62728", 0.0, "network, 100-game gate"),
            ("mlp-a-gate", "#2ca02c", 0.15, "network, stricter gate")]
    for k, (run, colour, dx, label) in enumerate(runs):
        pts = []
        for r in read(os.path.join(RUNS, run, "control.csv")):
            i, e, lo, hi = int(r["iteration"]) + dx, float(r["elo"]), float(r["elo_low"]), float(r["elo_high"])
            body.append(f'<line x1="{x(i):.1f}" y1="{y(lo):.1f}" x2="{x(i):.1f}" y2="{y(hi):.1f}" stroke="{colour}" stroke-width="2"/>')
            body.append(f'<circle cx="{x(i):.1f}" cy="{y(e):.1f}" r="4" fill="{colour}"/>')
            pts.append((x(i), y(e)))
        body.append('<polyline fill="none" stroke="%s" stroke-dasharray="4 3" points="%s"/>' % (colour, " ".join(f"{a:.1f},{b:.1f}" for a, b in pts)))
        ly = T + 20 + 22 * k
        body.append(f'<circle cx="{W - R + 15}" cy="{ly - 4}" r="4" fill="{colour}"/>')
        body.append(f'<text x="{W - R + 25}" y="{ly}">{label}</text>')
    _svg(path, W, H, body)


def figure_gate(path):
    """Probability that a candidate passes the gate against the champion, by its true win rate."""
    W, H, L, R, T, B = 640, 400, 60, 20, 20, 50
    x = lambda p: L + (p - 0.4) / 0.3 * (W - L - R)
    y = lambda q: T + (1 - q) * (H - T - B)
    body = [f'<line x1="{L}" y1="{H - B}" x2="{W - R}" y2="{H - B}" stroke="black"/>',
            f'<line x1="{L}" y1="{T}" x2="{L}" y2="{H - B}" stroke="black"/>']
    for k in range(4, 8):
        p = k / 10
        body.append(f'<line x1="{x(p):.1f}" y1="{H - B}" x2="{x(p):.1f}" y2="{H - B + 5}" stroke="black"/>')
        body.append(f'<text x="{x(p):.1f}" y="{H - B + 20}" text-anchor="middle">{p:.1f}</text>')
    for k in range(0, 11, 2):
        q = k / 10
        body.append(f'<line x1="{L - 5}" y1="{y(q):.1f}" x2="{L}" y2="{y(q):.1f}" stroke="black"/>')
        body.append(f'<text x="{L - 8}" y="{y(q) + 4:.1f}" text-anchor="end">{q:.1f}</text>')
        body.append(f'<line x1="{L}" y1="{y(q):.1f}" x2="{W - R}" y2="{y(q):.1f}" stroke="#ddd"/>')
    body.append(f'<line x1="{x(0.5):.1f}" y1="{T}" x2="{x(0.5):.1f}" y2="{H - B}" stroke="#999" stroke-dasharray="4 3"/>')
    body.append(f'<text x="{(L + W - R) / 2}" y="{H - 10}" text-anchor="middle">true win rate of the candidate against the champion</text>')
    body.append(f'<text x="15" y="{(T + H - B) / 2}" transform="rotate(-90 15 {(T + H - B) / 2})" text-anchor="middle">probability of passing</text>')
    for k, (n, pct, colour, label) in enumerate(((100, 55, "#d62728", "100 games, 55%"), (400, 54, "#2ca02c", "400 games, 54%"))):
        pts = [(x(p), y(binom_tail(n, need(n, pct), p))) for p in [0.4 + j * 0.0025 for j in range(121)]]
        body.append('<polyline fill="none" stroke="%s" stroke-width="2" points="%s"/>' % (colour, " ".join(f"{a:.1f},{b:.1f}" for a, b in pts)))
        body.append(f'<line x1="{L + 20}" y1="{T + 20 + 22 * k}" x2="{L + 45}" y2="{T + 20 + 22 * k}" stroke="{colour}" stroke-width="2"/>')
        body.append(f'<text x="{L + 52}" y="{T + 24 + 22 * k}">{label}</text>')
    _svg(path, W, H, body)


if __name__ == "__main__" and sys.argv[1:] == ["figures"]:
    out = os.path.join(ROOT, "docs/book/figures")
    figure_control(os.path.join(out, "06-control-elo.svg"))
    figure_gate(os.path.join(out, "06-gate-power.svg"))


# ------------------------------------------------- solutions of the exercises
# Checked against solutions/06-self-play.md (ids "N.k-sol", k the exercise).
SOL = "solutions/06-self-play.md"


@example("6.2-sol", SOL, "Designing a gate for 5% false promotions and 80% power")
def _():
    n, p = 400, 0.55
    mean, sd = n * p, math.sqrt(n * p * (1 - p))
    z = (215.5 - mean) / sd
    phi_045 = 0.6554 + (0.6915 - 0.6554) / 2  # halfway between Phi(0.4) and Phi(0.5), Appendix A.10
    a, b = 1.645 * 0.5, 0.8416 * math.sqrt(p * (1 - p))
    root = (a + b) / 0.05
    n_min = math.ceil(root ** 2)
    c = 0.5 + a / math.sqrt(n_min)
    k = math.ceil(c * n_min)
    # the smallest gate that meets both conditions under the exact binomial
    exact = next((m, j) for m in range(400, 700) for j in (next(j for j in range(m // 2, m)
                 if binom_tail(m, j, 0.5) <= 0.05),) if binom_tail(m, j, 0.55) >= 0.8)
    return [
        ("mean and sd", f"{mean:.0f}$ and standard deviation $\\sqrt{{400 \\times 0.55 \\times 0.45}} = \\sqrt{{99}} = {sd:.2f}"),
        ("z", f"P(Z > {z:.2f})"),
        ("interpolated Phi(0.45)", f"$\\Phi(0.45) \\approx {phi_045:.3f}$"),
        ("exact power", f"{binom_tail(400, 216, p):.4f}"),
        ("sqrt n", f"\\frac{{{a:.4f} + {b:.4f}}}{{0.05}} = {root:.2f}"),
        ("n", f"$n \\ge {root ** 2:.1f}$"),
        ("smallest n", f"**$n = {n_min}$ games**"),
        ("bar", f"$c = 0.5 + {a:.4f}/\\sqrt{{{n_min}}} = {c:.4f}$, which is ${c:.4f} \\times {n_min} = {c * n_min:.1f}$ points, so **{k} points**"),
        ("exact rates", f"{binom_tail(n_min, k, 0.5):.3f} and {binom_tail(n_min, k, 0.55):.3f}"),
        ("exact smallest gate", f"{exact[0]} games with a bar of {exact[1]} points ({binom_tail(*exact, 0.5):.3f} and {binom_tail(*exact, 0.55):.3f})"),
        ("extra games", f"the extra {n_min - 400} games"),
    ]


@example("6.4-sol", SOL, "The non-transitive triple with the noise of all three results")
def _():
    d1, d2, d3 = elo_from_score(0.59), elo_from_score(0.58), elo_from_score(0.45)

    def se(p, n=100):
        return 400 / (math.log(10) * p * (1 - p)) * binomial_se(p, n)

    s = [se(0.59), se(0.58), se(0.45)]
    gap = d1 + d2 - d3
    total = math.sqrt(sum(x * x for x in s))
    pred = score_from_elo(d1 + d2)
    return [
        ("predicted", f"$R_{{21}} - R_{{12}} = {d1 + d2:+.1f}$"),
        ("observed", f"= -{abs(d3):.1f}$"),
        ("SEs", f"SE $= {s[1]:.1f}$ Elo"),
        ("SE 0.45", f"SE $= {s[2]:.1f}$ Elo"),
        ("gap", f"{d1 + d2:.1f} - (-{abs(d3):.1f}) = {gap:.1f}"),
        ("SE of the gap", f"\\sqrt{{{s[0]:.1f}^2 + {s[1]:.1f}^2 + {s[2]:.1f}^2}} = {total:.1f}"),
        ("standard errors", f"{gap:.1f}/{total:.1f} = {gap / total:.1f}"),
        ("only the 45", f"{gap:.1f}/{s[2]:.1f} = {gap / s[2]:.1f}"),
        ("score scale", f"{pred:.3f} - 0.45 = {pred - 0.45:.3f}"),
    ]
