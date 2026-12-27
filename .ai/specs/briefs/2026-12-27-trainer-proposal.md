# Training mode: the trainer's move in place of the player's move

- Date: 2026-12-27
- Category: feature
- Priority signal: low to medium. The owner asked for it (D53). It extends the training mode that has just shipped (#367, #368). No other player has asked for it.
- Risk signal: low. The change is in `web/` only: no server, wire-format, saved-format or engine change, and the trainer already computes the move it needs. It does touch the trainer's queue: asking for a proposal in a review puts that position first.
- Routing: Next: om-auto-write-spec "Addendum to .ai/specs/2026-12-26-training-mode.md: the trainer's proposal in the review of an own game (in place of a played move); the training-game half waits for Q30 and Q32 — brief: .ai/specs/briefs/2026-12-27-trainer-proposal.md"

## Problem

The owner, playing against the trainer or reviewing a game, wants to see the trainer's best move "instead of my move". The move is drawn as a proposal that looks different from the player's moves, and stays until the player goes on to make their own move. The owner's words were: "grając z trenerem albo przeglądając partię, chcę mieć możliwość zamiast mojego ruchu pokazanie najlepszej propozycji od trenera. to co on pokaże widzę jako propozycja, czyli inaczej niż mój ruch, i jest widoczne dopóki nie pójdę dalej czyli chcę zrobić mój ruch." (interview note `.ai/specs/research/interviews/2026-12-27-owner-trainer-proposal.md`).

The owner described no case where the proposal was missing, and did not say why the current trainer falls short. They asked the agent to proceed on its own assumptions. Everything in this brief beyond D53 is therefore the agent's proposal.

What the shipped training mode does today (`web/app.js` `renderTrainer`, `renderTrainerLast`, `trainerAt`; `web/board.js` `line`; `web/replay.js`, read 2026-12-27):

- **The engine's line.** With "Pokaż linię" on (the default), the board shows the engine's move and up to 4 replies, as dashed passes in each side's pen. They start from the position on the board, and only when the board stands on a move boundary.
  - The first move is drawn at full opacity, with a dashed ring where the ball stops. The replies are drawn at 0.7.
  - The line disappears with the player's first pass.
  - **So in a training game, at the player's turn, the trainer's best move is already drawn, set apart from the player's pens, until the player moves.**
- **After the player's move in a training game,** "Lepszy był: …" gives the engine's move as arrows under the board, not on it. It appears only when the verdict says the move was not the engine's.
- **In a review,** selecting a move shows the position after that move, and the line starts from there. The trainer's alternative to the played move appears only when the player steps back one move, and nothing on the board links it to the move that was played.

The new part is therefore the review: putting the trainer's move where the played move was. In a training game, the request may already be met, or the owner may have meant something after their move (Q30, Q32).

Evidence of need is the owner's own wish only. The product brief's A12 (players want to review games to improve) and A14 (the proposal helps more than the line) are untested.

## Agreed direction

Decided by the owner (D53): in a training game and in the review of a game, the player can ask to see the trainer's best move in place of their own. It is shown as a proposal, looking different from the player's moves, until the player goes on to make their move.

Proposed by the agent, for the spec to confirm (product brief, Key flows › Trainer's proposal):

- **A button.** "Propozycja trenera" / "Trainer's move" sits beside "Pokaż linię" whenever the trainer is on.
- **Review of an own game: ready for the addendum.**
  - **What it shows:** on one of the player's own moves, the board shows the position before that move. The played move is hidden and the trainer's best complete move is drawn in its place.
  - **The move list** keeps that move selected.
  - **Removing it:** stepping to another move, or pressing the button again, removes the proposal.
  - **When the player played the engine's move,** the proposal equals the played move, and the screen says so.
- **Training game: waits for Q30 and Q32.** At the player's turn, the button would draw the trainer's best complete move from the current position, and the player's first pass would remove it. The only differences from today's line are that the move is asked for and that the replies are dropped.
- **What the proposal is.** The best complete move, with all its passes and without the replies of the line.
  - It comes from the evaluation the trainer already has: the first move of the line of the position before the move.
  - It carries the depth label (`20k`, `200k`, `1M`, `✓ dowód`) and redraws in place when a deeper rung finishes.
  - Until the position has an evaluation, the button says the analysis is running. In a review, asking for the proposal puts that position first in the queue (`tr.t.look`).
- **Its look.** A style of its own, picked from the design system. It is not the dashed pen of the line or of a random opening, so it never reads as a played move or as the line.
- **Accessibility.** The board drawing has a text equivalent ("Propozycja trenera: ↗↗…"), built like the "Lepszy był" arrows.
- **Unchanged.** "Pokaż linię", "Lepszy był: …" and the verdicts stay as they are.
- **Advisory only.** The proposal never draws, plays or sends a pass (R22, proposal). There is no "play it" button and no limit or count of how often it is used (N16, proposal).

Alternatives considered:

- **Building nothing, and telling the owner that the line already shows the move at their turn.** This covers the game half but not the review half.
- **Drawing "Lepszy był" on the board after the player's move in a game.** This is open as Q32. It may be what the owner meant.
- **Changing the line itself,** for example by drawing only its first move. Rejected: it would take the replies away from players who use them.

## Resolved unknowns

| Question | Answer |
|----------|--------|
| What the owner decided | D53, the owner's sentence only. Every other row is an agent proposal, because the owner asked the agent to proceed without confirmation (2026-12-27). |
| Where it appears | In the review of an own game, which is the only replay with a trainer today (agent's reading of "przeglądając partię", Q33). In a training game it waits for Q30 and Q32. |
| What "until I go on" means | Game: until the player's first pass. Review: until the player steps to another move (agent's reading). |
| Best move or the whole line | The best complete move only, with no replies (agent's reading of "the best proposal"). |
| Whose moves, in a review | The player's own (agent's reading of "my move", Q31). |
| Server, API, engine | Unchanged. The proposal uses evaluations the browser already computes. |

## Open questions

- **Q30 (owner; blocks the training-game half):** how should the proposal differ from the line that is already drawn at the player's turn?
- **Q31 (owner; the addendum proposes):** in a review, does it also cover the bot's moves?
- **Q32 (owner; blocks the training-game half):** in a training game, after the player's move, should the proposal be drawn in place of the move just played, as a drawn "Lepszy był"?
- **Q33 (owner; not blocking):** should it also work in replays that have no trainer today, such as bot matches or the admin view?

## Non-goals

- Server, wire-format, saved-format, CLI or engine changes, and changes to the wasm exports.
- Playing the proposal for the player, and limiting or counting how often it is asked for (N16).
- Changes to the line, the verdicts, "Lepszy był", or the trainer's ladder and device cap.
- A trainer in replays that have none today (Q33).

## Affected areas (if known)

- **`web/app.js`:**
  - the button, and its state in the review and the training game;
  - hiding the played move in a review while the proposal is shown;
  - `tr.t.look` when the player asks for a proposal.
- **`web/board.js`:** a proposal layer, beside `line`, with its own style.
- **`web/strings.js`:** strings in Polish and English. **`web/tokens.json`/`tokens.css`:** possibly a token for the proposal's style.
- **`web/index.html`:** the button in the trainer bar.
- **Tests:** `node web/check.mjs`, and the UI test `test/web/ui.test.mjs` with the mock server and `test/web/stub-engine.mjs`.
- **Spec:** an addendum to `.ai/specs/2026-12-26-training-mode.md`; the capability `.ai/specs/capabilities/training-review.md` (already archived) gains the new requirement.
- **Product brief:** D53, R22, N16, A14, Q30–Q33 (`.ai/specs/product-brief.md`, refreshed 2026-12-27).
