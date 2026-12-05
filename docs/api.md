# Game API (backend ↔ frontend), v1

The Haskell server (`paper-soccer-server`) serves the frontend files from `web/` and this JSON API under `/api/v1`. The API is plain request/response, with no SSE or WebSocket, and needs no authentication: play is anonymous (ADR 0001, D01, N02). This wire format is a protected surface (`BACKWARD_COMPATIBILITY.md`).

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

The three match endpoints exist only in [creator mode](#creator-mode); with it off they answer `404` like any unknown path.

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
- `algorithm` is `"alpha-beta"` (with `depth`, counted in complete moves), `"mcts"` (with `iterations`) or `"search"` (with `timeMs`, the most the bot thinks per move). `"search"` was added before the first release for the `strong` and `master` levels (spec `.ai/specs/2026-11-28-stronger-bot-level.md`). Since E26 the public search levels are `strong` and `search-access`. A client that does not know an `algorithm` value should still list the level by its rank.

  ```json
  {"id": "ab-retreat4", "rank": 3, "algorithm": "alpha-beta", "depth": 4, "evaluation": "retreat"},
  {"id": "strong", "rank": 4, "algorithm": "search", "timeMs": 1000},
  {"id": "search-access", "rank": 5, "algorithm": "search", "timeMs": 1000, "evaluation": "goal-access"}
  ```
- An alpha-beta level may carry `evaluation`. Only `"retreat"` exists: the bot prefers moves that end near its own goal and never lets the opponent score at once when it can avoid it (`docs/engine.md`). Without the field the level uses the usual progress evaluation. `evaluation` and `ab-retreat4` were added before the first release (issue #60). Adding `ab-retreat4` at rank 4 moved `strong` to rank 5 and `master` to rank 6; their ids did not change.
- A search level may carry `evaluation` too (since E26, additive): `"goal-access"` on `search-access`, which searches with the goal-access evaluation (it keeps the way into its own goal closed, `docs/engine.md`). Without the field a search level uses the trap-aware evaluation, as `strong` does. In creator mode a catalogue search id may also carry `"phase"` (`search-phase:N`) or `"learned"` (`search-learned-g3:N`, since E31, and `search-learned:N`, since E33).
- Since E26 (before the first release, spec `.ai/specs/2026-11-30-tournament-and-search-access.md`, D3) the public list is `ab2` (1), `ab4` (2), `ab-retreat4` (3), `strong` (4), `search-access` (5). `master` left it: a new game with `"level": "master"` is rejected with `400` unless creator mode is on, where `master` stays a catalogue id. This changed rank 5 (pre-release, `BACKWARD_COMPATIBILITY.md`).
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

No score is reported. Tournament scoring (R08) is out of scope (N01).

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

## Creator mode

The server flag `--creator` (off by default, `README.md`) turns on creator mode: the `catalogue` field of [Config](#config), catalogue ids in [NewGame](#newgame), and the [Match](#match) endpoints. With it off the API is the one above without those three, exactly as before.

Think time in creator mode: a catalogue id that is a public level keeps its bound (see [Limits](#limits)). Every other id plays by its counts (node budgets, depth, iterations), as in `bot-tune`, under a hard wall of **60 s per move**. Past the wall the server plays the move of a shallower search and logs it: depth 2 for an alpha-beta bot (same evaluation and guard), the first iteration for a search bot, 500 iterations for an MCTS bot. In creator mode the server also lets a request run up to 90 s before it drops the connection.

## Limits

- Games live in server memory only. They are lost on restart, and the oldest are dropped beyond 1000 live games. Matches live the same way, with their own limit of 1000.
- `ab2` and `ab4` are bounded by fixed node and iteration counts. `ab-retreat4` first finds its depth-2 move, then searches depth 4 for what is left of 2 s. When depth 4 runs out of time, it plays the depth-2 move. A `"search"` level thinks for up to `timeMs` per move (Q03, answered for these levels), plus the time to generate its moves; in a huge late-game position the first search iteration always completes, so a reply can come late.
- While the bot thinks in one game or match, requests for other games and matches are answered at once. A second request on the same game or match waits for the first.
