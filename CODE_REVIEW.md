# Code review rules — Paper-soccer

Applied automatically by `om-code-review` (and so by `om-auto-review-pr`) in addition to its
built-in checklist. The repository has no application code yet, so these rules come from the
planned stack (Haskell backend, lightweight frontend still to be chosen). Tighten them once
real conventions exist.

## Review priorities

1. **Rule correctness.** The game engine is the product. Check every change to move
   legality, ball bouncing (a ball that lands on a visited point or an edge moves again), goal
   detection, and the blocked or no-legal-move outcome against the rules, and give it a test.
2. **Contracts.** Changes to anything the frontend or saved data depend on follow
   `BACKWARD_COMPATIBILITY.md`.
3. **Security.** Once there is a server: validate every client-sent move on the server and
   never trust the client's board state; check that a player can move only in their own
   game and only on their turn.
4. **Maintainability.** Small, total functions with clear types.

## Haskell-specific checks

- No partial functions (`head`, `tail`, `fromJust`, `!!`, incomplete pattern matches) in
  engine code; use total alternatives or `NonEmpty`/`Maybe`.
- Keep game logic pure; `IO` stays at the edges (server, persistence).
- Model the domain in types (points, directions, players, game outcome) rather than raw
  `Int`/`Bool` where it prevents illegal states.
- Compile without new warnings under `-Wall`. TODO: enable `-Werror` in CI once the package exists.
- New dependencies go in the `.cabal` file with version bounds, and must be justified in the PR.
- TODO: adopt a formatter (`fourmolu`/`ormolu`) and `hlint`, then add them to the
  validation gate.

## Frontend checks

TODO: add once the frontend technology is chosen. The baseline: the UI renders the state the
engine returns and keeps no rules of its own. A user-facing change carries `needs-qa`.

## Tests

- Bug fixes include a regression test that fails before the fix.
- Rule changes include unit tests and, where practical, property tests (e.g. "a legal
  move never reuses a drawn segment").

## Severity guidance

- **Blocker** — wrong game outcome, an illegal move the engine accepts, a crash in engine
  code, a security hole, a contract break without the path in `BACKWARD_COMPATIBILITY.md`,
  or a red validation gate (`cabal build all`, `cabal test all`).
- **Major** — a missing test for changed rules, a partial function in engine code, or a new
  compiler warning.
- **Minor** — naming, style, docs.
