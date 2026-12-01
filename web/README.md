# web/ — the Paper Soccer frontend

Plain JavaScript ES modules, an SVG board and CSS. There is no framework, no build step and no npm dependency ([ADR 0001](../docs/adr/0001-frontend-plain-js-svg.md)). The Haskell server serves this folder as it is and answers the JSON API in `docs/api.md` (v1). The browser holds **no game rules**: it draws the `legal` points the server sends, posts the point the player picked, and draws the passes it gets back, with the bot's `botMove` drawn one pass at a time.

## Structure

| File | Role |
|---|---|
| `index.html` | Entry, served at `/`. It has four screens: start, game, result and (creator mode) match. |
| `app.js` | Screens, routing (`#start`, `#game/<id>`, `#result/<id>`, `#match/<id>`), the play loop, the match player and settings. |
| `replay.js` | Move replay after the end (E28): a cursor over a finished Game's or Match's `passes`, stepped by a whole move or a single pass. Pure; no rule and no request. |
| `api.js` | The client of `/api/v1` (config, games, passes, resign, matches) with typed errors. |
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
- Query parameters: `lang=pl|en`, `theme=light|dark`, `dots=1`, and `still=1` (no pen animation and no pauses, for tests). Theme, language and dots are kept in `localStorage`.

## Run

The real server serves this folder. To run the frontend without it, use the dependency-free mock of the API, which serves `web/` too:

```bash
node test/web/mock-server.mjs --port 8787   # then open http://127.0.0.1:8787/
node test/web/mock-server.mjs --creator     # with a short catalogue and matches
```

The mock has a trivial bot that is not the engine. It also has two mock-only helpers. `POST /__mock/scenario` sets up a game one move before a chosen ending (goal, own goal or stuck, for either side) and returns the `hint` points to play. `GET /__mock/log` lists the recent API calls.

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
- PL and EN strings have the same keys, and the same function arity;
- `tokens.css` matches `tokens.json`, and every token in use is defined;
- the browser code has no rule logic (no `rules.js`, no `legalPass` and the like);
- **replay**: `test/web/replay.test.mjs`, the cursor arithmetic of `replay.js` (no browser);
- **ui**: the browser test below passes (`node web/check.mjs --no-ui` leaves it out).

## Browser test

`test/web/ui.test.mjs` drives headless Chrome against the mock and checks the start screen, creator mode and the bot-vs-bot match screen (issue #90). It starts `test/web/mock-server.mjs` twice on free ports, once without flags and once with `--creator --seed 1`, and stops both when it ends.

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

The page runs with `still=1`, so nothing waits for animations, except the one check of the pauses between moves.
