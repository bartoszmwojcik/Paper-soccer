# Backward compatibility — Paper-soccer

Review skills check changes against this file, and implementation skills warn when a change
breaks it.

## Current state

As of 2026-11-27 the first surface exists: the game API between the server and the
frontend (`docs/api.md`). There is no stored data. While the project is pre-release (no tagged
version and no deployed instance), breaking changes are allowed, but a PR that makes one still
says so in its body.

## Surfaces to protect once they exist

Add each surface to the table when it lands, then remove it from this list.

- **Persisted data**: saved games and any database schema, plus the move-notation format if
  one is introduced.
- **Haskell library API**: modules exported by the engine package, if other packages or
  executables depend on them.
- **Game rules as implemented**: once games are stored or played online, a rule change
  that alters the outcome of an existing game.
- **CLI flags / config files** of the server executable.

| Surface | Breaking change means | Required path |
|---|---|---|
| Backend ↔ frontend wire format: `/api/v1` endpoints and the JSON shapes in `docs/api.md` (Config, NewGame, Game, Result, Error) | removing or renaming an endpoint, field or enum value (`kind`, `code`, `reason`, `turn`), changing a field's type or meaning, or changing the coordinate convention | Pre-release: allowed, stated in the PR body, with `docs/api.md`, `test/ApiSpec.hs` and `web/` changed together. After the first release: the default path below, and a new `/api/v2` for a change that cannot be made additive. |

## Default required path (after the first release)

- Wire format: add fields only; removing or renaming a field needs a deprecation period
  in which both shapes are accepted, plus a note in the PR.
- Persisted data: every schema or format change ships with a migration that is tested both up
  and down.
- Library API: removing or changing an export requires a major version bump in the `.cabal` file.
