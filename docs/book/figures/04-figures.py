#!/usr/bin/env python3
"""Draw the figures of chapter 4 (supervised learning) from committed files.

    python3 docs/book/figures/04-figures.py

Needs numpy and matplotlib. Writes, next to this script:
04-sigmoid-and-losses.svg, 04-calibration-g3.svg, 04-loop-losses.svg.
The data are the committed model learn/runs/g3-sanity/models/it02.json, the
bot-game positions .ai/specs/research/2026-12-13-a-more/s02/bots.csv.gz and
the training log learn/runs/linear/log.csv.
"""

import csv
import gzip
import json
import os

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import numpy as np  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
BLUE, ORANGE, AQUA = "#2a78d6", "#eb6834", "#1baf7a"
INK, MUTED, GRID = "#0b0b0b", "#52514e", "#dddcd6"
STATES = ["neither", "own", "attacked", "both"]

plt.rcParams.update({
    "svg.fonttype": "none", "svg.hashsalt": "book-ch04", "font.size": 10,
    "axes.edgecolor": MUTED, "axes.labelcolor": INK, "xtick.color": MUTED, "ytick.color": MUTED,
    "axes.spines.top": False, "axes.spines.right": False, "axes.grid": True,
    "grid.color": GRID, "grid.linewidth": 0.6, "lines.linewidth": 2,
    "figure.facecolor": "#fcfcfb", "axes.facecolor": "#fcfcfb",
})


def save(fig, name):
    fig.tight_layout()
    fig.savefig(os.path.join(HERE, name), metadata={"Date": None})
    plt.close(fig)


def sigmoid_and_losses():
    fig, (a, b) = plt.subplots(1, 2, figsize=(8, 3.2))
    z = np.linspace(-6, 6, 241)
    a.plot(z, 1 / (1 + np.exp(-z)), color=BLUE)
    a.axhline(0.5, color=MUTED, lw=0.8, ls=":")
    a.axvline(0, color=MUTED, lw=0.8, ls=":")
    a.plot([-3.0661], [0.0445], "o", color=ORANGE, ms=8)
    a.annotate("running example, G3\nz = -3.0661, p = 0.0445", (-3.0661, 0.0445), (-5.8, 0.55), color=INK,
               arrowprops={"arrowstyle": "-", "color": MUTED})
    a.set_xlabel("logit z")
    a.set_ylabel("sigma(z)")
    a.set_title("(a) the sigmoid", loc="left", color=INK)
    p = np.linspace(0.005, 0.995, 199)
    b.plot(p, -np.log(p), color=BLUE, label="log-loss, y = 1: -ln p")
    b.plot(p, -np.log(1 - p), color=ORANGE, label="log-loss, y = 0: -ln(1 - p)")
    b.plot(p, (1 - p) ** 2, color=AQUA, ls="--", label="squared error, y = 1")
    b.set_ylim(0, 4)
    b.set_xlabel("predicted probability p")
    b.set_ylabel("loss")
    b.set_title("(b) the cost of a prediction", loc="left", color=INK)
    b.legend(frameon=False, fontsize=8)
    save(fig, "04-sigmoid-and-losses.svg")


def calibration():
    with open(os.path.join(ROOT, "learn/runs/g3-sanity/models/it02.json")) as f:
        m = json.load(f)
    with gzip.open(os.path.join(ROOT, ".ai/specs/research/2026-12-13-a-more/s02/bots.csv.gz"), "rt") as f:
        r = csv.reader(f)
        h = next(r)
        fi, si = h.index("progress"), h.index("seal")
        rows = [(int(x[si]), [float(v) for v in x[fi:fi + 15]], float(x[-1])) for x in r]
    z = np.array([m["sets"][STATES[s]]["bias"] + np.dot(m["sets"][STATES[s]]["weights"], x) for s, x, _ in rows])
    y = np.array([v for _, _, v in rows])
    p = 1 / (1 + np.exp(-z))
    b = np.minimum((p * 10).astype(int), 9)
    mp = [p[b == k].mean() for k in range(10)]
    my = [y[b == k].mean() for k in range(10)]
    n = [int((b == k).sum()) for k in range(10)]
    fig, ax = plt.subplots(figsize=(4.6, 4.2))
    ax.plot([0, 1], [0, 1], color=MUTED, lw=1, ls=":", label="perfect calibration")
    ax.plot(mp, my, "-o", color=BLUE, ms=8, label="G3 on 43 816 bot-game positions")
    for k in (0, 4, 5, 8, 9):
        ax.annotate(f"{n[k]}", (mp[k], my[k]), (6, -12), textcoords="offset points", color=MUTED, fontsize=8)
    ax.set_xlabel("mean predicted probability in the bin")
    ax.set_ylabel("share of those positions won")
    ax.set_xlim(0, 1)
    ax.set_ylim(0, 1)
    ax.legend(frameon=False, fontsize=8, loc="upper left")
    save(fig, "04-calibration-g3.svg")


def loop_losses():
    with open(os.path.join(ROOT, "learn/runs/linear/log.csv")) as f:
        rows = list(csv.DictReader(f))
    it = [int(r["iteration"]) for r in rows]
    tr = [float(r["train_log_loss"]) for r in rows]
    ho = [float(r["held_log_loss"]) for r in rows]
    fig, ax = plt.subplots(figsize=(7, 3.2))
    ax.plot(it, tr, "-o", color=BLUE, ms=5, label="training log-loss")
    ax.plot(it, ho, "-s", color=ORANGE, ms=5, label="held-out log-loss")
    for x in (11.5, 18.5):
        ax.axvline(x, color=MUTED, lw=0.8, ls=":")
    ax.text(5.5, 0.658, "10 000 nodes", ha="center", color=MUTED, fontsize=8)
    ax.text(15, 0.658, "50 000 nodes", ha="center", color=MUTED, fontsize=8)
    ax.text(21.75, 0.658, "4 random moves", ha="center", color=MUTED, fontsize=8)
    ax.set_xlabel("iteration of the linear loop")
    ax.set_ylabel("mean log-loss")
    ax.set_ylim(0.615, 0.672)
    ax.legend(frameon=False, fontsize=8, loc="upper center", ncol=2)
    save(fig, "04-loop-losses.svg")


if __name__ == "__main__":
    sigmoid_and_losses()
    calibration()
    loop_losses()
