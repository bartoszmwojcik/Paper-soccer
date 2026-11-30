# Creator mode: a bot catalogue by documented ids, and bot-against-bot matches

Extends: `docs/api.md` (Config, NewGame, a new Match resource), `docs/engine.md` ("Bot (R11)", "Measuring strength"), `web/`
Related: `.ai/specs/2026-11-29-phase-aware-and-safe-retreat-bots.md` (new candidate bots)
Status: requirements confirmed by the owner (2026-11-29). Implemented (E13–E16).

## 📝 TLDR

Players get a short ladder of **five** public levels: `ab2`, `ab4`, `ab-retreat4`, `strong`, `master`. The owner, as the game's creator, wants to play **every** bot the project has, and to **watch two bots play each other**. That includes `mcts`, the retreat variants and the trap-aware evaluation at depth 4 with the guard (`trap-g` in the analysis), which is counter-intuitive but strong.

Creator mode is a server switch, off by default. With it on, the config lists a fixed **bot catalogue** under the ids used in `docs/engine.md` and `bot-tune`. A new game may name any catalogue id, and a new Match resource plays two catalogue bots against each other one move per request.

## 📝 Problem Statement

- The server knows only `Bot.levels` today. Every other bot lives only in `Ladder.parseLevel`, used by `bot-tune` and the tests. The owner cannot play against them or watch them.
- Watching and playing the bots is how their style becomes clear. The analysis of 2026-11-29 found that retreat loses short games and wins long ones, and that the trap-aware bot wins by punishing early mistakes near the goal. Today only offline traces show this.
- The public list grew with each experiment (rank 4 was inserted for `ab-retreat4`). A player needs a few distinct steps, not every variant.
- Some analysis bots exist only as temporary `x:` ids in an uncommitted harness. A bot worth keeping needs a stable, documented id first.

## 📝 Decisions (owner, 2026-11-29)

| # | Question | Decision |
|---|---|---|
| Q1 | Which levels stay public? | **`ab2`, `ab4`, `ab-retreat4`, `strong`, `master`**. `mcts` leaves the public list and stays in the catalogue. |
| Q2 | Free ids typed in the app, or a fixed list? | **A fixed list only.** A new variant is added to the catalogue in code, with docs. |
| Q3 | Bot against bot in the browser? | **Yes, in this spec.** |
| Q4 | Delivery | This spec first, as a docs-only PR; then a backlog with `om-backlog`. |

## 📝 Requirements

### Catalogue and ids

- C1. A **catalogue** in `PaperSoccer.Bot`, separate from `levels`. It is an ordered list of entries `{id, group, description}`, where `group` is `public`, `classic` or `experiment`. Every public level is in it under its own id.
- C2. The ids are exactly those of `docs/engine.md`. They are resolved by `Ladder.parseLevel`, so the app and `bot-tune` share one parser. The list starts with:

  | group | ids |
  |---|---|
  | public | `ab2`, `ab4`, `ab-retreat4`, `strong`, `master` |
  | classic | `mcts` (3000 iterations, the former public level), `ab:3`, `ab:5`, `mcts:5000`, `mcts:10000`, `ab-retreat:2`, `ab-retreat:5`, `mcts-retreat:5000`, `search:20000`, `search-hand:20000`, `search-old:200000`, `master:200000` |
  | experiment | `ab-trap:4` (the trap-aware `Eval.fittedWeights` with the guard, `trap-g` in the analysis), `ab-guard:4` (the guard only, evaluation 0, `zero-g`), and, once accepted by the candidates spec, `ab-phase:4` and `ab-retreat-safe:4` |

- C3. `ab-trap:D` and `ab-guard:D` become real `Algorithm` constructors with tests (parsing, determinism, never conceding when a safe move exists). Each is documented in `docs/engine.md` with what it is and what it measured, before it enters the catalogue.
- C4. Only catalogue ids are accepted from the app. There is no free id field, and an id that `parseLevel` knows but the catalogue does not list is rejected (`400 bad-request`).
- C5. `docs/engine.md` gets one table of every catalogue id: algorithm, evaluation, guard, think-time bound and a one-line description. The app shows that description.

### Server switch

- S1. Creator mode is **off by default**. A server flag `--creator` turns it on. It is not a client setting: catalogue bots can take tens of seconds per move (`master:200000`, `ab-retreat:5` peaked at 36 s), so a public instance must not expose them. The new flag is a CLI surface; record it in `BACKWARD_COMPATIBILITY.md` once it lands.
- S2. With the switch off, the API behaves exactly as today except for the public list (P1). The new endpoints answer `404`.
- S3. With the switch on:
  - `GET /api/v1/config` carries an extra field `catalogue: [{id, group, description}]`. It is additive, so old clients ignore it.
  - `POST /api/v1/games` also accepts a catalogue id as `level`, and the game's `level` field returns that id.
  - The Match endpoints below are available.
- S4. Think time. A catalogue id that is a public level keeps its bound (`strong` 1 s, `master` 5 s, `ab-retreat4` 2 s with the depth-2 fallback). Every other id plays by its counts, as in `bot-tune`, under a hard wall of **60 s per move**. Past the wall, the server plays the move of the best finished shallower search (depth 2 for alpha-beta, the first iteration for a search level, the current tree for MCTS) and logs it.

### Bot against bot (Match)

A separate resource, so the human-game shapes (`human`, `turn: "human" | "bot"`) keep their meaning.

| Method and path | Body | Success | Errors |
|---|---|---|---|
| `POST /api/v1/matches` | `{"size": "10x8", "first": "<catalogue id>", "second": "<catalogue id>"}` | `201` Match | `400`, `404` (switch off) |
| `GET /api/v1/matches/{id}` | — | `200` Match | `404` |
| `POST /api/v1/matches/{id}/next` | — | `200` Match, after the side to move played one complete move | `404`, `409` (match over) |

- M1. Match shape: `{id, size, first, second, ball, passes, lastMove, turn, result}`.
  - `first` and `second` are the two catalogue ids.
  - `passes` uses the Game pass shape with `by: "first" | "second"`.
  - `lastMove` lists the passes of the move just played.
  - `turn` is `"first"`, `"second"` or `null` when the match is over.
  - `result` uses the Result kinds (`goal`, `own-goal`, `stuck`) with `by` and `winner` as seats.
- M2. One complete move per `next` request (plain request/response, as the rest of the API). The server thinks under the match's own lock, so other games keep answering (R11d).
- M3. The bots' seeds come from the match id, so the same match replays the same way. A `"seed"` field in the create body may set it, so a `bot-tune` game can be watched move for move.
- M4. Matches live in memory like games and are dropped on the same rules.

### Client

- U1. The start screen shows the five public levels by rank, as today.
- U2. When the config has `catalogue`, two **creator** sections appear below:
  - **"Gra z botem twórcy"**: the catalogue grouped (public, classic, experiment), each entry with its id and description.
  - **"Bot kontra bot"**: pick two catalogue ids and a size, then start.
- U3. In a creator game, the header and the facts show the **bot id** (`ab-trap:4`) instead of "Poziom N".
- U4. The match screen draws the board as a game does, with both ids and seats named. Controls:
  - **step**: one `next`;
  - **play/pause**: repeated `next` with a pause between moves, chosen from a few speeds;
  - **new match**: same bots, other seed.

  While a `next` request is out longer than 350 ms, the bot-thinking indicator shows, as in a game. The result is shown as at the end of a game.
- U5. No rule logic in the browser, no build step, vendored fonts only, and `node web/check.mjs` passes (ADR 0001).

### Public levels

- P1. `Bot.levels` becomes `ab2` (rank 1), `ab4` (2), `ab-retreat4` (3), `strong` (4), `master` (5). The ids do not change; the ranks of `ab-retreat4`, `strong` and `master` do. Pre-release this is allowed, and the PR body states it (`BACKWARD_COMPATIBILITY.md`).
- P2. The ordering series in `test/BotSpec.hs` covers the public list only: `ab2 < ab4`, `ab4 < ab-retreat4`, `ab-retreat4 < strong` (the existing "more than half" exception), `strong < master`. `ab4 < ab-retreat4` replaces the two pairs through `mcts`. Measured: `ab-retreat:4` beat `ab4` 15 of 20, and the same bot beat `ab4` 76 of 100 in the analysis.

## 📝 Acceptance

- `ApiSpec`, switch off:
  - config lists the five public levels and no `catalogue`;
  - a catalogue-only id is rejected with `400`;
  - the match endpoints answer `404`.
- `ApiSpec`, switch on:
  - `catalogue` is listed;
  - a game against a classic and an experiment id starts and answers;
  - an id outside the catalogue gives `400`;
  - a match runs to its end with `next`;
  - `next` on an ended match gives `409`;
  - the same seed replays the same passes.
- `BotSpec`: the new public ordering; the tests of `ab-trap:D` and `ab-guard:D`.
- A browser check through the configured provider, with screenshots: the creator sections, a game against `ab-trap:4`, and a bot-against-bot match played to its end with step and play/pause.
- `docs/api.md`, `docs/engine.md`, `README.md` (the `--creator` flag), `test/ApiSpec.hs` and `web/` change together (wire contract). The PR body states the additive fields and the new ranks.

## 📝 Risks

- **Load.** A creator id can take a minute per move. Mitigation: the switch is off by default, plus the 60 s wall and the per-game lock.
- **Catalogue drift.** An id renamed in code would break the docs and saved notes. Mitigation: one table in `docs/engine.md`, and a test that every catalogue id parses and is documented.
- **Rank change.** A client that stored a rank (none does: ids are stable and the client must not hard-code them) would show other names.

## 📋 Phasing

1. Stable ids, constructors, tests and docs for `ab-trap:D` and `ab-guard:D`; the catalogue list and its doc table.
2. The public list of five and the new ordering series.
3. The `--creator` switch, `catalogue` in the config, and catalogue ids in new games.
4. The Match resource and its tests.
5. The creator sections and the match screen in the client, with the browser check.
