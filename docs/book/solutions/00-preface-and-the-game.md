# Solutions to chapter 0

Solutions to the pen-and-paper and code exercises of [chapter 0](../00-preface-and-the-game.md). The check-yourself answers are in the chapter, under each question.

## Exercise 0.6

**From the centre of the empty board.** The ball is on $(4, 5)$. Its eight neighbours are $(3, 4)$, $(4, 4)$, $(5, 4)$, $(3, 5)$, $(5, 5)$, $(3, 6)$, $(4, 6)$ and $(5, 6)$. No segment is drawn, none of the eight segments runs along a side, and all eight targets lie inside the field. So all **8 passes are legal**. None of the targets is occupied (no segment touches them and none lies on a side), so **every one of them ends the move**.

**After the first player's pass `N`.** The segment from $(4, 5)$ to $(4, 4)$ is now drawn, the ball is on $(4, 4)$, and it is the second player's turn. From $(4, 4)$:

- the pass `S` back to $(4, 5)$ would use the drawn segment, so it is illegal;
- the other seven passes, to $(3, 3)$, $(4, 3)$, $(5, 3)$, $(3, 4)$, $(5, 4)$, $(3, 5)$ and $(5, 5)$, use fresh segments inside the field, so they are legal.

The only occupied points are $(4, 5)$ and $(4, 4)$, the ends of the drawn segment (and the side points, far away). None of the seven targets is occupied, so **7 legal passes, each ending the move**. Note that $(3, 5)$ and $(5, 5)$ are neighbours of the occupied point $(4, 5)$ but are not themselves occupied: "occupied" means *touched by a segment*, not *next to one*.

## Exercise 0.7

**Field and goal points.** The field has one point for each pair $(x, y)$ with $0 \le x \le 8$ and $0 \le y \le$ length. On 10 × 8 that is $9 \times 11 = 99$ points; on 8 × 8, $9 \times 9 = 81$. Each goal has three points, $x = 3, 4, 5$, one row beyond its goal line, so both sizes have $2 \times 3 = 6$ goal points.

**Side points.** The points on the boundary of a $9 \times 11$ grid are the two rows of 9 plus the two columns of 11, minus the four corners counted twice: $2 \cdot 9 + 2 \cdot 11 - 4 = 36$. The middle of each goal line, $(4, 0)$ and $(4, 10)$, is not a side point (rule R12; in the code, `Board.onSide` excludes it), so there are **34 side points** on 10 × 8, and all of them are occupied at the start. The posts $(3, 0)$, $(5, 0)$, $(3, 10)$ and $(5, 10)$ are side points and stay occupied; the two goal-line middles are boundary points that start free.

On 8 × 8: $2 \cdot 9 + 2 \cdot 9 - 4 = 32$ boundary points, minus the two goal-line middles, **30 side points**, all occupied.

| Board | Field points | Goal points | Occupied side points at the start |
|---|---|---|---|
| 10 × 8 | 99 | 6 | 34 |
| 8 × 8 | 81 | 6 | 30 |

## Exercise 0.8

1. Each of the 6 passes has 3 choices, independently, so there are $3^6 = 729$ pass sequences.
2. $729 / 40 = 18.225$: on average each distinct position (each distinct complete move) is reached by about 18 different pass sequences. A move generator that did not merge them would generate and later search each complete move about 18 times.
3. With 15 safe moves out of 185, a uniform choice is safe with probability $15/185 \approx 0.0811$. For two independent positions of the same kind the probabilities multiply: $(15/185)^2 \approx 0.00657$, less than 1 in 150. A bot that plays without looking ahead loses such positions almost every time, which is why [chapter 1](../01-games-as-search.md) starts with search.

## Exercise 0.9

The commands:

```bash
G=.ai/specs/research/games/2026-11-28-owner-vs-mcts-trap.json
python3 docs/book/tools/board.py $G --passes 145 --then 3 --labels --out /tmp/before.svg
python3 docs/book/tools/board.py $G --passes 158 --labels --out /tmp/whole.svg
```

After 145 passes the bot has just finished a long move (eleven passes, ending with $(0, 3) \to (1, 4)$), and the ball is on $(1, 4)$ with the owner to move. (After 144 passes the bot would still be in the middle of that move, with the ball on $(0, 3)$.) The owner's move then had three passes: to $(2, 4)$ (occupied, a bounce), to $(3, 5)$ (occupied, a bounce) and to $(2, 5)$, a fresh point, which ended the move. That left the ball on $(2, 5)$ with the bot to move: the running example, after $145 + 3 = 148$ passes. The owner moved the ball one column right and one row down, and stopped on the edge of the crowded area, the spot from which the bot's careless move later allowed the winning chain.

The whole game (`--passes 158`) shows the final chain ending in the bottom goal at $(4, 11)$.

## Exercise 0.10

A script that does it, written for this solution (illustration):

```python
import json, sys
from collections import defaultdict

with open(sys.argv[1], encoding="utf-8") as f:
    game = json.load(f)
moves, passes, bounces = defaultdict(set), defaultdict(int), defaultdict(int)
for p in game["passes"]:
    moves[p["by"]].add(p["move"])
    passes[p["by"]] += 1
    bounces[p["by"]] += p["bounce"]
for side in sorted(moves):
    print(f"{side}: {len(moves[side])} moves, {passes[side]} passes, {bounces[side]} bounced")
```

Run as `python3 count.py .ai/specs/research/games/2026-11-28-owner-vs-mcts-trap.json`, it prints:

```text
bot: 26 moves, 92 passes, 66 bounced
human: 26 moves, 66 passes, 40 bounced
```

This agrees with [section 0.5.1](../00-preface-and-the-game.md#051-the-game): 92 + 66 = 158 passes in 26 + 26 = 52 moves. Notice that in each line, passes − moves = bounces ($92 - 26 = 66$, $66 - 26 = 40$). That is no coincidence: in this game every move ends with exactly one pass that does not bounce (the last pass into the goal is recorded as not bouncing, too), and every other pass of the move bounced. In a game that ends with a player stuck, that player's last move has no such pass, and their line is off by one.
