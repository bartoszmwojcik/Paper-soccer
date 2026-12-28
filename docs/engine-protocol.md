# The browser engine's protocol (training mode)

Spec `.ai/specs/2026-12-26-training-mode.md`, ADR 0002. The page (`web/trainer.js`)
talks to one Web Worker (`web/engine/worker.mjs`), which runs the wasm reactor
(`web/engine/engine-wasm.wasm` with its JSFFI glue `web/engine/ghc_wasm_jsffi.js`,
built from `wasm/app/EngineWasm.hs`). The engine is advisory: nothing it says
changes a game. The browser holds no rules or geometry: positions travel as the
board size plus the Game's passes, as on the wire.

## Values

- **size**: the size name as on the wire, e.g. `"10x8"`.
- **passes**: a JSON array of the Game's pass objects, oldest first, from the
  empty board (`game.passes`, or a prefix of it). Only `from` and `to`
  (`{"x":…, "y":…}`) are read; other fields are ignored.
- **budget**: the node budget of the rung: `20000`, `200000` or `1000000`.
- **Eval**: the evaluation of one position from the side to move's view
  (`PaperSoccer.Grading.PositionEval` plus the line):

  ```json
  {"ok": true, "ended": false, "toMove": "first", "single": false,
   "score": 312, "chance": 0.577370, "fact": "-", "solved": false, "endIn": null,
   "top": "9f3a…16 hex digits", "nodes": 20140, "depth": 7,
   "line": [[{"x":4,"y":4},{"x":5,"y":3}], [{"x":5,"y":2}]]}
  ```

  - `chance` is the win chance of `toMove`: 1 or 0 when proven, else
    `sigmoid(score / 1000)`, printed with 6 decimals.
  - `fact` is `"W"`, `"L"` or `"-"` for `toMove`.
  - `endIn` (#380): when the result is proven, the number of complete moves of
    both sides, from this position, until the game ends under best play (the
    solver's proof, else the search's mate score; 1 for a move that scores at
    once); `null` when not proven, or for a single move whose game goes on. A
    win in `endIn` takes `ceil(endIn / 2)` moves of `toMove`. The page turns it
    into "Wygrana w N ruchach" / "Przegrana w N ruchach" from the player's seat.
  - `top` is the 64-bit hash of the position after the search's move, as 16
    lower-case hex digits (a JS number cannot hold it).
  - `line` is the engine's preferred move and up to 4 replies. Each move is the
    list of points the ball visits, the `to` of each pass in order; the first
    move starts from the ball's current point. `[]` when there is none.
  - A position where the game is over: `{"ok": true, "ended": true,
    "winner": "first" | "second"}`.
- **Verdict**: one complete move's grade at one budget, the same values as a row
  of `bot-tune grade --scheme 2 --no-ladder` (#400):

  ```json
  {"ok": true, "k": 12, "side": "first", "verdict": "inaccuracy", "exact": false,
   "before": 0.612000, "after": 0.530000, "suggested": 0.601000,
   "factBefore": "-", "factAfter": "-", "factSuggested": "-",
   "top": false, "alt": null, "only": false, "nodes": 41210, "depth": 7}
  ```

  - `k` is the complete move's number in the game from 0 (the number of
    complete moves before it). The page, not the engine, applies the early-move
    rule: when `k < 10` and `exact` is false, the page shows "—".
  - `verdict` is one of `best`, `good`, `inaccuracy`, `mistake`, `blunder`,
    `missed-win`, `lost`, `single`. `only` marks an only move.
  - `before` and `after` are the mover's win chance before and after the move.
  - `suggested` and `factSuggested` are the mover's win chance and proven result
    after the engine's move (the first move of the `before` Eval's line, the
    position whose hash is its `top`), at the same budget. For the engine's own
    move (`top`) they equal `after` and `factAfter`.
  - The grade compares like with like (scheme 2, `PaperSoccer.Grading.Scheme2`):
    the drop is `suggested − after`, never below 0, in the bands best ≤ 2%,
    good < 5%, inaccuracy < 10%, mistake < 20%, blunder from 20%. The verdicts
    from proofs come first, as before: both the position before and the one
    after proven lost, or both moves proven lost, `lost`; a proven win before
    the move or after the engine's move given up, `missed-win` (with scheme 1b's
    recheck of the position after the move); a move into a proven loss, an exact
    `blunder`. The only-move test is scheme 1b's (the search's own chance before
    the move against its best alternative).
  - `nodes` counts the before-evaluation, the alternatives search and the
    recheck, not the after-evaluation (it is the next move's before) nor the
    evaluation after the engine's move (the page passes both in). A row of
    `bot-tune grade --scheme 2` also counts the latter (and its last row the
    last position's nodes).
- **Error**: `{"ok": false, "error": "…"}` (passes that do not replay, a move
  that is not one complete move, a bad budget, …).

## Reactor exports (`EngineWasm.hs`, JSFFI, synchronous)

- `evaluate(size, passes, budget, callback)`: calls `callback` once with an Eval
  or an Error, as a JSON string. Each call is independent and deterministic (an
  empty table), equal to native `Grading.evalAt`.
- `verdict(size, passesBefore, move, before, after, best, budget, callback)`:
  `move` is the JSON array of the passes of one complete move played from
  `passesBefore`; `before` and `after` are the Eval JSON strings of the position
  before and after the move at the same budget (as returned by `evaluate`), so
  nothing is evaluated twice. `best` (#400) is the Eval of the position after
  the engine's move at the same budget: `evaluate` of `passesBefore` plus the
  passes of `before.line[0]` (each pass from the point before it, the first from
  the ball), an `ended` Eval when that move ends the game. It is `null` for the
  engine's own move; when the played move turns out to be the engine's move
  (the same position, e.g. a loop drawn the other way round) it is ignored. A
  `null` `best` for another move, or one for a position that is not the
  engine's move's (its game over or not), is an Error. The reactor finds the
  engine's move itself, among the complete moves of the position before, by
  `before.top`. It runs the alternatives search and the missed-win recheck
  itself (`Grading.verdictWith`, scheme 2) and calls `callback` once with a
  Verdict or an Error.

The JSON arguments may be passed as JSON strings or as JS values. A budget must
be between 1 and 10 000 000. `passesBefore` must end at a complete-move
boundary.

`analyse` from step 2 is removed.

## Worker messages (`web/engine/worker.mjs`)

The Worker is a module Worker. It loads the reactor once, then answers one job
at a time, in the order received.

- Worker → page, once at start: `{"ready": true}` or `{"ready": false,
  "error": "…"}` (no WebAssembly, the file is missing, the module failed).
- page → Worker: `{"id": 7, "op": "evaluate", "size": "10x8", "passes": […],
  "budget": 20000}`
- page → Worker: `{"id": 8, "op": "verdict", "size": "10x8",
  "passesBefore": […], "move": […], "before": Eval, "after": Eval,
  "best": Eval | null, "budget": 20000}` (`before`, `after` and `best` as
  objects; the Worker stringifies them)
- Worker → page: `{"id": 7, "result": Eval | Verdict | Error, "ms": 312}`
  (`ms`: the wall time of the call in the Worker).

Cancelling is terminating the Worker and starting a new one; there is no cancel
message.
