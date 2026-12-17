"""Worked examples of chapter 10 (search versus knowledge: speed is strength).

    python3 docs/book/tools/worked.py 10.1           # one example
    python3 docs/book/tools/examples/ch10.py figures  # writes docs/book/figures/10-*.svg

Every input number is quoted from a committed file at the book pin; the
chapter's sources table names the file and line of each.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from worked import example

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", ".."))
CH = "10-speed-is-strength.md"
Z95 = 1.96

# Measurement 1b (.ai/specs/research/2026-12-14-where-it08-loses/README.md:121-123):
# twice the nodes (500k against 250k) is worth +119 Elo, 95% interval +83 ... +162.
ELO_PER_DOUBLING = 119


def expected_elo(q, per_doubling=ELO_PER_DOUBLING):
    """The Elo a speed-up q is expected to buy if Elo grows by per_doubling per doubling of nodes."""
    return per_doubling * math.log2(q)


def sp(x):
    """A whole number with a thin space between thousands, as the text writes it."""
    return f"{x:,.0f}".replace(",", " ")


@example("10.1", CH, "The expected Elo of a speed-up q, 119 log2(q)")
def _():
    out = []
    for q in (1.1, 1.25, 1.5):
        out.append((f"log2 {q}", f"{math.log2(q):.4f}"))
        out.append((f"expected at {q}", f"{expected_elo(q):+.1f}"))
    q = 519085 / 253097  # the release benchmark's ratio of medians (example 10.3)
    out.append(("log2 of the release speed-up", f"{math.log2(q):.4f}"))
    out.append(("expected at the release speed-up", f"{expected_elo(q):+.1f}"))
    # inverse: the speed-up that the expectation says buys a given gain
    for d in (35, 60):
        out.append((f"speed-up for {d:+d}", f"{2 ** (d / ELO_PER_DOUBLING):.3f}"))
    # the second doubling of each measurement, as a difference of two ratings against one anchor
    out.append(("first measurement, 150k to 300k", f"{167 - 22:+d}"))
    out.append(("second measurement, 500k to 1M", f"{121 - 119:+d}"))
    return out


@example("10.2", CH, "Total rate and median time of the baseline (-N1, run 1)")
def _():
    # .ai/specs/research/2026-12-15-search-bench-baseline/README.md:51, 58, 64
    nodes = 74995134
    seconds = 306.5
    positions = 300
    mean_time = seconds / positions
    return [
        ("total rate", sp(nodes / seconds)),
        ("nodes per position", sp(nodes / positions)),
        ("mean time per position (s)", f"{mean_time:.3f}"),
        ("mean over median time", f"{mean_time / 0.76:.2f}"),
        ("one pass of the corpus at the new build's rate, s", f"{nodes / 519085:.0f}"),
    ]


@example("10.3", CH, "The release benchmark: speed-up from the medians, its range and spread")
def _():
    # .ai/specs/research/2026-12-16-faster-l5-release/README.md:68-71
    before = [252010, 253097, 253114]
    after = [518479, 519085, 519544]
    before_n = [218561, 218869, 218650]
    after_n = [435973, 436050, 436355]

    def med(xs):
        return sorted(xs)[1]

    return [
        ("ratio of medians, -N -A64m", f"{med(after) / med(before):.3f}"),
        ("ratio of medians, -N", f"{med(after_n) / med(before_n):.3f}"),
        ("worst pairing", f"{min(after) / max(before):.3f}"),
        ("best pairing", f"{max(after) / min(before):.3f}"),
        ("spread before", f"{100 * (max(before) - min(before)) / med(before):.2f}%"),
        ("spread after", f"{100 * (max(after) - min(after)) / med(after):.2f}%"),
    ]


def amdahl(omega, mu):
    """Overall speed-up when a share omega of the time is made mu times faster."""
    return 1.0 / ((1.0 - omega) + omega / mu)


@example("10.4", CH, "Amdahl's law: the most a part of the time can give")
def _():
    # profile shares: .ai/specs/research/2026-12-15-search-profile/README.md:15-17
    q = 518292 / 404266  # the table's measured step, .ai/runs/2026-12-16-mutable-table.md:114
    return [
        ("bound, network forward pass (0.193)", f"{1 / (1 - 0.193):.3f}"),
        ("forward pass twice as fast", f"{amdahl(0.193, 2):.3f}"),
        ("bound, table store (0.075)", f"{1 / (1 - 0.075):.3f}"),
        ("table step, measured", f"{q:.3f}"),
        ("share the table step implies at least", f"{1 - 1 / q:.3f}"),
    ]


@example("10.5", CH, "Reading the profile: seconds, calls and the profiled node rate")
def _():
    # .ai/specs/research/2026-12-15-search-profile/level5-250k.prof:5, 436 (netOutput below soEval: 19.0%, 2 203 254 entries)
    total = 464.98
    secs = 0.190 * total
    calls = 2203254
    nodes = 148 * 250000
    rate = nodes / total
    return [
        ("forward pass, seconds", f"{secs:.1f}"),
        ("per call, microseconds", f"{1e6 * secs / calls:.1f}"),
        ("nodes at most", sp(nodes)),
        ("profiled rate at most", sp(rate)),
        ("unprofiled -N1 rate over profiled", f"{245400 / rate:.1f}"),
    ]


def fnv1a64(data):
    h = 0xCBF29CE484222325
    for byte in data:
        h ^= byte
        h = (h * 0x100000001B3) % 2 ** 64
    return h


@example("10.6", CH, "FNV-1a, step by step, and the checksum of a reference file")
def _():
    out = []
    h = 0xCBF29CE484222325
    out.append(("start", f"{h:016x}"))
    out.append(("the FNV prime in decimal", sp(0x100000001B3)))
    for ch in "N\n":
        h ^= ord(ch)
        out.append((f"xor {ch!r}", f"{h:016x}"))
        h = (h * 0x100000001B3) % 2 ** 64
        out.append(("times the prime", f"{h:016x}"))
    path = os.path.join(ROOT, "bench/ref-search-learned-mlp-250000.csv")
    with open(path, encoding="utf-8") as f:
        lines = [l.rstrip("\n") for l in f]
    body = [l for l in lines if l and not l.startswith(("#", "id,", "checksum,"))]
    data = "".join(l + "\n" for l in body).encode("ascii")
    out.append(("result lines", f"{len(body)} lines"))
    out.append(("bytes hashed", f"{sp(len(data))} bytes"))
    out.append(("checksum", f"{fnv1a64(data):016x}"))
    return out


@example("10.7", CH, "Floating-point addition is not associative; signed zeros")
def _():
    return [
        ("(0.1 + 0.2) + 0.3", repr((0.1 + 0.2) + 0.3)),
        ("0.1 + (0.2 + 0.3)", repr(0.1 + (0.2 + 0.3))),
        ("1.5 + (-0.0)", repr(1.5 + -0.0)),
        ("(-0.0) + 0.0", repr(-0.0 + 0.0)),
        ("(-0.0) + (-0.0)", repr(-0.0 + -0.0)),
        ("-2.0 * 0.0", repr(-2.0 * 0.0)),
    ]


@example("10.8", CH, "Five speed-ups compose by multiplication")
def _():
    # each step's own before and after, -N -A64m, median of 3 (the five run plans in .ai/runs/)
    steps = [
        ("legal mask", 253260, 293178),
        ("forward pass", 292834, 298601),
        ("features", 298802, 351192),
        ("generator", 350478, 405075),
        ("table", 404266, 518292),
    ]
    out = []
    prod = 1.0
    log_sum = 0.0
    for name, b, a in steps:
        r = a / b
        prod *= r
        log_sum += math.log2(r)
        out.append((name, f"{r:.3f}"))
    out.append(("product", f"{prod:.3f}"))
    out.append(("sum of log2", f"{log_sum:.3f}"))
    out.append(("table's share of the sum", f"{math.log2(518292 / 404266) / log_sum:.2f}"))
    # Amdahl bounds from the profile's shares (taken before any step)
    for name, omega in (("legal mask, 14%", 0.14), ("features, 20%", 0.20), ("generator, 13%", 0.13)):
        out.append((f"bound, {name}", f"{1 / (1 - omega):.2f}"))
    # the same shares after the earlier steps, if those steps left this part's work alone
    before_gen = 1 / (293178 / 253260 * 298601 / 292834 * 351192 / 298802)
    share_gen = 0.13 / before_gen
    out.append(("generator's share after steps 1-3", f"{share_gen:.3f}"))
    out.append(("its bound", f"{1 / (1 - share_gen):.2f}"))
    before_tab = before_gen / (405075 / 350478)
    share_tab = 0.075 / before_tab
    out.append(("table's share after steps 1-4", f"{share_tab:.3f}"))
    out.append(("its bound", f"{1 / (1 - share_tab):.3f}"))
    return out


@example("10.9", CH, "Garbage collection: collections, the area, and the settings' ratios")
def _():
    # .ai/specs/research/2026-12-15-runtime-settings/README.md:26, 30-33, 64-70
    # .ai/specs/research/2026-12-16-faster-l5-release/README.md:68-71
    return [
        ("bound, garbage collection (0.111)", f"{1 / (1 - 0.111):.3f}"),
        ("fewer collections", f"{112800 / 1832:.1f}"),
        ("-A64m against the server", f"{254576 / 216957:.3f}"),
        ("expected Elo of -A64m", f"{expected_elo(254576 / 216957):+.1f}"),
        ("-N1 with two games", f"{100 * (1 - 120774 / 197242):.1f}%"),
        ("-A64m alone, old build", f"{253097 / 218650:.3f}"),
        ("-A64m alone, new build", f"{519085 / 436050:.3f}"),
        ("code and setting together", f"{519085 / 218650:.3f}"),
        ("expected Elo of both", f"{expected_elo(519085 / 218650):+.1f}"),
    ]


@example("10.11", CH, "Nodes per move on the clock, new over old")
def _():
    # .ai/specs/research/2026-12-16-faster-l5-release/README.md:101-102
    return [
        ("median", f"{180139 / 83220:.3f}"),
        ("mean", f"{234308 / 114615:.3f}"),
        ("depth >= 6, old", f"{100 * 1025 / 8971:.1f}%"),
        ("depth >= 6, new", f"{100 * 2050 / 8997:.1f}%"),
    ]


@example("10.10", CH, "Is +60 consistent with +119? Two independent estimates")
def _():
    def se(lo, hi):
        return (hi - lo) / 2 / Z95

    se_1b = se(83, 162)  # measurement 1b, +119 (+83 ... +162)
    se_rel = se(28, 98)  # release match, +60 (+28 ... +98), over seeds
    se_cl = se(13, 109)  # release match, clustered by opening (chapter 3), +13 ... +109
    se_d = math.hypot(se_1b, se_rel)
    se_dc = math.hypot(se_1b, se_cl)
    expected = expected_elo(519085 / 253097)
    return [
        ("SE of +119", f"{se_1b:.1f}"),
        ("SE of +60", f"{se_rel:.1f}"),
        ("SE of the difference", f"{se_d:.1f}"),
        ("z for 119 - 60", f"{(119 - 60) / se_d:.2f}"),
        # the expectation 119 log2(q) scales the estimate +119, and so its SE, by log2(q)
        ("SE of the expectation", f"{se_1b * math.log2(519085 / 253097):.1f}"),
        ("SE of the difference from the expectation", f"{math.hypot(se_1b * math.log2(519085 / 253097), se_rel):.1f}"),
        ("z for the expectation", f"{(expected - 60) / math.hypot(se_1b * math.log2(519085 / 253097), se_rel):.2f}"),
        ("SE of +60, clustered", f"{se_cl:.1f}"),
        ("SE of the difference, clustered", f"{se_dc:.1f}"),
        ("z, clustered", f"{(119 - 60) / se_dc:.2f}"),
    ]


# ------------------------------------------------------------------ figures
# python3 docs/book/tools/examples/ch10.py figures   (writes docs/book/figures/10-*.svg)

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


def fig_elo_nodes():
    """Elo against nodes (log scale) for measurements 1 and 1b."""
    w, h = 700, 380
    x0, x1, y0, y1 = 80, 600, 320, 40
    lo, hi = math.log2(50000), math.log2(1400000)
    elo_lo, elo_hi = -20, 200

    def X(n):
        return x0 + (math.log2(n) - lo) / (hi - lo) * (x1 - x0)

    def Y(e):
        return y0 - (e - elo_lo) / (elo_hi - elo_lo) * (y0 - y1)

    b = ""
    for e in range(0, 201, 50):
        b += f'<line x1="{x0}" y1="{Y(e):.1f}" x2="{x1}" y2="{Y(e):.1f}" stroke="{GRID}"/>\n'
        b += _text(x0 - 8, Y(e) + 4, f"{e:+d}" if e else "0", "end")
    for n, lab in ((75000, "75k"), (150000, "150k"), (250000, "250k"), (300000, "300k"), (500000, "500k"), (1000000, "1M")):
        b += f'<line x1="{X(n):.1f}" y1="{y0}" x2="{X(n):.1f}" y2="{y0 + 5}" stroke="{INK}"/>\n'
        b += _text(X(n), y0 + 20, lab, "middle")
    b += f'<line x1="{x0}" y1="{y0}" x2="{x1}" y2="{y0}" stroke="{INK}"/>\n'
    b += f'<line x1="{x0}" y1="{y0}" x2="{x0}" y2="{y1}" stroke="{INK}"/>\n'
    b += _text((x0 + x1) / 2, y0 + 45, "node budget per move (logarithmic scale)", "middle")
    b += f'<text x="22" y="{(y0 + y1) / 2:.1f}" transform="rotate(-90 22 {(y0 + y1) / 2:.1f})" text-anchor="middle" fill="{INK}">Elo against the series\' anchor</text>\n'
    # the 119-per-doubling line through the 250k anchor
    n_end = 250000 * 2 ** (190 / ELO_PER_DOUBLING)
    b += f'<line x1="{X(250000):.1f}" y1="{Y(0):.1f}" x2="{X(n_end):.1f}" y2="{Y(190):.1f}" stroke="{GREY}" stroke-dasharray="5,4"/>\n'
    b += _text(X(n_end) + 6, Y(190) + 4, "119 per doubling from 250k", "start", 12, GREY)

    def series(points, colour, anchor_n):
        s = f'<circle cx="{X(anchor_n):.1f}" cy="{Y(0):.1f}" r="5" fill="white" stroke="{colour}" stroke-width="2"/>\n'
        prev = (X(anchor_n), Y(0))
        for n, e, l, u in points:
            s += f'<line x1="{prev[0]:.1f}" y1="{prev[1]:.1f}" x2="{X(n):.1f}" y2="{Y(e):.1f}" stroke="{colour}" stroke-width="1.5"/>\n'
            s += f'<line x1="{X(n):.1f}" y1="{Y(l):.1f}" x2="{X(n):.1f}" y2="{Y(u):.1f}" stroke="{colour}" stroke-width="2"/>\n'
            s += f'<circle cx="{X(n):.1f}" cy="{Y(e):.1f}" r="5" fill="{colour}"/>\n'
            prev = (X(n), Y(e))
        return s

    # measurement 1: anchor 75k; 150k +22 (-16 ... +61), 300k +167 (+132 ... +208)
    b += series([(150000, 22, -16, 61), (300000, 167, 132, 208)], ORANGE, 75000)
    # measurement 1b: anchor 250k; 500k +119 (+83 ... +162), 1M +121 (+81 ... +162)
    b += series([(500000, 119, 83, 162), (1000000, 121, 81, 162)], BLUE, 250000)
    lx, ly = 420, 232
    b += f'<circle cx="{lx}" cy="{ly}" r="5" fill="{ORANGE}"/>\n'
    b += _text(lx + 12, ly + 5, "first doubling measurement: from 75k", "start", 12)
    b += f'<circle cx="{lx}" cy="{ly + 20}" r="5" fill="{BLUE}"/>\n'
    b += _text(lx + 12, ly + 25, "second doubling measurement: from 250k", "start", 12)
    b += _text(lx - 5, ly + 45, "open circle: the anchor (0)", "start", 11, GREY)
    b += _text(lx - 5, ly + 60, "bars: 95% intervals", "start", 11, GREY)
    _svg(os.path.join(FIG, "10-elo-per-doubling.svg"), w, h, b)


def fig_profile():
    """The profile's shares of time, inherited, by part of the search."""
    rows = [
        ("leaf evaluation: features", 20, BLUE),
        ("leaf evaluation: network forward pass", 19, BLUE),
        ("leaf evaluation: other", 2, BLUE),
        ("move generation: passUnchecked", 16, ORANGE),
        ("move generation: lists, sets, dedupe", 13, ORANGE),
        ("move generation: legalPasses", 5, ORANGE),
        ("move generation: other", 3, ORANGE),
        ("transposition-table store", 7.5, GREY),
        ("move ordering", 5.5, GREY),
        ("leaf pre-check", 5, GREY),
    ]
    w, h = 640, 60 + 28 * len(rows)
    x0, x1 = 290, 600
    b = ""
    for i, (name, v, c) in enumerate(rows):
        y = 30 + 28 * i
        b += _text(x0 - 8, y + 14, name, "end", 12)
        b += f'<rect x="{x0}" y="{y}" width="{v / 25 * (x1 - x0):.1f}" height="18" fill="{c}"/>\n'
        b += _text(x0 + v / 25 * (x1 - x0) + 6, y + 14, f"{v:g}%", "start", 12)
    b += _text(x0, h - 10, "share of the profiled run's time (inherited)", "start", 12, GREY)
    _svg(os.path.join(FIG, "10-profile-shares.svg"), w, h, b)


def fig_steps():
    """Node rate after each speed-up, -N -A64m, and the release benchmark."""
    steps = [
        ("before (old build)", 253097, GREY),
        ("1 legal mask", 293178, BLUE),
        ("2 forward pass", 298601, BLUE),
        ("3 features", 351192, BLUE),
        ("4 generator", 405075, BLUE),
        ("5 table", 518292, BLUE),
        ("after (new build)", 519085, ORANGE),
    ]
    w, h = 640, 60 + 32 * len(steps)
    x0, x1 = 170, 560
    b = ""
    for i, (name, v, c) in enumerate(steps):
        y = 30 + 32 * i
        b += _text(x0 - 8, y + 15, name, "end", 12)
        b += f'<rect x="{x0}" y="{y}" width="{v / 550000 * (x1 - x0):.1f}" height="20" fill="{c}"/>\n'
        b += _text(x0 + v / 550000 * (x1 - x0) + 6, y + 15, f"{v:,}".replace(",", " "), "start", 12)
    b += _text(x0, h - 10, "total nodes per second on the bench, +RTS -N -A64m, median of 3 runs", "start", 12, GREY)
    _svg(os.path.join(FIG, "10-speedup-steps.svg"), w, h, b)


if __name__ == "__main__" and sys.argv[1:] == ["figures"]:
    fig_elo_nodes()
    fig_profile()
    fig_steps()
    print("wrote docs/book/figures/10-*.svg")
