# Distance in moves: a new set of six features

Research note for #206. The owner proposed, after #204 and #205, to replace today's 15 features with six:

- `k` per goal, capped at 5 instead of 3;
- the distance to each goal counted in **moves**, not in passes;
- the **relative** distance per goal: moves divided by passes.

Then: a bot that uses them directly; if that looks promising, a linear model and an MLP trained on them; and, if the idea holds, an estimate of the pod money for a self-play run. Nothing in the engine's play changed; the public levels and level 5 stay as they are.

The sections up to **Decision rule** were committed before any result was seen. **Results** was added after the runs.

## The features

All from the side to move's view, as in `PaperSoccer.Features`. Code: `PaperSoccer.MoveFeatures`, `Bitboard.goalMoves`.

| # | name | what it is | range |
|---|---|---|---|
| 1 | `k5_own` | edge-disjoint paths to the own goal, capped at 5 (0 = sealed) | 0 … 5 |
| 2 | `k5_attacked` | the same for the attacked goal | 0 … 5 |
| 3 | `m_own` | the distance in moves to the own goal | 0 … 20 |
| 4 | `m_attacked` | the same for the attacked goal | 0 … 20 |
| 5 | `r_own` | `m_own / d_own`, `d` the distance in passes (today's feature) | 0 … <1 |
| 6 | `r_attacked` | the same for the attacked goal | 0 … <1 |
| — | seal state | from `k == 0`, as today: it picks the weight set | 4 states |

**How "distance in moves" is read.** The issue says: "not counted as number of sections, but as number of still not occupied and unblocked nodes". Here:

- A path runs from the ball along undrawn segments into the goal, as for `d`.
- Each point the path passes is either occupied (a side point, or one a drawn segment touches) or free.
- On an occupied point the ball bounces and the move goes on: cost 0. On a free point the move ends: cost 1.
- `m` is the cheapest path: the fewest free points to stop on before the goal. **0 means the goal may be reachable in the move being played now.**
- It is a 0-1 breadth-first search on the bitboards (`Bitboard.goalMoves`), checked against a Dijkstra on the readable engine's graph (`test/MoveFeaturesSpec.hs`).
- Like `d`, it ignores that a path uses up its own segments and that a chain can get stuck, so it is a lower bound.
- A sealed goal has `m = 0`, as `d`; the seal state carries the information.

**How "relative distance" is read.** "number of still not occupied and unblocked nodes divided by number of moves to the goal": the stops on the path over its passes, `r = m / d`.

- Near 1: almost every pass of the shortest path would end a move. There is room, and a long distance is safe.
- Near 0: the path is mostly bounces. The room is gone, and a long distance in passes may be crossed in one move.
- Since a path of `d` passes has `d − 1` points between the ball and the goal, `m ≤ d − 1`, so `r < 1`.
- `m` and `d` are minimised separately, so `r` relates the shortest path in moves to the shortest one in passes, not one path's own counts.

**Another reading** of "unblocked nodes" is the room on the whole board: the free points the ball can still reach. That count (`free_points`) is written into the data too, but this note does not test it; the main reading is the one above.

**On the empty 10×8 board:** `k` is 7 per goal (the issue says 9), so the cap of 5 binds at the start. `d = 6`, `m = 4` (the last point before the goal is a post, a side point, so the ball bounces there), `r = 2/3`.

## Question

1. **Directly.** Does a search on a hand-made evaluation of the six features play at least as well as `search-access`, the other hand-made goal-access evaluation?
2. **Offline, as #204.** Do the six features predict game results as well as today's 15, with a linear model and with an MLP? And do they add anything to the 15?
3. **Learned, in play.** Does a search on a linear model of the six, fitted on the same games, play as well as G3, the linear model on the 15?

## Data

The same games as #204, so the split, the test games and the calibration are the same.

- **Games.** `mlp-a` data iterations 6–8 (seeds 1060000–1064999, 1070000–1074999, 1080000–1084999), 10 000 nodes, 4 random complete moves, played by it01 (iteration 6) and it06 (7 and 8).
- **Replay.** `bot-tune moverows` replays each game exactly as `bot-tune selfplay` and writes each row with seven more columns: `k5_own`, `k5_attacked`, `m_own`, `m_attacked`, the uncapped pass distances `dp_own`, `dp_attacked`, and `free_points`. It runs on prodesk1 as `claude-admin`, 3 of 4 cores (Q7), no pod.
- **Fidelity, required.** The replayed rows' leading columns must equal the saved rows line for line (`move_features.py fidelity`). Any mismatch stops the comparison.
- **Duplicates and split:** those of #204 (`matrix_compare.dedupe`, `matrix_compare.split`): about 80% to fit, a tenth for validation, the loop's held-out tenth for test.

## Models

Feature sets: **A**, today's 15; **N**, the six above; **AN**, all 21.

| model | what | fit |
|---|---|---|
| `linear-A` | `train.py`'s model on A (#204's "linear") | one logistic regression per seal state, L2 10 |
| `linear-N` | the same on N | the same |
| `linear-AN` | the same on AN (reported only) | the same |
| `A64`, `A128` | today's MLP on A (#204's) | `matrix_compare.fit_net` model A: linear part + one hidden layer (ReLU), seal one-hot, inputs standardised; Adam 1e-3, batches of 1024, weight decay 1e-4, L2 10 on the linear part, 30 epochs, the epoch with the lowest validation loss kept |
| `N64`, `N128` | the same network on N ("from zero") | the same code and settings |
| `AN64`, `AN128` | the same on AN | the same |
| `hand` | the hand-made weights of `search-moves` (below), no fit | — |

- Same code, same seeds, same rows for every model (`learn/move_features.py`). `A64` and `linear-A` should reproduce #204's numbers; a difference is reported.
- **The hand-made weights** (`MoveFeatures.handMovesWeights`), on the logit scale, with both goals open: `k5_own` −0.3, `k5_attacked` +0.3, `m_own` +0.25, `m_attacked` −0.25, `r_own` +1.0, `r_attacked` −1.0. State biases: neither 0, own goal sealed +4, attacked sealed −4, both −2. Chosen by reasoning (every path into my goal costs, every move of distance from my goal helps, a path that is mostly bounces is a threat), not fitted, before any data was seen.

## The bots and the matches

- **`search-moves:200000`**: the search of `search-access` and the learned levels (same move order, node budget), with the hand-made weights at the leaves.
- **`search-moves:200000@FILE`**: the same with `linear-N`'s weights (`move_features.py weights`), written once after the fit.
- **Opponents:** `search-access:200000`, `strong`, `search-learned-g3:200000` (G3, linear on the 15) and `search-learned:200000@learn/runs/mlp-a/models/it08.json` (the MLP of level 5, under the id of the E34 files).
- **Openings:** seeds 1001–1050 of the 2026-11-30 tournament, both colours (`bot-tune tournament --with`), on prodesk1, 3 single-threaded processes. Seeds 1001, 1008 and 1015 are degenerate and dropped, as before.
- **Elo:** `bot-tune elo` over these games and the earlier games on the same openings (`2026-11-30-bot-tournament/round1.csv`, `round2.csv`; `2026-12-learned-eval/final/counts-learned.csv`, `counts-g3.csv`; `e34/final/counts-old-a.csv`, `counts-old-b.csv`), anchor `ab-guard:4`.
- **Differences:** `final/diff.py`, a bootstrap over seeds (1 000 resamples).

## Decision rule

Written before any result was seen.

**Calibration (offline), as #204.** The gate passes when the 95% interval of `LL(linear-A) − LL(A64)` lies above zero. The margin is `δ` = a third of that difference.

**Offline verdicts.** For each set, the hidden size with the lower validation loss is its entry. On the test games, with 95% intervals by a bootstrap over games (2 000 resamples):

1. **N holds (MLP)** when the upper end of `LL(N) − LL(A)` is at most `δ`.
2. **N holds (linear)** when the upper end of `LL(linear-N) − LL(linear-A)` is at most `δ`.
3. **N adds** when the whole interval of `LL(AN) − LL(A)` lies below zero.

**Matches.** For a difference of two bots' Elo, with its 95% interval: **better** when it lies above zero, **worse** when below, **level** otherwise.

4. The **direct bot** (question 1): `search-moves:200000` against `search-access:200000`.
5. The **fitted bot** (question 3): `search-moves:200000@linear-N` against `search-learned-g3:200000`.

**Promising, and the pod question.** The idea "makes a promise" when at least one of these holds: N holds (1 or 2), N adds (3), or the fitted bot is level or better (5). Then the note estimates the pod hours for a self-play run from zero on the new features. Otherwise it says no pod money is needed for this idea. The direct bot (4) is reported but does not decide this: hand-made weights can fail where the features are good.

## Known limits

- **Off-policy,** as #204: every game was chosen by the 15-feature champion.
- **Noisy labels:** game results. #205 showed that early positions carry signal no model here sees.
- **One reading of the issue.** If the owner meant `m` or `r` differently, the result holds for this reading only.
- **Hand weights** are one guess; a weak direct bot says little about the features.
- **The fitted bot** gets weights fitted once, on games of another bot (as G3 did on E08's games), not a self-play loop.
