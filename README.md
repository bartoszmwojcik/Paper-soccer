# Paper Soccer vs Bot

Paper soccer against a bot in the browser. The backend is Haskell: a readable rules engine, a bitboard engine that must agree with it, a bot with three levels, and a small web server. The frontend is plain JavaScript and SVG, with no build step.

## Run

Needs GHC 9.10 and cabal (for example via `ghcup`).

```bash
cabal build all
cabal run paper-soccer-server -- --port 8080 --web web
# open http://127.0.0.1:8080/
```

Options: `--port N` (or the `PORT` environment variable), `--host H` (default `127.0.0.1`), `--web DIR` (default `web`).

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
