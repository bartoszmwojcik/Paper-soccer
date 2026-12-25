# E54 own history — screenshots

Taken on the mock server (`node test/web/mock-server.mjs --accounts --admin-token …`) by
`node test/web/ui.test.mjs --shots …`, which drives the Chrome for Testing that the configured
browser provider (`agent-browser`, `.ai/browsers/agent-browser.md`) caches under
`~/.agent-browser/browsers` (the `agent-browser` CLI itself is not on PATH here). 1280 × 900 unless
the name says 360 (360 × 780, mobile).

| File | Screen |
|---|---|
| `60-history-empty-unticked.png` | `#history`, empty, the box unticked: "No saved games yet." and the hint with the link to `#account` (R10) |
| `61-account-box-ticked.png` | `#account`, the box ticked and its saved note (R1) |
| `62-history-list.png` | the list: a series and a game, newest first (R8) |
| `63-history-game.png` | a game, read-only, at its final position with the replay bar (R9) |
| `64-history-series.png` | a series: its score and its games as buttons (R9) |
| `65-history-list-360.png` | the list at 360 px, in Polish |
| `66-history-series-360.png` | a series at 360 px, in Polish |
| `67-admin-accounts-history.png` | the admin Accounts tab with storeGames, historyGames, historyOpens (W4) |
| `68-history-logged-out.png` | `#history` logged out: the login prompt (R11) |

Not covered here: the browser check on the real server (spec Acceptance), which needs the backend of E54.

## Real server (accounts on), 2026-12-25

The built `paper-soccer-server` with `--data-dir`, `--admin-token-file` and `--accounts-key-file`. Two accounts were created with real TOTP codes computed from the setup key. An API check passed 16/16: tick, game A, untick, game B, tick, game C and a series gives A, C and the series only, newest first (D48). Game starts send no cookie, and opening an entry sends none either. An unmarked entry and another account's entry both answer `404`. No session, or the admin token alone, answers `401`. The admin list has `account` only on marked entries, with game B saved too. The admin row reads `storeGames: true, historyGames: 3, historyOpens: 1`. The screenshots were taken in headless Chrome with the session cookie:

| File | Screen |
|---|---|
| `70-real-history-list.png` | `#history` with a series and two resigned games |
| `71-real-history-game.png` | a game, read-only, with the replay bar |
| `72-real-history-series-360.png` | a series at 360 px, in Polish |
| `73-real-account-box.png` | `#account` with the box |
