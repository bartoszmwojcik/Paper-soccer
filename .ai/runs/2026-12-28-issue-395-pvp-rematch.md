# Execution plan — rematch after a person-vs-person game (#395)

Source doc: .ai/specs/2026-12-24-person-vs-person.md (addendum "Rematch", #395)
Issue: #395

## Goal

After a finished person-vs-person game either player can propose the next game ("Rewanż" /
"Rematch"); the other accepts or declines on their own result screen without reloading, and on
agreement both browsers move to the new game, with the same board and nicknames.

## Scope

- `src/PaperSoccer/Pvp.hs`: the pure rematch state and rules (propose, accept, decline,
  withdraw, lapse after 10 min), the new game, the additive `rematch` field.
- `src/PaperSoccer/Api.hs`: three error codes (`game-not-over` reused as a code, `no-rematch`,
  `no-proposal`).
- `src/PaperSoccer/Server.hs` › `pvpApi`: `POST /pvp/{id}/rematch` and
  `POST /pvp/{id}/rematch/cancel`; the new game is created under the finished game's lock.
- `web/` (PvP result screen only), `test/`, `docs/api.md`, the spec addendum, `web/README.md`,
  `CHANGELOG.md`.

## Non-goals

- A best-of-N series or a running score; changing the size or nickname; bot games; the history
  screen (sibling task #396).

## Risks

- Seat tokens: the new tokens go only to each seat's own `POST …/rematch`; tests check no GET
  answer carries them.
- Concurrency: two proposals at once → one game (the finished game's lock); tested with two
  threads, 20 rounds.

## Implementation Plan

### Phase 1: Server

1.1 Pure rules and JSON in `Pvp.hs`, error codes in `Api.hs`.
1.2 Routes and atomic creation in `Server.hs`; the finished game kept from the store limit.
1.3 Tests: `PvpSpec` (rematch group), `ApiSpec` (additive wire format), `AccountSpec` (E54 marks).

### Phase 2: Client

2.1 `web/api.js`, `web/strings.js` (PL/EN), `web/index.html` and `web/app.js`: the controls on
    the result screen, polling on `pvp-result`, moving to the new game.
2.2 `test/web/mock-server.mjs` and `test/web/ui.test.mjs` (two pages, desktop and 390 px).

### Phase 3: Docs

3.1 Spec addendum, `docs/api.md`, `web/README.md`, `CHANGELOG.md`.

## Progress

PR: #397

> Convention: `- [ ]` pending, `- [x]` done. Append ` — <commit sha>` when a step lands. Do not rename step titles.

### Phase 1: Server

- [x] 1.1 Pure rules and JSON in Pvp.hs, error codes in Api.hs — 2ee6db3
- [x] 1.2 Routes and atomic creation in Server.hs — 2ee6db3
- [x] 1.3 Server tests — 2ee6db3

### Phase 2: Client

- [x] 2.1 Result-screen controls and polling — f32ebc1
- [x] 2.2 Mock server and UI tests — f32ebc1

### Phase 3: Docs

- [x] 3.1 Spec addendum, api.md, web/README.md, CHANGELOG.md — e3376a3
