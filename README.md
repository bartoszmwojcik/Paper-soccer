# Paper Soccer vs Bot

Paper soccer against a bot in the browser. The backend is Haskell: a readable rules engine, a bitboard engine that must agree with it, a bot with five public levels (and a wider catalogue in creator mode), and a small web server. The frontend is plain JavaScript and SVG, with no build step.

## Run

Needs GHC 9.10 and cabal (for example via `ghcup`).

```bash
cabal build all
cabal run paper-soccer-server -- --port 8080 --web web
# open http://127.0.0.1:8080/
```

Options: `--port N` (or the `PORT` environment variable), `--host H` (default `127.0.0.1`), `--web DIR` (default `web`), `--creator` (off by default).

### Creator mode

```bash
cabal run paper-soccer-server -- --port 8080 --creator
```

`--creator` lets the game's creator play every bot in the catalogue (`docs/engine.md`, "The bot catalogue") and watch two bots play each other. The start screen then shows two more sections: "Gra z botem twórcy" (a game against any catalogue id) and "Bot kontra bot" (a match, played with step or play/pause). A catalogue bot outside the public list plays by its counts and may think up to 60 s per move, so do not turn this on for a public instance. Without the flag the API is exactly the public one and the match endpoints answer `404` (`docs/api.md`).

## Check

```bash
cabal build all
cabal test all          # rules, engine agreement, bot, tactical suite, API
node web/check.mjs      # frontend checks (Node 18+, no dependencies)
```

Bot strength is measured offline with `cabal run bot-tune -- ladder` (a round robin with a win matrix and Elo) and `cabal run bot-tune -- tactics test/fixtures/tactics.txt` (the trap suite). See `docs/engine.md`, section "Measuring strength".

CI (`.github/workflows/ci.yml`) runs the same checks for code changes and only a light documentation check for docs-only changes. See `SDLC.md`, section "CI routes".

## Read more

- `.ai/specs/product-brief.md`: rules R01–R12 and the decisions behind them
- `docs/engine.md`: the engines, the bot levels and the defaults chosen for the open questions
- `docs/api.md`: the game API between the server and the frontend
- `docs/adr/0001-frontend-plain-js-svg.md`: why the frontend is plain JS and SVG
