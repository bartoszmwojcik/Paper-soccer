# Confirm the move and take back a pass (#440), with the turn clock (#441)

Status: implemented on `agent/issue-444-perform-issues` (issue #444). Owner's request, 2026-12-31.

## Decision

The owner's #440 replaces N04 for the passes of a player's own move that are **not yet confirmed**
(product brief D62). A confirmed move stays final, except in a training game (D52). Both people in a
game have the same right. Out of scope: taking back a confirmed move, asking the opponent, bot-vs-bot
matches and the rules.

## Behaviour

- Every pass a person makes is **held** (`hold: true`): the server keeps it apart from the confirmed
  passes (`PaperSoccer.Pending`). A held bounce needs no confirmation; the player makes the next pass.
- A held pass that **ends the move** (also a goal, an own goal or no way out) waits for
  `POST …/confirm`. Until then no other pass is accepted (`409 move-not-confirmed`), the bot does not
  answer and the opponent does not see the turn change.
- `POST …/passes/undo` takes back the last held pass. Both endpoints take an optional
  `{"pending": n}`; a stale count is `409 pending-changed`, none held `409 nothing-pending`,
  confirming an unfinished move `409 move-not-finished`.
- An older client that sends no `hold` gets the old behaviour: the pass is final at once (it first
  confirms any held passes of that player).
- The opponent sees held passes as `pending` (drawn provisional, dashed and faded, not by colour alone);
  a pass that was taken back disappears and the page says so.

## Time

- With a turn limit (person vs person, tournament games), a finished held move confirms itself after
  **one minute** (`confirmSeconds = 60`), never later than the turn deadline. A take-back followed by a
  new finishing pass starts a new minute, still within the turn. Without a limit (bot, series,
  training) a held move waits for the player.
- A held bounce restarts the PvP turn clock only when it reaches further than any earlier held pass
  of that move (`pnReach`), so take-back and redo cannot extend the turn.
- A tournament game against a bot now carries `now`, `turnDeadline` and `confirmDeadline` (additive)
  and is checked on every request and every 5 s (T8 is unchanged: 10 minutes, then lost).

## Client

- Under the board, in one place: "Zatwierdź ruch" (main, focused when the move waits) and
  "Cofnij podanie", with a `role="status"` line. A tap on the ball confirms, but not within 500 ms
  of the pass, so a fast double tap does not confirm by accident. Backspace or Ctrl/Cmd+Z takes back.
  An own goal is named before confirming.
- The turn clock (#441): "⏱ 7:42" sticky at the top of the board column, shown to both sides once
  8:00 or less is left (after 2 minutes of the turn); the confirmation countdown shows at once; the
  last minute shows ⚠ and an outline. Screen readers hear it once when it appears and at the last
  minute (`#turn-clock-said`), not every second.

## Acceptance

`test/ApiSpec.hs` and `test/PvpSpec.hs` ("held passes (#440)"), `test/LeagueSpec.hs` (the tournament
bot clock and self-confirm), `test/web/ui.test.mjs` (`heldBot`, `heldPvp`, the clock in PvP and in a
tournament bot game), `scripts/check.sh haskell` and `scripts/check.sh web`.
