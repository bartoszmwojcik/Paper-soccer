"""Worked examples of chapter 9 (experimental design: where does the bot lose?).

    python3 docs/book/tools/worked.py 9.7            # one example
    python3 docs/book/tools/examples/ch09.py figures  # writes docs/book/figures/09-*.svg

Every input is a number from a committed file at the book pin; the source of
each is named beside it and in the chapter's sources table.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from worked import binomial_se, elo_from_score, example, score_from_elo

CH = "09-where-does-the-bot-lose.md"


@example("9.1", CH, "Level 5's baseline against the phase-aware bot on the server")
def _():
    # where-it08-loses README:11: 185 matches, 144 wins, 41 losses
    games, wins = 185, 144
    b = wins / games
    return [
        ("losses", f"{games - wins} losses"),
        ("baseline", f"{wins}/{games} = {b:.3f}"),
        ("standard error", f"{binomial_se(b, games):.3f}"),
        ("selection at k = 0 (measurement 2b)", f"0.335 - 0.298 = {0.335 - 0.298:.3f}"),
    ]


@example("9.2", CH, "The retreat ablation as a 2 x 2 design")
def _():
    # docs/engine.md:193 and history.md:61-63: scores against level 2 (ab4), 20 games
    n = 20
    pp = 0.5          # progress, no guard: level 2 against itself, by symmetry
    pg = 12 / n       # progress with the guard
    rp = 5 / n        # retreat without the guard
    rg = 15 / n       # retreat with the guard (docs/engine.md:184)
    guard_progress = pg - pp
    guard_retreat = rg - rp
    flip_noguard = rp - pp
    flip_guard = rg - pg
    inter = (rg - rp) - (pg - pp)
    var = sum(p * (1 - p) / n for p in (pg, rp, rg))
    se = math.sqrt(var)
    # tactical cases solved, of 44
    tpp, tpg, trp, trg = 2, 40, 14, 42
    tinter = (trg - trp) - (tpg - tpp)
    return [
        ("guard effect with progress", f"{pg:.2f} - {pp:.2f} = +{guard_progress:.2f}"),
        ("guard effect with retreat", f"{rg:.2f} - {rp:.2f} = +{guard_retreat:.2f}"),
        ("flip effect without guard", f"{rp:.2f} - {pp:.2f} = {flip_noguard:+.2f}"),
        ("flip effect with guard", f"{rg:.2f} - {pg:.2f} = {flip_guard:+.2f}"),
        ("interaction", f"{inter:+.2f}"),
        ("variance of the interaction", f"{var:.5f}"),
        ("standard error", f"{se:.3f}"),
        ("z", f"{inter / se:.2f}"),
        ("tactical guard effects", f"+{tpg - tpp} with progress and +{trg - trp} with retreat"),
        ("tactical interaction", f"{tinter:+d}".replace("-", "\u2212")),
    ]


@example("9.3", CH, "Elo from the scores of the two doubling measurements")
def _():
    # where-it08-loses README:84-86 and 121-123
    out = []
    for label, won, n in (
        ("300k over 75k", 275, 380),
        ("150k over 75k", 202, 380),
        ("1M over 250k", 251, 376),
        ("500k over 250k", 250, 376),
    ):
        s = won / n
        half = (won + 0.5) / (n + 1)  # the tool's half win each way
        out.append((label, f"{won}/{n} = {s:.4f}"))
        out.append((label + ", Elo", f"{elo_from_score(s):+.1f}"))
        out.append((label + ", with half wins", f"{elo_from_score(half):+.1f}"))
    out.append(("games per pair after the drop (measurement 1)", f"{400 - 2 * 10} games"))
    out.append(("effect on the score of 2x", f"{202 / 380:.4f} - 0.5 = +{202 / 380 - 0.5:.4f}"))
    out.append(("effect on the score of 4x", f"{275 / 380:.4f} - 0.5 = +{275 / 380 - 0.5:.4f}"))
    return out


@example("9.4", CH, "The operating point: the clock's budget against the assumed one")
def _():
    # where-it08-loses README:104, 107; time per move README:127
    assumed, clock = 75_000, 250_000
    rate = 258_000
    return [
        ("ratio", f"{clock / assumed:.2f}"),
        ("nodes in one second at the median rate", f"{rate:,} nodes".replace(",", " ")),
        ("budget doublings from 75k to 250k", f"{math.log2(clock / assumed):.2f}"),
    ]


@example("9.5", CH, "A jittered budget and the seed of one move")
def _():
    # FromPositions.hs:63-73; jitter 0.15 (opening-book brief:26)
    j = 0.15
    out = []
    for nominal in (250_000, 500_000):
        lo, hi = round(nominal * (1 - j)), round(nominal * (1 + j))
        out.append((f"{nominal} range", f"{lo:,} to {hi:,}".replace(",", " ")))
    seed, k, i, n = 7203, 10, 3, 12
    s = ((seed * 1000 + k) * 1000 + i) * 1000 + n
    out.append(("jitter seed", f"{s:,}".replace(",", " ")))
    return out


@example("9.6", CH, "The noise of one point of a profile, and of the average")
def _():
    # 16 replays per point, 30 losses (opening-book brief:13)
    reps, losses, p = 16, 30, 0.242
    one = binomial_se(p, reps)
    pooled = binomial_se(p, reps * losses)
    return [
        ("one point", f"{one:.3f}"),
        ("average of 30 points, replay noise only", f"{pooled:.4f}"),
    ]


@example("9.7", CH, "The cause profile of measurement 2b")
def _():
    # opening-book brief:13; the baseline is 250k's score against 500k (README:121-123)
    won_by_500k, n = 250, 376
    b_exact = 1 - won_by_500k / n
    b = 0.335
    ks = (0, 10, 20, 30, 40)
    prof = (0.298, 0.242, 0.202, 0.121, 0.034)
    gaps = [b - p for p in prof]
    out = [("baseline from the games", f"{n - won_by_500k}/{n} = {b_exact:.4f}")]
    out.append(("gaps", ", ".join(f"{g:.3f}" for g in gaps)))
    steps = [gaps[0]] + [gaps[t] - gaps[t - 1] for t in range(1, len(gaps))]
    out.append(("steps", ", ".join(f"{s:.3f}" for s in steps)))
    out.append(("share of the k = 40 gap by k = 10", f"{gaps[1]:.3f}/{gaps[4]:.3f} = {gaps[1] / gaps[4]:.2f}"))
    first = next(k for k, g in zip(ks, gaps) if g > 0.05)
    out.append(("first k with a gap above 0.05", f"k = {first}"))
    var0 = gaps[0] * (1 - b)
    out.append(("variance of the starting chance", f"{gaps[0]:.3f} \\times {1 - b:.3f} = {var0:.4f}"))
    out.append(("its standard deviation", f"{math.sqrt(var0):.3f}"))
    out.append(("share of the result's variance settled", ", ".join(f"{g / b:.3f}" for g in gaps)))
    out.append(("most a perfect opening could recover", f"{gaps[1]:.3f}"))
    return out


@example("9.9", CH, "The retreat bot's score against the released network")
def _():
    # ab-retreat-probe README:27, 33, 37, 56
    n = 60
    e300 = 1 - score_from_elo(300)
    b = 8
    sd = math.sqrt(n * 0.15 * 0.85)
    return [
        ("expected score at 300 Elo below", f"{e300:.3f}"),
        ("expected points", f"{n * e300:.2f}"),
        ("Elo below from 8 of 60", f"{elo_from_score(1 - b / n):.1f}"),
        ("standard deviation of the points", f"{sd:.2f}"),
        ("flag margin in standard deviations", f"{6 / sd:.2f}"),
    ]


@example("9.8", CH, "Knowledge priced in doublings of search")
def _():
    # network - linear: +106 by node count, +116 on the clock (learned-eval README:619);
    # per-node cost 13.26 / 11.72 microseconds (README:472-473); 119 Elo per doubling
    per_doubling = 119
    gain = 106
    cost_ratio = 13.26 / 11.72
    doublings = gain / per_doubling
    cost = per_doubling * math.log2(cost_ratio)
    return [
        ("cost ratio", f"{cost_ratio:.3f}"),
        ("doublings the network is worth", f"{doublings:.2f}"),
        ("equivalent search factor", f"{2 ** doublings:.2f}"),
        ("Elo cost of the slower node", f"{cost:.1f}"),
        ("net expected on a clock", f"{gain - cost:.1f}"),
    ]


# ------------------------------------------------------------------ figures
# python3 docs/book/tools/examples/ch09.py figures   (writes docs/book/figures/09-*.svg)

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", ".."))
FIG = os.path.join(ROOT, "docs/book/figures")
INK = "#1f2933"
GRID = "#d9dee3"
BLUE = "#2a6fb0"
ORANGE = "#c8691c"
GREY = "#8a96a3"


def _svg(path, w, h, body):
    with open(path, "w", encoding="utf-8") as f:
        f.write(
            f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}" '
            f'font-family="Helvetica, Arial, sans-serif" font-size="13">\n'
            f'<rect width="{w}" height="{h}" fill="white"/>\n{body}</svg>\n'
        )


def _text(x, y, s, anchor="start", size=13, fill=INK, weight="normal"):
    s = s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
    return f'<text x="{x:.1f}" y="{y:.1f}" text-anchor="{anchor}" font-size="{size}" fill="{fill}" font-weight="{weight}">{s}</text>\n'


def fig_profile():
    """The cause profile of measurement 2b against the baseline."""
    ks = (0, 10, 20, 30, 40)
    prof = (0.298, 0.242, 0.202, 0.121, 0.034)
    base = 0.335
    w, h = 640, 380
    x0, x1, y0, y1 = 80, 580, 320, 30   # y0: value 0, y1: value 0.4
    X = lambda k: x0 + k / 40 * (x1 - x0)
    Y = lambda v: y0 - v / 0.4 * (y0 - y1)
    b = ""
    for v in (0, 0.1, 0.2, 0.3, 0.4):
        b += f'<line x1="{x0}" y1="{Y(v):.1f}" x2="{x1}" y2="{Y(v):.1f}" stroke="{GRID}"/>\n'
        b += _text(x0 - 8, Y(v) + 4, f"{v:.1f}", "end", 12)
    for k in ks:
        b += _text(X(k), y0 + 20, str(k), "middle", 12)
    b += _text((x0 + x1) / 2, y0 + 44, "k: complete moves played before the replays start", "middle", 12)
    b += _text(20, (y0 + y1) / 2, "win rate", "middle", 12, INK)
    b += f'<line x1="{x0}" y1="{Y(base):.1f}" x2="{x1}" y2="{Y(base):.1f}" stroke="{ORANGE}" stroke-dasharray="6 4" stroke-width="2"/>\n'
    b += _text(x1, Y(base) - 8, "baseline 0.335 (all games of the pair)", "end", 12, ORANGE)
    for k, p in zip(ks, prof):
        b += f'<line x1="{X(k):.1f}" y1="{Y(base):.1f}" x2="{X(k):.1f}" y2="{Y(p):.1f}" stroke="{GREY}" stroke-width="1"/>\n'
    pts = " ".join(f"{X(k):.1f},{Y(p):.1f}" for k, p in zip(ks, prof))
    b += f'<polyline points="{pts}" fill="none" stroke="{BLUE}" stroke-width="2.5"/>\n'
    for k, p in zip(ks, prof):
        b += f'<circle cx="{X(k):.1f}" cy="{Y(p):.1f}" r="5" fill="{BLUE}"/>\n'
        b += _text(X(k) + 8, Y(p) + 16, f"{p:.3f}", "start", 12, BLUE)
    b += _text(x0 + 6, y1 + 4, "the lost games, replayed from move k (16 jittered games per point; 30 losses, those still running at k)", "start", 12, BLUE)
    _svg(os.path.join(FIG, "09-cause-profile.svg"), w, h, b)


def fig_ablation():
    """The retreat ablation: score against level 2 in the four cells."""
    cells = [("progress", "no guard", 0.50, True), ("progress", "guard", 0.60, False),
             ("retreat", "no guard", 0.25, False), ("retreat", "guard", 0.75, False)]
    w, h = 640, 340
    x0, x1, y0, y1 = 80, 560, 270, 30
    X = lambda g: x0 + 80 + g * (x1 - x0 - 160)
    Y = lambda v: y0 - v * (y0 - y1)
    b = ""
    for v in (0, 0.25, 0.5, 0.75, 1.0):
        b += f'<line x1="{x0}" y1="{Y(v):.1f}" x2="{x1}" y2="{Y(v):.1f}" stroke="{GRID}"/>\n'
        b += _text(x0 - 8, Y(v) + 4, f"{v:.2f}", "end", 12)
    b += _text(X(0), y0 + 22, "without the guard", "middle", 12)
    b += _text(X(1), y0 + 22, "with the guard", "middle", 12)
    b += _text(20, (y0 + y1) / 2, "score", "middle", 12)
    for ev, colour in (("progress", GREY), ("retreat", BLUE)):
        pts = [(X(0 if g == "no guard" else 1), Y(v), v, assumed) for e, g, v, assumed in cells if e == ev]
        b += f'<line x1="{pts[0][0]:.1f}" y1="{pts[0][1]:.1f}" x2="{pts[1][0]:.1f}" y2="{pts[1][1]:.1f}" stroke="{colour}" stroke-width="2.5"/>\n'
        for x, y, v, assumed in pts:
            fill = "white" if assumed else colour
            b += f'<circle cx="{x:.1f}" cy="{y:.1f}" r="6" fill="{fill}" stroke="{colour}" stroke-width="2"/>\n'
            dy = 20 if x < (x0 + x1) / 2 else 4
            b += _text(x + 10, y + dy, f"{v:.2f}" + (" (by symmetry)" if assumed else ""), "start", 12, colour)
    b += _text(x0, 18, "grey: the progress evaluation", "start", 12, GREY, "bold")
    b += _text(x0 + 240, 18, "blue: the retreat evaluation", "start", 12, BLUE, "bold")
    b += _text(x0, h - 12, "20 games each against level 2; the open circle is level 2 against itself", "start", 12, GREY)
    _svg(os.path.join(FIG, "09-ablation.svg"), w, h, b)


if __name__ == "__main__" and sys.argv[1:] == ["figures"]:
    fig_profile()
    fig_ablation()
    print("wrote docs/book/figures/09-*.svg")


# ------------------------------------------------- solutions of the exercises
# Checked against solutions/09-where-does-the-bot-lose.md (ids "N.k-sol", k the exercise).
SOL = "solutions/09-where-does-the-bot-lose.md"


@example("9.3-sol", SOL, "The won games' profile at k = 20 of measurement 2b")
def _():
    p0, gap = 0.335, 0.133          # chapter 9.5.3 (the briefs' rounded baseline and gap)
    v = gap * (1 - p0)
    return [
        ("variance", f"0.133 \\times 0.665 = {v:.4f}"),
        ("won profile", f"0.335 + 0.0884/0.335 = 0.335 + {v / p0:.3f} = {p0 + v / p0:.3f}"),
        ("ratio of the distances", f"0.665/0.335 = {(1 - p0) / p0:.2f}"),
    ]


@example("9.4-sol", SOL, "The control opponent's Elo range, flag rate and the gifts removed")
def _():
    sd = math.sqrt(60 * (8 / 60) * (52 / 60))
    p = 8 / 60
    exact = sum(math.comb(60, k) * p ** k * (1 - p) ** (60 - k) for k in range(14, 61))
    z, zc = (14 - 8) / sd, (13.5 - 8) / sd
    phi = lambda x: 0.5 * (1 + math.erf(x / math.sqrt(2)))
    return [
        ("B = 18", f"400 \\times {math.log10(0.7 / 0.3):.4f} = {elo_from_score(42 / 60):.1f}"),
        ("B = 3", f"400 \\times {math.log10(19):.4f} = {elo_from_score(57 / 60):.1f}"),
        ("470 Elo in points", f"60/(1 + 10^{{470/400}}) = {60 / (1 + 10 ** (470 / 400)):.2f}"),
        ("sd", f"\\sqrt{{6.933}} = {sd:.3f}"),
        ("normal", f"= {z:.2f}$, probability about **{1 - phi(z):.3f}**"),
        ("continuity", f"= {zc:.2f}$, about {1 - phi(zc):.3f}"),
        ("exact tail", f"is **{exact:.3f}**"),
        ("once in", f"about once in {1 / exact:.0f} control matches"),
        ("without the gifts", f"400 \\log_{{10}}(50/6) = {elo_from_score(50 / 56):.1f}"),
    ]


@example("9.5-sol", SOL, "The retreat ablation with the fourth cell played")
def _():
    v3 = 0.6 * 0.4 / 20 + 0.25 * 0.75 / 20 * 2
    v4 = v3 + 0.5 * 0.5 / 20
    se = math.sqrt(v4)
    s = 0.25 + 0.24 + 0.1875 + 0.1875
    return [
        ("variance", f"0.03075 + 0.0125 = {v4:.5f}"),
        ("se", f"\\sqrt{{0.04325}} = {se:.3f}"),
        ("z", f"0.40/0.208 = {0.40 / round(se, 3):.2f}"),
        ("sum", f"= {s:.3f}/n"),
        ("games", f"n = {s / 0.01:.1f}"),
    ]


@example("9.6-sol", SOL, "Knowledge on the clock at two exchange rates")
def _():
    l2 = math.log2(1.35)
    return [
        ("cost at 119", f"119 \\log_2 1.35 = 119 \\times {l2:.3f} = {119 * l2:.1f}"),
        ("net at 119", f"40 - 51.5 = {40 - 51.5:.1f}"),
        ("break-even at 119", f"2^{{40/119}} = {2 ** (40 / 119):.2f}"),
        ("cost at 20", f"20 \\times 0.433 = {20 * l2:.1f}"),
        ("net at 20", f"40 - 8.7 = +{40 - 8.7:.1f}"),
        ("break-even at 20", f"2^{{40/20}} = {2 ** (40 / 20):.0f}"),
    ]


@example("9.7-sol", SOL, "The balance points of the simulated clocks")
def _():
    # shares printed by the solution's script on probe/clock/*.csv
    x = 100_000 + 25_000 * (18.4 - 7.3) / ((18.4 - 7.3) - (10.6 - 12.8))
    return [
        ("0.5 s balance", f"100\\,000 + 25\\,000 \\times 11.1/13.3`$"),
        ("interpolated", f"about {round(x, -4):,.0f}".replace(",", " ")),
        ("time at the 10th-percentile rate", f"take about {500_000 / 117_322:.1f} s"),
    ]


@example("9.8-sol", SOL, "Lost games needed for a profile's half-width")
def _():
    s = 0.312
    return [
        ("n", f"(1.96 \\times 0.312/0.05)^2 = {(1.96 * s / 0.05) ** 2:.0f}"),
        ("30 losses", f"1.96 \\times 0.312/\\sqrt{{30}} = {1.96 * s / math.sqrt(30):.2f}"),
        ("three copies", f"$13/256 = {13 / 256:.3f}$"),
        ("four copies", f"$1/256 = {1 / 256:.3f}$"),
    ]
