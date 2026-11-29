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
- `algorithm` is `"alpha-beta"` (with `depth`, counted in complete moves), `"mcts"` (with `iterations`) or `"search"` (with `timeMs`, the most the bot thinks per move). `"search"` was added before the first release for the `strong` and `master` levels (spec `.ai/specs/2026-11-28-stronger-bot-level.md`); a client that does not know an `algorithm` value should still list the level by its rank.

  ```json
  {"id": "ab-retreat4", "rank": 3, "algorithm": "alpha-beta", "depth": 4, "evaluation": "retreat"},
  {"id": "strong", "rank": 4, "algorithm": "search", "timeMs": 1000},
  {"id": "master", "rank": 5, "algorithm": "search", "timeMs": 5000}
  ```
- An alpha-beta level may carry `evaluation`. Only `"retreat"` exists: the bot prefers moves that end near its own goal and never lets the opponent score at once when it can avoid it (`docs/engine.md`). Without the field the level uses the usual progress evaluation. `evaluation` and `ab-retreat4` were added before the first release (issue #60). Adding `ab-retreat4` at rank 4 moved `strong` to rank 5 and `master` to rank 6; their ids did not change.
- Since E14 (before the first release) the public list has five levels: `ab2` (1), `ab4` (2), `ab-retreat4` (3), `strong` (4), `master` (5). `mcts` left it; a new game with `"level": "mcts"` is rejected with `400` unless creator mode is on. The ids did not change; the ranks of `ab-retreat4`, `strong` and `master` did.
- The client shows the levels by rank and must not hard-code their ids.

### NewGame

```json
{"size": "10x8", "level": "ab2", "first": "human"}
```

- Every field is optional and falls back to `defaults`.
- `first` is `"human"` or `"bot"`.
- An unknown size (for example `"9x9"`), an unknown level or another `first` value is rejected with `400`, code `bad-request`.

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

A rejected pass changes nothing (R02, negative).

## Limits

- Games live in server memory only. They are lost on restart, and the oldest are dropped beyond 1000 live games.
- `ab2` and `ab4` are bounded by fixed node and iteration counts. `ab-retreat4` first finds its depth-2 move, then searches depth 4 for what is left of 2 s. When depth 4 runs out of time, it plays the depth-2 move. A `"search"` level thinks for up to `timeMs` per move (Q03, answered for these levels), plus the time to generate its moves; in a huge late-game position the first search iteration always completes, so a reply can come late.
- While the bot thinks in one game, requests for other games are answered at once. A second request on the same game waits for the first.
