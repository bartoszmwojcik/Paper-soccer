"""Worked examples of chapter 11 (openings and the limits of measurement).

    python3 docs/book/tools/worked.py 11.5            # one example
    python3 docs/book/tools/examples/ch11.py figures  # writes docs/book/figures/11-*.svg
"""

import csv
import math
import os
import sys
from collections import Counter, defaultdict

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from worked import elo_from_score, example

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", ".."))
RES = os.path.join(ROOT, ".ai/specs/research")
S01 = os.path.join(RES, "2026-12-15-opening-ceiling")
S01B = os.path.join(RES, "2026-12-16-opening-confirmation")
S01C = os.path.join(RES, "2026-12-16-opening-random3")
S01D = os.path.join(RES, "2026-12-16-opening-clock4")
CH = "11-openings-and-limits.md"
Z95 = 1.96
Z80 = 0.8416  # the standard normal's 80% point: P(Z < 0.8416) = 0.80


# ------------------------------------------------------------------ helpers
def phi(x):
    """The standard normal distribution function."""
    return 0.5 * (1 + math.erf(x / math.sqrt(2)))


def elo_slope(p):
    """dD/dp of D = 400 log10(p / (1 - p)): Elo points per unit of score (chapter 3)."""
    return 400.0 / (math.log(10) * p * (1 - p))


def read(path):
    with open(path, encoding="utf-8") as f:
        return list(csv.DictReader(f))


def deep_id(rows):
    return next(i for i in sorted({r["a"] for r in rows}) if "+open:" in i)


def classes(rows):
    """The (seat, winner, length) classes of classes.py: seat = the id that moves first."""
    return Counter((r["first"], r["winner"], int(r["moves"])) for r in rows)


def clustered(files, starts, unit):
    """The deep side's score, its standard error with the given unit as the cluster
    ('game', 'seed' or 'cluster'), and the unit sizes."""
    rows = [r for f in files for r in read(f)]
    label = {int(r["seed"]): r["cluster"] for s in starts for r in read(s)}
    deep = deep_id(rows)
    n = len(rows)
    k = sum(r["winner"] == deep for r in rows)
    p = k / n
    groups = defaultdict(lambda: [0, 0])
    for i, r in enumerate(rows):
        g = {"game": i, "seed": int(r["seed"]), "cluster": label[int(r["seed"])]}[unit]
        groups[g][0] += r["winner"] == deep
        groups[g][1] += 1
    G = len(groups)
    var = G / (G - 1) * sum((y - p * m) ** 2 for y, m in groups.values()) / n ** 2
    return n, k, p, math.sqrt(var), [m for _, m in groups.values()]


def power(delta, se):
    """Chance that the 95% interval's lower end is above 0 when the truth is delta."""
    return phi(delta / se - Z95)


SIGMA1 = elo_slope(0.5) * 0.5  # Elo standard deviation of one game at an even score


# ------------------------------------------------------------------ examples
@example("11.1", CH, "The ceiling of a perfect opening (measurement 2b)")
def _():
    base, k10, k40 = 0.335, 0.242, 0.034
    early, total = base - k10, base - k40
    return [
        ("gone by k = 10", f"{early:.3f}"),
        ("gone by k = 40", f"{total:.3f}"),
        ("share", f"{early / total:.3f}"),
    ]


@example("11.4", CH, "Counting the starts of 2 random moves, and how many 200 seeds reach")
def _():
    starts = 8 * 7
    symmetric = 2  # N then N, S then S
    clusters = symmetric + (starts - symmetric) // 2
    miss = (1 - 1 / starts) ** 200
    exp_starts = starts * (1 - miss)
    miss_pair = (1 - 2 / starts) ** 200
    exp_clusters = symmetric * (1 - miss) + (clusters - symmetric) * (1 - miss_pair)
    return [
        ("starts", f"{starts} starts"),
        ("clusters", f"{clusters} clusters"),
        ("a start missed by 200 seeds", f"{miss:.4f}"),
        ("expected distinct starts", f"{exp_starts:.2f}"),
        ("a pair cluster missed", f"{miss_pair:.6f}"),
        ("expected clusters", f"{exp_clusters:.2f}"),
    ]


@example("11.3", CH, "Why the seeded four-pass opening has only 60 values")
def _():
    sd = 9402
    nxt = 31 * sd + 7
    return [
        ("31 mod 7", f"{31 % 7}"),
        ("seed mod 7", f"{sd % 7}"),
        ("next seed", f"{nxt}"),
        ("next seed mod 7", f"{nxt % 7}"),
        ("3 x (seed mod 7) mod 7", f"{3 * (sd % 7) % 7}"),
        ("residue classes", f"{8 * 7}"),
        ("openings", f"{8 * 7 - 2 + 2 * 3} openings"),
        ("period", f"{math.lcm(8, 7, 6)}"),
    ]


@example("11.2", CH, "How many distinct games the first match held (Kish's effective number)")
def _():
    rows = read(os.path.join(S01, "oc.csv"))
    c = classes(rows)
    n = len(rows)
    s2 = sum(m * m for m in c.values())
    deep = deep_id(rows)
    won = sum(1 for (_, w, _) in c if w == deep)
    return [
        ("classes", f"{len(c)} classes"),
        ("largest", f"{max(c.values())} games"),
        ("largest share", f"{100 * max(c.values()) / n:.2f}%"),
        ("sum of squared sizes", f"{s2:,}".replace(",", " ")),
        ("effective number", f"{n * n / s2:.2f}"),
        ("classes the deep side won", f"{won} of {len(c)}"),
        ("their Elo", f"{elo_from_score(won / len(c)):+.1f}"),
    ]


@example("11.5", CH, "The design effect of the confirmation run")
def _():
    f, s = [os.path.join(S01B, "oc.csv")], [os.path.join(S01B, "starts.csv")]
    n, k, p, se_c, sizes = clustered(f, s, "cluster")
    se_b = math.sqrt(p * (1 - p) / n)
    deff = (se_c / se_b) ** 2
    mt = sum(m * m for m in sizes) / n
    rho = (deff - 1) / (mt - 1)
    slope = elo_slope(p)
    G = len(sizes)
    se_inf = math.sqrt(rho * p * (1 - p) / G)  # infinitely many games per cluster
    return [
        ("score", f"{k}/{n} = {p:.4f}"),
        ("binomial SE", f"{se_b:.5f}"),
        ("clustered SE", f"{se_c:.5f}"),
        ("design effect", f"{deff:.3f}"),
        ("effective games", f"{n / deff:.1f}"),
        ("m tilde", f"{mt:.2f}"),
        ("rho", f"{rho:.4f}"),
        ("Elo slope", f"{slope:.1f}"),
        ("half-width, independent", f"±{Z95 * slope * se_b:.1f}"),
        ("half-width, clustered", f"±{Z95 * slope * se_c:.1f}"),
        ("SE, endless games per cluster", f"{se_inf:.4f}"),
        ("half-width, endless games per cluster", f"±{Z95 * slope * se_inf:.1f}"),
    ]


@example("11.6", CH, "Design effects of the four runs, by unit")
def _():
    runs = [
        ("S01b", [os.path.join(S01B, "oc.csv")], [os.path.join(S01B, "starts.csv")]),
        ("S01c new", [os.path.join(S01C, "oc3.csv")], [os.path.join(S01C, "starts3.csv")]),
        ("S01c pooled", [os.path.join(S01B, "oc.csv"), os.path.join(S01C, "oc3.csv")],
         [os.path.join(S01B, "starts.csv"), os.path.join(S01C, "starts3.csv")]),
        ("S01d", [os.path.join(S01D, "oc.csv")], [os.path.join(S01D, "starts.csv")]),
    ]
    out = []
    for name, f, s in runs:
        n, k, p, se_s, _ = clustered(f, s, "seed")
        _, _, _, se_c, sizes = clustered(f, s, "cluster")
        se_b = math.sqrt(p * (1 - p) / n)
        slope = elo_slope(p)
        out.append((name, f"{elo_from_score(p):+.1f} | {(se_s / se_b) ** 2:.2f} | {(se_c / se_b) ** 2:.2f} | "
                          f"±{Z95 * slope * se_c:.1f}"))
    return out


@example("11.7", CH, "The power of a 400-game match")
def _():
    se400 = SIGMA1 / math.sqrt(400)
    deff = 1.561
    z = 20 / se400
    out = [
        ("one game's Elo standard deviation", f"{SIGMA1:.1f}"),
        ("SE of the Elo at 400 games", f"{se400:.2f}"),
        ("+20 in standard errors", f"{z:.3f}"),
        ("minus 1.96", f"{z - Z95:.3f}"),
        ("power, +20", f"{power(20, se400):.3f}"),
        ("power, +30", f"{power(30, se400):.3f}"),
        ("power, +44", f"{power(44, se400):.3f}"),
        ("power, +44 clustered", f"{power(44, se400 * math.sqrt(deff)):.3f}"),
        ("power, +63", f"{power(63, se400):.3f}"),
        ("detectable at 80%", f"{(Z95 + Z80) * se400:.1f}"),
        ("detectable at 80%, clustered", f"{(Z95 + Z80) * se400 * math.sqrt(deff):.1f}"),
    ]
    for d in (20, 30):
        out.append((f"games for 80% power at +{d}", f"{((Z95 + Z80) * SIGMA1 / d) ** 2:.0f} games"))
    se_pooled = SIGMA1 * math.sqrt(1.29 / 800)  # the follow-up's pooled design (example 11.6)
    out.append(("SE, pooled 800 games, design effect 1.29", f"{se_pooled:.2f}"))
    out.append(("power, +17, pooled design", f"{power(17, se_pooled):.3f}"))
    return out


@example("11.8", CH, "What 1 600 games would have done for the last run; three tests at once")
def _():
    lo, hi = -5, 66
    se = (hi - lo) / (2 * Z95)
    se1600 = se / 2
    return [
        ("SE from the interval", f"{se:.2f}"),
        ("SE at 1 600 games", f"{se1600:.2f}"),
        ("power at 400, +30", f"{power(30, se):.3f}"),
        ("power at 1 600, +30", f"{power(30, se1600):.3f}"),
        ("three tests", f"{1 - 0.975 ** 3:.4f}"),
    ]


# ------------------------------------------------------------------ figures
# ------------------------------------------------- solutions of the exercises
# Checked against solutions/11-openings-and-limits.md (ids "N.k-sol", k the exercise);
# 11.1 is a check-yourself question, answered in the chapter.
SOL = "solutions/11-openings-and-limits.md"


@example("11.1-sol", CH, "Mirror clusters against one cluster per start (confirmation run)")
def _():
    rows = read(os.path.join(S01B, "oc.csv"))
    starts = {int(r["seed"]): r for r in read(os.path.join(S01B, "starts.csv"))}
    deep = deep_id(rows)
    n = len(rows)
    p = sum(r["winner"] == deep for r in rows) / n
    res = {}
    for key in ("cluster", "moves"):
        tot = defaultdict(lambda: [0, 0])
        for r in rows:
            t = tot[starts[int(r["seed"])][key]]
            t[0] += r["winner"] == deep
            t[1] += 1
        res[key] = {g: y - p * m for g, (y, m) in tot.items()}
    pairs = defaultdict(list)
    for mv, e in res["moves"].items():
        pairs[next(s["cluster"] for s in starts.values() if s["moves"] == mv)].append(e)
    full = [e for e in pairs.values() if len(e) == 2]
    opposite = sum(a * b < 0 for a, b in full)

    def half(key):
        G = len(res[key])
        ss = sum(e * e for e in res[key].values())
        return ss, Z95 * elo_slope(p) * math.sqrt(G / (G - 1) * ss / n ** 2)

    ss_s, h_s = half("moves")
    ss_c, h_c = half("cluster")
    return [
        ("pairs", f"{opposite} of the {len(full)} pairs"),
        ("sum of squares", f"falls from {ss_s:.1f} over {len(res['moves'])} starts to {ss_c:.1f} over {len(res['cluster'])} clusters"),
        ("half-widths", f"±{h_s:.1f} against ±{h_c:.1f}"),
    ]


@example("11.2-sol", SOL, "Three designs for the confirmation run's follow-up")
def _():
    p, mt, rho, slope = 0.5625, 15.62, 0.0384, 705.9
    out = []
    for name, n, m in (("as played", 400, mt), ("same clusters", 800, 2 * mt), ("new clusters", 800, mt)):
        deff = 1 + rho * (m - 1)
        se = math.sqrt(p * (1 - p) / n * deff)
        out.append((name, f"| {n} | {m:.2f} | {deff:.3f} | {se:.5f} | ±{Z95 * slope * se:.1f} |"))
    out.append(("rho of a seed", f"\\rho = {0.97 - 1:.2f}"))
    out.append(("effective games", f"{400 / 0.97:.0f}"))
    return out


@example("11.3-sol", SOL, "Planning a run to settle +20 Elo")
def _():
    se_floor = 0.0181 * 705.9
    z = 20 / se_floor - Z95
    n80 = round(((Z95 + Z80) * SIGMA1 / 20) ** 2)  # 2369, worked example 11.7
    n3 = n80 * 1.06
    neq = (Z95 * 347.4 / 20) ** 2 * 1.06
    z90 = 1.2816
    neq80 = ((Z95 + z90) * 347.4 / 20) ** 2 * 1.06
    return [
        ("floor in Elo", f"0.0181 \\cdot 705.9 = {se_floor:.2f}"),
        ("power ceiling", f"\\Phi({20 / se_floor:.3f} - 1.96) = \\Phi({z:.2f}) = {phi(z):.2f}"),
        ("SE for 80%", f"{20 / (Z95 + Z80):.2f}"),
        ("games", f"{n80} \\cdot 1.06 = {n3:.0f}"),
        ("hours", f"{n3:.0f} / 400 \\cdot 3.5 = {n3 / 400 * 3.5:.1f}"),
        ("equivalence, least", f"= {neq:.1f}"),
        ("equivalence, 80%", f"\\big(3.2416 \\cdot 347.4 / 20\\big)^2 \\cdot 1.06 = {neq80:.0f}"),
        ("equivalence hours", f"{neq80 / 400 * 3.5:.0f} hours"),
    ]


@example("11.4-sol", SOL, "A bad multiplier, a good generator, and Kish for the release match")
def _():
    N = 8 * 7 * 7 * 7
    miss = (1 - 1 / N) ** 200
    exp = N * (1 - miss)
    sq = 32 * 16 + 24 * 9  # 200 consecutive seeds: 32 residues mod 56 hold 4 seeds, 24 hold 3
    return [
        ("openings", f"{N}"),
        ("miss", f"({N - 1}/{N})^{{200}} = {miss:.4f}"),
        ("expected distinct", f"{N} \\cdot (1 - {miss:.4f}) = {exp:.1f}"),
        ("Kish, residues mod 56", f"200^2 / {sq} = {200 ** 2 / sq:.1f}"),
    ]


@example("11.5-sol", SOL, "The endgame's naive ceiling")
def _():
    base, g40 = 0.335, 0.301
    return [("share", f"\\frac{{{base} - {g40}}}{{{base}}} = {(base - g40) / base:.3f}")]


@example("11.6-sol", SOL, "Predicted distinct starts for 1, 2 and 3 random moves on 200 seeds")
def _():
    def e(N, n=200):
        return N * (1 - (1 - 1 / N) ** n)
    return [
        ("one move", f"8\\,(1 - (7/8)^{{200}}) = {e(8):.2f}"),
        ("two moves", f"56\\,(1 - (55/56)^{{200}}) = {e(56):.2f}"),
        ("three moves", f"512\\,(1 - (511/512)^{{200}}) = {e(512):.1f}"),
        ("mean of the two ranges", f"(175 + 154)/2 = {(175 + 154) / 2:.1f}"),
    ]


def _svg(path, w, h, body):
    with open(path, "w", encoding="utf-8") as f:
        f.write(f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}" '
                f'font-family="sans-serif" font-size="13">\n<rect width="{w}" height="{h}" fill="white"/>\n')
        f.write("\n".join(body))
        f.write("\n</svg>\n")


def figure_intervals(path):
    """The five intervals of the opening programme, with 0 and the rules' +35."""
    rows = [
        ("first match, empty board (seeds)", 63, 37, 92, "#c0392b"),
        ("2 random moves (clusters)", 44, -2, 86, "#1f5fbf"),
        ("3 random moves alone (clusters)", -9, -42, 28, "#7f8c8d"),
        ("2 and 3 pooled (clusters)", 17, -10, 44, "#1f5fbf"),
        ("2M against 500k (clusters)", 30, -5, 66, "#1f5fbf"),
    ]
    W, H, L, R, T, B = 700, 300, 250, 20, 20, 50
    lo_x, hi_x = -60, 110
    x = lambda d: L + (d - lo_x) / (hi_x - lo_x) * (W - L - R)
    step = (H - T - B) / len(rows)
    body = [f'<line x1="{L}" y1="{H - B}" x2="{W - R}" y2="{H - B}" stroke="black"/>']
    for d in range(-60, 111, 20):
        body.append(f'<line x1="{x(d):.1f}" y1="{H - B}" x2="{x(d):.1f}" y2="{H - B + 5}" stroke="black"/>')
        body.append(f'<text x="{x(d):.1f}" y="{H - B + 20}" text-anchor="middle">{d:+d}</text>'.replace("+0<", "0<"))
    body.append(f'<line x1="{x(0):.1f}" y1="{T}" x2="{x(0):.1f}" y2="{H - B}" stroke="black" stroke-dasharray="4 4"/>')
    body.append(f'<line x1="{x(35):.1f}" y1="{T}" x2="{x(35):.1f}" y2="{H - B}" stroke="#999" stroke-dasharray="2 4"/>')
    body.append(f'<text x="{x(35) + 4:.1f}" y="{T + 10}" fill="#777">+35</text>')
    for i, (label, e, lo, hi, col) in enumerate(rows):
        yy = T + step * (i + 0.5)
        body.append(f'<text x="{L - 10}" y="{yy + 4:.1f}" text-anchor="end">{label}</text>')
        body.append(f'<line x1="{x(lo):.1f}" y1="{yy:.1f}" x2="{x(hi):.1f}" y2="{yy:.1f}" stroke="{col}" stroke-width="3"/>')
        body.append(f'<circle cx="{x(e):.1f}" cy="{yy:.1f}" r="5" fill="{col}"/>')
        body.append(f'<text x="{x(e):.1f}" y="{yy - 9:.1f}" text-anchor="middle">{e:+d} ({lo:+d} … {hi:+d})</text>')
    body.append(f'<text x="{(L + W - R) / 2}" y="{H - 8}" text-anchor="middle">Elo of the deep opening against plain level 5, 95% interval</text>')
    _svg(path, W, H, body)


def figure_power(path):
    """Power of the rule 'lower end above 0' against the true gain, for 400, 800 and 1 600 games."""
    W, H, L, R, T, B = 640, 360, 60, 20, 20, 50
    x = lambda d: L + d / 100 * (W - L - R)
    y = lambda s: T + (1 - s) * (H - T - B)
    body = [f'<line x1="{L}" y1="{y(0)}" x2="{W - R}" y2="{y(0)}" stroke="black"/>',
            f'<line x1="{L}" y1="{T}" x2="{L}" y2="{y(0)}" stroke="black"/>']
    for d in range(0, 101, 10):
        body.append(f'<line x1="{x(d)}" y1="{y(0)}" x2="{x(d)}" y2="{y(0) + 5}" stroke="black"/>')
        body.append(f'<text x="{x(d)}" y="{y(0) + 20}" text-anchor="middle">{d:+d}</text>'.replace("+0<", "0<"))
    for s in (0, 0.2, 0.4, 0.6, 0.8, 1):
        body.append(f'<text x="{L - 8}" y="{y(s) + 4}" text-anchor="end">{s:g}</text>')
        body.append(f'<line x1="{L}" y1="{y(s)}" x2="{W - R}" y2="{y(s)}" stroke="#ddd"/>')
    for n, col in ((400, "#c0392b"), (800, "#1f5fbf"), (1600, "#27ae60")):
        se = SIGMA1 / math.sqrt(n)
        pts = " ".join(f"{x(d):.1f},{y(power(d, se)):.1f}" for d in range(0, 101, 2))
        body.append(f'<polyline points="{pts}" fill="none" stroke="{col}" stroke-width="2.5"/>')
        body.append(f'<text x="{x(100) - 4:.1f}" y="{y(power(100, se)) + {400: 32, 800: 18, 1600: 4}[n]:.1f}" '
                    f'text-anchor="end" fill="{col}">{n} games</text>')
    body.append(f'<line x1="{x(20):.1f}" y1="{T}" x2="{x(20):.1f}" y2="{y(0)}" stroke="#999" stroke-dasharray="4 4"/>')
    body.append(f'<text x="{(L + W - R) / 2}" y="{H - 8}" text-anchor="middle">true Elo gain</text>')
    body.append(f'<text x="14" y="{T + 10}">power</text>')
    _svg(path, W, H, body)


if __name__ == "__main__" and sys.argv[1:] == ["figures"]:
    out = os.path.join(ROOT, "docs/book/figures")
    figure_intervals(os.path.join(out, "11-intervals.svg"))
    figure_power(os.path.join(out, "11-power.svg"))
