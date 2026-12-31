# Person vs person: two people on their own devices play one game by invite link

Extends: `docs/api.md` (the PvpGame resource, new error codes, the `pvp` kind in the admin view, the rematch (#395); all additive), `BACKWARD_COMPATIBILITY.md` (the `pvp` kind of saved entry), `README.md`, `app/Main.hs`, `web/`
Design authority: `.ai/specs/product-brief.md` (Key flows › Person vs person, › Admin view; D39, D43, D44, D46, D47, R20, N12, N15, Q20, Q23; Definition of Ready addendum — person vs person, login and own history, 2026-12-22)
Epic: E52 (#305): E52-S01 (#308), E52-S02 (#309), E52-S03 (#310), E52-S04 (#311)
Status: written autonomously by `om-auto-fix-issue` (2026-12-24). The owner approved the Q23 values (P20–P23) on 2026-12-24: an invite expires after 1 hour, 10 minutes per turn, and a loss by timeout. The other resolved assumptions (section A) are defaults the owner can override.

## 📝 TLDR

- **Create and invite (S01).** On the start screen a player picks "a person" as the opponent, a board size and a nickname. `POST /api/v1/pvp` creates a game with an unguessable 128-bit id and gives the creator (the **host**) a secret **seat token**. The page shows the invite link `…/#join/<id>`, with Copy and Share buttons, and polls until someone joins.
- **Join and play (S02).** The second person (the **guest**) opens the link, gives a nickname and joins (`POST /pvp/{id}/join`), getting their own seat token. The server draws who moves first. Each pass and each resignation must carry the seat token of the side making it (`X-Seat-Token`). The side not on move polls `GET /pvp/{id}` every 2 s and draws the other side's new passes. The rules are exactly those of a game against a bot, in both engines. A link admits one guest only.
- **Idle players and unused invites (S03, Q23, approved by the owner on 2026-12-24).** An invite nobody joins expires after **1 hour**. A player who makes no pass for **10 minutes** on their turn **loses by timeout**. The server enforces both limits itself: on every request touching the game, before every admin request, and in a sweep every 30 s.
- **Admin view (S04).** A new saved kind, `pvp`, with both nicknames and no account link. It is listed, filtered, reviewed with replay and counted in its own statistics block. The saved `format` stays 1: existing files are read exactly as before, and an older server skips a `pvp` file as an unknown kind.

## 📝 Problem Statement

- Every game is a human against a bot, or two bots (`docs/api.md`, Endpoints). There is no game between two people.
- One person, not named, asked the owner for it (second-hand; interview 2026-12-22). The owner chose single games between two people, each on their own device, by an invite link, with a nickname each and no login (D39, D43, R20). Matchmaking with strangers is out (N12).
- No screen polls today: the bot's move comes back in the answer to the player's pass. ADR 0001 §5 allows polling and rules out SSE and WebSocket.

## 📝 Decisions

| # | Question | Decision | Source |
|---|---|---|---|
| P1 | A new resource, or a Game with a "person" level? | **A new resource, PvpGame, under `/api/v1/pvp`.** A Game's `human`, `turn: "human" \| "bot"` and `botMove` keep their meaning, as a Match did before (`docs/api.md`, Match). | BACKWARD_COMPATIBILITY.md (wire format: add only) |
| P2 | What lets a player act for a seat? | A **seat token**: 128 random bits as 32 lowercase hex characters, one per seat. Each token is given only in the answer to the request that took that seat (create, join). Every pass and resignation sends it in the `X-Seat-Token` header, and the server compares it in constant time (`tokenMatches`). It is never in a GET answer, never in the invite link and never saved in the history. | DoR addendum 2026-12-22, "Security" |
| P3 | What is in the invite link? | The game id only: 128 random bits as 32 lowercase hex characters, from the operating system's random source (`/dev/urandom`), not from the store's SplitMix generator, which is predictable from its outputs. Anyone holding the link can **read** the game (GET), but nobody can act without a seat token. | S01 criterion 3 |
| P4 | Who moves first? | Drawn at random by the server when the guest joins, as for the first game of a series (R15). | brief (proposal) |
| P5 | How does the waiting side learn of a move? | It polls `GET /api/v1/pvp/{id}` every **2 s** while it waits for a guest or for the other side's move. On its own turn it polls every **10 s**, so an opponent's resignation still shows (J8). It polls once at once when the tab becomes visible again, and not at all while the tab is hidden. | ADR 0001 §5 |
| P6 | Nickname limits | Surrounding whitespace is trimmed. The result is 1–20 characters (Unicode code points): letters and digits of any script (`isAlphaNum`), space, `-`, `_`, `.` and `'`. No two spaces in a row. Anything else is answered `400 bad-request`, reason `nickname`. Two players may give the same nickname; the pen colour tells them apart. | S01 criterion 4 (limits set here) |
| P7 | Where does a player's seat token live in the browser? | In `localStorage`, under `paper-soccer.pvp.<gameId>` as `{"role": "host" \| "guest", "token": "…"}`, so a reload or a return on the same device keeps the seat. A browser without the entry views the game read-only. | P2 |
| P8 | Login | None at any step (R20). Q20 stays open and does not block: no accounts exist yet, so no entry links to one (D47). | R20, Q20 |
| P9 | The saved format | A new kind `pvp`, with `format` staying **1**. No existing kind changes a field, so no migration is needed. An older server meets an unknown kind, logs it and skips the file, which is its behaviour for any unknown kind. Tests cover both directions (H-PvP5). | BACKWARD_COMPATIBILITY.md, "Saved history entries" |
| P10 | Live store limits | At most 1000 live PvP games, the oldest dropped, as for every other kind (D21). They live in memory only. After a restart a PvP game is history only, and `/pvp/{id}` answers `404`. | D21, D37 |
| P11 | Can the guest join without the link? | Yes: every game also has a 6-character **join code** (`ABCDEFGHJKMNPQRSTUVWXYZ23456789`, no `I L O 0 1`, from `/dev/urandom` with rejection sampling, unique among live games). The host's waiting screen shows it (`K7M 2QX`); the guest types it under "Join with a code" on the start screen. `GET /api/v1/pvp/code/{code}` (spaces, `-` and case ignored) answers the viewer's PvpGame while `waiting`, `404` for an unknown code, `409 invite-expired` or `game-taken` otherwise; the join itself is unchanged. The code is in PvpGame (`code`) only while `waiting` and is never saved. | owner, 2026-12-24 ("joining only via a link is inhuman") |

### Q23 — idle players and unused invites (approved by the owner on 2026-12-24)

| # | Proposal | Why |
|---|---|---|
| P20 | An invite with no guest **expires 1 hour** after it was created. | The owner's choice (2026-12-24), from the proposals 1 h, 24 h and 7 days: an invite is sent to play now. |
| P21 | The player to move must pass within **10 minutes**, measured from the moment the turn passed to them: the other side's last pass, or the join for the first move. A bounce (R03) keeps the turn but restarts the clock. | It is long enough for a slow, thinking player and for a quick return after closing the page. It is short enough that a player who left does not hold the other for the evening. |
| P22 | A player past P21 **loses by timeout**: the result is `{"kind": "timeout", "by": <idle seat>, "winner": <other seat>}`. | It is the outcome both players can see and act on: the one still there wins. "Abandoned" with no winner is the alternative the owner can choose instead. |
| P23 | Enforcement: before any request on a PvP game is answered, the server ends the game if a limit has passed. The same check runs over every live PvP game before each admin request and in a sweep every 30 s. A game is therefore ended by its deadline, or at most 30 s after it, even when both players have left. | No background timer per game; one loop, as with the history's retention pass. |

## 📝 Requirements

### Create and invite (E52-S01)

- **C1** `POST /api/v1/pvp` with [NewPvp](#newpvp) creates a game in state `waiting` and answers `201` with the [PvpGame](#pvpgame) seen by the host, including `seatToken`.
- **C2** It needs no login and no account (R20). It accepts `X-Admin-Token` and `X-Browser-Id` as the other start requests do (`docs/api.md`, Request headers).
- **C3** An unknown size, or a missing or invalid nickname (P6), is answered `400 bad-request` and creates nothing.
- **C4** While the game is `waiting`, the host's screen shows the invite link, Copy and (where `navigator.share` exists) Share, the time left before the invite expires, and "waiting for the other player". It polls by P5.
- **C5** The requests and answers of `POST /games`, `/series`, `/matches` and `/match-series` are unchanged.

### Join and play (E52-S02)

- **J1** `POST /api/v1/pvp/{id}/join` with `{"nickname": "…"}` takes the guest seat of a `waiting` game. The server draws the first mover (P4), the game turns `on` and the answer is `200` PvpGame seen by the guest, with `seatToken`. The host's next poll sees `on`, both nicknames and whose turn it is.
- **J2** Joining a game whose guest seat is taken is answered `409 game-taken`. Joining an expired invite is answered `409 invite-expired`. Joining a game that is over for another reason is answered `409 game-taken` too. None of these changes the game.
- **J3** `POST /api/v1/pvp/{id}/passes` with `{"to": Point}` and `X-Seat-Token`:
  - a missing token, or one that is neither seat's, is answered `403 not-your-seat`;
  - the other seat's valid token, while it is not that seat's turn, is answered `409 not-your-turn`;
  - before the guest joined, the answer is `409 not-started`;
  - an illegal pass is answered `409 illegal-pass` with a `reason`, and a pass after the end `409 game-over`, both as for a Game;
  - a rejected pass changes nothing.
- **J4** `POST /api/v1/pvp/{id}/resign` with either seat's token ends the game: the result is `resign`, `by` that seat. Either side may resign at any time while the game is `on`. The errors are `403 not-your-seat`, `409 not-started` and `409 game-over`.
- **J5** The game follows R01–R07 and R12 exactly as a game against a bot does. Passes are checked by the readable engine (the reference, D04). The rule suites (`RulesSpec`, `AgreementSpec`) stay green unchanged (R10).
- **J6** `legal` is filled only in an answer to the seat to move. That means a request carrying that seat's token, on that seat's turn, while the game is `on`. Every other answer has `legal: []`. The browser never computes legality (ADR 0001 §6).
- **J7** The game screen shows both nicknames, each with its seat's pen colour, whose turn it is ("your turn" or "<nickname>'s turn"), and, for the player to move, the time left (P21). The other side's new passes are drawn one by one, as the bot's are. Each player sees the board the way the human does in a game against a bot.
- **J8** At the end, both players see the result screen with the winner's nickname and how the game ended, and the replay controls of a finished game (D14–D16). "New game" goes back to the start screen with "a person" still selected.
- **J9** A third browser opening the link of a taken game is told "this game is already taken". It is offered the start screen and is not shown the board as a seat.

### Idle players and unused invites (E52-S03)

- **T1** P20–P23, as the owner approved them. A `waiting` game past P20 is `expired`, with result `{"kind": "invite-expired", "by": null, "winner": null, "rule": null}`. Opening its link answers that the invite has expired, and the host's waiting screen says so and offers a new invite.
- **T2** An `on` game past P21 ends with result kind `timeout` (P22), and both screens show it on their next poll.
- **T3** A player who passes within the limit is never ended. A bounce restarts the clock (P21).
- **T4** The game's `inviteExpiresAt` (while `waiting`) and `turnDeadline` (while `on`) are sent with the server's `now`, so a client counts down without trusting its own clock.
- **T5** The time is the history clock (`historyClock`), so tests drive the limits with a fake clock.

### Admin view and history (E52-S04)

- **H-PvP1** Every PvP game is recorded in the history as kind `pvp`: on create, join, every accepted pass, resign and timeout or expiry. It is saved with `--data-dir` like every other entry. The saved document is described in [Saved document](#saved-document-kind-pvp). It holds no seat token, IP address or other request data (N15).
- **H-PvP2** The admin mark is set when the create **or** the join request carries the admin token (D33, D34), so `hideAdmin=1` leaves the game out if either player is the admin. The host's browser id is `browser`, and the guest's is `guestBrowser`. Both count in `browsers`.
- **H-PvP3** The EntryList accepts `kind=pvp`. A `pvp` item has `level: null` and `bots: null`. Its new field `players` is `[first, second]` as nicknames, or `[host, null]` while waiting. It is `null` on every other kind, an additive field. `starter` is the first seat's nickname (`null` while waiting), `winner` the winner's nickname or `null`, and `moves` and `games: 1` are as for a game. `state` is `over` with a result, `on` while it is a live game of this process, and `abandoned` for an unfinished entry of an earlier run. A live PvP game always ends by P23, so the 60-minute rule is not used for this kind.
- **H-PvP4** The EntryDetail of a `pvp` entry adds `host`, `guest`, `hostSeat` and `passes` in the PvpGame pass shape (seats), with `size` as the full size object. The admin page opens it with the replay controls, showing the nicknames by seat.
- **H-PvP5** The additive fields in Stats:
  - `totals.pvp` and `byKind.pvp`.
  - `pvpEndings` = `{won, resign, timeout, inviteExpired, unfinished, abandoned}`, which add up to `totals.pvp`. `won` counts the games ended by `goal`, `own-goal` or `stuck`.
  - `averageMoves.pvp`: the mean complete moves over finished PvP games, excluding `invite-expired`, or `null`.
  - `perHour` and `perDay` count PvP games among the games started.
  - The figures for games against a bot (`totals.games`, `endings`, `stuck`, `byLevel`, `averageMoves.game`) are unchanged.
- **H-PvP6** Compatibility, tested in `test/HistorySpec.hs`:
  - (up) a format-1 file of each existing kind, written byte for byte as today's server writes it, is read unchanged by the new server;
  - (round trip) a `pvp` entry encodes and decodes to itself;
  - (down) a file whose kind the reader does not know is skipped without stopping the load, which is how the released server treats a `pvp` file.

## Wire format (additive, `docs/api.md`)

### Endpoints

| Method and path | Body | Headers | Success | Errors |
|---|---|---|---|---|
| `POST /api/v1/pvp` | [NewPvp](#newpvp) | `X-Admin-Token`, `X-Browser-Id` (optional) | `201` PvpGame with `seatToken` | `400` |
| `GET /api/v1/pvp/{id}` | — | `X-Seat-Token` (optional) | `200` PvpGame | `404` |
| `GET /api/v1/pvp/code/{code}` | — | — | `200` PvpGame, as for a viewer (P11) | `404`, `409` (`game-taken`, `invite-expired`) |
| `POST /api/v1/pvp/{id}/join` | `{"nickname": "…"}` | `X-Admin-Token`, `X-Browser-Id` (optional) | `200` PvpGame with `seatToken` | `400`, `404`, `409` (`game-taken`, `invite-expired`) |
| `POST /api/v1/pvp/{id}/passes` | `{"to": Point}` | `X-Seat-Token` | `200` PvpGame | `400`, `403`, `404`, `409` |
| `POST /api/v1/pvp/{id}/resign` | — (empty or `{}`) | `X-Seat-Token` | `200` PvpGame | `403`, `404`, `409` |

These exist with creator mode on or off. An unknown or malformed id is `404 not-found`.

### NewPvp

```json
{"size": "10x8", "nickname": "Ala"}
```

`size` is optional (the Config default). `nickname` is required (P6).

### PvpGame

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
  "now": "2026-12-24T10:15:00.123Z",
  "inviteExpiresAt": null,
  "turnDeadline": "2026-12-24T10:25:00.123Z"
}
```

| Field | Meaning |
|---|---|
| `id` | the game id, 32 lowercase hex characters (P3) |
| `state` | `waiting` (no guest yet), `on`, `over` (a result) or `expired` (the invite expired, T1) |
| `host`, `guest` | `{"nickname", "seat"}`. `seat` is `"first"` or `"second"`, `null` while waiting. `guest` is `null` while waiting. The seat `"first"` moves first and attacks the top goal, as in a Match |
| `you` | `"host"` or `"guest"` when the request carried that seat's token, otherwise `null` (a viewer) |
| `turn` | `"first"` or `"second"` while `on`, otherwise `null` |
| `inMove`, `ball` | as in a Game |
| `legal` | only for the seat to move (J6), otherwise `[]` |
| `passes` | every pass, oldest first, the Match pass shape (`by` is a seat) |
| `result` | `null`, or a [Result](#result) with seats for `by` and `winner` |
| `now`, `inviteExpiresAt`, `turnDeadline` | server times (UTC, ISO 8601 with milliseconds and `Z`). `inviteExpiresAt` is set only while `waiting`, and `turnDeadline` only while `on` (T4) |
| `seatToken` | only in the answers of create and join: the secret of the seat just taken (P2) |

### Result (new kinds, PvP only)

| `kind` | `by` | `winner` | `rule` |
|---|---|---|---|
| `goal`, `own-goal`, `stuck` | as for a Game, with seats | as for a Game, with seats | `R04` / `R07` |
| `resign` | the seat that resigned | the other seat | `null` |
| `timeout` | the seat that did not pass in time (P21) | the other seat | `null` |
| `invite-expired` | `null` | `null` | `null` |

### Errors (new codes)

| Status | `code` | When |
|---|---|---|
| `400` | `bad-request`, `reason: "nickname"` | a missing or invalid nickname (P6) |
| `403` | `not-your-seat` | a pass or resignation without a valid seat token |
| `409` | `not-started` | a pass or resignation before the guest joined |
| `409` | `game-taken` | a join on a game that has a guest, or that is over |
| `409` | `invite-expired` | a join on an expired invite |

`not-your-turn`, `illegal-pass` and `game-over` keep their meaning.

### Saved document (kind `pvp`)

```json
{"format": 1, "kind": "pvp", "id": "…", "startedAt": "…", "lastMoveAt": "…", "admin": false, "browser": "…" ,
 "size": "10x8", "host": "Ala", "guest": "Ola", "hostSeat": "second", "guestBrowser": null, "joinedAt": "…",
 "passes": [ … the PvpGame pass shape … ], "result": { … } }
```

`guest`, `hostSeat`, `guestBrowser`, `joinedAt` and `result` may be `null`. The file is `DIR/entries/pvp-{id}.json`.

## Client (`web/`)

- **W1 Start screen.** A new choice "Opponent: bot / person" (PL "Przeciwnik: bot / człowiek"). "Person" hides level, first mover and series. It shows the size and a nickname field, prefilled from `localStorage` `paper-soccer.nickname`, and the button "Create invite". A refused nickname shows the server's message under the field.
- **W2 Routes.** `#join/<id>`: the join screen. `#pvp/<id>`: the waiting screen, the game and the result of that PvP game, chosen by its `state`. A browser holding the host's or the guest's token for `<id>` (P7) that opens `#join/<id>` goes to `#pvp/<id>`.
- **W3 Join screen.** "<host> invites you to a game on 10 × 8", a nickname field and "Join". A `409 game-taken`, `invite-expired` or `404` shows its own message and a link to the start screen.
- **W4 Polling.** The page polls by P5 only on `#pvp/<id>`, while the game is `waiting` or `on`: every 2 s when the other side is to move, and every 10 s on its own turn. It stops on leaving the route and when the game is over. A poll that fails from a network error is retried at the next tick, and the screen keeps its state with a small "connection lost, retrying" note.
- **W5 Game.** The same board, passes and animation as a game against a bot. On the player's turn, the legal points come from the server answer. After the player's own pass, the answer is drawn. Only passes not drawn yet are animated.
- **W6 Strings.** Every new text exists in PL and EN (`web/strings.js`), and nicknames are always HTML-escaped (`esc`).
- **W7 Admin page.** `web/admin.js`: `pvp` in the kind filter ("person vs person" or "człowiek – człowiek"), list rows with both nicknames, the review with replay and nicknames by seat, and the new Stats fields in the statistics panel.
- **W8 Mock server.** `test/web/mock-server.mjs` (and `mock-admin.mjs`) serve the new endpoints, including a way to simulate the other player's pass, so `test/web/ui.test.mjs` covers create, join, a pass seen by polling, taken, expired, timeout and the result screen.

## 📝 Acceptance

- `test/ApiSpec.hs`, or a new `test/PvpSpec.hs`:
  - create (`201`, `seatToken`, a 32-hex id, `waiting`); a bad nickname or size gives `400`;
  - join (`on`, a random first seat over seeds, both nicknames); a second join gives `409 game-taken`;
  - a pass without a token or with a wrong one gives `403`, the other seat's token gives `409 not-your-turn`, and a pass before the join gives `409 not-started`; each leaves the game unchanged;
  - `legal` only for the seat to move;
  - a full game to a goal, and a resignation by each seat;
  - with a fake clock: an invite expires at 1 h and not before, a turn times out at 10 min and not at 9:59, and a bounce restarts the clock;
  - the history records the `pvp` entry with both nicknames, no seat token and the admin mark from either request;
  - the existing start endpoints answer exactly as before.
- `test/HistorySpec.hs`: H-PvP6 both ways; EntryList `kind=pvp`, `players`; the Stats fields H-PvP5 add up.
- `RulesSpec`, `AgreementSpec` and `BotSpec` stay green unchanged.
- `node web/check.mjs` passes, with the new UI tests.
- A browser check through the configured provider, on the real server, at desktop size and at 360 px, records: create and invite link, join in a second browser context, passes seen by polling, a goal and the result screen on both sides, a taken link, and the admin list entry.
- `docs/api.md`, `test/ApiSpec.hs`/`PvpSpec.hs`, `test/web/mock-server.mjs` and `web/` change together (`BACKWARD_COMPATIBILITY.md`).

## 📝 Risks

- **Seat theft.** Anyone with the link reads the game, but acting needs the token. The tokens come from `/dev/urandom` and are compared in constant time. They are never logged, saved or sent in a GET.
- **Polling load.** Two players at one request every 2 s is 1 req/s per game. A GET does no thinking, so it is cheap.
- **Clock skew.** The countdowns use the server's `now` (T4).
- **Nicknames as an XSS vector.** Escaped everywhere they are shown. The server also limits the allowed characters (P6).
- **A deploy ends running games.** This is accepted (D21, D37): after a restart both players see `404` and the "game is gone" message.

## 📝 Addendum — Rematch (#395, 2026-12-28)

The owner asked for a rematch button for both players (2026-12-28). Until now a finished game offered only "New game": to play again, one player had to make a new invite and send a new link or code to the person they had just played. The defaults below were chosen when #395 was filed and stand unless the owner overrides them there.

| # | Requirement |
|---|---|
| R-1 | After a game played to an end (`goal`, `own-goal`, `stuck`, `resign`, `timeout`), either player's result screen has **"Rewanż"** (PL) / **"Rematch"** (EN). Not for an expired invite, and never for a viewer. |
| R-2 | **Propose:** `POST /api/v1/pvp/{id}/rematch` with the seat's `X-Seat-Token`. The proposer sees "Czekamy na odpowiedź: <nick>…" and can withdraw. The other player sees "<nick> proponuje rewanż." with "Zagraj" / "Play" and "Nie, dziękuję" / "No, thanks", by polling, without reloading. |
| R-3 | **Accept:** the same `POST …/rematch` by the other seat agrees, and the next game starts at once. Both browsers move to it by themselves; no new link, code or nickname. |
| R-4 | **Seat tokens:** each seat gets its token of the next game only in the answer to its own `POST …/rematch` (`rematch.seatToken`): the accepter in the acceptance's answer, the proposer by repeating its `POST …/rematch` once its poll shows `agreed`. Never in a GET answer, a cancel answer, the history or a log. |
| R-5 | **Both at once:** two proposals at about the same time are one agreement and exactly one new game. `Server.hs` › `pvpApi` creates it under the finished game's own lock (the per-game `MVar`), so the second request sees the first's proposal and accepts it. |
| R-6 | **Decline, withdraw, lapse:** `POST …/rematch/cancel` declines the other's proposal or withdraws one's own; a proposal **lapses after 10 minutes** (as P21), applied before every request like the other limits (P23). Both see a short note, the result stays, and a new proposal is possible. Cancelling with nothing pending is `409 no-proposal`. |
| R-7 | **Refused:** no valid seat token → `403 not-your-seat`; a game `waiting` or `on` → `409 game-not-over`; an expired invite → `409 no-rematch`. A refused request changes nothing. |
| R-8 | **The next game:** a new PvpGame (new id, new seat tokens), already `on`, the same size, each person in the same role and nickname; the seat that did **not** start the finished game starts (instead of a new draw). The first turn's 10 minutes start at the agreement. No join code, no invite link, the guest seat taken: `POST …/join` is `409 game-taken`. |
| R-9 | The finished game and its result stay as they are. The next game is a separate `pvp` entry in the history, and a rematch can follow a rematch. The finished game is kept from the 1000-game drop (P10) while its rematch starts, so the proposer can still read the agreement. |
| R-10 | **Wire format, additive** (`BACKWARD_COMPATIBILITY.md`): two endpoints and the PvpGame field `rematch`: `null` for a viewer and before any proposal, otherwise `{"state": "proposed" \| "agreed" \| "declined" \| "withdrawn" \| "lapsed", "by": "host" \| "guest" (the proposer), "until": time \| null, "game": id \| null}`, plus `seatToken` (R-4). New error codes `no-rematch` and `no-proposal`; `game-not-over` gains this use. The rematch lives in memory only and is never saved. |
| R-11 | **Own history (E54, H14):** each seat of the next game is marked by its own request: the proposer's by the proposal (its session, browser id, admin token), the accepter's by the acceptance. One player's request never marks the other's seat. The admin mark is set when either request or the finished game carries it. |
| R-12 | **Client:** `web/app.js` polls on `pvp-result` for a seat holder only: every 2 s while a proposal is pending, otherwise every 5 s for 15 minutes after the end or the last change of the proposal; never in a hidden tab. A poll there redraws only the rematch controls (`renderRematch()`), so the end is not replayed. A gone game (restart, the 1000 limit) shows the "game is gone" note with the way to the start screen. Opening an old result whose rematch was agreed earlier offers "Przejdź do rewanżu" instead of jumping. |

**Out of scope:** a best-of-N series or a running score between two people; changing the size or nickname for the rematch; chat or notifications with the page closed; matchmaking (N12); games against a bot (they have "Zagraj jeszcze raz").

**Acceptance:** `test/PvpSpec.hs` (propose, accept, decline, withdraw, lapse on a fake clock, both at once over 20 rounds, a viewer's or foreign token refused, a game not over refused, one new game only, no token in any GET, the store limit), `test/ApiSpec.hs` (the additive field and the endpoints' errors), `test/AccountSpec.hs` (R-11), `test/web/ui.test.mjs` (two pages in their own browser contexts, PL and EN, desktop and 390 px: the button, the proposal by polling, withdraw, decline, accept moving both pages, both at once, lapse, a gone game, a viewer), `cabal test all` and `node web/check.mjs`.

## 📝 Resolved assumptions (autonomous defaults)

| # | Open question | Default taken | Override by |
|---|---|---|---|
| A1 | Resource shape (P1) | a separate PvpGame under `/pvp` | owner comment on the spec PR |
| A2 | Nickname limits (P6) | 1–20 characters, letters, digits, space, `-_.'` | owner |
| A3 | Polling interval (P5) | 2 s, paused while hidden | owner |
| A4 | Q23 (P20–P23) | 1 h invite, 10 min per turn, a loss by timeout | **approved by the owner, 2026-12-24** |
| A5 | Q20 | no accounts yet, so nothing is reserved and no entry links to an account | owner, with E53 |
| A6 | Same nickname twice | allowed | owner |

## 📝 Addendum — Held passes and the turn clock (#440, #441, 2026-12-31)

Passes are held until the mover confirms the move (spec `2026-12-31-confirm-and-take-back-a-pass.md`, D62).
For P21: the opponent's turn starts at the confirmation; a finished held move confirms itself after a minute,
never past the turn deadline; a held bounce restarts the clock only beyond the furthest held pass of that move.
The clock is "⏱ m:ss" at the top of the board column, for both sides once 8:00 or less is left (T4 unchanged),
with ⚠ and an outline in the last minute. The `pending`, `awaitingConfirm`, `pendingResult` and
`confirmDeadline` fields are additive (`docs/api.md`).

## 📋 Implementation Plan

### Phase 1 — Server (`src/PaperSoccer/Pvp.hs` (new, pure), `Api.hs`, `Server.hs`, `History.hs`, `app/Main.hs`)
1. Pure PvP record: create, join with a first-seat coin, seat-checked pass and resignation on the readable engine, deadlines and `expire` at a given time, and the JSON (S01–S03).
2. Routes `/pvp`, `/pvp/{id}`, `/join`, `/passes`, `/resign`, with the seat token and ids from `/dev/urandom`, the 1000 limit and the per-game lock. The sweep runs before admin requests, and a 30 s loop is started from `app/Main.hs` (P23).
3. History kind `pvp`: the saved document, the summary, the list item (`players`), the detail and Stats (H-PvP1–H-PvP5).
4. Tests: `test/PvpSpec.hs` and additions to `ApiSpec.hs` and `HistorySpec.hs` (Acceptance), then `docs/api.md`, `README.md` and the `BACKWARD_COMPATIBILITY.md` row.

### Phase 2 — Client (`web/app.js`, `api.js`, `strings.js`, `app.css`, `index.html`, `admin.js`, `test/web/*`)
5. Start-screen choice, create and the waiting screen with the invite link (W1, W2, C4).
6. Join screen, the PvP game with polling, and the result with replay (W3–W5, J7–J9).
7. Expired and timeout messages (T1, T2), then the admin page (W7).
8. Mock server and UI tests (W8), and `node web/check.mjs`.

### Phase 3 — Integration
9. The real server with both clients in two browser contexts (Acceptance, browser check), and the `CHANGELOG.md` entry.
