# Changelog

All notable changes to Paper Soccer are recorded here. Versions follow the
package version in `paper-soccer.cabal` (PVP: `0.1.0.0` is released as tag
`v0.1.0`). The release workflow (`.github/workflows/release.yml`) publishes the
section of the tagged version as the GitHub Release notes.

## [Unreleased]

### Added
- Rematch after a game against a friend: on the result screen either player can press "Rewanż" / "Rematch". The other player sees the proposal at once, without reloading, and answers "Zagraj" / "Play" or "Nie, dziękuję" / "No, thanks". When both agree, both browsers move to the new game by themselves: the same pitch and nicknames, and the player who did not start the last game starts this one. No new link or code is needed, and nobody else can join it. A proposal can be withdrawn and lapses after 10 minutes. The API gains `POST /api/v1/pvp/{id}/rematch`, `…/rematch/cancel` and the PvpGame field `rematch` (additive) (#395).
- A proven position in the trainer: when the engine has a proof, a small note under the board says "Wygrana w 2 ruchach" / "Przegrana w 3 ruchach" ("Win in 2 moves" / "Lost in 3 moves"), counting your own moves. The engine's Eval gains `endIn`, the complete moves until the game ends (#380).
- The trainer's proposal: with the trainer on, the "Propozycja trenera" / "Trainer's move" button draws the trainer's best move in its green pen. In the review of an own game it stands in place of one of your moves until you step on. In a training game it shows your next move until your first pass; to get help with a move you have played, use "Cofnij" and ask again. It never plays a pass for you.

### Changed
- Development: `scripts/check.sh haskell` and `scripts/check.sh web` run the validation commands. On prodesk1 they go through `offload` to an idle dedicated machine, so several branches can be checked at once; elsewhere, or with no machine free, they run in place.
- Training has its own door on the start screen: "Trening" / "Training" sits between "Play the bot" and "Play a friend" and opens its own setup (level, who starts, pitch). The "Training (move grades)" checkbox is gone from the bot setup, which now always starts an ordinary game or series. The door shows only where the trainer can run.
- Training game: the card above the board now grades the bot's latest move too, beside yours ("Ruch bota 13: ?? poważny błąd · 54% → 81%"), so a weak bot's mistakes are easy to spot and punish. Both rows show your own win chance. "Bot powinien był: …" names the bot's better move after a mistake or worse.
- Game screens: the sentence counting the last move's passes and bounces ("Bot zagrał 3 podania i odbił się 2 razy…") is gone from the screen, leaving more room above the board on a phone. Screen readers still hear it.
- Trainer: the first 10 moves are analysed at 20k only, since they show only exact verdicts; one goes deeper when you step to it or click it in a review. In a training game the position on the board still deepens to 1M for the bar and "Propozycja trenera". Past 20k the progress counts only the moves from the 11th on, and a review finishes sooner: 411 s instead of 781 s for a 34-move game (#389).
- "Moje gry" / "My games": each saved game is one line on a desktop, with the date, the game, the result and the moves in columns that line up from row to row, and at most two lines on a phone, so many more games fit on the screen. A long nickname is shortened with "…" (screen readers still hear it in full). "Na stronę startową" / "To the start screen" now stays at the top of the screen while you scroll, instead of sitting under the last game (#396).
- Game review with the trainer on: the analysis no longer stops at 200k. The whole game goes on to 1M on its own, the move on the board first. On a slow device it still stops at 200k, and clicking a move takes that move to 1M anyway.

### Fixed
- Trainer: a move as good as the one the trainer suggests is no longer marked an inaccuracy or worse. The grade now compares the position after your move with the position after the trainer's move, both analysed equally deep, instead of the chance before the move with the chance after it (two separate analyses that could reach very different depths). "Lepszy był" / "Better was" and "Bot powinien był" appear only when the trainer's move is more than 2 points better, the card's two numbers are now your chance after the better of the two moves and after the one played, and while a better move or the trainer's proposal is shown on the board the bar shows the position after it. In the issue's game, move 44 goes from "blunder" to "best". The engine's `verdict` call takes the Eval after the engine's move (`best`) and answers `suggested` / `factSuggested`; `bot-tune grade --scheme 2` gives the same rows (#400).
- Trainer on a phone: the evaluation bar now stands upright beside the pitch, in the sheet's own margin, instead of lying across above it, so the win chance stays on screen with the pitch during a review or a training game. The pitch keeps its size (#390).
- Trainer: the evaluation bar no longer goes blank after each move. Until the new position's first result arrives it keeps the last value, marked "…" and untinted, then moves straight to the new one; a new game, or a position the engine could not analyse, starts from a neutral bar (#391).
- Trainer: a move made from a position that a deeper analysis proves lost is now shown as "already lost" (no grade), not as a blunder. A proof found at any depth now counts at every depth, and the moves next to it are graded again. In a lost position the trainer no longer proposes a move or says "Lepszy był" / "Better was".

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

[0.3.0]: https://github.com/bartoszmwojcik/Paper-soccer/releases/tag/v0.3.0
[0.2.0]: https://github.com/bartoszmwojcik/Paper-soccer/releases/tag/v0.2.0
[0.1.0]: https://github.com/bartoszmwojcik/Paper-soccer/releases/tag/v0.1.0
