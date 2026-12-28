# Grading scheme 2 (#400): stability between 200k and 1M nodes

Research note for issue #400. Scheme 2 (`bot-tune grade --scheme 2`, `PaperSoccer.Grading.Scheme2`) is scheme 1b with one change: the drop of a move that is not the engine's own is the mover's win chance **after the engine's move** minus the chance **after the played move**, never below 0, instead of the chance before the move minus the chance after it. The engine's own move is still `best`. Proof verdicts (missed win, exact blunder, already lost), the 1b missed-win recheck and the 1b only-move test stay as in 1b (see the `Scheme` haddock in `src/PaperSoccer/Grading.hs` and `docs/engine-protocol.md` › Verdict). The issue asks for a stability run "on more games, as in step 1b", against step 1b's rule, because one game is not enough evidence.

The model is step 1b (`.ai/specs/research/2026-12-26-grading-stability-1b/`). The sections up to **Decision rule** were committed before the run. **Results** was added after it.

## Question

Does scheme 2 hold between 200k and 1M nodes: does the **class** of a move (fine, inaccuracy, mistake or worse) stay the same in the middle and late phases? And how does it compare with scheme 1b on the same games and budgets?

## Method

### Games

Three groups, each graded under scheme 2 and, for the comparison, under scheme 1b, at 200 000 and 1 000 000 nodes:

- **Held-out matches, deciding:** step 1b's 30 stored matches of `ab-phase:4` against `search-learned-mlp` (`held.txt`), 1 206 graded moves after the seeded openings. Scheme 2 was not shaped on them.
- **Step 1's people's games, reported only:** the 14 games of step 1b's `people.txt`. They shaped scheme 1b.
- **Fresh people's games, reported only:** every person's game in the server's records (312 records on 2026-12-28) not graded before, 23 games (all against a bot, 918 complete moves, all from move 0), chosen by `bot-tune grade-games all-fresh.txt ~/ps/data/entries --count 1000 --exclude excluded.txt` (`excluded.txt` = step 1's `games.txt` and `held.txt`, 60 games) and kept without the `bot-bot` lines. They are the first people's moves graded since step 1, but the game in which #400 was found (2026-12-28) is probably one of them, so they do not decide either.

The games files stay on prodesk1 (in `/home/claude-admin/grading-2-2026-12-28/`), as in step 1b:

| file | sha256 |
|---|---|
| `held.txt` | `c33809e89f5f3c0e51fd42f85d48b37ff382c686b5da1eaadffdd83ce763b281` |
| `people.txt` | `737cc41680b6993faeff3fd13a8a95c0a80e61cd38d5b7a6a8acdc7f7b017139` |
| `fresh.txt` | `6a1546a88888ae6280a876ad40d4ce4ef09eeea1c4570bc1f5e15a62b15d7527` |
| `excluded.txt` | `e8c38e4db350f82644b249b1937ece7e867514a6c4c7ed3478955faf25b02547` |
| `it08.json` | `ea444d71d3941fce25bd5b332422ef1d58520a403c8d546c6dfe2347d6ad284a` |
| `bot-tune` (built from 1b45c42, the fork point; this branch changes only Python and this folder) | `e4d7f9a4d243b57a02ff440e1881c34f1c6c28cae77cd048166abda4e86ee4e8` |

| fresh id | complete moves |
|---|---|
| 1720034844ad | 56 |
| 3c22947c019d | 39 |
| 51b675f60469 | 55 |
| 5521fa22678d | 55 |
| 5bb6cdaf49fc | 45 |
| 5e642f85dc93 | 44 |
| 5ec95feb5f64 | 44 |
| 6c1dfdac23b4 | 42 |
| 7018386af551 | 30 |
| 7451adbc4309 | 35 |
| 8b87e2fb8061 | 43 |
| a9dbf396848a | 48 |
| ad4af6e7817a | 19 |
| b0295333aa8a | 18 |
| b322a5136c93 | 30 |
| b8e50bbfabbd | 38 |
| c42862eb7f3c | 56 |
| cfbe2d3397e2 | 48 |
| d70c386675dd | 26 |
| e50a9aca895d | 59 |
| f9b7143b065c | 29 |
| fbdf6a5228da | 28 |
| fe170bb7ac0e | 28 |

### Run

`run.sh SCHEME` (this folder) runs `bot-tune grade --scheme SCHEME` on the three games files at 200 000 and 1 000 000 nodes, with the ladder and `--times`, `+RTS -N3 -A64m -RTS`. It runs twice, `./run.sh 2` and `./run.sh 1b`, each through `offload` with 3 cores and no pod, so `learn/runpod-hours.csv` gains no rows. Each output's sha256 is printed at the end of its run.

### Measures

From `learn/grading_stability.py --scheme 2` (the same measures as 1b's), per phase, overall and per group:

- **Class flip share:** moves whose class differs between the two budgets, over moves graded at either budget (early moves only by exact verdicts; a move graded at one budget and ungraded at the other is a flip), with a 95% Wilson interval.
- Reported only: the six-grade flip share, serious flips (fine ↔ mistake or worse), graded share, missed wins, only moves and brilliant moves, CPU seconds per game.
- **Scheme 1b beside scheme 2** (`--versus`, the 1b rows of the same run): the class flip shares side by side, and at each budget how many moves change grade and class from 1b to 2, by phase, with examples.

## Decision rule

Committed before the run. It is step 1b's rule, applied to scheme 2.

- **Pass** when, on the **held-out matches**, scheme 2's class flip share is **at most 20%** in the **middle** phase and in the **late** phase, each with at least **30 moves graded at either budget**. A phase with fewer moves does not decide; if neither has enough, the result is undecided.
- **Early** is reported, not decided.
- The point estimates decide; the intervals show the margin.
- **Both people's groups** are reported against the same limits, but they do not decide.
- **Scheme 1b's numbers** are reported beside, and do not decide. Scheme 2 is not required to be as stable as 1b, only to meet the rule.
- **Pass:** scheme 2 can replace 1b's drop in the training mode, as #400 plans.
- **Fail:** the grading code is not changed by this task; the numbers and what moved are reported back to #400, which decides.

## Known limits

- **The deciding sample is two bots**, as in 1b; people's moves are only reported.
- **Scheme 2 adds a search** (the position after the engine's move) for each move that is not the engine's own; at 200k and 1M those searches can disagree with each other too, so the measure includes them.
- **Stability is not correctness**, and 1M is only deeper, not the truth.
- **The class edges are the bands' edges** (5% and 10%): a drop near them can still flip.

## Results

Pending: added after the run.
