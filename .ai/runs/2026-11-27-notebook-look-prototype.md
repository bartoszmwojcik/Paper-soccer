# Execution plan — notebook-look prototype

- Date: 2026-11-27
- Brief: `.ai/specs/briefs/2026-11-27-notebook-look-prototype.md` (from `om-brainstorm`)
- Branch: `feat/notebook-look-prototype`

## Goal

A throwaway, static, single-page prototype in `.ai/prototypes/notebook-look/` that shows the owner a partly played 10×8 Paper Soccer game in the chosen squared-notebook look. The owner should be able to judge it on a phone and on a desktop.

## Scope

- Plain HTML, CSS and JS with no build step. The Rough.js library is loaded from a pinned CDN for the hand-drawn strokes, and a handwritten Google font that covers Polish diacritics.
- The game is hard-coded data. A small Node check script checks the data against the house rules R02, R03 and R05, so the board never shows an impossible game.
- Light (default) and dimmed-dark themes, a Polish and English language toggle, and a move list written in the page margin.
- Inert sticky-note buttons.
- Screenshots at phone and desktop width as evidence.

## Resolved unknowns (from the brief)

| Question | Answer |
|---|---|
| Direction | Squared school notebook |
| Light / dark | Light default plus dimmed dark (the paper is dimmed, not inverted) |
| Paper | Bright white, pale blue-grey grid, red margin line |
| Pens | Blue for the first player, red for the second |
| Stroke | Hand-drawn, seeded, stable |
| Notebook reach | The whole page |
| Languages | Polish and English |

Exceptions the brief records on purpose:

- The notebook covers the whole page.
- Errors are never red-only.
- The red margin line is paler than the red pen.
- Each pen has a cue that is not colour: blue is a single line and red a double line, on the board and in the move list.

## Non-goals

- No engine, move input, backend or API.
- No framework choice and no final tokens.
- No 8×8 board variant and no bot-level picker.
- No changes to the product brief, `AGENTS.md` or app code.

## Implementation Plan

### Phase 1: Plan

- 1.1 Commit the execution plan and the brief.

### Phase 2: Prototype

- 2.1 Write the game data and a rule check (`rules.js`, `game.js`, `check-game.js`).
- 2.2 Build the page, styles, themes and languages (`index.html`, `notebook.css`, `app.js`, `README.md`).

### Phase 3: Verification

- 3.1 Take browser screenshots at phone and desktop width, light and dark, in Polish and English.

## Risks

- The repository's validation gate (`cabal build all`, `cabal test all`) is not applicable: there is no Haskell package yet, and `cabal` is not installed on this machine. The prototype is checked with `node check-game.js` and browser screenshots instead.
- CDN fonts and scripts need network access when the page is opened. If they fail to load, the page falls back to system fonts and straight lines.

## Progress

PR: #3

> Convention: `- [ ]` pending, `- [x]` done. Append ` — <commit sha>` when a step lands. Do not rename step titles.

### Phase 1: Plan

- [x] 1.1 Commit the execution plan and the brief — 99e1c75

### Phase 2: Prototype

- [x] 2.1 Write the game data and a rule check — e176569
- [x] 2.2 Build the page, styles, themes and languages — 5c34b91

### Phase 3: Verification

- [x] 3.1 Take browser screenshots at phone and desktop width, light and dark, in Polish and English — evidence on branch qa-evidence-pr-3 (no code commit)
