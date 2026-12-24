# Backward compatibility — Paper-soccer

Review skills check changes against this file, and implementation skills warn when a change
breaks it.

## Current state

As of 2026-11-27 the first surface exists: the game API between the server and the
frontend (`docs/api.md`). Since E36 (2026-12-07) the server can save its history to disk
(`--data-dir`, the saved-entry row below). While the project is pre-release (no tagged
version and no deployed instance), breaking changes are allowed, but a PR that makes one still
says so in its body.

## Surfaces to protect once they exist

Add each surface to the table when it lands, then remove it from this list.

- **Persisted data**: any database schema, plus the move-notation format if one is
  introduced (saved entries have their row below).
- **Haskell library API**: modules exported by the engine package, if other packages or
  executables depend on them.
- **Game rules as implemented**: once games are stored or played online, a rule change
  that alters the outcome of an existing game.

| Surface | Breaking change means | Required path |
|---|---|---|
| Backend ↔ frontend wire format: `/api/v1` endpoints and the JSON shapes in `docs/api.md` (Config, NewGame, Game, Result, Error) | removing or renaming an endpoint, field or enum value (`kind`, `code`, `reason`, `turn`), changing a field's type or meaning, or changing the coordinate convention | Pre-release: allowed, stated in the PR body, with `docs/api.md`, `test/ApiSpec.hs` and `web/` changed together. After the first release: the default path below, and a new `/api/v2` for a change that cannot be made additive. |
| Creator-mode wire surfaces (E15, E16, 2026-11-29): the additive `catalogue` field of Config, catalogue ids as a NewGame `level`, and the Match resource (`/api/v1/matches`, Match and NewMatch shapes in `docs/api.md`). All appear only with `--creator`; without it the API is unchanged and the match paths answer `404` | the same as for the wire format above; also renaming a catalogue id (ids are documented in `docs/engine.md` and used in notes and `bot-tune`) | As for the wire format above. A catalogue id is removed or renamed only with `docs/engine.md`, `docs/api.md` and `test/ApiSpec.hs` changed together. |
| Series wire surfaces (E05, 2026-12-05): the Series resource (`/api/v1/series`, NewSeries and Series shapes), the creator-only MatchSeries resource (`/api/v1/match-series`), the additive `series` field of Game and Match, `opening` on Match and its passes, and the error codes `game-not-over` and `series-over` in `docs/api.md` | the same as for the wire format above; also changing what a series seed replays (the openings and the seats) | As for the wire format above. |
| Admin view wire surfaces (E36-E38, 2026-12-07, spec `.ai/specs/2026-12-07-admin-view.md`): the admin endpoints (`/api/v1/admin/session`, `/entries`, `/entries/{kind}/{id}`, `/stats`), the EntryList, EntryDetail and Stats shapes, the error code `unauthorized`, and the request headers `X-Admin-Token` and `X-Browser-Id` in `docs/api.md`. All additive: without `--admin-token-file` the admin paths answer `404`, and a client that sends neither header works as before | the same as for the wire format above; also reading the token from anywhere but the header, or letting the browser id grant anything | As for the wire format above, with `docs/api.md`, `test/HistorySpec.hs` and `web/` changed together. |
| Saved history entries (E36, 2026-12-07): the JSON document per entry under `DIR/entries/{kind}-{id}.json` written with `--data-dir`, `format` 1 (fields in the spec, H6), with times as UTC ISO 8601 with milliseconds | renaming or removing a field, changing a field's type or meaning, changing the file layout, or raising `format` without reading the older one (a file with an unknown `format` is skipped) | After the first release: every format change ships with a migration tested both ways (old files read by the new server, and the new format raised in `format`), stated in the PR body, with `test/HistorySpec.hs` covering both. |
| Person-vs-person wire surfaces (E52, 2026-12-24, spec `.ai/specs/2026-12-24-person-vs-person.md`): the PvpGame resource (`/api/v1/pvp`, `/pvp/{id}`, `/pvp/code/{code}`, `/join`, `/passes`, `/resign`; NewPvp and PvpGame shapes, the join code `code`), the result kinds `timeout` and `invite-expired`, the error codes `not-your-seat`, `not-started`, `game-taken`, `invite-expired` and the `bad-request` reason `nickname`, the request header `X-Seat-Token`, and the additive admin fields (`kind=pvp`, the list item's `players`, the pvp EntryDetail fields, and the Stats fields `totals.pvp`, `byKind.pvp`, `pvpEndings`, `averageMoves.pvp`) in `docs/api.md`. All additive: Game, Match, Series and their start requests are unchanged | the same as for the wire format above; also returning a seat token anywhere but the answer to the request that took the seat, accepting it from anywhere but the header, or changing the time limits (1 h invite, 10 min per turn) without the owner's approval (Q23) | As for the wire format above, with `docs/api.md`, `test/PvpSpec.hs`, `test/HistorySpec.hs`, `test/web/mock-server.mjs` and `web/` changed together. |
| Saved history entries, kind `pvp` (E52, 2026-12-24): `DIR/entries/pvp-{id}.json`, `format` still 1, with the fields `host`, `guest`, `hostSeat`, `guestBrowser`, `joinedAt`, `passes` (PvpGame pass shape) and `result` besides the common ones (spec, "Saved document"). It holds no seat token or other request data. No existing kind changed, so no migration was needed: a server from before E52 logs a `pvp` file as an unknown kind and skips it | as for the saved entries above; also putting a seat token, IP address or other request data in the file | As for the saved entries above. `test/HistorySpec.hs` keeps the H-PvP6 tests: files of the existing kinds byte for byte as written before E52 read and written unchanged, a `pvp` entry round-trips, and a file of an unknown kind is skipped without stopping the load. |
| CLI flags of `paper-soccer-server`: `--port N`, `--host H`, `--web DIR`, `--creator` (since E15), `--data-dir DIR` and `--admin-token-file FILE` (since E36/E37), and the `PORT` environment variable | removing or renaming a flag, changing its default (in particular turning creator mode on by default), or changing what it does | Pre-release: allowed, stated in the PR body, with `README.md` and `app/Main.hs` changed together. After the first release: keep the old flag as an alias for a deprecation period. |

## Default required path (after the first release)

- Wire format: add fields only; removing or renaming a field needs a deprecation period
  in which both shapes are accepted, plus a note in the PR.
- Persisted data: every schema or format change ships with a migration that is tested both up
  and down.
- Library API: removing or changing an export requires a major version bump in the `.cabal` file.
