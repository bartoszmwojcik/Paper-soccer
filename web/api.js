/* api.js — the client of the v1 game API (docs/api.md). Plain request and
 * response, same origin, no SSE (ADR 0001 §5). The server is the only source
 * of rules; this module only carries JSON. */

const BASE = "/api/v1";

/** An API failure: `status` is the HTTP status (0 = no connection), `code` and
 * `reason` come from the Error body when the server sent one, and `retryAfter`
 * (whole seconds) with `429 too-many-attempts`. */
export class ApiError extends Error {
  constructor(status, code, reason, message, retryAfter) {
    super(message || code || "request failed");
    this.status = status; this.code = code || null; this.reason = reason || null;
    this.retryAfter = typeof retryAfter === "number" && retryAfter >= 0 ? retryAfter : null;
  }
}

/* ---------- The admin token and the browser id (spec 2026-12-07-admin-view, C2) ---------- */
const TOKEN_KEY = "paper-soccer.adminToken";
const BROWSER_KEY = "paper-soccer.browserId";
const BROWSER_ID = /^[0-9a-f]{32}$/;
let pageBrowserId = null;          // the id for this page when localStorage is not there (private mode)

/** The stored admin token, or null. */
export function adminToken() {
  try { return localStorage.getItem(TOKEN_KEY) || null; } catch { return null; }
}
/** Stores the admin token (C1). Returns false when localStorage refuses it. */
export function setAdminToken(token) {
  try { localStorage.setItem(TOKEN_KEY, token); return true; } catch { return false; }
}
/** Log out: forgets the admin token. */
export function clearAdminToken() {
  try { localStorage.removeItem(TOKEN_KEY); } catch { /* private mode: nothing stored */ }
}

/** This browser's anonymous id: 16 random bytes as 32 lowercase hex characters,
 * made on the first request that starts something and kept in localStorage (or
 * for the page only, in private mode). It only counts distinct browsers. */
export function browserId() {
  try {
    const kept = localStorage.getItem(BROWSER_KEY);
    if (kept && BROWSER_ID.test(kept)) return kept;
  } catch { /* private mode */ }
  if (!pageBrowserId) {
    const bytes = new Uint8Array(16);
    crypto.getRandomValues(bytes);
    pageBrowserId = Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
  }
  try { localStorage.setItem(BROWSER_KEY, pageBrowserId); } catch { /* private mode: the page keeps it */ }
  return pageBrowserId;
}

/* The headers of a request that starts a game, series, match or bot series. */
function startHeaders() {
  const h = { "X-Browser-Id": browserId() }, token = adminToken();
  if (token) h["X-Admin-Token"] = token;
  return h;
}
/* The header of an admin request. */
function adminHeaders() {
  const token = adminToken();
  return token ? { "X-Admin-Token": token } : {};
}

async function call(method, path, body, extra) {
  let res;
  try {
    const headers = body !== undefined ? { "Content-Type": "application/json", Accept: "application/json" } : { Accept: "application/json" };
    res = await fetch(BASE + path, {
      method,
      headers: Object.assign(headers, extra || {}),
      body: body !== undefined ? JSON.stringify(body) : undefined
    });
  } catch (e) {
    throw new ApiError(0, "network", null, String(e && e.message || e));
  }
  let data = null;
  try { data = await res.json(); } catch { /* empty or not JSON */ }
  if (!res.ok) {
    const err = data && data.error ? data.error : {};
    throw new ApiError(res.status, err.code, err.reason, err.message, err.retryAfter);
  }
  return data;
}

export const getConfig = () => call("GET", "/config");
/** newGame({size, level, first}) — every field optional (defaults from config). */
export const newGame = (opts) => call("POST", "/games", opts || {}, startHeaders());
export const getGame = (id) => call("GET", "/games/" + encodeURIComponent(id));
export const pass = (id, to, hold) => call("POST", "/games/" + encodeURIComponent(id) + "/passes", hold ? { to: { x: to.x, y: to.y }, hold: true } : { to: { x: to.x, y: to.y } });
/** Held passes (#440): take back the newest held pass, or confirm the finished move;
 * `n` is how many passes this page sees held, so a repeated press changes nothing. */
export const unpass = (id, n) => call("POST", "/games/" + encodeURIComponent(id) + "/passes/undo", { pending: n });
export const confirmMove = (id, n) => call("POST", "/games/" + encodeURIComponent(id) + "/confirm", { pending: n });
export const resign = (id) => call("POST", "/games/" + encodeURIComponent(id) + "/resign", {});
/** A takeback in a training game (E61-S03): the Game with the human to move again;
 * 409 `not-training`, `nothing-to-take-back` or `busy`. */
export const takeback = (id) => call("POST", "/games/" + encodeURIComponent(id) + "/takeback", {});

/* Creator mode (docs/api.md, "Match"): two catalogue bots play each other, one
 * complete move per `next` request. The endpoints answer 404 with the switch off. */
/** newMatch({first, second, size, seed}) — `first` and `second` are catalogue ids. */
export const newMatch = (opts) => call("POST", "/matches", opts, startHeaders());
export const getMatch = (id) => call("GET", "/matches/" + encodeURIComponent(id));
export const nextMove = (id) => call("POST", "/matches/" + encodeURIComponent(id) + "/next");

/* A series (docs/api.md, "Series", E05): best of 3 or 5 against one bot. Its
 * games are ordinary Games, played through the game endpoints above. `next`
 * answers 409 `game-not-over` or `series-over`; a forgotten series 404. */
/** newSeries({bestOf, size, level}) — `bestOf` is 3 or 5; the server draws who starts. */
export const newSeries = (opts) => call("POST", "/series", opts, startHeaders());
export const getSeries = (id) => call("GET", "/series/" + encodeURIComponent(id));
export const nextSeries = (id) => call("POST", "/series/" + encodeURIComponent(id) + "/next");

/* Creator mode: a series between two catalogue bots ("MatchSeries"). Its
 * matches are ordinary Matches, played with `nextMove`. */
/** newMatchSeries({bestOf, size, bots: [a, b], seed}) */
export const newMatchSeries = (opts) => call("POST", "/match-series", opts, startHeaders());
export const getMatchSeries = (id) => call("GET", "/match-series/" + encodeURIComponent(id));
export const nextMatchSeries = (id) => call("POST", "/match-series/" + encodeURIComponent(id) + "/next");

/* The admin view (spec 2026-12-07-admin-view, E38): every call sends the stored
 * token as X-Admin-Token. Without the server's token file they answer 404, with
 * a wrong or missing token 401 `unauthorized`. */
const query = (o) => {
  const q = new URLSearchParams();
  for (const [k, v] of Object.entries(o || {})) if (v !== undefined && v !== null && v !== "" && v !== false) q.set(k, v === true ? "1" : String(v));
  const s = q.toString();
  return s ? "?" + s : "";
};
/** {admin: true, dataDir: bool} */
export const adminSession = () => call("GET", "/admin/session", undefined, adminHeaders());
/** adminEntries({kind, state, hideAdmin, offset, limit}) → EntryList */
export const adminEntries = (opts) => call("GET", "/admin/entries" + query(opts), undefined, adminHeaders());
/** adminEntry(kind, id) → EntryDetail */
export const adminEntry = (kind, id) => call("GET", "/admin/entries/" + encodeURIComponent(kind) + "/" + encodeURIComponent(id), undefined, adminHeaders());
/** adminStats({hideAdmin}) → Stats */
export const adminStats = (opts) => call("GET", "/admin/stats" + query(opts), undefined, adminHeaders());

/* Person vs person (spec 2026-12-24-person-vs-person, E52): a PvpGame under
 * /pvp. Create and join answer with the `seatToken` of the seat just taken; it
 * is kept in localStorage under `paper-soccer.pvp.<id>` as {role, token} (P7)
 * and sent as X-Seat-Token on every GET, pass and resignation of that game.
 * A browser without it reads the game as a viewer. */
const SEAT_PREFIX = "paper-soccer.pvp.";
/** The stored seat of PvP game `id`: {role: "host"|"guest", token}, or null. */
export function pvpSeat(id) {
  try {
    const s = JSON.parse(localStorage.getItem(SEAT_PREFIX + id) || "null");
    return s && (s.role === "host" || s.role === "guest") && typeof s.token === "string" && s.token ? s : null;
  } catch { return null; }
}
function keepSeat(id, role, token) {
  try { localStorage.setItem(SEAT_PREFIX + id, JSON.stringify({ role, token })); } catch { /* private mode: this page only reads */ }
}
/** Forgets the stored seat of PvP game `id`. */
export function forgetPvpSeat(id) {
  try { localStorage.removeItem(SEAT_PREFIX + id); } catch { /* private mode */ }
}
const seatHeaders = (id) => { const s = pvpSeat(id); return s ? { "X-Seat-Token": s.token } : {}; };
const pvpPath = (id) => "/pvp/" + encodeURIComponent(id);
/** newPvp({size, nickname}) → the host's PvpGame (201); the seat is stored. */
export async function newPvp(opts) {
  const g = await call("POST", "/pvp", opts, startHeaders());
  if (g && g.id && g.seatToken) keepSeat(g.id, "host", g.seatToken);
  return g;
}
export const getPvp = (id) => call("GET", pvpPath(id), undefined, seatHeaders(id));
/** pvpByCode(code) → the viewer's PvpGame of a waiting game by its 6-character
 * join code (the server ignores spaces, dashes and case); 404 for an unknown
 * code, 409 `invite-expired` or `game-taken`. */
export const pvpByCode = (code) => call("GET", "/pvp/code/" + encodeURIComponent(code));
/** joinPvp(id, nickname) → the guest's PvpGame; the seat is stored. */
export async function joinPvp(id, nickname) {
  const g = await call("POST", pvpPath(id) + "/join", { nickname }, startHeaders());
  if (g && g.seatToken) keepSeat(id, "guest", g.seatToken);
  return g;
}
export const pvpPass = (id, to, hold) => call("POST", pvpPath(id) + "/passes", hold ? { to: { x: to.x, y: to.y }, hold: true } : { to: { x: to.x, y: to.y } }, seatHeaders(id));
export const pvpUnpass = (id, n) => call("POST", pvpPath(id) + "/passes/undo", { pending: n }, seatHeaders(id));
export const pvpConfirm = (id, n) => call("POST", pvpPath(id) + "/confirm", { pending: n }, seatHeaders(id));
export const pvpResign = (id) => call("POST", pvpPath(id) + "/resign", {}, seatHeaders(id));
/* Rematch (#395): POST …/rematch proposes, or accepts the other player's proposal.
 * Once agreed, its answer (and only this seat's own answer) carries
 * `rematch.seatToken`, this seat's token of the new game `rematch.game`: it is stored
 * like a seat taken by create or join. The start headers go along, so the new
 * game's history marks come from this request (E54). */
export async function pvpRematch(id) {
  const g = await call("POST", pvpPath(id) + "/rematch", {}, Object.assign(startHeaders(), seatHeaders(id)));
  const r = g && g.rematch;
  if (r && r.state === "agreed" && r.game && r.seatToken && g.you) keepSeat(r.game, g.you, r.seatToken);
  return g;
}
/** pvpRematchCancel(id): declines the other player's proposal, or withdraws this seat's own. */
export const pvpRematchCancel = (id) => call("POST", pvpPath(id) + "/rematch/cancel", {}, seatHeaders(id));

/* Accounts (spec 2026-12-24-login-authenticator-code, W1): a username and a
 * 6-digit code from an authenticator app. The login is the `ps_session` cookie,
 * which the server sets and clears; it travels on its own (same origin) and the
 * page never reads it (it is HttpOnly). Every account POST sends a JSON body, so
 * it carries Content-Type: application/json (L13). With accounts off (Config
 * `accounts: false`) every path answers 404. */
/** account() → {account: {username, createdAt}} or {account: null}; a visit (L11). */
export const account = () => call("GET", "/account");
/** setup(username, resetCode?) → Setup {setupId, username, secret, otpauth, qr, expiresAt}. */
export const setup = (username, resetCode) => call("POST", "/account/setup", resetCode ? { username, resetCode } : { username });
/** confirm(setupId, code, storeGames?) → {account} (201); the server sets the session cookie.
 * `storeGames` (#409) is the new account's box; left out (a reset setup) it is not sent. */
export const confirm = (setupId, code, storeGames) => call("POST", "/account/confirm", typeof storeGames === "boolean" ? { setupId, code, storeGames } : { setupId, code });
/** login(username, code) → {account}; the server sets the session cookie. */
export const login = (username, code) => call("POST", "/account/login", { username, code });
/** logout() → {account: null}; ends this device's login only (L12). */
export const logout = () => call("POST", "/account/logout", {});
/* Own history (spec 2026-12-25-own-game-history, W1): only for the session's own
 * account; no admin token and no browser id grant anything here (H8). The two
 * reads are not a visit (H3). */
/** storeGames(on) → {account} with the saved `storeGames` (R1); 401 without a login. */
export const storeGames = (on) => call("POST", "/account/store-games", { on: !!on });
/** saveGame(kind, id) → {saved: {kind, id}} (#415): saves one finished game ("game" against the bot,
 * or "pvp") to the logged-in account, so it is in "Moje gry". The proof of who played goes with it:
 * this browser's id for a game against the bot, the stored seat token for a pvp game. 401 without a
 * login; 403 `not-your-game`, 404 (gone from the server), 409 `game-not-over`, `seat-taken`,
 * `training-not-saved`. */
export function saveGame(kind, id) {
  const extra = {};
  if (kind === "pvp") { const seat = pvpSeat(id); if (seat) extra["X-Seat-Token"] = seat.token; }
  else extra["X-Browser-Id"] = browserId();
  return call("POST", "/account/games", { kind, id }, extra);
}
/** deleteAccount(code) → {account: null} (#408): a fresh code deletes the session's account; the server clears the cookie. */
export const deleteAccount = (code) => call("POST", "/account/delete", { code });
/** ownHistory(offset, limit) → EntryList of the own games and series, newest first (H6); 401 without a login. */
export const ownHistory = (offset, limit) => call("GET", "/account/history" + query({ offset, limit }));
/** ownEntry(kind, id) → EntryDetail (H7); 401 without a login, 404 for anything not the account's own. */
export const ownEntry = (kind, id) => call("GET", "/account/history/" + encodeURIComponent(kind) + "/" + encodeURIComponent(id));
/** adminAccounts() → {accounts: [AccountRow]} (S13). */
export const adminAccounts = () => call("GET", "/admin/accounts", undefined, adminHeaders());
/** adminReset(username) → {username, resetCode, resetExpiresAt} (S14). It sends
 * `{}` so it carries Content-Type: application/json like every account POST. */
export const adminReset = (username) => call("POST", "/admin/accounts/" + encodeURIComponent(username) + "/reset", {}, adminHeaders());
/** deleteRequest(username) → {requested: true} (#417): asks, without a login, for a named account to be
 * deleted. The answer is the same whether or not the account exists or a limit was reached. */
export const deleteRequest = (username) => call("POST", "/account/delete-request", { username });
/** deleteNoticeSeen() → {account} (#417): the player was shown that a deletion request was cancelled. */
export const deleteNoticeSeen = () => call("POST", "/account/delete-notice-seen", {});
/** adminRejectDelete(username) → {username, deleteRequest: null} (#417); 404 when no request waits. */
export const adminRejectDelete = (username) => call("POST", "/admin/accounts/" + encodeURIComponent(username) + "/reject-delete", {}, adminHeaders());
/** adminDeleteAccount(username) → {username, deleted: true} (#408); `409 account-unreadable` for a file the server could not read. */
export const adminDeleteAccount = (username) => call("POST", "/admin/accounts/" + encodeURIComponent(username) + "/delete", {}, adminHeaders());

/* Tournaments (E64–E66, docs/api.md "Tournaments"): only with accounts on. Every POST
 * sends a JSON body (Content-Type: application/json) and travels with the session
 * cookie, as the account POSTs do; none of them is a visit. */
const tourPath = (id) => "/tournaments/" + encodeURIComponent(id);
/** tournaments() → {tournaments: [TournamentSummary]}: the session's own, newest first; 401 without a login. */
export const tournaments = () => call("GET", "/tournaments");
/** newTournament({title, size, bestOf, hours, bots, play, name}) → Tournament (201); 400, 401, 409 `too-many-tournaments`. */
export const newTournament = (opts) => call("POST", "/tournaments", opts);
/** getTournament(id) → Tournament; 404 for an unknown id. */
export const getTournament = (id) => call("GET", tourPath(id));
/** joinTournament(id, name) → Tournament; 400 `nickname`, 401, 404, 409 `sign-up-closed` or `tournament-full`. */
export const joinTournament = (id, name) => call("POST", tourPath(id) + "/join", { name });
/** startTournament(id) → Tournament, running; 403 `not-creator`, 409 `sign-up-closed` or `too-few-contestants`. */
export const startTournament = (id) => call("POST", tourPath(id) + "/start", {});
/** playMatch(id, no) → {tournament, game}: the game of the match to play, {kind: "game", id} against a bot or
 * {kind: "pvp", id, seatToken} against a person. A pvp seat is stored like one taken by create or join: the
 * host's when the session opened the game (`live.by` is its contestant number), else the guest's.
 * 403 `not-your-match`, 409 `match-closed`. */
export async function playMatch(id, no) {
  const r = await call("POST", tourPath(id) + "/matches/" + encodeURIComponent(no) + "/play", {});
  const g = r && r.game, tr = r && r.tournament;
  if (g && g.kind === "pvp" && g.id && g.seatToken) {
    const m = tr && Array.isArray(tr.matches) ? tr.matches.find((x) => x.no === Number(no)) : null;
    const meNo = tr && tr.you ? tr.you.no : null;
    const host = !m || !m.live || m.live.by === null || m.live.by === undefined || m.live.by === meNo;
    keepSeat(g.id, host ? "host" : "guest", g.seatToken);
  }
  return r;
}
