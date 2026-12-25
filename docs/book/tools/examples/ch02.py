"""Worked examples of chapter 2 (evaluation functions by hand).

The features of the running example's positions were computed with the
library at the book pin (GHCi over `PaperSoccer.Eval.features`; the command
is in the chapter's "How this was produced" box). This module does the
arithmetic on them: dot products, the logistic of the score, the squared
error, one pass of coordinate descent, the phase weight and a small max flow.
"""

from collections import deque

from worked import example

CH = "02-evaluation-by-hand.md"

L, W = 10, 8  # the 10 x 8 board: length (goal to goal) and width

# src/PaperSoccer/Eval.hs, in Features order:
# progress, centre, mobility, replyBest, replyAverage, fewReplies, allOwnHalf,
# ownGoalDensity, theirGoalDensity, tempo
HAND = [100, 8, 10, 40, 6, -60, -80, -12, 12, 20]
FITTED = [-3, 139, -114, 393, -18, 337, -395, 78, -53, -953]
NAMES = ["progress", "centre", "mobility", "best end", "average end",
         "few ends", "all own half", "own-goal density", "their-goal density", "tempo"]

# The running example (148 passes), the bot (first player) to move, ball (2, 5).
# Its reachable end points, from B.reachableEnds at the pin.
ENDS_148 = [(4, 10), (1, 9), (1, 8), (1, 7), (7, 7), (7, 8), (5, 9), (4, 9),
            (2, 9), (6, 6), (5, 6), (1, 6), (1, 5)]
# After the bot's move N SW (150 passes), the owner (second player) to move, ball (1, 5).
ENDS_150 = [(4, 10), (1, 9), (1, 8), (1, 7), (7, 7), (7, 8), (5, 9), (4, 9),
            (2, 9), (6, 6), (5, 6), (1, 6)]
# After the safe move SE S S E NE E NW (155 passes), the owner to move, ball (5, 6).
X_SAFE = [2, -1, 7, 7, 24, 0, 0, 15, 7, 1]


def dot(w, x):
    return sum(a * b for a, b in zip(w, x))


def logistic(score, k=6000.0):
    """The project's logistic of a score: 1 / (1 + 10^(-score / k))."""
    return 1.0 / (1.0 + 10 ** (-score / k))


def features(ball, attacks_top, ends, mobility, own_density, their_density):
    """The ten features of Eval.features from their ingredients."""
    x, y = ball
    from_own = (lambda yy: L - yy) if attacks_top else (lambda yy: yy)
    progress = from_own(y) - (L - from_own(y))
    rows = [from_own(yy) for _, yy in ends]
    n = len(rows)
    best = max(rows) if n else 0
    average = (4 * sum(rows)) // n if n else 0
    return [progress, -abs(x - W // 2), mobility, best, average,
            max(0, 3 - n), 1 if n and best < L // 2 else 0,
            own_density, their_density, 1]


X_148 = features((2, 5), True, ENDS_148, 7, 7, 15)
X_150 = features((1, 5), False, ENDS_150, 7, 15, 7)


@example("2.1", CH, "The progress evaluation at the running example, from both sides")
def _():
    x, y = 2, 5
    toward_top = (L + 1 - y) - (y + 1)
    first = toward_top * 100 - abs(x - W // 2) * 8
    second = -toward_top * 100 - abs(x - W // 2) * 8
    return [
        ("rows of progress, first player", f"\\mathrm{{length}} - 2y = {L} - {2 * y} = {toward_top}"),
        ("the bot's score", f"{toward_top} x 100 - {abs(x - W // 2)} x 8 = {first}"),
        ("the owner's score", f"{-toward_top} x 100 - {abs(x - W // 2)} x 8 = {second}"),
        ("their sum", f"{first + second}, not 0"),
    ]


@example("2.2", CH, "The retreat evaluation on a 10 x 8 board")
def _():
    def retreat_first(y):
        return -100 * (L - 2 * y)
    return [
        ("ball on the goal line attacked (y = 0)", f"{retreat_first(0)}"),
        ("ball one row from the own goal line (y = 9)", f"{retreat_first(9)}"),
        ("ball on the own goal line (y = 10)", f"{retreat_first(10)}"),
        ("running example, ball in row 5", f"{retreat_first(5)}"),
    ]


@example("2.3", CH, "The phase weight after a safe move, and why it rounds towards zero")
def _():
    t, s, prog = 120, 155, -2
    k = max(-t, min(t, s - t))
    exact = 100 * prog * k / t
    toward_zero = int(exact)  # Haskell's quot
    floor_first = (100 * prog * k) // t  # Haskell's div, rounding down
    floor_second = (100 * -prog * k) // t
    return [
        ("clamped phase", f"clamp({s} - {t}, -{t}, {t}) = {k}"),
        ("exact value", f"100 x ({prog}) x {k} / {t} = {exact:.2f}"),
        ("rounded towards zero", f"{toward_zero} for the bot, {-toward_zero} for the owner"),
        ("rounded down", f"{floor_first} and {floor_second}, sum {floor_first + floor_second}"),
    ]


def max_flow(edges, s, t, order):
    """Unit-capacity max flow on an undirected graph by breadth-first
    augmenting paths (Edmonds-Karp). `order` fixes the neighbour order so
    the paths found are the ones the text shows. Returns k and the paths."""
    nbr = {v: [] for v in order}
    for a, b in edges:
        nbr[a].append(b)
        nbr[b].append(a)
    for v in nbr:
        nbr[v].sort(key=order.index)
    flow = {}  # flow[(a, b)] = 1 when one unit goes a -> b
    found = []
    while True:
        prev = {s: None}
        q = deque([s])
        while q and t not in prev:
            u = q.popleft()
            for v in nbr[u]:
                # residual: unused in this direction (or cancelling a -> direction)
                if v not in prev and flow.get((u, v), 0) == 0:
                    prev[v] = u
                    q.append(v)
        if t not in prev:
            break
        path, v = [t], t
        while prev[v] is not None:
            u = prev[v]
            if flow.get((v, u), 0):
                flow[(v, u)] = 0  # cancel the opposite flow
            else:
                flow[(u, v)] = 1
            path.append(u)
            v = u
        found.append("-".join(reversed(path)))
    return len(found), found


TOY = [("s", "a"), ("a", "b"), ("b", "t"), ("s", "c"), ("c", "b"), ("a", "d"), ("d", "t")]
TOY_ORDER = ["s", "a", "c", "b", "d", "t"]


@example("2.4", CH, "Edge-disjoint paths in the small graph of Figure 2.2")
def _():
    k, paths = max_flow(TOY, "s", "t", TOY_ORDER)
    return [
        ("first augmenting path", paths[0]),
        ("second augmenting path", paths[1]),
        ("number of edge-disjoint paths", f"\\kappa = {k}"),
        ("a cut of the same size", "{s-a, s-c}: 2 edges"),
    ]


@example("2.5", CH, "Edge-disjoint paths into a goal on the empty board")
def _():
    # From a post: straight in, or diagonally towards the middle; from the middle: three.
    post, middle = 2, 3
    return [("passes into one goal", f"{post} + {middle} + {post} = {2 * post + middle}")]


@example("2.6", CH, "The trap-aware features and score of the running example")
def _():
    rows = [L - y for _, y in ENDS_148]
    return [
        ("end points", f"{len(ENDS_148)} reachable end points"),
        ("best end", f"best is {max(rows)}"),
        ("sum of the rows", f"+ 12 + 5 = {sum(rows)}"),
        ("average feature", f"(4 x {sum(rows)}) div {len(rows)} = {4 * sum(rows) // len(rows)}"),
        ("feature vector", f"x = ({', '.join(str(v) for v in X_148)})"),
        ("fitted score", f"{dot(FITTED, X_148)}"),
        ("hand-picked score", f"{dot(HAND, X_148)}"),
    ]


@example("2.7", CH, "The score after the bot's losing move and after a safe move")
def _():
    rows = [y for _, y in ENDS_150]  # the owner defends y = 0
    return [
        ("after N SW, the owner's rows", f"best {max(rows)}, sum {sum(rows)}, average feature {4 * sum(rows) // len(rows)}"),
        ("after N SW, the owner's features", f"x = ({', '.join(str(v) for v in X_150)})"),
        ("after N SW, fitted score for the owner", f"{dot(FITTED, X_150)}, so {-dot(FITTED, X_150)} for the bot"),
        ("after N SW, hand-picked score for the owner", f"{dot(HAND, X_150)}"),
        ("after the safe move, fitted score for the owner", f"{dot(FITTED, X_SAFE)}, so {-dot(FITTED, X_SAFE)} for the bot"),
    ]


@example("2.8", CH, "The logistic of a score")
def _():
    s148, s150 = dot(FITTED, X_148), dot(FITTED, X_150)
    return [
        ("running example, the bot to move", f"p = {logistic(s148):.4f}"),
        ("after N SW, the owner to move", f"p = {logistic(s150):.4f}"),
        ("tempo alone", f"p = {logistic(FITTED[-1]):.4f}"),
        ("one more row of the best end point", f"odds times 10^(393/6000) = {10 ** (393 / 6000):.3f}"),
    ]


def texel_error(w, data, k=6000.0):
    return sum((y - logistic(dot(w, x), k)) ** 2 for x, y in data) / len(data)


TWO = [(X_148, 0), (X_150, 1)]  # the bot lost the game; the owner won it


@example("2.9", CH, "The squared error on two positions of the running example's game")
def _():
    e_hand, e_fit = texel_error(HAND, TWO), texel_error(FITTED, TWO)
    return [
        ("a constant prediction of 0.5", f"error {0.25:.4f}"),
        ("hand-picked weights", f"scores {dot(HAND, X_148)} and {dot(HAND, X_150)}, error {e_hand:.4f}"),
        ("fitted weights", f"scores {dot(FITTED, X_148)} and {dot(FITTED, X_150)}, error {e_fit:.4f}"),
        ("the project's fit, relative to 0.25", f"{0.25 - 0.2456:.4f} and {0.25 - 0.2415:.4f} below it"),
    ]


@example("2.10", CH, "One pass of coordinate descent on the two positions")
def _():
    step, w = 16, list(HAND)
    e = texel_error(w, TWO)
    out = [("start", f"error {e:.5f}")]
    moved = []
    for i in range(len(w)):
        for d in (step, -step):
            c = list(w)
            c[i] += d
            ec = texel_error(c, TWO)
            if ec < e:
                w, e = c, ec
                moved.append(f"{NAMES[i]} {'+' if d > 0 else '-'}{step}")
                break
    out.append(("weights moved", ", ".join(moved)))
    out.append(("after one pass", f"error {e:.5f}"))
    out.append(("scores after the pass", f"first still {dot(w, X_148)}, second {dot(HAND, X_150)} to {dot(w, X_150)}"))
    return out


# ------------------------------------------------- solutions of the exercises
# Checked against solutions/02-evaluation-by-hand.md (ids "N.k-sol", k the exercise).
SOL = "solutions/02-evaluation-by-hand.md"


@example("2.2-sol", SOL, "How hard three positions pull on the squared-error fit")
def _():
    import math
    k = 6000.0
    a = math.log(10) / k
    out = [
        ("a at K = 6000", f"a = 2.303 / 6000 = {a * 1e4:.2f} \\times 10^{{-4}}"),
        ("largest slope", f"{a / 4 * 1e5:.1f} \\times 10^{{-5}}"),
        ("p(-6000)", f"1/(1 + 10) = {logistic(-6000):.4f}"),
    ]
    for name, f, r in (("the running example", -475, 0), ("after `N SW`", 2003, 1), ("imagined", -6000, 1)):
        p = logistic(f, k)
        row = f"| {p:.4f} | {r - p:+.4f} | {p * (1 - p):.4f} | {(r - p) * p * (1 - p):+.4f} |"
        out.append((name, row.replace("-", "−")))
    return out


@example("2.3-sol", SOL, "Figure 2.2 with an extra point e")
def _():
    edges = TOY + [("s", "e"), ("e", "d")]
    k, paths = max_flow(edges, "s", "t", ["s", "a", "c", "e", "b", "d", "t"])
    math_path = lambda p: "-".join(f"$`{v}`$" for v in p.split("-"))
    return [
        ("first path", f"finds {math_path(paths[0])}"),
        ("second path", f"**Second path: {math_path(paths[1])}.**"),
        ("kappa", f"So $\\kappa = {k}$"),
    ]


@example("2.6-sol", SOL, "The owner's predicted chance three passes before the running example")
def _():
    return [
        ("exponent", f"10^{{{-599 / 6000:.4f}}}"),
        ("10^(-599/6000)", f"\\frac{{1}}{{1 + {10 ** (-599 / 6000):.4f}}}"),
        ("p(599)", f"= {logistic(599):.3f}"),
    ]
