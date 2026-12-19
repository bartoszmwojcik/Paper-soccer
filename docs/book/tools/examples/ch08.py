"""Worked examples of chapter 8 (diagnosing a learned model).

    python3 docs/book/tools/worked.py 8.4            # one example
    python3 docs/book/tools/examples/ch08.py figures # writes docs/book/figures/08-*.svg

Standard library only. The playout and score files are read from the
research notes at the book pin. The running example's move scores (examples
8.5 and the figure 08-running-example-ranking.svg) are the output of the
GHCi session in section 8.2.3 of the chapter, copied here.
"""

import csv
import math
import os
import statistics as st
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from worked import example

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", ".."))
RES = os.path.join(ROOT, ".ai/specs/research")
EARLY = os.path.join(RES, "2026-12-11-node-matrix-offline-comparison/early")
STEP0 = os.path.join(RES, "2026-12-13-search-score-step0")
RANKING = os.path.join(RES, "2026-12-13-move-ranking")
FIG = os.path.join(ROOT, "docs/book/figures")
CH = "08-diagnosing-a-model.md"

# The running example: each of the bot's 134 moves that do not end the game,
# scored as a depth-one search would (the model's leaf score for the owner
# after the move, negated), best first; "*" marks the 15 safe moves.
# Output of the GHCi session of section 8.2.3 (the released network,
# learn/runs/mlp-a/models/it08.json, and the first linear learned evaluation,
# learn/runs/g3-sanity/models/it02.json).
NETWORK = """-2447 -2469 -2474* -2496 -2500 -2505 -2509* -2514 -2515 -2532* -2553* -2561 -2566 -2577 -2580
-2602* -2602* -2606* -2637* -2646 -2656* -2675* -2682* -2685* -2698 -2704 -2705 -2749 -2769* -2803 -2806*
-2812 -2812 -2812 -2822* -2845 -2852 -2852 -2852 -2861 -2861 -2861 -2884 -2884 -2892 -2897 -2897 -2897
-2897 -2901 -2901 -2901 -2901 -2901 -2901 -2905 -2910 -2910 -2910 -2910 -2910 -2910 -2930 -2930 -2930 -2930
-2930 -2947 -2947 -2947 -2947 -2947 -2949 -2949 -2958 -2975 -2975 -2975 -2975 -2975 -2975 -2989 -2996 -2996
-2996 -2996 -2996 -2996 -2996 -2996 -2998 -2998 -3007 -3021 -3021 -3021 -3025 -3042 -3042 -3047 -3047 -3056
-3056 -3066 -3066 -3073 -3073 -3087 -3092 -3092 -3092 -3111 -3111 -3120 -3120 -3120 -3133 -3133 -3138 -3168
-3183 -3183 -3183 -3202 -3202 -3202 -3202 -3202 -3202 -3202 -3202 -3274 -3285 -3390"""
LINEAR = """-2658* -2709 -2709 -2709 -2710 -2710 -2710 -2711 -2711 -2711 -2711 -2711 -2711 -2712 -2713 -2714 -2714
-2819 -2819 -2819 -2819 -2820 -2820 -2820 -2820 -2820 -2821 -2821 -2821 -2821 -2821 -2821 -2822 -2822 -2823
-2824 -2824 -2834 -2835 -2835 -2836 -2836 -2836 -2837 -2924 -2926 -2927 -2929 -2930* -2930* -2992 -3041* -3045
-3047 -3048 -3048 -3048 -3049 -3049 -3049 -3049 -3049 -3049 -3050 -3050 -3050* -3051 -3051 -3052 -3052 -3111
-3137 -3158 -3158 -3159 -3159 -3159 -3159 -3159 -3160 -3160 -3160 -3160 -3160 -3160 -3161 -3161 -3161 -3162
-3162 -3163 -3163 -3165 -3165 -3165 -3165 -3165 -3165 -3165 -3165 -3173 -3173 -3173 -3174 -3175 -3175 -3175
-3177 -3183* -3184* -3199 -3200 -3262 -3263 -3265 -3267 -3267 -3268* -3296 -3323 -3324 -3348 -3379* -3380*
-3425* -3449 -3450 -3455* -3486* -3502 -3518 -3523* -3664* -3688"""
NSW_NETWORK = -3092  # the bot's actual move N SW under the network (GHCi session)


# ------------------------------------------------------------------ helpers
def read(path):
    with open(path, encoding="utf-8") as f:
        return list(csv.DictReader(f))


def moves(text):
    return [(int(t.rstrip("*")), t.endswith("*")) for t in text.split()]


def sign(a):
    return (a > 0) - (a < 0)


def kendall(x, y):
    """(concordant, discordant, pairs untied in x, pairs untied in y, tau-b)."""
    c = d = nx = ny = 0
    for i in range(len(x)):
        for j in range(i + 1, len(x)):
            a, b = sign(x[i] - x[j]), sign(y[i] - y[j])
            nx += a != 0
            ny += b != 0
            c += a * b > 0
            d += a * b < 0
    return c, d, nx, ny, (c - d) / math.sqrt(nx * ny)


def auc(scored):
    """The share of (safe, unsafe) pairs with the safe move scored higher (ties half)."""
    safe = [s for s, ok in scored if ok]
    bad = [s for s, ok in scored if not ok]
    good = sum((a > b) + 0.5 * (a == b) for a in safe for b in bad)
    return good, len(safe) * len(bad), good / (len(safe) * len(bad))


def entropy(v):
    """The binary entropy in nats: the expected log-loss of predicting v when the label is 1 with probability v."""
    return -(v * math.log(v) + (1 - v) * math.log(1 - v))


def pearson(a, b):
    ma, mb = st.mean(a), st.mean(b)
    num = sum((x - ma) * (y - mb) for x, y in zip(a, b))
    return num / math.sqrt(sum((x - ma) ** 2 for x in a) * sum((y - mb) ** 2 for y in b))


def early_win_rates():
    """Per position (seed, k): group, BotFirst win rate, RandomFirst win rate (24 playouts each)."""
    by = {}
    for r in read(os.path.join(EARLY, "playouts.csv")):
        v = by.setdefault((r["seed"], r["k"]), {"group": r["group"], "BotFirst": [], "RandomFirst": []})
        v[r["arm"]].append(float(r["result"]))
    return {k: (v["group"], st.mean(v["BotFirst"]), st.mean(v["RandomFirst"])) for k, v in by.items()}


# ------------------------------------------------------------------ examples
@example("8.1", CH, "The spread of the early and late positions' true win rates")
def _():
    wr = early_win_rates()
    n = 24
    out = []
    for g in ("early", "late"):
        w = [b for grp, b, _ in wr.values() if grp == g]
        var = st.variance(w)
        noise = st.mean([x * (1 - x) for x in w]) / (n - 1)
        spread = math.sqrt(var - noise)
        ext = sum(1 for x in w if x <= 0.3 or x >= 0.7) / len(w)
        out += [
            (f"{g}: positions", f"{len(w)}"),
            (f"{g}: mean win rate", f"{st.mean(w):.3f}"),
            (f"{g}: observed variance", f"{var:.4f}"),
            (f"{g}: binomial part", f"{noise:.4f}"),
            (f"{g}: spread squared", f"{var - noise:.4f}"),
            (f"{g}: spread", f"{spread:.3f}"),
            (f"{g}: share at 30% or below, or 70% or above", f"{100 * ext:.0f}%"),
        ]
    out.append(("playout noise of a 50/50 position", f"{math.sqrt(0.25 / n):.3f}"))
    return out


@example("8.2", CH, "How much of an early label is signal")
def _():
    s = 0.158
    vbar = 0.541
    total = vbar * (1 - vbar)
    return [
        ("signal variance", f"{s ** 2:.4f}"),
        ("label variance at the mean win rate", f"{total:.4f}"),
        ("share of signal", f"{s ** 2 / total:.3f}"),
        ("share of signal, the note's round 0.25", f"{s ** 2 / 0.25:.3f}"),
    ]


@example("8.3", CH, "The noise ceiling of the log-loss")
def _():
    lo, hi = 0.5 - 0.158, 0.5 + 0.158
    return [
        ("coin", f"{entropy(0.5):.4f}"),
        ("a position worth 0.7", f"{entropy(0.7):.4f}"),
        ("positions worth 0.342 or 0.658", f"{entropy(lo):.4f}"),
        ("excess of a model that always says 0.5 there", f"{entropy(0.5) - entropy(hi):.4f}"),
    ]


@example("8.4", CH, "Kendall's tau-b for the six children of one early position")
def _():
    seed, k = "1072329", "8"
    arms = ["BotFirst", "RandomFirst", "Random2", "Random3", "Random4", "Random5"]
    res = {}
    for r in read(os.path.join(RANKING, "playouts.csv")):
        if r["seed"] == seed and r["k"] == k:
            res.setdefault(r["arm"], []).append(float(r["result"]))
    score = {r["arm"]: int(r["score"]) for r in read(os.path.join(RANKING, "score-static.csv")) if r["seed"] == seed and r["k"] == k}
    w = [st.mean(res[a]) for a in arms]
    s = [score[a] for a in arms]
    c, d, nx, ny, t = kendall(s, w)
    return [
        ("win rates (48 playouts)", " | ".join(f"{x:.3f}" for x in w)),
        ("static scores", " | ".join(str(x).replace("-", "−") for x in s)),
        ("concordant", f"$n_{{\\mathrm{{c}}}} = 4 + 4 + 1 + 1 + 1 = {c}$"),
        ("discordant", f"$n_{{\\mathrm{{d}}}} = 1 + 2 + 1 = {d}$"),
        ("tau", f"({c} - {d}) / {nx} = {t:.3f}"),
        ("pairs ordered right", f"{c}/{nx} = {c / nx:.3f}"),
    ]


@example("8.5", CH, "The released network ranks the running example's moves")
def _():
    net, lin = moves(NETWORK), moves(LINEAR)
    ranks = [i for i, (_, ok) in enumerate(net, 1) if ok]
    nsw = 1 + sum(1 for s, _ in net if s > NSW_NETWORK)
    g, n, a = auc(net)
    gl, nl, al = auc(lin)
    _, _, _, _, tn = kendall([s for s, _ in net], [ok for _, ok in net])
    _, _, _, _, tl = kendall([s for s, _ in lin], [ok for _, ok in lin])
    # over all 185 moves: the 51 that end the game lose, below every safe move
    g185 = g + 15 * 51
    return [
        ("moves that do not end the game", f"{len(net)}"),
        ("ranks of the safe moves", ", ".join(map(str, ranks))),
        ("rank of N SW", f"{nsw}"),
        ("network: safe above unsafe", f"{g:g} of {n}"),
        ("network: AUC", f"{a:.4f}"),
        ("network, all 185 moves", f"{g185:g} of {15 * 170}"),
        ("network, all 185 moves: AUC", f"{g185 / (15 * 170):.4f}"),
        ("linear: safe above unsafe", f"{gl:g} of {nl}"),
        ("linear: AUC", f"{al:.4f}"),
        ("tau-b, network", f"{tn:.3f}"),
        ("all pairs", f"$`n_{{\\mathrm{{p}}}} =`$ {len(net) * (len(net) - 1) // 2}"),
        ("pairs ordered by the score", f"{kendall([s for s, _ in net], [ok for _, ok in net])[2]}"),
        ("tau-b numerator", f"$`1619 - 166 =`$ {kendall([s for s, _ in net], [ok for _, ok in net])[0] - kendall([s for s, _ in net], [ok for _, ok in net])[1]}"),
        ("tau-b, linear", f"{tl:.3f}".replace("-", "−")),
    ]


@example("8.6", CH, "Step 0: the teacher's probability against the playouts")
def _():
    wr = early_win_rates()
    out = []
    for g in ("early", "late"):
        rows = [r for r in read(os.path.join(STEP0, "score-200k.csv")) if r["group"] == g]
        p = [float(r["p"]) for r in rows]
        w = [wr[(r["seed"], r["k"])][1] for r in rows]
        forced = [r["forced"] == "1" for r in rows]
        po = [x for x, f in zip(p, forced) if not f]
        wo = [x for x, f in zip(w, forced) if not f]
        out += [
            (f"{g}: correlation", f"{pearson(p, w):.4f}"),
            (f"{g}: mean distance from 50%", f"{st.mean([abs(x - 0.5) for x in p]):.4f}"),
            (f"{g}: forced positions", f"{sum(forced)} of the {len(rows)}"),
            (f"{g}: correlation without them", f"{pearson(po, wo):.4f}"),
            (f"{g}: mean distance without them", f"{st.mean([abs(x - 0.5) for x in po]):.4f}"),
        ]
    return out


@example("8.7", CH, "The move-ranking rule on the study's numbers")
def _():
    c, ts, t10, t2 = 0.238, 0.043, 0.012, 0.095
    rs, rd = round(ts / c, 2), round(t2 / c, 2)
    return [
        ("static / ceiling", f"{rs:.2f}"),
        ("200k / ceiling", f"{rd:.2f}"),
        ("gain of the search", f"{rd:.2f} - {rs:.2f} = {rd - rs:.2f}"),
        ("pairs ordered right", ", ".join(f"{100 * (1 + t) / 2:.0f}%" for t in (c, ts, t10, t2))),
    ]


@example("8.8", CH, "More data: the margin, the gain and a rough exchange rate")
def _():
    gap = 0.00849
    delta = gap / 3
    d = 0.00101
    rows = (442150, 2948274, 3493400)
    return [
        ("margin", f"{gap} / 3 =`$ {delta:.5f}"),
        ("gain as a share of the margin", f"{d / 0.00283:.2f}"),
        ("rough Elo", f"{d / gap * 110:.1f} Elo"),
        ("rows, times the base", f"{rows[1] / rows[0]:.1f} and {rows[2] / rows[0]:.1f}"),
        ("noise falls by", f"{math.sqrt(rows[2] / rows[0]):.2f}"),
    ]


@example("8.9", CH, "Extra targets: what the heads learnt and what the value lost")
def _():
    heads = [("k_own 2 moves on", 0.434, 0.217), ("k_own 6 moves on", 0.513, 0.358), ("moves left", 1.005, 0.364)]
    out = [(name, f"{a / b:.2f}") for name, b, a in heads]
    out.append(("value loss as a share of the margin", f"{0.00079 / 0.00283:.2f}"))
    return out


# ------------------------------------------------------------------ figures
def svg(path, w, h, body):
    with open(path, "w", encoding="utf-8") as f:
        f.write(f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}" '
                f'font-family="Helvetica, Arial, sans-serif" font-size="12">\n'
                f'<rect width="{w}" height="{h}" fill="white"/>\n{body}</svg>\n')


def figure_spread():
    """Histograms of the early and late positions' BotFirst win rates."""
    wr = early_win_rates()
    W, H, left, top, pw, ph = 640, 300, 60, 30, 260, 200
    body = []
    for col, g in enumerate(("early", "late")):
        w = [b for grp, b, _ in wr.values() if grp == g]
        bins = [0] * 10
        for x in w:
            bins[min(int(x * 10), 9)] += 1
        share = [b / len(w) for b in bins]
        x0 = left + col * (pw + 60)
        body.append(f'<text x="{x0 + pw / 2}" y="18" text-anchor="middle" font-weight="bold">'
                    f'{g} positions ({len(w)})</text>')
        for i in range(6):
            y = top + ph - i * ph / 5 * 1.0
            body.append(f'<line x1="{x0}" y1="{y}" x2="{x0 + pw}" y2="{y}" stroke="#ddd"/>')
            if col == 0:
                body.append(f'<text x="{x0 - 6}" y="{y + 4}" text-anchor="end">{i * 10}%</text>')
        for i, s in enumerate(share):
            bh = s / 0.5 * ph
            body.append(f'<rect x="{x0 + i * pw / 10 + 1}" y="{top + ph - bh}" width="{pw / 10 - 2}" height="{bh}" '
                        f'fill="{"#3b6ea5" if g == "early" else "#c0504d"}"/>')
        for i in range(0, 11, 2):
            body.append(f'<text x="{x0 + i * pw / 10}" y="{top + ph + 16}" text-anchor="middle">{i / 10:.1f}</text>')
        body.append(f'<text x="{x0 + pw / 2}" y="{top + ph + 34}" text-anchor="middle">'
                    f'win rate of the side to move (24 playouts)</text>')
        body.append(f'<line x1="{x0 + pw / 2}" y1="{top}" x2="{x0 + pw / 2}" y2="{top + ph}" stroke="#555" stroke-dasharray="4 3"/>')
    body.append(f'<text x="14" y="{top + ph / 2}" transform="rotate(-90 14 {top + ph / 2})" text-anchor="middle">share of positions</text>')
    svg(os.path.join(FIG, "08-playout-spread.svg"), W, H, "\n".join(body) + "\n")


def figure_ranking():
    """The running example's 134 moves on each model's scale, safe ones marked."""
    W, H, left, right = 680, 210, 150, 30
    rows = [("released network", moves(NETWORK)), ("first linear model", moves(LINEAR))]
    body = ['<text x="340" y="18" text-anchor="middle" font-weight="bold">'
            'The bot\'s 134 moves, best first by each model (rank 1 at the left)</text>']
    pw = W - left - right
    for r, (name, ms) in enumerate(rows):
        y = 60 + r * 70
        body.append(f'<text x="{left - 10}" y="{y + 4}" text-anchor="end">{name}</text>')
        body.append(f'<line x1="{left}" y1="{y}" x2="{left + pw}" y2="{y}" stroke="#999"/>')
        for i, (_, ok) in enumerate(ms):
            x = left + i * pw / (len(ms) - 1)
            if ok:
                body.append(f'<line x1="{x:.1f}" y1="{y - 16}" x2="{x:.1f}" y2="{y + 16}" stroke="#2e7d32" stroke-width="3"/>')
            else:
                body.append(f'<line x1="{x:.1f}" y1="{y - 6}" x2="{x:.1f}" y2="{y + 6}" stroke="#bbb" stroke-width="1"/>')
    for rank in (1, 34, 67, 100, 134):
        x = left + (rank - 1) * pw / 133
        body.append(f'<text x="{x:.1f}" y="{H - 30}" text-anchor="middle">{rank}</text>')
    body.append(f'<text x="{left + pw / 2}" y="{H - 10}" text-anchor="middle">rank of the move '
                f'(tall green: one of the 15 safe moves; short grey: unsafe)</text>')
    svg(os.path.join(FIG, "08-running-example-ranking.svg"), W, H, "\n".join(body) + "\n")


if __name__ == "__main__" and sys.argv[1:] == ["figures"]:
    figure_spread()
    figure_ranking()
    print("wrote figures/08-playout-spread.svg and figures/08-running-example-ranking.svg")


# ------------------------------------------------- solutions of the exercises
# Checked against solutions/08-diagnosing-a-model.md (ids "N.k-sol", k the exercise).
SOL = "solutions/08-diagnosing-a-model.md"


@example("8.2-sol", SOL, "The binomial part of a 50/50 position's variance")
def _():
    signal = 0.0250
    n = round(0.25 / (signal / 10))
    return [
        ("playouts", f"$n = {n}$ playouts per position"),
        ("with 24", f"$0.25/24 = {0.25 / 24:.4f}$, about {100 * 0.25 / 24 / signal:.0f}% of the signal variance"),
    ]


@example("8.4-sol", SOL, "The gain of a perfect model over a coin, by Taylor and exactly")
def _():
    def gain(s):
        return math.log(2) - entropy(0.5 + s)

    sv, s2 = 0.158, 0.3
    return [
        ("early, Taylor", f"$2 \\times 0.158^2 = {2 * sv ** 2:.4f}$"),
        ("early, exact", f"against the exact {gain(sv):.4f}"),
        ("0.2/0.8, Taylor", f"$2 \\times 0.09 = {2 * s2 ** 2:.2f}$"),
        ("0.2/0.8, exact", f"against the exact {gain(s2):.4f}"),
        ("fourth-order term", f"adds {4 / 3 * s2 ** 4:.4f} at $h = 0.3$ ({2 * s2 ** 2 + 4 / 3 * s2 ** 4:.4f})"),
    ]


@example("8.6-sol", SOL, "Pearson and tau-b on step 0's early positions, with and without the forced ones")
def _():
    wr = early_win_rates()
    rows = [r for r in read(os.path.join(STEP0, "score-200k.csv")) if r["group"] == "early"]
    p = [float(r["p"]) for r in rows]
    w = [wr[(r["seed"], r["k"])][1] for r in rows]
    forced = [r["forced"] == "1" for r in rows]
    po = [x for x, f in zip(p, forced) if not f]
    wo = [x for x, f in zip(w, forced) if not f]
    nf, no = sum(forced), len(po)
    pairs = len(rows) * (len(rows) - 1) // 2
    touched = nf * no + nf * (nf - 1) // 2
    r_all, r_open = pearson(p, w), pearson(po, wo)
    t_all, t_open = kendall(p, w)[4], kendall(po, wo)[4]
    c = d = t = 0
    for i in range(len(rows)):
        for j in range(i + 1, len(rows)):
            if forced[i] or forced[j]:
                s = sign(p[i] - p[j]) * sign(w[i] - w[j])
                c, d, t = c + (s > 0), d + (s < 0), t + (s == 0)

    def m(x):
        return f"{x:.3f}".replace("-", "−")

    return [
        ("pairs", f"$7 \\times 93 = {nf * no}$ pairs"),
        ("touched", f"{touched} of the {pairs // 1000} {pairs % 1000} pairs, {100 * touched / pairs:.0f}%"),
        ("bound", f"$`1\\,344/4\\,950 = {2 * touched / pairs:.2f}`$"),
        ("output all", f"all {len(rows)} {r_all:.3f} {t_all:.3f}"),
        ("output open", f"open {no} {r_open:.3f} {t_open:.3f}"),
        ("Pearson fell", f"Pearson fell by {r_all - r_open:.3f}, from {r_all:.3f} to {r_open:.3f}"),
        ("tau fell", f"tau-b by {t_all - t_open:.3f}, from {t_all:.3f} to {m(t_open)}"),
        ("forced pairs", f"{c} are concordant, none discordant and {t} tied"),
        ("distinct win rates", f"only {len(set(w))} distinct values"),
    ]
