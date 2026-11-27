# Notebook-look prototype (throwaway)

A static, single-page experiment with the squared-notebook look chosen for the Paper Soccer web app. It answers one question before any design spec is written: **do hand-drawn pen lines on squared paper stay readable, especially on a phone?**

- Brief: `.ai/specs/briefs/2026-11-27-notebook-look-prototype.md`
- Plan: `.ai/runs/2026-11-27-notebook-look-prototype.md`

This is not product code. There is no engine, no move input and no backend. The game is hard-coded, and the buttons do nothing.

## Open it

Open `index.html` in a browser; a file URL works, no server needed. Rough.js and the handwritten fonts (Caveat, Patrick Hand) load from CDNs. Offline, the page falls back to straight lines and system fonts.

On a phone, serve the folder from your machine and open that address on the phone. For example, run `python3 -m http.server 8000` in this folder, then open `http://<your-computer>:8000/`. Alternatively, use the browser's device emulation.

URL parameters, useful for screenshots:

| Parameter | Values | Default |
|---|---|---|
| `lang` | `pl`, `en` | `pl` |
| `theme` | `light`, `dark` (the dimmed paper) | `light` |
| `wobble` | `0` – `2.5`, the hand-wobble amount | `1` |
| `dots=1` | marks every occupied point inside the pitch | off |
| `still=1` | skips the pen-drawing animation of the last move | off |

The dashed **Prototype only** box has the same switches, so you can compare them live.

## What it shows

- A 10×8 pitch (R05) on a taped sheet of squared paper, one paper square per board square.
- A partly played game: 22 moves, 35 passes, with bounces off earlier lines, the left side, and near the top-left corner.
- The blue pen is the first player, drawn as a single line. The red pen is the second player, drawn as a double line. The difference in line is the cue that does not rely on colour, and the move list in the margin uses the same single and double underlines.
- The last move is marked with a yellow highlighter, the ball with an inked dot and a pencil ring.
- The status explains the last move and cites the rule (R03).
- Each pen stroke has a fixed seed, so its wobble is the same after every redraw, resize and theme change.
- The pen-drawing animation is skipped when the system asks for reduced motion.

## What to judge

1. On a phone, can you always tell which grid points are occupied and which segments exist? Try different `wobble` values, and turn the occupied-point dots on and off.
2. Are the bounces readable?
3. Does the dimmed dark theme look muddy?
4. Can you tell the two pens apart without relying on colour, for example in a greyscale screenshot?
5. Does the handwritten move list stay readable at phone size, in both languages?

## Files

| File | What it does |
|---|---|
| `index.html` | Page structure |
| `notebook.css` | The look. These are prototype values, not final tokens. |
| `app.js` | Draws the board, the move list, the language and theme switches |
| `rules.js` | A minimal replay of R02/R03/R05 that keeps the sample game legal. It is not the engine. |
| `game.js` | The hard-coded game |
| `check-game.js` | `node check-game.js` replays the game and checks that it shows what the brief asks for |
