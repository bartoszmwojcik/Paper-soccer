# Own history: a logged-in player keeps and reviews their own games

Extends: `docs/api.md` (the Account shape, the own-history endpoints, the admin EntryList/EntryDetail and AccountRow fields; all additive), `BACKWARD_COMPATIBILITY.md` (saved history entries, the saved account store, the new wire surfaces), `src/PaperSoccer/History.hs`, `Account.hs`, `Server.hs`, `web/`
Design authority: `.ai/specs/product-brief.md` (Key flows › Login and own history; D14–D16, D40, D47, D48, R19, N14, N15, Q20, Q22, Q24)
Builds on: `.ai/specs/2026-12-24-login-authenticator-code.md` (E53: accounts, the `ps_session` cookie)
Epic: E54 (#307): E54-S01 (#315), E54-S02 (#316)
Status: written autonomously by `om-auto-fix-issue` (2026-12-25). Person vs person in the history is the owner's choice (2026-12-25, H5, H14–H16). The resolved assumptions (section "Resolved assumptions") are defaults the owner can override.

## 📝 TLDR

- **The box (S01).** A logged-in player's account screen shows "I want to store my games for future review", unticked until they tick it (D40). It is saved in the account file (`storeGames`).
- **What enters the history.** A game against a bot, a series against a bot, or a person-vs-person game (each seat on its own; the owner, 2026-12-25) enters the player's own history when it **starts** while the request carries a valid session of an account with the box ticked (R19). The entry is marked with the account's username (`account`). Games started while unticked, or without login, are never marked, and nothing marks them later (D48, N14). Unticking keeps what is already marked.
- **The list and the replay (S02).** `#history` lists the player's own games and series newest first (date, the bot level, the board size, the result, the moves). Opening one shows it read-only with the replay controls of a finished game (D14–D16): the move list, step by move or pass, keys and auto-play.
- **Only that player.** The history endpoints live under `/api/v1/account/history` and answer only for the session's own account. Another account's entry and an unknown one answer the same `404`; no session answers `401`. No admin token is involved (R19).
- **The admin view saves every game as before.** Its entries gain an `account` field, set only when the box was ticked (D47). The saved entry format stays `1`: `account` is an optional field, omitted when there is none, so old files read as before and an older server reads new files (tested both ways).

## 📝 Problem Statement

- No player can see past games today; the history opens only with the admin token (`docs/api.md`, Admin view). The owner wants players to review their own games "for training purposes" (D40, A12 untested).
- E53 gave accounts and a session but no link from games to an account (E53 spec, L16). This spec adds that link, under the player's consent (the box), and a read-only view of the linked games.
- The link is personal data tied to an account. It is made only with the box ticked, shown only to that account, and kept on the same three-year retention as every saved entry (D36). Deleting an account keeps its entries but removes every link to the person (H13, #408; the Q24 answer is proposed, pending the owner's confirmation).

## 📝 Decisions

| # | Question | Decision | Source |
|---|---|---|---|
| H1 | Where is the box kept? | In the account file, as `storeGames` (boolean). A file without the field reads as `false`, so every E53 account starts unticked. `format` stays `1` (see "Saved account store"). Since #409 (D54) a **new** account starts with the box the create-account form sent with `confirm` (`storeGames`, ticked at first on the form), written in the same write as the account; only a literal `true` ticks it, and a reset setup ignores it (H11). | D40, D54; S01 criterion 1 |
| H2 | When does a game enter the history? | When it **starts**: `POST /api/v1/games` (a single game) or `POST /api/v1/series` (a series and its first game) whose request carries a `ps_session` cookie of a valid session (E53 L10–L11) of an account with `storeGames` true. The new entry's meta gets `account = username`. Each later game of a series (`POST /series/{id}/next`) is marked only when its series is marked **and** that request carries a valid session of the same account, with its box still ticked at that moment (so a series left open after logging out, or played on under another login, adds nothing more; N14). The box's state later in the game does not matter. | R19, D48 |
| H3 | Reading the session at a game start | A read-only lookup: it never extends the 30 days (E53 L11: only `GET /account` is a visit), never sets or clears a cookie, and a missing, unknown or ended session simply means "not logged in". The game start answers exactly as before (S7 of E53). | E53 L11, S7 |
| H4 | Unticking and re-ticking | Unticking stops marking new games; marked entries stay. Games started while unticked are never marked, even after re-ticking (D48). There is no backfill by browser id or otherwise (Q22, proposed: no). | D40, D48, Q22 |
| H5 | Which kinds? | `game` and `series` (games against a bot), and **`pvp`** (person vs person; the owner's choice, 2026-12-25, which answers Q20's history half). Not bot matches or bot series (creator mode, not a player's own play). | owner, 2026-12-25 (Q20); epic scope |
| H6 | What does the list show? | The top-level own entries (single games and series), newest start first, in the EntryList item shape: `startedAt`, `level`, `size`, `state`, `result`/`winner`, `moves`, and for a series `bestOf`, `score`, `games`. Paging by `offset`/`limit` as the admin list (default 100, at most 500). | S02 criterion 1 |
| H7 | What does opening one show? | The EntryDetail shape (passes included). For a series, its `items` are only the games marked with the same account (H2), oldest first. | S02 criterion 2; D14–D16 |
| H8 | Who may read it? | Only the session's own account: an entry is served only when its `account` equals the session's username. A not-logged-in request answers `401 unauthorized`; an entry of another account, an unmarked entry, an unknown id and a kind outside H5 all answer the same `404 not-found`. The admin token and the browser id grant nothing here, and a session cookie grants nothing on the admin paths (unchanged). | R19; S02 criteria 4–5 |
| H9 | Does the admin view change? | It saves and lists every entry as before. The list item and EntryDetail gain `account` (`null` without a mark), and the admin view shows it beside the browser id. That is the account link D47 allows only with the box ticked, which H2 guarantees. | D40, D47 |
| H10 | How is the outcome checked (A12)? | AccountRow (admin) gains `storeGames` and `historyGames` (the count of the account's top-level own entries). The account file gains `historyOpens`, a plain counter of entries opened by that account (`GET …/history/{kind}/{id}` answering `200`); AccountRow shows it. No time, entry id or request data is kept with it (N15). | epic "Expected outcome"; N15 |
| H11 | A reset or a renamed account | An admin reset (E53 L15) keeps the username, so the history stays the account's, and `storeGames` keeps its value. Usernames never change, so there is nothing to rename. | E53 L15 |
| H14 | Marking a PvP game | Each seat is marked on its own, with the box read at that seat's request (H2, H3): the **host** at `POST /api/v1/pvp` (the entry's `account`), the **guest** at `POST /api/v1/pvp/{id}/join` (the new `guestAccount` of the pvp entry). A logged-out or unticked seat leaves its mark empty; the other seat's mark is unaffected. A seat token never marks anything. | owner, 2026-12-25; R19, D48 |
| H15 | Which PvP games show | A pvp entry is own for an account when its `account` or its `guestAccount` is that username, and only once the guest has joined (an invite nobody took is not a game; `invite-expired` entries never show). Both players may each have it in their own history; each sees only that it is theirs, never the other's account (only the nickname they played under, which the game already showed). | owner, 2026-12-25; R19, N15 |
| H16 | Whose side | The own list item and EntryDetail of a pvp entry gain `you`: `"first"` or `"second"`, the seat of the reading account (the host's when the same account holds both). The client draws the board from that seat, as the live PvP game does, and names the other player by nickname. | Q20 ("does the other player's nickname show there": yes) |
| H12 | Accounts off | Without `--accounts-key-file` nothing changes: no entry is ever marked, the history paths answer `404` as every `/account` path does, and the admin view's `account` is always `null`. | E53 L1 |
| H13 | Retention and deletion | Own entries are ordinary saved entries: the three-year retention (D36, V10) removes them as any other. Deleting an account (#408, Q24 answer proposed, pending the owner's confirmation) keeps its entries for the statistics but removes every link to the person: the `account` / `guestAccount` mark, and in the person-vs-person seats marked with it the nickname (replaced by `(deleted account)`) and the browser id, on disk and in memory, also for a game still in progress. The username is free at once and a new account with it starts with an empty history. | D36, Q24, #408 |

## 📝 Requirements

### The box and the recording (E54-S01, #315)

- **R1** With accounts on and a player logged in, the `#account` screen shows a checkbox "I want to store my games for future review" (PL: "Chcę zapisywać swoje gry do późniejszego przeglądu"), unticked unless `storeGames` is true (#409: the "Create an account" form shows the same box **ticked at first**, before "Next", with the line "You will find them in “My games”. You can change this at any time on the account screen."; it is hidden with a reset code; the choice is sent with `confirm`, survives a wrong code and "Start again", and storing is described as a feature of the account, never as a consent, D54), with one line under it: "Only you see these games. Unticking stops new games from being saved; saved ones stay." Toggling it calls `POST /api/v1/account/store-games` and shows the saved state (H1).
- **R2** With the box ticked, a single game or a series against a bot started while logged in enters the history (H2), whatever its board size, level or who starts.
- **R3** With the box unticked, a game started then never enters the history, even after ticking (H4). A test drives tick → game A, untick → game B, tick → game C and finds A and C only.
- **R4** Unticking leaves the entries already marked in the history (H4).
- **R5** Without login (no cookie, an unknown or ended session), no entry is marked (N14), and the game start answers byte for byte as before (H3).
- **R6** The admin view saves every game as before; `account` is set only on entries marked by H2 (H9).
- **R7** Saved entries of today's format 1 (no `account` field) are read as before and, re-encoded, give the same bytes; an entry with `account` round-trips; an older reader (format 1 without `account`) ignores the field. The account file reads with and without `storeGames` and `historyOpens` (see "Migration").

### The list and the replay (E54-S02, #316)

- **R8** A logged-in player sees "My games" (PL: "Moje gry") beside "Logged in as {username}" in the header, opening `#history`. It shows the own entries newest first (H6): the date and time (local), the bot level's name, the board size, the result ("Won", "Lost", "Resigned", "Unfinished"), and the number of moves; a series row shows "Series, best of {n}" with its score.
- **R9** Opening a row (`#history/{kind}/{id}`) shows the entry read-only with the replay of a finished game (D14–D16): the board at the final position, the move list with jump to a move, first/previous/play-pause/next/last, step by move or by pass, the arrow keys and Home/End, auto-play. A series shows its games as tabs ("Game 1", "Game 2", …). "Back to my games" returns to the list. Nothing on these screens can make a move.
- **R10** An empty history says "No saved games yet." and, while the box is unticked, adds "Tick 'I want to store my games for future review' on your account screen." with a link to `#account`.
- **R11** Not logged in, `#history` shows the login prompt of `#account` instead of the list. With accounts off there is no "My games" and `#history` falls back to the start screen.
- **R12** The server refuses another account's entry and every request without a session (H8); no admin endpoint or token is used by these screens, and the admin view is unchanged apart from H9's `account` field.
- **R14** A PvP game started (host) or joined (guest) while logged in with the box ticked enters that player's history once the guest has joined (H14, H15). Each seat is judged on its own: a host who ticked and a guest who did not gives the host an entry and the guest none.
- **R15** The list shows a PvP row as "vs {other nickname}" with the board size, the result from the player's side ("Won", "Lost", "Resigned", "Lost on time", "Won on time", "Unfinished") and the moves. Opening it shows the replay from the player's seat, the pens named by nickname (H16).
- **R16** Another account, including the other player of that game, never reads an entry through someone else's mark: the guest's history serves the entry only by `guestAccount`, the host's only by `account` (H8, H15).
- **R13** Every new text exists in PL and EN (`web/strings.js`); level names, usernames and every server string are HTML-escaped (`esc`).

## Wire format (additive, `docs/api.md`)

### Endpoints

| Method and path | Body | Success | Errors |
|---|---|---|---|
| `POST /api/v1/account/store-games` | `{"on": true \| false}` | `200` Account | `400` (`content-type`, or reason `on` for a body without a boolean `on`), `401 unauthorized` (no valid session) |
| `GET /api/v1/account/history` | — (query: `offset`, `limit`) | `200` EntryList (own entries only, H6) | `400` (bad `offset`/`limit`), `401 unauthorized` |
| `GET /api/v1/account/history/{kind}/{id}` | — | `200` EntryDetail (H7) | `401 unauthorized`, `404 not-found` (H8) |

- As every `/account` path, these exist only with accounts on (E53 L1).
- They read the session like `GET /account` without being a visit: they do not extend the session and send no cookie (H3). `POST /store-games` needs `Content-Type: application/json` (E53 L13).
- `kind` is `game`, `series` or `pvp`; any other value is `404`.

### Shapes

```json
// Account (gains storeGames)
{"account": {"username": "ala", "createdAt": "2026-12-24T10:15:00.123Z", "storeGames": true}}

// EntryList item and EntryDetail, admin and own history (gain account)
{"kind": "game", "id": "…", "account": "ala", …}

// own pvp item and EntryDetail (gain you; the admin pvp item and detail gain guestAccount)
{"kind": "pvp", "id": "…", "players": ["ala", "ola"], "you": "second", …}

// AccountRow, admin (gains storeGames, historyGames, historyOpens)
{"username": "ala", "state": "active", "createdAt": "…", "lastSeenAt": "…", "sessions": 2,
 "storeGames": true, "historyGames": 14, "historyOpens": 5}
```

- The own-history EntryList and EntryDetail are the admin shapes, unchanged apart from `account`; their `admin` field shows whether the game was started with the admin token, as in the admin view.
- New `bad-request` reason: `on`. No new error code.

## Saved history entries (`DIR/entries/`)

- `format` stays `1`. The common fields gain an optional `account` (a username), written only when the entry is marked; an unmarked entry is written exactly as before (no `account` key), so its bytes do not change.
- Reading: a missing `account` or `null` is no mark.
- **Migration, both ways (R7):** an E53 server reading a new file ignores `account` (aeson ignores unknown keys) and never rewrites a loaded file (loaded entries are history only, V4); a new server reads every old file unchanged. `test/HistorySpec.hs` keeps the existing byte-for-byte fixtures and adds: an old file per kind reads with no mark and re-encodes to the same bytes; a marked game and a marked series round-trip; a marked file decoded by the format-1 field set without `account` (the older reader) gives the same entry minus the mark.
- A `pvp` entry gains an optional `guestAccount` (the guest's username), under the same rule: written only when set, read as optional, `format` still 1. The `pvp` fixtures of `test/HistorySpec.hs` keep their bytes, and a pvp entry with both marks round-trips.
- The file holds the username only, nothing else of the account or the request (N15).

## Saved account store (`DIR/accounts/`)

- `format` stays `1`. It gains `storeGames` (boolean) and `historyOpens` (integer), both written always and read as optional (`false`, `0` when missing).
- **Migration, both ways:** a new server reads every E53 file (unticked, no opens); an E53 server reads a new file (it ignores both fields) and, should it rewrite the file, drops them, which unticks the box: the safe direction for consent. `test/AccountSpec.hs` covers both: an E53 fixture file reads as unticked, and a new file decoded without the two fields gives the same account.

## Client (`web/`)

- **W1** `web/api.js`: `storeGames(on)`, `ownHistory(offset, limit)`, `ownEntry(kind, id)`.
- **W2** The header: "Logged in as {username} · My games · Log out" (R8). The `#account` screen, logged in: the box and its line (R1).
- **W3** `#history` and `#history/{kind}/{id}` (R8–R11), on the design system's existing list, board and replay components. The replay uses `web/replay.js`; the replay controls and the move list are those of the result screen, read-only.
- **W4** The admin view shows `account` in an entry's detail and, when set, in its list row (H9), and the Accounts panel shows `storeGames`, `historyGames` and `historyOpens` (H10).
- **W6** PvP rows and the PvP review (R15): "vs {nickname}", the board turned to the player's seat (`you`), the pens and the result card named by nickname, the replay as for a game. `mock-server.mjs` marks PvP seats per H14 and its mock opponent hooks; `ui.test.mjs` covers a PvP row and its replay, and a game where only the host ticked.
- **W5** `test/web/mock-accounts.mjs` (with `mock-server.mjs` and `mock-admin.mjs`) serve the new endpoints and fields; `test/web/ui.test.mjs` covers: the box on the account screen and its toggle, "My games" in the header, a list with a game and a series, opening a game with the replay (step, jump, end), a series' tabs, the empty history with and without the box, `#history` logged out, and nothing new with `accounts: false`.

## 📝 Acceptance

- `test/HistorySpec.hs`: the R7 migration tests; the own-history list filters by account, keeps only `game`/`series` top-level entries, sorts newest first and pages; the own series detail keeps only the account's games.
- `test/AccountSpec.hs`: the box defaults to unticked, persists across a "restart", round-trips with and without the new fields; the read-only session lookup does not extend a session and treats an ended one as none; `historyOpens` counts.
- A server test (in `AccountSpec.hs`, with the E53 harness): R2–R6 end to end (tick → A, untick → B, tick → C gives A and C; a series and its next games; no cookie marks nothing and answers as before); H8 (no session `401`; another account's entry, an unmarked one and a `pvp`/`match` kind all `404`; the admin token alone `401`); the admin list item shows `account` for marked entries only; AccountRow carries the H10 counts.
- `test/ApiSpec.hs`, `PvpSpec.hs`, `RulesSpec`, `AgreementSpec` and `BotSpec` stay green unchanged.
- `node web/check.mjs` passes, with the W5 tests.
- A browser check through the configured provider on the real server (accounts on), at desktop size and 360 px: tick the box, play a short game to the end, open "My games", open the game, step the replay and auto-play; untick, play, confirm the new game is absent.

## 📝 Risks

- **Personal data linked to an account.** Only with the player's consent (the box), only the username in the entry, only that account can read it, three-year retention as everything saved. Account deletion and the privacy page came with #408 (H13); their Q24 answer is proposed, pending the owner's confirmation, and login on the public server waits for it.
- **An E53 server rewriting an account file drops `storeGames`** (downgrade), unticking the box. That direction loses no consent; it can stop recording until the player ticks again. Accepted.
- **A stolen session cookie now also reads the history.** Same exposure as E53's stolen cookie (until logout, the reset or 30 days without use).
- **Entry enumeration.** Ids are random as today; `404` is the same for another account's entry and an unknown one, so the endpoint cannot be used to test which ids exist.

## 📝 Resolved assumptions (autonomous defaults)

| # | Open question | Default taken | Override by |
|---|---|---|---|
| A1 | When the box is read (H2) | at each game's start; a series' later games also need the series marked | owner comment on the spec PR |
| A2 | Backfill of older games (Q22) | none, by browser id or otherwise | owner |
| A3 | Kinds in the history (H5) | games and series against a bot, and PvP games (**the owner's choice, 2026-12-25**); not bot matches | owner |
| A4 | The admin link (H9) | `account` on admin entries, set only when the box was ticked | owner (D47 allows it) |
| A5 | Measuring A12 (H10) | per-account counts of own entries and of opens, no timestamps | owner |
| A6 | Unfinished games | listed, marked "Unfinished", and open like any other | owner |

## 📋 Implementation Plan

### Phase 1 — Data (`src/PaperSoccer/History.hs`, `Account.hs`)
1. `Meta` gains `mAccount :: Maybe Text`; `encodeEntry`/`decodeEntry` with the optional `account`; list item and detail gain `account`; a pure `ownList` (account filter, kinds `game`/`series`) and the own series detail filter; `HistorySpec` migration and list tests (R7, H6, H7).
2. The account gains `storeGames` and `historyOpens` (optional on read); `setStoreGames`, a read-only `sessionUser` (username and box, no visit), `storesGames` by username, `countOpen`; `PublicAccount` and `AccountRow` gain the new fields; `AccountSpec` tests.

### Phase 2 — Server (`Server.hs`, `docs/api.md`, `BACKWARD_COMPATIBILITY.md`)
3. Marking at `POST /games`, `POST /series` and `/series/{id}/next` (H2, H3); `/account/store-games`, `/account/history`, `/account/history/{kind}/{id}` (H8); AccountRow counts (H10).
4. The end-to-end server tests (Acceptance), `docs/api.md` and the `BACKWARD_COMPATIBILITY.md` rows.

### Phase 3 — Client (`web/app.js`, `api.js`, `strings.js`, `app.css`, `admin.js`, `test/web/*`)
5. The box on `#account`, "My games" in the header, `#history` list and the read-only replay screen (W1–W3).
6. The admin view's `account` and the Accounts panel counts (W4); mock server and UI tests (W5).

### Phase 3b — Person vs person (owner, 2026-12-25)
8. `guestAccount` on pvp entries, marking at create and join (H14), own list/detail with `you` (H15, H16), tests in `HistorySpec`, `AccountSpec` (and `PvpSpec` unchanged); the client's PvP row and review (W6).

### Phase 4 — Integration
7. The browser check on the real server, the `CHANGELOG.md` entry.

## 📝 #396 addendum: one line per entry, the way back always visible (2026-12-28)

Issue #396 (enhancement, `web/` only; no server, API or saved-format change). It refines R8's list; R9–R16 are unchanged.

- **R8a One line per entry.** On a desktop (wider than 960 px) each row is one line: the date and time, what was played (the level, "Seria, do N wygranych (z M)" / "Series, best of N", or "kontra {nick}" / "vs {nick}"; the board), the result with a series' score, and the moves. The rows share their columns (the list is a CSS grid and each row a subgrid of it), so the results and the moves line up downwards. The list column is 56rem wide instead of the forms' 40rem, and from 721 to 1100 px (where the other screens narrow `main` to 34rem beside the side column) it takes the whole width, as the front page does. Nothing is cut on a desktop.
- **R8b Two lines at most on a phone or an upright tablet.** Up to 960 px (one line would leave "what was played" too narrow there): what was played and the moves on the first line, the date and the result on the second. No part wraps. When the first line does not fit (a series in Polish at 360 px), the bold part (a series' name or "kontra {nick}") is cut with "…" first; the level, the board, the date, the result and the moves stay whole (the filing default: two lines rather than dropping the date or the board).
- **R8c Nothing is lost.** A long nickname is cut with "…" instead of wrapping, by the same rule as the bold part it sits in (its `title` holds it). The row link's `aria-label`, which replaces the row's text for a screen reader, holds everything in full: "Otwórz: {what} · {level or nick} · {board}, {date}, {result} {score}, {moves}". The opened game is unchanged. Every row stays at least 44 px high and opens the game as before; the `.h-*` class names are kept.
- **R8d The way back.** "Na stronę startową" / "To the start screen" is a link (`#btn-history-start`, `href="#start"`) in a bar with the heading. The bar sticks to the top of the window at any scroll position, on the paper background, below the account menu (z-index). It replaces the button that sat after the list; "Więcej" stays at the end. While `#history` is shown the page has a `scroll-padding-top` equal to the bar's height, so a row focused from the keyboard is scrolled out from under the bar. The bar's title never wraps, so the bar keeps that height.
- **Checked by** `test/web/ui.test.mjs` › `historyCompact`: 21 entries (a series, a 20-character nickname, "Przegrana na czas" / "Lost on time" and "Niedokończona" / "Unfinished"), in Polish and English at 1280, 1024, 961, 820, 360 and 390 px. It checks one line per row at 1280, 1024 and 961 px and two at most at 820 px and on a phone, no part wrapping, rows of at least 44 px, no sideways scroll, aligned columns on the desktop, the level and board never cut, and the full `aria-label`. The way back must be on screen and uncovered at the top, middle and end of the list, and lead to the start screen. A row reached with Shift+Tab must not hide under the bar (390 px in Polish, 320 px in English).

## 📝 #415 addendum: keeping a game after the fact (2026-12-30)

The owner's request on #415 (decision D55 in the product brief, an exception to R19): a guest analysing a game just ended (#414) is told it is not saved, can log in or create an account there, and the game then goes into their own history.

- **The request.** `POST /api/v1/account/games` with `{"kind": "game" | "pvp", "id"}` and a valid session; `200 {"saved": {"kind": "game" | "series" | "pvp", "id"}}`. Repeating it for the same account changes nothing. The box does not matter and does not change: the player asked for this game.
- **The proof of who played (an exception to H8).** A game against the bot: the request's `X-Browser-Id` equals the one its start carried; a game started without one cannot be saved. A pvp game: an `X-Seat-Token` of one of its seats, which saves that seat only. The browser id still grants nothing on the reading paths (H8 unchanged there): it only proves, with a valid session, who played the game being saved.
- **Its errors.** `401 unauthorized` (no session), `403 not-your-game` (no proof), `404` (unknown, gone from memory, a pvp invite nobody joined), `409 game-not-over`, `409 training-not-saved`, `409 seat-taken` (a game or seat of another account, a deleted namesake included). Bot matches and bot series cannot be saved.
- **H2, R5 and H4.** A game started without a session, or unticked, can now enter the history once, by this request. Nothing else marks a game later: there is no backfill by browser id, and D48 stays (ticking the box brings back no earlier games).
- **A series.** Saving one of its games marks the series and its finished games played by the same browser; its later games follow H2.
- **The time of the mark.** A mark set this way remembers when (`accountAt`, `guestAccountAt` for a pvp guest; optional fields of the saved entry, `format` 1). `sinceCreated` and `seatMarks` compare that time, not the start, with the account's creation, so a game saved to an account created after it is shown, and the deletion of the account forgets it like any other mark. An entry marked at its start writes neither field and reads as before.
- **The client.** The warning under the result buttons during the analysis, the dialog with the account screen's forms, the pending save in sessionStorage (`paper-soccer.save-pending`, listed on the privacy page), the confirmation with a link to `#history/<kind>/<id>`, and "Spróbuj jeszcze raz" after a network or server error (`web/README.md`).
- **Tests.** `test/AccountSpec.hs` (the #415 group: a guest game saved to a new account and kept after a restart, every refusal, a series, both pvp seats, the deletion), `test/HistorySpec.hs` (the new fields round-trip; older files byte for byte), `test/web/ui.test.mjs` › `saveAfter`.
