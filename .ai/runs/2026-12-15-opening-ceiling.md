# Execution plan: the opening's ceiling (#267, E50-S01)

Source doc: .ai/specs/briefs/2026-12-15-opening-book.md (PR #251, step 1)
Issue: #267 (epic #266)
Depends on: none
Claim-Run: e50s01-1797359935

## Goal

Whether level 5 with a deeper search in its own first 10 moves beats plain
level 5 in games from the empty board, by a decision rule committed before the
match; and how often the deeper search chooses another move on level 5's
early empty-board positions.

## Scope

- `PaperSoccer.OpeningMatch`: the opening budget `SEARCH+open:K:N1`, games
  from the empty board with each move's node budget jittered from a seed per
  game and move, the move-agreement helpers; tests in `OpeningMatchSpec`.
- `bot-tune tournament --empty --jitter J` (and `+open` levels);
  `bot-tune agree`, the diagnostic.
- Research note `.ai/specs/research/2026-12-15-opening-ceiling/README.md`:
  design and rule first, results after the run.

## Non-goals

No book, no server change, no change to level 5's play, the model, the clock,
the cap or other levels. No pod hours. Nothing heavy on prodesk1 while E48's
benchmarks run there.

## Risks

- Cost: 2M nodes from the empty board is far slower than estimated (first
  move up to 200 s); N1 set to 1M after calibration, recorded in the note
  before the run.
- Correlated games from the empty board: only the jitter makes a seat's games
  differ; stated in the note's limits.

## Implementation Plan

### Phase 1: tooling

1.1 Opening budget, empty-board jittered games and `bot-tune agree`, with tests

### Phase 2: the rule

2.1 Research note with method, cost and the decision rule, pushed before any result

### Phase 3: the run

3.1 The match and the diagnostic through `offload` on hp-g6 (3 cores)
3.2 Results and verdict in the note

## Progress

> Convention: `- [ ]` pending, `- [x]` done. Append ` — <commit sha>` when a step lands. Do not rename step titles.

### Phase 1: tooling

- [x] 1.1 Opening budget, empty-board jittered games and `bot-tune agree`, with tests — dae9d4e

### Phase 2: the rule

- [x] 2.1 Research note with method, cost and the decision rule, pushed before any result — 1d9f240

### Phase 3: the run

- [x] 3.1 The match and the diagnostic through `offload` on hp-g6 (3 cores) — 8.2 h, exit 0
- [x] 3.2 Results and verdict in the note — 79194af
