# 0002. An advisory engine in the browser, compiled from the server's code

## Status

**Proposed** on 2026-12-26, for the owner to accept or reject together with the training-mode spec. Amends point 6 of ADR 0001. Evidence: `.ai/specs/research/2026-12-26-wasm-feasibility/` (training mode, step 2: passed, with the 64-bit search-key fix).

## Context

The training mode (brief `.ai/specs/briefs/2026-12-26-training-mode-grading-stability.md`) grades each move with the level-5 search, live during a game and in a review afterwards. Mikrus is too small for that analysis. Step 2 built the engine with GHC's wasm backend from the same `src/` and found that:

- at fixed node budgets it gives exactly the native results: the bench corpus checksum, the step 1b grade rows and the ladder bots' moves are identical, once the search's position keys and the bots' random tie-breaks use 64 bits on every target;
- it runs at about half of native speed on one core (0.54 on the bench corpus; 0.31 on the full grading workload);
- it runs in a Web Worker with no threads and reports each finished iteration to JavaScript.

ADR 0001, point 6, says the browser does not contain the rules, and that the server's answer is the only source of rules (R10).

## Decision (proposed)

1. **Point 6 of ADR 0001 stays for play.** Legal moves, move validation and the game's result come from the server only. The browser never decides what is legal in a game.
2. **An advisory engine may run in the browser for the training mode:** the engine and the grader, compiled to wasm from the same `src/` as the server, in a Web Worker. It only advises (verdicts, win chance, the expected line). It is never asked whether a move is legal, and the server never trusts its output.
3. **No second implementation.** The wasm module is built from the server's modules, not ported. R10 still covers one body of rule code.
4. **Identity is tested.** CI builds the wasm module and checks that it reproduces the native results at fixed node budgets: the bench checksum for the search levels, and `grade-wasm choose` for the levels the bench refuses (`ab2`, `ab4`, `ab-retreat4`, whose ties are broken at random). A mismatch fails the build, as a rule disagreement between engines does today.
5. **It is a served asset, not a CDN dependency.** The `.wasm` and its JS glue are served by our server like the other files (ADR 0001, point 4). There is no runtime dependency and no build step for `web/`: the wasm build is a separate, Haskell-side step.

## Alternatives considered

- **Analysis on mikrus:** too small for live analysis (brief). Rejected.
- **prodesk1 as an outbound worker for mikrus,** then a bigger mikrus: the fallbacks if this is rejected. They keep the browser free of engine code but add a dependency on a home machine or cost.
- **A JavaScript port of the engine:** a second copy of the rules and the search, which ADR 0001 already rejected for the rules.

## Consequences

- The analysis costs the server nothing. Speed depends on the player's device: a phone may be several times slower than the desktop core measured, so the spec sets budgets per device.
- The page downloads about 0.6–0.7 MB more (gzipped) when the training mode is opened, and only then.
- The developer and CI need the wasm toolchain (ghc-wasm-meta) in addition to GHC.
- The engine's code must stay portable to a 32-bit `Int`: anything that relies on `Int` having 64 bits breaks identity. The CI check catches it where the corpus reaches it; it is a check, not a proof, so a review of new engine code still asks about `Int` width.

## Brief ids

D02, D04, R10; the training-mode brief (2026-12-26).
