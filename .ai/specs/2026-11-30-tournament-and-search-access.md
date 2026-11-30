# The bot tournament, `search-access` as the top public level, and a new catalogue grouping

Extends: `docs/engine.md` ("Bot (R11)", "Measuring strength", "The bot catalogue"), `docs/api.md` (Config levels, `catalogue`), `web/`, `tune/Main.hs`
Related: `.ai/specs/2026-11-29-creator-mode-bot-catalogue.md` (groups, C1–C5, P1–P2), `.ai/specs/2026-11-29-goal-access-bot.md` (`ab-access:D`), `.ai/specs/2026-11-29-phase-aware-and-safe-retreat-bots.md` (`ab-phase:D`)
Status: requirements confirmed by the owner (2026-11-30): decisions D1–D6, and Q1–Q6 resolved (Q4 changed by the owner, the rest as proposed). Spec only: the backlog and the implementation follow separately.

## 📝 TLDR

A round-robin tournament on 2026-11-30 (1410 counted games, fresh seeds, paired colours) measured the strongest bots of the project on one Elo scale. A prototype that puts `ab-access`'s goal-access evaluation into `strong`'s search, **`search-access:200000`**, came out on top: **+243 Elo** against `ab-guard:4` = 0, **+136 over `strong`**, with non-overlapping 95% intervals. A twin with `ab-phase`'s evaluation, `search-phase:200000`, gained nothing.

This spec:
1. records the tournament and the earlier strength research in the repo, with raw data and a reproducible tool;
2. brings both prototypes into the code;
3. makes `search-access` public level 5 in place of `master`;
4. regroups the creator catalogue into **classic**, **experiment** and **rejected**, with the public levels listed separately as before.

## 📝 Problem Statement

- The strength results are spread over `docs/engine.md` sections (E06, E10–E12, #60, E17–E19, E20–E22), each measured against a different panel on overlapping seeds 1–100, some of which were used to choose the candidates. There is no single scale.
- The tournament and the control run were played with an out-of-tree runner and analysis script on prodesk1 (`~claude-admin/ps/tour`). Its data and method are not in the repo, so nobody can reproduce or extend them.
- `master` is the top public level, but it was not measured against the new bots. It costs about 4.4 s per move at its test budget, up to 21 s. The measured best bot, `search-access`, thinks about as long as `strong`.
- The creator catalogue groups (`public`, `classic`, `experiment`) no longer say what the owner needs: which bots are the measured reference set, which are open experiments, and which are settled and set aside.

## 📝 Decisions (owner, 2026-11-30)

| # | Decision |
|---|---|
| D1 | Document the tournament and the results of the earlier research in the repo. |
| D2 | Bring `search-access` and `search-phase` into the code (they exist today only as a prototype patch). |
| D3 | `master` leaves the public list; `search-access` takes its place. |
| D4 | The creator catalogue has three groups: **rejected**, **classic** and **experiment**. The public levels also appear on the creator list, separately (Q4). |
| D5 | **classic**: the six tournament bots (`search-access`, `ab-phase:4`, `ab-access:4`, `strong`, `ab-trap:4`, `ab-guard:4`) plus `ab-progress:4` and `ab-retreat:4`. **experiment**: `search-phase`. **rejected**: every other bot. |
| D6 | This spec first; the backlog and the implementation follow separately. |

## 📝 Evidence

### The tournament (2026-11-30)

- **Setup.** 10×8, engine `b537890` plus the prototype patch, prodesk1 (4 cores, four games at a time). Bots play by their counts, without the clock:
  - `strong` and `search-access:200000` at 200 000 nodes;
  - the alpha-beta bots at depth 4.
- **Format.** Every pair, seeds 1001–1050. Each seed's opening (four seeded random passes, as in `Ladder.playGameRecord`) is played twice, colours swapped.
- **Two rounds:**
  - round 1, the five bots without `search-access`: 1000 games, 84 min;
  - round 2, `search-access` against those five: 500 games, 66 min.

  The bots are deterministic at a fixed budget, so the two rounds are exactly the games of one round robin. A replay of 60 round-1 games with the patched engine matched move for move.
- **Degenerate openings.** On seeds 1001, 1008 and 1015 the side to move scores at once, so every game ends after one move, 1–1 in every pair. These 90 games are dropped. No game reached the 300-move cut-off.
- **Elo.**
  - Model: a Bradley-Terry fit on all games at once, Elo = 400·log₁₀, with half a win added each way per pair (as in `Ladder.eloEstimates`). `ab-guard:4` is 0.
  - Intervals: 95% bootstrap over seeds (all games of a seed resampled together, 1000 resamples).

| # | bot | Elo | 95% CI | score | time per move avg / p95 / max |
|---|---|---|---|---|---|
| 1 | `search-access:200000` | **+243** | +197 … +292 | 322/470 (69%) | 950 / 2213 / 27 737 ms |
| 2 | `ab-phase:4` | +181 | +140 … +226 | 276/470 (59%) | 338 / 1124 / 12 974 ms |
| 3 | `ab-access:4` | +138 | +98 … +177 | 242/470 (51%) | 458 / 1680 / 21 405 ms |
| 4 | `strong` | +107 | +67 … +150 | 218/470 (46%) | 841 / 1699 / 14 263 ms |
| 5 | `ab-trap:4` | +102 | +57 … +151 | 214/470 (46%) | 432 / 1440 / 35 305 ms |
| 6 | `ab-guard:4` | 0 | — | 138/470 (29%) | 208 / 875 / 19 407 ms |

Win matrix (the row's wins against the column, of 94):

| | `search-access` | `ab-phase:4` | `ab-access:4` | `strong` | `ab-trap:4` | `ab-guard:4` |
|---|---|---|---|---|---|---|
| `search-access:200000` | — | 50 | 60 | 66 | 67 | 79 |
| `ab-phase:4` | 44 | — | 65 | 52 | 50 | 65 |
| `ab-access:4` | 34 | 29 | — | 50 | 59 | 70 |
| `strong` | 28 | 42 | 44 | — | 43 | 61 |
| `ab-trap:4` | 27 | 44 | 35 | 51 | — | 57 |
| `ab-guard:4` | 15 | 29 | 24 | 33 | 37 | — |

- **Fit.** χ² = 18.7 on 10 degrees of freedom, close to transitive. One pair deviates by more than 2σ: `ab-phase:4` beats `ab-access:4` 65 of 94, where the model expects 53.
- **Game length decides the style.** Score by length in complete moves (median 53, range 10–62):

| bot | < 30 | 30–44 | 45+ |
|---|---|---|---|
| `search-access:200000` | 20/45 (44%) | 43/88 (49%) | 259/337 (77%) |
| `ab-phase:4` | 4/56 (7%) | 74/89 (83%) | 198/325 (61%) |
| `ab-access:4` | 1/81 (1%) | 11/94 (12%) | 230/295 (78%) |
| `strong` | 111/111 (100%) | 39/44 (89%) | 68/315 (22%) |
| `ab-trap:4` | 78/82 (95%) | 32/48 (67%) | 104/340 (31%) |
| `ab-guard:4` | 24/101 (24%) | 7/49 (14%) | 107/320 (33%) |

  - `strong`'s search wins every short game; the goal-access and phase evaluations win the long ones.
  - `search-access` keeps `ab-access`'s long-game strength and lifts its short games from 1% to 44%.

### The control run of the prototypes (seeds 2001–2020)

- **Purpose.** The prototypes were checked on seeds outside the tournament before they were frozen.
- **Setup.** Every pair of five bots, 400 games, 51 min. Seeds 2009 and 2016 were degenerate and dropped, leaving 360 games.
- **Result.** Elo with `strong` = 0:

| bot | score | Elo | 95% CI |
|---|---|---|---|
| `search-access:200000` | 97/144 (67%) | +112 | +36 … +206 |
| `ab-phase:4` | 80/144 (56%) | +43 | −42 … +148 |
| `search-phase:200000` | 71/144 (49%) | +8 | −60 … +80 |
| `strong` | 69/144 (48%) | 0 | — |
| `ab-access:4` | 43/144 (30%) | −105 | −203 … −4 |

  - `search-phase:200000` beat `strong` 18 of 36 and lost to its alpha-beta twin `ab-phase:4` 12 of 36.
  - It wins short games (55%) but falls from `ab-phase:4`'s 56% to 39% in long ones.
  - The suspected cause is untested: the phase term (retreat on an open board) depends on which side is to move at the leaf, and iterative deepening changes the leaf parity that the fixed depth 4 kept constant. This is why it stays an experiment (D5).

### The gate series `strong < search-access` (seeds 1–20)

The gate plays one game per seed, 1–20, the stronger level as the first argument of `playGame` (`test/BotSpec.hs`).
- **Result.** `search-access:200000` against `strong` (200 000 nodes) on exactly those games: **15 of 20**. The 70% bar for a search level needs 14.
  - The lost seeds were 3, 5, 7, 14 and 15. Seed 7 is a degenerate opening, decided in the first move.
  - With colours swapped as well (40 games), it won 28.
- **Stability.** The gate is deterministic: the same seeds and budgets give the same games on every run, so it passes every time. The margin, though, is one game: a change to either bot can tip it.

## 📝 Requirements

### Research record (D1)

- R1. A research record `.ai/specs/research/2026-11-30-bot-tournament/`:
  - `README.md`: setup, method, the Elo model and the tables above, plus the control run;
  - the raw game files: `round1.csv`, `round2.csv`, `control.csv`, `gate.csv`. Each has one row per game: ids, seed, first mover, winner, length, per-move times.
- R2. A summary of the earlier research in the same record (`history.md`). One table per study gives its question, panel, seeds, games, result and verdict:
  - E06 (ladder, tactical suite, `mcts:10000`);
  - E07–E09 (`strong`, the fitted evaluation, `master`);
  - E10–E12 and #60 (retreat, `ab-retreat4`);
  - the evaluation analysis of 2026-11-29 (`trap-g`, `zero-g`);
  - E17–E19 (`ab-phase`, `ab-retreat-safe`);
  - E20–E22 (`ab-access`);
  - the tournament.

  Results measured on seeds that also chose the candidate are marked as such. `docs/engine.md` keeps its sections and links to the record.
- R3. `docs/engine.md` gets a section "The tournament (2026-11-30)":
  - the Elo table, the length split and how to reproduce it;
  - the public-level table, the catalogue table and the gate pairs updated (below).

### Tooling (`bot-tune`)

- T1. `bot-tune tournament OUT.csv [--size 10x8] [--first S] [--seeds N] [--with ID] LEVEL...`. It ports the out-of-tree runner:
  - every unordered pair (only those with `ID` under `--with`) on each seed, both colour orders, seeded exactly as `playGameRecord`;
  - bots play by counts, and each move is timed;
  - one CSV row per game, appended as soon as it finishes;
  - games already in `OUT.csv` are skipped, so a run resumes, and a later round extends an earlier one.
- T2. `bot-tune elo FILE.csv... [--anchor ID] [--boot N]` prints:
  - the Bradley-Terry fit on every game with 95% bootstrap intervals over seeds;
  - the win matrix with the model's expectation and χ²;
  - time per move (avg, median, p95, max) and the score by game length.

  Seeds where every game ended after one move are dropped and listed. Games cut off count half to each side. `Ladder.eloEstimates` stays as it is (`ladder` keeps its output).
- T3. Tests:
  - the tournament plays each opening with both colours;
  - a resumed run plays only the missing games;
  - the fit on a hand-made file gives known ratings;
  - the degenerate-seed rule.

### Bots (D2)

- B1. `Bot.SearchEval` gains `PhaseEval PhaseConfig` and `AccessEval AccessConfig`. The search uses `phaseAware cfg` or `accessEval cfg` at the leaves. Move order stays `evaluate`, as for every search level.
- B2. `Ladder.parseLevel` accepts `search-phase:N` (`PhaseEval defaultPhase`) and `search-access:N` (`AccessEval defaultAccess`), like `search-old:N`.
- B3. Tests (`test/SearchSpec.hs` or a new spec):
  - parsing;
  - determinism at a fixed budget;
  - a legal complete move;
  - the leaf evaluator in use, shown by a fixed position where the two evaluations choose differently;
  - on the tactical suite, `search-access:200000` keeps `strong`'s floor (at least 40 of 44, R11c), to be measured and recorded.
- B4. `ab-progress:D` is a new id for alpha-beta at depth D with the progress evaluation, the algorithm of `ab:D` and `ab4`. `ab:D` stays as a `bot-tune` id. `ab-progress:4` plays exactly as `ab4`, which a pinned-moves test checks.

### Public levels (D3)

- P1. `Bot.levels`: `ab2` (1), `ab4` (2), `ab-retreat4` (3), `strong` (4), **`search-access` (5)**.
  - `search-access` is `Search SearchConfig {scTimeMs = 1000, scNodes = 200000, scSolver = False, scEval = AccessEval defaultAccess}` (Q2).
  - `master` is no longer public. It stays in the catalogue as an id (D5: rejected), with its algorithm and tests.
- P2. Wire: `{"id": "search-access", "rank": 5, "algorithm": "search", "timeMs": 1000, "evaluation": "goal-access"}`.
  - `evaluation` on a search level is new and additive (Q3).
  - Removing `master` and changing rank 5 breaks the wire format; pre-release this is allowed, and the PR says so (`BACKWARD_COMPATIBILITY.md`).
- P3. Gate (`test/BotSpec.hs`): the last ordering pair becomes `strong < search-access`, 20 games on seeds 1–20, at the 70% bar of the search levels (Q1: 15 of 20 measured, 14 needed). The scaled `strong < master` pair and master's 5× budget test leave the public series. `master`'s own tests (solver, 5 s under the clock) stay as catalogue tests.
- P4. Under the clock, `search-access` answers within 1 s plus 20% on sampled 10×8 positions, as `strong`'s test does (R11a). At the 200 000-node budget it averages 0.95 s on prodesk1, with rare moves up to 28 s. The server keeps the last iteration finished in time, but the first iteration always completes, so it is the first iteration's cost that the test bounds.

### Catalogue (D4, D5)

- C1. `Bot.Group` becomes `GroupPublic`, `GroupClassic`, `GroupExperiment`, `GroupRejected`, on the wire `public`, `classic`, `experiment`, `rejected`.
  - `public` stays as today: exactly the five public levels, by rank, shown separately on the creator list (Q4).
  - The other three groups follow in the order classic, experiment, rejected (Q5).
  - An id appears in one group only.
- C2. The groups:

  | group | ids |
  |---|---|
  | public | `ab2`, `ab4`, `ab-retreat4`, `strong`, `search-access` (P1) |
  | classic | `search-access:200000`, `ab-phase:4`, `ab-access:4`, `search:200000`, `ab-trap:4`, `ab-guard:4`, `ab-progress:4`, `ab-retreat:4` |
  | experiment | `search-phase:200000` |
  | rejected | `master`, `master:200000`, `mcts`, `ab:3`, `ab:5`, `mcts:5000`, `mcts:10000`, `ab-retreat:2`, `ab-retreat:5`, `mcts-retreat:5000`, `search:20000`, `search-hand:20000`, `search-old:200000` |

  - **Classic is the tournament set as measured, by counts (Q6).**
    - `search-access:200000` is `search-access` at its 200 000-node budget.
    - `search:200000` is `strong` at its 200 000-node test budget (`strongTestNodes`): the same search and evaluation, without the clock.
    - `ab-progress:4` and `ab-retreat:4` are the alpha-beta twins of the public `ab4` and `ab-retreat4`. `ab-retreat4` differs only by its 2 s bound with the depth-2 fallback.
    - The public twins keep their time bounds (creator spec S4).
  - `search-phase:200000` and the classic ids play by their counts under the 60 s wall.
- C3. Every catalogue id keeps parsing and keeps its row in `docs/engine.md`. `test/CatalogueSpec.hs` checks the groups and that no id was lost. No id is renamed, only regrouped. The new ids are `ab-progress:4`, `search:200000`, `search-access:200000` and `search-phase:200000`.
- C4. Descriptions: each classic entry names its tournament Elo, and each rejected entry names why it is set aside, in one line. Examples:
  - "superseded by `search-access`";
  - "lost to its twin `mcts:5000` 8 of 20".

### Client

- U1. `web/strings.js`: a new group name `rejected` "odrzucone" / "rejected" next to the existing `public`, `classic` and `experiment`. `web/app.js` `GROUPS` becomes public, classic, experiment, rejected (C1).
- U2. The public level list shows `search-access` at rank 5 with its name and description, from the config as today. Nothing is hard-coded.
- U3. `node web/check.mjs` passes. A browser check of the creator sections with screenshots, as in `.ai/specs/2026-11-30-creator-mode-browser-test.md`.

## 📝 Resolved questions (owner, 2026-11-30)

| # | Question | Answer |
|---|---|---|
| Q1 | Gate threshold for `strong < search-access`. Search levels need 70% (14 of 20); `search-access` measured 70% (66/94) in the tournament and 75% (27/36) in the control run. | **Keep 70%.** On the gate seeds it wins 15 of 20 (needs 14), and the gate is deterministic. |
| Q2 | Time bound of public `search-access` | 1 s, as `strong`; the tournament compared them at about the same think time. |
| Q3 | Show the evaluation of a search level on the wire? | Yes, `"evaluation": "goal-access"` on `search-access` (additive). `strong` stays without it. |
| Q4 | Where do the public levels go on the creator list? | **Owner: they appear on the creator list separately**, as the `public` group today. They are not in rejected. |
| Q5 | The order of the groups in the app | public, classic, experiment, rejected. |
| Q6 | Ids in classic | The tournament ids by counts, so no id is in two groups: `search-access:200000`, `search:200000` (`strong`'s budget), `ab-progress:4` (new, rather than `ab:4`), `ab-retreat:4`. |

## 📝 Acceptance

- `ApiSpec`:
  - the config lists `ab2`, `ab4`, `ab-retreat4`, `strong`, `search-access`;
  - `"level": "master"` is rejected with `400` with creator mode off and accepted with it on;
  - the catalogue carries the groups `public`, `classic`, `experiment` and `rejected`, in that order, with the ids of C2, each id once.
- `BotSpec`: the new ordering series at 70% for `strong < search-access` (Q1). `SearchSpec`: `search-access` under the clock (P4). The tests of B3, B4 and T3.
- `CatalogueSpec`: every id parses, has its group and a row in `docs/engine.md`.
- The research record (R1, R2) and the `docs/engine.md` section (R3) are in the repo. `bot-tune tournament` and `bot-tune elo` reproduce the published Elo table from the committed CSVs.
- `docs/api.md`, `docs/engine.md`, `README.md`, `test/ApiSpec.hs` and `web/` change together. The PR body states the removed public level, the new rank 5 and the group enum change.

## 📝 Risks

- **The gate has a one-game margin.** It is deterministic and passes 15 of 20 against 14 needed, but any change to `strong`, `search-access`, the shared search or the evaluations can tip it. Such a change re-measures the pair with `bot-tune match` before it touches the threshold.
- **Clock versus budget.** The tournament measured strength by counts. On the server, `strong` and `search-access` think for 1 s, so their strength depends on the hardware and on other games running at once. The goal-access evaluation is about as costly per node as the trap-aware one (0.95 s against 0.84 s for 200 000 nodes), so the order should hold, but the clock series is not measured yet.
- **The `rejected` group value.** It is a new enum value on the wire. The current client already shows an unknown group under its raw name (`web/app.js`), so an older page degrades gracefully; the PR states the change anyway.
- **Intransitivity.** One Elo number hides styles: `search-access` beats `ab-phase:4` only 50 of 94. The catalogue descriptions and the research record keep the matrix.
- **Degenerate openings.** 3 of 50 tournament seeds and 2 of 20 control seeds gave a goal in the first move. The analysis drops them. The seeding is not changed, since every earlier series and the pinned-moves tests depend on it.

## 📋 Phasing

1. The research record and the `docs/engine.md` section (docs only).
2. `bot-tune tournament` and `bot-tune elo` with tests; check that they reproduce the record.
3. `search-access:N`, `search-phase:N`, `ab-progress:D`, with tests.
4. The public list with `search-access` at rank 5, the gate pair and the clock test.
5. The catalogue groups, the client strings and the browser check.
