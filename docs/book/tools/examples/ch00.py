"""Worked examples of chapter 0 (preface and the game)."""

import json
import os
from collections import Counter

from worked import example

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", ".."))
GAME = os.path.join(ROOT, ".ai/specs/research/games/2026-11-28-owner-vs-mcts-trap.json")
CH = "00-preface-and-the-game.md"


@example("0.1", CH, "Points of the two boards")
def _():
    out = []
    for length, width in ((10, 8), (8, 8)):
        field = (length + 1) * (width + 1)
        goals = 2 * 3  # x from width/2 - 1 to width/2 + 1, one row beyond each goal line
        out.append((f"{length}x{width} points", f"{field} field points and {goals} goal points"))
    return out


@example("0.2", CH, "Passes per move in the running example's game")
def _():
    with open(GAME, encoding="utf-8") as f:
        passes = json.load(f)["passes"]
    moves = Counter((p["move"], p["by"]) for p in passes)
    by_side = {}
    for (_, side), n in moves.items():
        by_side.setdefault(side, []).append(n)
    bot, human = by_side["bot"], by_side["human"]
    return [
        ("passes, moves", f"{len(passes)} passes in {len(moves)} moves"),
        ("average", f"{len(passes) / len(moves):.2f} passes per move"),
        ("the bot", f"{sum(bot)} passes in {len(bot)} moves, {sum(bot) / len(bot):.2f} per move"),
        ("the owner", f"{sum(human)} passes in {len(human)} moves, {sum(human) / len(human):.2f} per move"),
        ("longest move", f"{max(moves.values())} passes"),
    ]


@example("0.3", CH, "The share of safe moves in the running example")
def _():
    moves, safe = 185, 15  # test/fixtures/tactics.txt, case owner-trap-1-148
    return [
        ("safe share", f"{safe}/{moves} = {safe / moves:.3f}"),
        ("as a percentage", f"{100 * safe / moves:.1f}%"),
        ("unsafe", f"{moves - safe} unsafe moves, {100 * (moves - safe) / moves:.1f}%"),
    ]
