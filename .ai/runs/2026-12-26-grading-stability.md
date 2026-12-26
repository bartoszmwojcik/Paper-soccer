# Execution plan: grading stability between 200k and 1M nodes

- Date: 2026-12-26
- Source doc: `.ai/specs/briefs/2026-12-26-training-mode-grading-stability.md` (training mode, step 1)
- Branch: `feat/grading-stability`
- Engine: om-auto-create-pr (steps: 8, --loop: no)

## Goal

Measure, on about 30 stored games, how often a move's training-mode grade flips between the level-5 search at 200 000 and at 1 000 000 nodes, and decide by a rule committed before the run whether the grading design survives (step 2, the wasm test, follows) or must change first.

## Scope

- A pure grading module, `PaperSoccer.Grading`: the verdicts of the brief's "Resolved unknowns" (best, good, inaccuracy, mistake, blunder, missed win, already lost, only move, brilliant) from the search of `it08`, the solver and the bot ladder, at a fixed node budget, with an empty transposition table per position.
- One exported helper in `PaperSoccer.Search`, `iterationsAmong` (the deepening over a given root move list), with `iterations` defined through it: no change in play, guarded by the existing bench checksums and a new equality test.
- Two offline `bot-tune` commands: `grade-games` (the games file from the server's records) and `grade` (per-move grades at one budget, plus a separate timings file).
- `learn/grading_stability.py` (stdlib only) with tests: the measures and the verdict by the rule.
- The research note `.ai/specs/research/2026-12-26-grading-stability/`: method and decision rule committed before the run, then results and how to reproduce.

## Non-goals

- No training-mode spec, UI, API or wire-format change; level 5's play is unchanged.
- No wasm build, no pod hours (`learn/runpod-hours.csv` gains no rows), no calibration fit, no threshold tuning beyond reporting.
- No worded explanations.
- People's moves are not committed: the games file stays on prodesk1 and the job hosts (the precedent of `humans.txt` in the opening-book note); the note records sha256 sums.

## Decisions taken from the code (documented in the note)

- **Games.** All finished people's games in the records with at least one complete move: `game-*` (a person against a bot) and `pvp-*` (two people), 14 today. The rest, up to 30, are stored bot matches `ab-phase:4` against `search-learned-mlp` from the same records (`match-*`), half per seat, chosen by sha256 order. The brief allows self-play as a filler; stored bot matches are preferred because level 5 grading its own self-play would mostly grade itself "best", while `ab-phase:4` makes real mistakes. Recorded in the note.
- **Win chance after a move** is one minus the next position's win chance for the opponent, so each position is searched once per budget.
- **Solver** cap: a fifth of the budget (`Bot.solverShare`, as the former level `master`).
- **Ladder for brilliant:** `ab2`, `ab4`, `ab-retreat4`, `search-access:200000` and `it08` at 20 000 nodes, fixed seed; brilliant when neither of the last two finds the move.

## Risks

- Compute: about 3 core-hours at 1M and 1 at 200k (step 0's 4.6 and 1.2 core-seconds per position), through `offload`.
- Few people's games (14); the bot matches dominate the sample. Reported per source.
- `iterationsAmong` touches the search: equality test plus the bench reference checksums in `cabal test` guard it.

## Implementation Plan

### Phase 1: Tooling

- 1.1 `Search.iterationsAmong`, `iterations` through it, with an equality test.
- 1.2 `PaperSoccer.Grading`: verdicts and per-game grading, with `GradingSpec`.
- 1.3 `bot-tune grade-games` and `bot-tune grade`.
- 1.4 `learn/grading_stability.py` with `learn/test_grading_stability.py`.

### Phase 2: Decision rule before the run

- 2.1 Research note: question, method, phases, measures and decision rule.

### Phase 3: Run and results

- 3.1 Extract the games and run `grade` at 200k and 1M through `offload`; commit the outputs.
- 3.2 Results and verdict in the note; `docs/engine.md` mention of the tool.
- 3.3 Full validation gate.

## Progress

PR: #347

> Convention: `- [ ]` pending, `- [x]` done. Append ` — <commit sha>` when a step lands. Do not rename step titles.

### Phase 1: Tooling

- [x] 1.1 Search.iterationsAmong with an equality test — 4041a1c
- [x] 1.2 PaperSoccer.Grading with GradingSpec — f05fa49
- [x] 1.3 bot-tune grade-games and grade — ed27131
- [x] 1.4 learn/grading_stability.py with tests — 1194cf4

### Phase 2: Decision rule before the run

- [x] 2.1 Research note with method and decision rule — 15b3264

### Phase 3: Run and results

- [x] 3.1 Extract games and run grade at 200k and 1M — 5d27bab
- [x] 3.2 Results and verdict in the note — 5d27bab
- [x] 3.3 Full validation gate — 5d27bab
