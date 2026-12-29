"""Worked examples of chapter 5 (neural networks)."""

import json
import math
import os

from worked import example, sigmoid, log_loss

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", ".."))
MODEL = os.path.join(ROOT, "learn/runs/mlp-a/models/it08.json")
CH = "05-neural-networks.md"

# The running example (chapter 0, section 0.5): the seal state and the 15
# features of the position after 148 passes, from the GHCi session of
# section 5.3 (PaperSoccer.Features.featureVector at the book pin).
SEAL = 2  # "attacked": the goal the side to move attacks is sealed
STATES = ["neither", "own", "attacked", "both"]
X = [0, -2, 7, 5, 9, 0, 0, 7, 15, 3, 0, 6, 0, 156, 0]
NAMES = [
    "progress", "centre", "mobility", "reply_best", "reply_average", "few_replies", "all_own_half",
    "own_goal_density", "their_goal_density", "k_own", "k_attacked", "d_own", "d_attacked", "space", "space_parity",
]  # fmt: skip


def relu(u):
    return u if u > 0 else 0.0


def fx(v, d=4):
    """v with d decimals, a negative zero printed as 0."""
    return f"{v + 0.0:.{d}f}".replace(f"-{0:.{d}f}", f"{0:.{d}f}")


def load():
    with open(MODEL, encoding="utf-8") as f:
        return json.load(f)


def forward(m, seal, x):
    """The forward pass of a format 2 model with one hidden layer, in plain
    Python: (linear part, pre-activations, hidden activations, net output)."""
    s = m["sets"][STATES[seal]]
    lin = s["bias"] + sum(w * v for w, v in zip(s["weights"], x))
    a = list(x) + [1.0 if k == seal else 0.0 for k in range(4)]
    (l1, l2) = m["layers"]
    u = [b + sum(w * v for w, v in zip(row, a)) for row, b in zip(l1["weights"], l1["bias"])]
    h = [relu(v) for v in u]
    net = l2["bias"][0] + sum(w * v for w, v in zip(l2["weights"][0], h))
    return lin, u, h, net


@example("5.1", CH, "Two ReLU units compute XOR")
def _():
    out = []
    for x1, x2 in ((0, 0), (0, 1), (1, 0), (1, 1)):
        h1 = relu(x1 + x2)
        h2 = relu(x1 + x2 - 1)
        out.append((f"x = ({x1}, {x2}): h", f"({h1:g}, {h2:g})"))
        out.append((f"x = ({x1}, {x2}): output", f"{h1 - 2 * h2:g}"))
    return out


@example("5.2", CH, "Parameters and multiply-adds of the 19 -> 64 -> 1 network")
def _():
    n_in, n_hid, feats, states = 19, 64, 15, 4
    first = n_in * n_hid + n_hid
    second = n_hid + 1
    net = first + second
    linear = states * (feats + 1)
    return [
        ("first layer", f"{first}"),
        ("output layer", f"{second}"),
        ("network", f"{net}"),
        ("linear sets", f"{linear}"),
        ("whole model", f"{net + linear}"),
        ("multiplications, plain", f"{n_in * n_hid + n_hid}"),
        ("multiplications, one-hot shortcut", f"{feats * n_hid + n_hid}"),
    ]


@example("5.3", CH, "The released network on the running example")
def _():
    m = load()
    lin, u, h, net = forward(m, SEAL, X)
    z = lin + net
    active = sum(1 for v in u if v > 0)
    contrib = sorted((m["layers"][1]["weights"][0][j] * h[j], j) for j in range(len(h)) if h[j] > 0)
    neg = sum(c for c, _ in contrib if c < 0)
    pos = sum(c for c, _ in contrib if c > 0)
    leaf = round(1000 * z)
    return [
        ("linear part", f"{lin:.4f}"),
        ("linear part alone, probability", f"{sigmoid(lin):.4f}"),
        ("active hidden units", f"{active} of {len(u)}"),
        ("largest hidden activation", f"{max(h):.4f}"),
        ("positive contributions", f"{pos:.4f}"),
        ("negative contributions", f"{neg:.4f}"),
        ("output bias", f"{m['layers'][1]['bias'][0]:.4f}"),
        ("network output", f"{net:.4f}"),
        ("logit", f"{z:.4f}"),
        ("probability that the side to move wins", f"{sigmoid(z):.4f}"),
        ("leaf score", f"{leaf}"),
        ("most negative unit", f"unit {contrib[0][1]}"),
        ("its contribution", f"{contrib[0][0]:.4f}"),
        ("most positive unit", f"unit {contrib[-1][1]}"),
        ("its contribution", f"{contrib[-1][0]:.4f}"),
    ]


@example("5.4", CH, "Hidden unit 44 on the running example, by hand")
def _():
    m = load()
    j = 44
    row, b = m["layers"][0]["weights"][j], m["layers"][0]["bias"][j]
    terms = [(NAMES[k], X[k], row[k], row[k] * X[k]) for k in range(15) if X[k] != 0]
    feats = sum(t[3] for t in terms)
    seal_w = row[15 + SEAL]
    u = b + feats + seal_w
    w2 = m["layers"][1]["weights"][0][j]
    out = [("bias", f"{b:.4f}")]
    out += [(f"{n}: weight", f"{w:.4g}") for n, x, w, p in terms]
    out += [(f"{n}: {x} x weight", fx(p)) for n, x, w, p in terms]
    out += [
        ("sum of the feature products", f"{feats:.4f}"),
        ("seal weight (attacked)", f"{seal_w:.4f}"),
        ("pre-activation u", f"{u:.4f}"),
        ("after ReLU", f"{relu(u):.4f}"),
        ("output weight", f"{w2:.4f}"),
        ("contribution to the output", f"{w2 * relu(u):.4f}"),
    ]
    return out


def tiny(params, x, y):
    """The tiny network of section 5.4: 2 inputs, 2 ReLU units, 1 logit,
    sigmoid and log-loss. Returns every intermediate value."""
    (w11, w12, w21, w22, b1, b2, v1, v2, c) = params
    u1 = w11 * x[0] + w12 * x[1] + b1
    u2 = w21 * x[0] + w22 * x[1] + b2
    h1, h2 = relu(u1), relu(u2)
    z = v1 * h1 + v2 * h2 + c
    p = sigmoid(z)
    return dict(u1=u1, u2=u2, h1=h1, h2=h2, z=z, p=p, L=log_loss(p, y))


TINY = (0.5, 0.25, -1.0, 0.25, 0.0, 0.0, 0.5, 0.5, 0.0)  # w11 w12 w21 w22 b1 b2 v1 v2 c
TINY_X, TINY_Y, TINY_ETA = (1.0, 2.0), 1, 0.5


def tiny_grads(params, x, y):
    f = tiny(params, x, y)
    (w11, w12, w21, w22, b1, b2, v1, v2, c) = params
    dz = f["p"] - y
    dv1, dv2, dc = dz * f["h1"], dz * f["h2"], dz
    dh1, dh2 = dz * v1, dz * v2
    du1 = dh1 * (1.0 if f["u1"] > 0 else 0.0)
    du2 = dh2 * (1.0 if f["u2"] > 0 else 0.0)
    g = (du1 * x[0], du1 * x[1], du2 * x[0], du2 * x[1], du1, du2, dv1, dv2, dc)
    return f, dict(dz=dz, dh1=dh1, dh2=dh2, du1=du1, du2=du2), g


@example("5.5", CH, "One step of backpropagation on a tiny network")
def _():
    f, d, g = tiny_grads(TINY, TINY_X, TINY_Y)
    new = tuple(t - TINY_ETA * gt for t, gt in zip(TINY, g))
    f2 = tiny(new, TINY_X, TINY_Y)
    # a finite-difference check of dL/dw12
    eps = 1e-6
    up = list(TINY)
    up[1] += eps
    dn = list(TINY)
    dn[1] -= eps
    fd = (tiny(up, TINY_X, TINY_Y)["L"] - tiny(dn, TINY_X, TINY_Y)["L"]) / (2 * eps)
    names = ["w11", "w12", "w21", "w22", "b1", "b2", "v1", "v2", "c"]
    return [(k, fx(f[k])) for k in ("u1", "u2", "h1", "h2", "z", "p", "L")] + [
        (f"dL/{k[1:]}", fx(d[k])) for k in ("dz", "dh1", "dh2", "du1", "du2")
    ] + [(f"dL/d{n}", fx(gt)) for n, gt in zip(names, g)] + [
        ("finite difference for w12", fx(fd)),
    ] + [(f"{n} after one step", fx(v)) for n, v in zip(names, new)] + [
        ("z after the step", fx(f2["z"])),
        ("p after the step", fx(f2["p"])),
        ("loss after the step", fx(f2["L"])),
    ]


@example("5.6", CH, "The first steps of Adam")
def _():
    lr, b1, b2, eps = 1e-3, 0.9, 0.999, 1e-8
    g1 = -0.3775
    out = []
    m = v = 0.0
    for t, g in ((1, g1), (2, g1 / 10)):
        m = b1 * m + (1 - b1) * g
        v = b2 * v + (1 - b2) * g * g
        mh = m / (1 - b1**t)
        vh = v / (1 - b2**t)
        step = -lr * mh / (math.sqrt(vh) + eps)
        out += [
            (f"step {t}: gradient", f"{g:g}"),
            (f"step {t}: m", f"{m:.6f}"),
            (f"step {t}: v", f"{v:.8f}"),
            (f"step {t}: m-hat", f"{mh:.4f}"),
            (f"step {t}: v-hat", f"{vh:.6f}"),
            (f"step {t}: change", f"{step:+.6f}"),
        ]
    out.append(("plain gradient descent, same rate: change", f"{-lr * g1:+.6f}"))
    return out


@example("5.7", CH, "Batches per epoch of the released network's fit (approximate)")
def _():
    rows, batch = 557749, 1024
    fitted = 0.9 * rows  # about 10% of the games are held out
    return [
        ("fitted rows, about", f"{fitted:,.0f}".replace(",", " ")),
        ("batches per epoch, about", f"{math.ceil(fitted / batch)}"),
        ("steps in 30 epochs, about", f"{30 * math.ceil(fitted / batch):,}".replace(",", " ")),
    ]


@example("5.8", CH, "The default initialisation of a layer with 19 inputs")
def _():
    n = 19
    bound = 1 / math.sqrt(n)
    var = bound**2 / 3
    return [
        ("bound 1/sqrt(19)", f"{bound:.4f}"),
        ("variance of one weight", f"{var:.4f}"),
        ("variance of a unit's sum over 19 unit-variance inputs", f"{n * var:.4f}"),
    ]


@example("5.9", CH, "Folding the standardisation into a weight and a bias")
def _():
    w_std, mu, sd, bias = 0.5, 4.0, 2.0, 0.1
    w_raw = w_std / sd
    b_raw = bias - w_std * mu / sd
    x = 7.0
    return [
        ("raw weight", f"{w_raw:g}"),
        ("raw bias", f"{b_raw:g}"),
        ("standardised path at x = 7", f"{bias + w_std * (x - mu) / sd:g}"),
        ("raw path at x = 7", f"{b_raw + w_raw * x:g}"),
    ]


@example("5.10", CH, "Held-out log-loss against a coin flip")
def _():
    coin = math.log(2)
    held = 0.6325119591  # it08.json, training.log_loss
    return [
        ("ln 2", f"{coin:.4f}"),
        ("the released network's held-out log-loss", f"{held:.4f}"),
        ("reduction", f"{100 * (coin - held) / coin:.1f}%"),
    ]


@example("5.11", CH, "The leaf cost of the network")
def _():
    call_mlp, call_lin = 17.5, 13.7
    node_mlp, node_g3 = 13.26, 11.72
    return [
        ("per call, network against linear", f"{call_mlp / call_lin:.2f}"),
        ("per call, the network's own cost", f"{call_mlp - call_lin:.1f}"),
        ("per node, against its twin without the network", f"{node_mlp / node_g3:.2f}"),
        ("nodes per second at 13.26 us per node", f"{1e6 / node_mlp:,.0f}".replace(",", " ")),
    ]


@example("5.12", CH, "Floating-point addition is not associative")
def _():
    a = (0.1 + 0.2) + 0.3
    b = 0.1 + (0.2 + 0.3)
    c = (1e16 + 1.0) - 1e16
    d = 1e16 - 1e16 + 1.0
    return [
        ("(0.1 + 0.2) + 0.3", repr(a)),
        ("0.1 + (0.2 + 0.3)", repr(b)),
        ("(1e16 + 1) - 1e16", repr(c)),
        ("(1e16 - 1e16) + 1", repr(d)),
    ]
