# Game API (backend ↔ frontend), v1

The Haskell server (`paper-soccer-server`) serves the frontend files from `web/` and this JSON API under `/api/v1`. The API is plain request/response, with no SSE or WebSocket, and needs no authentication: play is anonymous (ADR 0001, D01, N02). Only the optional [admin view](#admin-view) needs a token. A game between two people ([PvpGame](#pvpgame), E52) gives each player a secret seat token instead of a login. This wire format is a protected surface (`BACKWARD_COMPATIBILITY.md`).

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
| `POST /api/v1/games/{id}/passes` | `{"to": Point}`, optional `"hold": true` ([Held passes](#held-passes)) | `200` [Game](#game) | `400`, `404`, `409` |
| `POST /api/v1/games/{id}/passes/undo` | optional `{"pending": n}` | `200` [Game](#game), the newest held pass taken back ([Held passes](#held-passes)) | `400`, `404`, `409` (`nothing-pending`, `pending-changed`) |
| `POST /api/v1/games/{id}/confirm` | optional `{"pending": n}` | `200` [Game](#game), the held move confirmed and the bot's answer in `botMove` | `400`, `404`, `409` (`nothing-pending`, `move-not-finished`, `pending-changed`) |
| `POST /api/v1/games/{id}/resign` | — (empty or `{}`) | `200` [Game](#game) | `404`, `409` |
| `POST /api/v1/games/{id}/takeback` | — (empty or `{}`) | `200` [Game](#game), the human to move again ([Takeback](#takeback)) | `404`, `409` (`not-training`, `nothing-to-take-back`, `busy`) |
| `POST /api/v1/matches` | [NewMatch](#newmatch) | `201` [Match](#match) | `400`; `404` with creator mode off |
| `GET /api/v1/matches/{id}` | — | `200` [Match](#match) | `404` |
| `POST /api/v1/matches/{id}/next` | — | `200` [Match](#match), after the side to move played one complete move | `404`, `409` (match over), `500` (`bot-no-move`) |
| `POST /api/v1/series` | [NewSeries](#newseries) | `201` [Series](#series), its first game started | `400` |
| `GET /api/v1/series/{id}` | — | `200` [Series](#series) | `404` |
| `POST /api/v1/series/{id}/next` | — | `200` [Series](#series), the next game started | `404`, `409` (`game-not-over`, `series-over`) |
| `POST /api/v1/match-series` | [NewMatchSeries](#newmatchseries) | `201` [MatchSeries](#matchseries), its first match started and opened | `400`; `404` with creator mode off |
| `GET /api/v1/match-series/{id}` | — | `200` [MatchSeries](#matchseries) | `404` |
| `POST /api/v1/match-series/{id}/next` | — | `200` [MatchSeries](#matchseries), the next match started and opened | `404`, `409` (`game-not-over`, `series-over`) |
| `POST /api/v1/pvp` | [NewPvp](#newpvp) | `201` [PvpGame](#pvpgame) with `seatToken` | `400` |
| `GET /api/v1/pvp/{id}` | — | `200` [PvpGame](#pvpgame) | `404` |
| `GET /api/v1/pvp/code/{code}` | — | `200` [PvpGame](#pvpgame) of a `waiting` game | `404`, `409` (`game-taken`, `invite-expired`) |
| `POST /api/v1/pvp/{id}/join` | `{"nickname": "…"}` | `200` [PvpGame](#pvpgame) with `seatToken` | `400`, `404`, `409` (`game-taken`, `invite-expired`) |
| `POST /api/v1/pvp/{id}/passes` | `{"to": Point}` | `200` [PvpGame](#pvpgame) | `400`, `403`, `404`, `409` |
| `POST /api/v1/pvp/{id}/resign` | — (empty or `{}`) | `200` [PvpGame](#pvpgame) | `403`, `404`, `409` |
| `POST /api/v1/pvp/{id}/rematch` | — (empty or `{}`) | `200` [PvpGame](#pvpgame), the [rematch](#rematch) proposed or agreed | `403`, `404`, `409` (`game-not-over`, `no-rematch`) |
| `POST /api/v1/pvp/{id}/rematch/cancel` | — (empty or `{}`) | `200` [PvpGame](#pvpgame), the proposal declined or withdrawn | `403`, `404`, `409` (`no-proposal`) |

| `GET /api/v1/admin/session` | — | `200` `{"admin": true, "dataDir": bool}` | `401`; `404` without an admin token |
| `GET /api/v1/admin/entries` | — (query: `kind`, `state`, `hideAdmin`, `offset`, `limit`) | `200` [EntryList](#entrylist) | `400`, `401`; `404` without an admin token |
| `GET /api/v1/admin/entries/{kind}/{id}` | — | `200` [EntryDetail](#entrydetail) | `401`, `404` |
| `GET /api/v1/admin/stats` | — (query: `hideAdmin`) | `200` [Stats](#stats) | `400`, `401`; `404` without an admin token |

The three match endpoints and the three match-series endpoints exist only in [creator mode](#creator-mode); with it off they answer `404` like any unknown path. The series endpoints (E05, spec `.ai/specs/2026-12-05-series-of-games.md`, added before the first release, additive) are described under [Series](#series).

The eight PvP endpoints (E52, spec `.ai/specs/2026-12-24-person-vs-person.md`, additive; the two rematch endpoints since #395) exist with creator mode on or off; see [PvpGame](#pvpgame) for their headers.

The four admin endpoints exist only when the server has an admin token (`--admin-token-file`); see [Admin view](#admin-view).

Every other `GET` path serves a file from `web/`, and `/` serves `web/index.html`. A `.wasm` file is served as `application/wasm` (E59-S06). An unknown `/api/` path answers `404` with an [Error](#error).

### Bot replies

When the human's pass ends their move (the pass landed on a free point), the server plays the bot's whole move before it answers. The response then lists the bot's passes in `botMove`, in order, so the client can draw them one by one. `botMove` is also filled when a game starts with the bot to move (`first: "bot"`). Otherwise it is `[]`.

## Types

### Config

```json
{
  "sizes":  [{"id": "10x8", "length": 10, "width": 8}, {"id": "8x8", "length": 8, "width": 8}],
  "levels": [{"id": "ab2", "rank": 1, "algorithm": "alpha-beta", "depth": 2}, …],
  "defaults": {"size": "10x8", "level": "ab2", "first": "human"},
  "accounts": false,
  "engine": false,
  "operator": null,
  "build": {"version": "0.4.0", "commit": "c31b491…"}
}
```

- `build` (#411, additive, always present) is the installed version of this server: `{"version": "X.Y.Z", "commit": "<7 to 40 lowercase hex>"}` when the server runs exactly the code of the tag `vX.Y.Z`, `{"version": null, "commit": "…"}` for any other commit (a commit after 0.4.0 is never `0.4.0`, whatever the package version says), or `null` when unknown (started by hand from a working copy). The server reads it once, at start, from `build.json` in its web directory, which is written when packing a release (`release.yml`) or deploying (`deploy/build-info.sh`, run by `deploy/prodesk1.sh`) and is git-ignored; a malformed file is a warning at start and `null`. The client shows `v0.4.0` (linked to the GitHub release), the short commit (linked to the commit) or `dev`, at the bottom of the start screen and of the admin view, and accepts only `X.Y.Z` and 7–40 hex characters before building a link.

- `accounts` (E53, additive) says whether this server has accounts and login ([Accounts and login](#accounts-and-login)).
- `operator` (#408, additive, always present) is who runs this server, for the privacy page (`web/privacy.html`): `{"name": "…", "contact": "…", "backupDays": 14}` from the server's `--operator-file FILE` (`README.md`; `backupDays` is `null` when the file does not give it), or `null` without the file. The server never invents it; a client shows "no contact given" for `null`.
- `engine` (E59-S06, additive, always present) says whether this server serves the browser engine of training mode (spec `.ai/specs/2026-12-26-training-mode.md`, ADR 0002): `true` when the server found `engine/engine-wasm.wasm` in its web directory at start. Its files are then plain [static files](#endpoints) under `/engine/`: `engine-wasm.wasm` (served as `application/wasm`) and its JSFFI glue `ghc_wasm_jsffi.js`, next to the committed Worker files. With `false` the client shows no trainer and no training option; everything else is unchanged. The server looks once, at start: a file added later needs a restart. The engine is advisory only, and the server stays the only judge of legal passes.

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
- `training` (E61-S02, additive, optional, default `false`) starts a [training game](#training-games) when `true`. A value that is not a boolean is `400 bad-request`. [NewSeries](#newseries) and [NewPvp](#newpvp) do not take it: `"training": true` (or any value but `false`) there is `400 bad-request`.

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
| `training` | `true` for a [training game](#training-games), `false` otherwise (E61-S02, additive, always present) |
| `pending` | the human's [held passes](#held-passes) of the move in progress, oldest first, in the pass shape; `[]` when none is held (#440, additive, always present). They are not in `passes` |
| `awaitingConfirm` | `true` when the held passes end the move (to the bot's turn, a goal, an own goal or a stuck ball): the move waits for `confirm` or a take-back, and `legal` is `[]` (#440, additive, always present) |
| `pendingResult` | how the game would end if the held move were confirmed, a [Result](#result), or `null` (#440, additive, always present). `result` stays `null` until it is confirmed |
| `now`, `turnDeadline`, `confirmDeadline` | only on a tournament game (#441, #440, additive): the server's time, when the person's turn ends (the [time limits](#time-limits): 10 minutes from the start of the turn, never from a held pass) and when a finished held move confirms itself. `turnDeadline` is `null` unless it is the person's turn, `confirmDeadline` unless a finished move is held |

### Held passes

A client may hold the passes of the player's move until the player confirms it (#440, spec `.ai/specs/2026-12-31-confirm-and-take-back-a-pass.md`): a slip of the finger is taken back, and the pass that ends the move is confirmed before the opponent moves. The browser always holds; a client that sends no `hold` plays exactly as before.

- **Hold.** `POST …/passes` with `{"to": Point, "hold": true}` checks the pass with the server's engine as always, from the position after the passes already held, but does not enter it into the game: the answer lists it in `pending`, `ball` and `passes` stay the confirmed ones, and `legal` is from the held position. The bot does not answer. Once the held passes end the move, `awaitingConfirm` is `true` and another pass is `409 move-not-confirmed`.
- **Take back.** `POST …/passes/undo` removes the newest held pass; repeated, it goes back to the start of the move. With nothing held it is `409 nothing-pending`.
- **Confirm.** `POST …/confirm` enters the held move into the game, as if its passes had been sent without `hold`, and the bot answers in `botMove`. While the held passes do not end the move it is `409 move-not-finished`; with nothing held `409 nothing-pending`.
- **Once only.** Both take a `pending` count, the number of held passes the client sees. When it differs from the server's, the request is `409 pending-changed` and changes nothing, so a double press or a repeated request never takes back or confirms twice.
- **A pass without `hold`** while passes are held confirms them together with it.
- Held passes are never saved: not in the history, an own history, the admin view or a saved game; a GET shows them, so a reload keeps them. Resigning drops them. In a [training game](#training-games) a [takeback](#takeback) removes the held passes first.
- **Time limits.** A game against a bot outside a tournament has none: a finished move waits until it is confirmed. In a tournament game (and a [PvpGame](#pvpgame)) a finished held move confirms itself one minute after it was finished (`confirmDeadline`), or at the end of the turn if that comes first; an unfinished one loses on time as before. A held pass never gives more time for the turn.

### Training games

A training game (E61, spec `.ai/specs/2026-12-26-training-mode.md`, D52) is a single game against a bot started with `"training": true`. It plays exactly as any game, by the same endpoints and rules, and the browser grades its moves with the engine of [Config](#config) `engine`. It does not count anywhere: it lives in server memory only, like every game, and is **never** written to the data directory, never marked for an [own history](#own-history) (whatever the session and its `storeGames`), and never in the [admin view](#admin-view) or its statistics. It is lost on a restart, and then answers `404` as any unknown game. Unlike an ordinary game, a training game takes moves back.

#### Takeback

`POST /api/v1/games/{id}/takeback`, with an empty body (or `{}`), answers the [Game](#game) after the takeback, with `botMove: []`. It removes, in this order:

- the human's passes of an unfinished move (`inMove` on the human's turn), back to the start of that move;
- otherwise the human's last complete move and every bot pass after it (the bot's reply). A game that ended on the human's own move has no bot reply to remove.

After it the human is to move at the start of a move. A finished training game reopens: `result` becomes `null`. A resignation is removed together with the move before it; a resignation before any pass of the human's is removed alone. Takebacks are unlimited, and play goes on from the new position as before (the bot answers the same position the same way).

The server rebuilds the game by replaying the passes that remain with its own engine, so no rule is decided anew. Errors, none of which changes the game:

- `404 not-found`: an unknown game.
- `409 not-training`: an ordinary game (including a game of a series).
- `409 nothing-to-take-back`: the human has made no pass yet and has not resigned (seated first before any move, or seated second with only the bot's move made).
- `409 busy`: another request on the same game is being processed (a pass the bot is answering). Try again once it answers; the browser disables "Cofnij" while a pass is in flight.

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

A [PvpGame](#pvpgame) has its own result kinds (`resign` by either seat, `timeout`, `invite-expired`), with seats for `by` and `winner`; a Game never has them.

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
| `409` | `not-your-turn` | a pass while the bot is to move; in a PvP game, a pass with the seat token of the side not to move |
| `409` | `illegal-pass` | the pass breaks R02. `reason` is `not-neighbour`, `off-board`, `along-side` or `segment-used` |
| `409` | `game-not-over` | `next` on a series whose current game or match is still on |
| `409` | `series-over` | `next` on a decided series (R14) |
| `409` | `not-training` | a [takeback](#takeback) in a game that is not a training game (E61-S03) |
| `409` | `nothing-to-take-back` | a [takeback](#takeback) before any pass of the human's (E61-S03) |
| `409` | `busy` | a [takeback](#takeback) while another request on the same game is processed (E61-S03) |
| `400` | `bad-request`, `reason: "nickname"` | a PvP create or join with a missing or invalid nickname ([PvpGame](#pvpgame), P6) |
| `400` | `bad-request`, `reason: "linkBase"` | a PvP create with an invalid `linkBase` ([NewPvp](#newpvp), E58) |
| `403` | `not-your-seat` | a PvP pass, resignation or rematch request without a valid seat token |
| `409` | `not-started` | a PvP pass or resignation before the guest joined |
| `409` | `game-taken` | a PvP join, or a join code lookup, on a game that has a guest, or that is over |
| `409` | `invite-expired` | a PvP join, or a join code lookup, on an expired invite |
| `409` | `game-not-over` | a PvP [rematch](#rematch) on a game that is `waiting` or `on` (#395) |
| `409` | `no-rematch` | a PvP [rematch](#rematch) on an expired invite (#395) |
| `409` | `no-proposal` | declining or withdrawing a PvP [rematch](#rematch) when no proposal is pending (#395) |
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
- A series is never a [training game](#training-games): `training` with any value but `false` is `400 bad-request` (E61-S02).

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

### PvpGame

A game between two people, each on their own device, by an invite link or a join code (E52, spec `.ai/specs/2026-12-24-person-vs-person.md`, additive). A separate resource, so the Game fields `human`, `turn: "human" | "bot"` and `botMove` keep their meaning, as with a Match. No login is needed at any step (R20).

- The creator (the **host**) gets the game id and a secret **seat token**. The invite link holds the id only (`…/#join/<id>`). The second person (the **guest**) joins with the id and gets their own seat token. A link admits one guest only.
- Instead of the link, the host can tell the guest the game's 6-character **join code** (`code`). The guest's client resolves it with `GET /api/v1/pvp/code/{code}` to the game (and its `id`), then joins by the id as above.
- The server draws who moves first when the guest joins (P4). The seat `"first"` moves first and attacks the top goal, as in a Match.
- The rules are exactly those of a game against a bot (R01–R07, R12), every pass checked by the readable engine (D04).
- The side not to move polls `GET /api/v1/pvp/{id}` (every 2 s in the browser) to see the other side's passes. A GET does no thinking.

| Method and path | Body | Headers | Success | Errors |
|---|---|---|---|---|
| `POST /api/v1/pvp` | [NewPvp](#newpvp) | `X-Admin-Token`, `X-Browser-Id` (optional) | `201` PvpGame with `seatToken` | `400` |
| `GET /api/v1/pvp/{id}` | — | `X-Seat-Token` (optional) | `200` PvpGame | `404` |
| `GET /api/v1/pvp/code/{code}` | — | — | `200` PvpGame, as for a viewer | `404`, `409` (`game-taken`, `invite-expired`) |
| `POST /api/v1/pvp/{id}/join` | `{"nickname": "…"}` | `X-Admin-Token`, `X-Browser-Id` (optional) | `200` PvpGame with `seatToken` | `400`, `404`, `409` (`game-taken`, `invite-expired`) |
| `POST /api/v1/pvp/{id}/passes` | `{"to": Point}` | `X-Seat-Token` | `200` PvpGame | `400`, `403`, `404`, `409` |
| `POST /api/v1/pvp/{id}/resign` | — (empty or `{}`) | `X-Seat-Token` | `200` PvpGame | `403`, `404`, `409` |
| `POST /api/v1/pvp/{id}/rematch` | — (empty or `{}`) | `X-Seat-Token`; `X-Admin-Token`, `X-Browser-Id` (optional) | `200` PvpGame | `403`, `404`, `409` |
| `POST /api/v1/pvp/{id}/rematch/cancel` | — (empty or `{}`) | `X-Seat-Token` | `200` PvpGame | `403`, `404`, `409` |

These exist with creator mode on or off. An unknown or malformed id is `404 not-found`.

#### Seat tokens and ids

- A game id and a seat token are each 128 random bits from the operating system's random source, as 32 lowercase hex characters. They are never drawn from a predictable generator.
- A seat token is given only in the answer to the request that took that seat (create, join), as `seatToken`, or, for the next game of a [rematch](#rematch), only in the answer to that seat's own `POST …/rematch`, as `rematch.seatToken`. It is never in a GET answer, never in the invite link, never logged and never saved in the history.
- Every pass and resignation sends the token of the side making it in `X-Seat-Token`. The server compares it in constant time. A `GET` may send it too: the answer then says which seat the caller holds (`you`) and fills `legal` for the seat to move. A GET with a missing or unknown token is answered as for a viewer, never with an error.
- Anyone holding the id can read the game, but nobody can act without a seat token.

#### Join codes

- Every new PvP game also gets a **join code**: 6 characters from `ABCDEFGHJKMNPQRSTUVWXYZ23456789` (capital letters and digits without the look-alikes `I`, `L`, `O`, `0` and `1`), drawn from the operating system's random source with rejection sampling, so every character is equally likely. No two live games hold the same code; the code is forgotten when its game is dropped (P10).
- The code is shown (`code`) and resolved only while the game is `waiting`; it is never saved in the history. It is meant to be read out or typed, not to be secret: it only finds the game, and the join still needs a nickname and admits one guest.
- `GET /api/v1/pvp/code/{code}` normalises the code first: whitespace and `-` anywhere are dropped and letters upper-cased, so `k7m 2qx`, `K7M-2QX` and `K7M2QX` are the same code. It answers the PvpGame exactly as `GET /api/v1/pvp/{id}` answers a viewer (`you: null`, no seat token), so the client learns the `id` and can join. A code that is malformed or that no live game holds is `404 not-found`. As before any request on a PvP game, the time limits are applied first; then a game whose invite expired is `409 invite-expired`, and one that has a guest or is over `409 game-taken`.

#### NewPvp

```json
{"size": "10x8", "nickname": "Ala", "linkBase": "https://pilkarzyki.example/"}
```

- `size` is optional (the Config default). An unknown size is `400 bad-request`.
- `nickname` is required (P6). Surrounding whitespace is trimmed. The result is 1–20 characters (Unicode code points): letters and digits of any script, space, `-`, `_`, `.` and `'`, with no two spaces in a row. Anything else, or a missing nickname, is `400 bad-request` with `reason: "nickname"`, and nothing is created. Two players may give the same nickname.
- The join body `{"nickname": "…"}` follows the same rule.
- A game between two people is never a [training game](#training-games): `training` with any value but `false` is `400 bad-request` (no `reason`), and nothing is created (E61-S02).
- `linkBase` is optional (E58, additive): the page address the host's client is served from, so the server can draw the QR code of the short invite link `linkBase#k/code` (`qr` below); the server cannot derive its public address behind a proxy. It is a string of at most 200 characters (Unicode code points), starting `http://` or `https://`, with no `#`, no whitespace and no control characters. Anything else (another type, `null` included) is `400 bad-request` with `reason: "linkBase"`, and nothing is created. Without it the game is created exactly as before. `linkBase` lives with the live game in memory only: it is never saved in the history, never in any answer and never shown to the guest or the admin.

#### The PvpGame object

```json
{
  "id": "9f3c1a7e5b2d4c609f3c1a7e5b2d4c60",
  "size": {"id": "10x8", "length": 10, "width": 8},
  "state": "on",
  "host":  {"nickname": "Ala", "seat": "second"},
  "guest": {"nickname": "Ola", "seat": "first"},
  "you": "host",
  "turn": "first",
  "inMove": false,
  "ball": {"x": 4, "y": 5},
  "legal": [],
  "passes": [{"from": {"x": 4, "y": 5}, "to": {"x": 4, "y": 4}, "by": "first", "move": 0, "bounce": false}],
  "result": null,
  "code": null,
  "now": "2026-12-24T10:15:00.123Z",
  "inviteExpiresAt": null,
  "turnDeadline": "2026-12-24T10:25:00.123Z",
  "pending": [],
  "awaitingConfirm": false,
  "pendingResult": null,
  "confirmDeadline": null
}
```

| Field | Meaning |
|---|---|
| `id` | the game id, 32 lowercase hex characters |
| `state` | `waiting` (no guest yet), `on`, `over` (a result) or `expired` (the invite expired) |
| `host`, `guest` | `{"nickname", "seat"}`. `seat` is `"first"` or `"second"`, `null` while waiting. `guest` is `null` while waiting (and on an expired invite). The seat `"first"` moves first and attacks the top goal, as in a Match |
| `you` | `"host"` or `"guest"` when the request carried that seat's token, otherwise `null` (a viewer) |
| `turn` | `"first"` or `"second"` while `on`, otherwise `null` |
| `inMove`, `ball` | as in a [Game](#game) |
| `legal` | filled only in an answer to the seat to move: a request carrying that seat's token, on that seat's turn, while the game is `on`. Every other answer has `legal: []`. The browser never computes legality |
| `passes` | every pass, oldest first, the [Match](#match) pass shape (`by` is a seat) |
| `result` | `null`, or a result with seats for `by` and `winner` (below) |
| `code` | the [join code](#join-codes), 6 characters, while `waiting`; `null` otherwise (additive) |
| `now`, `inviteExpiresAt`, `turnDeadline` | server times (UTC, ISO 8601 with milliseconds and `Z`). `inviteExpiresAt` is set only while `waiting`, and `turnDeadline` only while `on`; otherwise `null`. A client counts down from the server's `now`, not its own clock |
| `seatToken` | only in the answers of create and join: the secret of the seat just taken. Absent from every other answer |
| `pending`, `awaitingConfirm`, `pendingResult` | the [held passes](#held-passes) of the seat to move, as in a [Game](#game), in every answer, the other seat's and a viewer's too, so both players see every held pass and take-back as it happens (#440, additive, always present; `[]`, `false`, `null` unless `on`). A held goal does not end the game: `state` stays `on` and `result` `null` until it is confirmed |
| `confirmDeadline` | when a finished held move confirms itself: one minute after it was finished, never after `turnDeadline`; otherwise `null` (#440, additive) |
| `rematch` | the [rematch](#rematch) after the end (#395, additive): `null` before any proposal, on a game that is not over, and always in a viewer's answer (no seat token); otherwise an object, below |
| `qr` | the QR code of the short invite link `linkBase + "#k/" + code` (E58, additive), in the shape of account setup's [`qr`](#accounts-and-login): one string per row, top row first, `1` dark, without the quiet zone (the client draws a 4-module margin). Present only when the game is `waiting`, the request carried the host's seat token (`you: "host"`, the `201` answer to create included, so a reload keeps it) and the game was created with a `linkBase`. Absent otherwise: never in a viewer's or the guest's answer, never in `GET /pvp/code/{code}`, and absent if the link does not fit a version 10 QR code (possible only for a `linkBase` with many non-ASCII characters) |

The result kinds of a PvpGame:

| `kind` | `by` | `winner` | `rule` |
|---|---|---|---|
| `goal`, `own-goal`, `stuck` | as for a Game, with seats | as for a Game, with seats | `R04` / `R07` |
| `resign` | the seat that resigned | the other seat | `null` |
| `timeout` | the seat that did not pass in time | the other seat | `null` |
| `invite-expired` | `null` | `null` | `null` |

#### Join, passes and resignation

- `join` takes the guest seat of a `waiting` game; the game turns `on` and the answer is the PvpGame seen by the guest, with the guest's `seatToken`. The host's next poll sees `on`, both nicknames and whose turn it is. A join on a game whose guest seat is taken, or that is over for another reason, is `409 game-taken`; on an expired invite `409 invite-expired`. None of these changes the game.
- `passes`: a missing token, or one that is neither seat's, is `403 not-your-seat`. Before the guest joined it is `409 not-started`. The other seat's valid token, while it is not that seat's turn, is `409 not-your-turn`. An illegal pass is `409 illegal-pass` with a `reason`, and a pass after the end `409 game-over`, as for a Game. A malformed body is `400`. A rejected pass changes nothing. The answer is the game seen by the seat that passed.
- `resign` with either seat's token ends the game while it is `on`, at any time, in the middle of a move too: the result is `resign`, `by` that seat. The errors are `403 not-your-seat`, `409 not-started` and `409 game-over`.
- `passes` with `"hold": true`, `passes/undo` and `confirm` ([held passes](#held-passes), #440) take the seat's token like `passes`; the waiting seat is `409 not-your-turn` and changes nothing. A pass the waiting seat sends never confirms the other seat's held passes.

#### Rematch

After a game that was played to an end (a goal, an own goal, a stuck ball, a resignation or a timeout; not an expired invite), either player can propose the next game, and the other accepts or declines (#395, spec addendum "Rematch", additive).

- `POST …/rematch` with a seat's token **proposes** when nothing is pending. When the other seat's proposal is pending it **accepts**: the rematch is agreed and the next game starts at once. Two proposals at about the same time are one agreement, and exactly one game starts: the server creates it under the finished game's own lock. Repeating the request (the seat's own pending proposal, or an agreed rematch) changes nothing and answers again.
- `POST …/rematch/cancel` with a seat's token **declines** the other seat's pending proposal, or **withdraws** the seat's own. With nothing pending it is `409 no-proposal`.
- A proposal **lapses** 10 minutes after it was made, as the time for a turn. The time limits are applied before every request, as for the game itself. After a decline, a withdrawal or a lapse either seat can propose again.
- Without a valid seat token both are `403 not-your-seat`; on a game that is `waiting` or `on` the rematch is `409 game-not-over`, on an expired invite `409 no-rematch`. A refused request changes nothing.
- **The next game** is a new PvpGame with a new id, already `on`: the same board, each person in the same role (host, guest) with the same nickname, and the seat that did not start the finished game starts it. Its first turn's 10 minutes start at the agreement. It has no join code and no invite link, and its guest seat is taken, so nobody else can join it (`POST …/join` is `409 game-taken`). It is a separate entry in the history, and a rematch can follow it in turn. The finished game and its result stay as they are; the finished game is kept from the 1000-game limit while its rematch starts.
- **Seat tokens.** Each seat gets its token of the next game only in the answer to its own `POST …/rematch`, as `rematch.seatToken`: the accepter in the answer to its acceptance, the proposer by repeating its `POST …/rematch` once it sees `state: "agreed"` by polling. No GET answer and no `cancel` answer carries it, of either game.
- **History marks** (E54). Each seat of the next game is marked by its own request: the proposer's by the proposal, the accepter's by the acceptance (browser id, account mark, and the admin mark of either request or of the finished game). One player's request never marks the other's seat.

The `rematch` object, as each seat sees it:

```json
{"state": "proposed", "by": "host", "until": "2026-12-24T10:35:00.123Z", "game": null}
```

| Field | Meaning |
|---|---|
| `state` | `proposed`, `agreed`, `declined`, `withdrawn` or `lapsed` |
| `by` | the role that proposed: `"host"` or `"guest"` (for `declined` the other role declined) |
| `until` | while `proposed`: when it lapses (server time); otherwise `null` |
| `game` | once `agreed`: the next game's id; otherwise `null` |
| `seatToken` | only in the answer to the seat's own `POST …/rematch` once `agreed`: that seat's token of the next game |

The rematch lives with the live game in memory only: it is never saved in the history, and after a restart the finished game answers `404` as before.

#### Time limits

Approved by the owner on 2026-12-24 (Q23):

- An invite nobody joins **expires 1 hour** after it was created: the game turns `expired`, with the result `invite-expired`.
- The player to move must pass within **10 minutes** of the moment the turn passed to them: the other side's last pass, or the join for the first move. A bounce (R03) keeps the turn but restarts the clock. A player past the limit **loses by timeout**: the result is `timeout`, `by` the idle seat, `winner` the other.
- With [held passes](#held-passes) (#440) the turn passes at the confirmation. A held bounce restarts the clock only when the move holds more passes than it ever held in this turn, so taking a pass back and making it again gives no extra time. A finished held move confirms itself at `confirmDeadline`: one minute after it was finished, or at `turnDeadline` if that comes first, so a finished move never loses on time. The sweep confirms it too when nobody asks.
- The server enforces both itself: before any request on a PvP game is answered, it ends the game if a limit has passed. The same check runs over every live PvP game before each admin request and in a sweep every 30 s, so a game ends at its deadline, or at most 30 s after it, even when both players have left. The deadline itself counts as passed: an invite created at 10:00:00.000 is `waiting` at 10:59:59.999 and `expired` at 11:00:00.000.

## Request headers

Two optional headers, both added for the admin view (spec `.ai/specs/2026-12-07-admin-view.md`, additive), and the seat token of a PvP game (E52, additive). A client that sends none works as before.

| Header | Sent with | Meaning |
|---|---|---|
| `X-Admin-Token: <token>` | the requests that start something (`POST /games`, `/series`, `/matches`, `/match-series`, `/pvp`), a PvP join, a PvP rematch request and every admin request | Equal to the server's admin token (compared in constant time), it marks the new entry as the admin's (`admin: true` in the history) and opens the admin endpoints. Any other value, or any value when the server has no token, is ignored on a start request (it succeeds unmarked) and answered `401` on an admin request. The token is never read from the query string. |
| `X-Browser-Id: <id>` | the start requests and a PvP join | A random id the browser keeps, exactly 32 lowercase hex characters; any other value is ignored. It is saved with the new entry only to count distinct browsers in the statistics. It never sets the admin mark and never opens an admin endpoint. |
| `X-Seat-Token: <token>` | PvP passes, resignations and rematch requests (required), a PvP GET (optional) | The seat token of a [PvpGame](#pvpgame), compared in constant time. It is never read from the query string, never logged and never saved. |

No IP address, user agent or other request data is stored. On a PvP game the admin mark is set when the create **or** the join carries the admin token; the host's browser id is kept as `browser` and the guest's as `guestBrowser`. A game started by `POST /series/{id}/next` (and a match by `POST /match-series/{id}/next`) takes the admin mark and the browser id of its series, whatever headers `next` carries.

## Accounts and login

Added by E53 (spec `.ai/specs/2026-12-24-login-authenticator-code.md`, additive). Accounts exist only when the server is started with `--data-dir DIR` and `--accounts-key-file FILE` (`README.md`). Otherwise every `/api/v1/account…` and `/api/v1/admin/accounts…` path answers `404 not-found`, and Config has `"accounts": false`. Play never needs an account. Since E54 a game or series start, and a PvP create or join, reads the session only to put the game in the player's [own history](#own-history), without being a visit, and answers exactly as without it; no match request and no other PvP request reads it.

An account is a username and the secret of an authenticator app (TOTP, RFC 6238: HMAC-SHA1, 6 digits, 30 s steps, one step of skew either way). There is no password and no email.

### Endpoints

| Method and path | Body | Success | Errors |
|---|---|---|---|
| `GET /api/v1/account` | — | `200` Account, or `{"account": null}` | — |
| `POST /api/v1/account/setup` | `{"username": "…", "resetCode": "…"}` (`resetCode` optional) | `200` Setup | `400` (`username`), `401 bad-code` (reset code), `409 username-taken`, `429 too-many-attempts` |
| `POST /api/v1/account/confirm` | `{"setupId": "…", "code": "123456", "storeGames": true}` (`storeGames` optional, #409) | `201` Account + session cookie | `400` (`code`), `401 bad-code`, `404`, `409 username-taken` |
| `POST /api/v1/account/login` | `{"username": "…", "code": "123456"}` | `200` Account + session cookie | `400` (`username`, `code`), `401 bad-code`, `429 too-many-attempts` |
| `POST /api/v1/account/logout` | — (empty or `{}`) | `200 {"account": null}` + clearing cookie | — |
| `POST /api/v1/account/store-games` | `{"on": true \| false}` | `200` Account | `400` (`content-type`, `on`), `401 unauthorized` |
| `POST /api/v1/account/games` | `{"kind": "game" \| "pvp", "id": "…"}` (#415), with `X-Browser-Id` (`game`) or `X-Seat-Token` (`pvp`) | `200 {"saved": {"kind": "game" \| "series" \| "pvp", "id": "…"}}` | `400` (`content-type`, body), `401 unauthorized`, `403 not-your-game`, `404`, `409 game-not-over`, `409 seat-taken`, `409 training-not-saved` |
| `GET /api/v1/account/history` | — (query: `offset`, `limit`) | `200` [EntryList](#entrylist) of the own entries | `400`, `401 unauthorized` |
| `GET /api/v1/account/history/{kind}/{id}` | — | `200` [EntryDetail](#entrydetail) | `401 unauthorized`, `404` |
| `GET /api/v1/admin/accounts` | — | `200 {"accounts": [AccountRow]}` | `401` |
| `POST /api/v1/admin/accounts/{username}/reset` | — | `200` Reset | `401`, `404` |
| `POST /api/v1/account/delete` | `{"code": "123456"}` (#408) | `200 {"account": null}` + clearing cookie | `400` (`content-type`, `code`), `401 unauthorized` (no valid session), `401 bad-code`, `429 too-many-attempts`, `500 server-error` (the disk refused; the account stays) |
| `POST /api/v1/admin/accounts/{username}/delete` | — (#408) | `200 {"username": "ala", "deleted": true}` | `401`, `404`, `409 account-unreadable`, `500 server-error` (the disk refused; the account stays) |
| `POST /api/v1/account/delete-request` | `{"username": "…"}` (#417, no login) | always `200 {"requested": true}` | `400` (`content-type`) only |
| `POST /api/v1/account/delete-notice-seen` | `{}` (#417) | `200` Account | `400` (`content-type`), `401 unauthorized` |
| `POST /api/v1/admin/accounts/{username}/reject-delete` | — (#417) | `200 {"username": "ala", "deleteRequest": null}` | `401`, `404` (no such account, or no waiting request) |

- Every account `POST` needs `Content-Type: application/json`. Without it the answer is `400 bad-request`, reason `content-type`.
- A username is trimmed and lowercased, then must be 3–20 characters of `a–z 0–9 _ - .` starting with a letter or a digit. Otherwise the answer is `400 bad-request`, reason `username`.
- A `code` is exactly 6 ASCII digits after trimming. Otherwise the answer is `400 bad-request`, reason `code`.

### The session cookie

- A successful `confirm` or `login` sets `ps_session=<token>; Max-Age=2592000; Path=/; HttpOnly; Secure; SameSite=Lax`. The token is 43 base64url characters. It is in no JSON answer, and the server keeps only its SHA-256.
- `GET /api/v1/account` is the **visit**. With a valid session it answers the Account, starts the session's 30 days again and sends the cookie again. A session with no visit for 30 days is ended.
- With no cookie, the answer is `{"account": null}`. With an unknown or ended session, it is `{"account": null}` and a clearing cookie (`Max-Age=0`).
- Logout ends this session only.
- An account keeps at most 20 sessions; a 21st login drops the one seen longest ago.
- `X-Admin-Token` and `X-Browser-Id` never log anyone in.

### Setup, codes and the lock

- `setup` keeps a pending setup in memory for 10 minutes (at most 1000; beyond that the oldest is dropped). Nothing is saved until `confirm` gets a correct code from the app.
- Five wrong codes drop a pending setup. Two setups may name the same free username: the first confirmed wins.
- A code is accepted once: only a time step after the account's last accepted one passes.
- Wrong codes are counted per username, whether it exists or not. After the 5th failure in a row the username is locked: after failure *n* (n ≥ 5), for min(24 h, 15 min · 2^(n−5)). While locked, `login` and a reset-code `setup` answer `429` with code `too-many-attempts` and `retryAfter` (whole seconds) in the error object, without checking the code. A correct code ends the count. The counts are in memory, at most 10 000 names. A locked name is never dropped to make room: while the table is full of locks, a name not in it answers `429` too. A correct reset code works even while the name is locked.
- An unknown username, a wrong or used code and an account waiting for its reset code all answer the same `401 bad-code`.

### Shapes

```json
{"account": {"username": "ala", "createdAt": "2026-12-24T10:15:00.123Z", "storeGames": true}}
```

`storeGames` (additive, E54) is the box "I want to store my games for future review", as `confirm` set it and the player changed it since (#409, [Own history](#own-history)).
`deleteRequestCancelled` (additive, #417, always present) is `true` when a use of the account cancelled someone's [deletion request](#a-request-to-delete-an-account) and the player has not been told yet; it stays `true` on every Account answer until `POST /api/v1/account/delete-notice-seen`.

**Setup** is the only answer that carries the secret:

```json
{"setupId": "9f3c1a7e5b2d4c609f3c1a7e5b2d4c60", "username": "ala",
 "secret": "JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP",
 "otpauth": "otpauth://totp/Paper%20soccer:ala?secret=JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP&issuer=Paper%20soccer&algorithm=SHA1&digits=6&period=30",
 "qr": ["1111111010…", "…"], "expiresAt": "2026-12-24T10:25:00.123Z"}
```

- `secret` is RFC 4648 base32 without padding, from 20 random bytes. A client shows it in groups of 4.
- `qr` is the QR code of `otpauth`: one string per row, top row first, `1` dark, without the quiet zone. The client draws a 4-module margin.

**AccountRow** (admin):

```json
{"username": "ala", "state": "active", "createdAt": "…", "lastSeenAt": "…", "sessions": 2,
 "storeGames": true, "historyGames": 14, "historyOpens": 5,
 "deleteRequest": {"requestedAt": "2026-12-24T10:16:00.123Z", "readyAt": "2027-01-23T10:16:00.123Z", "ready": false}}
```

`deleteRequest` (additive, #417, always present) is `null`, or the waiting [deletion request](#a-request-to-delete-an-account): when it was made, when its 30 days end, and `ready` once they have (the administrator decides).

`state` is `active`, or `reset` while the account waits for its reset code. `lastSeenAt` is the latest visit among its sessions, or `null`. Additive since E54: `storeGames` is the account's box, `historyGames` the number of its top-level own entries (single games, series and joined PvP games; a PvP game counts for each account that holds a seat in it), `historyOpens` how many times it opened one of them (`GET /account/history/{kind}/{id}` answering `200`); no time or entry id is kept with the count.

**Reset** (admin):

```json
{"username": "ala", "resetCode": "K7M2QXAB3D", "resetExpiresAt": "2026-12-31T10:15:00.123Z"}
```

- The reset ends every session of the account at once, drops its secret and lifts the username's lock.
- The reset code (10 characters from `ABCDEFGHJKMNPQRSTUVWXYZ23456789`) is shown only in this answer and works once, for 7 days. The server keeps only its SHA-256.
- The player sends it as `resetCode` with `setup`. Case, spaces and `-` are ignored. A `confirm` with a correct code then gives the account its new secret and logs in.
- A `setup` without the reset code for an account in state `reset` answers `409 username-taken`. A later reset replaces the code.

### Deleting an account

Added by #408 (additive). A logged-in player deletes their own account with a **fresh** code from the app; the administrator deletes any account with the admin token.

- `POST /api/v1/account/delete` needs `Content-Type: application/json`, a valid session (otherwise `401 unauthorized`) and `code`, checked as at login: a code already accepted once is refused, a wrong code answers `401 bad-code` and counts toward the username's lock, and while it is locked the answer is `429 too-many-attempts` without checking the code. The answer clears the cookie.
- `POST /api/v1/admin/accounts/{username}/delete` (the username as typed: trimmed and lowercased) needs only the admin token. An unknown username is `404`. An account whose file could not be read at start (logged and skipped, its username kept taken) answers `409 account-unreadable`: the server deletes nothing it could not read, and the file stays for the operator.
- **What goes.** The account and its encrypted key, every session (each ends at once, on every device), its lock count and its history-open count. The username is free at once: a new account with it starts with an empty own history.
- **What stays.** The saved entries, for the admin view's statistics, without the person: the entry's `account` / `guestAccount` mark is removed, and in each person-vs-person seat marked with the account (that is, played with the box ticked; a seat played unticked was never linked to the account and keeps its nickname as typed) the nickname becomes the text `(deleted account)` (not a valid nickname, so nobody can play under it; the web client shows it translated) and the seat's browser id is removed. The other player keeps the game in their own history, with their own nickname. A game or series in progress goes on and is saved without the mark; a later game of such a series, and the next game of a rematch, carry nothing of the person either. A rematch proposal of the deleted player loses its mark.
- **Order.** The marks are removed first (in memory and, through the history writer, on disk), then the account file, then the sessions in memory. A deletion stopped half-way (the server stopped between the two) is completed by deleting again; a later write of an entry never brings a mark back. A game whose seat was marked by a request read just before the deletion but recorded after it (a bot moving first, a join, a rematch) is saved without the mark too.
- **A failed deletion.** When the server cannot save one of the cleaned entries (a full or read-only disk) or cannot remove the account file, both paths answer `500` with code `server-error` and delete nothing more: the account file, the sessions and the cookie stay, so no saved entry is left marked with a deleted account. The entries already cleaned in memory stay cleaned; deleting again (with a new fresh code) writes what is left and completes it.
- **A reused username.** An entry counts in an account's own history (and in `historyGames`) only when its seat was marked at or after the account's `createdAt` (a pvp guest's seat at the join): a mark of an earlier account with the same username that a deletion could not clear never shows to the new one.
- The 3-year retention of saved entries is unchanged. Entry files the server could not read at start are not rewritten.
- With accounts off both paths answer `404`, like every `/account` and `/admin/accounts` path.

### A request to delete an account

Added by #417 (addendum to spec `.ai/specs/2026-12-24-login-authenticator-code.md`). A player who lost the phone with the app cannot log in, so cannot delete the account; the privacy page lets anyone ask for a named account to be deleted. A request deletes nothing by itself.

- **The request.** `POST /api/v1/account/delete-request` `{"username": "…"}` needs no login, and `Content-Type: application/json` (otherwise `400`, reason `content-type`, as every account `POST`). Past that **every** request answers the same `200 {"requested": true}`: a real account, an unknown or badly formed username, a body that is not JSON or has no `username`, an account that already has a request, a request over a limit. The answer comes no sooner than 50 ms after the request, so the time a write takes does not tell a real account from an unknown one.
- **What is saved.** Only a real account's request, as its time in the account file (`deleteRequestedAt`, see `BACKWARD_COMPATIBILITY.md`). It survives a restart.
- **Limits.** One waiting request per account; a new request for an account whose last one was cancelled or rejected is taken only 30 days after that. At most 3 requests per network address in 24 hours (counted whatever they name) and 50 saved requests a day for the whole site. Above a limit nothing more is saved and the answer stays the same. The counts live in memory and start again at a restart.
- **The network address.** The connection's own address, unless the connection comes from a trusted proxy: loopback by default (`127.0.0.0/8`, `::1`), plus any `--trusted-proxy ADDR`. Then it is the last address of the last `X-Forwarded-For` header, the one that proxy added; an address a client wrote further left is never believed. The server keeps it only in memory, as a salted SHA-256, for 24 hours; it is never written to disk or to a log.
- **Cancelled by any use.** A login, a visit with a valid session (`GET /api/v1/account`, written to disk at once, not on the hourly visit cadence) and a confirmed reset (`confirm` of a reset-code setup) cancel a waiting request, also after its 30 days, until the administrator decides. The Account answers then carry `deleteRequestCancelled: true` until the client sends `POST /api/v1/account/delete-notice-seen` (`{}`; a valid session, not a visit, no cookie sent). A session that ended (30 days without a visit) is not a use. The administrator's reset alone is not a use: the request waits until the player confirms the reset code.
- **The administrator decides.** AccountRow's `deleteRequest` shows a waiting request; after 30 days it is `ready`. Nothing is ever deleted automatically. The administrator deletes the account with the existing `POST /api/v1/admin/accounts/{username}/delete` (the request goes with the file) or rejects it with `POST /api/v1/admin/accounts/{username}/reject-delete`, which removes the request and leaves the account unchanged (`404` for an unknown username or when no request waits). Both need the admin token.
- With accounts off the three paths answer `404`, like every `/account` and `/admin/accounts` path.

### Own history

Added by E54 (spec `.ai/specs/2026-12-25-own-game-history.md`, additive). A logged-in player keeps their own games against a bot, and their person-vs-person games, for review.

- **The box.** `POST /api/v1/account/store-games` with `{"on": true}` ticks it, `{"on": false}` unticks it; the answer is the Account. It needs `Content-Type: application/json` (otherwise `400`, reason `content-type`) and a valid session (otherwise `401 unauthorized`). A body without a boolean `on` is `400 bad-request`, reason `on`. The box is saved with the account. A new account starts with the `storeGames` of its `confirm` (#409, additive): only a literal `true` ticks it; missing, `false` or any other value leaves it `false`, so an older client creates the account unticked as before. It is written in the same write as the account, so no answer can leave an account with another choice. A `confirm` of a reset setup ignores `storeGames`: the account keeps the box it had. The web client's create-account form sends the box ticked at first; storing one's own games is a feature of the account, not a consent (product brief D54).
- **What enters it.** A single game (`POST /games`) or a series and its first game (`POST /series`) enters the own history when it **starts** while the request carries the `ps_session` cookie of a valid session of an account with the box ticked: its history entry gets `account` = the username. Each later game of a series (`POST /series/{id}/next`) enters it only when its series did **and** the request carries a valid session of that same account, with its box still ticked: a series left open after logging out, or played on under another login, adds nothing more. Games started unticked or without a session never enter it, and nothing marks them later but the player's own [save after the fact](#saving-a-game-after-the-fact) of one finished game; unticking keeps what is in it. Matches and bot series never enter it.
- **PvP games.** Each seat is marked on its own, by its own request: the host at `POST /api/v1/pvp` (the entry's `account`), the guest at `POST /api/v1/pvp/{id}/join` (the entry's `guestAccount`), each when that request carries a valid session of an account with the box ticked. A logged-out or unticked seat leaves its mark empty without touching the other's; a seat token (`X-Seat-Token`) never marks anything, and no later request on the same game reads the session. The next game of a [rematch](#rematch) is marked the same way: the proposer's seat by the proposal's own session, the accepter's by the acceptance's (#395). A pvp entry is in an account's own history when its `account` or its `guestAccount` is that username, and only once the guest has joined: an invite nobody took, `invite-expired` included, never shows.
- **No visit.** The game start reads the session without being a visit: it never extends the 30 days, never sets or clears a cookie, and answers exactly as without the cookie. The three paths above read the session the same way: no cookie is ever sent, and the 30 days do not start again.
- **The list.** `GET /api/v1/account/history` is an [EntryList](#entrylist) of the session's own top-level entries (single games, series and joined PvP games), newest `startedAt` first, ties by id. Only `offset` (default 0) and `limit` (default 100, at most 500) are read, as on the admin list; any other parameter is ignored, a malformed `offset` or `limit` is `400`.
- **The detail.** `GET /api/v1/account/history/{kind}/{id}`, `kind` `game`, `series` or `pvp`, is the entry's [EntryDetail](#entrydetail). A series' `items` are only its games in the same account's history, oldest first. An answer `200` counts one open (`historyOpens` in AccountRow).
- **Only that player.** An entry is served only when its `account` is the session's username (for `pvp`, its `account` or its `guestAccount`, once the guest has joined). Without a valid session every path answers `401 unauthorized` (for `store-games`, after the `Content-Type` check, which answers `400` first); another account's entry, an unmarked entry, an unknown id, a pvp invite nobody joined and any `kind` but `game`, `series` or `pvp` all answer the same `404 not-found`. The admin token and the browser id grant nothing here, and a session cookie grants nothing on the admin paths.
- **Whose side (pvp).** An own pvp list item and EntryDetail carry `you`: `"first"` or `"second"`, the seat of the reading account (the host's seat when the same account holds both). Their `account` is the reading account's own username, and they never carry `guestAccount` or any other trace of the other player's account: the other player shows only by the nickname in `players`, `host` and `guest`, as the game showed it.

```json
{"kind": "pvp", "id": "…", "players": ["Ola", "Ala"], "account": "ala", "you": "second", …}
```

- With accounts off, these paths answer `404` like every `/account` path, and no entry is ever marked.

### Saving a game after the fact

Added by #415 (additive; addendum to the spec `.ai/specs/2026-12-25-own-game-history.md`). A player who has just played a game without a session (or with the box unticked) can put that one finished game into their own history: `POST /api/v1/account/games` with `{"kind": "game", "id": "…"}` (a game against the bot, single or of a series) or `{"kind": "pvp", "id": "…"}`.

- **The session.** It needs `Content-Type: application/json` (otherwise `400`, reason `content-type`) and a valid session (otherwise `401 unauthorized`). A body without `kind` `game` or `pvp` and a non-empty `id` is `400 bad-request`. Like the other own-history paths it is not a visit. The box does not matter: the player asked for this game, and the box itself does not change.
- **The proof of who played.** Knowing the game's address is not enough. A game against the bot needs the request's `X-Browser-Id` to be the one its start carried; a game started without one cannot be saved. A pvp game needs the `X-Seat-Token` of one of its seats, and saves only that seat (the host's `account` or the guest's `guestAccount`), never the other. Anything else answers `403 not-your-game`.
- **What can be saved.** Only a finished game the server still holds in memory (an unknown id, or one gone after a restart or past the in-memory limit, is `404`; a pvp invite nobody joined is `404` too). An unfinished game is `409 game-not-over`, a training game `409 training-not-saved`, a game or seat already marked with another account `409 seat-taken` (a mark of a deleted namesake counts as another account's). Bot matches and bot series cannot be saved.
- **A series.** Saving a game of a series marks the series and every finished game of it played by the same browser; the answer names the series (`{"saved": {"kind": "series", "id": "…"}}`). Its later games follow the rule of [Own history](#own-history): they enter it when started with a valid session of the same account with the box ticked.
- **Repeating it** for the same account changes nothing and answers `200` again.
- **The time of the mark.** The entry remembers when it was marked (`accountAt`, for a pvp guest `guestAccountAt`, in the saved file only; see [Saved history entries](../BACKWARD_COMPATIBILITY.md)): an entry saved this way is in the history of an account created after the game, and the deletion of that account forgets it as any other mark. These fields are never sent by any endpoint.

### New error codes

| Status | `code` | When |
|---|---|---|
| `400` | `bad-request`, `reason: "username"`, `"code"`, `"content-type"` or `"on"` (E54) | as above |
| `401` | `unauthorized` | an own-history path, or `account/delete`, without a valid session (E54, #408) |
| `401` | `bad-code` | a wrong, used or unknown code or reset code, or an unknown username at login |
| `409` | `username-taken` | the username has an account |
| `403` | `not-your-game` | `account/games` without this game's browser id or a seat token of it (#415) |
| `409` | `game-not-over` | `account/games` of a game still in play (#415) |
| `409` | `seat-taken` | `account/games` of a game or seat marked with another account (#415) |
| `409` | `training-not-saved` | `account/games` of a training game (#415) |
| `409` | `account-unreadable` | the admin deletion of an account whose file could not be read at start (#408) |
| `429` | `too-many-attempts` (with `retryAfter`) | the username is locked |
| `500` | `server-error` | a deletion the disk refused: an entry could not be saved or the account file removed; the account stays (#408) |

## Tournaments

E64–E66, spec `.ai/specs/2026-12-30-tournament.md`. A tournament joins several contestants, people with an account and bots, who all play each other once within a period (R23). The paths exist only with accounts on (`Config.accounts`); otherwise they answer `404 not-found` like any unknown path. Every `POST` needs `Content-Type: application/json` (`400 bad-request`, reason `content-type`), as the account `POST`s do, and a valid session cookie (`401 unauthorized` without one). The answers never carry a cookie and are not a visit (the session's 30 days do not start again).

There is no list of tournaments: a tournament is reached by its id (32 lowercase hex characters), which its invitation link carries (`#t/{id}`). Anyone with the id reads it; the names in it are the contestants' chosen names, never usernames.

### Endpoints

| Method and path | Body | Success | Errors |
|---|---|---|---|
| `GET /api/v1/tournaments` | — | `200` `{"tournaments": [TournamentSummary]}`: the session's own (created or signed up), newest first | `401` |
| `POST /api/v1/tournaments` | [NewTournament](#newtournament) | `201` [Tournament](#the-tournament-object), open for sign-up | `400`, `401`, `409` (`too-many-tournaments`) |
| `GET /api/v1/tournaments/{id}` | — | `200` [Tournament](#the-tournament-object) | `404` |
| `POST /api/v1/tournaments/{id}/join` | `{"name": "…"}` | `200` [Tournament](#the-tournament-object), the session signed up (once: a repeat changes nothing) | `400` (reason `nickname`), `401`, `404`, `409` (`sign-up-closed`, `tournament-full`) |
| `POST /api/v1/tournaments/{id}/start` | `{}` | `200` [Tournament](#the-tournament-object), running: sign-up closed, every pair has a match | `401`, `403` (`not-creator`), `404`, `409` (`sign-up-closed`, `too-few-contestants`) |
| `POST /api/v1/tournaments/{id}/matches/{no}/play` | `{}` | `200` `{"tournament": Tournament, "game": TournamentGame}` | `401`, `403` (`not-your-match`), `404`, `409` (`match-closed`) |

### NewTournament

```json
{"title": "Zespół grudzień", "size": "10x8", "bestOf": 1, "hours": 168, "bots": ["ab2", "search-access"], "play": true, "name": "Ala"}
```

| Field | Rule (400 `bad-request` with the `reason` in brackets) |
|---|---|
| `title` | optional, at most 40 characters by the nickname rule (P6) without its length; empty or absent is no title (`title`) |
| `size` | optional, as in [NewGame](#newgame) (`size`) |
| `bestOf` | optional, `1` (default), `3` or `5` (R14) (`bestOf`) |
| `hours` | required, the period from the start, 1 to 720 (`hours`) |
| `bots` | optional, 0 to 8 public level ids (`Config.levels`), repeats allowed (`bots`) |
| `play` | optional boolean, default `false`: whether the creator is a contestant (`play`) |
| `name` | with `play`, the creator's name, a nickname by P6 (`nickname`) |

With `play` and the bots, at most 16 contestants in all (`bots`). An account has at most 5 tournaments it created that have not ended: `409 too-many-tournaments`.

### The Tournament object

```json
{
  "id": "7c0e9d3a5b2d4c609f3c1a7e5b2d4c60", "title": "Zespół grudzień",
  "state": "running", "now": "2026-12-30T12:00:00.000Z",
  "createdAt": "2026-12-30T10:00:00.000Z", "startedAt": "2026-12-30T11:00:00.000Z",
  "endsAt": "2027-01-06T11:00:00.000Z", "endedAt": null,
  "hours": 168, "size": {"id": "10x8", "length": 10, "width": 8}, "bestOf": 1,
  "contestants": [
    {"no": 0, "kind": "person", "name": "Ala", "level": null, "deleted": false},
    {"no": 1, "kind": "person", "name": null, "level": null, "deleted": true},
    {"no": 2, "kind": "bot", "name": null, "level": "ab2", "deleted": false}
  ],
  "table": [{"no": 2, "place": 1, "points": 1, "played": 1, "left": 1}, {"no": 0, "place": 2, "points": 0, "played": 1, "left": 1}, {"no": 1, "place": 2, "points": 0, "played": 0, "left": 2}],
  "matches": [
    {"no": 0, "a": 0, "b": 1, "wins": [], "score": [0, 0], "result": null, "live": {"kind": "pvp", "by": 0, "waiting": true}},
    {"no": 1, "a": 0, "b": 2, "wins": [2], "score": [0, 1], "result": {"winner": 2}, "live": null},
    {"no": 2, "a": 1, "b": 2, "wins": [], "score": [0, 0], "result": null, "live": null}
  ],
  "you": {"creator": true, "no": 0}
}
```

| Field | Meaning |
|---|---|
| `state` | `open` (sign-up), `running`, `ended`, or `cancelled` (its creator deleted their account before the start) |
| `now` | the server's time of the answer |
| `startedAt`, `endsAt` | `null` while open; `endsAt` is `startedAt` + `hours` |
| `endedAt` | when the server ended it: the end time when every match was decided by then, later when a game on at the end finished later or the server was off; for `cancelled`, when it was cancelled; `null` before |
| `contestants` | in sign-up order, `no` from 0: the creator first when they play, then the people, then the bots. `name` is the chosen name (`null` for a bot and a deleted account); `level` a bot's level id; `deleted` marks a deleted account (T13) |
| `table` | `[]` while open; then every contestant, by `place` then `no`. A won match gives 1 point (R25); `played` counts the matches with a result, `left` the others; equal points share a place |
| `matches` | `[]` while open; one per pair (R23). `wins` the winner `no` of each finished game, in order; `score` the games won by `a` and by `b`; `result` `null` until decided, then `{"winner": no}` or `{"winner": null}` (zero for both, R24). `live` the game on: `kind` `game` (a person against a bot), `pvp` or `match` (bot against bot), `by` the person who opened it (`null` for `match`), `waiting` whether a `pvp` game waits for the opponent |
| `you` | `null` without a session or for an account that is neither the creator nor a contestant; otherwise `creator` and the contestant `no` (or `null`) |

A **TournamentSummary** is `{"id", "title", "state", "createdAt", "startedAt", "endsAt", "endedAt", "contestants": n, "you": {…}, "place": n|null, "points": n|null, "waiting": [name]}`, `place` and `points` the account's own row once running (`null` while open or when it does not play). `waiting` (#442, additive, always present) lists the contestant names of the opponents who opened a match with the session's own contestant and wait for it to join, in match order: only while running, never a username or a game id (T14), and `[]` otherwise. An opened match waits up to an hour even if its opener has left.

### Playing a match

`POST …/matches/{no}/play` is sent by one of the match's two people (`403 not-your-match` otherwise), while the tournament is running, before `endsAt`, and while the match has no result (`409 match-closed`). It answers the game to play, a **TournamentGame**:

- against a bot: `{"kind": "game", "id": "…"}` — an ordinary [Game](#game), played on `/games/{id}`; the bot's level and the tournament's size; in a series, the starting side alternates from the drawn first (R15). A game already on is answered again (from any device). The person has 10 minutes per turn ([time limits](#time-limits)); a game left longer is lost. No takeback. Its Game answers carry `now`, `turnDeadline` and `confirmDeadline` (#441), and every request on it first applies the limits: a finished held move confirms itself (the bot answers), and a turn past its end is lost. The server also applies them every 5 s.
- against a person: `{"kind": "pvp", "id": "…", "seatToken": "…"}` — a [PvpGame](#pvpgame) on `/pvp/{id}` with the given seat's token. The first of the two to play opens it and waits, as a host (up to an hour); the other's `play` joins it as the guest. Repeating `play` answers the same game and seat. The nicknames are the contestants' names. There is no join code: `/pvp/{id}/join` answers `403 not-your-seat` and `/pvp/{id}/rematch` `409 no-rematch`. An invite that expired leaves the match without a game, to be opened again.

A finished game enters the table at the next read of the tournament (a `GET` or any `POST` on it), and at least every 30 seconds. In a series, `play` after a finished game starts the next one. The PvpGame object of a tournament game carries `"tournament": {"id": "…", "match": no}` (additive; absent otherwise).

Bot-against-bot matches are played by the server itself, one game at a time, from the start; each game opens with the series' seeded random passes (R16).

When `endsAt` passes, no game starts; a game already on finishes and counts. Then every match without a result is decided: the contestant ahead in games wins it, level is zero for both (R24, T10), and the state becomes `ended`. Deleting an account decides that contestant's matches the same way (T13).

### New error codes

| Status | `code` | When |
|---|---|---|
| `400` | `bad-request`, `reason: "title"`, `"size"`, `"bestOf"`, `"hours"`, `"bots"`, `"play"` or `"nickname"` | a NewTournament or join body outside the rules |
| `403` | `not-creator` | `start` by anyone but the creator |
| `403` | `not-your-match` | `play` by anyone but the match's people |
| `409` | `too-many-tournaments` | the account has 5 tournaments it created that have not ended |
| `409` | `sign-up-closed` | `join` or `start` on a tournament that is not open |
| `409` | `tournament-full` | `join` on a tournament with 16 contestants |
| `409` | `too-few-contestants` | `start` with fewer than 2 contestants |
| `409` | `match-closed` | `play` on a match with a result, or a tournament not running or past `endsAt` |

### Saved data

`DATA_DIR/tournaments/{id}.json` holds one tournament (format 1); it is kept three years after the tournament ended (D36). History entries of tournament games (`game`, `pvp`, `match`) carry `"tournament": {"id", "match"}`, written only for them; the [EntryList](#entrylist) item has `tournament`: that object or `null` (additive).

## Admin view

With `--admin-token-file FILE` (`README.md`) the server reads one token (at least 16 characters, surrounding whitespace trimmed). The admin endpoints answer only a request whose `X-Admin-Token` header is that token: otherwise `401` with code `unauthorized`, and no data. Without the flag every `/api/v1/admin/…` path answers `404 not-found`, like any unknown path. All admin endpoints are `GET`, except the account reset and the account deletion (`POST`, see [Accounts and login](#accounts-and-login)), and every response carries `Cache-Control: no-store`, as every API response does.

The admin view reads the **history**: every game, series, match, bot series and PvP game this server recorded (with `--data-dir`, also those saved by earlier runs). The history never makes an entry playable: an entry of an earlier run answers `404` on the player endpoints.

Times are UTC, ISO 8601 with milliseconds and `Z`, e.g. `"2026-12-07T10:15:00.123Z"`. `startedAt` is the time of the request that created the entry; `lastMoveAt` the time the latest pass was recorded, or `null`. Last activity is `lastMoveAt`, or `startedAt` without it; for a series, the latest among its games.

### Session

`GET /api/v1/admin/session` answers `{"admin": true, "dataDir": true}`; `dataDir` says whether the history is saved to disk (`--data-dir`).

### EntryList

`GET /api/v1/admin/entries`, query parameters all optional: `kind` (`game` | `series` | `match` | `match-series` | `pvp`; `pvp` since E52), `state` (`on` | `over` | `abandoned`), `hideAdmin` (`1` leaves out the admin's entries, `0` keeps them), `offset` (default 0), `limit` (default 100, at most 500: a larger one is cut to 500). Any other value is `400 bad-request`.

The list holds top-level entries only: single games, series, single matches, bot series and PvP games (a game of a series is in its series). Newest `startedAt` first, ties by id.

```json
{
  "total": 214,
  "entries": [
    {"kind": "game", "id": "3f9c1a7e5b2d4c60", "startedAt": "2026-12-07T10:15:00.123Z", "lastMoveAt": "2026-12-07T10:21:40.002Z",
     "size": "10x8", "level": "ab2", "bots": null, "starter": "human", "state": "over",
     "result": {"kind": "goal", "by": "human", "winner": "human", "rule": "R04"}, "winner": "human",
     "moves": 23, "bestOf": null, "score": null, "games": 1, "admin": false, "players": null, "account": "ala"},
    {"kind": "pvp", "id": "9f3c1a7e5b2d4c609f3c1a7e5b2d4c60", "startedAt": "2026-12-24T10:14:00.000Z", "lastMoveAt": "2026-12-24T10:20:31.500Z",
     "size": "10x8", "level": null, "bots": null, "starter": "Ola", "state": "over",
     "result": {"kind": "goal", "by": "first", "winner": "first", "rule": "R04"}, "winner": "Ola",
     "moves": 17, "bestOf": null, "score": null, "games": 1, "admin": false, "players": ["Ola", "Ala"], "account": null, "guestAccount": null}
  ]
}
```

| Field | Meaning |
|---|---|
| `total` | entries matching the filters, before `offset` and `limit` |
| `kind`, `id` | the entry's kind and id |
| `startedAt`, `lastMoveAt` | as above; for a series `lastMoveAt` is the latest among its games |
| `size` | size id |
| `level` | the bot's id for `game` and `series`; `null` for the bot kinds and `pvp` |
| `bots` | `[first, second]` for a `match`, the series' `bots` for a `match-series`; `null` otherwise |
| `players` | `pvp` only: `[first, second]` as nicknames, or `[host, null]` while no guest joined. `null` on every other kind (additive, E52) |
| `starter` | who started (game 0 for a series): `"human"` or `"bot"` for `game` and `series`; the catalogue id in the first seat for `match` and `match-series`; the first seat's nickname for `pvp` (`null` while no guest joined) |
| `state` | `over`: a result, or a decided series. `on`: not over, recorded by this server process, last activity under 60 minutes ago. `abandoned`: not over otherwise (an entry of an earlier run is never `on`). A `pvp` entry of this process is `on` until it has a result, whatever its last activity: its [time limits](#time-limits) end it |
| `result` | the [Result](#result) of a `game`, of a `match` (seats as in [Match](#match)) or of a `pvp` game ([PvpGame](#pvpgame) result kinds, an expired invite included); `null` otherwise |
| `winner` | `game` and `series`: `"human"`, `"bot"` or `null`; `match` and `match-series`: the winning catalogue id or `null`; `pvp`: the winner's nickname or `null` |
| `moves` | complete moves played (the last pass's `move` + 1, 0 without passes); for a series the sum over its games |
| `bestOf`, `score` | a series: `bestOf` and `{"human": n, "bot": n}`; a bot series: `bestOf` and `[n, n]` (indexes into `bots`); `null` for single entries |
| `games` | the number of games (1 for a single entry) |
| `admin` | the admin mark |
| `account` | the username whose [own history](#own-history) the entry is in, set only when the player had the box ticked at its start (for `pvp`, the host at the create); `null` otherwise (additive, E54). In the own history it is the reading account's username |
| `guestAccount` | `pvp` only, admin view only: the guest's username when the guest had the box ticked at the join; `null` otherwise. Absent on every other kind and in the own history (additive, E54) |
| `you` | `pvp` only, own history only: the reading account's seat, `"first"` or `"second"` (additive, E54) |

The browser id is never shown.

### EntryDetail

`GET /api/v1/admin/entries/{kind}/{id}`: the list item's fields, with `size` as the full size object (`{"id", "length", "width"}`), plus:

- `game`: `human` (`"first"` or `"second"`), `passes` (the [Game](#game) pass shape) and `series` (`{"id", "index"}` or `null`).
- `match`: `first`, `second`, `seed`, `opening`, `passes` (the [Match](#match) pass shape) and `series`.
- `series` and `match-series`: `items`, every game (or match) of the series as its own EntryDetail, oldest first. A game whose saved file is missing is left out.
- `pvp`: `host` and `guest` (nicknames; `guest` is `null` without a guest), `hostSeat` (`"first"`, `"second"` or `null`) and `passes` (the [PvpGame](#pvpgame) pass shape, by seat). Neither browser id is shown.

An entry that is still on is returned as it is at the moment of the request: read-only, nothing changes. An unknown kind or id is `404`.

### Stats

`GET /api/v1/admin/stats`, with the optional `hideAdmin=1` that leaves out every entry marked as the admin's. Over every entry in the history:

```json
{
  "generatedAt": "2026-12-07T12:00:00.000Z",
  "abandonAfterMinutes": 60,
  "totals": {"games": 180, "series": 12, "matches": 30, "matchSeries": 2, "pvp": 9},
  "byKind": {"single": 150, "inSeries": 30, "match": 30, "pvp": 9},
  "byLevel": [{"level": "ab2", "games": 90}, {"level": "search-access", "games": 40}],
  "endings": {"humanWon": 42, "botWon": 78, "resign": 20, "unfinished": 2, "abandoned": 38},
  "pvpEndings": {"won": 4, "resign": 1, "timeout": 1, "inviteExpired": 2, "unfinished": 1, "abandoned": 0},
  "stuck": {"human": 8, "bot": 2},
  "averageMoves": {"game": 21.4, "match": 48.0, "pvp": 25.5},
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
- `averageMoves`: the mean complete moves over finished games against a bot (`game`), finished matches (`match`) and finished PvP games other than expired invites (`pvp`); `null` when there is none.
- `totals.pvp` and `byKind.pvp` count PvP games (E52, additive).
- `pvpEndings` (E52, additive), over PvP games: `won` the finished games ended by `goal`, `own-goal` or `stuck`; `resign`; `timeout`; `inviteExpired`; `unfinished` the games in state `on`; `abandoned` those in state `abandoned`. They add up to `totals.pvp`. The figures for games against a bot (`totals.games`, `endings`, `stuck`, `byLevel`, `averageMoves.game`) never count a PvP game.
- `perHour`: games, matches and PvP games started in each of the last 48 whole UTC hours up to and including the current one, oldest first, zeros included. `perDay`: the same starts on every UTC day from the first start in the history to today, oldest first, zeros included.
- `browsers`: distinct browser ids among the counted entries, the guest's browser of a PvP game included. Entries without one count everywhere else, not here. It counts browsers, not people.

## Creator mode

The server flag `--creator` (off by default, `README.md`) turns on creator mode: the `catalogue` field of [Config](#config), catalogue ids in [NewGame](#newgame) and [NewSeries](#newseries), and the [Match](#match) and [MatchSeries](#matchseries) endpoints. With it off the API is the one above without those, exactly as before.

Think time in creator mode: a catalogue id that is a public level keeps its bound (see [Limits](#limits)). Every other id plays by its counts (node budgets, depth, iterations), as in `bot-tune`, under a hard wall of **60 s per move**. Past the wall the server plays the move of a shallower search and logs it: depth 2 for an alpha-beta bot (same evaluation and guard), the first iteration for a search bot, 500 iterations for an MCTS bot. In creator mode the server also lets a request run up to 90 s before it drops the connection.

## Limits

- Games live in server memory only (a [training game](#training-games) is never saved even with `--data-dir`). They are lost on restart, and the oldest are dropped beyond 1000 live games. Matches live the same way, with their own limit of 1000, and so do series of each kind (D21). This holds with `--data-dir` too: a saved game is history for the admin view, never playable again (D37).
- PvP games live the same way: at most 1000 live PvP games, the oldest dropped, in memory only. After a restart a PvP game is history only, and `/pvp/{id}` answers `404`. An invite expires after 1 hour and a turn after 10 minutes ([Time limits](#time-limits)).
- The history the admin view reads: without `--data-dir` it lives in memory, at most 1000 entries of each kind, the oldest dropped, and is lost on restart. With `--data-dir DIR` every entry is saved as one JSON file under `DIR/entries/` and kept until its last activity is three calendar years old; expired entries are deleted at start and every 6 hours.
- `ab2` and `ab4` are bounded by fixed node and iteration counts. `ab-retreat4` first finds its depth-2 move, then searches depth 4 for what is left of 2 s. When depth 4 runs out of time, it plays the depth-2 move. A `"search"` level thinks for up to `timeMs` per move (Q03, answered for these levels), plus the time to generate its moves; in a huge late-game position the first search iteration always completes, so a reply can come late.
- While the bot thinks in one game or match, requests for other games and matches are answered at once. A second request on the same game or match waits for the first, except a [takeback](#takeback), which answers `409 busy` at once. A PvP game has its own lock the same way. A series is locked the same way: while `next` (or the creation) waits for the bot to open the new game, other requests on the same series wait too.
