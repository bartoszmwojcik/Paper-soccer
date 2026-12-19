"""Worked examples of chapter 12 (lessons on research method).

    python3 docs/book/tools/worked.py 12.3            # one example
"""

import hashlib
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from worked import example, score_from_elo

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", ".."))
RES = os.path.join(ROOT, ".ai/specs/research")
CLOCK4 = os.path.join(RES, "2026-12-16-opening-clock4")
CH = "12-research-method.md"
Z95 = 1.96


def elo_se(p, n):
    """Standard error in Elo of a score p over n independent games (delta method, chapter 3)."""
    slope = 400.0 / (math.log(10) * p * (1 - p))
    return slope * math.sqrt(p * (1 - p) / n)


@example("12.1", CH, "The chance that one of several tests passes by luck")
def _():
    # Each rule "act if the lower end L of a 95% interval is above 0" acts on a
    # true effect of 0 with probability about 0.025 (one side of the interval).
    a = 0.025
    out = []
    for m in (1, 3, 4):
        out.append((f"{m} tests", f"{1 - (1 - a) ** m:.4f}"))
    return out


@example("12.6", CH, "What the hidden clusters cost the release match's interval")
def _():
    seeds, groups = 188, 57          # chapter 3, section 3.5.3
    lo_s, hi_s = 28, 98              # bootstrap over seeds
    lo_c, hi_c = 13, 109             # bootstrap over groups of seeds sharing an opening
    w_s, w_c = hi_s - lo_s, hi_c - lo_c
    return [
        ("seeds per opening", f"{seeds}/{groups} = {seeds / groups:.2f}"),
        ("widths", f"{w_s} and {w_c} Elo"),
        ("ratio", f"{w_c / w_s:.2f}"),
    ]


@example("12.3", CH, "What a 'not proven' interval still rules out")
def _():
    out = []
    for upper in (86, 44, 66):
        out.append((f"upper end +{upper}", f"a score of at most {100 * score_from_elo(upper):.1f}%"))
    return out


@example("12.2", CH, "The fingerprint of a file fixed before the games")
def _():
    with open(os.path.join(CLOCK4, "starts.csv"), "rb") as f:
        h = hashlib.sha256(f.read()).hexdigest()
    return [
        ("sha256", h),
        ("as the note abbreviates it", f"{h[:8]}…{h[-8:]}"),
        ("bits", f"{4 * len(h)} bits, {len(h)} hexadecimal digits"),
    ]


@example("12.5", CH, "Two gates against one fixed reference")
def _():
    # learn/runs/mlp-a/gates.csv: iteration 10 (57 of 100 against the champion of
    # iteration 8) and iteration 16 (57 of 100 against the champion of iteration 10).
    gates = [(57, 100), (57, 100)]
    elos = [400 * math.log10((k / n) / (1 - k / n)) for k, n in gates]
    chain = sum(elos)
    se_chain = math.sqrt(sum(elo_se(k / n, n) ** 2 for k, n in gates))
    # learn/runs/mlp-a/control.csv: the same fixed panel, 300 games each.
    before, after = 412, 298
    return [
        ("one gate", f"57/100 is {elos[0]:+.1f} Elo"),
        ("the chain", f"{chain:+.1f} Elo, SE {se_chain:.1f}, 95% half-width {Z95 * se_chain:.1f}"),
        ("the fixed panel", f"{after - before:+d} Elo".replace("-", "−")),
    ]


@example("12.4", CH, "The winner's curse: the estimates that pass overstate the effect")
def _():
    # A true +20 Elo, measured by a 400-game match at about an even score;
    # a result is "reported" only if its interval excludes zero.
    true, n = 20.0, 400
    se = elo_se(0.5, n)
    bar = Z95 * se
    a = (bar - true) / se
    phi = math.exp(-a * a / 2) / math.sqrt(2 * math.pi)
    tail = 0.5 * math.erfc(a / math.sqrt(2))
    mean_passing = true + se * phi / tail
    return [
        ("SE of 400 games", f"{se:.2f} Elo"),
        ("the bar", f"{bar:.2f} Elo"),
        ("a", f"{a:.3f}"),
        ("probability of passing", f"{tail:.3f}"),
        ("phi(a), 1 - Phi(a)", f"{phi:.4f}, {tail:.4f}"),
        ("mean estimate among the passes", f"+{mean_passing:.1f} Elo"),
    ]


# ------------------------------------------------- solutions of the exercises
# Checked against solutions/12-research-method.md (ids "N.k-sol", k the exercise).
SOL = "solutions/12-research-method.md"


def phi(z):
    return math.exp(-z * z / 2) / math.sqrt(2 * math.pi)


def upper_tail(z):
    return 0.5 * math.erfc(z / math.sqrt(2))


@example("12.1-sol", SOL, "Four tests kept at 0.025 together, and what it costs")
def _():
    a1 = 1 - 0.975 ** 0.25
    lo, hi = 0.9918, 0.9938          # Appendix A: Phi(2.4), Phi(2.5)
    frac = (1 - round(a1, 5) - lo) / (hi - lo)
    z = 2.4 + 0.1 * frac
    se = elo_se(0.5, 400)
    return [
        ("0.975^(1/4)", f"{0.975 ** 0.25:.6f}"),
        ("alpha'", f"{a1:.5f}"),
        ("interpolation", f"2.4 + 0.1 \\times {frac:.3f}"),
        ("standard errors", f"about {z:.2f} standard errors"),
        ("power at 1.96", f"{upper_tail(Z95 - 20 / se):.3f}"),
        ("power at 2.49", f"\\approx {upper_tail(2.4945 - 20 / se):.2f}"),
    ]


@example("12.2-sol", SOL, "The winner's curse at 1 600 games")
def _():
    se = elo_se(0.5, 1600)
    bar = Z95 * se
    a = (bar - 20) / se
    tail = upper_tail(a)
    return [
        ("sigma", f"{se:.2f}"),
        ("bar", f"{bar:.2f}"),
        ("a", f"{a:.3f}"),
        ("pass", f"{tail:.3f}"),
        ("mean among passes", f"{20 + se * phi(a) / tail:.1f}"),
    ]


@example("12.3-sol", SOL, "Selection in a chain of two gates at 55%")
def _():
    g = 400 * math.log10(0.61 / 0.39)
    s = elo_se(0.61, 100)
    chain_se = math.sqrt(2) * s
    sigma = elo_se(0.5, 100)
    b = 400 * math.log10(0.55 / 0.45)
    out = [
        ("gate", f"+{g:.1f}"),
        ("gate SE", f"{s:.1f}"),
        ("chain", f"+{2 * g:.1f}"),
        ("chain SE", f"{chain_se:.1f}"),
        ("half-width", f"{Z95 * chain_se:.1f}"),
        ("sigma", f"{sigma:.2f}"),
        ("bar", f"{b:.2f}"),
    ]
    for true in (0, 40):
        a = (b - true) / sigma
        m = true + sigma * phi(a) / upper_tail(a)
        out += [(f"a at {true}", f"{a:.3f}"),
                (f"mean among passes at {true}", f"about +{m:.0f}" if true == 0 else f"+{m:.1f}"),
                (f"chain of two at {true}", f"+{2 * m:.0f}")]
    return out
