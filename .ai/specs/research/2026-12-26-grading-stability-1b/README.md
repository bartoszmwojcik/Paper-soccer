# Training mode, step 1b: the redesigned grading on held-out games

Research note for step 1b of the training mode. Step 1 (`.ai/specs/research/2026-12-26-grading-stability/`, brief `.ai/specs/briefs/2026-12-26-training-mode-grading-stability.md`) failed its rule: grades flipped 23.2% (middle) and 23.4% (late) between 200 000 and 1 000 000 nodes. The brief says the grading design then changes before any spec. Step 1b measures one redesign, drawn from step 1's findings, on games step 1 did not see. Nothing in the engine's play, the API, the wire format or the UI changes.

The sections up to **Decision rule** were committed before the run. **Results** was added after it.

## Question

Does the redesigned grading hold between 200k and 1M nodes on fresh games? That is: does the **class** of a move (fine, inaccuracy, mistake or worse) stay the same in the middle and late phases?

## What changed from step 1, and why

Each change answers a finding of step 1. Step 1 found these on its own 30 games, so they are tested here on others.

| change | step 1 finding |
|---|---|
| **A flip is a change of class**, over three classes: fine (best, good), inaccuracy, and mistake or worse (mistake, blunder, missed win). The trainer may still show the finer grade, marked "may change with depth". | 127 of 226 flips were best ↔ good. Counted by class, the flip shares were 0% / 7.9% / 13.1%. |
| **Early moves (k 0–9) get only exact verdicts** (proven missed win, exact blunder). An early move with only an evaluation verdict is ungraded. | Early the win chance is within 1.2 points of 50% on average: a coin, stable because it says nothing. |
| **A missed win must be proven or clear.** When the position after the move is not proven, it is solved again at the full budget N. A proven win there makes the move best; a proven loss makes it an exact missed win. With no proof, the move is a missed win (not exact) only when the win chance drops by 20% or more; otherwise it gets the drop's band. | 6 of 8 missed wins at 200k still had a win chance of 0.94–0.99 after the move. |
| **An only move compares search with search:** the search's own chance before the move against the search's best alternative, not a solver proof against a heuristic. No only-move test when the move list was cut by the safety cap. | Two only moves compared a proof of 1 with alternatives at 0.48. |
| **Brilliant:** an only move that the public level 4 (`search-access:200000`) does not find. | With the step 1 ladder (level 4 and `it08` at 20k), nothing was brilliant. |

Everything else is step 1's: the bands (best ≤ 2% or the search's move, good < 5%, inaccuracy < 10%, mistake < 20%, blunder from 20%), the search of `it08` with an empty table per position, the solver at N / 5 before each move, already lost, the phases (early k 0–9, middle 10–29, late 30 on), and the ladder (`ab2`, `ab4`, `ab-retreat4`, `search-access:200000`, `it08` at 20 000 nodes). `bot-tune grade --scheme 1` still gives step 1's rows; `--scheme 1b` (`PaperSoccer.Grading.Scheme1b`) gives these.

## Method

### Games

- **Held-out, deciding:** 30 stored matches of `ab-phase:4` against `search-learned-mlp` from the server's records, none used in step 1. They were chosen by `bot-tune grade-games held.txt ~/ps/data/entries --count 30 --exclude <step 1's games.txt>`, in the same sha256 order and seat alternation as step 1. They have 1 326 complete moves; 1 206 are graded after the seeded openings (4 moves each).
- **People's games, reported only:** step 1's 14 people's games (`people.txt`, the people's lines of step 1's `games.txt`), graded again under 1b. They shaped the redesign, so they cannot decide it. There are no newer people's games in the records (271 records on 2026-12-26).
- **A limit:** the deciding games are bot moves only, half of them `ab-phase:4`'s. People's moves are seen only in the reported group.

| file | sha256 |
|---|---|
| `held.txt` (kept on prodesk1, as step 1's) | `c33809e89f5f3c0e51fd42f85d48b37ff382c686b5da1eaadffdd83ce763b281` |
| `people.txt` (kept on prodesk1) | `737cc41680b6993faeff3fd13a8a95c0a80e61cd38d5b7a6a8acdc7f7b017139` |
| `it08.json` | `ea444d71d3941fce25bd5b332422ef1d58520a403c8d546c6dfe2347d6ad284a` |

| held-out id | complete moves |
|---|---|
| 205eb9b140f8 | 28 |
| 1c31ecc080b3 | 65 |
| 20dd996449a8 | 64 |
| 1ea630157b95 | 25 |
| 225d9dec80df | 22 |
| 27b74665a2d9 | 35 |
| 25c733b265ab | 61 |
| 28755f96d307 | 63 |
| 26f2e0cbc9d5 | 28 |
| 2914faaeb012 | 23 |
| 2876ab76527d | 57 |
| 29b7fd7fac9a | 23 |
| 28f37e9ad7aa | 59 |
| 2b096a3643f0 | 63 |
| 31a78ad38802 | 61 |
| 2d0a5056f345 | 64 |
| 397846faeacb | 60 |
| 2f3d8f4c8a96 | 29 |
| 3f2622f778b3 | 20 |
| 31f687094ba0 | 62 |
| 3fb528c4ce91 | 53 |
| 327872ae2c66 | 58 |
| 440f75286e2e | 62 |
| 33d29e4a4410 | 33 |
| 448f4012527c | 26 |
| 41bdec49bbdd | 37 |
| 47e995f9c87e | 18 |
| 41ef15550f6d | 35 |
| 52077c28ea42 | 55 |
| 4940ff6f988a | 37 |

Every held-out game is graded from move 4.

### Run

`run.sh` (this folder) runs `bot-tune grade --scheme 1b` on `held.txt` and on `people.txt`, at 200 000 and at 1 000 000 nodes. It goes through `offload` with 3 cores and no pod, so `learn/runpod-hours.csv` gains no rows. The cost is about 50 minutes, by step 1's 38 s and 157 s per game. Each output's sha256 is the checksum of its run.

### Measures

From `learn/grading_stability.py --scheme 1b`, per phase and overall:

- **Class flip share:** moves whose class differs between the two budgets, over moves graded (1b) at either budget. A move graded at one budget and ungraded at the other (`lost`, or early without an exact verdict) is a flip. Each share has a 95% Wilson interval.
- Reported only:
  - the six-grade flip share;
  - **serious flips** (fine at one budget, mistake or worse at the other);
  - the graded share;
  - missed wins, only moves and brilliant moves at each budget and at both;
  - CPU seconds per game.

## Decision rule

Committed before the run.

- **Pass** when, on the **held-out matches**, the class flip share is **at most 20%** in the **middle** phase and in the **late** phase, each with at least **30 moves graded at either budget**. A phase with fewer moves does not decide. If neither phase has enough, the result is undecided.
- **Early** is reported, not decided: under 1b it holds only exact verdicts, which are few.
- The point estimates decide; the intervals show the margin.
- **The people's games** are reported against the same limits, but they do not decide.
- **Pass:** step 2 follows, the wasm feasibility test, then the training-mode spec. The spec takes scheme 1b's verdicts and shows the finer band as provisional.
- **Fail:** evaluation verdicts are dropped. The training mode would show only exact facts (proven wins and losses, missed wins, exact blunders, already lost) and the engine's line, and step 2 is reconsidered on that basis.

## Known limits

- **No fresh people's moves.** The deciding sample is two bots. People make different mistakes, likely larger and easier to grade, so the reported people's group is the check on that.
- **Step 1's limits still apply:** stability is not correctness, and 1M is only "deeper", not the truth.
- **The class edges are the bands' edges.** A drop near 5% or 10% can still flip class.
- **The missed-win recheck solves at the full budget**, which is the most expensive single part of 1b where it fires.

## Results

Run on 2026-12-26 through `offload`, which kept the job on prodesk1 (3 cores): 50 minutes of wall time in all. No pod was used, so `learn/runpod-hours.csv` gains no rows.

Raw outputs in this folder:
- `held-200k.csv`, `held-1m.csv`, `people-200k.csv`, `people-1m.csv`: one row per move, with no moves;
- the `*-times-*.csv` files;
- `run.log`;
- `report-held.json`, `report-people.json`, from `learn/grading_stability.py --scheme 1b`.

| file | sha256 |
|---|---|
| `bot-tune` (built from 2a169cd; 6965c46 changed only Python) | `895306bbbe31c2e7c16a71fbcd9c49f5a915d0a13df8d32f08ea1ade05f39319` |
| `held-200k.csv` | `e7f02347a2207859e2b0e8dd173594c5c748b3f8903f1c5166e07aa6ea76da35` |
| `held-1m.csv` | `f00bbdf78b2afd14d358d8734f892175cb863f73d745ff10c8497e716e60be27` |
| `people-200k.csv` | `643f1b97f0c705e9abd211328eb1a0e55872994159e6a19dc0f9993039163cb9` |
| `people-1m.csv` | `79aa3b5887d458b11423d54a2614dc58bb417cba60420a05c038190cefe128a5` |

### The rule's measure: held-out matches

| phase | moves | graded at either | class flips | class flip share (95%) | decides |
|---|---|---|---|---|---|
| early (k 0–9) | 180 | 0 | 0 | — | reported |
| middle (k 10–29) | 542 | 525 | 26 | **5.0%** (3.4–7.2) | holds |
| late (k 30 on) | 484 | 451 | 59 | **13.1%** (10.3–16.5) | holds |
| overall | 1 206 | 976 | 85 | 8.7% (7.1–10.6) | — |

**Verdict by the rule: pass.** Both deciding phases are under 20%, and so are the upper ends of their intervals. As the rule says, step 2 (the wasm feasibility test) follows, and then the training-mode spec, which takes scheme 1b's verdicts and shows the finer band as provisional.

### Reported only: people's games (step 1's, graded again under 1b)

| phase | graded at either | class flip share (95%) |
|---|---|---|
| early | 2 | 0.0% |
| middle | 213 | 9.4% (6.2–14.1) |
| late | 211 | 14.7% (10.5–20.1) |
| people's own moves (346) | 260 | 9.6% (6.6–13.8) |

They would pass the same rule too. Their late interval just touches 20%, and these games shaped the redesign, so they confirm the result but do not decide it.

### The other measures (held-out, 200k / 1M)

- **Fine grades still move:** the six-grade flip share is 18.0% overall (middle 14.3%, late 22.4%). About half of it (8.7% of the 18.0%) changes class; the rest stays within one, as best ↔ good or mistake ↔ blunder. So the finer band must be shown as provisional, as planned.
- **Serious flips** (fine at one budget, mistake or worse at the other): 4.0% overall, 2.3% middle, 6.0% late. In people's games: 1.6%.
- **Graded share:** 81% of moves at either budget. Early, no held-out move got an exact verdict, so the early phase shows no grades; in people's games, 2 of 138 early moves did. Middle and late, 92–97% of moves are graded.
- **Missed wins:** 1 at 200k and 3 at 1M (people's games: 2 and 2), against step 1's 8. The recheck removed the "still winning, just unproven" cases.
- **Only moves:** 34 at 200k, 33 at 1M, 31 at both (agreement 31 of 36).
- **Brilliant** (an only move level 4 misses): 1 at 200k and 2 at 1M, none at both. Too rare and too unstable to show as a verdict yet. A training mode could leave it out, or show it only when both budgets agree.
- **CPU per game** (one prodesk1 core, both sides, with alternatives, rechecks and the ladder):

| games | 200 000 nodes | 1 000 000 nodes |
|---|---|---|
| held-out matches | mean 33.9 s, max 56 s | mean 146 s, max 232 s |
| people's games | mean 45.3 s, max 93 s | mean 183 s, max 355 s |

  Scheme 1b's rechecks cost little: per move, 0.84 s and 3.63 s on the matches, against step 1's 1.00 s and 4.16 s on its own mix of games.

### What the spec should carry from this

1. **Grade by class, show the band as provisional.** A class holds from 200k to 1M for 87–95% of graded moves. Best versus good does not hold, so it should be shown as "may change with depth", or deepened live as the brief plans.
2. **No evaluation verdicts in the first ten moves,** only proofs, and those are rare. The opening needs its own treatment (the line only, or the book), not a grade.
3. **Missed win only when proven or clear,** as in 1b.
4. **Brilliant is not ready.** Drop it from the first version, or require both budgets to agree.
5. **Cost:** a review after the game costs about half a core-minute at 200k and 2.5–3 core-minutes at 1M on prodesk1. Step 2 decides where that runs.

### Review notes: reading the raw rows

Found in the PR's review, after the run. They do not change any number above.

- **The `brilliant` column of the CSVs follows scheme 1** (neither deciding rung finds the move), so it is 0 in all four files. The 1b brilliant (level 4 misses it) is computed by `learn/grading_stability.py` from the `rungs` column (the fourth digit), and the numbers above use it.
- **`fact_after` is the fact before the 1b recheck.** A missed win proven by the recheck would read `fact_after=-` with `exact=1`. None of the committed rows is such a case: all five missed wins are unproven, with drops of 20% or more.

## Reproduce

```sh
# on prodesk1 as claude-admin
./bot-tune grade-games held.txt ~/ps/data/entries --count 30 --exclude ~/grading-2026-12-26/games.txt
grep -v '^bot-bot' ~/grading-2026-12-26/games.txt > people.txt
ssh prodesk1-claude 'cd <job dir> && ~/offload/bin/offload --cpu 3 --mem 2G --est 60m -- ./run.sh'
python3 learn/grading_stability.py --scheme 1b held-200k.csv held-1m.csv \
  --times held-times-200k.csv held-times-1m.csv --json report-held.json
python3 learn/grading_stability.py --scheme 1b people-200k.csv people-1m.csv \
  --times people-times-200k.csv people-times-1m.csv --json report-people.json
```
