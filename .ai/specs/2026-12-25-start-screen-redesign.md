# Start screen and invite redesign: a front page, short setup steps, a corner toolbar and one-link invites

Extends: `.ai/specs/2026-12-24-person-vs-person.md` (the waiting screen C4, the join code P11; one additive field pair on NewPvp/PvpGame), `.ai/specs/2026-12-24-login-authenticator-code.md` (the header W2: "Zaloguj się" / "Zalogowano jako … · Wyloguj"), `.ai/specs/2026-12-25-own-game-history.md` (the "Moje gry" link), `web/README.md` (query parameters, the dots setting), `docs/api.md` (§ PvpGame: NewPvp and the PvpGame object, additive), `BACKWARD_COMPATIBILITY.md` (the person-vs-person wire row)
Design authority: the owner's UX remarks of 2026-12-25 (13 points, this session) and the UX review built from them; `.ai/specs/product-brief.md` D02 (one responsive app for desktop and phone), R20 (play without an account); ADR 0001 (plain JS, SVG, no build step, no runtime CDN)
Status: written autonomously by `om-auto-write-spec` (2026-12-25). The owner chose the direction (the review's verdict "rethink the start screen; keep the notebook look") and asked for this spec. The resolved assumptions below are defaults the owner can override.

## 📝 TLDR

- **Today** the start screen is one long settings form: 8 sections in a 640 px column. It opens with a join-code field, mixes playing the bot, inviting a person and joining a person, and never shows what the game looks like. Logging out is a small text link that wraps onto its own line on a phone. The invite shows a 60-character link with no QR code, and a code that is unrelated to the link.
- **Proposed:** the start screen becomes a **front page**: a one-sentence pitch, a drawn sample rally, two cards ("Zagraj z botem", "Zagraj z kimś"), a one-line "Masz kod?" field and three rule notes. Each card opens its own short **setup step**, with the pitch size last and every choice remembered. A **corner toolbar** (PL | EN, a theme button, an account menu) replaces "Ustawienia" and the account text links. The "Zaznaczaj zajęte punkty" setting is removed. Bot levels become chips 1–5 without descriptions. The phone game header shrinks to one row. The invite screen leads with **one short link that contains the code** (`…/#k/9JGCMU`), a **QR code**, and one share message carrying both the link and the code.
- This is proposed future behavior. Only one wire-format change: an optional `linkBase` on NewPvp and a `qr` on the host's waiting PvpGame, both additive.

## 📝 Problem Statement

Evidence: the owner's remarks (2026-12-25) and screenshots of the current app on the mock server at 1440×900 and 390×844 (`assets/start-screen-redesign/current-*.png`). No other players were observed; the public server's statistics (2026-12-07 to 2026-12-22) show no human games by anyone but the owner (product brief, 2026-12-22 refresh), so this is the owner's judgement, not measured user behaviour.

| # | Owner's remark | What the screenshots show |
|---|---|---|
| 1 | The start screen is dry; it doesn't say what the game is or make you want to play. | The only description is "Wybierz boisko i przeciwnika…". No board is visible before a game starts. ![current desktop](assets/start-screen-redesign/current-01-start-desktop.png) |
| 2 | The long narrow paper is fine on a phone, not on a computer. | On 1440 px the form uses a 640 px column; "Zacznij grę" is below the fold. |
| 3 | "Zalogowano jako …, Moje gry, Wyloguj" are hard to notice, and logging out by accident is easy. | Small text links; on a phone "Wyloguj" wraps onto its own line directly above the content. One tap logs out. ![phone game](assets/start-screen-redesign/current-03-game-phone-logged-in.png) |
| 4 | Settings are not user friendly. | A pop-over covering the header; "English" wraps alone onto a second line. ![settings](assets/start-screen-redesign/current-05-settings-phone.png) |
| 5 | "Mark occupied points" is useless; keep it off and remove the choice. | — |
| 6, 7 | New game, join with code and opponent are put together badly; on a phone the layout is not optimal. | Order: join code → opponent → pitch → level → series → who starts → nickname. Phone page is about 2,050 px long. ![phone start](assets/start-screen-redesign/current-02-start-phone.png) |
| 8 | The pitch is changed rarely; ask it last. | It is the third question. |
| 9 | Show bot levels without describing their features. | Hints read "alfa-beta, głębokość 4", "alfa-beta, do 1 s na ruch, wytrenowany w grach z samym sobą" (`web/strings.js` `levelHint`). |
| 10 | Creator details: no remarks. | Out of scope. |
| 11 | Invite on a computer: hard to get the link to an opponent who may be on a phone or a computer, next to you or far away. | Only a long link, Copy, and a code as a secondary line. Nothing helps a guest who is holding a phone next to the screen. ![invite](assets/start-screen-redesign/current-04-invite-desktop.png) |
| 12 | Invite on a phone: the link can be shared by messenger, but how to share the code too, so the opponent can use either? | Share sends only the link; the code is not in the message. |
| 13 | The notebook-sheet look is fine. | Kept. |

Also observed (not in the remarks): on a 390×844 phone, logged in, the game header takes about 240 px and the bottom goal label is cut off.

## 📝 Proposed Solution

Four changes, each shippable alone (see Phasing):

1. **Front page and setup steps** (remarks 1, 2, 6, 7, 8, 9). New routes `#new/bot` and `#new/person`; `#start` becomes the front page.
2. **Corner toolbar** (remarks 3, 4, 5). Removes `<details id="settings">` and the `#account-bar` text links.
3. **Compact phone game header** (remark 7, observed).
4. **One-link invite** (remarks 11, 12). A new client route `#k/<code>`, a QR code, one share message.

Alternatives considered:

- **Keep one form and reorder it** (bot first, collapse the rest). Cheaper, but it still mixes three jobs on one screen and does nothing for remark 1. Rejected.
- **A tabbed start screen** (Bot | Person | Join). Keeps everything on one page, but tabs hide the pitch and the "what is this game" moment behind a control; tabs over a notebook sheet also fit the look poorly. Rejected.
- **Invite: show the QR code of the existing long `#join/<id>` link.** Works for scanning but leaves the link and the code as two unrelated things (remark 12). The `#k/<code>` link makes them one. Chosen: the short link.
- **QR from a vendored JavaScript encoder** instead of the server. Adds a third-party file to `web/` and a second QR encoder to maintain, while `src/PaperSoccer/QrCode.hs` is already tested and used for account setup. Rejected by default (A2).

Cost: a bot game takes 2 taps from the front page instead of 1. Accepted: the step remembers the last choices, so a returning player taps "Zagraj z botem", then "Zacznij grę".

## 📝 UI/UX

Proposals, not accepted designs: the mockups below are illustrative statics on the real tokens and fonts (`assets/start-screen-redesign/mockup-*.html`, rendered to PNG). Copy is given in Polish with the English string in brackets; both go into `web/strings.js`.

### A. Front page (`#start`)

| Desktop | Phone |
|---|---|
| ![front page desktop](assets/start-screen-redesign/mockup-01-start-desktop.png) | ![front page phone](assets/start-screen-redesign/mockup-02-start-phone.png) |

- **Layout.** Desktop (≥ 900 px): two columns in a max 1120 px area; choices on the left, the sample rally on a taped sheet on the right, three rule notes in a row below. Phone: one column — title, pitch, sample rally (max 150 px tall), two cards, code row, rule notes. On a 390×844 screen both cards are visible without scrolling.
- **Title:** "Piłkarzyki na kartce" ("Paper Soccer").
- **Pitch:** "Szkolna gra z zeszytu w kratkę. Rysujcie kreski na zmianę, odbijajcie piłkę od band i starych linii, wbij ją do bramki rywala." ("The school-notebook game. Take turns drawing lines, bounce the ball off the edges and old lines, and get it into the other goal.") This replaces the subtitle "Gra z botem na kartce w kratkę" on the front page.
- **Card 1** (yellow sticky, `btn-sticky` style, primary): heading "Zagraj z botem" ("Play the bot"), hint "5 poziomów, od spokojnego do mistrza" ("5 levels, from gentle to master"). Navigates to `#new/bot`. The number 5 comes from `config.levels.length`.
- **Card 2** (paper, `btn-doodle` style): "Zagraj z kimś" ("Play a friend"), hint "wyślij zaproszenie, każdy gra na swoim urządzeniu" ("send an invite; each plays on their own device"). Navigates to `#new/person`.
- **Code row**, below a dashed line: "Masz kod od znajomego?" ("Got a code from a friend?") [input, placeholder "K7M 2QX"] [Dołącz]. Same input, normalisation, busy state and messages as today's "Dołącz kodem" (`#join-code`, `#btn-join-code`, `#join-code-warn`).
- **Sample rally.** A short recorded rally ending in a goal, drawn by `board.js` with the pen animation, one pass every 600 ms, then the goal circle, a 2 s pause and a restart. Caption: "i jeszcze jedno odbicie… gol!" ("one more bounce… goal!"). The rally is a checked-in recording, `web/demo-rally.json` (size id and the pass list), so the browser gets no rule logic (ADR 0001, AGENTS.md); a Haskell test replays it through both engines and asserts that every pass is legal and that it ends in a goal. With `prefers-reduced-motion: reduce` or `?still=1` it shows the final position, still. The SVG has `role="img"` and `aria-label="Przykładowa akcja na boisku, kończy się golem"` ("A sample rally ending in a goal").
- **Rule notes** (three, numbered in the blue pen):
  1. "Na swój ruch rysujesz kreskę do sąsiedniego punktu: prosto albo na ukos, ale nie po narysowanej kresce ani po bandzie." ("On your turn, draw a line to a neighbouring point — straight or diagonal, but never along a drawn line or the edge.")
  2. "Trafisz w punkt, przez który już szła kreska, albo w bandę? Odbijasz się i rysujesz dalej." ("Land on a point a line already touches, or on the edge? You bounce and draw again.")
  3. "Wygrywa, kto wbije piłkę do bramki rywala. Kto utknie bez ruchu, przegrywa." ("Get the ball into the other goal to win. Get stuck with no move and you lose.")
  These restate R01–R07 and R12; the implementer checks them against `docs/engine.md` before shipping.
- **Creator mode:** the front page is the same. The creator sections ("Gra z botem twórcy", "Bot kontra bot") move to the bottom of `#new/bot`, unchanged (remark 10). The admin link stays at the bottom of the front page.
- **Loading / error:** while Config loads, the cards show and are disabled; a Config failure shows today's `#start-warn` message and "Spróbuj jeszcze raz" ("Try again") under the cards.

### B. Bot setup (`#new/bot`)

| Desktop | Phone |
|---|---|
| ![bot setup desktop](assets/start-screen-redesign/mockup-03-bot-setup-desktop.png) | ![bot setup phone](assets/start-screen-redesign/mockup-04-bot-setup-phone.png) |

Top to bottom, one column (max 560 px):

1. "← Wstecz" ("← Back") → `#start`.
2. Heading "Gra z botem" ("Playing the bot").
3. **Poziom bota** ("Bot level"): one chip per public level showing its `rank` only (1–5), 44×44 px minimum, `aria-label="Poziom 3"` ("Level 3"); under the row, "łatwiej" on the left and "trudniej" on the right ("easier" / "harder"). No algorithm hints: `levelHint` (`web/strings.js`, used only for these chips in `web/app.js`) is deleted. The creator catalogue keeps its own `description`.
4. **Rozgrywka** ("Games"): chips "jedna gra" / "do 2 wygranych" / "do 3 wygranych" ("one game" / "first to 2" / "first to 3"). The longer hints go.
5. **Kto zaczyna** ("Who starts"): chips "Ty" / "Bot" ("You" / "Bot"), with the note "Kto zaczyna, rysuje niebieskim długopisem." ("Whoever starts draws with the blue pen."). Hidden for a series, with today's series note shown instead.
6. The button **"Zacznij grę"** ("Start the game"), the yellow sticky.
7. Below a dashed line: **Boisko** ("Pitch"): chips "10 × 8" / "8 × 8 (krótsza gra)" ("8 × 8 (shorter game)"), from `config.sizes`.
8. Creator mode only: the creator sections, as today.

The chips are radio inputs styled as chips (today's `.choice` inputs), so keyboard and screen-reader behaviour stays that of a radio group.

### C. Person setup (`#new/person`)

"← Wstecz"; heading "Gra z kimś" ("Playing a friend"); **Twój pseudonim** ("Your nickname"), or, when logged in, today's `#nickname-as` line with no field; the button **"Utwórz zaproszenie"** ("Create an invite"); then **Boisko** below a dashed line. Nickname validation and messages are unchanged.

### D. Invite, waiting (`#pvp/<id>` while `waiting`)

| Desktop | Phone |
|---|---|
| ![invite desktop](assets/start-screen-redesign/mockup-05-invite-desktop.png) | ![invite phone](assets/start-screen-redesign/mockup-06-invite-phone.png) |

- **Heading:** "Zaproś drugą osobę" ("Invite the other player").
- **The code**, large: "Kod gry" ("Game code") over "9JG CMU" (monospace, grouped 3+3 as today).
- **The short link:** `<origin><path>#k/9JGCMU`, shown without the scheme (`pilkarzyki.example/#k/9JGCMU`), selectable. It replaces the long `#join/<id>` link on this screen.
- **QR code** of the short link: desktop, left of the code, 4-module quiet zone, at least 180 px; phone, hidden behind the link "pokaż kod QR" ("show QR code"), which toggles it in place (`aria-expanded`). Drawn with the existing `drawQr` from the server's `qr` rows (A2). With no `qr` in the answer (an older server, or a page address the client did not send as `linkBase`) the QR code and its "scan" hint are simply absent.
- **"Wyślij zaproszenie"** ("Send the invite"), primary. Where `navigator.share` exists: `navigator.share({ title: "Piłkarzyki na kartce", text: <message without the link>, url: <short link> })`. Otherwise it copies the full message and shows "Skopiowano — wklej w komunikatorze." ("Copied — paste it into your messenger."); if copying fails, today's `copyFailed` message.
  - Message, PL: "Zagrajmy w piłkarzyki na kartce! Kliknij: {link} — albo wejdź na {host} i wpisz kod {CODE}."
  - Message, EN: "Let's play Paper Soccer! Tap: {link} — or go to {host} and enter the code {CODE}."
  - `{host}` is `location.host` plus the path when the path is not `/`; `{CODE}` is grouped "9JG CMU".
- **"Kopiuj link"** ("Copy link"), secondary: copies the short link only, with today's "copied" note.
- **Hints** (desktop): "**Obok ciebie?** Niech zeskanuje kod QR aparatem telefonu." / "**Daleko?** Wyślij zaproszenie komunikatorem: dostanie link i kod." / "**Na swoim komputerze?** Niech wejdzie na {host} i wpisze kod." ("Next to you? Let them scan the QR code with their phone camera." / "Far away? Send the invite by messenger: they get the link and the code." / "On their own computer? Have them go to {host} and enter the code.") Phone: the "Daleko?" line, then "**Obok ciebie?** Pokaż mu kod albo pokaż kod QR do zeskanowania." ("Next to you? Show them the code, or show the QR code to scan.")
- **Waiting, expiry, expired state, network note:** unchanged ("Czekam na drugiego gracza…", "Zaproszenie wygaśnie za mm:ss.", "Nowe zaproszenie").
- The old long link `#join/<id>` keeps working everywhere, so links already sent stay valid.

### E. The short link `#k/<code>` (guest)

Opening `#k/9JGCMU` resolves the code with the existing `GET /api/v1/pvp/code/{code}` and continues as typing the code does today: `history.replaceState` to `#join/<id>` and the join form. While resolving: "Szukam gry…" ("Looking for the game…"). Errors, shown on the front page's code row with the code pre-filled:

- `404`: "Nie ma gry z tym kodem. Sprawdź kod albo poproś o nowe zaproszenie." ("No game has this code. Check it, or ask for a new invite.")
- `409 invite-expired`: "To zaproszenie wygasło. Poproś o nowe." ("This invite has expired. Ask for a new one.")
- `409 game-taken`: "Ktoś już dołączył do tej gry." ("Someone has already joined this game.")
- network / 5xx: today's network and server messages.

Code normalisation is the server's (spaces, `-`, case ignored), so `#k/9jg-cmu` works.

### F. Corner toolbar (every screen)

![account menu](assets/start-screen-redesign/mockup-07-account-menu-desktop.png)

Top right, one row, each control at least 40×40 px (WCAG 2.5.8 needs 24×24; 40 matches the existing chips):

- **Language:** a segmented button "PL | EN", the current one filled (`aria-pressed="true"`), group label "Język" ("Language").
- **Theme:** one button with a moon icon in the light theme and a sun icon in the dark theme; `aria-label` "Motyw: noc" / "Motyw: jasny" ("Theme: night" / "Theme: light") naming the theme it switches to.
- **Account** (only when Config has `accounts: true`):
  - Logged out: a button "Zaloguj się" ("Log in") → `#account`.
  - Logged in: a button with a person icon, the username and "▾" (`aria-haspopup="menu"`, `aria-expanded`). It opens a menu: "Moje gry" ("My games") → `#history`; "Konto" ("Account") → `#account`; a dashed separator; "Wyloguj" ("Log out") in the red pen, which logs out exactly as today's button does. Esc or a tap outside closes the menu. After Esc, focus returns to the button; after a tap outside, focus stays where the user tapped (the usual menu-button pattern, so the menu never takes focus back from what the user chose). Arrow keys move between items.
- On the phone the title leaves this row, so the three controls fit on one line at 360 px. On desktop the title is on the left of the row on every screen except the front page, which has its own large title.
- Removed: `<details id="settings">` and its panel; the `#account-bar` line ("Zalogowano jako … · Moje gry · Wyloguj"). The account screen keeps its own "Wyloguj" button.

### G. Compact phone game header

On the game, result, PvP play and replay screens at widths below 600 px, the header is the corner row plus one line of subtitle (`Ty kontra bot · poziom 1 · boisko 10 × 8`), ellipsised when too long, with the series bar (when present) on the same line after it. On a 390×844 screen, logged in, the whole board including both goal labels is visible without scrolling on the game screen.

### H. The occupied-points setting

The checkbox "Zaznaczaj zajęte punkty" goes, with its stored value: the player app ignores `paper-soccer.dots` in `localStorage` and deletes it on load. Occupied-point dots are off for players. The `?dots=1` query parameter stays as an unadvertised switch for the owner and for screenshots (A3); `board.js` keeps its `dots` option. The admin view reads `?dots=1` instead of the stored value.

### Remembered choices

`localStorage` key `paper-soccer.setup`: `{"level": "<id>", "bestOf": 1|3|5, "first": "human"|"bot", "size": "<id>"}`, written when a game, series or invite starts (the size from either step). On load, a stored level or size that Config no longer lists falls back to today's defaults (the first level, the first size). A missing or unparsable value means today's defaults. The nickname keeps its own key, as today.

## 📝 Delta

### Capability: start-screen

- **MODIFIED** "The start screen is one form: join code, opponent, pitch, level, series, who starts, nickname" → **The start screen is a front page with two entry cards, a code row and a sample rally; setup happens on `#new/bot` and `#new/person`.**
  - WHEN a visitor opens `#start` THEN they see the title, the pitch, the sample rally, "Zagraj z botem", "Zagraj z kimś", the code row and three rule notes, and no level, series, who-starts or pitch choices.
  - WHEN they tap "Zagraj z botem" THEN `#new/bot` shows level, games, who starts, "Zacznij grę" and the pitch, in that order.
  - WHEN they start a bot game, leave and come back to `#new/bot` THEN the level, games, who starts and pitch they used are selected.
  - Frozen by: `test/web/ui.test.mjs` (the start-form tests: five level radios, start a game, series, person vs person) — rewritten in Phase 1, step 1 to drive the new routes.
- **MODIFIED** "Level choices show an algorithm hint" → **Level choices show the rank only.**
  - WHEN `#new/bot` renders THEN each public level shows its rank and no hint text.
  - Frozen by: the ui test "the start screen has exactly five level radios", moved to `#new/bot`.
- **ADDED** "The sample rally is a legal recorded rally that ends in a goal."
  - WHEN the test suite runs THEN `web/demo-rally.json` replays through both engines with every pass legal, ending in a goal.

### Capability: header

- **REMOVED** "Settings panel with theme, language and the occupied-points checkbox." Frozen by: none today (no test opens the panel) — Phase 2, step 1 adds a characterization test of theme and language switching first.
- **MODIFIED** "The account line reads 'Zalogowano jako {user} · Moje gry · Wyloguj'" → **An account button with a menu: Moje gry, Konto, Wyloguj.**
  - WHEN a logged-in player taps the account button THEN a menu opens with "Moje gry", "Konto" and "Wyloguj"; WHEN they press Esc THEN it closes and focus returns to the button.
  - WHEN they choose "Wyloguj" THEN they are logged out exactly as today.
  - Frozen by: `test/web/ui.test.mjs` account tests that read `#account-bar` ("Logged in as ala", "Log in") — updated in Phase 2 to read the account button.
- **REMOVED** "The occupied-points setting." WHEN a player has `paper-soccer.dots = "1"` stored THEN the board draws no occupied dots. Frozen by: Phase 2, step 1.

### Capability: pvp-invite

- **ADDED** "The invite link contains the join code."
  - WHEN a guest opens `#k/<code>` of a waiting game THEN they reach that game's join form.
  - WHEN the code is unknown / expired / taken THEN the front page shows the matching message with the code pre-filled.
- **MODIFIED** "The waiting screen shows the long `#join/<id>` link, Copy and Share" → **It shows the code, the short `#k/<code>` link, a QR code (when the server sends `qr`), 'Wyślij zaproszenie' with one message carrying link and code, and 'Kopiuj link'.**
  - Frozen by: `test/web/ui.test.mjs` person-vs-person tests (invite link, copy) — updated in Phase 4.
- **ADDED** (wire) "NewPvp takes an optional `linkBase`; the host's waiting PvpGame carries `qr`." Frozen by: `test/PvpSpec.hs`, extended in Phase 4b.

## 📝 API Contracts (additive, `docs/api.md` § PvpGame)

- **NewPvp** gains an optional `linkBase`: a string, at most 200 characters, starting `http://` or `https://`, with no `#`, no whitespace and no control characters. Example: `{"size": "10x8", "nickname": "Ola", "linkBase": "https://pilkarzyki.example/"}`. A `linkBase` that breaks these rules is answered `400 bad-request`, reason `linkBase`, and creates nothing. Without it, the game is created exactly as today. The client sends `linkBase` only when its own `location.origin + location.pathname` already meets these rules, so a long deployment path costs the QR code, never the invite.
- **PvpGame** gains `qr`, present only when (a) the game is `waiting`, (b) the request carried the host's seat token (`you: "host"`, including the `201` answer to create), and (c) the game has a `linkBase`. Value: the QR code of `linkBase + "#k/" + code`, in the same shape as account setup's `qr` (one string per row, top row first, `1` dark, no quiet zone), from `PaperSoccer.QrCode.encode`. Absent otherwise; never in a viewer's or the guest's answer, never in `GET /pvp/code/{code}`.
- `linkBase` lives with the live game in memory only. It is never saved in the history and never shown to the guest or the admin.
- No other request or answer changes. A client that does not send `linkBase` sees no difference; a client that ignores `qr` sees no difference. This is add-only under `BACKWARD_COMPATIBILITY.md` (wire format). The person-vs-person wire row gains the NewPvp field `linkBase`, the PvpGame field `qr` and the `bad-request` reason `linkBase`; its test list already names `docs/api.md`, `test/PvpSpec.hs`, `test/web/mock-server.mjs` and `web/`, which change together.

## 📝 Edge Cases & Failure Scenarios

- **Older server, new client, or a page address too long for `linkBase`:** `qr` never arrives; the invite screen shows no QR code and no "scan" hint. The short link still works: `GET /pvp/code` already exists.
- **Config fails to load:** the front page shows today's warning and "Spróbuj jeszcze raz"; the cards stay disabled.
- **Stored level or size no longer offered:** falls back to the first level / first size, without a message.
- **`navigator.share` rejects** (the user cancels): nothing happens, no message. Clipboard blocked: today's "copyFailed" message, and the link field is selected for manual copy.
- **A guest opens `#k/` with a malformed code:** treated as `404` (the server answers `404` for malformed codes).
- **The host reloads the waiting page:** the GET with the host's seat token returns `qr` again, so the QR code survives a reload.
- **Long usernames in the account button:** truncated with an ellipsis at 12 characters; the full name is the button's `title` and stays in the menu's "Konto" screen.
- **Reduced motion:** the sample rally is static.
- **Night theme:** every new element uses existing tokens (`--paper-sheet`, `--ink`, `--sticky`, `--pen-blue`, `--pen-red`); the QR code is always drawn dark on white for camera contrast.

## 📝 Risks & Impact Review

- **Wire format (low):** two optional fields, add-only; reversible by ignoring them.
- **Tests (medium effort):** many `ui.test.mjs` cases select `#account-bar` text and the single start form; they are rewritten, not deleted, in the phase that changes their screen.
- **Rule notes (low):** a misworded rule misleads newcomers; the notes are checked against `docs/engine.md` in review.
- **Bot game costs one more tap (accepted):** offset by remembered choices.
- **Product direction:** this is the owner's judgement; it has not been tried on other players (see Validation).

## 📝 Validation

The riskiest belief: a newcomer understands the game from the front page and starts a bot game unaided; a guest next to the host joins from a phone in under 30 s. Before Phase 1 is built, show the mockups A and D to 3 household members who have not seen the app, with two tasks ("zagraj z komputerem"; "zaproś mnie — jestem obok z telefonem / w innym pokoju"), without explaining. If 2 of 3 complete both unaided, build as specified. If the code row or the QR code is missed, move the code row above the cards or put the QR code first on desktop. There is no usage baseline to compare after release: so far the owner is the only human player (product brief, 2026-12-22). Once other players appear, the share of PvP invites that get a guest (the admin view lists PvP games) is the number to watch.

## 📝 Resolved assumptions (autonomous defaults)

| # | Question | Applied default | Why | Confirm? |
|---|---|---|---|---|
| A1 | One spec, or split into front page / toolbar / invite? | One spec, phased: 1 and 2 ship alone, 3 after 2, 4a/4b independent. | The owner asked for one spec from one review; phases 1–3 share the header and start markup, so separate specs would overlap. The invite (Phase 4, the only wire change) is the clean cut if the owner wants it split. | reversible |
| A2 | Where does the invite QR code come from? | The server: optional `linkBase` on NewPvp, `qr` on the host's waiting PvpGame, encoded by `PaperSoccer.QrCode`. | Reuses the tested encoder already used for account setup; no third-party JavaScript in `web/`; additive under BACKWARD_COMPATIBILITY.md. The server cannot derive its public address behind the proxy, so the client sends it. | reversible |
| A3 | Does `?dots=1` stay when the setting goes? | Yes, as an unadvertised switch; the checkbox and the stored value go. | The owner wants no player-facing choice; the URL switch is not one, and it keeps screenshots and the owner's analysis possible. Removing it later is one line. | reversible |
| A4 | Should a single game offer "losuj" (random) for who starts? | No. | Not asked for; series already draw the start. | reversible |
| A5 | Does the short link replace the long one everywhere? | Only on the waiting screen; `#join/<id>` keeps working. | Links already sent must stay valid. | reversible |

## 📋 Phasing

1. **Front page and setup steps** — routes `#new/bot` and `#new/person`, the front page, level chips, the pitch last, remembered choices, the sample rally. Ships alone: until Phase 2 the front page sits under today's header (its title, "Ustawienia" and the account line), and the front page shows no second title. The mockups show the state after Phase 2.
2. **Corner toolbar** — PL | EN, theme button, account menu; the settings panel, the account line and the dots setting removed. Ships alone.
3. **Compact phone game header.** Depends on Phase 2 (it uses the corner row).
4. **One-link invite**, in two deployables:
   - **4a (client):** `#k/<code>`, the new waiting screen, the share message. Works with today's server; no QR code yet.
   - **4b (server + client):** `linkBase`/`qr`, the mock server's `qr`, and drawing the QR code.
   Phase 4 is independent of 1–3 and could move to its own spec if the owner prefers (A1).

## 📋 Implementation Plan

### Phase 1 — Front page and setup steps (`web/index.html`, `app.js`, `app.css`, `strings.js`, `web/demo-rally.json`, `test/`)

1. Rewrite the start-form cases in `test/web/ui.test.mjs` to the new flow (front page → `#new/bot` → start; `#new/person` → invite; code row → join) with the expected behaviour above; they fail first.
2. Split the `#start` section: the front page markup (title, pitch, cards, code row, rule notes) and a `#new` section rendered for `bot` / `person`; add the routes in the hash router; move the creator sections to `#new/bot`.
3. Level chips with rank only, "łatwiej / trudniej"; shorter series labels; the pitch row last; remembered choices in `paper-soccer.setup`.
4. Record `web/demo-rally.json` from a game against the bot on the local server (a one-off, by hand) and commit it; add `test/DemoRallySpec.hs` (listed in `paper-soccer.cabal`) replaying it through both engines and asserting every pass legal and a goal at the end; draw it on the front page with `board.js`, looping, static under reduced motion or `?still=1`.
5. Desktop two-column and phone layouts in `app.css`, with `ui.test.mjs` cases (it drives real headless Chrome) at 1440×900 (the cards and the rally side by side) and 390×844 (both cards inside the viewport); the rally's timing and the reduced-motion still are checked by hand. `node web/check.mjs`, `cabal test all` green.

### Phase 2 — Corner toolbar (`web/index.html`, `app.js`, `app.css`, `strings.js`, `admin.js`, `web/README.md`)

1. Characterization tests: theme and language switching, and that a stored `paper-soccer.dots = "1"` currently draws dots (then flip it to "draws none").
2. Replace `<details id="settings">` with the PL | EN and theme buttons; keep `?lang` and `?theme`.
3. Replace `#account-bar` with the account button and menu (keyboard and focus behaviour as in F); update the account tests to the button.
4. Remove the dots checkbox and stored value; `?dots=1` only; the admin view reads the query parameter. Update `web/README.md`.

### Phase 3 — Compact phone game header (`web/app.css`, `app.js`)

1. A ui test at 390×844, logged in, asserting both goal labels are inside the viewport on the game screen; then the CSS for screens other than the front page below 600 px.

### Phase 4 — One-link invite (`web/*`, then `src/PaperSoccer/Pvp.hs`, `Api.hs`, `Server.hs`, `docs/api.md`, `BACKWARD_COMPATIBILITY.md`, `test/PvpSpec.hs`, `test/HistorySpec.hs`, `test/web/mock-server.mjs`)

1. **4a.** Client: the `#k/<code>` route with its messages; the waiting screen (code, short link, "Wyślij zaproszenie" with the message, "Kopiuj link", hints); ui tests for `#k/` (found, 404, expired, taken) and for the share/copy message text.
2. **4b.** Server: `linkBase` validation on NewPvp (400 reason `linkBase`), stored on the live game; `qr` on the host's waiting PvpGame. Tests in `test/PvpSpec.hs` (absent without `linkBase`, absent for viewer and guest, absent after join, rejected `linkBase`, the encoded text is `linkBase#k/code`) and `test/HistorySpec.hs` (never in the saved document). The same fields in `test/web/mock-server.mjs`. Update `docs/api.md` and the BACKWARD_COMPATIBILITY.md row.
3. **4b.** Client: send `linkBase = location.origin + location.pathname` when it meets the rules; draw `qr` with `drawQr` (desktop beside the code, phone behind "pokaż kod QR").
4. Full gate: `cabal build all`, `cabal test all`, `node web/check.mjs`.
