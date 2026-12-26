# Training mode: move grades and the engine's line, in the browser

Extends: `.ai/specs/2026-12-25-own-game-history.md` (its replay of an own game gains a trainer switch)

## 📝 TLDR

Players who want to get better at paper soccer have no feedback today: replay shows what happened, never whether a move was good. The proposal adds a **training mode** like chess.com's game review. Each complete move gets a verdict (best, good, inaccuracy, mistake, blunder, missed win, only move) and the line the engine expects, drawn on the board. It works in two places:

- **live**, in a new **training game** against any public level, with unlimited takebacks;
- **after the fact**, through a **trainer switch** in the replay of one's own saved games.

The analysis runs in the player's browser: the server's engine compiled to wasm, in a Web Worker (ADR 0002). The server keeps judging legal moves and does no analysis. The grading is step 1b's scheme, measured stable enough (`.ai/specs/research/2026-12-26-grading-stability-1b/`), and the wasm engine was measured identical to native (`.ai/specs/research/2026-12-26-wasm-feasibility/`).

## 📝 Problem Statement

- **The need is the owner's.** They asked for a chess.com-style review and coach (brief `.ai/specs/briefs/2026-12-26-training-mode-grading-stability.md`). The product brief's A12 (players want to review games to improve) is still an assumption: no outside player has asked for it.
- **Today:** the result screen and the own history replay a game move by move (D14–D16, R19). Nothing says which move lost it, or what was better.
- **Why now:** the two risks that could have killed the idea are measured.
  - **Noisy grades:** under scheme 1b, a move's class (fine / inaccuracy / mistake or worse) holds from 200 000 to 1 000 000 nodes for 87–95% of graded moves in the middle and late game. The early game is a coin, so it gets only exact verdicts.
  - **Compute:** mikrus is too small for analysis. The engine built for wasm gives native results byte for byte, at about half of native speed on one desktop core, in a Worker that keeps the page responsive.

## 📝 Proposed Solution

### What the player gets

1. **A verdict per complete move**, from scheme 1b (`PaperSoccer.Grading.Scheme1b`, default thresholds):

   | Verdict | Rule (drop in the mover's win chance, before vs after the move) | Icon |
   |---|---|---|
   | best | ≤ 2%, or the search's own move | ✓ |
   | only move | best, and every alternative drops ≥ 20% | ! |
   | good | < 5% | ○ |
   | inaccuracy | 5–10% | ?! |
   | mistake | 10–20% | ? |
   | blunder | ≥ 20%, or a position that is not lost becomes a proven loss | ?? |
   | missed win | a proven win was available and the move gives it up (rechecked at the full budget) | ✗ |
   | already lost | both positions are proven losses: no grade; "the bot would hold out N fewer moves" is not shown in v1 | — |
   | no choice | the mover had one complete move: no grade | — |

   - **Brilliant is not in v1** (owner, 2026-12-26). It was too rare and too unstable in step 1b, and dropping it also drops the ladder of weaker bots from the grading, which was the slow part in wasm (0.28–0.30 of native).
   - **The first 10 complete moves of a game (k 0–9) get only exact verdicts:** a proven missed win or a move into a proven loss. Any other early move shows "—" (owner, 2026-12-26, as step 1b proposed).
2. **The win chance** for the side to move, `sigmoid(score / 1000)`, as a bar beside the board and a number, 1 or 0 when proven.
3. **The line:** the move the engine prefers and up to 4 replies, drawn on the board as dashed passes. It is the search's principal variation, not extra searches (see Architecture).
4. **The depth behind each verdict, as colour** (owner, 2026-12-26). The evaluation bar and the verdict icon are tinted from the paper colour (white, or black in the dark theme) to green as the analysis deepens. A verdict that is still shallow is visibly provisional, and it firms up while the player waits. Colour is never the only signal: a small label (`20k` / `200k` / `1M` / `✓ proven`) carries the same information for colour-blind players and screen readers.

### Analysis budgets

Each position is analysed at a fixed ladder of node budgets: **20 000 → 200 000 → 1 000 000**. Each rung is a full, independent grading with an empty table, exactly as in step 1b, so every result is deterministic and the same as the native grader's. The display shows the deepest rung finished.

- A **solver proof** ends the ladder at once: the verdict is exact and final.
- **Live**, the ladder runs to 1M unless the player moves on. A new position cancels it: the page terminates the Worker and starts a new one, which takes about 40 ms.
- **In review**, every move is graded at 200k first, in game order. Clicking a move deepens it to 1M on demand.
- Expected times per graded move, on one desktop core in wasm, without the ladder bots: about 0.1–0.2 s at 20k, 1–2 s at 200k and 5–10 s at 1M. A phone may be several times slower. The spec does not cap budgets per device in v1; the ladder makes a slow device show shallower, provisional colours instead of waiting.

### Alternatives considered

- **Analysis on the server (mikrus):** too small. **prodesk1 as an outbound worker** and **a bigger mikrus** stay the fallbacks if the browser engine proves too slow on phones (ADR 0002).
- **One budget, no ladder:** simpler, but a 1M verdict would keep a phone player waiting with nothing on screen, and a 20k verdict alone flips too often.
- **A deadline inside the search** (step 2's spec input): not needed with the ladder. Each rung is bounded by nodes, and cancelling is terminating the Worker. It stays a possible later improvement if Worker restarts prove costly.
- **Storing grades on the server:** not in v1 (see Resolved assumptions). The review is recomputed in the browser.

## 📝 Delta

### Capability: training-review

#### ADDED Requirement: Trainer switch in the replay of an own game
The system SHALL offer a trainer switch in the replay of a game opened from the player's own history. When it is on, each complete move in the move list shows its verdict icon and the board shows the win chance and the engine's line for the current position, all computed in the browser.

##### Scenario: Turning the trainer on
- WHEN a logged-in player opens a finished game from "Moje gry" and turns the trainer on
- THEN each move in the list gets a verdict icon as its grading finishes, in game order, and the current position shows the win chance and the line

##### Scenario: Deepening one move
- WHEN the player selects a move whose verdict comes from 200 000 nodes
- THEN that move is analysed to 1 000 000 nodes and its icon and evaluation turn fully green, or change verdict, when the deeper rung finishes

##### Scenario: Early moves
- WHEN a move is among the first 10 complete moves of the game and has no exact verdict
- THEN it shows "—" and no inaccuracy, mistake or blunder

#### ADDED Requirement: Depth shown as colour
The system SHALL tint the evaluation bar and each verdict icon by the deepest analysis rung finished, from the paper colour (white in the light theme, black in the dark theme) to green, and SHALL show the rung as text beside it.

##### Scenario: A verdict firming up
- WHEN a move's grading has finished at 20 000 nodes only
- THEN its icon is barely tinted and labelled `20k`; when the 1 000 000-node rung finishes it is fully green and labelled `1M`

##### Scenario: A proof
- WHEN the solver proves the position won or lost
- THEN the icon is fully green and labelled `✓ proven`, and no further rung runs

#### ADDED Requirement: No engine, no trainer
The system SHALL hide the trainer switch when the browser cannot run the engine (no WebAssembly, the engine file missing, or the engine failing its start), and SHALL leave the replay working as before.

##### Scenario: Engine file missing
- WHEN the server has no engine file to serve
- THEN the replay has no trainer switch and no error is shown

### Capability: training-game

#### ADDED Requirement: Training game against a public level
The system SHALL let any player, logged in or not, start a training game on the start screen against any public level and board size. A training game is graded live and does not count anywhere: it is not added to the player's own history, and the admin view shows it as a training game, apart from the other statistics.

##### Scenario: Starting a training game
- WHEN a player chooses "Trening" on the start screen, a level and a board size
- THEN a game starts with the trainer on, and after each complete move, the player's and the bot's, the move gets a verdict that deepens while the player thinks

##### Scenario: Not in the history
- WHEN a logged-in player with "store my games" ticked finishes a training game
- THEN the game does not appear in "Moje gry"

#### ADDED Requirement: Unlimited takebacks in a training game
The system SHALL let the player take back their last complete move, together with the bot's reply to it, any number of times, in a training game only, while the game is not over. A finished training game can be taken back too, which reopens it.

##### Scenario: Taking back a blunder
- WHEN the player's move is graded a blunder and the player presses "Cofnij"
- THEN the board returns to the position before that move, with the player to move, and the grades of the taken-back moves disappear

##### Scenario: Not in an ordinary game
- WHEN a client asks to take back a move in a game that is not a training game
- THEN the server refuses with `409` and the game is unchanged

## 📝 Architecture

```mermaid
flowchart LR
  subgraph Browser
    UI["web/app.js<br/>(existing, + trainer UI)"] -- "postMessage" --> W["web/engine/worker.mjs<br/>(new)"]
    W --> E["engine-wasm.wasm<br/>(new build artefact)"]
  end
  UI -- "/api/v1 (existing, + training, takeback)" --> S["Server.hs<br/>(existing)"]
  S -- "static files" --> W
```

The browser asks the server for legal moves and plays them, as today. It hands positions to the Worker for analysis only. Nothing the Worker says changes a game.

- **Engine module (new, `wasm/`).** `engine-wasm` from step 2 becomes a product build. It gets one new export for grading, `grade(position, playedMove, nodes, callback)`. It runs `Grading.gradeGame`'s per-move logic (Scheme1b, default thresholds, **no rungs**, so no brilliant) for one move at one budget and returns the verdict, the win chances before and after, the facts, `exact`, `only`, the nodes, and the line from the position before. `analyse` (step 2) stays for the evaluation of the current position. Positions are passed as the Game's `passes` (points, as on the wire); the reactor maps them to passes itself, so the browser holds no rules or geometry.
- **The line from the search (engine change).** `Search.Iteration` gains the principal variation: after an iteration, the root's best move followed by the best-child chain read from the transposition table (`eBest` hashes, matched against the generated moves), up to 5 complete moves. It replaces step 2's four extra 5 000-node searches (130–580 ms per iteration). It is additive: existing callers ignore it, and native results stay bit-identical (`TableSpec`, bench references).
- **Worker protocol (new, `web/engine/worker.mjs`, plain JS).** Messages `{id, kind: "grade" | "eval", passes, played?, budgets}` in; `{id, rung, result}` per finished rung and `{id, done}` out. The page owns cancelling: it terminates the Worker and starts a new one. One Worker at a time.
- **Served files.** `engine-wasm.wasm` and its JSFFI glue `ghc_wasm_jsffi.js` are served from `web/engine/` like any other file. `Server.mimeType` gains `.wasm` → `application/wasm`. They are **not committed**: CI and the release workflow build them with ghc-wasm-meta and put them into the archive. A dev server without them simply has no trainer (Delta: No engine, no trainer).
- **Server, training games.** `NewGame` gains an optional `training: true`; the Game gets `training: true` back. `POST /api/v1/games/{id}/takeback` undoes the last complete move of the human and the bot's reply. The server rebuilds the game by replaying its passes minus those moves with the engine it already uses for games (`replay` from a pass list), so no new rule code. A training game is never marked for an own history (R19's consent check skips it), and admin entries and stats show it as its own kind.
- **Frontend (existing `web/app.js`, `web/replay.js`, `web/board.js`).** The replay's move list gets a verdict column; the board gets an evaluation bar and a dashed line layer; the start screen gets "Trening". No framework and no build step (ADR 0001); the trainer is loaded only when switched on, so other screens do not download the engine.
- **CI.** A new `wasm` job builds the engine and checks identity: `grade-wasm bench` checksum equals `bench/ref-search-learned-mlp-250000.csv`, and `grade-wasm choose` for `ab2`, `ab4`, `ab-retreat4` equals the native build of the same program. It runs on any change under `src/` or `wasm/`. The docs-only and learn-only routes of `classify-changes.sh` skip it.

Consumers and dependencies: the own-history replay (E54) and the start screen (E58) gain entries; the admin view gains a kind. Nothing depends on the training mode.

## 📝 Data Model

No persistent data. A training game lives in memory like any game and is saved for the admin view as today (D35), marked `training`. Grades and lines are not stored anywhere: the browser recomputes them. No personal data is added.

## 📝 API Contracts

All additive (`BACKWARD_COMPATIBILITY.md`, wire format); `docs/api.md`, `test/ApiSpec.hs`, `test/web/mock-server.mjs` and `web/` change together.

- **`POST /api/v1/games`**: `NewGame` gains `training` (boolean, optional, default `false`). Ignored by series and pvp starts.
- **Game**: gains `training` (boolean, always present).
- **`POST /api/v1/games/{id}/takeback`**: empty body. `200` Game, after removing the last complete move of the human and every bot move after it. `404` unknown game; `409` with code `not-training` for an ordinary game, `nothing-to-take-back` when the human has not moved yet. Works on a finished training game: the result is cleared and the game continues.
- **Admin:** EntryList items and Stats gain `kind=training` (counted apart from `game`). Own history never lists a training game.

## 📝 UI/UX

Polish strings, as the rest of the app; the board and controls follow the design system.

- **Start screen:** a fourth choice, "Trening", next to playing the bot, a series and a person. It asks for the level and the board size, as "Graj z botem" does.
- **Training game screen:** the game screen with:
  - an **evaluation bar** at the board's long side (win chance of the human's side), tinted by depth, with the rung label;
  - the **line**: dashed passes on the board, from the current position, hidden by a toggle "Pokaż linię";
  - a **move list with verdicts**: each complete move with its icon, tinted by depth; the last one may still be deepening;
  - **"Cofnij"** (take back), always enabled while the human has a move to take back;
  - for the human's latest move, the verdict, the win chance before → after, and "Lepszy był: …" with the engine's move when it differs.
- **Replay of an own game:** a switch "Trener" in the replay bar. Turning it on loads the engine (with a short "Wczytuję analizę…"), grades every move at 200k in order (a progress text "Analiza: 12 / 37"), and shows the same evaluation bar, line and verdict icons. Selecting a move deepens it to 1M.
- **Colours:** a new design token `--depth-0` … `--depth-3` (paper → green) with a dark-theme variant from black. The label text is always present (`20k`, `200k`, `1M`, `✓`).
- **Accessibility:** the verdict is a word in the icon's `aria-label` and tooltip ("błąd, analiza 200k"); the evaluation is a number as well as a bar.

Mockups (proposals, not accepted designs): `assets/training-mode/mockup-01-training-game.png`, `assets/training-mode/mockup-02-review.png`.

## 📝 Edge Cases & Failure Scenarios

- **No WebAssembly, the engine file missing, or the engine failing to start:** no trainer switch, no "Trening" button; everything else works.
- **The engine crashes or runs out of memory mid-analysis:** the Worker reports an error, the page shows "Analiza przerwana" on that move and restarts the Worker for the next request; the game is unaffected.
- **A slow phone:** rungs arrive late; the colours stay pale and the labels say `20k`. Nothing blocks play.
- **The player moves while a rung runs:** the Worker is terminated and restarted for the new position; the half-finished rung is dropped.
- **Takeback during a pending bot reply:** the UI disables "Cofnij" while a pass request is in flight; the server applies requests in order.
- **Takeback after the game ended:** the training game reopens; the result screen closes.
- **A grade that changes with depth:** the icon changes; the move list does not reorder. The colour and label explain why.
- **The engine disagrees with the server about legality:** cannot happen for the same build (CI identity check), and the server stays the judge. A grade for a position the reactor cannot replay is shown as "—".
- **A very long game in review:** grading proceeds in order and the player can browse meanwhile; leaving the replay terminates the Worker.

## 📝 Risks & Impact Review

- **Wire format (hard to reverse after release):** `training`, `takeback`, `kind=training`. All additive, pre-release, documented with tests.
- **Engine change (PV):** touches `Search`; guarded by `TableSpec` and the bench references, as the 64-bit key fix was.
- **Download size:** about 0.7 MB gzipped (0.6 MB with `wasm-opt`), loaded only when the trainer is used.
- **CI time and toolchain:** a second GHC (ghc-wasm-meta) in CI and the release workflow; a cached store keeps the job to a few minutes.
- **Misleading grades:** about 5–13% of graded middle and late moves change class between 200k and 1M. The depth colour and label make that visible instead of hiding it.
- **Product direction, not a rule violation:** the training mode rests on the owner's wish, with A12 untested.

## 📝 Decisions in play

- **N04** ("Replay or take-back during an unfinished game or match"): **superseded for training games only.** The owner chose unlimited takebacks in a training game (brief, Resolved unknowns, "Where it appears"). Ordinary games, series, pvp and matches keep N04. The product brief's row needs the owner's superseding entry when this spec is approved.
- **N05** ("Server or wire-format changes, saved or exported replays, move notation"): it scopes the replay feature, which stays unchanged. The training game's wire additions are a separate feature; no replay is saved or exported.
- **R10, ADR 0001 point 6, ADR 0002 (accepted 2026-12-26):** the browser engine is advisory and built from the server's code; the server stays the only judge of legal moves.
- **R19:** a training game never enters the own history.
- Owner decisions after step 1b (2026-12-26): no brilliant; early moves exact only; depth as colour.

## 📋 Phasing

1. **Phase 1, engine and delivery (no UI):** the PV line, the grading export, the CI wasm job with identity checks, serving `web/engine/`. Shippable: nothing visible changes.
2. **Phase 2, review trainer:** the trainer switch in the own-history replay. Shippable on its own: a logged-in player can review saved games.
3. **Phase 3, training game:** `training` and `takeback` on the server, "Trening" on the start screen, live grading. Shippable on top of phase 2 (it reuses the trainer's views).

## 📋 Implementation Plan

### Phase 1: Engine and delivery

1. **Principal variation in the search.** `Iteration` gains `itLine` from the table's best-child chain; native results unchanged (`TableSpec`, bench references); a `SearchSpec` test that the line starts with `itMove` and every step is legal.
2. **Grading export.** `Grading` gains `gradeMove :: Model -> Int -> B.Position -> Move -> MoveGrade` (scheme 1b, no rungs), shared by `gradeGame`; `GradingSpec` checks it equals `gradeGame`'s rows.
3. **Reactor exports.** `engine-wasm` gains `grade(passes, played, nodes, cb)` and takes Game `passes` (points); `analyse` returns `itLine`. A Node test (`wasm/run/`) checks the grade rows equal `bot-tune grade --scheme 1b` with no rungs on a fixed game.
4. **CI wasm job.** Build with ghc-wasm-meta (cached), run the bench and `choose` identity checks; add `src/**` and `wasm/**` to the full route in `classify-changes.sh` and `SDLC.md`.
5. **Release and serving.** `release.yml` puts `engine-wasm.wasm` and `ghc_wasm_jsffi.js` under `web/engine/` in the archive; `Server.mimeType` serves `.wasm` as `application/wasm`; `web/engine/` is git-ignored.

### Phase 2: Review trainer

6. **Worker and client module.** `web/engine/worker.mjs`, `web/engine/shim.mjs` (step 2's WASI shim), `web/trainer.js` (budgets ladder, cancel by terminate, feature detection). `node web/check.mjs` gains a test with a fake Worker.
7. **Depth tokens and icons.** `--depth-0…3` in `tokens.json`/`tokens.css` (light and dark), verdict icons and labels in `strings.js`.
8. **Trainer in the replay.** The switch in the replay bar of an own-history game; verdict column; evaluation bar; dashed line layer in `board.js`; deepen on select. UI test in `test/web/` with the mock server and a stub engine.

### Phase 3: Training game

9. **Server: `training` flag.** `NewGame.training`, `Game.training`; own history and admin stats skip / separate it; `ApiSpec`, `HistorySpec` tests.
10. **Server: takeback.** `POST /games/{id}/takeback` by replaying the pass prefix; a `RulesSpec`-style property that a takeback equals replaying the prefix in both engines (R10); `409 not-training` / `nothing-to-take-back`; reopening a finished training game; `ApiSpec` tests including the refusal on an ordinary game.
11. **Start screen and training screen.** "Trening" entry; live grading of both sides' moves; "Cofnij"; "Lepszy był"; mock server and UI test.
12. **Docs.** `docs/api.md`, `docs/engine.md` (grading export, PV), `BACKWARD_COMPATIBILITY.md` rows for the new surfaces, product brief N04 supersession row (owner).
13. **Archive the Delta** into `.ai/specs/capabilities/training-review.md` and `.ai/specs/capabilities/training-game.md`.

## Resolved assumptions (autonomous defaults)

| # | Question | Default chosen | Rationale |
|---|---|---|---|
| Q1 | One spec or two (training game and review trainer are each deployable alone)? | One spec, three independently shippable phases | The brief defines one training mode; both share the engine, the Worker and the views. Phases keep the PRs separate. |
| Q2 | Budgets? | Ladder 20k → 200k → 1M, each a full deterministic grading; review at 200k with 1M on demand | Step 1b measured 200k vs 1M; the ladder gives an instant provisional verdict and identity with native at every rung. |
| Q3 | How is depth mapped to colour? | Four steps by rung (paper, 20k, 200k, 1M/proven), plus a text label | Discrete rungs match what was measured; a label keeps it accessible. |
| Q4 | Deadline inside the search? | No; cancel by terminating the Worker | Each rung is node-bounded; avoids a search change. Revisit if restarts are slow. |
| Q5 | Does a training game count anywhere? | Not in own history or ordinary stats; saved for the admin view as kind `training` | The brief says it doesn't count; the admin still sees usage. |
| Q6 | What does a takeback undo? | The human's last complete move and the bot's reply; unlimited; also reopens a finished training game | Returns the player to their own turn, as chess.com does. |
| Q7 | Store grades on the server or in the browser? | Neither in v1; recompute | Least new surface; N05 spirit; no personal data. |
| Q8 | Grade the bot's moves live too? | Yes, both sides, after each complete move | The brief: both sides, live and in review. |
| Q9 | Who can use it? | Training game: anyone; review trainer: logged-in players (own history only) | The brief places review in own history; the result screen's replay is not extended in v1. |
| Q10 | Per-device budgets? | None in v1; the ladder degrades gracefully | No phone measurements yet; add caps if players complain. |
| Q11 | Profile the alpha-beta bots in wasm? | Not needed for v1 | Without brilliant the grader runs no ladder bots. |

No assumption needs human confirmation before merge; N04's supersession for training games was the owner's choice in the brief and only needs its product-brief row.
