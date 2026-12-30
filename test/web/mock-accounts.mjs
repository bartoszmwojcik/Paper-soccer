// mock-accounts.mjs — the account endpoints of test/web/mock-server.mjs (spec
// .ai/specs/2026-12-24-login-authenticator-code.md, "Wire format"): setup,
// confirm, login, logout, the visit (GET /api/v1/account) and the admin list and
// reset, with the spec's shapes, status codes and error codes.
//
// DEV / TEST TOOL ONLY. Everything is in memory. The differences from the server:
// - Every setup gets the same fixed secret, SECRET below, so a test knows it.
// - A code is accepted when it is one of TEST_CODES, or the real TOTP of SECRET
//   (RFC 6238: SHA-1, 6 digits, 30 s, ±1 step), so an authenticator app works
//   with the mock too. Each test code is accepted once per account (L6: a used
//   code is refused like a wrong one); a TOTP code only for a step after the last.
// - The `qr` rows are a QR-shaped pattern (finders, timing, data from a hash of
//   the URI) that does NOT scan; the setup key is the way in on the mock.
// - The cookie has the spec's attributes (L10). Chrome keeps a `Secure` cookie
//   from http://127.0.0.1, which it counts as a secure origin.
// The failure count (L7), the lock and its `retryAfter`, the pending setup's
// 10 minutes and its five tries, the reset code's 7 days and `username-taken`
// follow the spec.
//
//   createAccounts({ now, historyGames, forget }) → { handle(method, path, body, token) → {status, body, cookie?} | null,
//                               adminList(), adminReset(username), adminDelete(username), adminReject(username),
//                               ageDeleteRequest(username, days), expireSetups(),
//                               sessionUser(token), markFor(token), stores(username), countOpen(username) }
// Own history (spec 2026-12-25-own-game-history, E54): every account has the box
// `storeGames` (confirm's `storeGames: true` ticks it at creation, #409; POST /api/v1/account/store-games
// {"on": true | false} changes it) and a
// counter `historyOpens`; `historyGames(username)` (from mock-server.mjs) counts
// its own entries for the admin AccountRow. markFor/stores/sessionUser are the
// read-only session lookups the game start and the history endpoints use (H2, H3).
// Deleting an account (#408): POST /api/v1/account/delete {"code"} with a valid
// session and a fresh code (a wrong or used one counts toward the lock, as a login),
// and POST /api/v1/admin/accounts/{username}/delete; both call `forget(username)`
// (from mock-server.mjs: the history drops the marks, nicknames and browser ids)
// before the account goes. `now()` gives the time in ms. A 5th wrong code in a row is still answered 401;
// from then on every try is 429 until the lock ends (L7).
// Deletion requests (#417): POST /api/v1/account/delete-request {"username"} answers
// {"requested": true} for any name; a real account without a waiting request, and none
// closed in the last 30 days, gets `deleteRequest` (its time in ms). A login, a visit
// with a live session and a confirmed reset cancel it and set the once-shown notice
// (`deleteRequestCancelled` on the Account until POST /api/v1/account/delete-notice-seen).
// The admin row carries deleteRequest {requestedAt, readyAt, ready} or null, and
// POST /api/v1/admin/accounts/{username}/reject-delete removes it (adminReject). The mock
// keeps no per-address or site limits (the server's AccountSpec covers them);
// ageDeleteRequest(username, days) (POST /__mock/account/age-delete-request) moves a
// request back in time so the admin sees it ready.
import { createHash, createHmac, randomBytes } from "node:crypto";

export const SECRET = "JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP";
export const TEST_CODES = ["123456", "234567", "345678", "456789", "567890", "678901", "789012", "890123", "901234", "012345"];
const MIN = 60000, DAY = 24 * 60 * MIN;
const SESSION_DAYS = 30, MAX_SESSIONS = 20, SETUP_MS = 10 * MIN, RESET_MS = 7 * DAY;
const RESET_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"; // the join-code alphabet (no 0/O, 1/I/L)
const COOKIE = "ps_session";
const iso = (ms) => new Date(ms).toISOString();

/* ---------- TOTP of the fixed secret (so a real app works with the mock) ---------- */
function base32(s) {
  const A = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
  let bits = "";
  for (const c of s) bits += A.indexOf(c).toString(2).padStart(5, "0");
  const out = [];
  for (let i = 0; i + 8 <= bits.length; i += 8) out.push(parseInt(bits.slice(i, i + 8), 2));
  return Buffer.from(out);
}
function hotp(key, counter) {
  const msg = Buffer.alloc(8);
  msg.writeBigUInt64BE(BigInt(counter));
  const h = createHmac("sha1", key).update(msg).digest();
  const o = h[h.length - 1] & 15;
  return String((h.readUInt32BE(o) & 0x7fffffff) % 1000000).padStart(6, "0");
}
const KEY = base32(SECRET);

/* ---------- A QR-shaped (not scannable) module matrix: rows of 0/1, no quiet zone ---------- */
function fakeQr(text) {
  const n = 41; // version 6
  const m = Array.from({ length: n }, () => new Array(n).fill(0));
  let h = createHash("sha256").update(text).digest(), hi = 0, bit = 0;
  const next = () => { if (bit === 8) { bit = 0; hi++; if (hi === h.length) { h = createHash("sha256").update(h).digest(); hi = 0; } } return (h[hi] >> bit++) & 1; };
  for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) m[y][x] = next();
  const finder = (ox, oy) => {
    for (let y = -1; y <= 7; y++) for (let x = -1; x <= 7; x++) {
      const X = ox + x, Y = oy + y;
      if (X < 0 || Y < 0 || X >= n || Y >= n) continue;
      const ring = Math.max(Math.abs(x - 3), Math.abs(y - 3));
      m[Y][X] = ring === 4 || ring === 2 ? 0 : 1;
    }
  };
  finder(0, 0); finder(n - 7, 0); finder(0, n - 7);
  for (let i = 8; i < n - 8; i++) { m[6][i] = m[i][6] = i % 2 === 0 ? 1 : 0; }
  return m.map((r) => r.join(""));
}

export function createAccounts({ now, historyGames = () => 0, forget = () => {} }) {
  const accounts = new Map();      // username → {username, createdAt, state, used: Set, lastStep, sessions: Map(token → {createdAt, lastSeenAt}), reset: {code, expiresAt} | null}
  const pending = new Map();       // setupId → {username, expiresAt, tries, reset: bool}
  const failures = new Map();      // username → {n, until}
  const tokenOwner = new Map();    // session token → username

  const err = (status, code, message, extra) => ({ status, body: { error: Object.assign({ code }, extra && extra.reason ? { reason: extra.reason } : {}, { message }, extra && extra.retryAfter !== undefined ? { retryAfter: extra.retryAfter } : {}) } });
  const bad = (reason) => err(400, "bad-request", "malformed " + reason, { reason });
  const accountBody = (a) => ({ account: { username: a.username, createdAt: a.createdAt, storeGames: a.storeGames === true, deleteRequestCancelled: a.deleteNotice === true } });
  /* #417: any use of the account cancels a waiting deletion request; the player is told once. */
  const WAIT_MS = 30 * DAY;
  function useAccount(a) {
    if (a.deleteRequest === undefined || a.deleteRequest === null) return;
    Object.assign(a, { deleteRequest: null, deleteClosed: now(), deleteNotice: true });
  }
  const setCookie = (token) => COOKIE + "=" + token + "; Max-Age=" + (SESSION_DAYS * DAY / 1000) + "; Path=/; HttpOnly; Secure; SameSite=Lax";
  const clearCookie = COOKIE + "=; Max-Age=0; Path=/; HttpOnly; Secure; SameSite=Lax";

  /* L9: trimmed, lowercased, 3–20 of a–z 0–9 _ - ., starting with a letter or digit. */
  function username(v) {
    if (typeof v !== "string") return null;
    const u = v.trim().toLowerCase();
    return /^[a-z0-9][a-z0-9_.-]{2,19}$/.test(u) ? u : null;
  }
  const code = (v) => (typeof v === "string" && /^[0-9]{6}$/.test(v.trim()) ? v.trim() : null);

  /* L7: the lock of a username, in seconds left, or 0. */
  function lockLeft(u) {
    const f = failures.get(u);
    return f && f.until > now() ? Math.ceil((f.until - now()) / 1000) : 0;
  }
  function failed(u) {
    const f = failures.get(u) || { n: 0, until: 0 };
    f.n++;
    if (f.n >= 5) f.until = now() + Math.min(DAY, 15 * MIN * 2 ** (f.n - 5));
    failures.set(u, f);
    if (failures.size > 10000) failures.delete(failures.keys().next().value);
  }
  const tooMany = (u) => err(429, "too-many-attempts", "too many wrong codes; try again later", { retryAfter: lockLeft(u) });

  /* Is `c` a good code for an account's (fresh or kept) secret? Marks it used. */
  function accept(rec, c) {
    if (TEST_CODES.includes(c)) {
      if (rec.used.has(c)) return false;
      rec.used.add(c); return true;
    }
    const step = Math.floor(now() / 30000);
    for (const s of [step - 1, step, step + 1]) {
      if (s > rec.lastStep && hotp(KEY, s) === c) { rec.lastStep = s; return true; }
    }
    return false;
  }

  function session(a) {
    const token = randomBytes(32).toString("base64url");
    a.sessions.set(token, { createdAt: now(), lastSeenAt: now() });
    tokenOwner.set(token, a.username);
    if (a.sessions.size > MAX_SESSIONS) {
      const [oldest] = [...a.sessions.entries()].sort((x, y) => x[1].lastSeenAt - y[1].lastSeenAt)[0];
      a.sessions.delete(oldest); tokenOwner.delete(oldest);
    }
    return token;
  }
  /* The account of a cookie's session, or null (and an expired session is dropped). */
  function current(token) {
    const u = token && tokenOwner.get(token), a = u && accounts.get(u), s = a && a.sessions.get(token);
    if (!s) return null;
    if (now() - s.lastSeenAt >= SESSION_DAYS * DAY) { a.sessions.delete(token); tokenOwner.delete(token); return null; }
    return { a, s };
  }

  function setup(b) {
    const u = username(b.username);
    if (!u) return bad("username");
    const a = accounts.get(u);
    const resetCode = typeof b.resetCode === "string" && b.resetCode.trim() ? b.resetCode.replace(/[\s-]/g, "").toUpperCase() : null;
    if (resetCode) {
      if (lockLeft(u)) return tooMany(u);
      if (!a || a.state !== "reset" || !a.reset || a.reset.expiresAt <= now() || a.reset.code !== resetCode) { failed(u); return err(401, "bad-code", "wrong or expired reset code"); }
      failures.delete(u);
    } else if (a) return err(409, "username-taken", "that username is taken");
    if (pending.size >= 1000) {
      for (const [id, p] of pending) if (p.expiresAt <= now()) pending.delete(id);
      if (pending.size >= 1000) return err(503, "busy", "too many pending setups");
    }
    const setupId = randomBytes(16).toString("hex"), expiresAt = now() + SETUP_MS;
    pending.set(setupId, { username: u, expiresAt, tries: 0, reset: !!resetCode, used: new Set(), lastStep: -1 });
    const otpauth = "otpauth://totp/Paper%20soccer:" + encodeURIComponent(u) + "?secret=" + SECRET + "&issuer=Paper%20soccer&algorithm=SHA1&digits=6&period=30";
    return { status: 200, body: { setupId, username: u, secret: SECRET, otpauth, qr: fakeQr(otpauth), expiresAt: iso(expiresAt) } };
  }

  function confirm(b) {
    const c = code(b.code);
    if (c === null) return bad("code");
    const p = typeof b.setupId === "string" ? pending.get(b.setupId) : null;
    if (!p || p.expiresAt <= now()) { if (p) pending.delete(b.setupId); return err(404, "not-found", "no such setup (expired?)"); }
    const a = accounts.get(p.username);
    if (a && !(p.reset && a.state === "reset")) { pending.delete(b.setupId); return err(409, "username-taken", "that username is taken"); }
    if (!accept(p, c)) {
      if (++p.tries >= 5) pending.delete(b.setupId);
      return err(401, "bad-code", "wrong code");
    }
    pending.delete(b.setupId);
    // E54 (H11), #409: a new account starts with confirm's storeGames (only a literal true ticks it);
    // a reset keeps the box and the opens whatever is sent.
    const rec = a || { username: p.username, createdAt: iso(now()), sessions: new Map(), storeGames: b.storeGames === true, historyOpens: 0 };
    Object.assign(rec, { state: "active", used: p.used, lastStep: p.lastStep, reset: null });
    useAccount(rec); // #417: a confirmed reset is a use
    accounts.set(rec.username, rec);
    failures.delete(rec.username);
    return { status: 201, body: accountBody(rec), cookie: setCookie(session(rec)) };
  }

  function login(b) {
    const u = username(b.username);
    if (!u) return bad("username");
    const c = code(b.code);
    if (c === null) return bad("code");
    if (lockLeft(u)) return tooMany(u);
    const a = accounts.get(u);
    if (!a || a.state !== "active" || !accept(a, c)) { failed(u); return err(401, "bad-code", "wrong code"); }
    failures.delete(u);
    useAccount(a); // #417
    return { status: 200, body: accountBody(a), cookie: setCookie(session(a)) };
  }

  /* One request to an /api/v1/account… path; null for a path that is not one. */
  function handle(method, path, b, token) {
    if (path === "/api/v1/account" && method === "GET") {
      const cur = current(token);
      if (!cur) return { status: 200, body: { account: null }, cookie: token ? clearCookie : undefined };
      cur.s.lastSeenAt = now();
      useAccount(cur.a); // #417: a visit with a live session
      return { status: 200, body: accountBody(cur.a), cookie: setCookie(token) };
    }
    if (method !== "POST") return null;
    if (path === "/api/v1/account/delete-request") {
      // #417: the same answer whatever the name; only a real account's request is kept
      const u = username(b.username), a = u && accounts.get(u);
      if (a && (a.deleteRequest === undefined || a.deleteRequest === null) && !(a.deleteClosed && now() - a.deleteClosed < WAIT_MS)) a.deleteRequest = now();
      return { status: 200, body: { requested: true } };
    }
    if (path === "/api/v1/account/delete-notice-seen") {
      const u = sessionUser(token);
      if (!u) return err(401, "unauthorized", "no valid session");
      const a = accounts.get(u);
      a.deleteNotice = false;
      return { status: 200, body: accountBody(a) };
    }
    if (path === "/api/v1/account/store-games") {
      // E54 (R1, H1): a valid session only; not a visit, so no cookie is sent (H3).
      const u = sessionUser(token);
      if (!u) return err(401, "unauthorized", "no valid session");
      if (typeof b.on !== "boolean") return bad("on");
      const a = accounts.get(u);
      a.storeGames = b.on;
      return { status: 200, body: accountBody(a) };
    }
    if (path === "/api/v1/account/delete") return del(b, token);
    if (path === "/api/v1/account/setup") return setup(b);
    if (path === "/api/v1/account/confirm") return confirm(b);
    if (path === "/api/v1/account/login") return login(b);
    if (path === "/api/v1/account/logout") {
      const cur = current(token);
      if (cur) { cur.a.sessions.delete(token); tokenOwner.delete(token); }
      return { status: 200, body: { account: null }, cookie: clearCookie };
    }
    return null;
  }

  /* #408: the marks first, the account last; every session ends and the name is free. */
  function remove(a) {
    forget(a.username);
    for (const t of a.sessions.keys()) tokenOwner.delete(t);
    accounts.delete(a.username);
    failures.delete(a.username);
  }
  /* POST /api/v1/account/delete (#408): a valid session, then a fresh code as at login. */
  function del(b, token) {
    const cur = current(token);
    if (!cur) return err(401, "unauthorized", "no valid session");
    const c = code(b.code);
    if (c === null) return bad("code");
    const u = cur.a.username;
    if (lockLeft(u)) return tooMany(u);
    if (cur.a.state !== "active" || !accept(cur.a, c)) { failed(u); return err(401, "bad-code", "wrong code"); }
    remove(cur.a);
    return { status: 200, body: { account: null }, cookie: clearCookie };
  }
  /* POST /api/v1/admin/accounts/{username}/delete (#408). */
  function adminDelete(name) {
    const a = accounts.get(String(name).toLowerCase());
    if (!a) return err(404, "not-found", "no such account");
    remove(a);
    return { status: 200, body: { username: a.username, deleted: true } };
  }

  /* GET /api/v1/admin/accounts (S13). */
  function adminList() {
    const rows = [...accounts.values()].sort((x, y) => (x.username < y.username ? -1 : 1)).map((a) => {
      const seen = [...a.sessions.values()].map((s) => s.lastSeenAt);
      return { username: a.username, state: a.state, createdAt: a.createdAt, lastSeenAt: seen.length ? iso(Math.max(...seen)) : null, sessions: a.sessions.size,
        storeGames: a.storeGames === true, historyGames: historyGames(a.username), historyOpens: a.historyOpens || 0,
        deleteRequest: typeof a.deleteRequest === "number" ? { requestedAt: iso(a.deleteRequest), readyAt: iso(a.deleteRequest + WAIT_MS), ready: now() - a.deleteRequest >= WAIT_MS } : null };
    });
    return { status: 200, body: { accounts: rows } };
  }
  /* POST /api/v1/admin/accounts/{username}/reset (S14, L15). */
  function adminReset(name) {
    const a = accounts.get(String(name).toLowerCase());
    if (!a) return err(404, "not-found", "no such account");
    for (const t of a.sessions.keys()) tokenOwner.delete(t);
    a.sessions.clear();
    const bytes = randomBytes(10), resetCode = Array.from(bytes, (x) => RESET_ALPHABET[x % RESET_ALPHABET.length]).join("");
    Object.assign(a, { state: "reset", used: new Set(), lastStep: -1, reset: { code: resetCode, expiresAt: now() + RESET_MS } });
    return { status: 200, body: { username: a.username, resetCode, resetExpiresAt: iso(a.reset.expiresAt) } };
  }

  /* POST /api/v1/admin/accounts/{username}/reject-delete (#417): the request goes, the account stays. */
  function adminReject(name) {
    const a = accounts.get(String(name).toLowerCase());
    if (!a) return err(404, "not-found", "no such account");
    if (typeof a.deleteRequest !== "number") return err(404, "not-found", "no deletion request for this account");
    Object.assign(a, { deleteRequest: null, deleteClosed: now() });
    return { status: 200, body: { username: a.username, deleteRequest: null } };
  }
  /* Mock only (#417): a waiting request made `days` earlier (POST /__mock/account/age-delete-request). */
  function ageDeleteRequest(name, days) {
    const a = accounts.get(String(name || "").toLowerCase());
    if (!a || typeof a.deleteRequest !== "number") return false;
    a.deleteRequest -= Math.max(0, Number(days) || 0) * DAY;
    return true;
  }

  /* Mock only: every pending setup expires now (POST /__mock/account/expire-setups). */
  function expireSetups() { const n = pending.size; pending.clear(); return n; }

  /* E54 (H3): the username of a cookie's valid session, read only: it never
   * extends the session, never sets or clears a cookie; null when none. */
  function sessionUser(token) {
    const u = token && tokenOwner.get(token), a = u && accounts.get(u), s = a && a.sessions.get(token);
    if (!s || now() - s.lastSeenAt >= SESSION_DAYS * DAY) return null;
    return a.state === "active" ? a.username : null;
  }
  /* E54 (H2): the username to mark a game started with this cookie, or null. */
  const markFor = (token) => { const u = sessionUser(token); return u && accounts.get(u).storeGames === true ? u : null; };
  /* E54 (H2): is the box of account `u` ticked now (a series' later games)? */
  const stores = (u) => { const a = u && accounts.get(u); return !!(a && a.storeGames === true); };
  /* E54 (H10): one more own entry opened by `u`. */
  function countOpen(u) { const a = accounts.get(u); if (a) a.historyOpens = (a.historyOpens || 0) + 1; }

  return { handle, adminList, adminReset, adminDelete, adminReject, ageDeleteRequest, expireSetups, sessionUser, markFor, stores, countOpen };
}
