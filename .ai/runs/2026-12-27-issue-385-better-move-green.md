# Execution plan: the trainer's better move on the board (#385)

Source doc: .ai/specs/2026-12-26-training-mode.md (Addendum: the trainer's proposal, E63)
Issue: #385

## Goal

In a training game, pressing the arrows of "Lepszy był: …" / "Bot powinien był: …" in the last-move box shows that better move on the board, in the trainer's green pen, in place of the played move(s), until the player goes back.

## Scope

- `web/app.js`: the "better view" state beside the trainer's proposal (cut the board at the move, draw `Board.proposal`, no targets, ways back).
- `web/strings.js` (PL/EN), `web/app.css`.
- `test/web/ui.test.mjs`: a UI test against the stub engine.
- The spec addendum: amend the E63 "After a move" rule and the training-game delta.

**Non-goals:** reviews (E62 already covers own moves), playing the move, showing replies, any server or API change.

## Implementation Plan

### Phase 1: The better view

1.1 State, cut and drawing in `web/app.js`; the toggle in the last-move box; strings and CSS.
1.2 UI test `betterView` in `test/web/ui.test.mjs`.

### Phase 2: Docs

2.1 Spec addendum amended.

## Risks

- `shown.passes` is the live game state: the cut must happen at render time, never by mutating `shown` (unlike a review's proposal).
- Trainer events redraw only the trainer parts: a view that lapses must redraw the board whole.

## Progress

PR: #386

> Convention: `- [ ]` pending, `- [x]` done. Append ` — <commit sha>` when a step lands. Do not rename step titles.

### Phase 1: The better view

- [x] 1.1 State, cut and drawing; toggle; strings and CSS — d6b7f26, 61b791f
- [x] 1.2 UI test — d6b7f26

### Phase 2: Docs

- [x] 2.1 Spec addendum amended — fc51f09
