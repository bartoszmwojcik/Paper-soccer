# AGENTS.md — Paper-soccer

## Project overview

Paper-soccer is an implementation of the pencil-and-paper game "paper soccer": two players
take turns drawing segments on a grid, the ball bounces off existing lines and edges, and a
player scores by reaching the opponent's goal. The planned stack is a **Haskell** backend
(game rules and engine, built with `cabal`) with a **lightweight frontend** (plain JS and SVG, no build step; see
`docs/adr/0001-frontend-plain-js-svg.md`).

Current state (2026-11-27): the repository has no application code yet. It contains only the
agent pipeline configuration (`.ai/`), the installed skills (`.claude/skills/`, `.agents/skills/`)
and `skills-lock.json`. Update this file once the first code lands.

## Task routing

| When the task involves… | Read first | Key rules |
|---|---|---|
| Game rules / engine (Haskell) | TODO — no Haskell package yet; expected `*.cabal`, `src/` | Keep the rules engine pure (no IO): board, moves, bounces, goal and stalemate detection. TODO: confirm module layout once it exists. |
| Backend server / API | TODO — not created yet; see `docs/adr/0001-frontend-plain-js-svg.md` | The server serves the frontend files, answers plain request/response (no SSE), and returns legal next passes. Any wire format the frontend consumes is a contract; see `BACKWARD_COMPATIBILITY.md`. |
| Frontend | `docs/adr/0001-frontend-plain-js-svg.md`, `.ai/prototypes/design-system/` | Plain JS modules, SVG board, no framework and no build step, no runtime CDN. Rules live only on the server. TODO: add validation commands (token check) to `.ai/agentic.config.json` once the app code exists. |
| Tests | TODO — expected `test/` with a cabal `test-suite` | Every rule change carries a regression test; prefer property tests for move legality where practical. |
| Specs and design | `.ai/specs/`, `SDLC.md` | Specs are named `{YYYY-MM-DD}-{kebab-case-title}.md`. |
| Pipeline / process | `SDLC.md`, `.ai/agentic.config.json`, `.ai/trackers/github.md`, `.ai/browsers/agent-browser.md` | Change the config and `SDLC.md` together; re-run `om-setup-agent-pipeline` when the toolchain changes. |
| CI | `.github/workflows/ci.yml`, `.github/scripts/` | Two routes: a docs-only change (Markdown, `docs/`, `.ai/specs/`, screenshots) runs only the light `docs` job; any other change also runs the full gate (`haskell`: the validation commands below; `web`: frontend checks). Branch protection requires `ci-ok`. Change the docs path list in `classify-changes.sh` and `SDLC.md` together. |

## Validation commands

Run in order; any non-zero exit fails the gate:

1. `cabal build all`
2. `cabal test all`

The Haskell toolchain (`ghc`, `cabal`) must be installed (e.g. via `ghcup`). Frontend commands
will be added when its stack is chosen.

## Related documents

- `SDLC.md` — ticket flow, labels, QA gate, claim protocol
- `CODE_REVIEW.md` — review rules applied by `om-code-review`
- `BACKWARD_COMPATIBILITY.md` — protected contract surfaces
- `.ai/agentic.config.json` — pipeline configuration read by every skill
