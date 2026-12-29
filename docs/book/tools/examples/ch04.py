"""Worked examples of chapter 4 (supervised learning).

The feature vectors of the running example's positions, and the logits of
every move start of its game, were computed with the library at the book pin
(GHCi over `PaperSoccer.Features.featureVector` and
`PaperSoccer.Learned.modelLogit`; the commands are in the chapter's "Run it
yourself" box of section 4.2.3). The weights are read from the committed model
files. The data-set examples (4.12, 4.13) read the committed file
`.ai/specs/research/2026-12-13-a-more/s02/bots.csv.gz` with the standard
library only.
"""

import csv
import gzip
import json
import math
import os

from worked import example, log_loss, sigmoid

CH = "04-supervised-learning.md"

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))))
G3_FILE = os.path.join(ROOT, "learn", "runs", "g3-sanity", "models", "it02.json")
IT24_FILE = os.path.join(ROOT, "learn", "runs", "linear", "models", "it24.json")
IT00_FILE = os.path.join(ROOT, "learn", "runs", "linear", "models", "it00.json")
BOTS = os.path.join(ROOT, ".ai", "specs", "research", "2026-12-13-a-more", "s02", "bots.csv.gz")

STATES = ["neither", "own", "attacked", "both"]
NAMES = ["progress", "centre", "mobility", "reply_best", "reply_average", "few_replies",
         "all_own_half", "own_goal_density", "their_goal_density", "k_own", "k_attacked",
         "d_own", "d_attacked", "space", "space_parity"]

# featureVector at the pin (GHCi):
# the running example (148 passes), the bot to move: (SealAttacked, ...)
X_148 = [0, -2, 7, 5, 9, 0, 0, 7, 15, 3, 0, 6, 0, 156, 0]
# after the bot's N SW (150 passes), the owner to move: (SealOwn, ...)
X_150 = [0, -3, 7, 10, 31, 0, 0, 15, 7, 0, 3, 0, 6, 154, 0]
# after the safe move SE S S E NE E NW, the owner to move: (SealOwn, ...)
X_SAFE = [2, -1, 7, 7, 24, 0, 0, 15, 7, 0, 3, 0, 6, 149, 1]

# modelLogit of G3 at every move start of the running example's game, from
# GHCi at the pin: (passes before the move, side to move, logit). The owner
# (second player) won, so y = 1 for "Second" and 0 for "First".
GAME_G3 = [
    (0, "First", 0.07921872072000019), (1, "Second", -0.04580302877999992),
    (2, "First", 0.14544981677200025), (3, "Second", -0.1546234984419999),
    (4, "First", 0.2646600824380002), (5, "Second", -0.179170324574),
    (7, "First", 0.10427509344600033), (10, "Second", -0.1445701043839998),
    (12, "First", -0.022951975691999582), (14, "Second", 0.051288905992000255),
    (20, "First", -0.37978148163599973), (24, "Second", 0.07576759655000015),
    (25, "First", -0.32617543310799985), (28, "Second", 0.09877175481200001),
    (29, "First", -0.22872116735999987), (32, "Second", 0.23498011627200013),
    (40, "First", -0.32179755738200005), (47, "Second", 0.1601112158380001),
    (49, "First", 0.047904206050000175), (54, "Second", 0.1244882325720002),
    (60, "First", -0.9149563529619997), (61, "Second", 1.0327033320320003),
    (62, "First", -0.73392025365), (69, "Second", 1.1121633996660003),
    (72, "First", -3.32223997881), (83, "Second", 2.3899844060705),
    (85, "First", -2.703219147314), (86, "Second", 2.93300267789),
    (88, "First", -2.916952805582), (89, "Second", 2.7722849200595),
    (90, "First", -2.882829355904), (92, "Second", 2.841839438059),
    (95, "First", -2.7551722808740005), (97, "Second", 2.5612913065115),
    (99, "First", -3.0501908193380003), (100, "Second", 3.089673390771),
    (101, "First", -3.2605829792299996), (103, "Second", 2.7866015919105),
    (105, "First", -3.349623123894), (107, "Second", 2.5926274812865),
    (108, "First", -3.168960091402), (109, "Second", 2.8079282215994996),
    (110, "First", -2.367500483314), (120, "Second", 3.1865506941010002),
    (121, "First", -3.00905053105), (122, "Second", 3.474857070564),
    (123, "First", -2.810902711672), (130, "Second", 3.370289192286),
    (134, "First", -3.203372550078001), (145, "Second", 3.2186475321165),
    (148, "First", -3.066073187704), (150, "Second", 3.1732658372389997),
]


def model(path):
    with open(path) as f:
        return json.load(f)


def logit(m, state, x):
    s = m["sets"][state]
    return s["bias"] + sum(w * v for w, v in zip(s["weights"], x))


def auc(scores, labels):
    """The probability that a random positive outscores a random negative, ties counting half
    (the Mann-Whitney statistic divided by the number of pairs)."""
    pairs = sorted(zip(scores, labels))
    n1 = sum(1 for _, y in pairs if y == 1)
    n0 = len(pairs) - n1
    wins, negatives_below, i = 0.0, 0, 0
    while i < len(pairs):
        j = i
        while j < len(pairs) and pairs[j][0] == pairs[i][0]:
            j += 1
        pos = sum(1 for _, y in pairs[i:j] if y == 1)
        neg = (j - i) - pos
        wins += pos * negatives_below + 0.5 * pos * neg
        negatives_below += neg
        i = j
    return wins / (n1 * n0)


_BOTS = None


def bots():
    """(seal state, features, result) of every row of the committed bot-game file."""
    global _BOTS
    if _BOTS is None:
        with gzip.open(BOTS, "rt", newline="") as f:
            r = csv.reader(f)
            h = next(r)
            fi, si, ri = h.index("progress"), h.index("seal"), h.index("result")
            gi = [h.index("a"), h.index("b"), h.index("seed")]
            _BOTS = [(int(row[si]), [int(v) for v in row[fi:fi + 15]], float(row[ri]),
                      tuple(row[k] for k in gi)) for row in r]
    return _BOTS


@example("4.1", CH, "From chapter 2's score to a logit and a probability")
def _():
    k = 6000
    z = -475 * math.log(10) / k
    return [
        ("factor", f"ln 10 / 6000 = {math.log(10) / k:.6f}"),
        ("logit of the score -475", f"z = {z:.5f}"),
        ("probability", f"sigma(z) = {sigmoid(z):.4f}"),
        ("sigma(0)", f"{sigmoid(0):.1f}"),
    ]


@example("4.2", CH, "The running example's logit under G3, term by term")
def _():
    m = model(G3_FILE)
    s = m["sets"]["attacked"]
    out = [("bias of the attacked set", f"{s['bias']:.4f}")]
    total = s["bias"]
    for name, w, x in zip(NAMES, s["weights"], X_148):
        if w != 0 and x != 0:
            out.append((name, f"{w:.4f} x {x} = {w * x:.4f}"))
        total += w * x
    z = logit(m, "attacked", X_148)
    assert abs(total - z) < 1e-12
    out += [
        ("logit", f"z = {z:.4f}"),
        ("win probability of the bot", f"p = {sigmoid(z):.4f}"),
        ("leaf score", f"{round(1000 * z)}"),
        ("odds", f"p / (1 - p) = {sigmoid(z) / (1 - sigmoid(z)):.4f}"),
    ]
    return out


@example("4.3", CH, "The running example under the linear loop's champion (it24)")
def _():
    m = model(IT24_FILE)
    z = logit(m, "attacked", X_148)
    z150 = logit(m, "own", X_150)
    g3 = model(G3_FILE)
    return [
        ("it24 logit", f"z = {z:.4f}"),
        ("it24 probability", f"p = {sigmoid(z):.4f}"),
        ("after N SW, G3, owner to move", f"z = {logit(g3, 'own', X_150):.4f}, p = {sigmoid(logit(g3, 'own', X_150)):.4f}"),
        ("after N SW, it24, owner to move", f"z = {z150:.4f}, p = {sigmoid(z150):.4f}"),
        ("after the safe move, G3, owner to move", f"z = {logit(g3, 'own', X_SAFE):.4f}, p = {sigmoid(logit(g3, 'own', X_SAFE)):.4f}"),
    ]


@example("4.4", CH, "The log-loss of one position")
def _():
    p = sigmoid(logit(model(G3_FILE), "attacked", X_148))
    return [
        ("the bot lost (y = 0)", f"-ln(1 - {p:.4f}) = {log_loss(p, 0):.4f}"),
        ("had the bot won (y = 1)", f"-ln({p:.4f}) = {log_loss(p, 1):.4f}"),
        ("a coin, p = 0.5", f"ln 2 = {math.log(2):.4f}"),
        ("squared error if lost", f"{p ** 2:.4f}"),
        ("squared error had it won", f"{(1 - p) ** 2:.4f}"),
    ]


@example("4.5", CH, "What an average log-loss means")
def _():
    out = []
    for name, ll in (("G3 held out", 0.639), ("coin", math.log(2))):
        out.append((name, f"exp(-{ll:.4f}) = {math.exp(-ll):.4f}"))
    return out


@example("4.6", CH, "One step of gradient descent by hand")
def _():
    xs, ys = [5, 10], [0, 1]  # reply_best of the two positions; the results
    w, b, eta = 0.0, 0.0, 0.1
    ps = [sigmoid(b + w * x) for x in xs]
    loss0 = sum(log_loss(p, y) for p, y in zip(ps, ys)) / 2
    gb = sum(p - y for p, y in zip(ps, ys)) / 2
    gw = sum((p - y) * x for p, y, x in zip(ps, ys, xs)) / 2
    w1, b1 = w - eta * gw, b - eta * gb
    ps1 = [sigmoid(b1 + w1 * x) for x in xs]
    loss1 = sum(log_loss(p, y) for p, y in zip(ps1, ys)) / 2
    # a second step
    gb2 = sum(p - y for p, y in zip(ps1, ys)) / 2
    gw2 = sum((p - y) * x for p, y, x in zip(ps1, ys, xs)) / 2
    return [
        ("loss at zero", f"{loss0:.4f}"),
        ("gradient", f"dL/db = {gb:.3f}, dL/dw = {gw:.3f}"),
        ("new weights", f"b = {b1:.3f}, w = {w1:.3f}"),
        ("new logits", f"{b1 + w1 * xs[0]:.3f} and {b1 + w1 * xs[1]:.3f}"),
        ("new probabilities", f"{ps1[0]:.4f} and {ps1[1]:.4f}"),
        ("new loss", f"{loss1:.4f}"),
        ("second gradient", f"dL/db = {gb2:.4f}, dL/dw = {gw2:.4f}"),
    ]


@example("4.7", CH, "The learning rate: the largest stable step on a quadratic")
def _():
    # L(w) = (c / 2) w^2, step w <- w - eta c w = (1 - eta c) w
    c = 4.0
    out = []
    for eta in (0.1, 0.25, 0.45, 0.55):
        f = 1 - eta * c
        out.append((f"eta = {eta}", f"eta = {eta}"))
        out.append((f"factor at eta = {eta}", f"factor {f:.1f}"))
        if eta in (0.1, 0.55):
            out.append((f"after 3 steps at eta = {eta}", f"w = {f ** 3:.3f}"))
    return out


@example("4.8", CH, "Curvature at zero and the largest stable step, raw and standardised features")
def _():
    rows = bots()
    n = len(rows)
    out = [("rows", f"{n}")]
    for name in ("space", "space_parity", "k_own"):
        j = NAMES.index(name)
        vals = [x[j] for _, x, _, _ in rows]
        m2 = sum(v * v for v in vals) / n
        mean = sum(vals) / n
        sd = math.sqrt(sum((v - mean) ** 2 for v in vals) / n)
        c = 0.25 * m2
        out.append((f"{name}: mean, sd", f"{mean:.2f}, {sd:.2f}"))
        out.append((f"{name}: curvature 0.25 E[x^2]", f"{c:.4g}"))
        out.append((f"{name}: eta below", f"{2 / c:.4g}"))
    j = NAMES.index("space")
    vals = [x[j] for _, x, _, _ in rows]
    mean = sum(vals) / n
    sd = math.sqrt(sum((v - mean) ** 2 for v in vals) / n)
    out.append(("the running example's space, standardised", f"(156 - {mean:.2f}) / {sd:.2f} = {(156 - mean) / sd:.2f}"))
    return out


@example("4.9", CH, "Which games are held out: the seed hash of train.py")
def _():
    mask = (1 << 64) - 1

    def held(seed):
        h = (seed * 0x9E3779B97F4A7C15) & mask
        h ^= h >> 32
        h = (h * 0xBF58476D1CE4E5B9) & mask
        h ^= h >> 29
        return h % 10 == 0

    first = [s for s in range(100000, 100030) if held(s)]
    block = sum(held(s) for s in range(100000, 105000))
    return [
        ("held-out seeds among 100000-100029", ", ".join(str(s) for s in first)),
        ("held out of 100000-104999", f"{block} of 5000"),
    ]


@example("4.10", CH, "The L2 penalty per row in each seal state (G3's window)")
def _():
    rows = {"neither": 597721, "own": 20868, "attacked": 21641, "both": 1778}
    out = []
    for s, r in rows.items():
        out.append((s, f"10 / {r} = {10 / r:.2e}"))
    out.append(("ratio both : neither", f"{rows['neither'] / rows['both']:.0f}"))
    return out


@example("4.11", CH, "Two fits disagree on the parity weight with both goals sealed")
def _():
    g3 = model(G3_FILE)["sets"]["both"]["weights"][14]
    it24 = model(IT24_FILE)["sets"]["both"]["weights"][14]
    return [
        ("G3", f"{g3:.4f}, odds times exp({g3:.4f}) = {math.exp(g3):.2f}"),
        ("it24", f"{it24:.4f}, odds times exp({it24:.4f}) = {math.exp(it24):.2f}"),
    ]


@example("4.12", CH, "AUC and log-loss on the running example's game")
def _():
    four = [(0, 0.07921872072000019), (1, -0.04580302877999992), (0, -3.066073187704), (1, 3.1732658372389997)]
    a4 = auc([z for _, z in four], [y for y, _ in four])
    ys = [1 if side == "Second" else 0 for _, side, _ in GAME_G3]
    zs = [z for _, _, z in GAME_G3]
    ll = sum(log_loss(sigmoid(z), y) for z, y in zip(zs, ys)) / len(ys)
    first20 = sum(log_loss(sigmoid(z), y) for z, y in zip(zs[:24], ys[:24])) / 24
    last = sum(log_loss(sigmoid(z), y) for z, y in zip(zs[24:], ys[24:])) / (len(ys) - 24)
    return [
        ("four positions", f"AUC = {a4:.2f}"),
        ("move starts", f"{len(ys)}"),
        ("AUC over the game", f"{auc(zs, ys):.4f}"),
        ("log-loss over the game", f"{ll:.4f}"),
        ("log-loss, the 24 moves before the seal", f"{first20:.4f}"),
        ("log-loss, the 28 moves after", f"{last:.4f}"),
    ]


@example("4.13", CH, "The linear models on the committed positions of bot games")
def _():
    rows = bots()
    out = [("positions", f"{len(rows)}"),
           ("games", f"{len(set(g for _, _, _, g in rows))}"),
           ("share won by the side to move", f"{sum(y for _, _, y, _ in rows) / len(rows):.4f}")]
    for name, path in (("G3", G3_FILE), ("it24", IT24_FILE), ("it00", IT00_FILE)):
        m = model(path)
        zs = [logit(m, STATES[s], x) for s, x, _, _ in rows]
        ys = [y for _, _, y, _ in rows]
        ll = sum(math.log1p(math.exp(-abs(z))) + max(z, 0) - y * z for z, y in zip(zs, ys)) / len(ys)
        out.append((f"{name} log-loss", f"{ll:.4f}"))
        out.append((f"{name} AUC", f"{auc(zs, ys):.4f}"))
    # G3's calibration table, ten bins of width 0.1
    m = model(G3_FILE)
    bins = [[0, 0.0, 0.0] for _ in range(10)]
    for s, x, y, _ in rows:
        p = sigmoid(logit(m, STATES[s], x))
        b = min(int(p * 10), 9)
        bins[b][0] += 1
        bins[b][1] += p
        bins[b][2] += y
    for b, (n, sp, sy) in enumerate(bins):
        out.append((f"G3 bin {b / 10:.1f}-{(b + 1) / 10:.1f}", f"| {b / 10:.1f}–{(b + 1) / 10:.1f} | {n} | {sp / n:.3f} | {sy / n:.3f} |"))
    return out


@example("4.14", CH, "One weight set per seal state")
def _():
    g3 = model(G3_FILE)["sets"]
    out = [("parameters", f"4 x (15 + 1) = {4 * 16}")]
    for s in STATES:
        out.append((f"G3 bias, {s}", f"{g3[s]['bias']:.3f}"))
    return out
