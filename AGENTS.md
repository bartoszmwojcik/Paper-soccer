# AGENTS.md — Paper-soccer

## Project overview

Paper-soccer is an implementation of the pencil-and-paper game "paper soccer": two players
take turns drawing segments on a grid, the ball bounces off existing lines and edges, and a
player scores by reaching the opponent's goal. The stack is a **Haskell** backend (one cabal
package, `paper-soccer.cabal`: rules engines, bot, web server) and a **lightweight frontend**
in `web/` (plain JS modules and SVG, no build step; see `docs/adr/0001-frontend-plain-js-svg.md`).

Current state (2026-11-27): the first playable version (epics E01–E04) is in place. See
`README.md` to run it and `docs/engine.md` for the module layout and the defaults chosen
for the open questions.

## Task routing

| When the task involves… | Read first | Key rules |
|---|---|---|
| Game rules / engines (Haskell) | `docs/engine.md`, `src/PaperSoccer/Board.hs`, `Readable.hs`, `Bitboard.hs` | Both engines stay pure (no IO). The readable engine is the reference (D04); a rule change lands in both engines, and the agreement suite must stay green (R10). Only empty-board geometry is shared between them. |
| Bot | `docs/engine.md`, `src/PaperSoccer/Bot.hs` | Levels are ordered weakest first and must stay ordered: `test/BotSpec.hs` plays a seeded series per neighbouring pair. Depth counts complete moves (Q03 default). |
| Backend server / API | `docs/api.md`, `src/PaperSoccer/Api.hs`, `Server.hs`, `app/Main.hs` | Plain request/response (no SSE). The server is the only source of rules and returns the legal next points. The wire format is a protected contract (`BACKWARD_COMPATIBILITY.md`); change `docs/api.md`, `test/ApiSpec.hs` and `web/` together. |
| Frontend | `web/README.md`, `docs/adr/0001-frontend-plain-js-svg.md`, `.ai/prototypes/design-system/` | Plain JS modules, SVG board, no framework and no build step, no runtime CDN, vendored fonts. No rule logic in the browser. `node web/check.mjs` must pass. |
| Tests | `test/` (one cabal `test-suite`), `test/web/mock-server.mjs` | Every rule change carries a regression test in `RulesSpec` that runs against both engines; prefer property tests for move legality. |
| Specs and design | `.ai/specs/`, `SDLC.md` | Specs are named `{YYYY-MM-DD}-{kebab-case-title}.md`. |
| Pipeline / process | `SDLC.md`, `.ai/agentic.config.json`, `.ai/trackers/github.md`, `.ai/browsers/agent-browser.md` | Change the config and `SDLC.md` together; re-run `om-setup-agent-pipeline` when the toolchain changes. |
| Textbook (`docs/book/`) | `docs/book/STYLE.md`, `docs/book/README.md` | The book describes the repository at its book pin; every number has a row in the chapter's sources table; excerpts are exact quotes at the pin. Gate: `node .github/scripts/check-book.mjs && python3 docs/book/tools/worked.py --check` (run by the `docs` CI job). |
| CI | `.github/workflows/ci.yml`, `.github/scripts/` | Three routes: a docs-only change (Markdown, `docs/`, `.ai/specs/`, screenshots) runs only the light `docs` job; docs plus training tools at the top of `learn/` (`*.py`, `*.sh`, `runpod-hours.csv`) add the `learn` job (`learn/test_*.py`, numpy only) without the Haskell build; any other change runs the full gate (`haskell`: the validation commands below; `web`: frontend checks; `learn`). Branch protection requires `ci-ok`. Releases: pushing a tag `vX.Y.Z` (matching the cabal version, with a `## [X.Y.Z]` section in `CHANGELOG.md`) runs `.github/workflows/release.yml`, which builds, tests and attaches a Linux x86_64 archive to the GitHub Release. Change the docs and learn path lists in `classify-changes.sh` and `SDLC.md` together. |

## Validation commands

Run in order; any non-zero exit fails the gate:

1. `scripts/check.sh haskell` — `cabal build all`, `cabal test all`
2. `scripts/check.sh web` — `node web/check.mjs`

Run the checks through the script, not as raw commands: on prodesk1 it sends them to an idle machine of
the home network (`offload`) and runs them in place only when none is free. The working tree goes as it is,
uncommitted changes included; only the output and the exit code come back. For part of the tests:
`scripts/check.sh cabal test all --test-options='-p Pvp'`. When you need a binary, use plain `cabal build`.

The Haskell toolchain (GHC 9.10, `cabal`) must be installed (e.g. via `ghcup`); Node 18+ is
needed only for the frontend check, never to run the app.

## Related documents

- `SDLC.md` — ticket flow, labels, QA gate, claim protocol
- `CODE_REVIEW.md` — review rules applied by `om-code-review`
- `BACKWARD_COMPATIBILITY.md` — protected contract surfaces
- `.ai/agentic.config.json` — pipeline configuration read by every skill
