# Backward compatibility — Paper-soccer

Review skills check changes against this file, and implementation skills warn when a change
breaks it.

## Current state

As of 2026-11-27 the repository has **no public surfaces**: no code, no API, and no stored
data. Nothing is protected yet. While the project is pre-release (no tagged version and no
deployed instance), breaking changes are allowed, but a PR that makes one still says so in
its body.

## Surfaces to protect once they exist

Add each surface to the table when it lands, then remove it from this list.

- **Backend ↔ frontend wire format**: the HTTP/WebSocket messages and the JSON shape of
  game state and moves.
- **Persisted data**: saved games and any database schema, plus the move-notation format if
  one is introduced.
- **Haskell library API**: modules exported by the engine package, if other packages or
  executables depend on them.
- **Game rules as implemented**: once games are stored or played online, a rule change
  that alters the outcome of an existing game.
- **CLI flags / config files** of the server executable.

| Surface | Breaking change means | Required path |
|---|---|---|
| _(none yet)_ | | |

## Default required path (after the first release)

- Wire format: add fields only; removing or renaming a field needs a deprecation period
  in which both shapes are accepted, plus a note in the PR.
- Persisted data: every schema or format change ships with a migration that is tested both up
  and down.
- Library API: removing or changing an export requires a major version bump in the `.cabal` file.
