# Execution plan: the opening's ceiling, confirmed with games that differ (#274, E50-S01b)

Source doc: .ai/specs/briefs/2026-12-15-opening-book.md (step 1) and .ai/specs/research/2026-12-15-opening-ceiling/README.md (S01's recommendation)
Issue: #274 (epic #266)
Depends on: E50-S01 (#267, merged in #271)
Claim-Run: e50s01b-1797402634

## Goal

Whether S01's +63 Elo for the deep opening (1M nodes for level 5's first 10
moves) holds in games that actually differ: 2 seeded random complete moves
from the empty board before the bots, a bootstrap clustered by start, the
diversity counted against S01's, by a rule committed before the match.

## Scope

- `PaperSoccer.Tournament.randomMoves` (the random part of `randomOpening`,
  unchanged behaviour); `PaperSoccer.OpeningMatch.EmptyRandom`,
  `randomStart`, `startCluster`; tests in `OpeningMatchSpec`.
- `TournamentElo.bootstrapClustered`, `clustersOf`, `eloReportClustered`;
  tests in `TournamentEloSpec`.
- `bot-tune tournament/agree --empty --random R`, `bot-tune starts`,
  `bot-tune elo --clusters FILE`.
- Research note `.ai/specs/research/2026-12-16-opening-confirmation/`
  (rule first, results after); the owner's 2026-12-16 answers in the brief;
  backlog row.

## Non-goals

No book, no server change, no change to level 5's play, the model, the clock,
the cap or other levels. No pod hours. Nothing heavy on prodesk1 (E48-S07
benchmarks; the game server is untouched).

## Risks

- Clusters (29) make the interval wide: a smaller real gain lands under rule 3
  (400 more games), stated in the rule.
- Random starts leave out level 5's own first move from the empty board;
  stated in the note's limits.

## Implementation Plan

### Phase 1: tooling

1.1 Random starts from the empty board, the clustered bootstrap, `starts`, with tests

### Phase 2: the rule

2.1 Research note with method, diversity checks and the decision rule, pushed before any game

### Phase 3: the run

3.1 The starts, the match, the diagnostic and the Elo through `offload` on hp-g6 (3 cores)
3.2 Results and verdict in the note

## Progress

> Convention: `- [ ]` pending, `- [x]` done. Append ` — <commit sha>` when a step lands. Do not rename step titles.

### Phase 1: tooling

- [x] 1.1 Random starts from the empty board, the clustered bootstrap, `starts`, with tests — dff86df

### Phase 2: the rule

- [x] 2.1 Research note with method, diversity checks and the decision rule, pushed before any game — fd2d5f0

### Phase 3: the run

- [x] 3.1 The starts, the match, the diagnostic and the Elo through `offload` on hp-g6 (3 cores) — 5.9 h, exit 0
- [x] 3.2 Results and verdict in the note — 8fd64e1
