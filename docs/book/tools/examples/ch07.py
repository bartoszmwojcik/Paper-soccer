"""Worked examples of chapter 7 (representations and features).

Inputs are committed files at the book pin: the research notes and result files
of the node matrix (.ai/specs/research/2026-12-11-node-degree-matrix/,
2026-12-11-node-matrix-offline-comparison/), the move-distance features
(2026-12-12-move-distance-features/) and the relative distance m / n
(2026-12-13-relative-distance-m-over-n/), and the running example's game.
Values the engine computed on the running example (GHCi at the pin, the
session of Exercise 7.6) are typed in with that source named.
"""

import json
import math
import os

from worked import example, sigmoid

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", ".."))
CH = "07-representations.md"
RES = os.path.join(ROOT, ".ai/specs/research")
GAME = os.path.join(RES, "games/2026-11-28-owner-vs-mcts-trap.json")
WIDTH, LENGTH = 8, 10


def report(note):
    with open(os.path.join(RES, note), encoding="utf-8") as f:
        return json.load(f)


def weights(path):
    """A search-moves / search-moveq weight file: {state: [bias, w1, ...]}."""
    out = {}
    with open(os.path.join(RES, path), encoding="utf-8") as f:
        for line in f:
            if line.startswith("#") or not line.strip():
                continue
            parts = line.split()
            out[parts[0]] = [float(v) for v in parts[1:]]
    return out


def empty_value(x, y):
    side_x, side_y = x in (0, WIDTH), y in (0, LENGTH)
    if side_x and side_y:
        return 1
    if side_y and x == WIDTH // 2:
        return 8
    if side_y and x in (WIDTH // 2 - 1, WIDTH // 2 + 1):
        return 6
    if side_x or side_y:
        return 3
    return 8


@example("7.1", CH, "How much a representation tells about the result: log-loss below a coin")
def _():
    r = report("2026-12-11-node-matrix-offline-comparison/report.json")["models"]
    coin = math.log(2)
    lin, a128, b128 = r["linear"]["test"], r["A128"]["test"], r["B128"]["test"]
    g_lin, g_a, g_b = coin - lin, coin - a128, coin - b128
    return [
        ("coin", f"ln 2 = {coin:.4f}"),
        ("linear on the 15", f"{g_lin:.5f}"),
        ("network on the 15 (A128)", f"{g_a:.5f}"),
        ("network on the node matrix (B128)", f"{g_b:.5f}"),
        ("A128 over linear", f"{100 * (g_a / g_lin - 1):.1f}% more"),
        ("A128 gain in bits", f"{g_a / coin:.4f} bits per position"),
    ]


@example("7.2", CH, "Parameters of the networks on two representations")
def _():
    def net(inputs, hidden):
        return inputs * hidden + hidden + hidden + 1

    a128 = net(19, 128) + 4 * (15 + 1)
    b128 = net(3 * 99 + 2 + 4, 128) + 4 * (2 + 1)
    games = 10964
    return [
        ("A128", f"{a128} parameters"),
        ("B128", f"{b128} parameters"),
        ("ratio", f"{b128 / a128:.1f} times as many"),
        ("A128 per training game", f"{a128 / games:.2f} parameters per game"),
        ("B128 per training game", f"{b128 / games:.2f} parameters per game"),
    ]


@example("7.3", CH, "The node matrix and the handshake count")
def _():
    with open(GAME, encoding="utf-8") as f:
        passes = json.load(f)["passes"][:148]
    m = {(x, y): empty_value(x, y) for y in range(LENGTH + 1) for x in range(WIDTH + 1)}
    empty = sum(m.values())
    for p in passes:
        for end in (p["from"], p["to"]):
            m[(end["x"], end["y"])] -= 1
    inner, top_bottom, left_right, corners = 7 * 9 * 8, 2 * (3 + 3 + 6 + 8 + 6 + 3 + 3), 2 * 9 * 3, 4
    odd = sorted(k for k, v in m.items() if (empty_value(*k) - v) % 2 == 1)
    return [
        ("points", f"{len(m)} points"),
        ("empty board", f"{inner} + {top_bottom} + {left_right} + {corners} = {empty}"),
        ("running example", f"{sum(m.values())}"),
        ("difference", f"{empty} - {sum(m.values())} = {empty - sum(m.values())} = 2 x {len(passes)}"),
        ("odd counts", ", ".join(f"({a}, {b})" for a, b in odd)),
        ("ball value", f"{m[(2, 5)]}"),
        ("bounce points", f"{sum(1 for v in m.values() if v < 8)} of 99 points bounce"),
    ]


@example("7.4", CH, "Mirror image and rotation of the ball's index")
def _():
    x, y = 2, 5
    i = 9 * y + x
    mirror = 9 * y + (WIDTH - x)
    rotated = 98 - i
    return [
        ("index", f"9 x 5 + 2 = {i}"),
        ("mirror", f"9 x 5 + (8 - 2) = {mirror}"),
        ("rotation", f"98 - {i} = {rotated}, the point ({WIDTH - x}, {LENGTH - y})"),
    ]


@example("7.5", CH, "Move distance, pass distance and the relative distances on the empty board")
def _():
    d, m, n, k = 6, 4, 65, 7  # derived in the text; the engine prints [5,5,4,4,6,6,65,65]
    return [
        ("r", f"m / d = {m}/{d} = {m / d:.4f}"),
        ("q", f"m / n = {m}/{n} = {m / n:.4f}"),
        ("k5", f"{k}, capped at 5: {min(k, 5)}"),
        ("n", f"7 x 9 + 2 = {7 * 9 + 2}"),
    ]


@example("7.6", CH, "The owner's move distance after each of the bot's moves")
def _():
    # GHCi at the pin (Exercise 7.6): over the 134 moves that do not end the
    # game, the owner's m_attacked and pass distance after the move.
    safe_m = {1: 15}
    unsafe_m = {0: 119}
    safe_d = {3: 3, 4: 4, 5: 7, 6: 1}
    unsafe_d = {1: 2, 2: 9, 3: 4, 4: 2, 5: 87, 6: 15}
    return [
        ("moves", f"{sum(safe_m.values()) + sum(unsafe_m.values())}"),
        ("m after safe moves", "m = 1 after all 15 safe moves"),
        ("m after unsafe moves", "m = 0 after all 119 unsafe moves"),
        ("d after safe moves", f"pass distance {min(safe_d)} to {max(safe_d)} after the safe moves"),
        ("d after unsafe moves", f"pass distance {min(unsafe_d)} to {max(unsafe_d)} after the unsafe moves"),
        ("unsafe at d >= 3", f"{sum(v for k, v in unsafe_d.items() if k >= 3)} of the 119 unsafe moves have d >= 3"),
    ]


@example("7.7", CH, "The fitted six-feature model on the running example's two moves")
def _():
    w = weights("2026-12-12-move-distance-features/out/linear-N.txt")["own"]
    # order: bias k5_own k5_attacked m_own m_attacked r_own r_attacked
    after_nsw = [0, 5, 0, 0, 0, 0]  # owner's view after N SW (GHCi: moveRow [0,5,0,0,0,6,..])
    after_safe = [0, 4, 0, 1, 0, 1 / 6]  # after SE S S E NE E NW (moveRow [0,4,0,1,0,6,..])

    def z(x):
        return w[0] + sum(a * b for a, b in zip(w[1:], x))

    z1, z2 = z(after_nsw), z(after_safe)
    return [
        ("weights", f"bias {w[0]:.4f}, k5_attacked {w[2]:.4f}, m_attacked {w[4]:.4f}, r_attacked {w[6]:.4f}"),
        ("after N SW", f"z = {z1:.4f}, p = {sigmoid(z1):.4f}"),
        ("after the safe move", f"z = {z2:.4f}, p = {sigmoid(z2):.4f}"),
        ("difference", f"{z1 - z2:.4f} in the owner's logit"),
    ]


@example("7.8", CH, "The hidden clock in q = m / n")
def _():
    w = weights("2026-12-13-relative-distance-m-over-n/out/linear-NQ.txt")["neither"]
    wq, wm = w[5], w[3]  # bias k5_own k5_attacked m_own m_attacked q_own ...
    n_run = 65 - 1 - 50
    return [
        ("n in the running example", f"n = 65 - 1 - 50 = {n_run}"),
        ("weight", f"w(q_own) = {wq:.4f}"),
        ("at n = 60", f"{wq / 60:.4f}"),
        ("at n = 30", f"{wq / 30:.4f}"),
        ("at n = 14", f"{wq / n_run:.4f}"),
        ("weight of m_own", f"{wm:.4f}"),
        ("total at 60, 30, 14", f"{wm + wq / 60:.4f} at the start, {wm + wq / 30:.4f} at 30 and {wm + wq / n_run:.4f} at 14"),
    ]


@example("7.9", CH, "The calibration margin and the verdicts of the node matrix")
def _():
    r = report("2026-12-11-node-matrix-offline-comparison/report.json")
    c = r["calibration"]
    delta = c["diff"] / 3
    b, cc = r["primary"]["B128-A128"], r["primary"]["C128-A128"]
    return [
        ("gap", f"{c['diff']:.5f}"),
        ("margin", f"{c['diff']:.5f} / 3 = {delta:.5f}"),
        ("B", f"{b['diff']:+.5f}"),
        ("C", f"{cc['diff']:+.5f}"),
        ("B in gaps", f"{b['diff'] / c['diff']:.2f} linear-to-network gaps"),
        ("C in gaps", f"{cc['diff'] / c['diff']:.2f} gaps"),
    ]


@example("7.10", CH, "What the six features added, in gaps and rough Elo")
def _():
    r = report("2026-12-13-relative-distance-m-over-n/out/report.json")
    gap = r["calibration"]["diff"]
    an = r["primary"]["AN128-A128"]
    return [
        ("AN128 - A128", f"{-an['diff']:.5f}"),
        ("share of the gap", f"{-an['diff'] / gap:.2f} of the linear-to-network gap"),
        ("rough Elo", f"about {-an['diff'] / gap * 110:.0f} Elo"),
    ]


@example("7.11", CH, "The cost of a leaf, and the nodes a search loses")
def _():
    with open(os.path.join(RES, "2026-12-11-node-matrix-offline-comparison/matrixcost.txt"), encoding="utf-8") as f:
        lines = f.read().splitlines()

    def us(prefix):
        return float(next(s for s in lines if s.startswith(prefix)).split()[-4])

    today, fv = us("today: E34 MLP leaf"), us("today: featureVector")
    floods, access = us("dropped by B/C"), us("two goalAccess")
    b64, c128, inputs = us("B leaf: inputs + 303-64-1"), us("C leaf: inputs + 305-128-1"), us("C inputs")
    return [
        ("B64 ratio", f"{b64:.2f} / {today:.2f} = {b64 / today:.2f}"),
        ("C128 ratio", f"{c128:.2f} / {today:.2f} = {c128 / today:.2f}"),
        ("share of nodes", f"{100 * today / b64:.0f}% of the leaves in the same time"),
        ("network part", f"{today:.2f} - {fv:.2f} = {today - fv:.2f} us for the network"),
        ("rest of featureVector", f"{fv:.2f} - {floods:.2f} - {access:.2f} = {fv - floods - access:.2f} us"),
        ("inputs alone", f"{inputs:.2f} us against {today:.2f}"),
    ]


# ------------------------------------------------- solutions of the exercises
# Checked against solutions/07-representations.md (ids "N.k-sol", k the exercise).
SOL = "solutions/07-representations.md"


@example("7.4-sol", SOL, "Where the total effect of the distance to the own goal changes sign")
def _():
    w_q, w_m = 4.0881, -0.1231  # section 7.6.2, linear-NQ
    zero = w_q / -w_m

    def effect(n):
        return w_q / n + w_m

    return [
        ("zero at", f"$N_{{\\text{{free}}}} = 4.0881 / 0.1231 = {zero:.1f}$"),
        ("ply", f"about ply $60 - {round(zero)} = {60 - round(zero)}$"),
        ("at 60", f"$-{abs(effect(60)):.4f}$"),
        ("at 20", f"${effect(20):+.4f}$ at 20"),
        ("at 14", f"${effect(14):+.4f}$ at 14"),
    ]


@example("7.5-sol", SOL, "Mirror-invariant inputs of the node matrix")
def _():
    rows, cols = 11, 9
    pairs, middle = (cols - 1) // 2, 1
    return [
        ("inputs", f"$11 \\times (4 + 1) = {rows * (pairs + middle)}$ invariant inputs instead of {rows * cols}"),
        ("parameters", f"{rows * (pairs + middle) + 1} parameters instead of {rows * cols + 1}"),
    ]
