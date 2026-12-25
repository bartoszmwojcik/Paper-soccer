#!/usr/bin/env python3
"""Draw the figures of chapter 7 (representations and features) from committed files.

    python3 docs/book/figures/07-figures.py

Needs numpy and matplotlib. Writes, next to this script:
07-node-matrix.svg, 07-same-matrix.svg, 07-validation-curves.svg, 07-leaf-cost.svg.

- The node matrix of the running example is computed from the committed game
  .ai/specs/research/games/2026-11-28-owner-vs-mcts-trap.json (first 148
  passes): the empty-board value of each point (8 inside, 3 on a side, 1 in a
  corner, 6 on a goal post, 8 in the middle of a goal line) minus the drawn
  segments that end there. The engine's Bitboard.nodeMatrix gives the same 99
  numbers (chapter 7, Exercise 7.12).
- The validation curves are .ai/specs/research/2026-12-11-node-matrix-offline-comparison/validation-curves.csv.
- The leaf costs are .ai/specs/research/2026-12-11-node-matrix-offline-comparison/matrixcost.txt.
"""

import csv
import json
import os

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
BLUE, ORANGE, AQUA = "#2a78d6", "#eb6834", "#1baf7a"
INK, MUTED, GRID = "#0b0b0b", "#52514e", "#dddcd6"
GAME = os.path.join(ROOT, ".ai/specs/research/games/2026-11-28-owner-vs-mcts-trap.json")
NOTE = os.path.join(ROOT, ".ai/specs/research/2026-12-11-node-matrix-offline-comparison")
WIDTH, LENGTH = 8, 10

plt.rcParams.update({
    "svg.fonttype": "none", "svg.hashsalt": "book-ch07", "font.size": 10,
    "axes.edgecolor": MUTED, "axes.labelcolor": INK, "xtick.color": MUTED, "ytick.color": MUTED,
    "axes.spines.top": False, "axes.spines.right": False, "axes.grid": True,
    "grid.color": GRID, "grid.linewidth": 0.6, "lines.linewidth": 2,
    "figure.facecolor": "#fcfcfb", "axes.facecolor": "#fcfcfb",
})


def save(fig, name):
    fig.tight_layout()
    fig.savefig(os.path.join(HERE, name), metadata={"Date": None})
    plt.close(fig)


def empty_value(x, y):
    side_x = x in (0, WIDTH)
    side_y = y in (0, LENGTH)
    if side_x and side_y:
        return 1
    if side_y and x == WIDTH // 2:
        return 8  # middle of a goal line
    if side_y and x in (WIDTH // 2 - 1, WIDTH // 2 + 1):
        return 6  # goal post
    if side_x or side_y:
        return 3
    return 8


def node_matrix(passes):
    m = {(x, y): empty_value(x, y) for y in range(LENGTH + 1) for x in range(WIDTH + 1)}
    for p in passes:
        for end in (p["from"], p["to"]):
            key = (end["x"], end["y"])
            if key in m:
                m[key] -= 1
    return m


def figure_node_matrix():
    with open(GAME, encoding="utf-8") as f:
        passes = json.load(f)["passes"][:148]
    m = node_matrix(passes)
    fig, ax = plt.subplots(figsize=(5.2, 6.2))
    ax.grid(False)
    for p in passes:
        a, b = p["from"], p["to"]
        if (b["x"], b["y"]) in m:
            ax.plot([a["x"], b["x"]], [a["y"], b["y"]], color=GRID, linewidth=1.2, zorder=1)
    ax.plot([0, WIDTH, WIDTH, 0, 0], [0, 0, LENGTH, LENGTH, 0], color=MUTED, linewidth=1.5, zorder=1)
    for (x, y), v in m.items():
        ball = (x, y) == (2, 5)
        colour = ORANGE if v < 8 else BLUE
        ax.scatter([x], [y], s=330, color="#fcfcfb", edgecolor=INK if ball else colour,
                   linewidth=2.4 if ball else 1.2, zorder=2)
        ax.text(x, y, str(v), ha="center", va="center", fontsize=9, color=INK, zorder=3,
                fontweight="bold" if ball else "normal")
    ax.set_xlim(-0.7, WIDTH + 0.7)
    ax.set_ylim(LENGTH + 0.7, -0.7)
    ax.set_xticks(range(WIDTH + 1))
    ax.set_yticks(range(LENGTH + 1))
    ax.set_xlabel("x")
    ax.set_ylabel("y")
    ax.set_aspect("equal")
    ax.set_title("Node matrix after 148 passes (orange ring: bounces, value < 8)", fontsize=9, color=INK)
    save(fig, "07-node-matrix.svg")
    return m


def figure_same_matrix():
    drawings = [("two sides", [((0, 0), (1, 0)), ((0, 1), (1, 1))]),
                ("the other two sides", [((0, 0), (0, 1)), ((1, 0), (1, 1))]),
                ("the two diagonals", [((0, 0), (1, 1)), ((1, 0), (0, 1))])]
    fig, axes = plt.subplots(1, 3, figsize=(7.2, 2.6))
    for ax, (title, segs) in zip(axes, drawings):
        ax.grid(False)
        ax.axis("off")
        for a, b in segs:
            ax.plot([a[0], b[0]], [a[1], b[1]], color=BLUE, linewidth=2.5, zorder=1)
        for x, y in ((0, 0), (1, 0), (0, 1), (1, 1)):
            ax.scatter([x], [y], s=380, color="#fcfcfb", edgecolor=ORANGE, linewidth=1.2, zorder=2)
            ax.text(x, y, "7", ha="center", va="center", fontsize=9, color=INK, zorder=3)
        ax.set_xlim(-0.4, 1.4)
        ax.set_ylim(1.4, -0.4)
        ax.set_aspect("equal")
        ax.set_title(title, fontsize=9, color=INK)
    save(fig, "07-same-matrix.svg")


def figure_validation_curves():
    with open(os.path.join(NOTE, "validation-curves.csv"), encoding="utf-8") as f:
        rows = list(csv.DictReader(f))
    epochs = [int(r["epoch"]) for r in rows if int(r["epoch"]) >= 1]
    fig, ax = plt.subplots(figsize=(6.4, 3.6))
    for key, colour, label in (("A128", BLUE, "A: 15 features"),
                               ("B128", ORANGE, "B: node matrix + k"),
                               ("C128", AQUA, "C: node matrix + k + d")):
        ys = [float(r[key]) for r in rows if int(r["epoch"]) >= 1]
        ax.plot(epochs, ys, color=colour, label=label)
    ax.set_xlim(0, 31)
    ax.set_xlabel("epoch")
    ax.set_ylabel("validation log-loss (128 hidden units)")
    ax.legend(loc="center right", frameon=False, fontsize=8)
    save(fig, "07-validation-curves.svg")


def figure_leaf_cost():
    with open(os.path.join(NOTE, "matrixcost.txt"), encoding="utf-8") as f:
        lines = f.read().splitlines()[1:]
    want = [("today: E34 MLP leaf", "today's leaf: 15 features + 19-64-1 network"),
            ("B leaf: inputs + 303-64-1", "matrix leaf B, 64 units"),
            ("B leaf: inputs + 303-128-1", "matrix leaf B, 128 units"),
            ("C leaf: inputs + 305-64-1", "matrix leaf C, 64 units"),
            ("C leaf: inputs + 305-128-1", "matrix leaf C, 128 units")]
    vals = []
    for prefix, label in want:
        line = next(s for s in lines if s.startswith(prefix))
        vals.append((label, float(line.split()[-4])))
    fig, ax = plt.subplots(figsize=(6.4, 2.8))
    ax.grid(axis="y", visible=False)
    labels = [v[0] for v in vals][::-1]
    xs = [v[1] for v in vals][::-1]
    ax.barh(labels, xs, color=[ORANGE] * 4 + [BLUE], height=0.6)
    for i, x in enumerate(xs):
        ax.text(x + 1.5, i, f"{x:.2f} µs", va="center", fontsize=8, color=INK)
    ax.set_xlim(0, 120)
    ax.set_xlabel("µs per call (one core)")
    save(fig, "07-leaf-cost.svg")


if __name__ == "__main__":
    m = figure_node_matrix()
    figure_same_matrix()
    figure_validation_curves()
    figure_leaf_cost()
    print("node matrix sum", sum(m.values()), "row-major:", [m[(x, y)] for y in range(LENGTH + 1) for x in range(WIDTH + 1)])
