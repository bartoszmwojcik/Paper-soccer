"""Worked examples of chapter 3 (measuring strength)."""

import csv
import math
import os
import random
import sys
from collections import defaultdict

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from worked import binomial_se, bootstrap, elo_from_score, example, score_from_elo

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", ".."))
TOUR = os.path.join(ROOT, ".ai/specs/research/2026-11-30-bot-tournament")
MATCH = os.path.join(ROOT, ".ai/specs/research/2026-12-16-faster-l5-release/match/match.csv")
CH = "03-measuring-strength.md"
Z95 = 1.96


# ------------------------------------------------------------------ helpers
def binom_tail(n, k, p):
    """P(X >= k) for X ~ Binomial(n, p)."""
    return sum(math.comb(n, j) * p ** j * (1 - p) ** (n - j) for j in range(k, n + 1))


def elo_slope(p):
    """dD/dp of D = 400 log10(p / (1 - p)): Elo points per unit of score."""
    return 400.0 / (math.log(10) * p * (1 - p))


def chi2_sf_even(x, dof):
    """P(X >= x) for a chi-squared variable with an even number of degrees of freedom."""
    h = x / 2
    return math.exp(-h) * sum(h ** k / math.factorial(k) for k in range(dof // 2))


def read(path):
    with open(path, encoding="utf-8") as f:
        return list(csv.DictReader(f))


def counted(rows):
    """Rows by seed, the counted seeds and the degenerate ones (every game ended after one move)."""
    by = defaultdict(list)
    for r in rows:
        by[int(r["seed"])].append(r)
    degenerate = sorted(s for s, g in by.items() if all(int(r["moves"]) <= 1 for r in g))
    return by, sorted(s for s in by if s not in degenerate), degenerate


def bt_fit(bots, games, rounds=2000):
    """Bradley-Terry strengths by minorization-maximization, half a win each way per pair that met."""
    k = len(bots)
    ix = {b: i for i, b in enumerate(bots)}
    w = [[0.0] * k for _ in range(k)]
    n = [[0] * k for _ in range(k)]
    for r in games:
        a, b = ix[r["a"]], ix[r["b"]]
        n[a][b] += 1
        n[b][a] += 1
        if r["winner"] == "none":
            w[a][b] += 0.5
            w[b][a] += 0.5
        elif r["winner"] == r["a"]:
            w[a][b] += 1
        else:
            w[b][a] += 1
    W = [[w[i][j] + (0.5 if n[i][j] else 0) for j in range(k)] for i in range(k)]
    p = [1.0] * k
    for _ in range(rounds):
        new = []
        for i in range(k):
            d = sum((W[i][j] + W[j][i]) / (p[i] + p[j]) for j in range(k) if j != i)
            new.append(sum(W[i][j] for j in range(k) if j != i) / d if d else p[i])
        g = math.exp(sum(math.log(x) for x in new) / k)
        new = [x / g for x in new]
        done = max(abs(math.log(a / b)) for a, b in zip(new, p)) < 1e-10
        p = new
        if done:
            break
    return p, w, n


def tournament():
    rows = read(os.path.join(TOUR, "round1.csv")) + read(os.path.join(TOUR, "round2.csv"))
    by, seeds, _ = counted(rows)
    games = [r for s in seeds for r in by[s]]
    bots = sorted({r["a"] for r in rows} | {r["b"] for r in rows})
    p, w, n = bt_fit(bots, games)
    anchor = p[bots.index("ab-guard:4")]
    elo = {b: 400 * math.log10(x / anchor) for b, x in zip(bots, p)}
    return bots, elo, w, n


def gate_table():
    """Wins of search-access per seed of gate.csv (two games per seed, colours swapped)."""
    per = defaultdict(int)
    as_first_argument = 0
    for r in read(os.path.join(TOUR, "gate.csv")):
        won = r["winner"] == "search-access:200000"
        per[int(r["seed"])] += won
        if r["a"] == "search-access:200000":
            as_first_argument += won
    return [per[s] for s in sorted(per)], as_first_argument


# ------------------------------------------------------------------ 3.1 win rates
@example("3.1", CH, "Win rate and standard error of the gate series")
def _():
    k, n = 15, 20
    p = k / n
    se = binomial_se(p, n)
    return [
        ("win rate", f"{p:.2f}"),
        ("standard error", f"{se:.4f}"),
        ("95% normal interval", f"{p - Z95 * se:.3f} to {p + Z95 * se:.3f}"),
    ]


@example("3.2", CH, "The noise of a match between equal players, by its length")
def _():
    out = []
    for n in (20, 40, 60, 100, 400):
        out.append((f"{n} games", f"±{100 * Z95 * binomial_se(0.5, n):.1f} points"))
    out.append(("one sd of a win count at 40 games", f"{math.sqrt(40 * 0.25):.2f} games"))
    return out


@example("3.3", CH, "The chance of passing the gate's bars")
def _():
    return [
        ("equal levels, more than half (11 of 20)", f"{binom_tail(20, 11, 0.5):.4f}"),
        ("equal levels, 14 of 20", f"{binom_tail(20, 14, 0.5):.4f}"),
        ("a true 70% level, 14 of 20", f"{binom_tail(20, 14, 0.7):.4f}"),
        ("a true 75% level, 14 of 20", f"{binom_tail(20, 14, 0.75):.4f}"),
        ("70% of 20, rounded up", f"{(7 * 20 + 9) // 10} wins"),
    ]


# ------------------------------------------------------------------ 3.2 Elo
@example("3.4", CH, "Elo difference from a 54% score, and back")
def _():
    d = elo_from_score(0.54)
    return [
        ("odds", f"{0.54 / 0.46:.4f}"),
        ("log10 of the odds", f"{math.log10(0.54 / 0.46):.5f}"),
        ("Elo difference", f"+{d:.1f}"),
        ("expected score at +100", f"{score_from_elo(100):.3f}"),
        ("expected score at +200", f"{score_from_elo(200):.3f}"),
        ("Elo of the 70% bar", f"+{elo_from_score(0.7):.1f}"),
    ]


@example("3.5", CH, "The faster level 5's score as an Elo difference")
def _():
    won, lost = 220, 156
    raw = 400 * math.log10(won / lost)
    smoothed = 400 * math.log10((won + 0.5) / (lost + 0.5))
    return [
        ("score", f"{won / (won + lost):.4f}"),
        ("Elo from the raw score", f"+{raw:.1f}"),
        ("Elo with half a win added each way", f"+{smoothed:.1f}"),
        ("a 20-0 sweep with half a win each way", f"+{400 * math.log10(20.5 / 0.5):.1f}"),
    ]


# ------------------------------------------------------------------ 3.3 Bradley-Terry
@example("3.6", CH, "Bradley-Terry by hand: the 4 : 2 : 1 file of the tests")
def _():
    # wins after half a win each way: A-B 2 : 1, B-C 2 : 1, A-C 4 : 1
    W = {("A", "B"): 2.0, ("B", "A"): 1.0, ("B", "C"): 2.0, ("C", "B"): 1.0, ("A", "C"): 4.0, ("C", "A"): 1.0}
    bots = ["A", "B", "C"]

    def games(i, j):
        return W[i, j] + W[j, i]

    def mm(q):
        new = {i: sum(W[i, j] for j in bots if j != i) / sum(games(i, j) / (q[i] + q[j]) for j in bots if j != i) for i in bots}
        g = math.exp(sum(math.log(v) for v in new.values()) / 3)
        return new, {i: v / g for i, v in new.items()}

    p = {"A": 4.0, "B": 2.0, "C": 1.0}
    expected_a = sum(games("A", j) * p["A"] / (p["A"] + p[j]) for j in ("B", "C"))
    raw, one = mm(dict.fromkeys(bots, 1.0))
    q, rounds = dict.fromkeys(bots, 1.0), 0
    while True:
        rounds += 1
        _, new = mm(q)
        done = max(abs(math.log(new[i] / q[i])) for i in bots) < 1e-10
        q = new
        if done:
            break
    return [
        ("A's wins against its expected wins at 4 : 2 : 1", f"6 and {expected_a:g}"),
        ("first round, before scaling", f"A {raw['A']:.2f}, B {raw['B']:.2f}, C {raw['C']:.2f}"),
        ("first round, scaled", f"A {one['A']:.4f}, B {one['B']:.4f}, C {one['C']:.4f}"),
        ("first-round ratio A : C", f"{one['A'] / one['C']:.1f}"),
        ("rounds to converge", f"{rounds} rounds"),
        ("Elo of A and B over C", f"+{400 * math.log10(4):.1f} and +{400 * math.log10(2):.1f}"),
    ]


@example("3.7", CH, "The tournament of 2026-11-30, fitted again")
def _():
    bots, elo, _, _ = tournament()
    order = sorted(bots, key=lambda b: -elo[b])
    return [(b, f"{elo[b]:+.2f}") for b in order]


# ------------------------------------------------------------------ 3.4 design
@example("3.8", CH, "Games of a round robin")
def _():
    def games(bots, seeds):
        return bots * (bots - 1) // 2 * seeds * 2
    return [
        ("six bots, 50 seeds", f"{games(6, 50)} games"),
        ("round 1: five bots, 50 seeds", f"{games(5, 50)} games"),
        ("round 2: the sixth bot's 5 pairs", f"{5 * 50 * 2} games"),
        ("after dropping 3 seeds", f"{games(6, 47)} games"),
        ("games per bot", f"{5 * 47 * 2} games"),
    ]


# ------------------------------------------------------------------ 3.5 bootstrap
@example("3.9", CH, "A bootstrap interval from a small table: the gate series")
def _():
    per, gate = gate_table()
    games = [1] * sum(per) + [0] * (2 * len(per) - sum(per))
    by_seed = bootstrap(per, lambda v: sum(v) / (2 * len(v)))
    by_game = bootstrap(games, lambda v: sum(v) / len(v))
    hist = [per.count(k) for k in (0, 1, 2)]
    mean = sum(per) / len(per)
    var = sum((x - mean) ** 2 for x in per) / len(per)
    return [
        ("wins per seed", " ".join(map(str, per))),
        ("seeds with 0, 1, 2 wins", f"{hist[0]}, {hist[1]}, {hist[2]}"),
        ("total", f"{sum(per)} of {2 * len(per)}"),
        ("the gate's own 20 games", f"{gate} of 20"),
        ("bootstrap over seeds", f"{by_seed[0]:.3f} to {by_seed[1]:.3f}"),
        ("bootstrap over games", f"{by_game[0]:.3f} to {by_game[1]:.3f}"),
        ("variance of a seed's wins", f"{var:.2f}"),
        ("the same if the two games were independent", f"{2 * 0.7 * 0.3:.2f}"),
    ]


def release_bootstrap():
    """The release match: counted seeds, the Elo of a sample of seeds, and 1000 sorted resamples."""
    by, seeds, degenerate = counted(read(MATCH))
    wins = {s: sum(r["winner"] == "l5-new" for r in by[s]) for s in seeds}
    games = {s: len(by[s]) for s in seeds}

    def elo(sample):
        w = sum(wins[s] for s in sample)
        n = sum(games[s] for s in sample)
        return 400 * math.log10((w + 0.5) / (n - w + 0.5))

    rng = random.Random(1)
    xs = sorted(elo([rng.choice(seeds) for _ in seeds]) for _ in range(1000))
    return seeds, degenerate, elo, xs


@example("3.10", CH, "The release match's interval, reproduced")
def _():
    seeds, degenerate, elo, xs = release_bootstrap()
    return [
        ("seeds counted, dropped", f"{len(seeds)} seeds counted, {len(degenerate)} dropped"),
        ("point estimate", f"+{elo(seeds):.1f}"),
        ("26th and 976th of 1000 sorted", f"+{xs[25]:.1f} and +{xs[975]:.1f}"),
    ]


# ------------------------------------------------------------------ 3.6 resolution
@example("3.11", CH, "The resolution of a match in Elo")
def _():
    s50 = elo_slope(0.5)
    p = 220 / 376

    def half(q, n):
        return Z95 * binomial_se(q, n) * elo_slope(q)

    def need(h):
        return (Z95 * 0.5 * s50 / h) ** 2

    return [
        ("slope at 50%", f"{s50:.1f} Elo per unit of score"),
        ("Elo per percentage point at 50%", f"{s50 / 100:.2f}"),
        ("400 games at 50%", f"±{half(0.5, 400):.1f} Elo"),
        ("376 games at the release score", f"±{half(p, 376):.1f} Elo"),
        ("games for ±20 Elo", f"{math.ceil(need(20))} games"),
        ("games for ±10 Elo", f"{math.ceil(need(10))} games"),
        ("20 games at 50%", f"±{half(0.5, 20):.0f} Elo"),
    ]


# ------------------------------------------------------------------ 3.7 rules
@example("3.12", CH, "Multiple comparisons")
def _():
    m = 15
    p2 = math.erfc(2 / math.sqrt(2))
    return [
        ("P(|z| > 2) for a normal variable", f"{p2:.4f}"),
        ("one pair or more beyond 2 sd, 15 pairs", f"{1 - (1 - p2) ** m:.2f}"),
        ("expected pairs beyond 2 sd", f"{m * p2:.2f}"),
        ("five tries at a 5% test", f"{1 - 0.95 ** 5:.3f}"),
    ]


# ------------------------------------------------------------------ 3.8 chi-squared
@example("3.13", CH, "The chi-squared check of the tournament")
def _():
    bots, elo, w, n = tournament()
    i, j = bots.index("ab-access:4"), bots.index("ab-phase:4")
    e = score_from_elo(elo["ab-access:4"] - elo["ab-phase:4"])
    N = n[i][j]
    z = (w[i][j] - e * N) / math.sqrt(N * e * (1 - e))
    chi2 = 0.0
    for a in range(len(bots)):
        for b in range(a + 1, len(bots)):
            ea = score_from_elo(elo[bots[a]] - elo[bots[b]])
            Nab = n[a][b]
            chi2 += (w[a][b] - ea * Nab) ** 2 / (Nab * ea * (1 - ea))
    pairs = len(bots) * (len(bots) - 1) // 2
    dof = pairs - (len(bots) - 1)

    def cell(a, b):
        ia, ib = bots.index(a), bots.index(b)
        ea = score_from_elo(elo[a] - elo[b])
        Nab = n[ia][ib]
        return w[ia][ib], ea * Nab, (w[ia][ib] - ea * Nab) / math.sqrt(Nab * ea * (1 - ea))

    # Step 4's constraint: each bot's residuals in wins add up to about 0.
    sums = [sum(w[a][b] - score_from_elo(elo[bots[a]] - elo[bots[b]]) * n[a][b]
                for b in range(len(bots)) if b != a) for a in range(len(bots))]
    # Step 5: the 5% point of the chi-squared distribution with dof degrees of freedom.
    lo, hi = 0.0, 100.0
    for _ in range(60):
        mid = (lo + hi) / 2
        lo, hi = (mid, hi) if chi2_sf_even(mid, dof) > 0.05 else (lo, mid)
    # The cycle of the three alpha-beta bots around the largest residual.
    w_pt, e_pt, z_pt = cell("ab-phase:4", "ab-trap:4")
    w_at, e_at, z_at = cell("ab-access:4", "ab-trap:4")
    return [
        ("Elo difference", f"{elo['ab-access:4'] - elo['ab-phase:4']:.2f}"),
        ("expected score of the goal-access bot", f"{e:.4f}"),
        ("expected wins", f"{e * N:.2f}"),
        ("standard deviation", f"{math.sqrt(N * e * (1 - e)):.2f}"),
        ("z", f"{z:.2f}"),
        ("chi-squared", f"{chi2:.2f}"),
        ("degrees of freedom", f"{pairs} - {len(bots) - 1} = {dof}"),
        ("p-value", f"{chi2_sf_even(chi2, dof):.3f}"),
        ("smallest and largest residual sum of a bot, in wins", f"{min(sums):.2f}, {max(sums):+.2f}"),
        ("standard deviation of chi-squared", f"{math.sqrt(2 * dof):.2f}"),
        ("5% point", f"{(lo + hi) / 2:.2f}"),
        ("largest pair's share of chi-squared", f"{z * z:.2f}"),
        ("chi-squared of the other pairs", f"{chi2 - z * z:.2f}"),
        ("phase-aware against trap-aware: wins", f"{w_pt:.0f} of 94"),
        ("phase-aware against trap-aware: expected wins", f"{e_pt:.2f}"),
        ("phase-aware against trap-aware: z", f"{z_pt:.2f}"),
        ("goal-access against trap-aware: wins", f"{w_at:.0f} of 94"),
        ("goal-access against trap-aware: expected wins", f"{e_at:.2f}"),
        ("goal-access against trap-aware: z", f"{z_at:+.2f}"),
        ("the cycle's three pairs", f"{z * z + z_pt * z_pt + z_at * z_at:.2f}"),
    ]


# ------------------------------------------------------------------ figures
# python3 docs/book/tools/examples/ch03.py figures   (writes docs/book/figures/03-*.svg)
def _svg(path, w, h, body):
    with open(path, "w", encoding="utf-8") as f:
        f.write(f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}" '
                f'font-family="sans-serif" font-size="13">\n<rect width="{w}" height="{h}" fill="white"/>\n')
        f.write("\n".join(body))
        f.write("\n</svg>\n")


def figure_curve(path):
    W, H, L, R, T, B = 640, 400, 60, 20, 20, 50
    x = lambda d: L + (d + 400) / 800 * (W - L - R)
    y = lambda s: T + (1 - s) * (H - T - B)
    body = [f'<line x1="{L}" y1="{y(0)}" x2="{W - R}" y2="{y(0)}" stroke="black"/>',
            f'<line x1="{L}" y1="{T}" x2="{L}" y2="{y(0)}" stroke="black"/>']
    for d in range(-400, 401, 100):
        body.append(f'<line x1="{x(d)}" y1="{y(0)}" x2="{x(d)}" y2="{y(0) + 5}" stroke="black"/>')
        body.append(f'<text x="{x(d)}" y="{y(0) + 20}" text-anchor="middle">{d:+d}</text>'.replace("+0<", "0<"))
    for s in (0, 0.25, 0.5, 0.75, 1):
        body.append(f'<line x1="{L - 5}" y1="{y(s)}" x2="{L}" y2="{y(s)}" stroke="black"/>')
        body.append(f'<text x="{L - 8}" y="{y(s) + 4}" text-anchor="end">{s:g}</text>')
        body.append(f'<line x1="{L}" y1="{y(s)}" x2="{W - R}" y2="{y(s)}" stroke="#ddd"/>')
    pts = " ".join(f"{x(d):.1f},{y(score_from_elo(d)):.1f}" for d in range(-400, 401, 5))
    body.append(f'<polyline points="{pts}" fill="none" stroke="#1f5fbf" stroke-width="2.5"/>')
    for d, label in ((elo_from_score(0.54), "54%: +27.9"), (59.6, "59%: +60"), (elo_from_score(0.7), "70%: +147.2")):
        s = score_from_elo(d)
        body.append(f'<circle cx="{x(d):.1f}" cy="{y(s):.1f}" r="4" fill="#c0392b"/>')
        body.append(f'<text x="{x(d) + 8:.1f}" y="{y(s) + 14:.1f}">{label}</text>')
    body.append(f'<text x="{(L + W - R) / 2}" y="{H - 8}" text-anchor="middle">Elo difference D</text>')
    body.append(f'<text x="14" y="{T + 10}">E(D)</text>')
    _svg(path, W, H, body)


def figure_bootstrap(path):
    seeds, _, elo, xs = release_bootstrap()
    W, H, L, R, T, B = 640, 360, 50, 20, 20, 50
    lo_x, hi_x, width = -20, 140, 5
    bins = [0] * ((hi_x - lo_x) // width)
    for v in xs:
        bins[min(len(bins) - 1, max(0, int((v - lo_x) // width)))] += 1
    top = max(bins)
    x = lambda d: L + (d - lo_x) / (hi_x - lo_x) * (W - L - R)
    y = lambda c: T + (1 - c / top) * (H - T - B)
    body = [f'<line x1="{L}" y1="{y(0)}" x2="{W - R}" y2="{y(0)}" stroke="black"/>']
    for i, c in enumerate(bins):
        a = lo_x + i * width
        body.append(f'<rect x="{x(a):.1f}" y="{y(c):.1f}" width="{x(a + width) - x(a) - 1:.1f}" '
                    f'height="{y(0) - y(c):.1f}" fill="#9db8e0"/>')
    for d in range(-20, 141, 20):
        body.append(f'<text x="{x(d)}" y="{y(0) + 20}" text-anchor="middle">{d:+d}</text>'.replace("+0<", "0<"))
    for d, label, col in ((xs[25], "2.5%: +27.7", "#c0392b"), (xs[975], "97.5%: +98.4", "#c0392b"),
                          (elo(seeds), "estimate: +59.6", "black")):
        body.append(f'<line x1="{x(d):.1f}" y1="{T}" x2="{x(d):.1f}" y2="{y(0)}" stroke="{col}" stroke-width="2" '
                    f'stroke-dasharray="6 4"/>')
        body.append(f'<text x="{x(d) + 5:.1f}" y="{T + 14}" fill="{col}">{label}</text>')
    body.append(f'<text x="{(L + W - R) / 2}" y="{H - 8}" text-anchor="middle">'
                f'Elo of the faster level 5 in a resample (1000 resamples of 188 seeds)</text>')
    _svg(path, W, H, body)


if __name__ == "__main__" and sys.argv[1:] == ["figures"]:
    out = os.path.join(ROOT, "docs/book/figures")
    figure_curve(os.path.join(out, "03-expected-score.svg"))
    figure_bootstrap(os.path.join(out, "03-bootstrap-release.svg"))
