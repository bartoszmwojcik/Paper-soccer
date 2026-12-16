# Execution plan: the opening clock at the server's budget — 4 s for level 5's first 10 moves (#278, E50-S01d)

Source doc: .ai/specs/briefs/2026-12-15-opening-book.md (step 1; the owner's answers of 2026-12-16) and .ai/specs/research/2026-12-16-opening-confirmation/README.md (S01b's last section)
Issue: #278 (epic #266)
Depends on: E50-S01b (#274, merged in #275)
Claim-Run: e50s01d-1797441326

## Goal

Whether 2M nodes (about 4 s on the server) for level 5's first 10 own moves win against plain level 5 at 500k (about 1 s), in 400 games from 3 random moves, by a rule committed before the first game.

## Scope

- Research note `.ai/specs/research/2026-12-16-opening-clock4/` (rule first, results after), `oc.sh`, `classes.py` (S01b's), the outputs.
- Backlog row E50-S01d.

## Non-goals

No code change, no book, no clock change on the server, no deploy, no change to level 5's play, the model, the cap or other levels. No pod hours. Nothing heavy on prodesk1.

## Risks

- The transfer from node budgets to the clock rests on the server's node rate; S01c's note reads it differently. The note explains the like-for-like measure and the run calibrates it.
- 400 games resolve about ±35 Elo; a smaller real gain lands under rule 2.

## Implementation Plan

### Phase 1: the rule

1.1 Research note with method, seeds, validity checks and the decision rule, pushed before any game

### Phase 2: the run

2.1 The starts, the match, the Elo, the calibration and the diagnostic through `offload` on hp-g6 (3 cores)
2.2 Results and verdict in the note

## Progress

> Convention: `- [ ]` pending, `- [x]` done. Append ` — <commit sha>` when a step lands. Do not rename step titles.

### Phase 1: the rule

- [x] 1.1 Research note with method, seeds, validity checks and the decision rule, pushed before any game — 1f1e3fe

### Phase 2: the run

- [x] 2.1 The starts, the match, the Elo, the calibration and the diagnostic through `offload` on hp-g6 (3 cores) — 4.1 h, exit 0
- [x] 2.2 Results and verdict in the note — 3612fe5
