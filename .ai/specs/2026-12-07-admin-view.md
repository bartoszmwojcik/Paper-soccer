# Admin view: games saved to disk, administrator token, list, review and statistics

Extends: `docs/api.md` (admin endpoints, two request headers, all additive), `BACKWARD_COMPATIBILITY.md` (saved-game format, two CLI flags), `README.md`, `app/Main.hs`, `web/`
Design authority: `.ai/specs/product-brief.md` (Decision summary 2026-12-06; Key flows › Admin view; D30–D37, R18, N09, N11, Q15–Q17; Definition of Ready addendum — admin view)
Epics: E36 (#179) — E36-S01 (#182), E36-S02 (#183); E37 (#180) — E37-S01 (#184), E37-S02 (#185), E37-S03 (#186); E38 (#181) — E38-S01 (#187), E38-S02 (#188), E38-S03 (#189)
Status: written autonomously by `om-auto-fix-issue` (2026-12-07); the resolved assumptions (section A) await the owner's override.

## 📝 TLDR

- **History (E36).** With `--data-dir DIR` the server saves every game, series, bot match and bot series as one JSON file under `DIR/entries/`, written to a temporary file and renamed, by one background writer, so a move never waits for the disk. At start it loads them as **history**: visible to the administrator, never playable again (D37, D21). Entries whose last activity is three calendar years old are deleted at start and every 6 hours (D36). Without the flag nothing is written and play is exactly as today; the admin view then shows what is in memory.
- **Administrator (E37).** With `--admin-token-file FILE` the server reads one token. A request carrying it in the `X-Admin-Token` header reaches the admin endpoints (otherwise `401`); without the flag the admin endpoints answer `404` like any unknown path (R18). The same header on a request that starts a game, series, match or bot series marks the new entry as the admin's; any other token is ignored (D34). Every browser keeps a random id and sends it as `X-Browser-Id` with the requests that start something; it is saved only to count distinct browsers (D33, N09) and never grants anything.
- **Admin view (E38).** A separate page, `web/admin.html`, reached from `/#admin=<token>` (stored once in `localStorage`, removed from the address bar). It lists the saved entries newest first with filters, opens any of them in the existing move replay (read-only), and shows statistics over every saved entry, with a switch that leaves out the admin's own games.

## 📝 Problem Statement

- Games, series and matches live in memory only, at most 1000 of each kind, and every deploy or reboot clears them (`docs/api.md` Limits, `maxGames` in `src/PaperSoccer/Server.hs`). No record holds a time.
- There is no login (N02) and the public server runs with `--creator`, so nothing tells the administrator apart, and distinct players cannot be counted.
- There is no list of games: each is fetched only by its id.

## 📝 Decisions

| # | Question | Decision | Source |
|---|---|---|---|
| V1 | Storage format; is a library needed? | **One JSON file per entry**, `DIR/entries/{kind}-{id}.json`, with `aeson`, `directory` and `filepath` already in the package plus the boot packages `time` and `stm`. No database. A file per entry makes a crash damage at most the file being written, makes deletion one `removeFile`, and keeps the format readable with `jq`. | A1 |
| V2 | How does a write avoid slowing a move (A02)? | The request handler only puts the entry's new snapshot into a queue (latest snapshot per entry wins) and returns. **One writer thread** drains the queue and writes. | A2 |
| V3 | Surviving a crash mid-write | Write `…json.tmp`, `hFlush` and close, then `renameFile` over the old file (atomic on POSIX). At start, leftover `*.tmp` files are deleted and a file that does not parse is logged to stderr and skipped (left on disk). | A3, brief DoR "Storage" |
| V4 | Unfinished entries after a restart | Loaded as history only: never put back into the playable store, so a player's `GET /games/{id}` answers `404` as today (D21, D37). | D37 |
| V5 | Q17 — when is an unfinished game abandoned? | **60 minutes** after its last activity (last pass, or start when it has none), or at once when it is history from before the current server start. | A4 |
| V6 | Q15 — does the review open a game that is still on? | **Yes, read-only**: the snapshot at the moment of the request, with replay up to the current position; it offers no move and changes nothing. | A5 (the brief's proposal) |
| V7 | Flag names | `--data-dir DIR` and `--admin-token-file FILE`. | A6 |
| V8 | Headers | `X-Admin-Token: <token>` and `X-Browser-Id: <id>`. A query-string token is never read. | A7 |
| V9 | Where the view lives | A separate page `web/admin.html` with `web/admin.js`, reusing `board.js`, `replay.js`, `strings.js` and the design tokens. Players' pages change only by the two headers and, in a browser holding the token, an "Admin" link on the start screen. | A8 |
| V10 | Retention | An entry is expired when `lastActivity + 3 calendar years ≤ now` (`addGregorianYearsClip 3`). A series or bot series and all its games go together, judged by the latest activity among them. The pass runs after loading at start and every 6 hours. | D36, A9 |

## 📝 Requirements

### Entries and their times (E36-S01, D30)

- **H1** Four kinds of entry: `game` (a player against a bot, single or in a series), `series`, `match` (two catalogue bots, single or in a bot series), `match-series`. Each has `startedAt` (the request that created it) and `lastMoveAt` (the time the latest pass was recorded, by either side, `null` while it has none). Times are UTC, ISO 8601 with milliseconds and `Z`, e.g. `"2026-12-07T10:15:00.123Z"`. **Last activity** = `lastMoveAt`, or `startedAt` when it is `null`; for a series or bot series, the latest last activity of its games.
- **H2** Each entry also carries `admin` (bool, H11) and `browser` (a browser id or `null`, H13). A game started by `series/{id}/next`, and a match started by `match-series/{id}/next`, inherit both from their series.
- **H3** The history index is updated on every change to an entry (create, each pass, resignation, each bot move, each `next`), whether or not `--data-dir` is set. Without `--data-dir` the index lives in memory and keeps at most `maxGames` (1000) entries of each kind, the oldest dropped, as the stores do today. With it the index keeps every saved entry (no count limit; retention only).
- **H4** The index keeps a small summary per entry in memory (what the list and the statistics need, including the browser id). The full entry is read from its file for a review (with `--data-dir`), or from memory without it.

### Saving to disk (E36-S01, D35, D37)

- **H5** `--data-dir DIR` creates `DIR` and `DIR/entries` when missing. If the directory cannot be created or written (a probe file written and removed at start), the server exits with an error before listening. `deploy.sh` must point it outside `~/ps/src` (which `rsync --delete` replaces): outside the repository, noted in `README.md`.
- **H6** Saved document, one per file, `DIR/entries/{kind}-{id}.json`. `format` is `1`. Fields common to every kind: `format`, `kind`, `id`, `startedAt`, `lastMoveAt`, `admin`, `browser`. Then per kind:
  - `game`: `size` (size id, e.g. `"10x8"`), `level` (the id the Game reports), `human` (`"first"`/`"second"`), `passes` (the Game pass shape), `resigned` (bool), `result` (a Result or `null`), `series` (`{"id","index"}` or `null`).
  - `match`: `size`, `first`, `second` (catalogue ids), `seed`, `opening` (int, 0 for a single match), `passes` (the Match pass shape, with `opening: true` where it applies), `result` (or `null`), `series` (or `null`).
  - `series`: `bestOf`, `size`, `level`, `humanFirst` (bool), `games` (game ids, oldest first).
  - `match-series`: `bestOf`, `size`, `bots` (two ids), `seed`, `firstBot` (0 or 1), `games` (match ids, oldest first).
- **H7** At start the server loads every `DIR/entries/*.json` into the index as history (V4). An unknown `format` (greater than 1) or a file that does not parse is logged and skipped. The load happens before the server listens.
- **H8** Without `--data-dir` the server creates, reads and writes no file, and every player-facing behaviour is as before (brief DoR, "Migration and rollback").
- **H9** Retention (E36-S02): the pure function `expired :: UTCTime -> UTCTime -> Bool` (`now`, `lastActivity`) implements V10 and is tested with fixed clocks: an entry exactly three years old is expired, one three years minus one day old stays. The pass removes the files and the index entries; an expired entry disappears from the list, the review (`404`) and the statistics.

### Administrator token (E37-S01, R18, D32)

- **H10** `--admin-token-file FILE` reads the file at start; the token is its content with surrounding whitespace trimmed. A missing or unreadable file, or a token shorter than 16 characters, stops the server with an error before it listens. The token is never logged.
- **H11** A request carries the token when its `X-Admin-Token` header equals it, compared in constant time over the bytes (lengths compared first; then every byte, no early exit). The token in the query string or anywhere else is not read.
- **H12** Without the flag, every `/api/v1/admin/…` path answers `404 not-found` exactly like an unknown path. With it, a request without the matching header answers `401`, code `unauthorized`, and no data. A browser id is never proof (H13). Replacing the file and restarting revokes the old token.

### Marks on new entries (E37-S02, E37-S03, D33, D34, N09)

- **H13** `POST /games`, `/series`, `/matches` and `/match-series` read two optional headers. `X-Admin-Token` equal to the token (H11) sets `admin: true`; a different token, or any token when the server has no token file, is ignored and the request succeeds unmarked. `X-Browser-Id` is saved when it is exactly 32 lowercase hex characters; any other value is ignored (saved as `null`). The browser id never sets `admin` and never opens an admin endpoint.
- **H14** No IP address, user agent or other request data is stored (N09).

### Admin endpoints (E38, all `GET`, all `Cache-Control: no-store`)

| Path | Success |
|---|---|
| `GET /api/v1/admin/session` | `200 {"admin": true, "dataDir": true \| false}` (`dataDir`: whether the history is saved to disk) |
| `GET /api/v1/admin/entries` | `200` [EntryList](#entrylist) |
| `GET /api/v1/admin/entries/{kind}/{id}` | `200` [EntryDetail](#entrydetail); `404` unknown kind or id |
| `GET /api/v1/admin/stats` | `200` [Stats](#stats) |

Errors: `401 unauthorized` without the token, `400 bad-request` for a malformed query parameter, `404` otherwise as usual.

#### EntryList

Query parameters, all optional: `kind` (`game` \| `series` \| `match` \| `match-series`), `state` (`on` \| `over` \| `abandoned`), `hideAdmin` (`1` leaves out admin entries), `offset` (default 0), `limit` (default 100, at most 500).

The list holds **top-level entries only**: single games (no `series`), series, single matches, bot series. Newest `startedAt` first, ties by id.

```json
{
  "total": 214,
  "entries": [
    {"kind": "game", "id": "3f9c1a7e5b2d4c60", "startedAt": "2026-12-07T10:15:00.123Z", "lastMoveAt": "2026-12-07T10:21:40.002Z",
     "size": "10x8", "level": "ab2", "bots": null, "starter": "human", "state": "over",
     "result": {"kind": "goal", "by": "human", "winner": "human", "rule": "R04"}, "winner": "human",
     "moves": 23, "bestOf": null, "score": null, "games": 1, "admin": false}
  ]
}
```

| Field | Meaning |
|---|---|
| `total` | entries matching the filters, before `offset`/`limit` |
| `size` | size id |
| `level` | the bot's id for `game` and `series`; `null` for the bot kinds |
| `bots` | `[first, second]` for a `match`, `bots` for a `match-series`; `null` otherwise |
| `starter` | who started (game 0 for a series): `"human"`/`"bot"` for `game`/`series`; the catalogue id in the first seat for `match`/`match-series` |
| `state` | `over` (a result, or a decided series); `on` (not over, live in this server process, last activity under 60 min ago); `abandoned` (not over otherwise, V5) |
| `result` | the Result of a `game` or `match` (seats as in Match for a match), else `null` |
| `winner` | `game`/`series`: `"human"`/`"bot"`/`null`; `match`/`match-series`: the winning catalogue id or `null` |
| `moves` | complete moves played (the last pass's `move` + 1, 0 without passes); for a series, the sum over its games |
| `bestOf`, `score` | for a series: `bestOf` and `{"human": n, "bot": n}`; for a bot series: `bestOf` and `[n, n]` (indexes into `bots`); `null` for single entries |
| `games` | number of games (1 for a single entry) |
| `admin` | the admin mark |

The browser id is not shown in the list.

#### EntryDetail

The list item's fields, plus:
- `game`: `"size"` as the full size object (`{"id","length","width"}`), `human`, `passes` (Game pass shape), `series`.
- `match`: full `size` object, `first`, `second`, `seed`, `opening`, `passes` (Match pass shape), `series`.
- `series` / `match-series`: full `size` object and `"items"`: every game (or match) of the series as its own EntryDetail, oldest first. A game whose file is missing is left out.

#### Stats

`GET /api/v1/admin/stats?hideAdmin=1` (the parameter optional). Over every entry in the index; `hideAdmin=1` leaves out every entry marked as the admin's.

```json
{
  "generatedAt": "2026-12-07T12:00:00.000Z",
  "abandonAfterMinutes": 60,
  "totals": {"games": 180, "series": 12, "matches": 30, "matchSeries": 2},
  "byKind": {"single": 150, "inSeries": 30, "match": 30},
  "byLevel": [{"level": "ab2", "games": 90}, {"level": "search-access", "games": 40}],
  "endings": {"humanWon": 42, "botWon": 78, "resign": 20, "unfinished": 2, "abandoned": 38},
  "stuck": {"human": 8, "bot": 2},
  "averageMoves": {"game": 21.4, "match": 48.0},
  "perHour": [{"hour": "2026-12-06T13:00Z", "games": 3}, …],
  "perDay": [{"day": "2026-12-01", "games": 12}, …],
  "browsers": 17
}
```

- `totals.games` counts games against a bot (single and in series); `totals.matches` counts matches (single and in bot series).
- `byKind`: `single` = games not in a series, `inSeries` = games in a series, `match` = all matches.
- `byLevel`: games against a bot by level id, most games first, ties by id.
- `endings`, over games against a bot: `humanWon` / `botWon` = finished with that winner, by `goal`, `own-goal` or `stuck`; `resign`; `unfinished` = state `on`; `abandoned` = state `abandoned`. They add up to `totals.games`.
- `stuck`: finished games against a bot that ended with that side stuck (R07), already counted in `endings` (`human` stuck = bot win, `bot` stuck = human win). Changed 2026-12-09: before, stuck games were a separate ending, so a human win by the bot getting stuck was not counted as a human win.
- `averageMoves`: mean complete moves over **finished** games against a bot (`game`) and finished matches (`match`); `null` when there is none.
- `perHour`: games and matches started in each of the last 48 whole UTC hours up to and including the current one, oldest first, zeros included. `perDay`: every UTC day from the first saved start to today, oldest first, zeros included.
- `browsers`: distinct non-null browser ids among the counted games, series, matches and bot series. Entries without an id count in every other figure, not here. The view labels it "browsers", never "people" (A10).

### Client (`web/`)

- **C1** `web/app.js`, at load: when `location.hash` starts with `#admin=`, store the rest (URL-decoded) under `localStorage["paper-soccer.adminToken"]`, replace the URL with one without the hash (`history.replaceState`), and open `admin.html`. Nothing else reads the hash token.
- **C2** `web/api.js`: every request that starts something (`newGame`, `newSeries`, `newMatch`, `newMatchSeries`) sends `X-Browser-Id` and, when a token is stored, `X-Admin-Token`. The browser id is created on the first such request: 16 bytes from `crypto.getRandomValues` as 32 lowercase hex characters, kept under `localStorage["paper-soccer.browserId"]`. In private mode (no `localStorage`) the id lives for the page only. Other requests send neither header.
- **C3** The start screen shows a small "Admin" link to `admin.html` only when a token is stored; for everyone else every screen is unchanged.
- **C4** `web/admin.html` + `web/admin.js`: without a stored token it shows "No admin token in this browser" and a link back. Otherwise it calls `admin/session`; on `401` it shows "The server refused the token" with **Log out**. It has three parts:
  - **List**: a table newest first with the H-columns (kind, started, last move, size, level or bots, starter, state and ending, moves, series score, admin mark), filters for kind and state, the "Hide my games" switch (on by default), and "More" paging by 100.
  - **Review**: opening a row fetches its EntryDetail and shows the board with the existing replay controls (step by move or pass, auto-play, D14–D16), read-only; a series or bot series shows its score and a game picker. An unfinished entry opens at its current position (V6). Added 2026-12-28 (#407): the replay options have the trainer's "Trener" switch, off by default and only with the browser engine (`Config.engine`) and WebAssembly; on, the review grades the moves in the administrator's browser as the player's review of an own game does (capability `.ai/specs/capabilities/training-review.md` › The trainer in the admin view's review), the bar naming whose chance it shows. Nothing of it reaches the server.
  - **Statistics**: the Stats figures as tables and simple bars (no chart library), sharing the "Hide my games" switch.
  - **Log out** removes `paper-soccer.adminToken` and returns to `/`.
- **C5** Strings in Polish and English in `web/strings.js` (same keys). `node web/check.mjs` passes, including the UI test against `test/web/mock-server.mjs`, which gains the admin endpoints and checks the headers.

## 📝 Acceptance

- Story acceptance criteria in #182–#189 hold; each maps to H/C items above.
- `test/ApiSpec.hs` (or a new `test/HistorySpec.hs` in the same suite): save → restart (a new store over the same directory) → list and detail unchanged; no flag → no file; a `.tmp` leftover and a corrupt file → the other entries load; retention boundaries with fixed clocks; admin 404 without the flag, 401 with a wrong or missing token or a browser id only, 200 with it; the admin mark and browser id from the headers, inherited by series games; stats figures on a fixed set of entries; the unfinished game of a previous run is `404` to players and `abandoned` in the list.
- `node web/check.mjs` passes, with the admin page in the UI test.

## 📝 Risks

- **Memory with three years of history**: summaries only (H4), on the order of a few hundred bytes per entry; at today's traffic negligible.
- **Disk**: a file per entry, a few KB each; rewritten on each move while a game is on. Acceptable for this traffic.
- **Q16 (open)**: the browser id is implemented and merged, but deploying it to the public server waits for the owner's answer on notice or consent.
- **Token in browser history**: a typed `#admin=` URL stays in the browser's history; Log out removes the stored copy (brief DoR, "Security").

## 📝 Compatibility

- `BACKWARD_COMPATIBILITY.md`: a new row for the saved-entry format (H6) — after the first release a format change needs a migration tested both ways; the admin endpoints and the two headers join the wire-format rows (additive); `--data-dir` and `--admin-token-file` join the protected flag list.
- `docs/api.md`: the admin endpoints, the headers, and Limits (history with `--data-dir`).

## 📝 Resolved assumptions (autonomous defaults)

- **A1** One JSON file per entry, no new library beyond the boot packages `time` and `stm`.
- **A2** One background writer, latest snapshot per entry wins.
- **A3** Temp file + rename; corrupt files skipped with a log line.
- **A4** Q17: 60 minutes without activity, or cut by a restart.
- **A5** Q15: unfinished entries open read-only at their current position.
- **A6** Flags `--data-dir`, `--admin-token-file`.
- **A7** Headers `X-Admin-Token`, `X-Browser-Id`; the token at least 16 characters.
- **A8** A separate `admin.html` page.
- **A9** Retention pass at start and every 6 hours.

## 📋 Implementation Plan

### Phase 1 — Server (`src/PaperSoccer/History.hs` new, `Api.hs`, `Server.hs`, `app/Main.hs`, `paper-soccer.cabal`, `test/`)

1. `History`: summaries, saved-document encode/decode (H6), the writer thread, load, retention (`expired`, the 6-hour loop), list/detail/stats as pure functions over summaries and documents.
2. Times and marks on the records; the history updated on every change (H3); start handlers read the headers (H13).
3. Admin routes behind the token (H10–H12), flags in `app/Main.hs`.
4. Tests; `docs/api.md`, `README.md`, `BACKWARD_COMPATIBILITY.md`.

### Phase 2 — Client (`web/`, `test/web/`)

1. `api.js` headers and browser id; `app.js` `#admin=` capture and the Admin link.
2. `admin.html` / `admin.js`: list, review, statistics, log out; strings.
3. Mock server admin endpoints and the UI test; `web/README.md`.
