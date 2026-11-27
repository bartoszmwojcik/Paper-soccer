# Throwaway prototype of the squared-notebook look for the Paper Soccer board

- Date: 2026-11-27
- Category: feature
- Priority signal: medium — the visual direction gates the frontend work, but no frontend exists yet
- Risk signal: low — a throwaway static page under `.ai/prototypes/`; no product code, no contract
- Routing: Next: om-auto-create-pr "Build a throwaway one-page prototype of the squared-notebook look for the Paper Soccer board in .ai/prototypes/notebook-look/ — brief: .ai/specs/briefs/2026-11-27-notebook-look-prototype.md"

## Problem

The owner has chosen a visual direction for the Paper Soccer web app: a squared school notebook, with hand-drawn blue and red pen lines and the notebook look across the whole page. The choice rests on the owner's taste, not on user evidence. It is deliberately a third look, different from the owner's earlier Pylos (cold steel, 3D metal) and Gomoku (warm wood and yellowed parchment) apps. The riskiest assumption is untested: whether hand-drawn lines on a pale grid stay readable on a phone. Paper soccer depends on seeing exactly which grid points are occupied and where a bounce happened, so wobbly strokes could make the game unplayable. A spec cannot settle that. Seeing a rendered board at phone width can.

## Agreed direction

Build a **throwaway, static, single-page prototype** that renders a partly played game in the chosen look, so the owner can judge it on a desktop and on a phone. It is a visual experiment with no engine and no backend. The design tokens / visual-design spec comes later, together with the frontend framework choice (still TODO in `AGENTS.md`).

What the prototype must show:

- A 10×8 board (R05: 10 long, goal to goal; 8 wide; goals 2 segments wide on the short sides) drawn on school squared-notebook paper.
- A hard-coded, partly played game: about 30 passes, at least one bounce along a board side and one in a corner, and the ball's current position clearly marked.
- Blue pen for the **first** player's passes and red pen for the **second** player's. The colour follows move order, not human or bot (who moves first is still open, Q04 in the product brief).
- Hand-drawn strokes whose wobble is **seeded and stable**: the same line looks the same after every redraw or resize.
- A notebook look across the whole page: a handwritten heading, a move list written in the page margin, and sticky-note or doodle-style buttons. The buttons are inert.
- A light theme (default) and a dimmed dark theme with a toggle. The dark theme dims the paper, it does not invert it.
- A language toggle for Polish and English UI text. The handwritten font must render ą ę ć ł ń ó ś ź ż.
- Phone width (about 360–390 px) and desktop width, both checked in a browser with screenshots as evidence.

Rejected alternatives:

- Chalk on a slate, blueprint, a transit-map minimal look, a two-ink risograph print, and a pitch/broadcast look were all rejected in favour of the notebook.
- Light-only and "dark desk with a paper board" lost to light plus dimmed dark.
- Engineering-pad paper and reusing Gomoku's parchment lost to the school notebook.
- Clean ink lines lost to hand-drawn strokes.
- A board-only notebook with flat panels around it lost to the whole page as a notebook.
- A full token spec now was rejected because it is premature: no framework, no engine, no UI yet.
- Parking the direction as an issue lost to testing it now.
- "Build nothing yet" was not chosen. The owner wants the direction validated while it is fresh.

## Resolved unknowns

| Question | Answer (from the conversation) |
|----------|--------------------------------|
| Visual direction | Squared school notebook (direction A of six considered) |
| Light / dark | Light default plus a dimmed dark theme (paper dimmed, not inverted, as in Gomoku) |
| Paper | Bright white, pale blue-grey 5 mm grid, red margin line |
| Pens | Blue ballpoint for the first player, red ballpoint for the second |
| Stroke | Hand-drawn, wobbly (in the style of Rough.js / Excalidraw), seeded so it stays stable |
| Reach of the notebook look | The whole page: handwritten headings, move list in the margin, sticky-note or doodle buttons |
| UI languages | Polish and English from the start |
| Next step | Throwaway prototype first; the token spec comes later, with the frontend framework choice |

Deliberate exceptions to the owner's earlier style rules. Do not "fix" these back:

- The rule "material board, flat chrome around it" is broken on purpose: the notebook look covers the whole page.
- Red is a player's pen, so errors and warnings must use another colour, or never rely on colour alone. The red margin line must be lighter or paler than the red pen.

Rules carried over from the owner's earlier apps:

- Colour is never the only way a state is shown. Each pen also needs a cue that is not colour, such as a slightly different stroke or a pen-tip marker. This is for colour-blind players.
- One accent colour is kept for the single main action.
- The game explains itself (a move list, a result that names the rule).
- Respect reduced-motion settings.

## What the owner judges from the prototype

1. On a phone, can you always tell which grid points are occupied and which segments exist?
2. Are the bounces readable?
3. Does the dimmed dark theme look muddy?
4. Can you tell the two pens apart without relying on colour?
5. Does the handwritten move list stay readable at phone size, in both languages?

## Non-goals

- No game engine, no move input, no backend or API calls. The game is hard-coded data.
- No frontend framework choice. Plain HTML, CSS and JS is fine, and a pinned CDN library such as Rough.js is allowed.
- No final design tokens or design-system documentation.
- No 8×8 board variant, bot-level picker or result screen beyond static placeholders.
- No change to the product brief, `AGENTS.md` or application code.

## Affected areas (if known)

- New folder `.ai/prototypes/notebook-look/` (`paths.prototypes`); the earlier precedent is Pylos's `.ai/prototypes/viewer-3d/`.
