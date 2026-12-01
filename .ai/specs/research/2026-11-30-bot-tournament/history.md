# Earlier bot-strength research, by study

One table per study, from E06 to the tournament of 2026-11-30 (spec `.ai/specs/2026-11-30-tournament-and-search-access.md`, R2). Nothing was re-measured here and no verdict is changed. Each study had its own panel and seeds, so **numbers from different tables are not on one scale**; only the tournament puts bots on one (`README.md`).

## How to read the tables

- All matches are on 10×8, with colours alternating and four seeded random opening passes. "A vs B: 15 of 20" counts A's wins.
- **†** marks a result measured on seeds that also chose the candidate: they were used to pick it among variants, to set or keep its parameters, to place it as a level, or (for the evaluation weights) to fit it. Read such a result as optimistic.
- **‡** marks a measurement whose seeds the sources do not record, so it cannot be checked whether they chose anything.
- "Seeds 1–N" comes from the cited section, or, where the section gives only a game count, from the tool or test that ran it: `bot-tune match` and `bot-tune trace` start at seed 1 unless `--first` is given (`tune/Main.hs`), and `test/BotSpec.hs` plays seeds 1–20 or 1–40.
- Sources: "engine, *X*" is the section *X* of `docs/engine.md`. A spec is named by its file under `.ai/specs/`.

## E06: measuring strength

Question: can "stronger" be a number, and is `mcts` at 10 000 iterations worth adopting over 3000?
Sources: engine, *Bot (R11)* and *Measuring strength (E06)*; `2026-11-28-stronger-bot-level.md`; PR #45.

| panel | seeds | games | result | verdict |
|---|---|---|---|---|
| `ab4` vs `ab2` | 1–20 | 20 | 16 of 20 | ordering holds |
| `mcts` vs `ab4` | 1–20 | 20 | 11 of 20 | ordering holds, slim margin |
| `mcts:10000` vs `mcts` (3000) | 1–40 | 40 | 27 of 40; 1602 ms per move (max 13 990) against 523 ms (max 8999) | clears the strength bar (26 of 40), fails the time bar (under 1 s): **not adopted** (decided in E07) |
| tactical suite: `ab2`, `ab4`, `mcts` | — | 44 cases | 2 of 44 each | recorded, not asserted; most cases were mined from these bots' own mistakes (PR #45) |

## E07–E09: the search, the trap-aware evaluation, the solver

Question: do a budget-bounded search (`strong`), a trap-aware evaluation and an endgame solver (`master`) beat what came before?
Sources: engine, *Bot (R11)*, *The search (`strong`, E07)*, *The evaluation (E08)*, *The endgame solver and `master` (E09)*; PR #49.

The fitted weights come from `bot-tune fit --seeds 240`: self-play of `search-hand:20000` on seeds 1–240, which contain the seeds of the series below (`tune/Main.hs`, `fit`). Those series also decided that the fitted weights are used.

| panel | seeds | games | result | verdict |
|---|---|---|---|---|
| `strong` (200 000 nodes) vs `mcts`, the gate | 1–20 † | 20 | 15 of 20 | `strong` is above `mcts` |
| `strong` vs `mcts`, longer run | 1–40 † | 40 | 33 of 40 | confirms the gate |
| `strong` vs `mcts` under the clock (`--timed`) | 1–8 † | 8 | 7 of 8; 921 ms per move, max 1142 | within 1 s plus 20% |
| fitted weights vs the old evaluation, 20 000 nodes | 1–40 † | 40 | 25 of 40 | fitted weights kept |
| fitted vs hand-picked weights, 20 000 nodes | 1–40 † | 40 | 25 of 40 | fitted weights kept |
| `strong` (fitted) vs the same search with the old evaluation, 200 000 nodes | 1–20 † | 20 | 14 of 20; 0.80 against 0.77 s per move | fitted weights kept |
| scaled gate pair `master:200000` vs `search:40000` | 1–40 | 40 | 27 of 40 (25 of 40 before the solver was limited to 40 or more drawn segments) | `master` is above `strong` |
| `master:200000` vs `search:200000` (equal budget) | 1–20 | 20 | 10 of 20 | the solver is neutral at equal budget; `master`'s edge is its budget |
| tactical suite: `strong` | — | 44 cases | 43 at 200 000 nodes, 41 at 60 000; fitted and hand-picked weights 43 each | meets R11c (90%) |
| tactical suite: `master` (1 000 000 nodes) | — | 44 cases | 44 of 44 | passes the whole suite |

## E10–E12 and #60: the retreat evaluation

Question: is a bot that keeps the ball near its own goal, but never concedes when it can avoid it, any good? Then (#60): where does `ab-retreat:4` go among the public levels?
Sources: engine, *Retreat evaluation (experiment, E10–E12)* and *Promotion: `ab-retreat4` (issue #60)*; `2026-11-28-retreat-evaluation-experiment.md`.

**E12** (2026-11-28):

| panel | seeds | games | result | verdict |
|---|---|---|---|---|
| `ab-retreat:4` vs `ab4` | 1–20 † | 20 | 15 of 20 | beats its progress twin: promotion follow-up (#60) |
| `ab-retreat:4` vs `ab2` | 1–20 † | 20 | 14 of 20 | |
| `ab-retreat:4` vs `mcts` (3000) | 1–20 † | 20 | 14 of 20 | |
| `ab-retreat:4` vs `strong` | 1–20 † | 20 | 8 of 20 | between `mcts` and `strong` |
| `mcts-retreat:5000` vs `mcts:5000` | 1–20 | 20 | 8 of 20 | retreat does not help MCTS: stays offline |
| `mcts-retreat:5000` vs `mcts` (3000) | 1–20 | 20 | 8 of 20 | |
| tactical suite | — | 44 cases | `ab-retreat:4` 42, `mcts-retreat:5000` 40, `ab4` 2, `mcts:5000` 2 | |
| ablation (not committed): progress + guard vs `ab4` | ‡ | 20 | 12 of 20; 40 of 44 tactical cases | the guard carries most of the tactical gain |
| ablation: retreat without the guard vs `ab4` | ‡ | 20 | 5 of 20; 14 tactical cases | the sign flip alone is weaker |
| ablation: retreat + guard vs progress + guard | ‡ | 20 | 14 of 20 | with the guard, the sign flip adds strength |

**#60** (2026-11-29, re-measured at 40 games):

| panel | seeds | games | result | verdict |
|---|---|---|---|---|
| `ab-retreat:4` vs `mcts` (3000) | 1–40 † | 40 | 26 of 40 | above `mcts` |
| `strong` vs `ab-retreat:4` | 1–40 † | 40 | `strong` 23 of 40 | below `strong`, by a slim margin: **public level `ab-retreat4`**, then rank 4; the gate pair needs only "more than half" (owner, PR #62) |

## The evaluation analysis of 2026-11-29 (`trap-g`, `zero-g`)

Question: why does retreat win, and where does it lose? `zero-g` is the guard-only bot (now `ab-guard:D`), `trap-g` the trap-aware evaluation with the guard (now `ab-trap:D`).
Sources: `2026-11-29-phase-aware-and-safe-retreat-bots.md` (*Problem Statement*, Q2); `2026-11-29-creator-mode-bot-catalogue.md` (P2); engine, *`ab-trap:D` and `ab-guard:D` (E13-S01)*. The analysis itself and its harness are not in the repo, and its seeds are not recorded.

| panel | seeds | games | result | verdict |
|---|---|---|---|---|
| retreat vs `zero-g`, depth 2, 3 and 4 | ‡ | 100 | 64 of 100 | a static position term works only as a proxy |
| progress vs `zero-g`, depth 2, 3 and 4 | ‡ | 60 | 27 of 60 | |
| `zero-g` self-play: predicting the result from the free points in each half | ‡ | not recorded | nothing before move ~20; AUC 0.83 at moves 30–40, 0.96 at 40–50 | the right sign of the ball-position term depends on the phase (led to candidate A) |
| `tapT`, T = 100 and T = 140, vs pure retreat | ‡ | 60 each | 46 of 60 and 50 of 60 | exploits retreat |
| `tapT`, T = 100 and T = 140, vs `strong` (`ab-retreat:4` for comparison) | ‡ | 40 each | 11 and 14 of 40 (retreat 17 of 40) | more than it gains strength |
| retreat's wins–losses, games under 30 moves: vs progress, `ab4`, `trap-g` | ‡ | 9, 8, 20 | 0–9, 0–8, 2–18 | loses short games through own goals, getting stuck and traps near its goal (led to candidate B) |
| retreat's wins–losses, games of 45 moves or more: same opponents | ‡ | 31, 31, 31 | 31–0, 30–1, 27–4 | wins long games |
| reachable end points of the side to move, as an evaluation, vs `zero-g` | ‡ | 60 | 41 of 60 | strongest single feature (became A's escape terms) |
| `ab-retreat:4` vs `ab4` | ‡ | 100 | 76 of 100 | supports the order `ab4` < `ab-retreat4` |
| `ab-retreat:5` vs `ab-retreat:4` | ‡ | 40 | 21 of 40 | depth 5 is a separate track |
| `ab-retreat:5` vs `trap-g` | ‡ | 40 | 18 of 40; short games 0–14 | about 5× the time per move, does not fix the short-game losses |

## E17–E19: the phase-aware and the safe retreat candidates

Question: does A (`ab-phase`, a phase-aware evaluation) or B (`ab-retreat-safe`, a stuck-trap filter) fix `ab-retreat4`'s weaknesses?
Sources: engine, *Two follow-ups* and *The battle test (E19, 2026-11-30)*; `2026-11-29-phase-aware-and-safe-retreat-bots.md`. A prototype screening of 2026-11-29 (temporary `x:` ids, 40 and 60 games, seeds ‡) ranked the candidates the same way.

**Screening** (one game per seed; `ab-retreat:4` on seeds 1–40, the other three on 1–20; all rows † as they chose the variant):

| candidate | vs `ab-retreat:4` (40) | vs `mcts` (20) | vs `ab-trap:4` (20) | vs `strong` (20) | verdict |
|---|---|---|---|---|---|
| A, T = 120 + escape (`ab-phase:4`) † | 34 | 14 | 13 | 11 | goes to the decision |
| A, T = 100 (`ab-phase-t100:4`) † | 32 | 15 | 4 | 7 | only exploits retreat; dropped |
| B, root only (`ab-retreat-safe-root:4`) † | 22 | 17 | 14 | 9 | goes to the decision |
| B, r = 3 (`ab-retreat-safe:4`) † | 22 | 17 | 14 | 8 | the same games in three of four matches at about twice the time; dropped |
| baseline `ab-retreat:4` | — | 14 | 10 | 8 | |

**Decision.** The totals **include the screening seeds**. The last column is the part on seeds that did not screen, derived here by subtracting the screening row from the total.

| panel | seeds | games | result | verdict | on non-screening seeds (derived) |
|---|---|---|---|---|---|
| `ab-phase:4` vs `ab-retreat:4` | 1–100 † | 100 | 85 | **A accepted** (more than 55) | 51 of 60 (seeds 41–100) |
| `ab-phase:4` vs `strong` | 1–60 † | 60 | 33 (baseline 25) | better, within the noise | 22 of 40 (21–60) |
| `ab-phase:4` vs `mcts` | 1–40 † | 40 | 29 (baseline 26) | better, within the noise | 15 of 20 (21–40) |
| `ab-phase:4` vs `ab-trap:4` | 1–20 † | 20 | 13 | the screening games only | — |
| `ab-retreat-safe-root:4` vs `ab-retreat:4` | 1–100 † | 100 | 54 | **B rejected** (not more than 55) | 32 of 60 (41–100) |
| `ab-retreat-safe-root:4` vs `strong` | 1–60 † | 60 | 29 (baseline 25) | within the noise | 20 of 40 (21–60) |
| `ab-retreat-safe-root:4` vs `mcts` | 1–40 † | 40 | 30 (baseline 26) | within the noise | 13 of 20 (21–40) |
| `ab-retreat-safe-root:4` vs `ab-trap:4` | 1–40 † | 40 | 27 (baseline 20) | a little better | 13 of 20 (21–40) |
| T4: B's losses under 30 moves vs `ab-trap:4` | 1–40 † | 40 | lost all 11 short games (baseline lost all 13) | **T4 fails**: not halved | |
| tactical suite | — | 44 cases | both safe variants 44, `ab-retreat:4` 42 | B's fix is real but rare | |

- A, `ab-phase:4`: about 0.3 s per move, slowest 19 s; joined the catalogue (experiment). Not measured: T = 140, and T = 120 without the escape terms.
- B stays an offline id.

## E20–E22: the goal-access candidate C (`ab-access`)

Question: does scoring sealed goals and bottlenecks directly make a stronger bot?
Sources: `2026-11-29-goal-access-bot.md` (*Problem Statement*); engine, *The battle test (E22)*.

**The goal-access analysis before the bot** (`bot-tune conn`, 2026-11-29):

| panel | seeds | games | result | verdict |
|---|---|---|---|---|
| `zero-g` self-play | ‡ | 100 | a goal got sealed in 61; the side whose own goal was sealed won 58 of those | a sealed goal nearly decides the game |
| a 60-game retreat set (the spec does not say which of its two: vs trap-aware, or self-play) | ‡ | 60 | a goal got sealed in 40; the sealed side won 38 | same |
| the games in which retreat's goal was sealed first, or none | ‡ | 32 and 20 | retreat won 30 of 32; with none sealed it lost 17 of 20 | retreat wins by sealing its own goal: build candidate C |

**T1, the panel, and T2** (`ab-access:4`, defaults S = 20 000, G = 2 000, target 2):

| panel | seeds | games | result | verdict |
|---|---|---|---|---|
| vs `ab-retreat:4` | 1–60 † | 60 | 48 of 60 (the baseline's self-play: 22 of 40) | **accepted** (T2) |
| vs `mcts` | 1–40 | 40 | 30 (baseline 26) | not worse |
| vs `ab-trap:4` | 1–40 | 40 | 21 (baseline 20) | |
| vs `strong` | 1–40 | 40 | 16 (baseline 17) | not worse, inside the noise |

† on the first row: seeds 1–40 of it are also the seeds of the T4 sweep, which kept the defaults. T2 accepted the level on this same series, at 60 games rather than the spec's 100. Average time per move was 324–492 ms, under 0.5 s only just.

**T3, the mechanism check** (traced games):

| panel | seeds | games | result | verdict |
|---|---|---|---|---|
| own goal sealed first vs the opponent's, against `ab-retreat:4` | 1–60 † | 60 | 29 games (won 27) against 5 | **holds** |
| the same, against `ab-trap:4` | 1–40 | 40 | 25 (won 21) against 2 | holds |
| losses under 30 moves, against `ab-trap:4` | 1–40 | 40 | 13, as many as `ab-retreat:4` | **fails**: not halved |

**T4, sensitivity** (all against `ab-retreat:4`):

| panel | seeds | games | result | verdict |
|---|---|---|---|---|
| S ∈ {10 000, 20 000} × G ∈ {1 000, 2 000, 4 000}, target 2 | 1–40 † | 40 each | 32 of 40; every S and G played identical games | S and G do not matter |
| the same, target 3 | 1–40 † | 40 each | 32 of 40 for every S and G; about 10% faster | no clear gain: **defaults kept** |

**T1, against A and B** (merged branch):

| panel | seeds | games | result | verdict |
|---|---|---|---|---|
| vs `ab-phase:4` | 1–40 | 40 | 13 of 40 | `ab-phase:4` is clearly stronger |
| vs `ab-retreat-safe:4` | 1–40 | 40 | 30 of 40 | C beats B |

`ab-access:4` joined the catalogue (experiment).

## The tournament (2026-11-30)

Question: where do the strongest bots stand on one scale, and is `search-access` (`strong`'s search with the goal-access evaluation) stronger than `strong`?
Sources: `README.md` in this directory; engine, *The tournament (2026-11-30)*; `2026-11-30-tournament-and-search-access.md` (D3, Q1).

| panel | seeds | games | result | verdict |
|---|---|---|---|---|
| round robin: `search-access:200000`, `ab-phase:4`, `ab-access:4`, `strong`, `ab-trap:4`, `ab-guard:4` | 1001–1050, without 1001, 1008, 1015 † | 1410 counted | Elo +243, +181, +138, +107, +102, 0 (anchor `ab-guard:4`); χ² = 18.7 on 10 degrees of freedom | `search-access` first: chosen for public level 5 in place of `master` (D3) |
| control run: `search-access:200000`, `ab-phase:4`, `search-phase:200000`, `strong`, `ab-access:4` | 2001–2020, without 2009, 2016 | 360 counted | Elo +112, +43, +8, 0 (anchor `strong`), −105 | confirms `search-access` on seeds nothing was tuned on; `search-phase` stays an experiment (D5) |
| gate series `search-access:200000` vs `strong` | 1–20 † | 20 | 15 of 20 (needs 14); 28 of 40 with colours swapped as well | passes the 70% bar by one game |
| replay check: round-1 games with the patched engine | 1002–1004 | 60 | all 60 match move for move | the two rounds make one round robin |

† on the round robin: it chose `search-access` for level 5 (D3); the control run is the check on other seeds. † on the gate: the owner kept the 70% threshold knowing this result (Q1).
