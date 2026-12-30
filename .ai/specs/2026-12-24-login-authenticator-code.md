# Login with a username and a code from an authenticator app

Extends: `docs/api.md` (the Account resource, the admin account endpoints, the `accounts` field of Config; all additive), `BACKWARD_COMPATIBILITY.md` (the saved account store, the `--accounts-key-file` flag), `README.md`, `app/Main.hs`, `web/`, `deploy/prodesk1.sh`
Design authority: `.ai/specs/product-brief.md` (Key flows › Login and own history; D41, D45, D46, D49, D50, D51, R18, R21, N11, N13, N15, Q24; Definition of Ready addendum — person vs person, login and own history, 2026-12-22, "Security for the spec")
Epic: E53 (#306): E53-S01 (#312), E53-S02 (#313), E53-S03 (#314)
Status: written autonomously by `om-auto-fix-issue` (2026-12-24). The owner chose HTTPS on the home network over a server flag that turns `Secure` off (L20, 2026-12-24, "prefer 2 if it can be done without trouble"). The other resolved assumptions (section A) are defaults the owner can override. The own history (D40, R19) is a separate epic and is not in this spec.

## 📝 TLDR

- **Create an account (S01).** A player picks a username. The server makes a fresh secret and shows it as a QR code, as a setup key in text, and as an "add to the authenticator app" link for a player on the phone itself. The account exists only once the player types a correct current code from the app. There is no password and no email.
- **Log in and stay logged in (S02).** The username and a 6-digit code log the player in on that device through a session cookie (`HttpOnly`, `Secure`, `SameSite=Lax`). The login lasts until **30 days pass without a visit**; each visit starts the 30 days again (R21). Logging out ends that device's login only. A code is accepted once. Failed codes for a username lock further tries for a growing time, the same whether the username exists or not.
- **Reset (S03).** The administrator, with the admin token, resets an account in the admin view. Every login of the account ends, the old secret is gone, and the admin gets a one-time **reset code** to give the player. With it the player sets up a new app entry for the same username.
- **Off unless switched on.** Accounts exist only when the server is started with `--data-dir DIR` and the new `--accounts-key-file FILE`. Without the flag nothing changes. The public server stays without it until Q24 (privacy notice, account deletion) is answered. Play never needs an account.
- **HTTPS for tests on the home network (L20).** `deploy/prodesk1.sh --https` puts a Caddy reverse proxy with its own local certificate authority in front of the server on prodesk1. A phone installs that authority's certificate once. The server always sets `Secure`, so the home network tests the same cookie as production.

## 📝 Problem Statement

- No player can see their past games: the history opens only with the admin token, and a browser id grants nothing (`docs/api.md`, Request headers, Admin view). The owner chose login for the history (D41) over a history tied to the browser (N14).
- The owner set how login works (D45, D49, D50, D51, R21): a username and a code from an authenticator app, no password, no email, installed once, a month from the last visit, logging out ends one device. This spec delivers only the account and the login. The own history that uses them is its own epic.
- For the first time the server would store data about people: accounts, each with a secret that lets anyone holding it make that account's codes. So the secret is stored encrypted, never logged and never sent after setup. Login on the public server waits for Q24.

## 📝 Decisions

| # | Question | Decision | Source |
|---|---|---|---|
| L1 | How is login switched on? | By a new flag, `--accounts-key-file FILE`. The file holds 64 hex characters (32 bytes): the **accounts key**. With the flag the server needs `--data-dir DIR` and keeps the account store under `DIR/accounts/`. A missing, unreadable or short key file, or the flag without `--data-dir`, stops the server before it listens, as `--admin-token-file` does. The error never shows the key. Without the flag the account paths answer `404` and Config has `"accounts": false`. | Q24 blocks only the public server; the flag keeps it off there |
| L2 | Code algorithm | TOTP (RFC 6238): HMAC-SHA1, **6 digits, 30 s steps**. These are the defaults every authenticator app supports (Google Authenticator, Microsoft Authenticator, Aegis, 2FAS, FreeOTP). A code is accepted for the current step and one step either side (clock skew of up to 30 s). | D45 |
| L3 | The secret | **20 bytes** (160 bits, RFC 4226 §4) from the operating system's random source. It is shown to the player as RFC 4648 base32 without padding, in groups of 4. | D45 |
| L4 | Cryptography | The `crypton` package (HMAC-SHA1, SHA-256, AES-256-GCM). It is the maintained fork of `cryptonite`, which `tls` and `warp-tls` use. No algorithm is written by hand. (The hand-written `PaperSoccer.Sha256` stays as it is, for the opening-book log line only.) | review heuristic "no hand-rolled crypto" |
| L5 | How is the secret stored? | Encrypted with AES-256-GCM under the accounts key. A fresh 12-byte nonce is used per encryption. The account's username is the associated data, so a ciphertext copied to another account does not open. A copy of `DIR` without the key file reveals no secret. The key file sits outside `DIR` (deploy: `~/ps/accounts-key`, mode 600). | DoR addendum, "Security"; S01 criterion 5 |
| L6 | A code used twice | Each account keeps the time step of its last accepted code (`lastStep`). A code is accepted only for a step **after** it (RFC 6238 §5.2). The same code a second time, or an older one, is refused like a wrong code. | S02 criterion 4 |
| L7 | Guessing codes | Failed codes are counted per username, in memory, whether the username exists or not. After the 5th failure in a row, a username is locked: after failure *n* (n ≥ 5) it is locked for min(24 h, 15 min · 2^(n−5)). The lock reads 15 min, 30 min, 1 h, … up to 24 h. A correct code ends the count. While locked, every try is answered `429 too-many-attempts` with `retryAfter` (seconds), without checking the code. With three codes valid at once, an attacker gets about one try a day once the count is high, about 0.1 % a year against one account. At most 10 000 usernames are counted. To make room, only a count that is below the threshold and not locked, or whose lock ended over a day ago, is dropped (the oldest first). A locked name is never dropped. While the table holds nothing that may be dropped, a name not in it waits 15 min, so filling the table never lifts or skips a lock (second review, 2026-12-24). A correct reset code works even while the name is locked (L15). A restart clears the counts. | S02 criterion 5 |
| L8 | Does a login answer reveal whether a username exists? | No. An unknown username, a wrong code, a used code and an account waiting for a reset code (L15) all get the same `401 bad-code` and count toward L7. Only creating an account says that a name is taken, which it must. | S02 criterion 5 |
| L9 | Username limits | Surrounding whitespace is trimmed and letters are lowercased. The result is **3–20 characters** from `a–z`, `0–9`, `_`, `-`, `.`, and it starts with a letter or a digit. ASCII only, so no two names look alike in different scripts. Anything else is answered `400 bad-request`, reason `username`. | S01 criterion 3 (limits set here) |
| L10 | Session | The cookie `ps_session` holds a session token: 32 random bytes as base64url, 43 characters. Its attributes are `HttpOnly; Secure; SameSite=Lax; Path=/; Max-Age=2592000`. The server keeps only the SHA-256 of the token, with the account, `createdAt` and `lastSeenAt`. The token is in no JSON answer, no log and no file. | DoR addendum, "Security"; S02 criterion 1 |
| L11 | What is a visit? | A request to `GET /api/v1/account`, which the page makes at every load, with a valid cookie. It sets `lastSeenAt` to now and sends the cookie again with a fresh `Max-Age`. Other requests only read the session. A session is valid while now − `lastSeenAt` < **30 days**. Past that it is deleted and the page asks for a code. The saved `lastSeenAt` is rewritten at most once an hour per session, so a crash loses at most an hour of the 30 days. | R21, D50, D51 |
| L12 | Logging out | `POST /api/v1/account/logout` deletes that session and clears the cookie (`Max-Age=0`). The account's other sessions stay. At most **20 sessions** per account: a 21st login drops the one seen longest ago. | R21, D51 |
| L13 | CSRF | `SameSite=Lax`: a browser does not send the cookie with a cross-site `POST`. Every account `POST` needs `Content-Type: application/json`, which a plain HTML form cannot send. | DoR addendum, "Security" |
| L14 | Who is the administrator? | **Still the admin token** (R18, D32, D34 unchanged). The administrator is not an account, and an account never grants admin rights. Several admins or an admin login stay out (N11). The browser id and the admin token never log anyone into an account. | DoR addendum ("To review now that login is in scope") |
| L15 | Reset | In the admin view (S03): `POST /api/v1/admin/accounts/{username}/reset` with `X-Admin-Token`. It deletes the secret and every session of the account at once, and lifts the username's L7 lock. It answers a **reset code**: 10 characters from the join-code alphabet, shown to the admin once and valid for **7 days**. Only its SHA-256 is kept. The account keeps its username and `createdAt`. It waits in state `reset` until the player sets up a new app entry with the username and the reset code. Nobody else can take the name in the meantime. A later reset replaces the code. | D45, R21; S03 criteria 1–3 |
| L16 | A restart | Accounts and sessions are on disk and survive a restart. Pending setups (L17), reset-code tries and L7 counts are in memory and do not. D37 is unchanged: a logged-in player's unfinished game is not restored after a restart. Login gives games no link to an account yet; the own history epic adds that. | D37, D21 |
| L17 | Setup before the account exists | `POST /api/v1/account/setup` keeps a **pending setup** in memory: username, secret and a 128-bit setup id, for **10 minutes**. At most 1000 are kept; beyond that the oldest is dropped. Nothing is written until `confirm` gets a correct code. Two pending setups may name the same free username: the first confirmed wins, and the other gets `409 username-taken`. Five wrong codes drop a pending setup. | S01 criteria 1–2 |
| L18 | QR code | Made by the server in a new pure module, `PaperSoccer.QrCode` (byte mode, error correction M, versions 1–10, all eight masks scored by the standard penalty rules). The setup answer carries it as rows of `0`/`1`, and the browser draws them as SVG. No library in the browser and no runtime CDN (ADR 0001). The QR code encodes the `otpauth://` URI (L19), so it holds the secret and appears only in the setup answer. | S01 criterion 1 |
| L19 | The `otpauth://` URI | `otpauth://totp/Paper%20soccer:{username}?secret={base32}&issuer=Paper%20soccer&algorithm=SHA1&digits=6&period=30`. A player on the phone itself taps "Add to the authenticator app", a link to this URI. Where no app handles it, the setup key in text is the fallback. | S01 criterion 1 |
| L20 | `Secure` on the home network | **HTTPS on prodesk1 by Caddy** (the owner's choice, 2026-12-24). Caddy is one static binary in claude-admin's home, with no root and no system service. `deploy/prodesk1.sh --https` starts it with `tls internal`: Caddy's own local certificate authority signs a certificate for `192.168.68.129`. It listens on `192.168.68.129:8443` and forwards to the server on `127.0.0.1`. A phone installs Caddy's root certificate once (`docs/lan-https.md`). The server itself has no flag that drops `Secure`. The alternative, a flag such as `--insecure-cookies`, was simpler but would test a different cookie from production's. It stays the fallback should Caddy fail, and needs the owner's approval. | owner, 2026-12-24 |

## 📝 Requirements

### Create an account (E53-S01)

- **S1** With accounts on (L1), the start screen shows "Log in" in the header. The account screen (`#account`) has two parts: "Log in" and "Create an account". With accounts off, neither is shown and play is exactly as before.
- **S2** "Create an account": the player types a username (L9) and presses "Next". `POST /api/v1/account/setup` answers the setup (L17): the QR code (L18), the setup key in groups of 4, and the link "Add to the authenticator app" (L19). The screen tells the player to scan the code with an authenticator app (examples named: Google Authenticator, Microsoft Authenticator, Aegis), or to type the key, and then to enter the 6-digit code the app shows.
- **S3** `POST /api/v1/account/confirm` with the setup id and a code. A correct code (L2) creates the account, sets `lastStep` (L6), starts a session (L10) and answers `201` with the Account. The page then shows "Logged in as {username}". A wrong code answers `401 bad-code` and creates nothing. A fifth wrong code also drops the setup. An unknown or expired setup id answers `404`, and the page offers to start again.
- **S4** A taken username answers `409 username-taken` at `setup` (and at `confirm`, L17). A username outside L9 answers `400 bad-request`, reason `username`. Both create nothing.
- **S5** No screen of the flow has a password field or an email field (D45, N13).
- **S6** The secret is in the `setup` answer only, as the key, the URI and the QR code. After that no request returns it, and no log line contains it, a code, a session token or a reset code. The saved form is encrypted (L5).
- **S7** Games against a bot, series, matches and person vs person start and run exactly as before, logged in or not (R20). Their requests and answers are unchanged.

### Log in, stay logged in, log out (E53-S02)

- **S8** "Log in": the username and the code (`inputmode="numeric"`, `autocomplete="one-time-code"`). `POST /api/v1/account/login` answers `200` with the Account and the session cookie (L10) for a correct code.
- **S9** At every page load the page calls `GET /api/v1/account`. With a valid session it answers `200` Account, extends the login by L11 and shows "Logged in as {username} · Log out". With no valid session it answers `200 {"account": null}` and clears a stale cookie. It never asks for a code within 30 days of the last visit.
- **S10** "Log out" calls `POST /api/v1/account/logout` (L12). The page shows "Log in" again. The account's logins on other devices stay.
- **S11** A code already accepted once, or an older one, is refused (L6). Wrong codes are limited by L7, and the answer never tells whether the username exists (L8). The page shows "Wrong code" for `401` and "Too many tries; try again in {time}" for `429`.
- **S12** An `X-Browser-Id` or `X-Admin-Token` header never makes a request logged in. Only the `ps_session` cookie does (L14).

### Reset an account (E53-S03)

- **S13** The admin view gains an "Accounts" panel: `GET /api/v1/admin/accounts` lists `username`, `state` (`active` or `reset`), `createdAt`, `lastSeenAt` (the latest of its sessions, or `null`) and `sessions` (the count), sorted by username. It shows no secret, token hash or reset code hash.
- **S14** "Reset" (with a confirmation) calls `POST /api/v1/admin/accounts/{username}/reset` (L15). The answer is `200 {"username", "resetCode", "resetExpiresAt"}`. The panel shows the reset code once, with "Give this code to the player; it works for 7 days". At once, every session of the account is invalid and codes from the old secret are refused.
- **S15** On the account screen, "Create an account" has the link "I have a reset code". It adds a reset code field. `setup` with `username` and `resetCode` opens a pending setup for that account, and `confirm` gives the account its new secret, makes it `active` and logs in. A wrong or expired reset code answers `401 bad-code` and counts toward L7 for that username. A `setup` without a reset code for an account in state `reset` answers `409 username-taken`.
- **S16** A request to any `/api/v1/admin/accounts…` path without the admin token answers `401 unauthorized` (R18), as the other admin paths do. A session cookie never grants it.

## Wire format (additive, `docs/api.md`)

### Endpoints

| Method and path | Body | Success | Errors |
|---|---|---|---|
| `GET /api/v1/account` | — | `200` Account or `{"account": null}`; refreshes the cookie (L11) | — |
| `POST /api/v1/account/setup` | `{"username": "…", "resetCode": "…"?}` | `200` Setup | `400` (`username`), `401 bad-code` (reset code), `409 username-taken`, `429 too-many-attempts` |
| `POST /api/v1/account/confirm` | `{"setupId": "…", "code": "123456"}` | `201` Account + `Set-Cookie` | `400` (`code`), `401 bad-code`, `404`, `409 username-taken` |
| `POST /api/v1/account/login` | `{"username": "…", "code": "123456"}` | `200` Account + `Set-Cookie` | `400` (`username`, `code`), `401 bad-code`, `429 too-many-attempts` |
| `POST /api/v1/account/logout` | — (empty or `{}`) | `200 {"account": null}` + clearing `Set-Cookie` | — |
| `GET /api/v1/admin/accounts` | — | `200 {"accounts": [AccountRow]}` | `401` |
| `POST /api/v1/admin/accounts/{username}/reset` | — | `200` Reset | `401`, `404` |

- All exist only with accounts on (L1); otherwise `404 not-found`.
- Every account `POST` needs `Content-Type: application/json` (L13); without it the answer is `400 bad-request`, reason `content-type`.
- `code` is exactly 6 ASCII digits after trimming. Anything else is `400 bad-request`, reason `code`, and is not counted toward L7.
- Account answers carry `Cache-Control: no-store`, as every API answer does.

### Shapes

```json
// Account
{"account": {"username": "ala", "createdAt": "2026-12-24T10:15:00.123Z"}}

// Setup (only answer that carries the secret)
{"setupId": "9f3c1a7e5b2d4c609f3c1a7e5b2d4c60", "username": "ala",
 "secret": "JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP",
 "otpauth": "otpauth://totp/Paper%20soccer:ala?secret=…&issuer=Paper%20soccer&algorithm=SHA1&digits=6&period=30",
 "qr": ["1111111010…", "…"], "expiresAt": "2026-12-24T10:25:00.123Z"}

// AccountRow (admin)
{"username": "ala", "state": "active", "createdAt": "…", "lastSeenAt": "…", "sessions": 2}

// Reset (admin)
{"username": "ala", "resetCode": "K7M2QXAB3D", "resetExpiresAt": "2026-12-31T10:15:00.123Z"}
```

- `qr` is the module matrix, one string per row, top row first, `1` dark. It has no quiet zone, and the client draws a 4-module margin.
- Config gains `"accounts": true | false`.
- The Error shape is unchanged. New codes: `bad-code` (401), `username-taken` (409), and `too-many-attempts` (429, with an extra field `retryAfter`, whole seconds). New `bad-request` reasons: `username`, `code`, `content-type`.

## Saved account store (`DIR/accounts/`)

- One file per account, `DIR/accounts/{username}.json`, written atomically (a temporary file in the same directory, then a rename). The directory has mode 700 and each file mode 600.
- Format 1:

```json
{"format": 1, "username": "ala", "createdAt": "…", "state": "active",
 "secret": {"alg": "A256GCM", "nonce": "base64…", "data": "base64…"},
 "lastStep": 59125432,
 "sessions": [{"hash": "sha256-hex…", "createdAt": "…", "lastSeenAt": "…"}],
 "reset": null}
```

- In state `reset`, `secret` is `null`, `sessions` is `[]`, and `reset` is `{"hash": "sha256-hex…", "expiresAt": "…"}`.
- Times are UTC ISO 8601 with milliseconds, as in saved entries.
- The file holds no IP address, user agent or other request data (N15).
- At start the server loads every file. A file it cannot parse, or with an unknown `format`, is logged by name and skipped, and its username stays taken. A file whose secret does not open under the key (a wrong key file) is logged and skipped the same way, so a wrong key never overwrites an account.
- **Account deletion (#408).** A logged-in player deletes the account on `#account` with a fresh code (`POST /api/v1/account/delete {"code"}`): the code is checked as at login (L6 refuses a code already used, a wrong code counts toward the lock of L7). The administrator deletes one with `POST /api/v1/admin/accounts/{username}/delete` and a confirmation in the admin view. Deletion first removes the account's marks from the saved and the live entries (and the person's nickname and browser id from the person-vs-person seats marked with it), then the account file, then the sessions; so a deletion stopped half-way is completed by repeating it. The username is free at once. An account file that could not be read at start (logged and skipped, its username taken) is never deleted by the server: the admin deletion answers `409 account-unreadable` and the file stays for the operator to look at.
- **The privacy page (#408).** `web/privacy.html`, with no login, says what the site stores, why and for how long, and whom to ask. The operator's name and contact come from `--operator-file FILE` (JSON `{"name", "contact", "backupDays"?}`, shown as Config `operator`); with accounts on and no file the server warns at start and the page says no contact was given.
- The answers to Q24 that this implements are proposed by the agent and wait for the owner's confirmation; login on the public server waits for that.

## Client (`web/`)

- **W1** `web/api.js`: `account()`, `setup(username, resetCode?)`, `confirm(setupId, code)`, `login(username, code)`, `logout()`, `adminAccounts()` and `adminReset(username)`. The cookie travels on its own (same origin). The page never reads it, since it is `HttpOnly`.
- **W2** The header shows "Log in", or "Logged in as {username} · Log out", only when Config says `accounts: true`.
- **W3** The `#account` screen: S2, S3, S8, S11 and S15. The QR code is drawn as SVG from `qr`, with a 4-module margin, at least 200 px wide and with `role="img"` and an accessible name. The setup key is shown in groups of 4 with a "Copy" button. The link "Add to the authenticator app" is the `otpauth` URI. After a login or an account is made, the page returns to the start screen.
- **W4** The admin view: the Accounts panel and the reset (S13, S14), with the reset code shown once in a dialog.
- **W5** Every new text exists in PL and EN (`web/strings.js`), and usernames are always HTML-escaped (`esc`).
- **W6** `test/web/mock-server.mjs` (and `mock-admin.mjs`) serve the account endpoints with a fixed secret and a known valid code. `test/web/ui.test.mjs` covers create, a wrong code, login, logout, too many tries, the reset in the admin view and the reset-code setup. It also checks that with `accounts: false` nothing of it appears.

## Home-network HTTPS (L20; `deploy/`, `docs/lan-https.md`)

- **N1** `deploy/caddy-install.sh` downloads one pinned Caddy release for linux-amd64 into `~/ps/bin/caddy`. It checks the file against the release's published SHA-512 checksum and refuses on a mismatch. It needs no root.
- **N2** `deploy/prodesk1.sh --https [--https-port 8443]` keeps the server on `127.0.0.1:<port>` and also (re)starts Caddy from a Caddyfile it writes under `~/ps/caddy/`. Caddy listens on `192.168.68.129:<https-port>` with `tls internal` and `skip_install_trust` (no root, no system trust store). It forwards to the server and keeps the `Host` header, so invite links carry the HTTPS address. `--https` together with `--host` other than `127.0.0.1` is refused, so plain HTTP is never open on the home network at the same time.
- **N3** `docs/lan-https.md`: where Caddy's root certificate lives (`~/.local/share/caddy/pki/authorities/local/root.crt` of claude-admin). It covers how to install it once on Android (Settings › Security › Encryption and credentials › Install a certificate › CA certificate) and on iOS (open the file, install the profile, then Settings › General › About › Certificate Trust Settings), how to stop Caddy, and that the port is never forwarded to the internet.
- **N4** With its new option `--accounts`, `deploy/prodesk1.sh` passes `--accounts-key-file ~/ps/accounts-key`. It creates the file once with `openssl rand -hex 32` (mode 600) when it is missing, and never overwrites it.

## 📝 Acceptance

- `test/TotpSpec.hs`: the RFC 6238 SHA-1 test vectors (8 digits truncated to 6, plus the 6-digit HOTP values of RFC 4226 Appendix D); base32 round trip; the ±1 step window; `lastStep` refuses the same and older steps; AES-GCM seal and open round trip; a wrong key, a wrong username (associated data) and a flipped byte all fail to open.
- `test/QrCodeSpec.hs`: golden matrices for fixed inputs across several versions, produced by an independent reference encoder and committed as fixtures; the finder, timing and format bits in place; the version chosen is the smallest that fits.
- `test/AccountSpec.hs`, using a fake clock and a fixed random source:
  - setup → confirm creates the account and sets the cookie with all of L10's attributes;
  - a wrong code creates nothing; five wrong codes drop the setup; a taken or invalid username is refused;
  - login with a correct code; the same code again is refused; the L7 lock at failures 5, 6 and 7, and `retryAfter`; the same answers for an unknown username;
  - a visit at 29 days keeps the login and restarts the 30 days; at 30 days without a visit the code is asked again;
  - logout ends one session and the others stay; a 21st login drops the oldest;
  - `X-Browser-Id` and `X-Admin-Token` do not log in;
  - the admin list and reset; after a reset every session is refused and the old secret's codes are refused; setup with the reset code; a wrong or expired reset code is refused; the admin paths without the token give `401`;
  - the store: a written account is read back after a "restart"; a file with an unknown `format` or a wrong key is skipped and the name stays taken; no file contains the secret in plain text, a session token or a reset code;
  - with accounts off, every account path gives `404` and Config has `accounts: false`.
- `test/ApiSpec.hs`, `PvpSpec.hs`, `HistorySpec.hs`, `RulesSpec`, `AgreementSpec` and `BotSpec` stay green unchanged.
- `node web/check.mjs` passes, with the new UI tests.
- A browser check through the configured provider, on the real server behind Caddy (L20), at desktop size and at 360 px, records: create with the QR code, confirm, "Logged in as", logout, login, too many tries, and the admin reset with the reset-code setup. A real authenticator app is out of reach for the agent, so the check computes the codes from the setup key with the server's TOTP. The owner's phone test of N3 and a real app is noted as a manual step.
- `docs/api.md`, `test/AccountSpec.hs`, `test/web/mock-server.mjs` and `web/` change together (`BACKWARD_COMPATIBILITY.md`).

## 📝 Risks

- **A stolen accounts key and `DIR` together reveal every secret.** The key file is outside `DIR`, mode 600, and never in backups of `DIR`. Changing the key needs re-encryption, which this spec does not offer. Replacing the key file without that makes every account unreadable (they are skipped and kept, L16). The way out is the admin reset.
- **A stolen session cookie works until logout, the reset or 30 days without use** (R21; D51's review trigger "if a stolen login is used"). `HttpOnly` keeps scripts from it; `Secure` keeps it off plain HTTP.
- **Lockout as a nuisance.** Anyone can lock a username's login for up to 24 h by sending wrong codes (L7). Logins already made on devices keep working. The administrator's reset lifts the lock, so a player locked out can use the reset code at once (guessing a 10-character reset code is out of reach, 31¹⁰ codes); a restart lifts every lock. Accepted for a small site.
- **Account names are public knowledge to anyone trying `setup`** (`username-taken`). This is inherent to choosing a name.
- **A new dependency, `crypton`** (with `ram`). It is widely used (through `tls`), pinned by cabal bounds, and built from Hackage in CI and on prodesk1.
- **Caddy on prodesk1 is a third-party binary.** It is pinned and checksum-verified (N1), runs as claude-admin without root, and serves the home network only.
- **Q24 is not answered.** Login stays off on the public server (L1) until it is.

## 📝 Resolved assumptions (autonomous defaults)

| # | Open question | Default taken | Override by |
|---|---|---|---|
| A1 | How login is switched on (L1) | a key-file flag; off without it | owner comment on the spec PR |
| A2 | The lockout curve (L7) | 5 free tries, then 15 min doubling to 24 h, per username | owner |
| A3 | Username limits (L9) | 3–20 characters, `a–z 0–9 _ - .`, case-insensitive | owner |
| A4 | What a visit is (L11) | a page load (`GET /account`) | owner |
| A5 | The admin stays a token (L14) | yes: R18, D32, D34 and N11 unchanged | owner |
| A6 | The reset (L15) | in the admin view, with a one-time reset code valid for 7 days, and no CLI command | owner |
| A7 | D37 with login (L16) | unchanged: an unfinished game is not restored after a restart | owner |
| A8 | Sessions per account (L12) | at most 20 | owner |
| A9 | `Secure` on the home network (L20) | HTTPS by Caddy on prodesk1 | **the owner's choice, 2026-12-24** |

## 📋 Implementation Plan

### Phase 1 — Pure parts (`src/PaperSoccer/Totp.hs`, `QrCode.hs`, new; `paper-soccer.cabal`)
1. `Totp`: base32, HOTP/TOTP, the verify window with `lastStep`, the `otpauth` URI, and AES-GCM seal/open of a secret under the accounts key with the username as associated data; `test/TotpSpec.hs`.
2. `QrCode`: byte mode, error correction M, versions 1–10, masks and format and version bits; `test/QrCodeSpec.hs` with golden fixtures.

### Phase 2 — Server (`src/PaperSoccer/Account.hs` new, `Server.hs`, `Api.hs`, `app/Main.hs`)
3. The account store: load, atomic write, sessions, pending setups, the L7 counter and the reset; pure where it can be, with the clock and the random source passed in.
4. Routes `/account…` and `/admin/accounts…` with the cookie (`Set-Cookie` needs headers on the answer, so the account routes return them beside the JSON). Config `accounts`; the `--accounts-key-file` flag and its start-up checks.
5. `test/AccountSpec.hs` (Acceptance), `docs/api.md`, `README.md` and the `BACKWARD_COMPATIBILITY.md` rows (store, flag, wire).

### Phase 3 — Client (`web/app.js`, `api.js`, `strings.js`, `app.css`, `admin.js`, `test/web/*`)
6. Header and the `#account` screen with the QR code, create, confirm and login (W1–W3, W5).
7. The admin Accounts panel and reset (W4); mock server and UI tests (W6).

### Phase 4 — Home-network HTTPS and integration (`deploy/`, `docs/lan-https.md`)
8. `deploy/caddy-install.sh`, `deploy/prodesk1.sh --https` and `--accounts`, `docs/lan-https.md` (N1–N4).
9. The real server behind Caddy, the browser check (Acceptance), and the `CHANGELOG.md` entry.

## 📝 Addendum — a request to delete an account (#417, 2026-12-30)

A player who lost the phone with the app, and has no copy of the key, can neither log in nor delete the account (#408 needs a fresh code). The privacy page now has a short form that asks for a named account to be deleted. A request deletes nothing by itself: it waits 30 days, any use of the account cancels it, and then the administrator decides. Out of scope: deleting automatically, recovering an account, backup codes, a message field, email, CAPTCHA.

**Endpoint.** `POST /api/v1/account/delete-request` `{"username": "…"}`, no login. `Content-Type: application/json` is required like every account `POST` (L13); past that every request answers the same `200 {"requested": true}`: a real account, an unknown or malformed name or body, an account with a request already, a request over a limit. The answer is held until at least 50 ms after the request arrived, so the account file's write does not show in the timing.

**States** of an account's request (fields of the account file, `format` stays 1, each written only when set):

| State | File | Enters by | Leaves by |
|---|---|---|---|
| none | — | — | a request within the limits → waiting |
| waiting | `deleteRequestedAt` | a request | a use → cancelled; the admin rejects → rejected; the admin deletes → gone |
| ready (derived) | `deleteRequestedAt` older than 30 days | time | the same as waiting; nothing happens by itself |
| cancelled | `deleteRequestClosedAt`, `deleteRequestCancelled: true` | a use | the player's page sends `delete-notice-seen` (the notice goes); a new request is taken 30 days after `deleteRequestClosedAt` |
| rejected | `deleteRequestClosedAt` | `POST /api/v1/admin/accounts/{username}/reject-delete` | a new request is taken 30 days after it |

**A use** is a login, a visit with a valid session (`GET /api/v1/account`) and a confirmed reset (`confirm` of a reset-code setup). The cancellation is written at once, not on the hourly visit cadence (L11). A use cancels a ready request too, as long as the administrator has not decided. The administrator's reset alone is not a use. A device that is still logged in cancels the player's own request by opening the game; the form says so and advises logging out there first. The player is told once: Account answers carry `deleteRequestCancelled: true` until the client sends `POST /api/v1/account/delete-notice-seen`; the game page shows the notice and sends that at once.

**Limits** (in memory, starting again at a restart): one waiting request per account; a new one 30 days after a cancellation or a rejection; 3 requests per network address in 24 hours (all requests count, whatever they name); 50 saved requests a day for the site. Above a limit nothing is saved and the answer is the same.

**The network address and the trusted proxy.** The server sits behind a reverse proxy (Caddy on the same machine, N2), so the connection's own address is the proxy's. The address used is the connection's own, unless the connection comes from a trusted proxy: loopback (`127.0.0.0/8`, `::1`, `::ffff:127.x`) always, plus each `--trusted-proxy ADDR`. From a trusted proxy it is the last address of the last `X-Forwarded-For` header, the one the proxy appended; addresses a client wrote before it are never believed. It is held only in memory, as a SHA-256 with a random salt made at start, for 24 hours, and never written to disk or to a log. Known limit: an IPv6 client with many addresses gets 3 requests per address; the site-wide 50 a day still holds.

**The administrator.** AccountRow's `deleteRequest` (`{requestedAt, readyAt, ready}` or `null`) shows a waiting request, `ready` after 30 days; the admin view lists it with its date, counts waiting and ready requests above the table, and offers "Reject the request" beside Reset and Delete. Deleting is the existing #408 deletion (the request goes with the file). Nothing is deleted without the administrator.

**Privacy page.** The form sits in "Usunięcie konta i twoje prawa", one field and a button, PL and EN, usable by keyboard, fitting 375 px; a network failure says the request was not sent. The lost-phone paragraph points to the form; the page says the request's dates are stored with the account and that network addresses are held briefly in memory against spam, never on disk or in logs.

**Known limits.** The form does not fully hide whether an account exists (setup already answers `username-taken`). It does not replace the operator's name and contact (`--operator-file`), and the GDPR expects an answer within a month as a rule, so the administrator decides promptly once the 30 days have passed.

**Tests.** `test/AccountSpec.hs` › "a request to delete an account (#417)": the same answer and no save for unknown and malformed names, the date in the admin list and after a restart, the content-type rule, the per-account, per-address (trusted and untrusted proxy) and site limits, a login and a visit cancelling (a visit written at once, a restart keeping it; an ended session not a use), a confirmed reset cancelling, the 30-day boundary of `ready` and of a new request, reject and delete with the admin token only. `test/web/ui.test.mjs`: the form (keyboard, PL and EN, 375 px, a network failure, accounts off), the admin view (waiting, ready, reject) and the once-shown notice.
