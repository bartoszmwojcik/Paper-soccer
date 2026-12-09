# Game API (backend ↔ frontend), v1

The Haskell server (`paper-soccer-server`) serves the frontend files from `web/` and this JSON API under `/api/v1`. The API is plain request/response, with no SSE or WebSocket, and needs no authentication: play is anonymous (ADR 0001, D01, N02). Only the optional [admin view](#admin-view) needs a token. This wire format is a protected surface (`BACKWARD_COMPATIBILITY.md`).

The server is the only source of rules (ADR 0001 §6). The browser never decides whether a pass is legal. It shows `legal` and sends the point the player picked.

## Coordinates

- A point is `{"x": int, "y": int}`.
- `x` runs across the board, `0 .. width`, and `y` runs along it, goal to goal, `0 .. length`.
- `y = 0` is the top goal line and `y = length` the bottom one.
- Goal points lie outside the field: `x` from `width/2 − 1` to `width/2 + 1`, at `y = −1` (top) and `y = length + 1` (bottom).
- The player who moves **first** attacks the **top** goal. The second player attacks the bottom goal.
- The ball starts at the centre, `(width/2, length/2)` (R01).

## Endpoints

| Method and path | Body | Success | Errors |
|---|---|---|---|
| `GET /api/v1/config` | — | `200` [Config](#config) | — |
| `POST /api/v1/games` | [NewGame](#newgame) | `201` [Game](#game) | `400` |
| `GET /api/v1/games/{id}` | — | `200` [Game](#game) | `404` |
| `POST /api/v1/games/{id}/passes` | `{"to": Point}` | `200` [Game](#game) | `400`, `404`, `409` |
| `POST /api/v1/games/{id}/resign` | — (empty or `{}`) | `200` [Game](#game) | `404`, `409` |
| `POST /api/v1/matches` | [NewMatch](#newmatch) | `201` [Match](#match) | `400`; `404` with creator mode off |
| `GET /api/v1/matches/{id}` | — | `200` [Match](#match) | `404` |
| `POST /api/v1/matches/{id}/next` | — | `200` [Match](#match), after the side to move played one complete move | `404`, `409` (match over), `500` (`bot-no-move`) |
| `POST /api/v1/series` | [NewSeries](#newseries) | `201` [Series](#series), its first game started | `400` |
| `GET /api/v1/series/{id}` | — | `200` [Series](#series) | `404` |
| `POST /api/v1/series/{id}/next` | — | `200` [Series](#series), the next game started | `404`, `409` (`game-not-over`, `series-over`) |
| `POST /api/v1/match-series` | [NewMatchSeries](#newmatchseries) | `201` [MatchSeries](#matchseries), its first match started and opened | `400`; `404` with creator mode off |
| `GET /api/v1/match-series/{id}` | — | `200` [MatchSeries](#matchseries) | `404` |
| `POST /api/v1/match-series/{id}/next` | — | `200` [MatchSeries](#matchseries), the next match started and opened | `404`, `409` (`game-not-over`, `series-over`) |

| `GET /api/v1/admin/session` | — | `200` `{"admin": true, "dataDir": bool}` | `401`; `404` without an admin token |
| `GET /api/v1/admin/entries` | — (query: `kind`, `state`, `hideAdmin`, `offset`, `limit`) | `200` [EntryList](#entrylist) | `400`, `401`; `404` without an admin token |
| `GET /api/v1/admin/entries/{kind}/{id}` | — | `200` [EntryDetail](#entrydetail) | `401`, `404` |
| `GET /api/v1/admin/stats` | — (query: `hideAdmin`) | `200` [Stats](#stats) | `400`, `401`; `404` without an admin token |

The three match endpoints and the three match-series endpoints exist only in [creator mode](#creator-mode); with it off they answer `404` like any unknown path. The series endpoints (E05, spec `.ai/specs/2026-12-05-series-of-games.md`, added before the first release, additive) are described under [Series](#series).

The four admin endpoints exist only when the server has an admin token (`--admin-token-file`); see [Admin view](#admin-view).

Every other `GET` path serves a file from `web/`, and `/` serves `web/index.html`. An unknown `/api/` path answers `404` with an [Error](#error).

### Bot replies

When the human's pass ends their move (the pass landed on a free point), the server plays the bot's whole move before it answers. The response then lists the bot's passes in `botMove`, in order, so the client can draw them one by one. `botMove` is also filled when a game starts with the bot to move (`first: "bot"`). Otherwise it is `[]`.

## Types

### Config

```json
{
  "sizes":  [{"id": "10x8", "length": 10, "width": 8}, {"id": "8x8", "length": 8, "width": 8}],
  "levels": [{"id": "ab2", "rank": 1, "algorithm": "alpha-beta", "depth": 2}, …],
  "defaults": {"size": "10x8", "level": "ab2", "first": "human"}
}
```

- `sizes` lists exactly the sizes R05 allows.
- `levels` are ordered weakest first (R11). `rank` starts at 1.
- `algorithm` is `"alpha-beta"` (with `depth`, counted in complete moves), `"mcts"` (with `iterations`) or `"search"` (with `timeMs`, the most the bot thinks per move). `"search"` was added before the first release for the `strong` and `master` levels (spec `.ai/specs/2026-11-28-stronger-bot-level.md`). Since 2026-12-05 the public search levels are `search-access` and `search-learned-g3` (from E26 until then, `strong` and `search-access`). A client that does not know an `algorithm` value should still list the level by its rank.

  ```json
  {"id": "ab-retreat4", "rank": 3, "algorithm": "alpha-beta", "depth": 4, "evaluation": "retreat"},
  {"id": "search-access", "rank": 4, "algorithm": "search", "timeMs": 1000, "evaluation": "goal-access"},
  {"id": "search-learned-mlp", "rank": 5, "algorithm": "search", "timeMs": 1000, "evaluation": "learned"}
  ```
- An alpha-beta level may carry `evaluation`. Only `"retreat"` exists: the bot prefers moves that end near its own goal and never lets the opponent score at once when it can avoid it (`docs/engine.md`). Without the field the level uses the usual progress evaluation. `evaluation` and `ab-retreat4` were added before the first release (issue #60). Adding `ab-retreat4` at rank 4 moved `strong` to rank 5 and `master` to rank 6; their ids did not change.
- A search level may carry `evaluation` too (since E26, additive): `"goal-access"` on `search-access`, which searches with the goal-access evaluation (it keeps the way into its own goal closed, `docs/engine.md`). `"learned"` on `search-learned-g3` (since 2026-12-05), which searches with a learned evaluation, trained by self-play. Without the field a search level uses the trap-aware evaluation, as `strong` does. In creator mode a catalogue search id may also carry `"phase"` (`search-phase:N`) or `"learned"` (`search-learned-g3:N`, since E31, and `search-learned:N`, since E33).
- Since 2026-12-05 (before the first release, the owner's decision) the public list is `ab2` (1), `ab4` (2), `ab-retreat4` (3), `search-access` (4), `search-learned-g3` (5). `strong` left it: a new game with `"level": "strong"` is rejected with `400` unless creator mode is on, where `strong` stays a catalogue id (group `rejected`). This changed ranks 4 and 5 (pre-release, `BACKWARD_COMPATIBILITY.md`).
- Since 2026-12-07 (D38, after the first release) rank 5 is `search-learned-mlp`, the search with the MLP evaluation of E34, still `"evaluation": "learned"`. `search-learned-g3` left the list. This is after the first release (v0.1.0), so it is **deprecated, not removed** (`BACKWARD_COMPATIBILITY.md`): a NewGame with `"level": "search-learned-g3"` still starts a game against the same bot as before, but Config no longer lists it. It will be removed in a later release, announced in `CHANGELOG.md`. In creator mode the catalogue id is `search-learned-g3:200000` (group `classic`).
- From E26 to 2026-12-05 (before the first release, spec `.ai/specs/2026-11-30-tournament-and-search-access.md`, D3) the public list was `ab2` (1), `ab4` (2), `ab-retreat4` (3), `strong` (4), `search-access` (5). `master` left it: a new game with `"level": "master"` is rejected with `400` unless creator mode is on, where `master` stays a catalogue id. This changed rank 5 (pre-release, `BACKWARD_COMPATIBILITY.md`).
- From E14 to E26 the public list had five levels: `ab2` (1), `ab4` (2), `ab-retreat4` (3), `strong` (4), `master` (5). `mcts` left it; a new game with `"level": "mcts"` is rejected with `400` unless creator mode is on. The ids did not change; the ranks of `ab-retreat4`, `strong` and `master` did.
- The client shows the levels by rank and must not hard-code their ids.
- In [creator mode](#creator-mode) only, Config also has `catalogue`: every bot the creator may play, in order, the public levels first. Each entry is `{"id": "ab-trap:4", "group": "classic", "description": "…"}`; `group` is `public`, `classic`, `experiment` or `rejected` (since E27, spec `.ai/specs/2026-11-30-tournament-and-search-access.md`, C1; `rejected` is a new value, before the first release), in that order: `public` holds exactly the public levels by rank, `classic` the measured reference set, `experiment` the open experiments and `rejected` the bots set aside. A client that does not know a group shows it under its raw name. Each id appears once, and `description` is one line in English, shown as it is. The field is additive: a client that does not know it ignores it. With creator mode off the field is absent.

  ```json
  "catalogue": [{"id": "ab2", "group": "public", "description": "Alpha-beta, depth 2: the weakest public level."}, …,
                {"id": "ab-trap:4", "group": "classic", "description": "Alpha-beta, depth 4, the trap-aware evaluation and the guard, punishes early mistakes: tournament Elo +102."}, …,
                {"id": "search-old:200000", "group": "rejected", "description": "The search with the old progress evaluation at 200 000 nodes: lost to the trap-aware evaluation (E08)."}]
  ```

### NewGame

```json
{"size": "10x8", "level": "ab2", "first": "human"}
```

- Every field is optional and falls back to `defaults`.
- `first` is `"human"` or `"bot"`.
- An unknown size (for example `"9x9"`), an unknown level or another `first` value is rejected with `400`, code `bad-request`.
- `level` is a public level id. In creator mode it may also be any `catalogue` id, and the Game's `level` returns that id (for example `"ab-trap:4"`). An id outside the catalogue is rejected with `400` even when the bot exists offline (`ab:4`, used by `bot-tune`, is not in the catalogue).

### Game

```json
{
  "id": "3f9c1a7e5b2d4c60",
  "size": {"id": "10x8", "length": 10, "width": 8},
  "level": "ab2",
  "human": "first",
  "turn": "human",
  "inMove": false,
  "ball": {"x": 4, "y": 5},
  "legal": [{"x": 4, "y": 4}, …],
  "passes": [
    {"from": {"x": 4, "y": 5}, "to": {"x": 4, "y": 4}, "by": "human", "move": 0, "bounce": false}
  ],
  "botMove": [],
  "result": null
}
```

| Field | Meaning |
|---|---|
| `id` | opaque game id, used in the URLs |
| `human` | `"first"` or `"second"`: the human's seat, so the human attacks the top goal when `"first"` |
| `turn` | `"human"` or `"bot"` while the game is on; `null` once it is over |
| `inMove` | `true` when the side to move has already passed in this move: its last pass bounced (R03), so it must pass again |
| `ball` | the ball's point |
| `legal` | the points the ball may reach with the next pass. It is filled only on the human's turn; on the bot's turn and after the game it is `[]` |
| `passes` | every pass so far, oldest first. `move` numbers the moves from 0. `bounce` is `true` when the pass landed on an occupied point and the same side continues |
| `botMove` | the bot's passes played in answer to this request (see [Bot replies](#bot-replies)); they are also the last entries of `passes` |
| `result` | `null` while the game is on, otherwise a [Result](#result) |
| `series` | only on a game of a [Series](#series): `{"id": "…", "index": 1}`, the series and the game's index there (from 0). A single game has no such field |

### Result

```json
{"kind": "goal", "by": "human", "winner": "human", "rule": "R04"}
```

| `kind` | `by` is | `winner` | `rule` |
|---|---|---|---|
| `goal` | who passed into the opponent's goal | `by` | `R04` |
| `own-goal` | who passed into their own goal | the other side | `R04` |
| `stuck` | who had no legal pass (R07) | the other side | `R07` |
| `resign` | who resigned (always `human`) | `bot` | `null` |

A single game reports no score. In a [series](#series) every game counts one win for its `winner`, however it ended, a resignation included (R13, D20), and the series reports the score.

### Error

```json
{"error": {"code": "illegal-pass", "reason": "segment-used", "message": "that segment is already used (R02)"}}
```

| Status | `code` | When |
|---|---|---|
| `400` | `bad-request` | malformed JSON, a missing `to`, or an unknown size, level or `first` |
| `404` | `not-found` | unknown game id or API path |
| `409` | `game-over` | a pass or resignation after the game ended (R06) |
| `409` | `not-your-turn` | a pass while the bot is to move |
| `409` | `illegal-pass` | the pass breaks R02. `reason` is `not-neighbour`, `off-board`, `along-side` or `segment-used` |
| `409` | `game-not-over` | `next` on a series whose current game or match is still on |
| `409` | `series-over` | `next` on a decided series (R14) |
| `500` | `bot-no-move` | `next` on a match that is not over, when the bot plays no pass. It cannot happen while the engines agree (a legal pass always exists until the game ends); the match is left unchanged, so a client playing move after move stops |

A rejected pass changes nothing (R02, negative).

### NewMatch

```json
{"size": "8x8", "first": "ab-trap:4", "second": "ab-retreat:2", "seed": 42}
```

- `first` and `second` are required catalogue ids. `first` sits in the first seat: it moves first, draws in blue and attacks the top goal.
- `size` is optional (default `10x8`).
- `seed` is an optional integer. Without it the seed comes from the match id (the id read as a hexadecimal number; ids stay below 2^53, so the seed is non-negative and exact as a JavaScript number), so the id alone replays the match. The move with index `n` (from 0) is thought with seed `seed * 1000 + n`, as in `bot-tune`'s games. `bot-tune` also opens a game with four seeded random passes, which a match does not play.
- A missing or unknown id, an unknown size or a non-integer `seed` is rejected with `400`, code `bad-request`.

### Match

Two catalogue bots playing each other, one complete move per `next` request. A separate resource, so the Game fields `human` and `turn: "human" | "bot"` keep their meaning.

```json
{
  "id": "1f0c9a7e5b2d4c61",
  "size": {"id": "8x8", "length": 8, "width": 8},
  "first": "ab-trap:4",
  "second": "ab-retreat:2",
  "seed": 42,
  "ball": {"x": 5, "y": 3},
  "passes": [
    {"from": {"x": 4, "y": 4}, "to": {"x": 3, "y": 3}, "by": "first", "move": 0, "bounce": false},
    {"from": {"x": 3, "y": 3}, "to": {"x": 4, "y": 2}, "by": "second", "move": 1, "bounce": false}
  ],
  "lastMove": [{"from": {"x": 3, "y": 3}, "to": {"x": 4, "y": 2}, "by": "second", "move": 1, "bounce": false}],
  "turn": "first",
  "result": null
}
```

| Field | Meaning |
|---|---|
| `first`, `second` | the two catalogue ids, by seat |
| `seed` | the match's seed (see [NewMatch](#newmatch)); replaying it gives the same passes |
| `passes` | every pass so far, oldest first, in the Game pass shape with `by: "first" \| "second"` |
| `lastMove` | the passes of the move just played (also the last entries of `passes`); `[]` before the first move |
| `turn` | `"first"` or `"second"` while the match is on; `null` once it is over |
| `result` | `null` while the match is on, otherwise a [Result](#result) of kind `goal`, `own-goal` or `stuck`, with `by` and `winner` as seats (`"first"`, `"second"`) |

`next` on a match that is over answers `409`, code `game-over`.

A match of a [bot series](#matchseries) also carries `"series": {"id": "…", "index": 0}` and `"opening": K`, the number of random opening passes it started with, and each of those passes carries `"opening": true` (they are also the first `lastMove`). A single match has none of these fields and plays no opening.

### Series

A best-of-3 (first to 2 wins) or best-of-5 (first to 3) series of a player against one bot (R13–R15, D17–D21). Its games are ordinary [Games](#game): they are played, resigned and fetched through the game endpoints, and each carries `series`. The server draws the side that starts the first game at random; then the start alternates. The board size and the bot stay the same. A series lives in server memory only, with the same limits as games (D21); if it or one of its games is gone, it answers `404`.

#### NewSeries

```json
{"bestOf": 3, "size": "10x8", "level": "ab2"}
```

- `bestOf` is required, `3` or `5`. `size` and `level` follow [NewGame](#newgame) (in creator mode `level` may be any catalogue id). There is no `first`: the series draws it, and a body with `first` is rejected with `400`.
- A missing or other `bestOf`, an unknown size or level is rejected with `400`, code `bad-request`.

```json
{
  "id": "5c0e1a7e5b2d4c62",
  "bestOf": 3,
  "size": {"id": "10x8", "length": 10, "width": 8},
  "level": "ab2",
  "score": {"human": 1, "bot": 0},
  "games": [
    {"id": "3f9c1a7e5b2d4c60", "human": "first", "winner": "human"},
    {"id": "8a1c1a7e5b2d4c61", "human": "second", "winner": null}
  ],
  "winner": null,
  "game": {"id": "8a1c1a7e5b2d4c61", "…": "the current Game"}
}
```

| Field | Meaning |
|---|---|
| `score` | games won by each side (R13) |
| `games` | every game so far, oldest first: its id, the human's seat and its `winner` (`"human"`, `"bot"` or `null` while it is on) |
| `winner` | `"human"` or `"bot"` once a side has 2 (best of 3) or 3 (best of 5) wins, otherwise `null` (R14) |
| `game` | the current game (the last of `games`) as a full [Game](#game); its `botMove` is filled when the bot opened it in this request |

`POST /api/v1/series/{id}/next` starts the next game once the current one is over: `409 game-not-over` while it is on, `409 series-over` once the series is decided.

### MatchSeries

Creator mode only. A best-of-3 or best-of-5 series between two catalogue bots (D17). Its games are ordinary [Matches](#match), played one move per `POST /matches/{id}/next`.

#### NewMatchSeries

```json
{"bestOf": 5, "size": "8x8", "bots": ["strong", "search-access"], "seed": 42}
```

- `bestOf` (`3` or `5`) and `bots` (two catalogue ids; the same id twice is allowed) are required; `size` (default `10x8`) and `seed` work as in [NewMatch](#newmatch): without a seed, the series id read as hexadecimal is the seed.
- The bot in the first seat of game 0 is drawn from the seed; then the seats alternate (R15). Game `i`'s match seed is `(seed + i) mod 2^53`.
- **Random opening (R16).** Each match opens with 4 random passes, played by the rules for the side to move, drawn from the series seed and the game index. When the mover can pass into the opponent's goal, the pass scores. Otherwise it never ends in the mover's own goal, nor nearer the mover's own goal line than `length/2 − 1` rows (one row behind the centre), unless no other pass exists. An opening equal to an earlier game's opening in the same series is redrawn. The same seed replays every opening, every game and the series result (`docs/engine.md`).
- An unknown id, a bad `bestOf`, `bots` or `seed` is rejected with `400`, code `bad-request`.

```json
{
  "id": "1f0c9a7e5b2d4c63",
  "bestOf": 5,
  "size": {"id": "8x8", "length": 8, "width": 8},
  "bots": ["strong", "search-access"],
  "seed": 42,
  "score": [1, 1],
  "games": [{"id": "…", "first": 1, "winner": 1}, {"id": "…", "first": 0, "winner": 0}, {"id": "…", "first": 1, "winner": null}],
  "winner": null,
  "match": {"id": "…", "…": "the current Match"}
}
```

`score`, `games[].first` (the bot in the first seat), `games[].winner` and `winner` are indexes into `bots`, 0 or 1. `match` is the current match in full. `next` follows the rules of the Series `next`.

## Request headers

Two optional headers, both added for the admin view (spec `.ai/specs/2026-12-07-admin-view.md`, additive). A client that sends neither works as before.

| Header | Sent with | Meaning |
|---|---|---|
| `X-Admin-Token: <token>` | the four requests that start something (`POST /games`, `/series`, `/matches`, `/match-series`) and every admin request | Equal to the server's admin token (compared in constant time), it marks the new entry as the admin's (`admin: true` in the history) and opens the admin endpoints. Any other value, or any value when the server has no token, is ignored on a start request (it succeeds unmarked) and answered `401` on an admin request. The token is never read from the query string. |
| `X-Browser-Id: <id>` | the four start requests | A random id the browser keeps, exactly 32 lowercase hex characters; any other value is ignored. It is saved with the new entry only to count distinct browsers in the statistics. It never sets the admin mark and never opens an admin endpoint. |

No IP address, user agent or other request data is stored. A game started by `POST /series/{id}/next` (and a match by `POST /match-series/{id}/next`) takes the admin mark and the browser id of its series, whatever headers `next` carries.

## Admin view

With `--admin-token-file FILE` (`README.md`) the server reads one token (at least 16 characters, surrounding whitespace trimmed). The admin endpoints answer only a request whose `X-Admin-Token` header is that token: otherwise `401` with code `unauthorized`, and no data. Without the flag every `/api/v1/admin/…` path answers `404 not-found`, like any unknown path. All admin endpoints are `GET` and every response carries `Cache-Control: no-store`, as every API response does.

The admin view reads the **history**: every game, series, match and bot series this server recorded (with `--data-dir`, also those saved by earlier runs). The history never makes an entry playable: an entry of an earlier run answers `404` on the player endpoints.

Times are UTC, ISO 8601 with milliseconds and `Z`, e.g. `"2026-12-07T10:15:00.123Z"`. `startedAt` is the time of the request that created the entry; `lastMoveAt` the time the latest pass was recorded, or `null`. Last activity is `lastMoveAt`, or `startedAt` without it; for a series, the latest among its games.

### Session

`GET /api/v1/admin/session` answers `{"admin": true, "dataDir": true}`; `dataDir` says whether the history is saved to disk (`--data-dir`).

### EntryList

`GET /api/v1/admin/entries`, query parameters all optional: `kind` (`game` | `series` | `match` | `match-series`), `state` (`on` | `over` | `abandoned`), `hideAdmin` (`1` leaves out the admin's entries, `0` keeps them), `offset` (default 0), `limit` (default 100, at most 500: a larger one is cut to 500). Any other value is `400 bad-request`.

The list holds top-level entries only: single games, series, single matches and bot series (a game of a series is in its series). Newest `startedAt` first, ties by id.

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
| `total` | entries matching the filters, before `offset` and `limit` |
| `kind`, `id` | the entry's kind and id |
| `startedAt`, `lastMoveAt` | as above; for a series `lastMoveAt` is the latest among its games |
| `size` | size id |
| `level` | the bot's id for `game` and `series`; `null` for the bot kinds |
| `bots` | `[first, second]` for a `match`, the series' `bots` for a `match-series`; `null` otherwise |
| `starter` | who started (game 0 for a series): `"human"` or `"bot"` for `game` and `series`; the catalogue id in the first seat for `match` and `match-series` |
| `state` | `over`: a result, or a decided series. `on`: not over, recorded by this server process, last activity under 60 minutes ago. `abandoned`: not over otherwise (an entry of an earlier run is never `on`) |
| `result` | the [Result](#result) of a `game`, or of a `match` (seats as in [Match](#match)); `null` otherwise |
| `winner` | `game` and `series`: `"human"`, `"bot"` or `null`; `match` and `match-series`: the winning catalogue id or `null` |
| `moves` | complete moves played (the last pass's `move` + 1, 0 without passes); for a series the sum over its games |
| `bestOf`, `score` | a series: `bestOf` and `{"human": n, "bot": n}`; a bot series: `bestOf` and `[n, n]` (indexes into `bots`); `null` for single entries |
| `games` | the number of games (1 for a single entry) |
| `admin` | the admin mark |

The browser id is never shown.

### EntryDetail

`GET /api/v1/admin/entries/{kind}/{id}`: the list item's fields, with `size` as the full size object (`{"id", "length", "width"}`), plus:

- `game`: `human` (`"first"` or `"second"`), `passes` (the [Game](#game) pass shape) and `series` (`{"id", "index"}` or `null`).
- `match`: `first`, `second`, `seed`, `opening`, `passes` (the [Match](#match) pass shape) and `series`.
- `series` and `match-series`: `items`, every game (or match) of the series as its own EntryDetail, oldest first. A game whose saved file is missing is left out.

An entry that is still on is returned as it is at the moment of the request: read-only, nothing changes. An unknown kind or id is `404`.

### Stats

`GET /api/v1/admin/stats`, with the optional `hideAdmin=1` that leaves out every entry marked as the admin's. Over every entry in the history:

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

- `totals.games` counts games against a bot, single and in series; `totals.matches` counts matches, single and in bot series.
- `byKind`: `single` games not in a series, `inSeries` games in a series, `match` all matches.
- `byLevel`: games against a bot by level id, most games first, ties by id.
- `endings`, over games against a bot: `humanWon` and `botWon` are finished games with that winner, whether by `goal`, `own-goal` or `stuck`; `resign`; `unfinished` the games in state `on`; `abandoned` those in state `abandoned`. They add up to `totals.games`.
- `stuck`: the finished games against a bot that ended with that side stuck (R07). They are already counted in `endings`: `human` stuck is a bot win, `bot` stuck a human win.
- `averageMoves`: the mean complete moves over finished games against a bot (`game`) and finished matches (`match`); `null` when there is none.
- `perHour`: games and matches started in each of the last 48 whole UTC hours up to and including the current one, oldest first, zeros included. `perDay`: every UTC day from the first start in the history to today, oldest first, zeros included.
- `browsers`: distinct browser ids among the counted entries. Entries without one count everywhere else, not here. It counts browsers, not people.

## Creator mode

The server flag `--creator` (off by default, `README.md`) turns on creator mode: the `catalogue` field of [Config](#config), catalogue ids in [NewGame](#newgame) and [NewSeries](#newseries), and the [Match](#match) and [MatchSeries](#matchseries) endpoints. With it off the API is the one above without those, exactly as before.

Think time in creator mode: a catalogue id that is a public level keeps its bound (see [Limits](#limits)). Every other id plays by its counts (node budgets, depth, iterations), as in `bot-tune`, under a hard wall of **60 s per move**. Past the wall the server plays the move of a shallower search and logs it: depth 2 for an alpha-beta bot (same evaluation and guard), the first iteration for a search bot, 500 iterations for an MCTS bot. In creator mode the server also lets a request run up to 90 s before it drops the connection.

## Limits

- Games live in server memory only. They are lost on restart, and the oldest are dropped beyond 1000 live games. Matches live the same way, with their own limit of 1000, and so do series of each kind (D21). This holds with `--data-dir` too: a saved game is history for the admin view, never playable again (D37).
- The history the admin view reads: without `--data-dir` it lives in memory, at most 1000 entries of each kind, the oldest dropped, and is lost on restart. With `--data-dir DIR` every entry is saved as one JSON file under `DIR/entries/` and kept until its last activity is three calendar years old; expired entries are deleted at start and every 6 hours.
- `ab2` and `ab4` are bounded by fixed node and iteration counts. `ab-retreat4` first finds its depth-2 move, then searches depth 4 for what is left of 2 s. When depth 4 runs out of time, it plays the depth-2 move. A `"search"` level thinks for up to `timeMs` per move (Q03, answered for these levels), plus the time to generate its moves; in a huge late-game position the first search iteration always completes, so a reply can come late.
- While the bot thinks in one game or match, requests for other games and matches are answered at once. A second request on the same game or match waits for the first. A series is locked the same way: while `next` (or the creation) waits for the bot to open the new game, other requests on the same series wait too.
