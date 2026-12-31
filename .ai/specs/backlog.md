# Backlogs

## .ai/specs/product-brief.md
Backlog source: .ai/specs/product-brief.md
Last filed: 2026-12-30

Not recorded locally; the tracker is the authority (E01–E05, #4–#19). Reserved epic ids: E01–E05.

Filed 2026-12-30, the tournament (D56–D60). Earlier epics from this source are on the tracker only.
All of it (#423–#437) shipped in #439, merged 2026-12-31. Follow-up: #442.

Owner's answers at filing (2026-12-30):
- No discovery epic: the talk, the tournament by hand and the account check the agent proposed first were not filed. A15 and A16 stay untested.
- Accepted with the tree, as proposed by the agent: a won match 1 point, a lost one 0, equal points share a place (R25); in a series cut by the end of the period the contestant ahead wins, and a level score gives zero to both (Q39); a past tournament and its table are always shown, its games' replays only as R19 allows (Q37); a deleted account's results stay under "deleted account" (Q36).

| Id | Issue | Title | Epic | Depends on | Adopted |
|---|---|---|---|---|---|
| E64 | #423 | Set up a tournament and sign up for it | — | — | no |
| E64-S01 | #426 | A logged-in person sets up a tournament with a period, match settings and bots, and gets an invitation to send | #423 | none | no |
| E64-S02 | #427 | An invited person opens the invitation and signs up with their account | #423 | E64-S01 (#426) | no |
| E64-S03 | #428 | A contestant finds their tournaments under "My tournaments" on the start screen | #423 | E64-S02 (#427) | no |
| E64-S04 | #429 | The creator starts the tournament, and every contestant sees the pairings and the table | #423 | E64-S02 (#427) | no |
| E65 | #424 | Play the tournament's matches | — | — | no |
| E65-S01 | #430 | Two contestants play their match in one sitting, and the result enters the table | #424 | E64-S04 (#429) | no |
| E65-S02 | #431 | A contestant plays their match against a tournament bot whenever they like | #424 | E64-S04 (#429) | no |
| E65-S03 | #432 | The server plays the bot-against-bot matches, and their results enter the table | #424 | E64-S04 (#429) | no |
| E65-S04 | #433 | A tournament's matches can be a best-of-3 or best-of-5 series | #424 | E65-S01 (#430), E65-S02 (#431), E65-S03 (#432) | no |
| E65-S05 | #434 | When the period ends, unplayed matches score zero and everyone sees the final table | #424 | E65-S01 (#430), E65-S02 (#431), E65-S03 (#432) | no |
| E66 | #425 | After the tournament: past tournaments, the admin view and deleted accounts | — | — | no |
| E66-S01 | #435 | A player opens their past tournaments under the tab with their username | #425 | E64-S03 (#428), E65-S05 (#434) | no |
| E66-S02 | #436 | The administrator sees tournament games in the admin view | #425 | E65-S01 (#430), E65-S02 (#431), E65-S03 (#432) | no |
| E66-S03 | #437 | When a contestant deletes their account, their results stay without their name, and the privacy page says what a tournament stores | #425 | E64-S04 (#429), E66-S01 (#435) | no |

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

## .ai/specs/2026-11-28-retreat-evaluation-experiment.md
Backlog source: .ai/specs/2026-11-28-retreat-evaluation-experiment.md
Last filed: 2026-11-28

| Id | Issue | Title | Epic / story | Depends on | Adopted |
|---|---|---|---|---|---|
| E10 | #51 | The retreat evaluation, the no-concede guard and `ab-retreat` | — | — | no |
| E10-S01 | #54 | The owner can run `ab-retreat:D`, which prefers ending near its own goal and never lets the opponent score when a safe move exists | #51 | E10-S01-T01 | no |
| E10-S01-T01 | #57 | Pin today's moves of `ab2`, `ab4` and `mcts` with a characterization test | #54 | — | no |
| E11 | #52 | `mcts-retreat` | — | — | no |
| E11-S01 | #55 | The owner can run `mcts-retreat:N`, with the retreat evaluation in expansion and playouts and the guard at expansions | #52 | E10-S01 | no |
| E12 | #53 | Measure the retreat levels | — | — | no |
| E12-S01 | #56 | The owner can read in `docs/engine.md` how the retreat levels fare against the existing ones | #53 | E10-S01, E11-S01 | no |

## .ai/specs/2026-11-29-creator-mode-bot-catalogue.md
Backlog source: .ai/specs/2026-11-29-creator-mode-bot-catalogue.md
Last filed: 2026-11-29

| Id | Issue | Title | Epic / story | Depends on | Adopted |
|---|---|---|---|---|---|
| E13 | #64 | Stable ids and a catalogue for every bot | — | — | no |
| E13-S01 | #71 | The owner can run `ab-trap:D` and `ab-guard:D`, documented in `docs/engine.md` | #64 | — | no |
| E13-S02 | #72 | The catalogue lists every bot under its documented id, with a group and a description | #64 | E13-S01 | no |
| E14 | #65 | Five public levels | — | — | no |
| E14-S01 | #73 | A player sees five levels: `ab2`, `ab4`, `ab-retreat4`, `strong`, `master` | #65 | — | no |
| E15 | #66 | Creator mode: play any catalogue bot | — | — | no |
| E15-S01 | #74 | With `--creator`, the owner can start a game against any catalogue bot; without it the API is unchanged | #66 | E13-S02, E14-S01 | no |
| E15-S02 | #75 | A catalogue bot never holds a move longer than 60 s | #66 | E15-S01 | no |
| E15-S03 | #76 | The owner picks a catalogue bot on the start screen and sees its id during the game | #66 | E15-S01 | no |
| E16 | #67 | Bot against bot | — | — | no |
| E16-S01 | #77 | With `--creator`, a match between two catalogue bots plays one move per request and replays by seed | #67 | E15-S01 | no |
| E16-S02 | #78 | The owner watches a bot-against-bot match in the browser with step, play/pause and a new match | #67 | E16-S01, E15-S03 | no |

## .ai/specs/2026-11-29-phase-aware-and-safe-retreat-bots.md
Backlog source: .ai/specs/2026-11-29-phase-aware-and-safe-retreat-bots.md
Last filed: 2026-11-29

| Id | Issue | Title | Epic / story | Depends on | Adopted |
|---|---|---|---|---|---|
| E17 | #68 | Candidate A: the phase-aware evaluation (`ab-phase`) | — | — | no |
| E17-S01 | #79 | The owner can run `ab-phase:D`: retreat on an open board, progress on a full one, optional escape terms | #68 | — | no |
| E18 | #69 | Candidate B: retreat that avoids traps at home (`ab-retreat-safe`) | — | — | no |
| E18-S01 | #80 | The owner can run `ab-retreat-safe:D`, which never walks into a stuck trap when a safe move exists | #69 | — | no |
| E19 | #70 | Battle test of the candidates | — | — | no |
| E19-S01 | #81 | The owner reads the candidates' battle-test results in `docs/engine.md`; an accepted one joins the catalogue | #70 | E17-S01, E18-S01, E13-S02 | no |

## .ai/specs/2026-11-29-goal-access-bot.md
Backlog source: .ai/specs/2026-11-29-goal-access-bot.md
Last filed: 2026-11-29

| Id | Issue | Title | Epic / story | Depends on | Adopted |
|---|---|---|---|---|---|
| E20 | #82 | Goal-access primitives in `Bitboard` | — | — | no |
| E20-S01 | #85 | The owner can ask, cheaply and correctly, whether a goal is sealed, how many edge-disjoint paths lead to it and how many passes away it is | #82 | — | no |
| E21 | #83 | Candidate C: the goal-access bot (`ab-access`) | — | — | no |
| E21-S01 | #86 | The owner can run `ab-access:D`, which scores sealed goals, then bottlenecks, then keeps the ball two passes from its own goal | #83 | E20-S01 | no |
| E22 | #84 | Battle test of candidate C | — | — | no |
| E22-S01 | #87 | The owner reads candidate C's battle-test results in `docs/engine.md`; if accepted, it joins the catalogue | #84 | E21-S01, E13-S02 | no |

## .ai/specs/research/2026-12-13-search-score-step0/README.md
Backlog source: .ai/specs/research/2026-12-13-search-score-step0/README.md (section "Follow-up: four cheap next steps")
Last filed: 2026-12-13

| Id | Issue | Title | Epic | Depends on | Adopted |
|---|---|---|---|---|---|
| E43 | #226 | Move ranking: does `it08` order early moves the way the playouts do? | — | — | no |
| E43-S01 | #231 | The owner plays several first-move children per position and scores each child reproducibly | #226 | none | no |
| E43-S02 | #232 | The owner reads whether `it08` ranks early children near the noise ceiling, with the rule committed before the results | #226 | E43-S01 (#231) | no |
| E44 | #227 | More data: refit A on the games already on disk | — | — | no |
| E44-S01 | #233 | The owner reads whether A trained on many `mlp-a` iterations beats A on `it08`'s window, with the rule committed before the results | #227 | none | no |
| E44-S02 | #234 | The owner reads whether relabelled positions from other bots' games add to A-more, with the rule committed before the results | #227 | E44-S01 (#233) | no |
| E45 | #228 | Extra targets: future goal access as training-only outputs | — | — | no |
| E45-S01 | #235 | The training tools take extra targets through outputs dropped at export | #228 | none | no |
| E45-S02 | #236 | The owner reads whether extra targets improve the value output, with the rule committed before the results | #228 | E45-S01 (#235) | no |
| E46 | #229 | Ranking target from the search's chosen move | — | E43-S02 (a ranking gap) | no |
| E46-S01 | #237 | The owner replays games into rows with the chosen child and sampled siblings | #229 | E43-S02 (#232) (a ranking gap) | no |
| E46-S02 | #238 | The training tools take a ranking loss on the search's chosen move | #229 | E46-S01 (#237) | no |
| E46-S03 | #239 | The owner reads whether a ranking-trained model improves the ranking tau and the test log-loss, with the rule committed before the results | #229 | E43-S02 (#232), E46-S01 (#237), E46-S02 (#238) | no |
| E47 | #230 | `ab-retreat:4` as a control style probe | — | — | no |
| E47-S01 | #240 | The owner reads `ab-retreat:4`'s result in each control match, reported apart from the 5-bot Elo | #230 | none | no |

## .ai/specs/briefs/2026-12-15-faster-search.md
Backlog source: .ai/specs/briefs/2026-12-15-faster-search.md
Last filed: 2026-12-15

| Id | Issue | Title | Epic | Depends on | Adopted |
|---|---|---|---|---|---|
| E48 | #252 | A faster search for level 5 | — | — | no |
| E48-S01 | #253 | The owner reads level 5's node rate on a fixed benchmark, with a checksum of the search results | #252 | none | no |
| E48-S02 | #254 | The owner reads the node rate under each runtime setting and gets a proposed server start command | #252 | E48-S01 (#253) | no |
| E48-S03 | #255 | The search finds the legal moves of a point in one step instead of direction by direction | #252 | E48-S01 (#253) | no |
| E48-S04 | #256 | The learned evaluation computes its network output without lists or array copies per leaf | #252 | E48-S01 (#253) | no |
| E48-S05 | #257 | The learned evaluation computes its features faster on the same bitboards | #252 | E48-S01 (#253) | no |
| E48-S06 | #258 | The move generator does its own work with less allocation, in the same order | #252 | E48-S01 (#253) | no |
| E48-S07 | #259 | The search stores positions in a mutable table with the same replacement rule | #252 | E48-S01 (#253) | no |
| E48-S08 | #260 | The owner releases the faster level 5 after a timed match, with the rule committed first | #252 | E48-S02 (#254), E48-S03…S07 (#255–#259) | no |
| E49 | #261 | Later: speedups that change play, and parallel search (parked) | — | E48 | no |

## .ai/specs/briefs/2026-12-15-opening-book.md
Backlog source: .ai/specs/briefs/2026-12-15-opening-book.md
Last filed: 2026-12-16

| Id | Issue | Title | Epic | Depends on | Adopted |
|---|---|---|---|---|---|
| E50 | #266 | Better openings for level 5: measure the ceiling, then a book | — | — | no |
| E50-S01 | #267 | The owner reads whether a deeper search in level 5's first moves wins games from the empty board, with the rule committed before the results | #266 | none | no |
| E50-S01b | #274 | The owner reads whether the deep opening's gain holds in games that actually differ (1–2 random moves from the empty board), with the rule committed before the results | #266 | E50-S01 (#267) | no |
| E50-S01d | #278 | The owner reads whether ~4 s for level 5's first 10 own moves (2M nodes against 500k) wins games that differ, with the rule committed before the results | #266 | E50-S01b (#274) | no |
| E50-S02 | #268 | The owner has an opening book built offline for level 5's first moves, read at server start | #266 | E50-S01b (#274) | no |
| E50-S03 | #269 | The owner releases level 5 with the book after a timed match, with the rule committed first | #266 | E50-S02 (#268) | no |

## .ai/specs/briefs/2026-12-17-ml-textbook.md
Backlog source: .ai/specs/briefs/2026-12-17-ml-textbook.md
Last filed: 2026-12-17

| Id | Issue | Title | Epic / story | Depends on | Adopted |
|---|---|---|---|---|---|
| E51 | #283 | A student textbook on neural networks and machine learning, taught through this project | — | — | no |
| E51-S01 | #284 | The book's skeleton and chapter 0: contents, chapter map, the game, the project and the running example | #283 | — | no |
| E51-S02 | #285 | Chapters 1–3: games as search, evaluation by hand, measuring strength | #283 | E51-S01 | no |
| E51-S03 | #286 | Chapters 4–6: supervised learning, neural networks, self-play | #283 | E51-S01 | no |
| E51-S04 | #287 | Chapters 7–9: representations, diagnosing a model, experimental design | #283 | E51-S01 | no |
| E51-S05 | #288 | Chapters 10–12: speed as strength, limits of measurement, research method | #283 | E51-S01 | no |
| E51-S06 | #289 | Appendices, solutions, bibliography and a consistency pass | #283 | E51-S02–S05 | no |

## .ai/specs/2026-12-26-training-mode.md
Backlog source: .ai/specs/2026-12-26-training-mode.md
Last filed: 2026-12-26

| Id | Issue | Title | Epic / story | Depends on | Adopted |
|---|---|---|---|---|---|
| E59 | #352 | Training mode, phase 1: engine and delivery | — | — | no |
| E59-S01 | #355 | The owner grades a game with `bot-tune grade --no-ladder` and gets the browser's rows; the grader is split into a per-position evaluation and a pure verdict | #352 | — | no |
| E59-S02 | #356 | The search returns the engine's line beside each iteration, with native results unchanged | #352 | — | no |
| E59-S03 | #357 | The wasm engine evaluates and grades positions given as the board size plus the Game's passes, identical to native at 20k and 200k | #352 | E59-S01, E59-S02 | no |
| E59-S04 | #358 | The owner reads where wasm loses speed in grading, and the target seconds per move for each depth step | #352 | E59-S03 | no |
| E59-S05 | #359 | CI builds the wasm engine and fails on any difference from native | #352 | E59-S03 | no |
| E59-S06 | #360 | The server serves the engine and reports it in `Config.engine`; releases and the deployment carry it | #352 | E59-S05 | no |
| E60 | #353 | Training mode, phase 2: the review trainer | — | — | no |
| E60-S01 | #361 | The page runs the depth steps (20k → 200k → 1M) in a Worker: breadth first, cached, with the device cap and cancelling | #353 | E59-S06 | no |
| E60-S02 | #362 | A logged-in player turns "Trener" on in their own game's replay and sees verdicts, their win chance and the line, coloured by depth, and can deepen any move to 1M | #353 | E60-S01 | no |
| E61 | #354 | Training mode, phase 3: the training game | — | — | no |
| E61-S01 | #363 | The product brief records the owner's row superseding N04 for training games only | #354 | — | no |
| E61-S02 | #364 | A player ticks "Trening" on the bot card and plays a game graded live on both sides, kept in memory only | #354 | E61-S01, E60-S02 | no |
| E61-S03 | #365 | A player takes back moves in a training game ("Cofnij"), with every takeback case of the spec | #354 | E61-S02 | no |

## .ai/specs/briefs/2026-12-27-trainer-proposal.md
Backlog source: .ai/specs/briefs/2026-12-27-trainer-proposal.md
Last filed: 2026-12-27

Owner's answers at filing (2026-12-27): Q30, the proposal is drawn in the trainer's green pen; Q32, help is for the next move only ("Cofnij", then ask, for a move already played).

| Id | Issue | Title | Epic / story | Depends on | Adopted |
|---|---|---|---|---|---|
| E62 | #371 | The trainer's proposal in the review of an own game | — | — | no |
| E62-S01 | #373 | In the replay of their own game, a player sees the trainer's best move drawn in green in place of their played move | #371 | none | no |
| E63 | #372 | The trainer's proposal in a training game: help with the next move | — | — | no |
| E63-S01 | #374 | In a training game, a player asks for help with their next move and sees the trainer's best move in green until their first pass | #372 | E62-S01 (#373) | no |
