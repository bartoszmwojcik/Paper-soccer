# Capability: training-game

A training game against a public level: graded live on both sides, with unlimited takebacks, and kept nowhere.

- **Source:** `.ai/specs/2026-12-26-training-mode.md` › Delta › Capability: training-game (archived at the end of phase 3, Implementation Plan step 14)
- **Archived:** 2026-12-26
- **Stories:** E61-S01 (#363, the N04 row), E61-S02 (#364, training games), E61-S03 (#365, takebacks)
- **Depends on:** training-review (`training-review.md`: the trainer, its views and the engine availability rule); `docs/api.md` › Training games (`NewGame.training`, `Game.training`, `POST /api/v1/games/{id}/takeback`)
- **Decisions:** N04 is superseded for training games only; ordinary games, series, PvP games and matches keep it. R19, D35: a training game is never saved.

This file states the capability as it now stands. A later change edits it through a new spec's Delta (ADDED / MODIFIED / REMOVED requirements).

## Requirements

### Requirement: Training game against a public level
The system SHALL let any player, logged in or not, start a training game against any public level and board size. A training game is graded live, and it does not count anywhere: it is not saved to the data directory, not added to an own history, and not in the admin view or its statistics.

#### Scenario: Starting a training game
- WHEN a player opens "Trening" on the start screen and picks a level and a board size
- THEN a game starts with the trainer on, and each complete move, the player's and the bot's, gets a verdict that deepens while the player thinks

#### Scenario: Not kept
- WHEN a logged-in player with "store my games" ticked finishes a training game
- THEN the game is not in "Moje gry" and not in the admin view

### Requirement: Unlimited takebacks in a training game
The system SHALL let the player take back their last complete move together with the bot's reply to it, any number of times, in a training game only. On a finished training game, a takeback reopens it.

#### Scenario: Taking back a blunder
- WHEN the player's move is graded a blunder and the player presses "Cofnij"
- THEN the board returns to the position before that move, with the player to move, and the grades of the removed moves disappear

#### Scenario: Not in an ordinary game
- WHEN a client asks to take back a move in a game that is not a training game
- THEN the server answers `409 not-training` and the game is unchanged

#### Scenario: Mid-move
- WHEN the player has made some passes of an unfinished move and presses "Cofnij"
- THEN those passes are removed first, back to the start of the player's move

### Requirement: The trainer's proposal for the next move
Added by the training-mode spec's Addendum (E63-S01 #374, 2026-12-27). The system SHALL let a player in a training game, at their turn and before their first pass, ask for the trainer's best complete move from the current position. It is drawn in the trainer's green pen until the player's first pass, a takeback or a second press. Nothing SHALL be drawn in place of a move already played.

#### Scenario: Help with the next move
- WHEN the player presses "Propozycja trenera" at their turn
- THEN the trainer's best move is drawn in green, and their first pass removes it

#### Scenario: Help with the move just played
- WHEN the player presses "Cofnij" and then the button
- THEN the proposal is drawn for the position before the move taken back

### Requirement: The bar between a move and its analysis
Added by issue #391 (2026-12-28). After each move, the player's or the bot's, the system SHALL keep the bar at the player's win chance it showed last, provisional ("…", no tint), until the new position's first result, as training-review's requirement "The bar before a position's first result" states. A new training game starts with a neutral bar.

#### Scenario: Right after a move
- WHEN the player makes a move and the bot replies, and the new position is not analysed yet
- THEN the bar keeps the last value with "…" and then moves straight to the new one, never through 50% or "—"

## As built

- **Start:** the start screen's door "Trening" / "Training" (issue #383), shown only with `Config.engine` true and WebAssembly, opens `#new/training`: the level, who-starts and pitch pickers of the bot setup, without "Rozgrywka" and the creator sections; without the engine `#new/training` falls back to `#new/bot`. "Zacznij trening" posts NewGame with `training: true` (a single game, never a series); "Zagraj jeszcze raz" after a training game starts another one, and "Zmień ustawienia" returns to `#new/training`. `#new/bot` has no training choice.
- **Screen:** the game screen with "· trening" in the subtitle, the evaluation bar (the human's win chance), "Propozycja trenera" (the engine's line and "Pokaż linię" are gone), the move list with both sides' verdict pills (the whole ladder to 1M, the human's moves first; the first 10 moves at 20k only, while the position on the board climbs to 1M for the bar and the proposal, #389), and a card for the human's latest move: its verdict, "Szansa na wygraną: a% → b%" (#400: a: after the better of the played move and the engine's move, b: after the played move, both at the verdict's rung) and "Lepszy był: …" (the arrows of the engine's move, read from its line's points) when the engine's move leads to a position more than 2 points better for the mover, or to a proven win the played move does not reach. While the better move is shown on the board, the bar shows the position after it (#400).
- **"Cofnij":** beside "Poddaj partię", and on the result card of a finished training game. Disabled while a pass request is out or the bot's passes are drawn. It posts the takeback, redraws from the returned Game and calls `trainer.takeback(passes)` (cancel and re-queue; removed grades disappear, the cache keeps the rest); from the result card it reopens the game on `#game/<id>`. `409 nothing-to-take-back` says "Nie ma ruchu do cofnięcia.", `409 busy` asks to try again; neither changes the board.
- **Server side:** `NewGame.training`, `Game.training`, the takeback endpoint and its cases are specified in `docs/api.md` › Training games and tested in `ApiSpec`, `HistorySpec` and `TakebackSpec` (a takeback equals replaying the prefix in both engines, R10).
- **Code:** `web/app.js` (`startGame`, `takeback`, Training mode section), `web/api.js` (`takeback`), `web/index.html`, `web/strings.js` › `trainer`.
- **Tests:** `test/web/ui.test.mjs` › training game (the start screen's "Trening" door and `#new/training`, `training: true`, live pills of both sides, the last-move card, the phone layout, "Cofnij" with its grades, `busy` and `nothing-to-take-back`, disabled while a pass is out, reopening a resigned game, a start from `#new/bot` that is ordinary).
- **Screenshots:** `.ai/specs/assets/training-mode/impl-02-training-game.png` (the real wasm engine, mid-ladder), `impl-03-training-game-phone.png` (390 px, the UI test's stub engine).
- **The trainer's proposal (E63-S01):** the same chip on the training game's screen, at the player's turn before their first pass; removed by the first pass, "Cofnij" or a second press. UI test `proposalGame2`. Screenshot: `.ai/specs/assets/training-mode/impl-06-proposal-game.png`.
