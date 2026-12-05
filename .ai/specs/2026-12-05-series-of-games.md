# Series of games: best of 3 or 5 against a bot, and between two bots in creator mode

Extends: `docs/api.md` (two new resources, additive fields on Game and Match, Result), `docs/engine.md` (the random opening), `web/`
Design authority: `.ai/specs/product-brief.md` (Key flows › Series of games; D17–D22, R13–R16; Definition of Ready addendum — series of games, 2026-12-05)
Epic: E05 (#8) — stories E05-S01 (#158), E05-S02 (#159), E05-S03 (#160)
Status: written autonomously by `om-auto-write-spec` (2026-12-05); the resolved assumptions below await the owner's override.

## 📝 TLDR

A **series** is best of 3 (first to 2 wins) or best of 5 (first to 3) between the same two opponents on one board size (R14, R15). Every game counts +1 for its winner, however it ends, resignation included (R13, D20).

- **Against a bot** (every player; in `--creator` also any catalogue bot): a new server resource **Series**. It owns ordinary Games, so playing a game of a series uses the existing game endpoints unchanged. The series draws the first game's starting side at random and alternates it, keeps the score, and refuses a game after the series is decided.
- **Between two bots** (`--creator` only): a new server resource **MatchSeries** that owns ordinary Matches. Each of its matches opens with **4 seeded random passes** (R16, Q11), drawn from the series seed and the game index, distinct between the games of one series, never ending closer to the mover's own goal than one row behind the centre, and scoring whenever they can.
- Single games, single matches and move replay stay exactly as they are. Everything is additive on the wire; a series lives in server memory only (D21).

## 📝 Problem Statement

- Every game stands alone: the result screen offers a new game and nothing keeps a score across games (`docs/api.md` NewGame, Game; Result says "No score is reported … (N01)").
- In creator mode two bots meet only in single matches, and two search bots (`strong`, `search-access`, the learned bots) play the **same** game whenever the same side starts: a match plays no random opening and the search bots ignore the seed (`src/PaperSoccer/Bot.hs` `chooseMove`). A series of them would repeat two games.

## 📝 Decisions

| # | Question | Decision | Source |
|---|---|---|---|
| S1 | Server resource or chaining in `web/` for a series against a bot? | **A server resource (Series).** The acceptance asks the API to refuse a game after a decided series (R14), the score must survive a page reload while the server runs (D21), and the bot series needs one anyway for its seed. Chaining in `web/` would put the series rule in the browser, against ADR 0001 §6 (the server owns the rules). | spec, autonomous default A1 |
| S2 | How does a game of a series relate to Game? | A series **owns ordinary Games** in the game store. A game of a series is played, resigned and replayed through the existing `/games/{id}` endpoints; its JSON gains one additive field, `series`. | spec |
| S3 | Q11a — how many random opening passes in a bot series? | **4 passes**, as `bot-tune` already opens its games (`PaperSoccer.Ladder`). | autonomous default A2 |
| S4 | Q11b — how close to the mover's own goal is "too close"? | A random pass may **not end on a row nearer the mover's own goal line than `length/2 − 1` rows** (one row behind the centre: row 6 for the first seat on 10×8, row 5 on 8×8; mirrored for the second seat), and never into the own goal. | autonomous default A3 |
| S5 | How are the openings of one series kept different? | An opening drawn equal to an earlier game's opening in the same series is redrawn with the next attempt index, deterministically. | autonomous default A4 |
| S6 | Who starts game 1? | Against a bot: the server's random generator. Between bots: bit 0 of a mix of the series seed decides which bot sits in the first seat. Then the first seat alternates (R15). | R15, autonomous default A5 |
| S7 | Are opening passes visible? | Yes: each opening pass carries `"opening": true` in the Match JSON; the match screen and replay draw them dashed and the move list labels them "losowe otwarcie". | D14, D22 |

## 📝 Requirements

### Scoring and the series rule (all series)

- **SR1** A finished game has one winner (R13): a goal → the scorer; an own goal → the other side; stuck → the other side; a resignation → the other side (D20). Each game won adds 1 to that side's series score. The score shown is games won by each side; the −1 of R13 is implied (a decided series has no draws, so games won is the whole result).
- **SR2** `bestOf` is `3` or `5`; the target is 2 or 3 wins. The series is decided as soon as one side reaches the target (R14); no further game starts.
- **SR3** Game `i` (from 0): the starting side of game 0 is drawn as in S6; game `i+1` is started by the side that did not start game `i` (R15). The board size and the opponents are fixed for the series (R15).
- **SR4** A series and its games live in server memory only (D21), with a limit of 1000 series of each kind (the oldest dropped), as for games and matches. A series whose game was dropped from the game store, or that was itself dropped, answers `404`; the client then returns to the start screen (no crash, no stale screen).

### Series against a bot (E05-S01)

- **H1** `POST /api/v1/series`, body [NewSeries](#newseries): `{"bestOf": 3, "size": "10x8", "level": "ab2"}`. `bestOf` is required (3 or 5); `size` and `level` fall back to Config's defaults and follow NewGame's rules (in creator mode `level` may be any catalogue id). Anything else → `400 bad-request`. Answers `201` with a Series whose `game` is the first game, already started (with `botMove` filled when the bot starts).
- **H2** `GET /api/v1/series/{id}` → `200` Series (current game with `botMove: []`); unknown → `404`.
- **H3** `POST /api/v1/series/{id}/next` → `200` Series with the next game started. While the current game is still on → `409 game-not-over`. Once the series is decided → `409 series-over`.
- **H4** The Game of a series carries `"series": {"id": "…", "index": 1}`; a single game has no `series` field and is otherwise unchanged.

### Series between two bots (E05-S02, creator mode)

- **B1** `POST /api/v1/match-series`, body [NewMatchSeries](#newmatchseries): `{"bestOf": 3, "size": "8x8", "bots": ["strong", "search-access"], "seed": 42}`. `bots` is two catalogue ids (the same id twice is allowed); `size` defaults to `10x8`; `seed` as in NewMatch (default: the series id read as hex, below 2^53). Answers `201` MatchSeries with `match` = the first match, its random opening already played.
- **B2** `GET /api/v1/match-series/{id}` and `POST /api/v1/match-series/{id}/next`, with the same `404` / `409 game-not-over` / `409 series-over` rules as H2–H3. The bots' moves are still played one complete move per `POST /matches/{id}/next`, so step and play/pause work as today.
- **B3** Game `i`'s match seed is `(seed + i) mod 2^53`; its move `n` is thought with `matchSeed * 1000 + n`, as for a single match. The same series seed replays every game and the series result.
- **B4** Without `--creator` the three match-series paths answer `404` like any unknown path, and Config gains no field.
- **B5** A Match of a series carries `"series": {"id": "…", "index": 0}` and `"opening": 4`; a single match has neither field and plays no opening.

### The random opening (E05-S03, R16)

- **O1** Each match of a bot series starts with K = 4 passes played by the rules (R02, R03, R12) for the side to move, so bounces and turn changes happen as in play; the opening stops early if the game ends. The passes are recorded as ordinary passes of that match with `"opening": true`, in the moves they belong to.
- **O2** The pass is drawn from a deterministic generator (SplitMix) seeded from `(series seed, game index, attempt)`. Among the legal passes: if one reaches the opponent's goal, it is played (it scores, ending the game); otherwise the candidates are the passes that do not end in the own goal and do not end nearer the mover's own goal line than S4 allows, and one is drawn uniformly. If no candidate exists, any legal pass that is not an own goal is drawn; if none exists either, any legal pass.
- **O3** If game `i`'s opening (its direction list) equals the opening of an earlier game of the same series, it is redrawn with `attempt + 1`, up to 16 attempts.
- **O4** The opening is pure Haskell on the readable engine (no IO), in a new module `PaperSoccer.Series`; neither engine changes and the bots' move choice does not change (R10, D22).

### Wire format (additive, `docs/api.md`)

#### NewSeries

```json
{"bestOf": 3, "size": "10x8", "level": "ab2"}
```

#### Series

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
  "game": { "…": "the current Game" }
}
```

`games` is oldest first; `winner` is `"human"`, `"bot"` or `null` (per game: still on; per series: not decided). `game` is the full Game of the last entry of `games`.

#### NewMatchSeries

```json
{"bestOf": 5, "size": "8x8", "bots": ["strong", "search-access"], "seed": 42}
```

#### MatchSeries

```json
{
  "id": "1f0c9a7e5b2d4c63",
  "bestOf": 5,
  "size": {"id": "8x8", "length": 8, "width": 8},
  "bots": ["strong", "search-access"],
  "seed": 42,
  "score": [1, 1],
  "games": [
    {"id": "…", "first": 1, "winner": 1},
    {"id": "…", "first": 0, "winner": 0},
    {"id": "…", "first": 1, "winner": null}
  ],
  "winner": null,
  "match": { "…": "the current Match" }
}
```

`score`, `games[].first`, `games[].winner` and `winner` are indexes into `bots` (0 or 1), so the same id may play both sides. `first` is the bot in the first seat of that match.

#### Errors (new codes)

| Status | `code` | When |
|---|---|---|
| `409` | `game-not-over` | `next` on a series whose current game or match is still on |
| `409` | `series-over` | `next` on a decided series |

#### Result

The sentence "No score is reported. Tournament scoring (R08) is out of scope (N01)." becomes: "A single game reports no score. In a series every game counts one win for its `winner` (R13, D20), and the series reports the score (see Series)."

### Client (`web/`)

- **C1** Start screen: a choice "Rozgrywka" with three options — "jedna gra" (default, today's flow), "do 2 wygranych (z 3)", "do 3 wygranych (z 5)". With a series chosen, the "who starts" choice is hidden (the series draws it) and "Zacznij grę" posts NewSeries.
- **C2** Game screen in a series: a series bar above the board — "Seria do 2 wygranych · gra 2 · Ty 1 : 0 bot".
- **C3** Result screen in a series: the result card shows the series score after the game; if the series goes on, the primary button is "Następna gra" (`POST /series/{id}/next`) and the secondary "Nowa gra" returns to the start screen; if it is decided, the card shows "Serię wygrywasz 2 : 1" or "Serię wygrywa bot 2 : 1" and offers only "Nowa gra". Move replay works on each game's result screen as today (D14).
- **C4** Creator "Bot kontra bot": the same "Rozgrywka" choice; with a series it posts NewMatchSeries (the seed field, when filled, is the series seed). The match screen shows the series bar ("Seria do 3 wygranych · gra 2 · strong 1 : 0 search-access") and, after each game, "Następny mecz" or the series winner. Play/pause, when on at the end of a game, does **not** start the next game by itself; the owner presses "Następny mecz". Opening passes are drawn dashed and listed as "losowe otwarcie" in the move list and in replay.
- **C5** A `404` on a series request returns to the start screen with the existing "lost" note (`strings.js`: "Serwer nie pamięta już tej partii …"), as a lost game does today.
- **C6** Phone layout: the series bar wraps under the board header; no new horizontal scroll at 360 px.
- **C7** `test/web/mock-server.mjs` gains the series resources so `node web/check.mjs` exercises them.

## 📝 Acceptance

- `test/ApiSpec.hs`, creator off: a best-of-3 series against `ab2` is created; its first game's `human` is `first` or `second`; game 2 starts with the other seat; `next` before a game ends → `409 game-not-over`; after 2 wins (driven by resignations, which count as losses) → series winner `bot`, `next` → `409 series-over`; `bestOf: 4` → `400`; a single game has no `series` field; the match-series paths → `404`; Config is unchanged.
- `test/ApiSpec.hs`, creator on: a best-of-3 match series between two cheap catalogue bots plays to its end with `matches/{id}/next` and `match-series/{id}/next`; the seat in the first game alternates; the same seed replays identical games and the same winner; a single match has no `opening` passes.
- A new `test/SeriesSpec.hs`: the series rule (SR1–SR3) as pure functions, including best-of-5 at 2:2 and a resignation counted as a loss; the opening (O1–O3) as properties over seeds and both board sizes: every opening pass is legal, none ends nearer the own goal than S4 unless no candidate exists, a reachable goal is always taken, the openings of a 5-game series are pairwise different, and the same seed gives the same opening.
- `RulesSpec`/`AgreementSpec` and `BotSpec` stay green unchanged (R10, D22).
- `node web/check.mjs` passes; a browser check through the configured provider records a best-of-3 series against `ab2` to its end and a creator match series with visible opening passes, on desktop and at 360 px.
- `docs/api.md`, `test/ApiSpec.hs`, `test/web/mock-server.mjs` and `web/` change together (`BACKWARD_COMPATIBILITY.md`).

## 📝 Risks

- **Memory.** A series keeps references to up to five games or matches; the same 1000-entry limits apply, and a dropped game makes its series answer `404` (D21 accepts the loss).
- **A long bot game.** A series between slow catalogue bots can take minutes per game; the 60 s wall per move in creator mode still applies.
- **The opening decides a game.** On 8×8 four passes cannot reach the opponent's goal from the centre (5 rows away), so in practice O2's "score" branch fires only late in odd positions; it is kept for R16 and covered by a test position.

## 📝 Resolved assumptions (autonomous defaults)

| # | Open question | Default taken | Why | Override by |
|---|---|---|---|---|
| A1 | Server resource or `web/` chaining (S1) | Server resources Series and MatchSeries | API-enforced R14 and D21; server owns rules (ADR 0001 §6) | owner comment on the spec PR |
| A2 | Q11 — number of random passes | 4 | same as `bot-tune`; ~60 distinct openings, ample for 5 games with A4 | owner |
| A3 | Q11 — "too close" to own goal | not nearer than one row behind the centre (at least `length/2 − 1` rows from the own goal line) | keeps the opening neutral while letting the ball move sideways and back a little | owner |
| A4 | Distinct openings | redraw on collision, up to 16 attempts | the acceptance asks that no two games of a series share their passes | owner |
| A5 | First seat in a bot series | from the series seed | the seed must replay the series (B3) | owner |
| A6 | Play/pause across games | stops at the end of each game | the owner sees each result and the score | owner |

## 📋 Implementation Plan

### Phase 1 — Pure series logic (`src/PaperSoccer/Series.hs`, `test/SeriesSpec.hs`)
1. Game winner (SR1), score, decided/target (SR2), seat alternation (SR3).
2. The random opening (O1–O4) on the readable engine, with the S4 bound and the redraw rule.

### Phase 2 — Server (`src/PaperSoccer/Api.hs`, `Server.hs`)
3. Series records, JSON and parsers; `series` field on Game; `opening` flag on SeatPass; Match fields `series`, `opening`.
4. Routes `/series`, `/series/{id}`, `/series/{id}/next`; creator-only `/match-series…`; stores with the 1000 limit.
5. `test/ApiSpec.hs` cases (Acceptance), `docs/api.md`, `docs/engine.md` (the opening), `README.md` if it lists endpoints.

### Phase 3 — Client (`web/`, `test/web/mock-server.mjs`)
6. Start-screen choice and Series flow (C1–C3, C5, C6).
7. Creator match series and opening-pass styling (C4).
8. Mock server and `node web/check.mjs`; browser evidence.
