# The learned evaluation: research record

Spec: `.ai/specs/2026-12-01-learned-eval-bot.md` (it calls the study E28; the backlog tree is E29–E34, epics #127–#132). Tools: `docs/engine.md`, "The learned evaluation (E29–E34)".

This record grows with the study: the measurement (E30), every iteration of the loop and the control Elo curve (E32), the final tournament and the answer to Q1 (E33). This first part is stage 1, the measurement on prodesk1 (E30-S01, #135).

## Measurement on prodesk1 (E30-S01, 2026-12-01)

**Setup**

- Machine: prodesk1, 4 cores, Ubuntu 24.04, GHC 9.10.1 `-O1`.
- Self-play ran on 3 cores (`+RTS -N3`), as Q7 asks, while the app kept serving on port 8090.
- Board 10×8, R = 2 random complete moves.
- Seeds 900001 and up. They lie outside the training (100000+), gate (500000+) and control (3001–3030) ranges, so no later series reuses them.
- Two models:
  - `zero`: every weight 0, the loop's start (S4);
  - `e08`: the fitted E08 weights mapped to the model with `bot-tune model --weights e08`, so it scores like `strong`'s evaluation.
- The script is `learn/measure.sh`; its raw output is in [`measurement/`](measurement/).

```
learn/measure.sh OUTDIR
```

### M1: games per hour (3 cores)

| model | 2 000 nodes | 10 000 nodes | 50 000 nodes |
|---|---|---|---|
| `zero` | 14 263 (300 games) | 5 744 (150) | 1 312 (60) |
| `e08` | 11 616 (300) | 5 142 (150) | 1 357 (60) |

- A game lasts 39–44 complete moves on average by series, and gives 38–43 rows (the moves after the 2 random ones). No game reached the 300-move cut-off.
- Some seeds give no rows, 6 of 300 at 2 000 nodes. One or two of these per series are degenerate openings, decided in the first move (S1). The others ended during the random moves.
- From 10 000 to 50 000 nodes a game costs 3.8–4.4× more, a bit less than the 5× in nodes.

### M2: leaf cost (one core, F4)

The searches ran at 200 000 nodes on 29 positions: every 8th complete move of 4 games of `search:2000` against itself (`bot-tune leafcost`).

| leaf evaluation | ms per search | nodes per search | µs per node | s per 200 000 nodes | µs per call |
|---|---|---|---|---|---|
| `TrapAware` (fitted, `strong`) | 828 | 92 286 | 8.97 | 1.79 | 6.65 |
| `accessEval` (`search-access`) | 1 174 | 75 291 | 15.59 | 3.12 | 5.49 |
| `LearnedEval` zero | 1 072 | 103 912 | 10.32 | 2.06 | 14.11 |
| `LearnedEval` e08 | 920 | 92 286 | 9.97 | 1.99 | 14.09 |

- **F4 is met.** Per 200 000 nodes the learned leaf costs 0.64–0.66× `accessEval`. The target was at most 1.5×.
- **The call alone is dearer.** One `LearnedEval` call takes about 14 µs: two `goalAccess`, the E08 features and the flood fill. That is 2.6× an `accessEval` call.
- **Why the search still comes out cheaper.** In the search, the move order and the TT dominate the cost per node. `accessEval`'s search is the dearest per node, though its own call is the cheapest.
- **The two learned rows search the same tree as their twins.** `e08` searches the same tree as `TrapAware` (the same node counts), about 11% slower per node.
- **Under the server's 1 s clock** a learned bot would reach about the depth of `strong`, more than `search-access` (the counts-against-clock risk of the spec).

### M3: data size and load time (S2)

| | value |
|---|---|
| rows per game | 38–43 by series (41.1 over a mixed window) |
| gzip CSV per 1 000 games | 0.54 MB |
| rows by seal state (neither / own / attacked / both), the M3 window | 92.4% / 3.5% / 3.6% / 0.5% |
| both sealed, by model | `zero` 0.68% (134 of 19 773 rows), `e08` 0.22% (46 of 21 111) |
| load time, `learn/load.py`, numpy | 0.09–0.13 s per 1 000 games |

- A window of three files (732 games, 30 068 rows) loads in 0.08 s. A window of W = 3 iterations of 5 000 games each would be about 8 MB and load in about 1.5 s.
- **Loading is not a bottleneck, so the format stays gzip CSV (S2).**
- **The both-sealed state is rare.** It is 0.68% of rows with zero weights and 0.22% with `e08`: about one row in every 4 to 10 games. That is the endgame the space features are for, so it sets how many games an iteration needs. 1 000 both-sealed rows take about 4 000 to 11 000 games.
- **`space` sits at its cap (255) through the opening on 10×8.** It carries information only once the board fills up, as intended.

### Q7: the app while self-play runs

A creator-mode match of `strong` against `search-access` (both 1 s levels) on the live app (port 8090) played 8 moves:

| | avg per move | max per move |
|---|---|---|
| idle | 1.00 s | 1.00 s |
| self-play on 3 cores (load 3.0) | 1.00 s | 1.01 s |

The raw timings are in [`measurement/q7.txt`](measurement/q7.txt). The 1 s levels stay playable. Under load they think on one core, so they search less deeply within their second.

### Proposal for G2 (for the owner)

The spec aims at one iteration per night on prodesk1, or per hour on the pod. prodesk1 is faster than that aim needs.

| option | N (self-play) | games per iteration | prodesk1, 3 cores | rows | both-sealed rows |
|---|---|---|---|---|---|
| A (proposed) | 10 000 | 5 000 | about 55 min | about 200 000 | 400–1 400 |
| B | 50 000 | 5 000 | about 3.8 h (one night) | about 200 000 | 400–1 400 |
| C | 2 000 | 10 000 | about 50 min | about 400 000 | 900–2 700 |

- **Option A is proposed.** About an hour per iteration on prodesk1 alone. The gate (100 games at the self-play budget, L2) adds about 1 min at 10 000 nodes.
- **Pod speed is an estimate until R0.** At 16 vCPU against 3 cores, and if the speed per core holds, the pod would play about 5× prodesk1's games per hour. An A iteration would then take about 12 min there.
- **The block plan (R6) waits for R0.** If the pod is only about 5× faster, prodesk1 alone can run a night of 8 A-iterations without spending pod hours. The pod hours then buy more data per iteration (a larger N), not more iterations.

**Owner's G2 decision (2026-12-02): option A.**

- Self-play budget: N = 10 000 nodes.
- Games per iteration: 5 000.
- Block plan: the spec's R6 plan stays as the working plan until block R0 measures the pod. E30-S02 (#136) then recomputes it.

This is a starting setting. If the control matches stall, N can be raised towards option B.

## Pod block R0 (E30-S02, #136)

Not run. It waits for the ledger guard and the dead-man switch of `learn/pod-block.sh` (E31-S02, #138), and it needs the RunPod API key on prodesk1 (R5).
