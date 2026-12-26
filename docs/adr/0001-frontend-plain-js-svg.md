# 0001. Frontend: plain JavaScript modules, SVG board, rules on the server

## Status

Accepted by the project owner on 2026-11-27. Point 6 is amended by ADR 0002 (2026-12-26): play stays server-only, and an advisory engine compiled from the server's code may run in the browser for the training mode. Based on the comparison with the Pylos viewer (its ADRs 0002 and 0023) and on the design system in `.ai/prototypes/design-system/`.

## Context

The brief (D02) asks for one responsive web app for desktop and phone, with a Haskell backend (D04). No frontend technology was chosen yet. The owner wants the frontend to be light. The game has three screens (start, game, result) and one flat board, and play is turn based against a bot.

The Pylos viewer is plain JS modules with no build step, served by the Haskell server. It is heavy only because of its 3D board (Three.js, about 690 KB), and it keeps a third copy of the rules in the browser, guarded by a perft test. Its stream of events (SSE) also needed special proxy settings in production.

## Decision

1. **Plain JavaScript ES modules, no framework and no build step.** The Haskell server serves the files, as in Pylos. Node is not needed to run the app.
2. **The board is SVG**, as in the design system prototype.
3. **Hand-drawn look with our own line wobble**, a small function in the repository. We do not use Rough.js. The wobble parameters come from the design tokens.
4. **Everything is served from our own server.** Fonts (Caveat, Patrick Hand) and any other asset are vendored as files, with no CDN or Google Fonts at runtime.
5. **Plain request and response, no SSE.** The client sends a move and receives the bot's reply, or polls while the bot thinks.
6. **Legal moves come from the server.** The browser does not contain the rules. After each pass it asks the server which points the ball may reach next, and the server also validates the move. The server's answer is the only source of rules (R10 then covers all rule code).

## Alternatives considered

- Preact, Svelte or Solid: add a build step and tooling for three screens. Rejected.
- Three.js: not needed for a flat board. Rejected.
- Rough.js (about 9 KB gzipped): gives the exact look of the prototype, but it is one more dependency. Rejected by the owner in favour of our own wobble.
- A port of the rules to JavaScript, as in Pylos: instant reaction and possible offline play, but a third copy of the rules and a perft-style test to maintain. Rejected.
- SSE or WebSocket: not needed in a turn-based game against a bot. Rejected.

## Consequences

- Small payload: the prototype is about 45 KB of JS and 17 KB of CSS before compression, plus two fonts.
- Every pass during a move costs one request. It is fast on a nearby server but can be noticeable on a slow connection. Revisit if it is felt in play; the fallback is a client-side port of the rules with an equivalence test.
- There is no offline play.
- The wire format between the browser and the server becomes a protected contract (see `BACKWARD_COMPATIBILITY.md`). The spec for the web layer defines it; this ADR does not.
- The prototype loads Rough.js and Google Fonts from CDNs. Both must be replaced when the design system moves into the app, and the result checked against the design system guide because the wobble may look slightly different.
- The design system scripts (`build-tokens.mjs`, `check-ds.mjs`) need Node on the developer's machine only.

## Brief ids

D02, D04, R10 (see also D10, Q04)
