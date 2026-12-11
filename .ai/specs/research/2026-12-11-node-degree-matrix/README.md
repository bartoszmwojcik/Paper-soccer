# The node matrix: a position as free directions per point

Research note from a design discussion with the owner (2026-12-11). Nothing in the engines changed. The scripts here are standalone Python 3 with no dependencies; they reimplement the empty-board geometry of `PaperSoccer.Board` for the 10×8 board.

**In short**

- **The encoding.** Each point of the field becomes one number: 8 minus the number of directions already used there. Drawn segments, side lines and directions off the board all count as used.
- **What it keeps.** Whether the ball bounces on a point (the value is under 8), whether a player is stuck (0), and, from the parity of the values, where the ball is.
- **What it loses.** Which segments are drawn. One matrix fits many drawings: 32, 342 and 5,540 for the three sample positions with 12, 30 and 57 segments.
- **So it is not a full position.** The legal passes and whose turn it is cannot be read from it. It can serve as a cheap feature for an evaluation, not as the state an engine plays from.

## The encoding

The owner's definition: the field becomes a matrix with one entry per point. Each entry is 8 minus the number of edges at that point, so it lies between 0 and 8. A side point starts at 3, a corner at 1.

The readings chosen here, open to the owner's correction:

- **Size.** One entry per point of the field: (width + 1) × (length + 1), so 9 × 11 on 10×8 (`x = 0..8`, `y = 0..10`, the coordinates of `docs/engine.md`). The goal points outside the field are not in the matrix; a pass into a goal ends the game.
- **Used directions.** A drawn segment, a side line and a direction off the board each count as used. On the empty board that gives 8 inside, 3 on a side, 1 in a corner.
- **Goal mouth (R12, D13).** The goal line is open between the posts, so:
  - the middle of each goal line starts at **8**: 3 passes into the field, 2 along the goal line, 3 into the goal;
  - each post starts at **6**: 3 into the field, 1 along the goal line toward the middle, 2 into the goal (straight, and diagonally toward the middle).

The empty board on 10×8, rows `y = 0..10`:

```
1 3 3 6 8 6 3 3 1
3 8 8 8 8 8 8 8 3
...   (rows y = 1..9 alike)
3 8 8 8 8 8 8 8 3
1 3 3 6 8 6 3 3 1
```

## Three sample positions

`gen.py` plays random legal passes from the kick-off point, with bounces and without entering a goal: 12, 30 and 60 passes for seeds 7, 21 and 42. The third game stopped after 57 passes, stuck. These are random walks, not games between two players.

![Three random positions and their matrices](positions.png)

- **Position 1 (12 segments).** The ball is on a goal post: 6 − 1 = 5. The side point (0, 4) has two segments drawn from it: 3 − 2 = 1.
- **Position 2 (30 segments).** A crowded corner; (1, 10), next to the corner, is down to 1.
- **Position 3 (57 segments).** The ball is at (1, 0) with value 0: stuck (R07).
- **Check.** In each position the empty-board total minus the matrix total is twice the number of segments (24, 60, 114), since a segment takes 1 from each of its two ends.

## Properties

- **Bounce.** The ball bounces on a point exactly when its value is under 8. Sides, corners and posts start under 8, so they always bounce; the middle of the goal line starts at 8 and does not (R12). This matches `Board`'s occupied points.
- **Stuck.** A value of 0 at the ball means no pass is left.
- **Ball from parity.** Every point the line passes through uses an even number of drawn segments; only its two ends use an odd number. The two points with an odd count (empty-board value minus matrix value) are the kick-off point and the ball. The exception: a ball back on the kick-off point makes every count even, and its position is lost.

## How many drawings share one matrix

`count.py` counts every set of field segments whose per-point counts give exactly the matrix, exactly, by a dynamic program over the segments in row order. It then enumerates them and keeps those that are one connected piece through the kick-off point.

A drawing can come from a real game exactly when it is connected through the kick-off point. A game draws one continuous line from the kick-off point to the ball. Bounces never forbid a pass; they only decide whether the same player moves again. The parity of the counts is already right (previous section), so by Euler's theorem a connected drawing can be drawn as one such line.

| | segments | candidate segments | drawings with this matrix | reachable in play |
|---|---|---|---|---|
| Position 1 | 12 | 21 | 32 | 32 |
| Position 2 | 30 | 48 | 342 | 336 |
| Position 3 | 57 | 84 | 5,540 | 5,540 |

The 6 unreachable drawings of position 2 contain a small closed loop apart from the rest of the line.

![Each original next to three other drawings with the same matrix](alternatives.png)

Orange segments differ from the original; the ring is the kick-off point, the dot the ball. The red panel is a drawing with the same matrix that no game can reach: its loose triangle at the bottom is not joined to the line.

The count grows quickly with the number of segments, because every small square or crossing in a dense area can be redrawn in a few ways. Dense late-game positions will have far more.

## What the matrix does not tell

- **Which drawing.** The legal next passes differ between drawings with the same matrix, so an engine cannot play from it.
- **Whose turn.** It depends on the order in which the line was drawn, so even one drawing can be reached with either player to move.

## Reproducing

From this folder:

```
python3 gen.py     # prints the three matrices; writes pos1..3.svg and positions.html
python3 count.py   # the counts in the table above
python3 alts.py    # writes alternatives.html
```

The PNGs were screenshots of the two HTML pages (Chromium through Playwright, `deviceScaleFactor: 2`). The random positions depend on Python's `random` with the seeds above.
