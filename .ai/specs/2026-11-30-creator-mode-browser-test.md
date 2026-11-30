# A browser test for creator mode and the bot-vs-bot match screen

Extends: `.ai/specs/2026-11-29-creator-mode-bot-catalogue.md` (U2–U4, the start screen's creator sections and the match screen)
Issue: #90 (follow-up from the QA run on #88)
Status: autonomous spec (om-auto-write-spec defaults below, open for override).

## 📝 TLDR

#88 shipped creator mode and the match screen, verified only by hand. Add one dependency-free browser test, `test/web/ui.test.mjs`, that drives headless Chrome against `test/web/mock-server.mjs` (once plain, once `--creator --seed 1`) and checks the start screen, a creator game and a full bot-vs-bot match. `node web/check.mjs` runs it, so CI runs it with no workflow change. No npm package, no build step, no runtime CDN, no change to `web/` app code.

## 📝 Problem Statement

- The repository's only frontend gate, `node web/check.mjs`, checks sources (syntax, references, tokens, strings); it never loads the page.
- A regression in the start screen (creator sections leaking into the default mode, a catalogue id not reaching the game) or in the match controls (Krok, Odtwarzaj/Pauza, Nowy mecz) would pass CI.
- ADR 0001 rules out a framework and a build step; the project has no `package.json`, so Playwright or Puppeteer would be the first npm dependency.

## 📝 Proposed Solution

One Node script, `test/web/ui.test.mjs`:

1. Finds a Chrome binary: `CHROME_BIN`, then `google-chrome`/`chromium` on `PATH`, then the Chrome for Testing cached by `agent-browser` (`~/.agent-browser/browsers/chrome-*`). None → prints `skipped …` and exits 0; `--require`, `UI_TEST_REQUIRE=1` or `CI=true` (set by GitHub Actions) makes that a failure, and a `CHROME_BIN` naming no file always fails.
2. Starts the mock twice with `--port 0` (the mock now prints the port it actually bound) — plain and `--creator --seed 1`.
3. Launches Chrome headless with `--remote-debugging-pipe` and speaks the DevTools protocol over fds 3/4 (NUL-delimited JSON): works on Node 18+ with no WebSocket client.
4. Clicks with real `Input.dispatchMouseEvent` at the element's centre after checking it is enabled and on top (`elementFromPoint`), so a hidden or covered control fails.
5. Loads pages with `?lang=pl&still=1` (no animation waits) and asserts:
   - **default**: exactly five `#levels` radios; no catalogue radios; `#creator-game` and `#creator-match` not rendered and their headings absent from `body.innerText`;
   - **creator start**: the five levels plus both creator regions; picking `ab-trap:4` checks it;
   - **creator game**: starting it shows the game screen whose subtitle and legend name `ab-trap:4`;
   - **match** `ab-trap:4` vs `ab:3`, 8 × 8: fresh match has 0 moves and enabled controls; one Krok → exactly one move; Odtwarzaj → Krok and Nowy mecz disabled, button reads "Pauza" with `aria-pressed=true`; Pauza → back to "Odtwarzaj", and once the move in progress is drawn, Krok and Nowy mecz are enabled and the list has exactly 2 moves; the same match reopened without `still=1` at "wolno": in a pause between moves while playing Krok stays disabled, and Pauza enables it; Odtwarzaj to the end → result card, Krok and Odtwarzaj disabled, "Ziarno" a non-negative safe integer; Nowy mecz → empty move list, Krok and Odtwarzaj enabled;
   - no uncaught page exception during the run.
6. Stops both mocks and Chrome and removes the temp profile in a `finally`/exit handler.

`web/check.mjs` gains a `ui` check that runs the script (skip note when it skips; `--no-ui` leaves it out). `--shots <dir>` saves a PNG per scenario for QA evidence.

## 📝 Architecture

| File | Change |
|---|---|
| `test/web/ui.test.mjs` | new — the test and its ~80-line CDP pipe client |
| `test/web/mock-server.mjs` | `--port 0` support: the startup line prints `server.address().port` |
| `web/check.mjs` | new `ui` check, `--no-ui` flag, `note` lines |
| `web/README.md` | "Browser test" section |

No change to `web/` app code, `docs/api.md`, Haskell sources or `.github/workflows/ci.yml` (the `web` job already runs `node web/check.mjs`; `ubuntu-latest` ships Google Chrome).

## 📝 Edge Cases & Failure Scenarios

- **Play/pause timing**: with `still=1` a match can advance several moves in milliseconds. The Odtwarzaj → read → Pauza → read sequence runs as one in-page task (`button.click()`), so the read states are exactly those after each click; the rest uses real mouse clicks.
- **"Nowy mecz disabled while playing"**: in `app.js` it is `disabled = busy`, i.e. disabled while a `next` is out or being drawn, not during the pause between moves. The test asserts the deterministic part (right after Odtwarzaj, while the first move is out). See assumption 3.
- **Long temp paths**: Chrome aborts when its singleton socket path exceeds 108 bytes; the profile goes under `/tmp` when `$TMPDIR` is long.
- **Sandbox**: CI hosts often block user namespaces; Chrome runs with `--no-sandbox` (local mock pages only).
- **Hangs**: every wait has a 15 s limit and every DevTools call 30 s; `check.mjs` gives the script 180 s.

## 📝 Risks & Impact Review

- Adds ~5 s to `node web/check.mjs` where Chrome exists. Low.
- A machine without Chrome silently skips; CI has Chrome, and `--require` exists for anyone who wants it strict.
- The mock is not the engine: this test covers the UI wiring, not bot strength or the real server's match errors (#89).

## Resolved assumptions (autonomous defaults)

| # | Question | Default | Rationale |
|---|---|---|---|
| 1 | Runner: Playwright/Puppeteer or own CDP client? | Own ~80-line CDP client over `--remote-debugging-pipe` | No npm dependency or `package.json` (ADR 0001); works on Node 18+ |
| 2 | Wire into `check.mjs` or a separate CI step? | `check.mjs` runs it; skip without Chrome | Issue asks to fit `node web/check.mjs`; no CI workflow change needed |
| 3 | "Odtwarzaj disables Nowy mecz" — for the whole play or while a move is out? | Assert today's behaviour: disabled while a move is out (`busy`), right after the click | Smallest scope; changing `app.js` is a product decision outside this issue |
| 4 | Real-server replay check (seed → same move list) from the QA note? | Deferred | Needs the Haskell server in the test; the issue's acceptance criteria name only the mock |
| 5 | Language | Polish (`lang=pl`), the default UI | Matches the issue's wording ("Krok", "Odtwarzaj", …) |

## 📋 Implementation Plan

### Phase 1 — the test (one PR)

1. `test/web/mock-server.mjs`: print the bound port so `--port 0` is usable.
2. `test/web/ui.test.mjs`: Chrome discovery, mock start/stop, CDP pipe client, the scenarios above, `--shots`, `--require`.
3. `web/check.mjs`: the `ui` check and `--no-ui`.
4. `web/README.md`: the "Browser test" section.
5. Verify: `node test/web/ui.test.mjs` passes; a mutation in `app.js` (Nowy mecz never disabled; creator match region always shown) makes it fail; `cabal build all`, `cabal test all`, `node web/check.mjs` green.
