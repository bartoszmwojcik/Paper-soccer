# web/ — the Paper Soccer frontend

Plain JavaScript ES modules, an SVG board and CSS. There is no framework, no build step and no npm dependency ([ADR 0001](../docs/adr/0001-frontend-plain-js-svg.md)). The Haskell server serves this folder as it is and answers the JSON API in `docs/api.md` (v1). The browser holds **no game rules**: it draws the `legal` points the server sends, posts the point the player picked, and draws the passes it gets back, with the bot's `botMove` drawn one pass at a time.

## Structure

| File | Role |
|---|---|
| `index.html` | Entry, served at `/`. Its screens: start, game, result, (creator mode) match, and for person vs person the waiting screen, the join screen, the PvP game and the PvP result. |
| `admin.html`, `admin.js`, `admin.css` | The admin view (spec `.ai/specs/2026-12-07-admin-view.md`, C4): list of saved entries, read-only review, statistics. |
| `app.js` | Screens, routing (`#start`, `#game/<id>`, `#result/<id>`, `#match/<id>`, `#join/<id>`, `#pvp/<id>`), the play loop, the match player, the PvP polling and settings. |
| `replay.js` | Move replay after the end (E28): a cursor over a finished Game's or Match's `passes`, stepped by a whole move or a single pass. Pure; no rule and no request. |
| `api.js` | The client of `/api/v1` (config, games, passes, resign, matches, series, match series, PvP games, admin) with typed errors; the `X-Browser-Id`, `X-Admin-Token` and `X-Seat-Token` headers, and the PvP seat tokens in localStorage. |
| `board.js` | The Board component: pitch, pens, highlighter, ball, targets, dots and the goal circle. It only draws. |
| `wobble.js` | Our own seeded hand-drawn line wobble (it replaces Rough.js). |
| `strings.js` | UI text in Polish (the default) and English, with the same keys. |
| `tokens.json` → `tokens.css` | Design tokens. `build-tokens.mjs` generates the CSS; do not edit `tokens.css` by hand. |
| `app.css` | Components and layout, ported from `.ai/prototypes/design-system/ds.css`. |
| `fonts.css`, `fonts/` | Caveat and Patrick Hand, vendored with their SIL OFL 1.1 licences. |
| `check.mjs` | Source checks (below). |

Port notes, compared with the design-system prototype:
- `rules.js` and `game.js` were dropped because the rules live on the server.
- Undo was dropped because the API has none.
- A tap on a point without a ring is sent to the server. The server rejects it with `409 illegal-pass` and a `reason`, which the app shows as the orange warning. A rejected pass changes nothing.
- When the human plays second, the board is turned half a circle, so the goal the human attacks is always at the top of the screen.
- Each legal point's tap area is a square one board square wide (`target-hit-radius` = half of `board-unit`), so neighbouring targets tile without gaps. On a 360 px phone the sheet runs to the screen edges and a square is about 39 px.
- Creator mode (the server's `--creator`, `docs/api.md`): when the config has `catalogue`, the start screen shows "Gra z botem twórcy" (every catalogue id, grouped, picked like a level) and "Bot kontra bot" (two ids and a size). A game against a non-public id names the bot by its id instead of "Poziom N". The match screen draws the board unturned (the first seat attacks the top goal) and plays with **step** (one `next`), **play/pause** (`next` after `next`, with a slow, normal or fast pause) and **new match** (same bots and size, another seed). The thinking dots show while a `next` is out longer than 350 ms.
- Move replay (E28, brief › Key flows › Move replay, D14–D16): once a game has a result (the result screen, a resigned game included) or, in creator mode, a match has a result and its last pass is drawn, a replay bar under the board shows ⏮ ◀ ⏯ ▶ ⏭, a "ruch | podanie" step switch, a position indicator ("ruch 12 / 31 · podanie 2 / 3") and the slow/normal/fast speed. The board shows a prefix of `passes` with no server request. Move-list entries become buttons that jump to the position after that move (later entries fade). The keys are ← → by the chosen unit, Shift+← → by the other unit, and Home/End; they are ignored in form controls. The goal or stuck mark and the outcome on the result card show only at the final position; elsewhere the card says which position shows. ⏯ at the final position starts from the empty board. While a match replays, the live Krok / Odtwarzaj / Tempo controls are hidden. The step unit is kept in `localStorage`.
- Series of games (E05, spec `.ai/specs/2026-12-05-series-of-games.md`, `docs/api.md` › Series): the start screen's "Rozgrywka" offers "jedna gra" (the default, today's flow), "do 2 wygranych (z 3)" and "do 3 wygranych (z 5)". With a series, "Kto zaczyna" hides (the server draws who starts game 1, then the start alternates) and "Zacznij grę" posts NewSeries. The series' games are ordinary Games on the usual routes; each names its series, and the app fetches the Series (`GET /series/{id}`) when a game shows or ends, so a reload keeps the score. The series bar under the header reads "Seria do 2 wygranych · gra 2 · Ty 1 : 0 bot". The result card adds the series score; while the series goes on the main button is "Następna gra" (`POST /series/{id}/next`) and "Nowa gra" returns to the start screen; once decided the card reads "Serię wygrywasz 2 : 1" or "Serię wygrywa bot 2 : 1" and offers only "Nowa gra". A `404` on a series returns to the start screen with the "lost" note. The browser never counts the score: it shows the server's.
- Creator series ("Bot kontra bot" with "Rozgrywka" set to a series, and an optional "Ziarno" that is the series seed; for a single match it is the match seed): `POST /match-series`. The match screen shows the series bar ("Seria do 3 wygranych · gra 2 · strong 1 : 0 search-access"), and after each game the series score with "Następny mecz", or the series winner with "Nowa seria". Play/pause stops at the end of each game; it never starts the next one. The passes of the random opening (`"opening": true`) are drawn dashed in their seat's pen, the move list labels their moves "losowe otwarcie" (and underlines their arrows dashed), the legend explains the dashed line and the result card lists the opening and the series seed. A single match shows none of this.
- Admin view (spec `.ai/specs/2026-12-07-admin-view.md`, C1–C5; E37, E38): opening `/#admin=<token>` stores the token (URL-decoded) under `localStorage["paper-soccer.adminToken"]`, replaces the address with one without the hash (`history.replaceState`) and opens `admin.html`. Only then does the start screen show a small "Admin" link; for everyone else no screen changes. `api.js` sends `X-Browser-Id` (16 bytes from `crypto.getRandomValues` as 32 lowercase hex characters, kept under `paper-soccer.browserId`, for the page only in private mode) and, with a stored token, `X-Admin-Token` on `newGame`, `newSeries`, `newMatch` and `newMatchSeries` only; no other player request sends either. The admin calls (`adminSession`, `adminEntries`, `adminEntry`, `adminStats`) send `X-Admin-Token`. `admin.html` says "No admin token in this browser" without one, and "The server refused the token" with **Log out** on `401` (on `404` it says the server has no admin view). Otherwise it has the **list** (`#list`: newest first; kind, start, last move, pitch, level or bots, who starts, state and ending, moves, series score, admin mark; kind and state filters; "Hide my games", on by default; "More" by 100; a row opens the review), the **review** (`#entry/<kind>/<id>`: the board, move list and replay bar of E28, read-only, opened at the last recorded position, so an unfinished entry shows where it stands; a series or bot series shows its score and a game picker, opened on its latest game) and **statistics** (`#stats`: tables with pencil-shaded CSS bars and two column charts, per hour for 48 hours and per day; "browsers", never "people"; the same "Hide my games" switch). **Log out** removes the token and returns to `/`. Times show in the browser's local time.
- Person vs person (spec `.ai/specs/2026-12-24-person-vs-person.md`, E52): "Przeciwnik: człowiek" on the start screen hides the bot's level, who starts and the series, and asks for a nickname (kept under `paper-soccer.nickname`). "Utwórz zaproszenie" posts `/pvp` and opens `#pvp/<id>`: the invite link `location.origin + location.pathname + "#join/" + id`, Copy (the clipboard, else the link is selected), Share (only where `navigator.share` exists) and the time left of the invite. The seat token of the answer is kept under `paper-soccer.pvp.<id>` as `{role, token}` and sent as `X-Seat-Token` on every GET, pass and resignation of that game; a browser without it is a viewer. `#join/<id>` shows "<host> zaprasza cię do gry", a nickname field and "Dołącz", or the taken, expired or gone note; with a stored seat it goes to `#pvp/<id>`. The page polls `GET /pvp/<id>` every 2 s only on `#pvp/<id>` while it waits for a guest or for the other side's move (and once past its own turn's deadline), never while the tab is hidden, and at once when it shows again; a failed poll keeps the screen with "Brak połączenia — próbuję ponownie". Only passes not drawn yet are animated. The countdowns use the server's `now`. The result names the winner and how the game ended (goal, own goal, stuck, resign, timeout), with the replay bar. The admin page lists, filters, reviews and counts the `pvp` kind.
- Query parameters: `lang=pl|en`, `theme=light|dark`, `dots=1`, and `still=1` (no pen animation and no pauses, for tests). Theme, language and dots are kept in `localStorage`.

## Run

The real server serves this folder. To run the frontend without it, use the dependency-free mock of the API, which serves `web/` too:

```bash
node test/web/mock-server.mjs --port 8787   # then open http://127.0.0.1:8787/
node test/web/mock-server.mjs --creator     # with a short catalogue and matches
node test/web/mock-server.mjs --admin-token test-admin-token-0123456789   # with the admin endpoints
```

With `--admin-token T` the mock answers the admin endpoints (`GET /api/v1/admin/session`, `…/entries`, `…/entries/{kind}/{id}`, `…/stats`) to a request whose `X-Admin-Token` is `T`, and `401 unauthorized` to any other; without the flag they answer `404`. Their history is canned (`test/web/mock-admin.mjs`: 129 games against a bot, 2 series, a match and a bot series, a few of them the admin's, one still on, one abandoned), built once with the mock's rules model; games played on the mock are not added to it. Open `http://127.0.0.1:8787/#admin=test-admin-token-0123456789` to see the view.

The mock has a trivial bot that is not the engine. It answers the Series endpoints (and, with `--creator`, the MatchSeries endpoints, whose matches open with 4 seeded random passes) with the spec's JSON shapes and `409` codes. It also has three mock-only helpers. `POST /__mock/scenario` sets up a game one move before a chosen ending (goal, own goal or stuck, for either side) and returns the `hint` points to play. `GET /__mock/log` lists the recent API calls, each with a `seq` number and its `adminToken` and `browserId` request headers (or `null`). `POST /__mock/forget {"series": id}` forgets a series, so it answers `404` as after a server restart.

## Check

```bash
node web/check.mjs            # CI runs this from the repository root; it exits 1 on failure
node web/build-tokens.mjs     # after editing tokens.json
```

`check.mjs` needs Node 18 or later and nothing else. It checks:
- every `.js` and `.mjs` file parses as an ES module;
- every relative `import`, `href`, `src` and `url()` resolves to a file inside `web/`;
- HTML, CSS and JS load no `http(s)` URL (XML namespace names are allowed);
- each font has its OFL licence;
- PL and EN strings have the same keys, and the same function arity; every `data-i18n` key of `index.html` and `admin.html` exists (a dotted key such as `admin.logout` names a nested string);
- `tokens.css` matches `tokens.json`, and every token in use is defined;
- the browser code has no rule logic (no `rules.js`, no `legalPass` and the like);
- **replay**: `test/web/replay.test.mjs`, the cursor arithmetic of `replay.js` (no browser);
- **ui**: the browser test below passes (`node web/check.mjs --no-ui` leaves it out).

## Browser test

`test/web/ui.test.mjs` drives headless Chrome against the mock and checks the start screen, creator mode, the bot-vs-bot match screen (issue #90), the admin view and person vs person (E52: create, join, a pass seen by polling, taken, expired, timeout, the result; the mock's `/__mock/pvp/…` hooks play the other browser). It starts `test/web/mock-server.mjs` twice on free ports, once with only `--admin-token` and once with `--creator --seed 1`, and stops both when it ends.

```bash
node test/web/ui.test.mjs                   # also run by node web/check.mjs
node test/web/ui.test.mjs --shots /tmp/ui   # and save a screenshot per scenario
node test/web/ui.test.mjs --require         # fail, rather than skip, when no Chrome is found
```

It needs Node 18 or later and a Chrome or Chromium binary, and no npm package: it speaks the DevTools protocol over a pipe and clicks with real mouse events. It finds Chrome through `CHROME_BIN`, then `google-chrome` or `chromium` on `PATH`, then the Chrome for Testing that `agent-browser` caches under `~/.agent-browser/browsers`. With no browser it prints `skipped` and exits 0, so `check.mjs` still passes on a machine without Chrome. Under `CI=true` (GitHub Actions sets it), or with `--require` or `UI_TEST_REQUIRE=1`, a missing browser fails instead, and a `CHROME_BIN` that names no file always fails. It covers:
- default mode: exactly the five level radios, and no "Gra z botem twórcy" or "Bot kontra bot" region;
- creator mode: picking the catalogue id `ab-trap:4` starts a game whose header and legend name it;
- the match screen: one Krok adds one move; right after Odtwarzaj, Krok and Nowy mecz are disabled, and after Pauza (once the move in progress is drawn) they are enabled again; in the pauses between moves while playing (at "wolno", without `still=1`) Krok stays disabled; at the end Krok and Odtwarzaj are disabled and the result card shows Ziarno as a non-negative integer; Nowy mecz clears the move list.
- move replay (E28): during a game there is no replay bar, the move list cannot be clicked and the replay keys do nothing. On the result screen of a scenario game: it opens at the final position with the goal mark; by pass, ◀ takes off exactly one pass, hides the mark and the card says which position shows, and ▶ puts the pass back; by move, ◀ goes to the end of the previous move; ⏮ / ⏭ show the empty board (ball at the centre) / the final position; a move-list click jumps and fades the later entries; Home, →, Shift+→, Shift+← and End; ⏯ plays to the end; replay makes no API request (`/__mock/log`); a new game has no replay bar. A game resigned before any pass reads "ruch 0 / 0" with the step buttons disabled. A finished match replays on the match screen with the live controls hidden, and Nowy mecz leaves replay.
- series (E05): the "Rozgrywka" options and the default; a series hides "Kto zaczyna" and posts NewSeries; a best-of-3 series against `ab2` driven by resignations shows the series bar and the score on the result card, "Następna gra" starts game 2 with the other side starting, and the decided series reads "Serię wygrywa bot 2 : 0" with only "Nowa gra"; at 360 px a series result and a best-of-5 game have no horizontal scroll; a forgotten series (`/__mock/forget`) returns to the start screen with the "lost" note. A single game and a single match show no series bar and keep their buttons.
- admin view: a player without a token sees no Admin link; both start requests of two page loads send the same 32-hex `X-Browser-Id` (the one in `localStorage`) and no `X-Admin-Token`, and other requests send neither; the admin endpoints answer `404` without `--admin-token` and `401` with no token, a wrong one or only a browser id; `#admin=<token>` stores the token URL-decoded, `history.replaceState` drops the hash before `admin.html` opens and no history entry holds the token; the start screen then shows Admin and a start request carries `X-Admin-Token`; the list (100 newest in the server's order, the ten columns, "Hide my games" on by default, More, the admin mark with the switch off, the kind and state filters); the review of a series (score, game picker, board read-only with every pass, ⏮ ▶ ⏯), of a bot series (opening dashed) and of an unfinished game (at its current position, no request that changes it); statistics (the server's figures with and without the switch, "przeglądarki", bars, 48 hourly columns and one per day); Log out (token gone, back to `/`, no Admin link, then the no-token note); a wrong token ("The server refused the token.", Log out).
- creator series: a best-of-3 match series with seed 42 shows the bar, the dashed opening passes on the board and "losowe otwarcie" in the move list; play/pause stops at the end of each game; "Następny mecz" alternates the first seat; the decided series names its winner and offers "Nowa seria"; no horizontal scroll at 360 px.

The page runs with `still=1`, so nothing waits for animations, except the one check of the pauses between moves.
