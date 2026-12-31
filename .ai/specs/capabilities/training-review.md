# Capability: training-review

The trainer of an own game's replay: verdicts per complete move, the player's win chance and the engine's line, computed in the browser.

- **Source:** `.ai/specs/2026-12-26-training-mode.md` › Delta › Capability: training-review (archived at the end of phase 2, Implementation Plan step 14)
- **Archived:** 2026-12-26
- **Stories:** E60-S01 (#361, the queue and the Worker), E60-S02 (#362, the screens)
- **Depends on:** own game history (`.ai/specs/2026-12-25-own-game-history.md`, E54), the browser engine (ADR 0002, `docs/engine-protocol.md`, `Config.engine`)

This file states the capability as it now stands. A later change edits it through a new spec's Delta (ADDED / MODIFIED / REMOVED requirements).

## Requirements

### Requirement: Trainer switch in the replay of an own game
The system SHALL offer a trainer switch in the replay of a game opened from the player's own history, when the server serves the engine and the browser supports WebAssembly. When it is on, each complete move in the move list shows its verdict icon, and the board shows the player's win chance and the engine's line for the current position, all computed in the browser.

#### Scenario: Turning the trainer on
- WHEN a logged-in player opens a finished game from "Moje gry" and turns the trainer on
- THEN every move gets a 20k verdict in game order, then a 200k verdict, then a 1M verdict (the move on the board first after the 20k pass), except the first 10 moves, which stay at 20k until the player steps to or clicks one (#389), and the current position shows the win chance and the line

#### Scenario: Turning the analysis on rewinds the game
Added by #413 (2026-12-30). The switch is named "Analiza gry" / "Game analysis" (it was "Trener").
- WHEN the player turns "Analiza gry" on, from the final position, from mid-game or during auto-play
- THEN the replay jumps at once to the empty board (as ⏮, no pass-by-pass animation), auto-play stops, ⏮ and ◀ are disabled, ▶ steps from the first move, and the analysis starts; turning it off keeps the position on the board. The same holds in the admin view's review. Opening a game without pressing the switch still shows the final position.

### Requirement: The analysis on the result screen
Added by #414 (2026-12-30). When a game ends, the result screen SHALL offer one "Analiza gry" / "Game analysis" button among its actions, after a game against the bot, each finished game of a series, a training game and a person-vs-person game (for its two players, not a viewer), when the server serves the engine, the browser supports WebAssembly and the game has passes. It opens the same analysis as the review of an own game, from the passes the browser holds, so it works for a guest and for a game that is not stored; nothing of it is fetched before the press and nothing is sent to the server. The replay bar shows no second switch there.

#### Scenario: One press after the game
- WHEN a player (logged in or not) presses "Analiza gry" on a result screen, including after a resignation
- THEN the game rewinds to the empty board with the analysis running, ▶ steps from the first move, and pressing again turns it off and keeps the position

#### Scenario: The other result buttons
- WHEN the analysis is on
- THEN "Zagraj jeszcze raz", "Następna gra", "Cofnij" of a training game and the rematch still work, a rematch offer arriving is shown without resetting the analysis; leaving the screen or starting another game turns the analysis off, and the next result opens with it off; turning it off after a training game brings back the game's own trainer

#### Scenario: Deepening one move
- WHEN the player selects a move whose verdict comes from 200 000 nodes
- THEN that move's positions are evaluated to 1 000 000 nodes ahead of the other moves, on a slow device too, and its icon's ring inks in (and its grade may change) and the bar turns fully green when the rung finishes

#### Scenario: Early moves
- WHEN a move is among the first 10 complete moves of the game and has no exact verdict
- THEN it shows "—", never inaccuracy, mistake or blunder

### Requirement: Depth shown as colour and as ink
The system SHALL tint the evaluation bar by the deepest rung finished, from the paper colour (white in the light theme, black in the dark theme) to green, and SHALL show the rung as text beside it. Changed by #402 (2026-12-28): each verdict icon is drawn in its grade's colour (`--grade-<mark>`: best ★ green, only move ! teal blue, good ✓ muted green, inaccuracy ?! amber, mistake ? orange, blunder ?? red, missed win ✗ magenta), and the depth shows as the ink of its ring, pencil → ink: 20k dashed, 200k solid, 1M thicker, a proof doubled; the rung label stays beside it.

#### Scenario: A verdict firming up
- WHEN a move's verdict comes from the 20 000-node rung only
- THEN its icon's ring is dashed and labelled `20k`; when the 1 000 000-node rung finishes, the ring is solid and thicker and labelled `1M`, in the colour of the grade found then

#### Scenario: A proof
- WHEN the solver proves the position before or after a move
- THEN the move's icon has a double ring and is labelled `dowód`, and no deeper rung runs for its verdict

### Requirement: The grade beside the ball
Added by #402 (2026-12-28), made smaller by #405. While the replay rests on the end of a complete move with a grade (not "—"), the system SHALL show that grade on the board beside the ball, as a pen-drawn ring filled with paper around the grade's drawn glyph, both in the grade's colour, and SHALL keep it there until the cursor moves to another position, the trainer is turned off or goes down, or the trainer's proposal or a better move is shown. The badge SHALL be about 0.6 of a grid square wide and high (ring diameter about 0.59 of a square; a proof's outer ring a little more), so that it hides little of the passes beneath it, and SHALL stay clear of the ball's ring and inside the board near its edges (#405). The ring's ink follows the depth as the move list's icon does (20k dashed and faint, 200k solid, 1M thicker, a proof doubled). After a forward step it appears once the pen has drawn the move; a deeper rung with the same grade inks the ring in place, while a changed grade pops in afresh.

#### Scenario: The badge stays
- WHEN the player steps onto a graded move and waits
- THEN its badge stays beside the ball until the next step

#### Scenario: No grade, no badge
- WHEN the position on the board is mid-move, or its move is graded "—"
- THEN no badge shows

### Requirement: The bar before a position's first result
Added by issue #391 (2026-12-28). While the position on the board has no evaluation yet, the system SHALL keep the bar at the player's win chance it showed last, in the same trainer (the same game, without turning the trainer off), until that position's first result; the kept value SHALL be marked provisional: no depth tint, the label "…", and "analiza w toku" for a screen reader, never the old number as this position's result. Only the bar keeps its value: the proof note, the verdict pills, the last-move card and "Propozycja trenera" never carry over from another position. With nothing to keep, with the analysis unavailable, or on a position the engine refused, the bar is neutral (50%, "—").

#### Scenario: Stepping to a position not analysed yet
- WHEN the bar shows 62% and the player steps to a position the trainer has not evaluated yet
- THEN the bar stays at 62% with "…" and no tint, then moves straight to the new value when its first rung finishes, never through 50% or "—"

#### Scenario: Nothing to keep
- WHEN the trainer has just been turned on, or another game is opened
- THEN the bar is neutral until the first result: 50%, "—", "…"

#### Scenario: A refused position
- WHEN the engine refuses the position on the board or crashes on it (or on both moves next to it, so it is never analysed), or the analysis is unavailable
- THEN the bar is neutral ("—", no label; "bez oceny" for a refusal, "Analiza niedostępna" for a crash or the engine down, for a screen reader), not the value of another position

### Requirement: The grade compares the positions after both moves
Added by issue #400 (2026-12-28). The system SHALL grade a move by the mover's win chance after the engine's move minus the chance after the played move, never below 0, both at the same rung (scheme 2), after the verdicts from proofs; and SHALL show the proposal's result on the bar while "Propozycja trenera" stands in place of a played move: the player's win chance in the position after the proposal, with that evaluation's own depth label, in progress (#391) until it is ready.

#### Scenario: A move as good as the engine's
- WHEN the played move and the engine's move lead to positions within 2 points of each other for the mover
- THEN the move is graded best, whatever the chance before the move was

#### Scenario: The proposal's result on the bar
- WHEN the player asks for "Propozycja trenera" on a move of either side (#420)
- THEN the bar shows the player's win chance after the proposed move (the player's, also on the opponent's move); stepping away brings back the bar of the position on the board

### Requirement: Engine availability
The system SHALL show the trainer only when `Config.engine` is true and the browser has WebAssembly. If the engine then fails to start, it SHALL say "Analiza niedostępna" in place of the grades, and the replay keeps working.

#### Scenario: Engine not served
- WHEN the server has no engine file (`Config.engine` false)
- THEN the replay has no trainer switch, and nothing is fetched

#### Scenario: Engine fails at start
- WHEN the player turns the trainer on and the engine cannot start
- THEN the move list shows "Analiza niedostępna" and replay works as before

### Requirement: The trainer's proposal in place of a played move
Added by the training-mode spec's Addendum (E62-S01 #373, 2026-12-27); widened to the opponent's moves by #420 (2026-12-31, the owner's answer to Q31). The system SHALL let a player analysing a finished game with the trainer on (the review of an own game, the result screen's "Analiza gry", #414, for guests too) ask for the trainer's best complete move in place of any complete move, their own or the opponent's, a bot's or a person's, whichever side the player had. The board then shows the position before that move, without the move, with the proposal drawn in the trainer's green pen, until the player steps to another position or presses the button again. The bar keeps showing the player's own win chance. The texts say whose move it is: "Twój ruch był ruchem trenera." on an own move, "Ruch rywala był ruchem trenera." on the opponent's, in English too. The button stays disabled on the empty board, on an unfinished last move, and where the side to move is proven lost. The proposal SHALL never draw, play or send a pass. A training game in progress is unchanged: its proposal is for the player's next move only.

#### Scenario: Asking on an own move
- WHEN the player selects one of their own moves and presses "Propozycja trenera"
- THEN the board shows the position before that move, the played move is hidden, the trainer's best move is drawn hollow in green with its rung label, and the move list keeps the move selected

#### Scenario: A bot's move, or the other person's
- WHEN the selected move is the bot's, or the other person's in a person-vs-person game, and the player presses "Propozycja trenera"
- THEN the board shows the position before that move, the trainer's best move for that opponent is drawn in the same green pen, no "Twój ruch…" text is shown, and the bar shows the player's win chance after the opponent's better move

### Requirement: The proposal is checked against its own result
Added by issue #421 (2026-12-31). In the analysis of a finished game the system SHALL compare the proposal with the played move by the mover's win chance in the positions after each, only at one rung at which both have a result (never two rungs mixed: the deepest such rung). A proposal more than 2 points worse for the mover than the played move there (the threshold of "Lepszy był", #400) SHALL NOT be drawn: the board shows the position before the move with no green move, the bar shows that position, and the text says that the trainer found no better move than the played one ("Trener nie znalazł lepszego ruchu niż Twój." / "… niż ruch rywala."), with the rung. A proposal equal or better is shown as before. Until the position after the proposal has a result at a rung the played move's position also has, the proposal SHALL be marked provisional ("wstępna: wynik po niej jeszcze nieznany"). A deeper result, or a proof found later, re-runs the check: a proposal on screen can be withdrawn. Only the proposal changes: the grades are computed as before (#400 already grades by the better of the two moves, so a withdrawn proposal and the grade agree). Re-searching without a move proven to lose (the issue's part 2) is not part of this requirement.

#### Scenario: A proposal that turns out to lose
- WHEN the player asks for "Propozycja trenera" on a move rated 44% for the mover, and a deeper rung proves the position after the proposal lost (0%)
- THEN the green move is removed, the text says "Trener nie znalazł lepszego ruchu niż Twój. · 1M", and the bar shows the position on the board, not 0%

#### Scenario: A provisional proposal
- WHEN the proposal is drawn before the position after it has a result
- THEN the text line marks it "(wstępna: wynik po niej jeszcze nieznany)" until the result arrives and the check is made

### Requirement: The trainer in the admin view's review
Added by issue #407 (2026-12-28). The system SHALL offer the same trainer switch in the admin view's review (`admin.html#entry/<kind>/<id>`), for every kind of entry and each game of a series, under the same engine conditions, off by default. With it on, the review SHALL show what the player's review shows (grades with their depth, the badge beside the ball, the bar, the progress, the proven result, "Propozycja trenera"), and the bar SHALL always name whose chance it shows, on screen and for a screen reader, since the administrator is not one of the players. The analysis runs only in the administrator's browser: nothing is sent to the server or saved.

#### Scenario: A game against a bot
- WHEN the administrator turns the trainer on for a game against a bot (single or in a series)
- THEN the bar shows the player's chance as that player sees it, named "gracz", and "Propozycja trenera" is offered on both sides' moves, the player's and the bot's (#420), with the same check (#421)

#### Scenario: Person vs person, or a bot match
- WHEN the entry is a person-vs-person game or a bot match (its random opening moves included)
- THEN the bar shows the chance of the side that started (`first`), named by nickname or bot id, and "Propozycja trenera" is offered on both sides' moves

#### Scenario: An unfinished entry
- WHEN the entry is still on or abandoned
- THEN its complete moves are graded and an unfinished last move gets no grade

#### Scenario: Leaving the game
- WHEN the administrator picks another game of the series, opens another entry, goes back to the list or logs out
- THEN the analysis stops and its Worker is terminated; finished results are kept while the page is open, so going back to a game does not analyse it again; another entry opens with the switch off

## As built

- **Where:** the chip "Analiza gry" (was "Trener" before #413) in the replay bar of `#history/<game|series|pvp>/<id>`, and the button "Analiza gry" among the actions of the result screen (#414, which supersedes spec Q9). Off on every opening; leaving the replay closes the trainer and terminates its Worker.
- **Views:** a verdict pill after each move-list entry (the icon and its ring in `--grade-<mark>`, the ring's ink by depth, the rung label, the word and depth in `aria-label` and the tooltip); the evaluation bar beside the board (upright on the long side, filling from the bottom; below 720 px it stands in the sheet's own left margin, as tall as the sheet, with the number in the sheet's bottom-left corner, so it is on screen whenever the pitch is and the pitch keeps its size, #390; `role="meter"`, a number and the rung label); the trainer's proposal ("Propozycja trenera") in place of the engine's line, which is no longer drawn; the progress "Wczytuję analizę…" → "Analiza 20k: n / N" → "Analiza 200k: n / N" → "Analiza 1M: n / N" (and the device-cap note) under the board; past 20k it counts only the moves from k 10 on (#389). A move-list click takes that move to 1M first, past the device cap too; an early move climbs only when opened.
- **Code:** `web/trainer-view.js` (the screen parts, shared with the admin view), `web/app.js` (Training mode section: which trainer the screen wants), `web/board.js` (`line()`), `web/trainer.js` (queue, ladder, cache, device cap), `web/engine/worker.mjs`, `web/strings.js` › `trainer`, `web/app.css` (Training mode), tokens `--depth-0…3`.
- **Tests:** `node web/check.mjs` › trainer (the queue with a fake Worker); `test/web/ui.test.mjs` › training mode (the switch absent without the engine or WebAssembly and nothing fetched, the review against `test/web/stub-engine.mjs`, an engine that does not start).
- **Screenshots:** `.ai/specs/assets/training-mode/impl-01-review.png` (the real wasm engine: move 4 deepened to 1M, proofs labelled `✓ dowód`, the line from the position on the board), `impl-04-review-stub-engine.png` (the UI test's stub engine).
- **The admin view's review (#407):** the same chip "Analiza gry" in the replay options of `admin.html#entry/<kind>/<id>`. The trainer's screen parts are one shared module, `web/trainer-view.js` (`createTrainerView(host)`: opening and closing, the pills, the badge, the bar, the progress, the proof, the proposal, the training game's better move), driven by `web/app.js` and by `web/admin.js`, each telling it where its board stands. The admin's bar is named under the board ("Szansa na wygraną: Ola") and in the meter's `aria-label`; its texts speak of the player, not of "you" (`strings.js` › `admin.trainer`). The admin's move list scrolls on its own beside the board, like the player's (#369). UI test `adminTrainer`. Screenshots: `.ai/qa/issue-407/`.
- **The trainer's proposal (E62-S01):** the chip "Propozycja trenera" in the trainer bar; `web/app.js` › The trainer's proposal, `web/board.js` › `proposal()`, tokens `--pen-trainer`, `--stroke-pen-trainer`, `--stroke-pen-trainer-core`; UI tests `proposalReview` (an own and a bot's move, #420), `resultAnalysis` (the other person's move on the result screen, #420), `proposalBar` (provisional, #421) and `proposalWithdrawn` (#421); `adminTrainer`; the check itself in `test/web/trainer-suggested.test.mjs` (`proposalCheck`). Screenshot: `.ai/specs/assets/training-mode/impl-05-proposal-review.png`.
