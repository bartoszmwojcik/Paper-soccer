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

Run on 2026-12-28 through `offload`, as two jobs of 3 cores each: scheme 2 on prodesk2 (90 minutes of wall time), scheme 1b on prodesk4 (77 minutes), side by side. No pod was used, so `learn/runpod-hours.csv` gains no rows.

Raw outputs in this folder:
- `{held,people,fresh}-{2,1b}-{200k,1m}.csv`: one row per graded move (the fresh games give 915 rows for their 918 complete moves);
- the `*-times-*.csv` files;
- `run-2.log` and `run-1b.log`, with the sha256 of every input and output at their ends;
- `report-held.json`, `report-people.json`, `report-fresh.json` and their printed form `report-*.txt`, from
  `learn/grading_stability.py --scheme 2 … --versus <the 1b files>`.

| file | sha256 |
|---|---|
| `held-2-200k.csv` | `11d5748bbdfbb1944f337c86fd6bc7a033807e54d8e3b867c0f0c50d4428f757` |
| `held-2-1m.csv` | `939792ed89b87fd02d5aee6b898981f762956b0081a7a02eafc37df4b85f501c` |
| `people-2-200k.csv` | `ffa58989f6640a882c3f46ea9d2c474d7773bd2399e16ba5c2791363c09fa962` |
| `people-2-1m.csv` | `97569a6d9bfd0e49790c3392f6a0cab0d734b8cc1736011f108c34363209bc20` |
| `fresh-2-200k.csv` | `212a409cb3c1648c912e15b270ce9e83ad9362390af443ec80df402fdd78aa27` |
| `fresh-2-1m.csv` | `051e180de064cea321f3c9f16a414267c247070be5878c5f6b6ea075eda83f83` |
| `held-1b-200k.csv` | `d8f61538d21800172b7c1dac5a21276f5db1d387ec6df616bd04410da8f83545` |
| `held-1b-1m.csv` | `66de2a0ef3a7b5f8fac2b6ce8957344f04bbd260981d3089bada776b890b70d1` |
| `people-1b-200k.csv` | `72956724c755c9b0723ccdac23a6e78e65a76a7b207b498c85bf1560a8030c40` |
| `people-1b-1m.csv` | `bb9d59fcabce000152176051aa8b6056e6ae91451a5c5fb42b0f763ff7dbda3b` |
| `fresh-1b-200k.csv` | `a610a0bae2624a7cde5a821f0631f55f2829f39e7abadca7cc1081408bd055bf` |
| `fresh-1b-1m.csv` | `3298898f1bc70b098b2256ca4e2e1215a6a84fe00d81f4b8c2a3024a284964aa` |

**Scheme 1b reproduces step 1b exactly.** The 1b rows of the held-out and step 1's people's games equal step 1b's committed rows in every one of step 1b's columns (1 776 rows at each budget, 0 differing); they differ as files only by the two new, empty columns `suggested,fact_suggested`. So 1b is unchanged at this commit, and the 1b numbers below for those groups are step 1b's.

### The rule's measure: held-out matches

| phase | graded at either | scheme 2 class flips | **scheme 2 share (95%)** | scheme 1b share (95%) | decides |
|---|---|---|---|---|---|
| early (k 0–9) | 0 | 0 | — | — | reported |
| middle (k 10–29) | 525 | 20 | **3.8%** (2.5–5.8) | 5.0% (3.4–7.2), 26 of 525 | holds |
| late (k 30 on) | 449 | 54 | **12.0%** (9.3–15.4) | 13.1% (10.3–16.5), 59 of 451 | holds |
| overall | 974 | 74 | 7.6% (6.1–9.4) | 8.7% (7.1–10.6), 85 of 976 | — |

**Verdict by the rule: pass.** Scheme 2's class flip share is 3.8% in the middle phase and 12.0% in the late phase, both under 20%, and so are the upper ends of their intervals. Scheme 2 is a little steadier than 1b here, in both phases.

### Reported only: the people's groups

| group | phase | graded at either | scheme 2 share (95%) | scheme 1b share (95%) | against 20% |
|---|---|---|---|---|---|
| step 1's people's games (14) | middle | 213 | 5.2% (2.9–9.0), 11 | 9.4% (6.2–14.1), 20 | both hold |
| | late | 208 / 211 | 13.9% (9.9–19.3), 29 | 14.7% (10.5–20.1), 31 | both hold |
| fresh people's games (23) | middle | 412 / 413 | 7.0% (4.9–9.9), 29 | 8.0% (5.7–11.0), 33 | both hold |
| | late | 239 | **20.9%** (16.2–26.5), 50 | **21.8%** (17.0–27.4), 52 | **both over** |

**The fresh people's games would fail the same rule in the late phase, under both schemes** (20.9% and 21.8%). They do not decide, as pre-registered, but they are the first people's moves graded since step 1, and in them the late phase is not stable enough. Scheme 2 does not cause this: 1b is worse on the same moves. On the fresh games, the people's own moves flip class 16.4% (51 of 311) under scheme 2, the bots' 8.2% (28 of 340).

### Scheme 1b → scheme 2 on the same moves

| group | budget | grade changed | class changed | class changed, middle / late |
|---|---|---|---|---|
| held-out (1 206 moves) | 200k | 89 (7.4%) | 43 (3.6%) | 9 / 34 |
| | 1M | 100 (8.3%) | 39 (3.2%) | 6 / 33 |
| step 1's people's (570) | 200k | 103 (18.1%) | 49 (8.6%) | 16 / 33 |
| | 1M | 116 (20.4%) | 55 (9.6%) | 10 / 45 |
| fresh people's (915) | 200k | 133 (14.5%) | 64 (7.0%) | 24 / 40 |
| | 1M | 113 (12.3%) | 64 (7.0%) | 23 / 41 |

No early move changes (early moves have only exact verdicts, which scheme 2 leaves alone). Most changes are in the late phase, where the searches before and after a move reach the most different depths. Both directions occur, but most class changes make a move better: the drop of 1b came from the search before the move, and the position after the engine's move often turns out no better than the one after the played move. Of the class changes, 233 make the move's class better and 64 worse (held-out 30 / 10 at 200k and 27 / 8 at 1M; step 1's people's 38 / 8 and 44 / 10; fresh 48 / 12 and 46 / 16); the other 17 move between graded and ungraded (`lost`). Examples (drop under 1b → under 2):

- held-out `20dd996449a8` k=56, 200k: blunder → best (0.336 → 0.000); k=54, 1M: blunder → best (0.352 → 0.002);
- held-out `25c733b265ab` k=54, 1M: blunder → best (0.265 → 0.004);
- people's `0d75af2cb703` k=55, both budgets: blunder → best (0.399 → 0.004); k=36, 200k: mistake → best (0.167 → 0.002);
- fresh `1720034844ad` k=43 (human, second player, played 2026-12-28; likely the game of #400, move 44), both budgets: mistake → best (0.146 → 0.000), the false alarm the issue reports;
- the other way: held-out `20dd996449a8` k=50, 200k: best → mistake (0.017 → 0.122); people's `0d75af2cb703` k=54, 1M: good → blunder (0.020 → 0.390); fresh `1720034844ad` k=52, 200k: inaccuracy → missed win (0.050 → 0.354).

The full lists of transitions and the first eight examples per budget are in `report-*.json` (`versus.changes`).

### The other measures (held-out, scheme 2 / 1b)

- **Six-grade flip share:** 13.4% / 18.0%. The finer band is steadier under scheme 2, but still too unsteady to show without "may change with depth".
- **Serious flips** (fine ↔ mistake or worse): 3.5% / 4.0% (people's games 1.9% / 1.6%, fresh 3.8% / 3.1%).
- **Graded share:** 80–81% of moves at either budget, as 1b; no held-out early move is graded.
- **Missed wins:** 1 at 200k and 5 at 1M (1b: 1 and 3); fresh games 5 and 10.
- **Only moves:** 34 / 33 / 31 at 200k / 1M / both, as 1b. Brilliant: 1 at 200k, 2 at 1M, none at both, as 1b.
- **CPU per game** (both sides, alternatives, rechecks, the ladder, and under scheme 2 the search after the engine's move):

| games | scheme 2, 200k | scheme 2, 1M | scheme 1b, 200k | scheme 1b, 1M |
|---|---|---|---|---|
| held-out matches | mean 38.9 s, max 64 s | mean 163 s, max 255 s | mean 33.5 s, max 56 s | mean 145 s, max 230 s |
| step 1's people's | mean 54.4 s, max 110 s | mean 225 s, max 445 s | mean 44.9 s, max 91 s | mean 182 s, max 352 s |
| fresh people's | mean 45.9 s, max 73 s | mean 197 s, max 282 s | mean 38.8 s, max 63 s | mean 166 s, max 248 s |

  Scheme 2 costs 12–23% more than 1b, close to the issue's "about one more position search per move that differs".

### What #400 should carry from this

1. **Scheme 2 passes the rule** on the deciding games (middle 3.8%, late 12.0%) and is at least as stable as 1b in every group and phase measured, so it can replace 1b's drop as #400 plans.
2. **The late phase of people's games is the weak spot, for both schemes.** On the 23 fresh people's games the late class flip share is 20.9% (scheme 2) and 21.8% (1b), over the 20% limit. This is not a regression of scheme 2, but it says a late-game grade of a person's move at 200k is not settled; the trainer's "may change with depth" and the deeper rung matter most there.
3. **Scheme 2 changes about 3–10% of classes** relative to 1b, mostly late, mostly by removing drops that came from the search before the move, as in the issue's move 44.

## Reproduce

```sh
# on prodesk1 as claude-admin, in the job directory
cat ~/grading-2026-12-26/games.txt held.txt | sort -u > excluded.txt
./bot-tune grade-games all-fresh.txt ~/ps/data/entries --count 1000 --exclude excluded.txt
grep -v '^bot-bot' all-fresh.txt > fresh.txt
~/offload/bin/offload --cpu 3 --mem 4G --est 3h -- ./run.sh 2    # and ./run.sh 1b in a copy of the directory
# in the repository, from this folder
for s in held people fresh; do
  python3 ../../../../learn/grading_stability.py --scheme 2 $s-2-200k.csv $s-2-1m.csv \
    --times $s-2-times-200k.csv $s-2-times-1m.csv --versus $s-1b-200k.csv $s-1b-1m.csv --json report-$s.json
done
```
