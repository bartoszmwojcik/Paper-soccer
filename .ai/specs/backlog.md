# Backlogs

## .ai/specs/product-brief.md
Backlog source: .ai/specs/product-brief.md
Last filed: 2026-11-27

Not recorded locally; the tracker is the authority (E01–E05, #4–#19). Reserved epic ids: E01–E05.

## .ai/specs/2026-11-28-stronger-bot-level.md
Backlog source: .ai/specs/2026-11-28-stronger-bot-level.md
Last filed: 2026-11-28

| Id | Issue | Title | Epic / story | Depends on | Adopted |
|---|---|---|---|---|---|
| E06 | #27 | Measure bot strength: a tactical suite and a ladder | — | — | no |
| E06-S01 | #31 | The owner can run a tactical suite of trap positions and see a pass rate per level | #27 | — | no |
| E06-S02 | #32 | The owner can run a seeded round robin and see a win matrix and Elo per level | #27 | E06-S01 | no |
| E07 | #28 | A budget-bounded search and the `strong` level | — | — | no |
| E07-S01 | #33 | The new search finds forced wins and sees one-move traps, with no static beam and no move cap | #28 | E06-S01 | no |
| E07-S01-T01 | #41 | Incremental Zobrist hash in `Bitboard` | #33 | — | no |
| E07-S01-T02 | #42 | Full complete-move generator keyed by the hash | #33 | E07-S01-T01 | no |
| E07-S01-T03 | #43 | Negamax PVS with iterative deepening, transposition table, ordering and late-move reductions | #33 | E07-S01-T02 | no |
| E07-S02 | #34 | While the bot thinks in one game, other games answer at once | #28 | — | no |
| E07-S03 | #35 | A player can pick `strong` (up to 1 s per move) and sees its hint and the thinking indicator | #28 | E07-S01, E07-S02 | no |
| E07-S04 | #36 | `mcts` moves to 10 000 iterations only when measured stronger | #28 | E06-S02, E07-S03 | no |
| E08 | #29 | A trap-aware evaluation | — | — | no |
| E08-S01 | #37 | The search evaluates mobility, reply quality, stuck risk, goal-area density and tempo | #29 | E07-S03 | no |
| E08-S02 | #38 | Weights tuned by self-play beat the hand-picked ones | #29 | E08-S01 | no |
| E09 | #30 | An endgame solver and the `master` level | — | — | no |
| E09-S01 | #39 | The solver proves forced results in dense endgames and never returns a wrong proof | #30 | E08-S01 | no |
| E09-S02 | #40 | A player can pick `master` (up to 5 s per move), which beats `strong` and passes the whole tactical suite | #30 | E09-S01, E08-S02 | no |
