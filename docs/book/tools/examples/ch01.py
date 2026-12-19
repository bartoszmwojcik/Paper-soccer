"""Worked examples of chapter 1 (games as search).

The running example's counts (185 moves; 51 that lose at once, 119 after
which a reply scores, 15 safe; 135 225 positions after the replies; the
static scores) come from the engine at the book pin, by the commands in the
chapter's "How this was produced" boxes and in solutions/01-games-as-search.md.
"""

import math

from worked import example

CH = "01-games-as-search.md"
WIN = 1_000_000  # Search.winScore


@example("1.1", CH, "The size of the running example's tree, two complete moves deep")
def _():
    moves, lose_now, open_moves = 185, 51, 134
    leaves = 135225  # every reply of every open move (engine, chapter 1.1.3)
    uniform = moves ** 2
    return [
        ("open moves", f"{moves} - {lose_now} = {moves - lose_now}"),
        ("uniform guess", f"185^2 = {uniform:,}".replace(",", " ")),
        ("average replies", f"{leaves:,} / {open_moves} = {leaves / open_moves:.1f}".replace(",", " ")),
        ("real over guess", f"{leaves / uniform:.2f} times"),
    ]


@example("1.2", CH, "Negamax on a two-ply tree")
def _():
    # Our moves a, b; the opponent's replies with leaf values from OUR view.
    tree = {"a": [3, -2], "b": [1, 4]}
    # Minimax: the opponent minimises our value; we maximise.
    mins = {m: min(v) for m, v in tree.items()}
    root = max(mins.values())
    # Negamax: each node maximises the negation of its children's values;
    # the leaves (us to move again) keep v, and the opponent's node takes max(-v).
    opp = {m: max(-x for x in v) for m, v in tree.items()}
    root_neg = max(-opp[m] for m in tree)
    return [
        ("minimax", f"min(3, -2) = {mins['a']}, min(1, 4) = {mins['b']}, root = {root}"),
        ("negamax opponent", f"max(-3, 2) = {opp['a']}, max(-1, -4) = {opp['b']}"),
        ("negamax root", f"max(-{opp['a']}, -({opp['b']})) = {root_neg}"),
    ]


@example("1.3", CH, "Scores of wins and losses at a distance")
def _():
    # endValue: a game won at ply k is worth winScore - k to the winner.
    # The leaf threat check at ply k scores a win one ply later: winScore - (k + 1).
    # The solver turns a root value v of a win into own moves (winScore - v + 1) div 2.
    out = []
    for ply in (1, 3):
        out.append((f"win at ply {ply}", f"{WIN - ply:,}".replace(",", " ")))
    v = WIN - 3
    out.append(("own moves for a win at ply 3", f"(1 000 000 - 999 997 + 1) div 2 = {(WIN - v + 1) // 2}"))
    # toTable / fromTable: a win stored at the node's ply p is kept as v + p
    # and read back at another ply q as stored - q.
    stored = (WIN - 5) + 3
    out.append(("stored at ply 3", f"999 995 + 3 = {stored:,}".replace(",", " ")))
    out.append(("read at ply 1", f"999 998 - 1 = {stored - 1:,}".replace(",", " ")))
    return out


@example("1.4", CH, "Alpha-beta in the best case against minimax")
def _():
    out = []
    for b, d in ((12, 2), (12, 4)):
        full = b ** d
        best = b ** math.ceil(d / 2) + b ** math.floor(d / 2) - 1
        out.append((f"b={b}, d={d}", f"minimax {full:,} leaves; alpha-beta at best {best}".replace(",", " ")))
    out.append(("share at d=4", f"{(12 ** 2 + 12 ** 2 - 1) / 12 ** 4 * 100:.2f}%"))
    return out


@example("1.5", CH, "The cost of iterative deepening")
def _():
    b, d = 12, 4
    total = sum(b ** k for k in range(1, d + 1))
    last = b ** d
    return [
        ("all iterations", f"12 + 144 + 1 728 + 20 736 = {total:,}".replace(",", " ")),
        ("overhead", f"{total / last:.3f} times the last iteration"),
        ("bound b/(b-1)", f"12/11 = {b / (b - 1):.3f}"),
        ("bound for b=2", f"2/1 = {2 / 1:.3f}"),
    ]


@example("1.6", CH, "The bitboard grid")
def _():
    width, length = 8, 10
    cols, rows = width + 1, length + 3
    pts = cols * rows
    ball = (2, 5)
    idx = (ball[1] + 1) * cols + ball[0]
    keys = 4 * 128 + 128 + 1
    return [
        ("grid", f"{cols} x {rows} = {pts} points"),
        ("index of (2, 5)", f"(5 + 1) x 9 + 2 = {idx}"),
        ("zobrist keys", f"4 x 128 + 128 + 1 = {keys}"),
    ]


@example("1.7", CH, "Collisions of 64-bit hashes")
def _():
    out = []
    for label, n in (("table of 2^20", 2 ** 20), ("generator of 200 000", 200_000)):
        p = n * (n - 1) / 2 / 2 ** 64
        out.append((label, f"{p:.2e}"))
    return out


@example("1.8", CH, "Nodes and time")
def _():
    rate_n1 = 245_400  # level 5 on the bench, one core (search-bench-baseline)
    rate_server = 519_000  # level 5 on the server's settings after the speed work (opening-clock4)
    return [
        ("200 000 nodes at 245 400 nodes/s", f"{200_000 / rate_n1:.3f} s"),
        ("one second at 519 000 nodes/s", f"{rate_server * 1:,} nodes".replace(",", " ")),
        ("played over spent at 250 000", f"110 229 / 250 000 = {110_229 / 250_000:.2f}"),
    ]


@example("1.9", CH, "The running example's moves by kind")
def _():
    total, lose, score, safe = 185, 51, 119, 15
    assert lose + score + safe == total
    return [
        ("lose at once", f"{lose}/{total} = {100 * lose / total:.1f}%"),
        ("a reply scores", f"{score}/{total} = {100 * score / total:.1f}%"),
        ("safe", f"{safe}/{total} = {100 * safe / total:.1f}%"),
        ("unsafe", f"{lose} + {score} = {lose + score}"),
    ]


@example("1.10", CH, "The simple static score of three end points")
def _():
    def evaluate(x, y, length=10, width=8):
        # Bot.evaluate for the first player (attacks the top goal)
        progress = (length + 1 - y) - (y + 1)
        return progress * 100 - abs(x - width // 2) * 8
    return [
        ("(1, 5), the bot's move", f"{evaluate(1, 5)}"),
        ("(3, 6)", f"{evaluate(3, 6)}"),
        ("(1, 9), the search's move", f"{evaluate(1, 9)}"),
    ]


@example("1.11", CH, "UCT scores of two children")
def _():
    c = 0.7  # Bot.iterateTree
    parent = 300
    out = []
    for name, wins, n in (("A", 20, 30), ("B", 2, 3)):
        mean = wins / n
        bonus = c * math.sqrt(math.log(parent) / n)
        out.append((f"child {name}", f"{mean:.3f} + {bonus:.3f} = {mean + bonus:.3f}"))
    out.append(("ln 300", f"{math.log(parent):.3f}"))
    out.append(("visits per root child", f"3000 / 10 = {3000 // 10}"))
    return out


@example("1.12", CH, "Shares of the tactical suite and of the tournament")
def _():
    return [
        ("2 of 44", f"{100 * 2 / 44:.1f}%"),
        ("43 of 44", f"{100 * 43 / 44:.1f}%"),
        ("42 of 44", f"{100 * 42 / 44:.1f}%"),
        ("90% of 44", f"{0.9 * 44:.1f}"),
        ("solver proofs", f"28/317 = {100 * 28 / 317:.1f}%"),
        ("long games", f"68/315 = {100 * 68 / 315:.1f}%"),
    ]


# ------------------------------------------------- solutions of the exercises
# Checked against solutions/01-games-as-search.md (ids "N.k-sol", k the exercise).
SOL = "solutions/01-games-as-search.md"


def thin(n):
    """An integer as the solutions write it in maths: 135\\,276."""
    return f"{n:,}".replace(",", "\\,")


@example("1.4-sol", SOL, "Alpha-beta's best case on the running example's uneven tree")
def _():
    lose_now, open_moves, replies, r_min, r_max = 51, 134, 135225, 12, 9708  # chapter 1.1.3
    others = open_moves - 1
    lo, hi = lose_now + others + r_min, lose_now + others + r_max
    full = lose_now + replies
    uniform = 185 + 185 - 1
    return [
        ("leaves as a function of r*", f"{lose_now} + r^\\ast + {others} = {lose_now + others} + r^\\ast"),
        ("smallest", f"{lose_now + others} + {r_min} = {lo}"),
        ("largest", f"{lose_now + others} + {thin(r_max)} = {thin(hi)}"),
        ("full depth-2 tree", f"{lose_now} + {thin(replies)} = {thin(full)}"),
        ("share, smallest", f"{lo} / {thin(full)} = {100 * lo / full:.2f}\\%"),
        ("share, largest", f"{thin(hi)} / {thin(full)} = {100 * hi / full:.1f}\\%"),
        ("uniform formula", f"185^1 + 185^1 - 1 = {uniform}"),
        ("square root of the tree", f"\\sqrt{{{thin(full)}}} = {math.sqrt(full):.1f}"),
        ("range", f"{thin(hi)} / {lo} = {hi / lo:.0f}"),
    ]


@example("1.5-sol", SOL, "Full tables until one is expected to hold a collision")
def _():
    n = 2 ** 20
    q = n * (n - 1) / 2 * 2.0 ** -64
    mant, exp = f"{q:.2e}".split("e")
    m2, e2 = f"{1 / q:.2e}".split("e")
    return [
        ("q", f"{mant} \\times 10^{{{int(exp)}}}"),
        ("1/q", f"{m2} \\times 10^{{{int(e2)}}}"),
        ("in millions", f"about **{1 / q / 1e6:.0f} million full tables**"),
    ]


@example("1.6-sol", SOL, "UCT while the least-visited child keeps losing")
def _():
    c = 0.7

    def score(w, n, parent):
        return w / n + c * math.sqrt(math.log(parent) / n)

    out = []
    for parent, n_c in ((100, 10), (101, 11), (102, 12)):
        a, b, cc = score(22, 40, parent), score(30, 50, parent), score(4, n_c, parent)
        out.append((f"N = {parent}", f"| {parent} | {math.log(parent):.3f} | {a:.4f} | {b:.4f} |"))
        if parent > 100:
            mean, bonus = 4 / n_c, c * math.sqrt(math.log(parent) / n_c)
            out.append((f"C at N = {parent}", f"{mean:.4f} + {bonus:.4f} = {cc:.4f}"))
    ln = math.log(3000)
    out.append(("ln 3000", f"\\ln 3000 = {ln:.3f}"))
    out.append(("visit bound", f"\\frac{{0.49 \\cdot {ln:.3f}}}{{0.04}} = \\frac{{{0.49 * ln:.3f}}}{{0.04}} \\approx {0.49 * ln / 0.04:.0f}"))
    return out
