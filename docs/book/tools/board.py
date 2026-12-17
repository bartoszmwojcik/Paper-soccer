#!/usr/bin/env python3
"""Draw a paper-soccer position as an SVG file, for the book's figures.

It draws a recorded game; it does not check the rules (the Haskell engines
are the only source of rules in this project). Standard library only.

    python3 docs/book/tools/board.py GAME.json --passes 148 --out FILE.svg
        [--then 10] [--size 10x8] [--title TEXT] [--labels]

GAME.json is a game file as the server saves it (a "passes" list of
{"from": {"x", "y"}, "to": {"x", "y"}, "by": ...}); a pass-token file such as
test/fixtures/owner-trap-1.txt (a size line, then directions N NE E SE S SW W NW
from the centre) works too.

--passes N  draws the first N passes as the position (solid lines);
--then K    draws the next K passes dashed and thicker (what happened next);
--labels    writes the coordinates on the edges.

The figures of chapter 0 are made with:

    G=.ai/specs/research/games/2026-11-28-owner-vs-mcts-trap.json
    python3 docs/book/tools/board.py $G --passes 0 --labels --out docs/book/figures/00-empty-board.svg
    python3 docs/book/tools/board.py $G --passes 148 --labels --out docs/book/figures/00-running-example.svg
    python3 docs/book/tools/board.py $G --passes 148 --then 10 --out docs/book/figures/00-running-example-end.svg
"""

import argparse
import json
import sys

STEP = {"N": (0, -1), "NE": (1, -1), "E": (1, 0), "SE": (1, 1),
        "S": (0, 1), "SW": (-1, 1), "W": (-1, 0), "NW": (-1, -1)}

COLOURS = {"first": "#1f5fbf", "second": "#c0392b"}


def load(path):
    """Return (length, width, passes) with passes as (from, to, side)."""
    with open(path, encoding="utf-8") as f:
        text = f.read()
    if path.endswith(".json"):
        g = json.loads(text)
        length, width = g["size"]["length"], g["size"]["width"]
        # Who is the first player: the side that made pass 0.
        first = g["passes"][0]["by"] if g["passes"] else "human"
        out = []
        for p in g["passes"]:
            side = "first" if p["by"] == first else "second"
            out.append(((p["from"]["x"], p["from"]["y"]), (p["to"]["x"], p["to"]["y"]), side))
        return length, width, out
    lines = [l for l in text.splitlines() if l.strip() and not l.startswith("#")]
    length, width = (int(v) for v in lines[0].split("x"))
    ball = (width // 2, length // 2)
    out = []
    side = "first"
    # Without the rules we cannot tell where a move ends, so a token file is
    # drawn in one colour.
    for tok in " ".join(lines[1:]).split():
        dx, dy = STEP[tok]
        nxt = (ball[0] + dx, ball[1] + dy)
        out.append((ball, nxt, side))
        ball = nxt
    return length, width, out


def svg(length, width, passes, n, then, labels, title):
    cell = 40
    margin = 40
    w = width * cell + 2 * margin
    h = (length + 2) * cell + 2 * margin
    X = lambda x: margin + x * cell
    Y = lambda y: margin + (y + 1) * cell
    out = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h + (24 if title else 0)}" '
           f'viewBox="0 0 {w} {h + (24 if title else 0)}" font-family="sans-serif" font-size="12">',
           f'<rect width="100%" height="100%" fill="#ffffff"/>']
    # Grid points.
    for y in range(0, length + 1):
        for x in range(0, width + 1):
            out.append(f'<circle cx="{X(x)}" cy="{Y(y)}" r="1.8" fill="#9aa5b1"/>')
    lo, hi = width // 2 - 1, width // 2 + 1
    for gy in (-1, length + 1):
        for x in range(lo, hi + 1):
            out.append(f'<circle cx="{X(x)}" cy="{Y(gy)}" r="1.8" fill="#9aa5b1"/>')
    # Field outline with the goal mouths.
    border = [(lo, 0), (0, 0), (0, length), (lo, length), (lo, length + 1), (hi, length + 1),
              (hi, length), (width, length), (width, 0), (hi, 0), (hi, -1), (lo, -1), (lo, 0)]
    pts = " ".join(f"{X(x)},{Y(y)}" for x, y in border)
    out.append(f'<polyline points="{pts}" fill="none" stroke="#2d3748" stroke-width="2.5"/>')
    out.append(f'<text x="{X(width / 2)}" y="{Y(-1) - 10}" text-anchor="middle" fill="{COLOURS["first"]}">'
               f'top goal: the first player scores here</text>')
    out.append(f'<text x="{X(width / 2)}" y="{Y(length + 1) + 20}" text-anchor="middle" fill="{COLOURS["second"]}">'
               f'bottom goal: the second player scores here</text>')
    if labels:
        for x in range(0, width + 1):
            out.append(f'<text x="{X(x)}" y="{Y(-1) + 8 if lo <= x <= hi else Y(0) - 8}" text-anchor="middle" fill="#718096" font-size="10">{"" if lo <= x <= hi else x}</text>')
            out.append(f'<text x="{X(x)}" y="{Y(length) + 16}" text-anchor="middle" fill="#718096" font-size="10">{"" if lo <= x <= hi else x}</text>')
        for y in range(0, length + 1):
            out.append(f'<text x="{X(0) - 12}" y="{Y(y) + 4}" text-anchor="end" fill="#718096" font-size="10">{y}</text>')
    # Passes.
    for i, (a, b, side) in enumerate(passes[: n + then]):
        dashed = i >= n
        sw = 3.5 if dashed else 2.2
        dash = ' stroke-dasharray="6,4"' if dashed else ""
        out.append(f'<line x1="{X(a[0])}" y1="{Y(a[1])}" x2="{X(b[0])}" y2="{Y(b[1])}" '
                   f'stroke="{COLOURS[side]}" stroke-width="{sw}" stroke-linecap="round"{dash}/>')
    # The ball.
    if n == 0 and not passes:
        ball = (width // 2, length // 2)
    elif n == 0:
        ball = passes[0][0]
    else:
        ball = passes[n - 1][1]
    out.append(f'<circle cx="{X(ball[0])}" cy="{Y(ball[1])}" r="7" fill="#1a202c" stroke="#ffffff" stroke-width="2"/>')
    if then:
        end = passes[min(n + then, len(passes)) - 1][1]
        out.append(f'<circle cx="{X(end[0])}" cy="{Y(end[1])}" r="6" fill="none" stroke="#1a202c" stroke-width="2"/>')
    if title:
        out.append(f'<text x="{w / 2}" y="{h + 14}" text-anchor="middle" fill="#2d3748">{title}</text>')
    out.append("</svg>")
    return "\n".join(out) + "\n"


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("game")
    ap.add_argument("--passes", type=int, required=True)
    ap.add_argument("--then", type=int, default=0)
    ap.add_argument("--labels", action="store_true")
    ap.add_argument("--title", default="")
    ap.add_argument("--out", required=True)
    a = ap.parse_args(argv)
    length, width, passes = load(a.game)
    if a.passes > len(passes):
        sys.exit(f"the game has only {len(passes)} passes")
    with open(a.out, "w", encoding="utf-8") as f:
        f.write(svg(length, width, passes, a.passes, a.then, a.labels, a.title))


if __name__ == "__main__":
    main(sys.argv[1:])
