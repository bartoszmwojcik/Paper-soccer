# Better openings for level 5: measure first, then a book

- Date: 2026-12-15
- Category: bot strength
- Priority signal: medium. Measurement 2b put the cause point of level 5's losses at k = 10: lost games are measurably behind by move 10. About a third of the eventual deficit is there by then; the rest builds up later.
- Risk signal: low. A book changes only the first moves of level 5, and it is released only after a timed match.
- Routing: Next: om-backlog .ai/specs/briefs/2026-12-15-opening-book.md

## Problem

The owner wants a stronger level 5 (`search-learned-mlp`, the `it08` MLP, 1 s per move). Speed work comes first (brief `2026-12-15-faster-search.md`); the early game comes second. The research note `.ai/specs/research/2026-12-14-where-it08-loses/README.md` gives the evidence:

- **Measurement 2b.** From 30 lost games of 250k against 500k, 16 jittered replays per point: 250k's win rate is 0.298 at k = 0, 0.242 at k = 10, 0.202 at k = 20, 0.121 at k = 30 and 0.034 at k = 40, against a baseline of 0.335. The committed rule gives cause point C = 10, "early".
- **How much of the loss is early.** Of the 0.30 by which the losses fall below the baseline by k = 40, about 0.09 is gone by k = 10. A perfect opening would recover at most that part, about a third of the gap.
- **k = 0 in every measurement so far is after 4 random opening passes.** The server's games start from the empty board. Nothing has been measured from the empty board yet.
- **Extra search pays.** 2× the nodes is worth +119 Elo at 250k (measurement 1b). An opening book is extra search done in advance: it plays, in the first moves, what a much deeper search would play.

The open question is whether level 5's early moves are where the deeper search disagrees with it, and whether that disagreement is worth Elo. A book can be built only if the answer is yes.

## Agreed direction

**Principle: measure the book's value before building it.** A book stores the moves a deep search chooses. Playing the deep search live in the first moves gives the same moves, so its Elo is the book's Elo, at no build cost.

**Step 1: the ceiling (no book yet).**
- A bot spec in `bot-tune` that searches N₁ nodes for its first K moves and N nodes after, for example `search-learned-mlp:250000` with `2000000` for K = 10.
- A match from the **empty board**, both sides with the node budget jittered per move (±15%, as in measurement 2b, so the games differ): the deep-opening level 5 against plain level 5, both at 250k after move K. 400 games, both seats, fresh seeds.
- The rule is committed in a research note before the run, for example: build the book if the 95% interval's lower end is above 0 at N₁ = 8× and K = 10. A second point (K = 20, or N₁ = 32×) is run only if the first passes.
- A diagnostic run alongside: on level 5's own positions from the empty board, how often does the deep search choose another move, by k.

**Step 2: the book (only if step 1 passes).**
- Built offline on prodesk1 and hp-g6 through `offload` (no pod hours). It covers level 5's positions from the empty board for the first K moves, both seats, expanded over the opponent's likely replies.
- What counts as a "likely reply" decides the size: the replies of the bot levels, and for human games the replies humans played on the server (the server's game records, if kept).
- Stored as a file read at server start, keyed by the position's hash. Outside the book, level 5 plays as today.

**Step 3: the release.**
- A timed match: level 5 with the book against today's level 5, both on the 1 s clock, from the empty board with node jitter, 400 games. The release rule is committed before the match.

## Resolved unknowns

| Question | Answer (from the conversation) |
|----------|--------------------------------|
| Is the early game worth work? | Yes, measurement 2b "shows that it is worth looking for better openings" (owner, 2026-12-15). |
| Order against speed | Speed first, openings second; both may run in parallel (2026-12-15). |
| Compute | prodesk1 and `offload`. No pod hours. |
| Confirm S01 before the book? | Yes: a confirmation run with games that actually differ, 6–8 h on hp-g6 (owner, 2026-12-16; E50-S01b, #274). S01's +63 came from games that barely varied. |
| More time in the opening as an alternative to a book (open question 1) | Yes: opening-only extra clock is an acceptable product choice, for example more time for level 5's first K moves (owner, 2026-12-16). |
| Human games (open question 2) | Yes: the server's records of games against humans may be used to shape the book's coverage (owner, 2026-12-16). |

## Open questions for the owner

None open. Both questions below were answered on 2026-12-16 (see Resolved unknowns).

1. ~~**More time in the opening as an alternative to a book.**~~ Answered yes: opening-only extra clock is acceptable.
2. ~~**Human games.**~~ Answered yes: the server's records of human games may shape the book's coverage.

## Non-goals

- No change to the model, its features or its training. A model trained on empty-board positions is a separate, later idea (the research note's rule 1).
- No change to the clock or the move cap, unless the opening clock (open question 1, accepted 2026-12-16) is chosen over the book.
- No change to other levels.

## Known limits (state them in the record)

- Step 1 measures against level 5 itself from the empty board. Humans and other bots reach other positions; the gain may differ.
- Jitter stands in for the clock's natural variation, as in measurement 2b.
- 400 games resolve about ±35 Elo. A smaller real gain may fail step 1's rule; a second run doubles the games.

## 📋 Phasing

1. **Step 1:** the opening-budget bot spec, the committed rule, the empty-board match and the move-agreement diagnostic. Research note with the verdict.
2. **Step 2 (if step 1 passes):** the book builder, the book file and the server's lookup.
3. **Step 3:** the timed match and the release.

## Affected areas (if known)

- `tune/Main.hs`, `src/PaperSoccer/Bot.hs`: the opening-budget spec and the empty-board jittered match.
- `src/PaperSoccer/Server.hs`: the book lookup (step 2).
- `.ai/specs/research/`: the step 1 note and the release-rule note.
