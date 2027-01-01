# Changelog

All notable changes to Paper Soccer are recorded here. Versions follow the
package version in `paper-soccer.cabal` (PVP: `0.1.0.0` is released as tag
`v0.1.0`). The release workflow (`.github/workflows/release.yml`) publishes the
section of the tagged version as the GitHub Release notes.

## [Unreleased]

### Added
- ✋ **Take back a pass and confirm the move** (#440): every pass of your own move can be taken back ("Cofnij podanie", Backspace or Ctrl+Z) until the move is confirmed; the pass that ends the move is drawn provisional and waits for "Zatwierdź ruch" or a second tap on the ball (not a fast double tap). An own goal is named before confirming. In every game a person plays; the opponent sees the provisional passes. Where a turn has a limit, a finished move confirms itself after a minute. API, additive: `hold` on a pass, `POST …/passes/undo`, `POST …/confirm`, Game and PvpGame `pending`, `awaitingConfirm`, `pendingResult`, PvpGame `confirmDeadline`, and the codes `move-not-confirmed`, `move-not-finished`, `nothing-pending`, `pending-changed`.
- ⏱ **A turn clock** (#441): "⏱ 7:42" stays at the top of the board, also on a phone, for both sides once two minutes of a turn have passed, with ⚠ and an outline in the last minute; in games between two people and in tournament games, now also against a bot (API, additive: `now`, `turnDeadline`, `confirmDeadline` on a tournament bot game).
- ⏳ **Who waits for you in a tournament** (#442): "Twoje mecze" lists the matches still to play first ("Do rozegrania", with their number), with "X czeka na Ciebie" at the top, then the decided ones; "Mecze" shows the unplayed pairs first; "Moje turnieje" on the start screen shows who waits for you and refreshes itself. API, additive: TournamentSummary `waiting`.
- ✨ The trainer's proposal also works on the opponent's moves (bot or person) in every analysis of a finished game: own review, result screen, admin view (#420).
- 🗑️ **Ask for an account to be deleted** from the privacy page, without logging in (#417): for a player who lost the phone with the app. The request waits 30 days, any use of the account cancels it (the player is told once), and then the administrator deletes the account or rejects the request in the admin view; nothing is deleted automatically. Every request gets the same answer, with limits per account, per network address (held only in memory) and per day. API, additive: `POST /api/v1/account/delete-request`, `/account/delete-notice-seen`, `/admin/accounts/{username}/reject-delete`, Account `deleteRequestCancelled`, AccountRow `deleteRequest`; new flag `--trusted-proxy`.
- 🏷️ **The installed version** at the bottom of the start screen and of every tab of the admin view (#411): `v0.4.0` for a release (linked to it on GitHub), the short commit for any other build (linked to the commit), `dev` when unknown. It comes from a `build.json` written when packing a release or deploying, so it changes with a deployment and a reload. API, additive: Config `build`.
- 🧐 **"Game analysis" on the result screen** (#414): one press after a game against the bot, a game of a series, a training game or a game against a friend rewinds it and grades every move, from the passes the browser already holds, so guests and unstored games get it too. The other result buttons keep working; a new game turns it off.
- 💾 **Keep a game you just analysed** (#415): a guest analysing the game just ended is told it is not saved, and can log in or create an account in a dialog over the analysis; the game (for a series, the series with its finished games; against a friend, only your own seat) then goes into "My games", and the analysis stays open where it was. A reload while switching to the authenticator app keeps the offer. A training game gets only the notice. API, additive: `POST /api/v1/account/games` and the codes `game-not-over`, `not-your-game`, `seat-taken`, `training-not-saved`.

### Changed
- 🐢 The trainer calls a device slow, and stops its analysis at 200k ("Wolne urządzenie"), only when a 20k evaluation takes over 2 s, no longer 1.5 s (#447).
- 🐛 The trainer's proposal is checked against its own result: more than 2 points worse for the mover than the played move (same depth) is withdrawn with "Trener nie znalazł lepszego ruchu…"; provisional until its result is known (#421).
- ↩️ In a training game "Cofnij" is now "Cofnij ruch" (Take back move), apart from "Cofnij podanie" (#440); the sentence "na ten ruch zostało…" above a game between two people is replaced by the turn clock (#441).
- 🔎 In the review of an own game and in the admin view's review, "Trainer" is now **"Game analysis"** ("Analiza gry"), and turning it on rewinds the game at once to the empty board and stops auto-play, so the analysis is followed from the first move; turning it off keeps the position (#413).
- 🔒 The privacy page says, under "What there is not", that the site does not ask who you are (name, address, phone, email) and that the username and nickname only tell players apart; the "not legal advice" line is gone (#416).

## [0.5.0] - 2026-12-29

Accounts you can delete, a page that says what the site stores, and the trainer
in the admin view.

### Added
- 🗑️ **Delete your account** (#408): "Delete the account" on the account screen asks for a fresh code from the authenticator app, then removes the account, its secret and every session on every device. Your saved games stay for the statistics without any link to you: in the games stored in "My games" the account mark, the browser id and, in games against a friend, your nickname ("deleted account") are removed; games played with storing games unticked were never linked to the account and keep the nickname they were played under. The username is free with an empty history. If the server cannot save the cleaned games, the deletion answers an error and keeps the account, and trying again completes it. The administrator can delete an account too, in the Accounts tab.
- 🔒 **Privacy page** (#408): `privacy.html`, in Polish and English, linked from the start screen and beside the create-account form, says what the site stores, why, for how long, what it does not store, and how to delete the account or complain. Who runs the site comes from the new server option `--operator-file FILE`; with accounts on and no such file the server warns at start.
- 📚 **"I want to store my games"** on the create-account form, ticked at first (#409): a new account keeps its games in "My games" from the first one, unless the player unticks the box. It is a feature of the account, changeable at any time on the account screen, not a consent (D54).
- 🧑‍🏫 **The trainer in the admin view's review** (#407): the same "Trainer" switch as in the player's review, for every kind of entry, with the win-chance bar naming whose chance it shows. The admin's move list no longer scrolls the whole page while stepping (#369).
- API, all additive: `POST /api/v1/account/delete`, `POST /api/v1/admin/accounts/{username}/delete`, the `409` code `account-unreadable`, Config `operator`, and the optional `storeGames` of `POST /api/v1/account/confirm`.

### Changed
- 🏷️ The grade badge beside the ball is about 30% smaller, with thinner lines, so it hides fewer passes in a review (#405).

### Fixed
- 🟨 In the dark theme "Back to my games" on its sticky note was light text on yellow (1.27 : 1); it now uses the sticky note's dark ink (#404).

## [0.4.0] - 2026-12-28

A trainer that grades every move, in a training game or in the review of your
own games, and a rematch against a friend.

### Added
- 🎓 **Training mode** (E59–E63): "Training" on the start screen opens a game against any bot level in which the trainer grades every complete move, yours and the bot's. The door shows only where the server carries the browser engine and the browser has WebAssembly.
  - **Grades:** ★ best, ! only move, ✓ good, ?! inaccuracy, ? mistake, ?? blunder, ✗ missed win, each hand-drawn in its own colour. A grade compares the position after the move with the position after the trainer's own move, both analysed equally deep (#400). The first 10 moves show only proven verdicts.
  - **The last-move card** grades the latest move of each side and gives your win chance after the best move and after the one played. "Better was" appears when the trainer's move is more than 2 points better or keeps a proven win, and "The bot should have played" after a bot's mistake or worse; both draw that move on the pitch in green (#385).
  - **The win-chance bar** stands beside the pitch, on a phone too (#390), and keeps its last value until the new analysis arrives (#391).
  - **"Trainer's move"** draws the trainer's best move for your next turn in green. It never plays a pass for you.
  - **"Take back"** undoes your last move with the bot's reply, any number of times, also after the game has ended. A training game is never saved: not in the data directory, not in "My games", not in the admin view.
  - **A proven position** says "Win in 2 moves" / "Lost in 3 moves", counting your own moves (#380).
- 🔎 **The trainer in a review**: logged in, open a game from "My games" and turn on "Trainer". The move list and a badge beside the ball show each move's grade, "Trainer's move" shows the better move in place of one of yours, and the whole game is analysed on its own, the move on the board first.
- 🧠 **The browser engine**: the server's own engine compiled to WebAssembly (ADR 0002), so grading costs the server nothing. The analysis deepens from 20,000 to 200,000 to 1,000,000 nodes; the ring around a grade shows how deep it went, and an earlier grade can still change. A slow device stops at 200,000, and the first 10 moves at 20,000 unless you open them (#389). CI checks that the browser engine and the native one give identical results. The release archive carries it; from a checkout, build it with `wasm/build.sh`.
- 🤝 **Rematch** after a game against a friend (#395): either player presses "Rematch" on the result screen, the other sees it at once and answers "Play" or "No, thanks". When both agree, both browsers move to a new game with the same pitch and nicknames, and the player who did not start last time starts. No new link or code is needed, and nobody else can join. A proposal can be withdrawn and lapses after 10 minutes.
- API, all additive: Config `engine`, `NewGame.training`, `Game.training`, `POST /api/v1/games/{id}/takeback`, `POST /api/v1/pvp/{id}/rematch`, `…/rematch/cancel` and the PvpGame field `rematch`. The browser engine's own protocol is in `docs/engine-protocol.md`.
- `bot-tune`: `grade-games` and `grade`, the trainer's grading offline, used to measure how stable the grades are.

### Changed
- "My games": each saved game is one line on a desktop, in columns that line up, and at most two lines on a phone, so many more fit on the screen. "To the start screen" stays at the top while you scroll (#396).
- The pitch has the same size in a game, a training game and a review (#387).
- Game screens: the sentence that counted the last move's passes and bounces is gone, which leaves more room above the board on a phone. Screen readers still hear it.
- Development: `scripts/check.sh haskell` and `scripts/check.sh web` run the validation commands, through `offload` on an idle machine where one is set up, otherwise in place (#399).

### Fixed
- Replay: the board stays in view while you step through a long game.

## [0.3.0] - 2026-12-25

Play a friend on their own device, log in with an authenticator app and keep
your own games, a redesigned start screen, and a level 5 that searches twice
as fast.

### Changed
- 🏠 **A new start screen** (E55–E58): the start screen is now a front page with the pitch, a short demo rally that ends in a goal, two cards ("Play the bot", "Play a friend"), the row to join with a code and three rule notes. Each card leads to its own setup steps (`#new/bot`, `#new/person`), with the pitch asked last; the level chips show the rank only, and the choices are remembered for next time. A corner toolbar (PL | EN, theme, account button and menu) replaces the settings panel and the account line. Below 600 px wide, a game's header shrinks to the corner row and one line. The host's waiting screen leads with the game code, a short link `#k/<code>`, its QR code and one message to share; opening `#k/<code>` goes to the join form or says why the code does not work. NewPvp takes an optional `linkBase`, and the host's waiting game has a new field `qr`.
- ⚡ **A faster level 5** (E48): the search reads a point's legal moves in one step, the move generator and the transposition table work without lists and copies, and the learned evaluation reads its features from the bitboards. Level 5 plays the same moves at the same node count, but searches about 2.05× as many nodes in its 1 s, which made it about 60 Elo stronger (95% +28 … +98, 400 timed games). Run the server with `+RTS -A64m -RTS` to get the full speed-up.

### Added
- 📚 **Own game history** (E54): a logged-in player can tick "I want to store my games for future review" on the account screen. From then on, every game and series against a bot that they start, and every person-vs-person game they create or join, goes into their own history. In a person-vs-person game each player's box counts only for their own side, and each sees the game from their own seat. "My games" in the header lists them newest first, and each one opens read-only with the replay controls of a finished game. Unticking stops new games from being saved and keeps the ones already there. Games played while the box was unticked never enter the history. Only that account can read its history: new endpoints `/api/v1/account/store-games` and `/api/v1/account/history`, and the Account gets `storeGames`. The admin view saves every game as before. Its entries now show the `account` (and, for a person-vs-person game, the `guestAccount`) only when that player's box was ticked, and the Accounts tab shows `storeGames`, `historyGames` and `historyOpens`. The saved formats stay `1`, with only optional fields added, so older files read unchanged.
- 🔐 **Login with an authenticator code** (E53): with `--data-dir` and the new `--accounts-key-file FILE`, a player creates an account with a username and adds it to an authenticator app (QR code, setup key or a link on the phone itself). There is no password and no email. They log in on any device with a 6-digit code and stay logged in until 30 days pass without a visit. Logging out ends only that device's login. A code works once, and wrong codes lock the username for 15 min, doubling up to 24 h. The admin view's new Accounts tab resets an account whose phone is lost and shows a one-time reset code for the player. Secrets are encrypted at rest (AES-256-GCM, new dependency `crypton`), and the session cookie is `HttpOnly; Secure; SameSite=Lax`. Without the flag nothing changes. Play never needs an account. New endpoints are under `/api/v1/account` and `/api/v1/admin/accounts`, and Config has the field `accounts`.
- 🔒 **HTTPS on the home network** (E53): `deploy/caddy-install.sh` installs a pinned, checksum-verified Caddy. `deploy/prodesk1.sh --https` puts it in front of the server with its own local certificate authority, so a phone can test login over HTTPS (`docs/lan-https.md`). `--accounts` creates and passes the accounts key.
- 🤝 **Person vs person** (E52): two people, each on their own device, play one game by an invite link, with a nickname each and no login. "Opponent: person" on the start screen creates the game and shows a link to send. The other person opens it, gives a nickname and the server draws who starts. The side waiting for a move polls every 2 s. An invite nobody joins expires after 1 hour. A player who doesn't pass within 10 minutes on their turn loses by timeout. New endpoints are under `/api/v1/pvp`; each pass and resignation carries its seat's secret token in `X-Seat-Token`.
- 🔤 **Join with a code** (E52): besides the invite link, the host's waiting screen shows a 6-character game code (letters and digits without look-alikes such as O and 0, shown as `K7M 2QX`). The other person types it under "Join with a code" on the start screen instead of opening the link. A PvpGame has a new field `code` (while waiting, otherwise `null`), and the new endpoint `GET /api/v1/pvp/code/{code}` finds the waiting game by its code (`404` for an unknown code, `409 invite-expired` or `game-taken` otherwise).
- Admin view: the new kind `pvp` (person vs person) in the list, its filter, the review with replay and the statistics (`totals.pvp`, `byKind.pvp`, `pvpEndings`, `averageMoves.pvp`). List items have a new field `players`. The saved history format stays 1, and existing files are read as before.
- 📖 `--book FILE`: an opening book for level 5, built offline with `bot-tune` (E50, `docs/engine.md`, "The opening book of level 5"). It is **not** turned on by default and not shipped: in the measured tournament the book made level 5 about 24 Elo weaker, so the public server plays without it.
- `deploy/prodesk1.sh`, the deploy script of the public server, now lives in the repository (`--host` for tests on the home network).
- `bot-tune`: `bench` (level 5's node rate on a fixed corpus, with a checksum that the moves did not change), `from-positions`, the book builder, and `tune/shard.sh`, which spreads one job over several machines.

### Fixed
- Header while logged in (E53, E54): the username in "Logged in as {username}" is now a link to the account screen, where the box "I want to store my games for future review" is. Before, nothing on the page led there once logged in.
- Person vs person while logged in (E53): the host and the guest no longer type a nickname; the game takes the username ("Grasz jako {username}" in place of the nickname field). The nickname kept for games without a login is left as it was.
- Admin statistics: "player won" and "bot won" now count every finished game by its winner, stuck endings too. Before, a game the bot lost by getting stuck counted only as "stuck", so the player's win was missing. The `endings` object of the stats endpoint no longer has `stuck`; a new `stuck` object counts who got stuck (`human`, `bot`).

## [0.2.0] - 2026-12-07

A stronger top level and an admin view of the games played.

### Changed
- 🤖 **Level 5 is a new bot** (`search-learned-mlp`): the search with a small neural network (MLP) as its evaluation, trained from zero by playing itself (E34). In the final tournament it was about 110 Elo above the previous level 5, both by node count and with 1 s per move (owner's decision D38, #191).
- Bot matches: the goal labels are drawn in the pen colour of the side that scored (#192).

### Deprecated
- `search-learned-g3`, level 5 of v0.1.0, is no longer listed in Config. A new game with `"level": "search-learned-g3"` still plays the same bot as before; the id will be removed in a later release. In creator mode the bot stays in the catalogue as `search-learned-g3:200000` (classic).

### Added
- 🗂️ **Admin view** (E36–E38): `--data-dir DIR` saves every game, series and bot match with its start and last-move time and loads them back as history at start (deleted three years after their last move); `--admin-token-file FILE` opens the admin endpoints (`/api/v1/admin/…`: session, list, review, statistics). Start requests may carry `X-Admin-Token` (marks the entry as the admin's) and `X-Browser-Id` (counts distinct browsers). Without either flag nothing changes for players (#194).
- The admin page (`admin.html`), opened once with `/#admin=<token>`: the list of saved games with filters, a read-only replay of any of them, and statistics with a switch that leaves out the admin's own games (#194).
- Creator mode: `search-learned-mlp:200000` and `search-learned-mlp-g3:200000`, the two MLP bots of E34, in the classic group (#190).

## [0.1.0] - 2026-12-05

The first release: paper soccer in the browser against a bot, with a small
Haskell server and a plain-JS frontend.

### ⚽ The game

- Full rules of paper soccer on a 10×8 or 8×8 board: bounces off drawn lines
  and the edges, goal lines, a win by reaching the opponent's goal and the
  house rule for a player who gets stuck (R01–R07, R12) (#25).
- Two rules engines — a readable reference engine and a fast bitboard engine —
  kept in agreement by a property-based suite (#25).
- The server is the only source of rules: it returns the legal next points,
  the browser draws them (#25).

### 🤖 Bots

- Five public levels, weakest first: `ab2`, `ab4`, `ab-retreat4`,
  `search-access` and the top level `search-learned-g3`, a search bot with an
  evaluation learned from self-play
  (#25, #49, #115, #153, #171).
- A hard cap of 10 s per timed move of the search levels (#168).
- Bot strength is measured by a tactical suite, a seeded ladder and a
  round-robin tournament (`bot-tune`) whose Elo table is reproducible from the
  committed CSVs (#45, #112, #114).

### 🎮 Playing

- Series of games: best of 3 or best of 5 against a bot, with a seeded random
  opening (E05, #169).
- Move replay after the end of a game or match (#125).
- Creator mode (`--creator`): the full bot catalogue grouped into public,
  classic, experiment and rejected, and bot-versus-bot matches (#88, #116, #117).
- A squared-notebook look: SVG board, vendored fonts, no build step and no
  runtime CDN (#21, #25).

### 📦 Distribution

- `paper-soccer-server --version` prints the version.
- A Linux x86_64 archive with the server binary and the `web/` frontend is
  attached to each GitHub Release.
- MIT licence (#171).

[0.5.0]: https://github.com/bartoszmwojcik/Paper-soccer/releases/tag/v0.5.0
[0.4.0]: https://github.com/bartoszmwojcik/Paper-soccer/releases/tag/v0.4.0
[0.3.0]: https://github.com/bartoszmwojcik/Paper-soccer/releases/tag/v0.3.0
[0.2.0]: https://github.com/bartoszmwojcik/Paper-soccer/releases/tag/v0.2.0
[0.1.0]: https://github.com/bartoszmwojcik/Paper-soccer/releases/tag/v0.1.0
