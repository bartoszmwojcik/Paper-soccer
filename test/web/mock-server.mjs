#!/usr/bin/env node
// mock-server.mjs — a dependency-free mock of the v1 game API (docs/api.md) that
// also serves web/, so the frontend can be exercised without the Haskell server.
//
//   node test/web/mock-server.mjs [--port 8787] [--host 127.0.0.1] [--seed 1] [--creator] [--admin-token T] [--accounts] [--operator NAME|CONTACT|DAYS] [--engine] [--stub-engine] [--engine-down]
//
// --port 0 binds a free port; the startup line names it.
//
// --creator mimics the server's creator mode: the config lists a short
// `catalogue`, a new game accepts its ids, and the Match resource answers
// (POST /api/v1/matches, GET /api/v1/matches/{id}, POST …/{id}/next). Every
// catalogue bot is the same trivial bot here.
//
// Series (E05, docs/api.md "Series"): POST /api/v1/series, GET …/{id},
// POST …/{id}/next — best of 3 or 5 against one bot; the first game's starting
// side is drawn, then it alternates; `409 game-not-over` / `409 series-over`.
// With --creator also the MatchSeries (POST /api/v1/match-series, GET …/{id},
// POST …/{id}/next): two catalogue bots, seats from the seed and alternating,
// and every match opens with 4 seeded random passes marked `"opening": true`.
//
// DEV / TEST TOOL ONLY. Its small rules model (R01–R07, R12) exists so the mock
// can answer like the server; it is NOT the engine and the browser never sees
// it. The bot is trivial: it scores when it can, avoids its own goal when it
// can, and otherwise picks a random legal pass.
//
// --admin-token T mimics `--admin-token-file` (spec 2026-12-07-admin-view): the
// admin endpoints (GET /api/v1/admin/session, …/entries, …/entries/{kind}/{id},
// …/stats) answer a request whose X-Admin-Token header is T, and 401
// `unauthorized` any other; without the flag they answer 404 like any unknown
// path. Their history is canned (test/web/mock-admin.mjs). The mock reads the
// X-Admin-Token and X-Browser-Id headers of every API request into /__mock/log.
//
// --accounts mimics `--accounts-key-file` (spec 2026-12-24-login-authenticator-code):
// Config has `"accounts": true` and the account endpoints answer (GET
// /api/v1/account, POST …/account/setup, …/confirm, …/login, …/logout, and with
// --admin-token GET /api/v1/admin/accounts and POST …/accounts/{username}/reset).
// Without it Config has `"accounts": false` and they answer 404, as the server
// without the flag. Every setup gets the fixed secret and the known test codes
// of test/web/mock-accounts.mjs (SECRET, TEST_CODES); every account POST needs
// `Content-Type: application/json` (400 `bad-request`, reason `content-type`).
//
// --operator "NAME|CONTACT|DAYS" mimics `--operator-file` (#408): Config.operator is
// {name, contact, backupDays} (DAYS may be empty: backupDays null); without it null.
// --engine (or MOCK_ENGINE=1) mimics a server that found web/engine/engine-wasm.wasm at
// start (E59-S06): Config has `"engine": true`. Without it `"engine": false`, the default,
// whatever web/engine/ holds. Static `.wasm` files are served as application/wasm.
// --stub-engine (UI tests only) serves test/web/stub-engine.mjs, a canned engine Worker
// with no wasm, in place of web/engine/worker.mjs; it implies --engine. --engine-down
// (UI tests only, also implies --engine) serves a Worker that answers {ready: false}, an
// engine that does not start, whatever web/engine/ holds.
//
// Training games (E61, docs/api.md "Training games"): NewGame `training: true` starts
// one; Game.training is always present; a series or pvp start with `training` other
// than false is 400. A training game is never marked for an own history (account null).
// POST /api/v1/games/{id}/takeback removes the human's unfinished move, otherwise the
// human's last complete move and the bot's passes after it (a resignation with the move
// before it), by replaying the remaining passes; 409 not-training / nothing-to-take-back.
// The mock answers at once, so it is never busy on its own: POST /__mock/busy (below)
// makes takebacks answer 409 busy.
//
// Held passes (#440, docs/api.md "Held passes"): a pass with "hold": true is held, not
// answered by the bot; POST …/games/{id}/passes/undo and …/confirm (body {"pending": n},
// optional) take back the newest one and confirm the finished move; the same on
// …/pvp/{id}/passes/undo and …/pvp/{id}/confirm. Game and PvpGame carry pending,
// awaitingConfirm and pendingResult; PvpGame and a tournament Game confirmDeadline, a
// tournament Game also now and turnDeadline (#441).
//   POST /__mock/pvp/{id}/hold {"seat": "host"|"guest", "one": true} → 200: that seat holds
//     passes until its move is finished (or just one with "one"), never into a goal.
//   POST /__mock/pvp/{id}/undo | confirm {"seat"} → 200: that seat takes back or confirms.
//   POST /__mock/pvp/{id}/age {"ms": n} → 200: the turn's clock and the confirmation
//     minute run n ms further.
//   POST /__mock/game-age {"game": id, "ms": n} → 200: the same for a game against a bot.
//
// Extra, mock-only endpoints (outside /api/, never used by the app):
//   POST /__mock/scenario {"size":"8x8","first":"human","outcome":"goal|own-goal|stuck|bot-stuck|bot-goal|bot-own-goal"}
//     → 201 {"id", "hint": [Point…]}: a game one human move before that outcome.
//       Play the `hint` points (in order) to reach it; the bot then follows a script.
//   GET  /__mock/log → the last 200 API requests (seq, method, path, status, and
//     the request's adminToken and browserId headers, or null).
//   POST /__mock/forget {"series": id} → 200: the mock forgets that series (or
//     match series), as the server does after a restart, so it answers 404.
//   POST /__mock/save-fail {"count": n} → 200: the next n POST /api/v1/account/games answer
//     500 (#415: a failed save, retried).
//   POST /__mock/build {"build": {"version": "0.4.0"|null, "commit": "…"} | null | "absent"}
//     → 200: Config.build from now on (#411; null by default: a server without a version
//     file; "absent" drops the field, as an older server; anything else is sent as given).
//   POST /__mock/busy {"game": id, "count": 1} → 200: the next `count` takebacks of
//     that game answer 409 busy, as while the server's bot answers a pass.
//
// Person vs person (spec 2026-12-24-person-vs-person, E52): POST /api/v1/pvp,
// GET …/pvp/{id}, GET …/pvp/code/{code} (the 6-character join code), POST …/{id}/join, …/{id}/passes, …/{id}/resign, with seat
// tokens (X-Seat-Token), the 1 h invite and the 10 min turn (Q23), enforced
// before every answer on the game. Hooks that play "the other player":
//   POST /__mock/pvp/new {"nickname": "Kuba", "size": "8x8", "first": "host"|"guest", "account": "kuba"}
//     → 201 the host's PvpGame with its seatToken, created by "the other browser";
//     `first` forces the first mover at the join, `account` marks the host seat as a
//     session of that account with the box ticked would (E54, H14).
//   POST /__mock/pvp/{id}/join {"nickname": "Ola", "first": "host"|"guest", "account": "ola"} → 200
//     the guest's PvpGame with its seatToken; `first` forces the first mover;
//     `account` marks the guest seat as a ticked session of that account would
//     (without it the guest joins unmarked, as logged out or unticked).
//     With "raw": true either hook takes the nickname as given (no P6 check), so a
//     test can show that the page escapes it.
//   POST /__mock/pvp/{id}/marks → 200 {"account", "guestAccount"}: the game's two marks.
//   POST /__mock/pvp/{id}/move {"seat": "host"|"guest"} → 200: that seat (default:
//     the seat to move) plays one complete move, random legal passes.
//   POST /__mock/pvp/{id}/expire → 200: the current limit (the invite, or the
//     turn) passes now; the next request on the game ends it.
//   POST /__mock/pvp/{id}/forget → 200: the game is gone (404), as after a restart.
//   POST /__mock/pvp/{id}/rematch {"seat": "host"|"guest"} → 200: that seat proposes
//     or accepts the rematch (#395), as POST …/{id}/rematch with its token would.
//   POST /__mock/pvp/{id}/rematch-cancel {"seat": "host"|"guest"} → 200: that seat
//     declines or withdraws the pending proposal.
//   POST /__mock/pvp/{id}/rematch-lapse → 200: the pending proposal lapses now.
// Rematch (#395): POST …/{id}/rematch proposes or accepts, POST …/{id}/rematch/cancel
// declines or withdraws; the field `rematch` is null for a viewer; once agreed, only a
// seat's own POST …/rematch carries its token of the new game (rematch.seatToken).
//   POST /__mock/account/expire-setups → 200 {"expired": n}: every pending account
//     setup expires now, so its confirm answers 404 (with --accounts).
//   POST /__mock/account/age-delete-request {"username", "days"} → 200 {"aged": bool}:
//     the account's waiting deletion request is moved `days` back (#417).
//   POST /__mock/drop {"count": n} → 200: the next n GET /api/v1/pvp/{id} lose
//     their connection (a network error in the browser).
//
// Tournaments (E64–E66, docs/api.md "Tournaments"; with --accounts): /api/v1/tournaments…
// from test/web/mock-tournaments.mjs, with its hooks /__mock/tournament/{id}/join|play|end.
// A tournament's PvP game has no join code, carries "tournament": {id, match}, answers
// /pvp/{id}/join with 403 not-your-seat and /pvp/{id}/rematch with 409 no-rematch.
//
// Own history (spec 2026-12-25-own-game-history, E54; with --accounts): POST
// /api/v1/account/store-games {"on": bool} ticks the box; a game (POST /games) or
// a series (POST /series) started with a session of a ticked account is marked
// with its username, and a series' later game (POST /series/{id}/next) only while
// the series is marked and the same account's session, box still ticked, asks (H2). GET /api/v1/account/history
// lists them (EntryList, newest first) and …/history/{game|series}/{id} gives one
// (EntryDetail; a series' items are only the account's games), 401 without a
// session and the same 404 for anything not the account's own (H8). PvP (H14–H16):
// POST /api/v1/pvp marks the host seat and POST …/pvp/{id}/join the guest seat, each
// with its own request's ticked session; a game is in an account's history by
// either mark once the guest joined (never an invite nobody took or an expired
// one), as …/history/pvp/{id}, with `you` the reading account's seat.
import { createServer } from "node:http";
import { readFile, stat } from "node:fs/promises";
import { dirname, extname, join, normalize, sep } from "node:path";
import { fileURLToPath } from "node:url";
import { randomBytes } from "node:crypto";
import { createAdmin, gameEntry, listItem, pvpDetail } from "./mock-admin.mjs";
import { createAccounts } from "./mock-accounts.mjs";
import { createTournaments } from "./mock-tournaments.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const WEB = normalize(join(here, "..", "..", "web"));
const arg = (name, def) => { const i = process.argv.indexOf("--" + name); return i > 0 ? process.argv[i + 1] : def; };
const PORT = Number(arg("port", process.env.PORT || 8787));
const HOST = arg("host", "127.0.0.1");
const CREATOR = process.argv.includes("--creator");
const ADMIN_TOKEN = arg("admin-token", null);
const ACCOUNTS = process.argv.includes("--accounts");
const OPERATOR = ((v) => { if (!v) return null; const [name, contact, days] = v.split("|"); return { name, contact, backupDays: days ? Number(days) : null }; })(arg("operator", null));
const STUB_ENGINE = process.argv.includes("--stub-engine");
const ENGINE_DOWN = process.argv.includes("--engine-down");
const ENGINE = STUB_ENGINE || ENGINE_DOWN || process.argv.includes("--engine") || process.env.MOCK_ENGINE === "1";
let seed = Number(arg("seed", Date.now() & 0xffffffff)) >>> 0;
function rnd() { seed = (seed + 0x6d2b79f5) >>> 0; let t = seed; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }

const CONFIG = {
  sizes: [{ id: "10x8", length: 10, width: 8 }, { id: "8x8", length: 8, width: 8 }],
  levels: [
    { id: "ab2", rank: 1, algorithm: "alpha-beta", depth: 2 },
    { id: "ab4", rank: 2, algorithm: "alpha-beta", depth: 4 },
    { id: "ab-retreat4", rank: 3, algorithm: "alpha-beta", depth: 4, evaluation: "retreat" },
    { id: "search-access", rank: 4, algorithm: "search", timeMs: 1000, evaluation: "goal-access" },
    { id: "search-learned-mlp", rank: 5, algorithm: "search", timeMs: 1000, evaluation: "learned" }
  ],
  defaults: { size: "10x8", level: "ab2", first: "human" },
  accounts: ACCOUNTS,
  engine: ENGINE,
  operator: OPERATOR,
  build: null
};
/* A short stand-in for the server's catalogue (creator mode only). */
const CATALOGUE = [
  ...CONFIG.levels.map((l) => ({ id: l.id, group: "public", description: "The public level " + l.id + " (mock)." })),
  { id: "ab-trap:4", group: "classic", description: "Alpha-beta, depth 4, the trap-aware evaluation and the guard (mock)." },
  { id: "ab-guard:4", group: "classic", description: "Alpha-beta, depth 4, the guard and no evaluation (mock)." },
  { id: "search-phase:200000", group: "experiment", description: "The search with the phase-aware evaluation (mock)." },
  { id: "mcts", group: "rejected", description: "Monte Carlo tree search, 3000 iterations (mock)." },
  { id: "ab:3", group: "rejected", description: "Alpha-beta, depth 3 (mock)." }
];
if (CREATOR) CONFIG.catalogue = CATALOGUE;

/* ---------- A small rules model (mock only) ---------- */
const key = (p) => p.x + "," + p.y;
const seg = (a, b) => { const ka = key(a), kb = key(b); return ka < kb ? ka + "|" + kb : kb + "|" + ka; };

function model(size) {
  const W = size.width, L = size.length, gl = W / 2 - 1, gh = W / 2 + 1;
  const goalOf = (p) => (p.x < gl || p.x > gh ? null : p.y === -1 ? "top" : p.y === L + 1 ? "bottom" : null);
  const onField = (p) => p.x >= 0 && p.x <= W && p.y >= 0 && p.y <= L;
  const inMouth = (p) => p.x > gl && p.x < gh; // between the posts (R12)
  const onSide = (p) => onField(p) && (p.x === 0 || p.x === W || ((p.y === 0 || p.y === L) && !inMouth(p)));
  function reason(st, to) {
    const a = st.ball, dx = Math.abs(a.x - to.x), dy = Math.abs(a.y - to.y);
    if (!Number.isInteger(to.x) || !Number.isInteger(to.y) || dx > 1 || dy > 1 || dx + dy === 0) return "not-neighbour";
    if (!onField(to) && !goalOf(to)) return "off-board";
    if (goalOf(to) && ((a.y !== 0 && a.y !== L) || a.x < gl || a.x > gh)) return "off-board";
    // Along a side: both ends on the same side line; the goal line runs free between the posts (R12).
    if (a.x === to.x && (a.x === 0 || a.x === W)) return "along-side";
    if (a.y === to.y && (a.y === 0 || a.y === L) && !(a.x >= gl && a.x <= gh && to.x >= gl && to.x <= gh)) return "along-side";
    if (goalOf(to) && a.x === to.x && (a.x === gl || a.x === gh)) return "along-side"; // along a goal post's net
    if (st.used.has(seg(a, to))) return "segment-used";
    return null;
  }
  function legal(st) {
    const out = [];
    for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) {
      const p = { x: st.ball.x + dx, y: st.ball.y + dy };
      if ((dx || dy) && reason(st, p) === null) out.push(p);
    }
    return out;
  }
  const occupied = (st, p) => onSide(p) || st.touched.has(key(p));
  return { W, L, goalOf, reason, legal, occupied };
}

/* A game: seat 0 moves first and attacks the top goal. */
function newGame(size, level, first) {
  const M = model(size);
  return {
    id: randomBytes(8).toString("hex"), size, level, human: first === "human" ? 0 : 1, M,
    st: { ball: { x: size.width / 2, y: size.length / 2 }, used: new Set(), touched: new Set() },
    toMove: 0, inMove: false, move: 0, passes: [], result: null, script: null, startedAt: Date.now(), lastAt: null, account: null,
    training: false, busy: 0
  };
}
const sideName = (g, seat) => (g.match ? (seat === 0 ? "first" : "second") : seat === g.human ? "human" : "bot");

function applyPass(g, to) {
  const { M, st } = g, from = st.ball, seat = g.toMove, by = sideName(g, seat);
  const goal = M.goalOf(to), bounce = !goal && M.occupied(st, to);
  st.used.add(seg(from, to)); st.touched.add(key(from)); st.touched.add(key(to));
  st.ball = { x: to.x, y: to.y };
  g.passes.push({ from, to: st.ball, by, move: g.move, bounce });
  if (goal) {
    const attacks = seat === 0 ? "top" : "bottom";
    g.result = goal === attacks ? { kind: "goal", by, winner: by, rule: "R04" } : { kind: "own-goal", by, winner: sideName(g, 1 - seat), rule: "R04" };
    return;
  }
  if (bounce) g.inMove = true;
  else { g.inMove = false; g.move++; g.toMove = 1 - seat; }
  if (!M.legal(st).length) {
    const stuck = sideName(g, g.toMove);
    g.result = { kind: "stuck", by: stuck, winner: sideName(g, 1 - g.toMove), rule: "R07" };
  }
}

function botChoice(g) {
  if (g.script && g.script.length) return g.script.shift();
  const opts = g.M.legal(g.st), seat = g.toMove, attacks = seat === 0 ? "top" : "bottom";
  const score = opts.find((p) => g.M.goalOf(p) === attacks);
  if (score) return score;
  const safe = opts.filter((p) => !g.M.goalOf(p));
  const pool = safe.length ? safe : opts;
  return pool[Math.floor(rnd() * pool.length)];
}
function botMove(g) {
  const start = g.passes.length;
  while (!g.result && g.toMove !== g.human) applyPass(g, botChoice(g));
  return g.passes.slice(start);
}

/* ---------- Held passes (#440): take back and confirm ----------
 * A pass with "hold": true is applied to the game but remembered on a stack of
 * snapshots, so it can be taken back; the view shows the state before the first
 * held pass as the confirmed one and the held passes as `pending`. */
const snap = (g) => ({ ball: { x: g.st.ball.x, y: g.st.ball.y }, used: new Set(g.st.used), touched: new Set(g.st.touched), toMove: g.toMove, inMove: g.inMove, move: g.move, n: g.passes.length, result: g.result });
function restore(g, sn) {
  g.st = { ball: sn.ball, used: sn.used, touched: sn.touched };
  g.toMove = sn.toMove; g.inMove = sn.inMove; g.move = sn.move; g.result = sn.result; g.passes = g.passes.slice(0, sn.n);
}
const heldN = (g) => (g.held ? g.held.length : 0);
const heldEnds = (g) => heldN(g) > 0 && (!!g.result || g.toMove !== g.held[0].toMove);
function holdPass(g, to) {
  if (!g.held) g.held = [];
  g.held.push(snap(g));
  applyPass(g, to);
  if (heldEnds(g)) g.heldEndedAt = Date.now();
}
function undoHeld(g) { restore(g, g.held.pop()); g.heldEndedAt = null; if (!g.held.length) g.held = null; }
function confirmHeld(g) { g.held = null; g.heldEndedAt = null; }
/* The confirmed fields of a view, and the held ones (#440). */
function heldFields(g) {
  if (!heldN(g)) return { pending: [], awaitingConfirm: false, pendingResult: null };
  const b = g.held[0];
  return {
    confirmed: { toMove: b.toMove, inMove: b.inMove, ball: b.ball, passes: g.passes.slice(0, b.n), result: null },
    pending: g.passes.slice(b.n), awaitingConfirm: heldEnds(g), pendingResult: g.result
  };
}
/* A tournament game's clock (#441): the person's turn counts from the bot's last move. */
const turnStartOf = (g) => g.lastAt || g.startedAt;
function view(g, bot) {
  const h = heldFields(g), c = h.confirmed || { toMove: g.toMove, inMove: g.inMove, ball: g.st.ball, passes: g.passes, result: g.result };
  const on = !c.result;
  const v = Object.assign({
    id: g.id, size: g.size, level: g.level, human: g.human === 0 ? "first" : "second",
    turn: on ? sideName(g, c.toMove) : null, inMove: on && c.inMove, ball: c.ball,
    legal: on && c.toMove === g.human && !h.awaitingConfirm ? g.M.legal(g.st) : [],
    passes: c.passes, botMove: bot || [], result: c.result, training: !!g.training,
    pending: h.pending, awaitingConfirm: h.awaitingConfirm, pendingResult: h.pendingResult
  }, g.seriesRef ? { series: g.seriesRef } : {});
  if (g.tournament) {
    const mine = on && c.toMove === g.human, end = turnStartOf(g) + TURN_MS;
    Object.assign(v, { now: isoAt(Date.now()), turnDeadline: mine ? isoAt(end) : null,
      confirmDeadline: mine && h.awaitingConfirm && g.heldEndedAt ? isoAt(Math.min(end, g.heldEndedAt + CONFIRM_MS)) : null });
  }
  return v;
}
/* A tournament game's limits (T8, #440): the held finished move confirms itself, an idle turn loses. */
function enforceGame(g) {
  if (!g.tournament || g.result && !heldN(g)) return;
  const h = heldFields(g), c = h.confirmed || { toMove: g.toMove, result: g.result };
  if (c.result || c.toMove !== g.human) return;
  const now = Date.now(), end = turnStartOf(g) + TURN_MS;
  if (h.awaitingConfirm && now >= Math.min(end, g.heldEndedAt + CONFIRM_MS)) {
    confirmHeld(g); g.lastAt = Date.now();
    if (!g.result && g.toMove !== g.human) { botMove(g); g.lastAt = Date.now(); }
  } else if (now >= end) {
    if (heldN(g)) restore(g, g.held[0]), g.held = null;
    g.result = { kind: "resign", by: "human", winner: "bot", rule: null };
  }
}

/* ---------- Scenarios (mock only): random playouts until the wanted end ---------- */
function scenario(size, level, first, outcome) {
  for (let tries = 0; tries < 20000; tries++) {
    const g = newGame(size, level, first);
    while (!g.result) { const o = g.M.legal(g.st); applyPass(g, o[Math.floor(rnd() * o.length)]); }
    const r = g.result;
    const want = { goal: ["goal", "human"], "own-goal": ["own-goal", "human"], stuck: ["stuck", "human"],
      "bot-goal": ["goal", "bot"], "bot-own-goal": ["own-goal", "bot"], "bot-stuck": ["stuck", "bot"] }[outcome];
    if (!want || r.kind !== want[0] || r.by !== want[1]) continue;
    // The human's last move: the hint. Everything after it is the bot's script.
    let i = g.passes.length - 1;
    while (i >= 0 && g.passes[i].by !== "human") i--;
    if (i < 0) continue;
    const mv = g.passes[i].move;
    let s = i;
    while (s > 0 && g.passes[s - 1].move === mv) s--;
    const re = newGame(size, level, first);
    for (let k = 0; k < s; k++) applyPass(re, g.passes[k].to);
    if (re.result || re.toMove !== re.human) continue;
    re.script = g.passes.slice(i + 1).map((p) => p.to);
    return { game: re, hint: g.passes.slice(s, i + 1).map((p) => p.to) };
  }
  return null;
}

/* ---------- HTTP ---------- */
const games = new Map();
const log = [];
let logSeq = 0;                    // every logged request's number, so a test can read "the requests since"
const TYPES = { ".html": "text/html; charset=utf-8", ".js": "text/javascript; charset=utf-8", ".mjs": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8", ".json": "application/json", ".svg": "image/svg+xml", ".ttf": "font/ttf", ".woff2": "font/woff2",
  ".png": "image/png", ".txt": "text/plain; charset=utf-8", ".md": "text/markdown; charset=utf-8",
  ".wasm": "application/wasm" };

function send(res, status, body, cookie) {
  res.writeHead(status, Object.assign({ "Content-Type": "application/json", "Cache-Control": "no-store" }, cookie ? { "Set-Cookie": cookie } : {}));
  res.end(JSON.stringify(body));
}
const fail = (res, status, code, message, reason) => send(res, status, { error: Object.assign({ code }, reason ? { reason } : {}, { message }) });

async function body(req) {
  const chunks = [];
  for await (const c of req) chunks.push(c);
  const s = Buffer.concat(chunks).toString("utf8").trim();
  if (!s) return {};
  return JSON.parse(s);
}
const isPoint = (p) => p && typeof p === "object" && Number.isInteger(p.x) && Number.isInteger(p.y);
const MESSAGES = { "not-neighbour": "you can only pass to a neighbouring point (R02)", "off-board": "that point is off the board (R02)",
  "along-side": "a pass may not run along a side (R02)", "segment-used": "that segment is already used (R02)" };

const botById = (id) => (CREATOR ? CATALOGUE : CONFIG.levels).find((l) => l.id === id);
function setupFrom(b) {
  const size = CONFIG.sizes.find((z) => z.id === (b.size ?? CONFIG.defaults.size));
  const level = botById(b.level ?? CONFIG.defaults.level);
  const first = b.first ?? CONFIG.defaults.first;
  if (!size || !level || (first !== "human" && first !== "bot")) return null;
  return { size, level, first };
}
/* NewSeries and NewPvp take no training (E61-S02): any value but false is refused. */
const trainingRefused = (b) => !!b && typeof b === "object" && b.training !== undefined && b.training !== false;

/* A takeback (E61-S03): the passes that stay, replayed from the start (the script of a
 * scenario game is dropped, so the bot answers as an ordinary mock bot afterwards). */
function takeback(g) {
  let n = g.passes.length;
  while (n > 0 && g.passes[n - 1].by === "bot") n--;
  if (n === 0) return g.result && g.result.kind === "resign" ? replayTo(g, g.passes.length) : false;
  const mv = g.passes[n - 1].move;
  while (n > 0 && g.passes[n - 1].by === "human" && g.passes[n - 1].move === mv) n--;
  return replayTo(g, n);
}
function replayTo(g, n) {
  const keep = g.passes.slice(0, n).map((p) => p.to);
  const fresh = newGame(g.size, g.level, g.human === 0 ? "human" : "bot");
  for (const to of keep) applyPass(fresh, to);
  Object.assign(g, { st: fresh.st, toMove: fresh.toMove, inMove: fresh.inMove, move: fresh.move, passes: fresh.passes, result: fresh.result, script: null });
  return true;
}

function remember(g) {
  games.set(g.id, g);
  if (games.size > 1000) games.delete(games.keys().next().value);
}

/* A match (creator mode): a game with no human seat, by "first" / "second". */
const matches = new Map();
function matchView(g) {
  return Object.assign({ id: g.id, size: g.size, first: g.first, second: g.second, seed: g.seed, ball: g.st.ball, passes: g.passes,
    lastMove: g.lastMove, turn: g.result ? null : sideName(g, g.toMove), result: g.result },
  g.seriesRef ? { series: g.seriesRef, opening: g.opening } : {});
}
function newMatch(size, first, second, seed) {
  const g = Object.assign(newGame(size, null, "bot"), { match: true, human: -1, first, second, lastMove: [] });
  g.seed = Number.isInteger(seed) ? seed : parseInt(g.id.slice(0, 8), 16);
  matches.set(g.id, g);
  if (matches.size > 1000) matches.delete(matches.keys().next().value);
  return g;
}
async function matchApi(req, res, path) {
  if (req.method === "POST" && path === "/api/v1/matches") {
    let b; try { b = await body(req); } catch { return fail(res, 400, "bad-request", "malformed JSON"); }
    const size = CONFIG.sizes.find((z) => z.id === (b.size ?? CONFIG.defaults.size));
    if (!size || !botById(b.first) || !botById(b.second)) return fail(res, 400, "bad-request", "unknown size, first or second");
    const g = newMatch(size, b.first, b.second, b.seed);
    return send(res, 201, matchView(g));
  }
  const m = path.match(/^\/api\/v1\/matches\/([^/]+)(\/next)?$/);
  const g = m && matches.get(m[1]);
  if (m && !g) return fail(res, 404, "not-found", "no such match");
  if (m && !m[2] && req.method === "GET") return send(res, 200, matchView(g));
  if (m && m[2] && req.method === "POST") {
    if (g.result) return fail(res, 409, "game-over", "the match is over (R06)");
    const start = g.passes.length, seat = g.toMove;
    while (!g.result && g.toMove === seat) applyPass(g, botChoice(g));
    g.lastMove = g.passes.slice(start);
    return send(res, 200, matchView(g));
  }
  return fail(res, 404, "not-found", "unknown API path");
}

/* ---------- Series (E05) ---------- */
const series = new Map(), mseries = new Map();
const keep = (store, x) => { store.set(x.id, x); if (store.size > 1000) store.delete(store.keys().next().value); };
const target = (bestOf) => (bestOf + 1) / 2;
const decided = (score, bestOf) => score.findIndex((n) => n >= target(bestOf));

/* A series against a bot: score {human, bot}; the winner of a game is its result's winner. */
function seriesView(se, bot) {
  const gs = se.games.map((id) => games.get(id));
  const score = { human: 0, bot: 0 };
  gs.forEach((g) => { if (g.result) score[g.result.winner]++; });
  const w = decided([score.human, score.bot], se.bestOf);
  return { id: se.id, bestOf: se.bestOf, size: se.size, level: se.level, score,
    games: gs.map((g) => ({ id: g.id, human: g.human === 0 ? "first" : "second", winner: g.result ? g.result.winner : null })),
    winner: w < 0 ? null : w === 0 ? "human" : "bot", game: view(gs[gs.length - 1], bot) };
}
function seriesGame(se, req) {
  const i = se.games.length, human = i % 2 === 0 ? se.first0 : (se.first0 === "human" ? "bot" : "human");
  const g = newGame(se.size, se.level, human);
  g.seriesRef = { id: se.id, index: i };
  // E54 (H2): a game of a marked series is marked only with a session of that same
  // account whose box is still ticked (no cookie, or another login, marks nothing).
  g.account = se.account && startMark(req) === se.account ? se.account : null;
  g.admin = se.admin;
  g.browser = se.browser || null; // #415: a series' games carry its browser id
  remember(g);
  se.games.push(g.id);
  const bm = botMove(g);
  if (bm.length) g.lastAt = Date.now();
  return bm;
}

/* A bot series: score, `first` and `winner` are indexes into `bots`. */
function mseriesView(ms) {
  const gs = ms.games.map((id) => matches.get(id));
  const winIdx = (g, i) => (g.result ? (g.result.winner === "first" ? ms.firsts[i] : 1 - ms.firsts[i]) : null);
  const score = [0, 0];
  gs.forEach((g, i) => { const w = winIdx(g, i); if (w !== null) score[w]++; });
  const w = decided(score, ms.bestOf);
  return { id: ms.id, bestOf: ms.bestOf, size: ms.size, bots: ms.bots, seed: ms.seed, score,
    games: gs.map((g, i) => ({ id: g.id, first: ms.firsts[i], winner: winIdx(g, i) })),
    winner: w < 0 ? null : w, match: matchView(gs[gs.length - 1]) };
}
/* Seeded (mock-only) generator for the opening: mulberry32. */
function seeded(n) { let a = n >>> 0; return () => { a = (a + 0x6d2b79f5) >>> 0; let t = a; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }
/* The random opening (mock of O1–O3): 4 passes for the side to move; score when
 * possible, else not into the own goal nor nearer the own goal line than
 * length/2 − 1 rows; redrawn when equal to an earlier game's opening. */
function openMatch(ms, g, index) {
  const L = g.size.length, earlier = new Set(ms.openings);
  for (let attempt = 0; attempt < 16; attempt++) {
    const probe = newGame(g.size, null, "bot"), r = seeded(ms.seed * 977 + index * 131 + attempt * 7 + 1), dirs = [];
    Object.assign(probe, { match: true, human: -1 });
    for (let k = 0; k < 4 && !probe.result; k++) {
      const seat = probe.toMove, opts = probe.M.legal(probe.st), attacks = seat === 0 ? "top" : "bottom";
      const score = opts.find((p) => probe.M.goalOf(p) === attacks);
      const okRow = (p) => (seat === 0 ? p.y <= L / 2 + 1 : p.y >= L / 2 - 1);
      const fine = opts.filter((p) => !probe.M.goalOf(p) && okRow(p)), notOwn = opts.filter((p) => !probe.M.goalOf(p));
      const pool = fine.length ? fine : notOwn.length ? notOwn : opts;
      const to = score || pool[Math.floor(r() * pool.length)];
      applyPass(probe, to);
      dirs.push(key(to));
    }
    const sig = dirs.join(";");
    if (!earlier.has(sig) || attempt === 15) {
      ms.openings.push(sig);
      for (const p of probe.passes) { applyPass(g, p.to); g.passes[g.passes.length - 1].opening = true; }
      g.opening = probe.passes.length;
      g.lastMove = g.passes.slice();
      return;
    }
  }
}
function mseriesMatch(ms) {
  const i = ms.games.length, f = i % 2 === 0 ? ms.first0 : 1 - ms.first0;
  const g = newMatch(ms.size, ms.bots[f], ms.bots[1 - f], (ms.seed + i) % 2 ** 53);
  g.seriesRef = { id: ms.id, index: i };
  ms.firsts.push(f);
  ms.games.push(g.id);
  openMatch(ms, g, i);
}

async function seriesApi(req, res, path) {
  if (req.method === "POST" && path === "/api/v1/series") {
    let b; try { b = await body(req); } catch { return fail(res, 400, "bad-request", "malformed JSON"); }
    const s = b && typeof b === "object" ? setupFrom(Object.assign({}, b, { first: "human" })) : null;
    if (!s || (b.bestOf !== 3 && b.bestOf !== 5)) return fail(res, 400, "bad-request", "bestOf must be 3 or 5; unknown size or level");
    if (trainingRefused(b)) return fail(res, 400, "bad-request", "a series is never a training game");
    const se = { id: randomBytes(8).toString("hex"), bestOf: b.bestOf, size: s.size, level: s.level.id, first0: rnd() < 0.5 ? "human" : "bot", games: [],
      startedAt: Date.now(), account: startMark(req), admin: isAdmin(req), browser: req.headers["x-browser-id"] || null };
    keep(series, se);
    const bm = seriesGame(se, req);
    return send(res, 201, seriesView(se, bm));
  }
  const m = path.match(/^\/api\/v1\/series\/([^/]+)(\/next)?$/);
  const se = m && series.get(m[1]);
  if (!m || !se || !se.games.every((id) => games.has(id))) return fail(res, 404, "not-found", m ? "no such series" : "unknown API path");
  if (!m[2] && req.method === "GET") return send(res, 200, seriesView(se));
  if (m[2] && req.method === "POST") {
    const cur = seriesView(se);
    if (cur.winner) return fail(res, 409, "series-over", "the series is decided (R14)");
    if (!cur.game.result) return fail(res, 409, "game-not-over", "the current game is still on");
    const bm = seriesGame(se, req);
    return send(res, 200, seriesView(se, bm));
  }
  return fail(res, 404, "not-found", "unknown API path");
}

async function mseriesApi(req, res, path) {
  if (req.method === "POST" && path === "/api/v1/match-series") {
    let b; try { b = await body(req); } catch { return fail(res, 400, "bad-request", "malformed JSON"); }
    const size = CONFIG.sizes.find((z) => z.id === (b.size ?? CONFIG.defaults.size));
    const bots = Array.isArray(b.bots) && b.bots.length === 2 && b.bots.every(botById) ? b.bots : null;
    const seedOk = b.seed === undefined || (Number.isSafeInteger(b.seed) && b.seed >= 0);
    if (!size || !bots || !seedOk || (b.bestOf !== 3 && b.bestOf !== 5)) return fail(res, 400, "bad-request", "bad bestOf, size, bots or seed");
    const id = randomBytes(8).toString("hex");
    const seed = b.seed ?? parseInt(id.slice(0, 12), 16);
    const ms = { id, bestOf: b.bestOf, size, bots, seed, first0: seeded(seed)() < 0.5 ? 0 : 1, firsts: [], games: [], openings: [] };
    keep(mseries, ms);
    mseriesMatch(ms);
    return send(res, 201, mseriesView(ms));
  }
  const m = path.match(/^\/api\/v1\/match-series\/([^/]+)(\/next)?$/);
  const ms = m && mseries.get(m[1]);
  if (!m || !ms || !ms.games.every((id) => matches.has(id))) return fail(res, 404, "not-found", m ? "no such match series" : "unknown API path");
  if (!m[2] && req.method === "GET") return send(res, 200, mseriesView(ms));
  if (m[2] && req.method === "POST") {
    const cur = mseriesView(ms);
    if (cur.winner !== null) return fail(res, 409, "series-over", "the series is decided (R14)");
    if (!cur.match.result) return fail(res, 409, "game-not-over", "the current match is still on");
    mseriesMatch(ms);
    return send(res, 200, mseriesView(ms));
  }
  return fail(res, 404, "not-found", "unknown API path");
}

/* ---------- Person vs person (E52) ---------- */
const INVITE_MS = 60 * 60000, TURN_MS = 10 * 60000, REMATCH_MS = 10 * 60000, CONFIRM_MS = 60000;
const pvps = new Map();
let dropGets = 0;
const isoAt = (ms) => new Date(ms).toISOString();
/* P6: trimmed, 1–20 code points, letters and digits of any script, space, - _ . ', no two spaces in a row. */
function nickname(v) {
  if (typeof v !== "string") return null;
  const n = v.trim();
  const len = [...n].length;
  return len >= 1 && len <= 20 && /^[\p{L}\p{M}\p{N} _.'-]+$/u.test(n) && !n.includes("  ") ? n : null;
}
/* Join codes: 6 characters without the look-alikes I, L, O, 0, 1; unique among live games. */
const CODE_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";
function newCode() {
  for (;;) {
    const c = Array.from(randomBytes(6), (b) => CODE_ALPHABET[b % CODE_ALPHABET.length]).join("");
    if (![...pvps.values()].some((p) => p.code === c)) return c;
  }
}
const normaliseCode = (raw) => {
  const c = raw.replace(/[\s-]/g, "").toUpperCase();
  return c.length === 6 && [...c].every((ch) => CODE_ALPHABET.includes(ch)) ? c : null;
};
/* E58: NewPvp's optional linkBase, by the server's rules (at most 200 code
   points, http:// or https://, no '#', whitespace or control characters). */
const validLinkBase = (v) =>
  typeof v === "string" && [...v].length <= 200 && /^https?:\/\//.test(v) && !/[#\s\p{Cc}]/u.test(v) ? v : null;
/* The host's waiting qr. The real server encodes linkBase#k/code with
   PaperSoccer.QrCode; the mock draws a deterministic 21x21 stand-in of the
   same shape (rows of '0'/'1', top first, no quiet zone): the three finder
   patterns and modules derived from the text, so another link gives another
   matrix. It does not scan. */
function mockQr(text) {
  let h = 2166136261;
  for (const ch of text) h = Math.imul(h ^ ch.codePointAt(0), 16777619) >>> 0;
  const n = 21, finder = (r, c) => {
    for (const [r0, c0] of [[0, 0], [0, n - 7], [n - 7, 0]]) {
      const y = r - r0, x = c - c0;
      if (y >= -1 && y <= 7 && x >= -1 && x <= 7) {
        if (y < 0 || y > 6 || x < 0 || x > 6) return 0;
        return y === 0 || y === 6 || x === 0 || x === 6 || (y >= 2 && y <= 4 && x >= 2 && x <= 4) ? 1 : 0;
      }
    }
    return null;
  };
  const rows = [];
  for (let r = 0; r < n; r++) {
    let row = "";
    for (let c = 0; c < n; c++) {
      const f = finder(r, c);
      if (f !== null) { row += f; continue; }
      h = Math.imul(h ^ (r * n + c), 16777619) >>> 0;
      row += (h >>> 7) & 1;
    }
    rows.push(row);
  }
  return rows;
}
function newPvpGame(size, host, account) {
  const g = Object.assign(newGame(size, null, "bot"), { match: true, human: -1 });
  return { id: randomBytes(16).toString("hex"), code: newCode(), size, g, createdAt: Date.now(), host: { nickname: host, seat: null, token: randomBytes(16).toString("hex") },
    guest: null, turnStart: null, expiredAt: null, inviteMs: INVITE_MS, turnMs: TURN_MS, account: account || null, guestAccount: null, first: null, joinedAt: null, lastAt: null,
    rematch: null };
}
const seatOfRole = (p, role) => (role === "host" ? p.host.seat : role === "guest" && p.guest ? p.guest.seat : null);
const roleOfToken = (p, tok) => (tok && tok === p.host.token ? "host" : tok && p.guest && tok === p.guest.token ? "guest" : null);
const pvpState = (p) => (p.expiredAt ? "expired" : !p.guest ? "waiting" : (heldN(p.g) ? null : p.g.result) ? "over" : "on");
const seatToMove = (p) => ((heldN(p.g) ? p.g.held[0].toMove : p.g.toMove) === 0 ? "first" : "second");
/* P23: before any answer on the game, end it if a limit has passed. */
function enforce(p) {
  const now = Date.now(), st = pvpState(p);
  if (st === "waiting" && now >= p.createdAt + p.inviteMs) p.expiredAt = now;
  else if (st === "on" && heldEnds(p.g) && now >= Math.min(p.turnStart + p.turnMs, p.g.heldEndedAt + CONFIRM_MS)) {
    confirmHeld(p.g); p.turnStart = p.lastAt = now; // the finished held move confirms itself (#440)
  } else if (st === "on" && now >= p.turnStart + p.turnMs) {
    if (heldN(p.g)) { restore(p.g, p.g.held[0]); p.g.held = null; }
    const idle = seatToMove(p);
    p.g.result = { kind: "timeout", by: idle, winner: idle === "first" ? "second" : "first", rule: null };
  } else if (st === "over" && p.rematch && p.rematch.state === "proposed" && now >= p.rematch.until) p.rematch = { state: "lapsed", by: p.rematch.by };
}
/* The rematch field (#395): null for a viewer; `seatToken` only in the seat's own POST …/rematch. */
function rematchView(p, role, withToken) {
  const r = p.rematch;
  if (!role || !r) return null;
  const v = { state: r.state, by: r.by, until: r.state === "proposed" ? isoAt(r.until) : null, game: r.state === "agreed" ? r.game : null };
  if (withToken && r.state === "agreed") v.seatToken = r.tokens[role];
  return v;
}
/* POST …/rematch by `role` (propose, accept, or repeat): the error, or null. Under
 * the mock's single thread two proposals at once start one game, as on the server. */
function rematchBy(p, role) {
  const st = pvpState(p);
  if (st === "waiting" || st === "on") return [409, "game-not-over", "a rematch can be proposed only after the game is over"];
  if (st === "expired") return [409, "no-rematch", "an expired invite has no rematch"];
  const r = p.rematch;
  if (r && (r.state === "agreed" || (r.state === "proposed" && r.by === role))) return null;
  if (r && r.state === "proposed") {
    // each seat is marked by its own request: the accepter by this one, the proposer by the proposal (E54 H14)
    const accepterMark = p.lastMark || null, proposerMark = p.rematchMark || null;
    const q = newPvpGame(p.size, p.host.nickname, role === "host" ? accepterMark : proposerMark);
    q.code = null; // no join code and no invite link: nobody else can join it
    joinGuest(q, p.guest.nickname, p.host.seat === "first" ? "guest" : "host", role === "guest" ? accepterMark : proposerMark);
    keep(pvps, q);
    p.rematch = { state: "agreed", by: r.by, game: q.id, tokens: { host: q.host.token, guest: q.guest.token } };
    return null;
  }
  p.rematch = { state: "proposed", by: role, until: Date.now() + REMATCH_MS };
  p.rematchMark = p.lastMark;
  return null;
}
function rematchCancel(p, role) {
  const r = p.rematch;
  if (!r || r.state !== "proposed") return [409, "no-proposal", "no rematch proposal is pending"];
  p.rematch = { state: r.by === role ? "withdrawn" : "declined", by: r.by };
  return null;
}
function pvpView(p, role, token) {
  const st = pvpState(p), g = p.g, now = Date.now();
  const me = role ? seatOfRole(p, role) : null;
  const h = heldFields(g), c = h.confirmed || { inMove: g.inMove, ball: g.st.ball, passes: g.passes, result: g.result };
  const v = {
    id: p.id, size: p.size, state: st,
    host: { nickname: p.host.nickname, seat: p.host.seat }, guest: p.guest ? { nickname: p.guest.nickname, seat: p.guest.seat } : null,
    you: role, turn: st === "on" ? seatToMove(p) : null, inMove: st === "on" && c.inMove, ball: c.ball,
    legal: st === "on" && me && me === seatToMove(p) && !h.awaitingConfirm ? g.M.legal(g.st) : [],
    passes: c.passes, result: st === "expired" ? { kind: "invite-expired", by: null, winner: null, rule: null } : c.result,
    pending: st === "on" ? h.pending : [], awaitingConfirm: st === "on" && h.awaitingConfirm, pendingResult: st === "on" ? h.pendingResult : null,
    confirmDeadline: st === "on" && h.awaitingConfirm ? isoAt(Math.min(p.turnStart + p.turnMs, g.heldEndedAt + CONFIRM_MS)) : null,
    code: st === "waiting" ? p.code : null,
    now: isoAt(now), inviteExpiresAt: st === "waiting" ? isoAt(p.createdAt + p.inviteMs) : null, turnDeadline: st === "on" ? isoAt(p.turnStart + p.turnMs) : null,
    rematch: rematchView(p, role, token === true)
  };
  if (token && token !== true) v.seatToken = token;
  if (p.tournament) v.tournament = p.tournament;
  // E58: only the host, only while waiting, only with a linkBase; never kept in a saved record
  if (st === "waiting" && role === "host" && p.linkBase) v.qr = mockQr(p.linkBase + "#k/" + p.code);
  return v;
}
function joinGuest(p, nick, first, account) {
  p.guest = { nickname: nick, seat: null, token: randomBytes(16).toString("hex") };
  p.guestAccount = account || null;
  p.joinedAt = Date.now();
  const hostFirst = first === "host" ? true : first === "guest" ? false : rnd() < 0.5;
  p.host.seat = hostFirst ? "first" : "second";
  p.guest.seat = hostFirst ? "second" : "first";
  p.turnStart = Date.now();
}
function pvpApply(p, to) { applyPass(p.g, to); p.turnStart = p.lastAt = Date.now(); } // a bounce restarts the clock too (P21)
/* A held pass (#440): a held bounce beyond what this turn held restarts the clock. */
function pvpHold(p, to) {
  holdPass(p.g, to);
  p.reach = Math.max(p.reach || 0, heldN(p.g));
  if (heldN(p.g) === p.reach && !heldEnds(p.g) && heldN(p.g) > (p.reachTimed || 0)) { p.turnStart = Date.now(); p.reachTimed = heldN(p.g); }
}
function pvpConfirm(p) { confirmHeld(p.g); p.turnStart = p.lastAt = Date.now(); p.reach = p.reachTimed = 0; }
/* The held-pass endpoints of either kind of game (#440): the error, or null. */
function heldStep(g, kind, b) {
  const n = b && typeof b.pending === "number" ? b.pending : null;
  if (n !== null && n !== heldN(g)) return [409, "pending-changed", "the held passes changed since this request was made"];
  if (!heldN(g)) return [409, "nothing-pending", "no pass is held"];
  if (kind === "confirm" && !heldEnds(g)) return [409, "move-not-finished", "the held passes do not end the move yet"];
  return null;
}

async function pvpApi(req, res, path) {
  if (req.method === "POST" && path === "/api/v1/pvp") {
    let b; try { b = await body(req); } catch { return fail(res, 400, "bad-request", "malformed JSON"); }
    if (trainingRefused(b)) return fail(res, 400, "bad-request", "a game between two people is never a training game");
    const size = CONFIG.sizes.find((z) => z.id === ((b && b.size) ?? CONFIG.defaults.size));
    if (!size) return fail(res, 400, "bad-request", "unknown size");
    const nick = nickname(b && b.nickname);
    if (!nick) return fail(res, 400, "bad-request", "the nickname is 1–20 letters, digits, spaces or - _ . '", "nickname");
    const linkBase = b && b.linkBase !== undefined ? validLinkBase(b.linkBase) : null;
    if (b && b.linkBase !== undefined && !linkBase)
      return fail(res, 400, "bad-request", "linkBase is at most 200 characters, starts with http:// or https://, with no #, whitespace or control characters", "linkBase");
    const p = newPvpGame(size, nick, startMark(req));
    p.linkBase = linkBase;
    keep(pvps, p);
    return send(res, 201, pvpView(p, "host", p.host.token));
  }
  const cm = path.match(/^\/api\/v1\/pvp\/code\/([^/]+)$/);
  if (cm && req.method === "GET") {
    let raw; try { raw = decodeURIComponent(cm[1]); } catch { raw = ""; }
    const c = normaliseCode(raw), p = c && [...pvps.values()].find((q) => q.code === c);
    if (!p) return fail(res, 404, "not-found", "no game with this code");
    enforce(p);
    const st = pvpState(p);
    if (st === "expired") return fail(res, 409, "invite-expired", "the invite has expired");
    if (st !== "waiting") return fail(res, 409, "game-taken", "the game already has a guest");
    return send(res, 200, pvpView(p, null));
  }
  const m = path.match(/^\/api\/v1\/pvp\/([^/]+)(\/join|\/passes|\/passes\/undo|\/confirm|\/resign|\/rematch|\/rematch\/cancel)?$/);
  const p = m && pvps.get(m[1]);
  if (!m || !p) return fail(res, 404, "not-found", m ? "no such game" : "unknown API path");
  enforce(p);
  const role = roleOfToken(p, req.headers["x-seat-token"]);
  if (!m[2] && req.method === "GET") {
    if (dropGets > 0) { dropGets--; req.socket.destroy(); return; }
    return send(res, 200, pvpView(p, role));
  }
  if (req.method !== "POST") return fail(res, 404, "not-found", "unknown API path");
  let b; try { b = await body(req); } catch { return fail(res, 400, "bad-request", "malformed JSON"); }
  const st = pvpState(p);
  if (m[2] === "/join" && p.tournament) return fail(res, 403, "not-your-seat", "a tournament game is joined from the tournament page");
  if (m[2] === "/rematch" && p.tournament) return fail(res, 409, "no-rematch", "a tournament game has no rematch");
  if (m[2] === "/join") {
    const nick = nickname(b && b.nickname);
    if (!nick) return fail(res, 400, "bad-request", "the nickname is 1–20 letters, digits, spaces or - _ . '", "nickname");
    if (st === "expired") return fail(res, 409, "invite-expired", "the invite has expired");
    if (st !== "waiting") return fail(res, 409, "game-taken", "the game already has a guest");
    joinGuest(p, nick, p.first, startMark(req));
    return send(res, 200, pvpView(p, "guest", p.guest.token));
  }
  if (!role) return fail(res, 403, "not-your-seat", "a pass or resignation needs this game's seat token");
  if (m[2] === "/rematch" || m[2] === "/rematch/cancel") {
    // this seat's own POST …/rematch marks its seat of the new game (E54 H14); a cancel marks nothing
    if (m[2] === "/rematch") p.lastMark = startMark(req);
    const err = m[2] === "/rematch" ? rematchBy(p, role) : rematchCancel(p, role);
    if (err) return fail(res, err[0], err[1], err[2]);
    return send(res, 200, pvpView(p, role, m[2] === "/rematch" ? true : null));
  }
  if (st === "waiting" || st === "expired") return fail(res, 409, "not-started", "the guest has not joined");
  if (st === "over") return fail(res, 409, "game-over", "the game is over (R06)");
  if (m[2] === "/resign") {
    const by = seatOfRole(p, role);
    if (heldN(p.g)) { restore(p.g, p.g.held[0]); p.g.held = null; }
    p.g.result = { kind: "resign", by, winner: by === "first" ? "second" : "first", rule: null };
    return send(res, 200, pvpView(p, role));
  }
  if (seatOfRole(p, role) !== seatToMove(p)) return fail(res, 409, "not-your-turn", "the other seat is to move");
  if (m[2] === "/passes/undo" || m[2] === "/confirm") {
    const err = heldStep(p.g, m[2] === "/confirm" ? "confirm" : "undo", b);
    if (err) return fail(res, err[0], err[1], err[2]);
    if (m[2] === "/confirm") pvpConfirm(p); else undoHeld(p.g);
    return send(res, 200, pvpView(p, role));
  }
  if (!b || !isPoint(b.to)) return fail(res, 400, "bad-request", "missing or malformed to");
  if (heldEnds(p.g)) return fail(res, 409, "move-not-confirmed", "the held passes end the move: confirm it or take a pass back first");
  const why = p.g.M.reason(p.g.st, b.to);
  if (why) return fail(res, 409, "illegal-pass", MESSAGES[why], why);
  if (b.hold === true) pvpHold(p, { x: b.to.x, y: b.to.y });
  else { if (heldN(p.g)) confirmHeld(p.g); pvpApply(p, { x: b.to.x, y: b.to.y }); }
  return send(res, 200, pvpView(p, role));
}

/* The mock-only hooks that act as "the other player" (see the header). */
const hookNick = (b, def) => (b && b.raw && typeof b.nickname === "string" && b.nickname ? b.nickname : nickname(b && b.nickname) || def);
async function pvpMock(req, res, path) {
  if (path === "/__mock/pvp/new") {
    let b; try { b = await body(req); } catch { return fail(res, 400, "bad-request", "malformed JSON"); }
    const size = CONFIG.sizes.find((z) => z.id === ((b && b.size) ?? CONFIG.defaults.size));
    if (!size) return fail(res, 400, "bad-request", "unknown size");
    const p = newPvpGame(size, hookNick(b, "Kuba"), b && typeof b.account === "string" ? b.account : null);
    p.first = b && (b.first === "host" || b.first === "guest") ? b.first : null;
    keep(pvps, p);
    return send(res, 201, pvpView(p, "host", p.host.token));
  }
  const m = path.match(/^\/__mock\/pvp\/([^/]+)\/(join|move|hold|undo|confirm|age|expire|forget|marks|rematch|rematch-cancel|rematch-lapse)$/);
  const p = m && pvps.get(m[1]);
  if (!p) return fail(res, 404, "not-found", "no such game");
  let b; try { b = await body(req); } catch { return fail(res, 400, "bad-request", "malformed JSON"); }
  enforce(p);
  const st = pvpState(p);
  if (m[2] === "forget") { pvps.delete(p.id); return send(res, 200, { forgotten: p.id }); }
  if (m[2] === "marks") return send(res, 200, { account: p.account, guestAccount: p.guestAccount });
  if (m[2] === "rematch" || m[2] === "rematch-cancel") {
    const role = b && b.seat === "guest" ? "guest" : "host";
    p.lastMark = null;
    const err = m[2] === "rematch" ? rematchBy(p, role) : rematchCancel(p, role);
    if (err) return fail(res, err[0], err[1], err[2]);
    return send(res, 200, pvpView(p, role, true));
  }
  if (m[2] === "rematch-lapse") {
    if (!p.rematch || p.rematch.state !== "proposed") return fail(res, 409, "no-proposal", "nothing to lapse");
    p.rematch.until = Date.now();
    enforce(p);
    return send(res, 200, { lapsed: true });
  }
  if (m[2] === "expire") {
    if (st === "waiting") p.createdAt = Date.now() - p.inviteMs;
    else if (st === "on") p.turnStart = Date.now() - p.turnMs;
    else return fail(res, 409, "game-over", "nothing to expire");
    return send(res, 200, { state: st });
  }
  if (m[2] === "join") {
    if (st !== "waiting") return fail(res, 409, st === "expired" ? "invite-expired" : "game-taken", "cannot join");
    joinGuest(p, hookNick(b, "Ola"), (b && b.first) || p.first, b && typeof b.account === "string" ? b.account : null);
    return send(res, 200, pvpView(p, "guest", p.guest.token));
  }
  if (m[2] === "age") {
    // the clocks of the turn and of a held finished move run `ms` further (#440, #441)
    const ms = b && typeof b.ms === "number" ? b.ms : 0;
    if (p.turnStart) p.turnStart -= ms;
    if (p.g.heldEndedAt) p.g.heldEndedAt -= ms;
    return send(res, 200, { aged: ms });
  }
  if (st !== "on") return fail(res, 409, "game-over", "the game is not on");
  const seat = b && b.seat ? seatOfRole(p, b.seat) : seatToMove(p);
  if (seat !== seatToMove(p)) return fail(res, 409, "not-your-turn", "that seat is not to move");
  const g = p.g, mover = g.toMove;
  if (m[2] === "hold") {
    // that seat holds passes until its move is finished, and waits (#440): a goal is never chosen
    if (heldEnds(g)) return fail(res, 409, "move-not-confirmed", "the held move waits");
    const one = b && b.one === true;
    do {
      const opts = g.M.legal(g.st), safe = opts.filter((q) => !g.M.goalOf(q));
      pvpHold(p, (safe.length ? safe : opts)[Math.floor(rnd() * (safe.length || opts.length))]);
    } while (!one && !heldEnds(g));
    return send(res, 200, pvpView(p, null));
  }
  if (m[2] === "undo" || m[2] === "confirm") {
    const err = heldStep(g, m[2], null);
    if (err) return fail(res, err[0], err[1], err[2]);
    if (m[2] === "confirm") pvpConfirm(p); else undoHeld(g);
    return send(res, 200, pvpView(p, null));
  }
  while (!g.result && g.toMove === mover) {
    const opts = g.M.legal(g.st), safe = opts.filter((q) => !g.M.goalOf(q));
    const pool = safe.length ? safe : opts;
    pvpApply(p, pool[Math.floor(rnd() * pool.length)]);
  }
  return send(res, 200, pvpView(p, null));
}

/* ---------- Accounts (spec 2026-12-24-login-authenticator-code) ---------- */
const accounts = createAccounts({ now: () => Date.now(), historyGames: (u) => ownTop(u).length, forget: forgetAccount });
/* #408: a deleted account's games stay without it: no mark, and in its PvP seats the
 * neutral nickname and no browser id (as the server's History.forgetAccount). */
const DELETED_NICKNAME = "(deleted account)";
function forgetAccount(u) {
  tournaments.forget(u);
  for (const g of games.values()) if (g.account === u) { g.account = null; g.browser = null; }
  for (const se of series.values()) if (se.account === u) { se.account = null; se.browser = null; }
  for (const p of pvps.values()) {
    if (p.account === u) { p.account = null; p.host.nickname = DELETED_NICKNAME; p.browser = null; }
    if (p.guestAccount === u) { p.guestAccount = null; if (p.guest) p.guest.nickname = DELETED_NICKNAME; p.guestBrowser = null; }
  }
}
/* ---------- Tournaments (E64–E66) ---------- */
const tournaments = createTournaments({
  now: () => Date.now(), sizes: CONFIG.sizes, levels: CONFIG.levels, nickname,
  startBotGame({ size, level, humanFirst, tournament }) {
    const g = newGame(size, level, humanFirst ? "human" : "bot");
    g.tournament = tournament;
    remember(g);
    if (botMove(g).length) g.lastAt = Date.now();
    return g.id;
  },
  botWinner(id) { const g = games.get(id); return !g ? undefined : g.result ? g.result.winner : null; },
  openPvp({ size, nickname: nick, tournament }) {
    const p = newPvpGame(size, nick, null);
    p.code = null; p.tournament = tournament;
    keep(pvps, p);
    return { id: p.id, token: p.host.token };
  },
  joinPvp(id, nick) { const p = pvps.get(id); joinGuest(p, nick, null, null); return p.guest.token; },
  pvpOutcome(id) {
    const p = pvps.get(id);
    if (!p) return { state: "gone", winner: null };
    enforce(p);
    const st = pvpState(p), w = st === "over" && p.g.result ? p.g.result.winner : null;
    return { state: st, winner: w ? (p.host.seat === w ? "host" : "guest") : null };
  }
});
async function tournamentApi(req, res, path) {
  if (!ACCOUNTS) return fail(res, 404, "not-found", "unknown API path");
  let b = {};
  if (req.method === "POST") {
    if (!/^application\/json\b/i.test(req.headers["content-type"] || "")) return fail(res, 400, "bad-request", "Content-Type must be application/json", "content-type");
    try { b = await body(req); } catch { return fail(res, 400, "bad-request", "malformed JSON"); }
  }
  const r = tournaments.handle(req.method, path, b, accounts.sessionUser(sessionToken(req)));
  if (!r) return fail(res, 404, "not-found", "unknown API path");
  return send(res, r.status, r.body);
}

const sessionToken = (req) => {
  const m = /(?:^|;\s*)ps_session=([^;]*)/.exec(req.headers.cookie || "");
  return m && m[1] ? m[1] : null;
};
const isAdmin = (req) => !!ADMIN_TOKEN && req.headers["x-admin-token"] === ADMIN_TOKEN;

/* ---------- Own history (spec 2026-12-25-own-game-history, E54) ---------- */
/* H2, H3: a game or series started with a valid session of an account whose box
 * is ticked is marked with its username; the lookup is read-only (no visit). */
const startMark = (req) => (ACCOUNTS ? accounts.markFor(sessionToken(req)) : null);
const isoOf = (ms) => (ms ? new Date(ms).toISOString() : null);
const ownGame = (g) => gameEntry(g, { startedAt: isoOf(g.startedAt), lastMoveAt: isoOf(g.lastAt), state: g.result ? "over" : "on", admin: g.admin, series: g.seriesRef || null, account: g.account });
/* A series of account `u` as an EntryDetail: its items are only u's own games (H7); the score is the series'. */
function ownSeries(se, u) {
  const items = se.games.map((id) => games.get(id)).filter((g) => g && g.account === u).map(ownGame);
  const sv = seriesView(se);
  const last = items.map((x) => x.lastMoveAt).filter(Boolean).sort().pop() || null;
  return { kind: "series", id: se.id, startedAt: isoOf(se.startedAt), lastMoveAt: last, size: se.size, level: se.level, bots: null,
    starter: items.length ? items[0].starter : null, state: sv.winner ? "over" : "on", result: null, winner: sv.winner,
    moves: items.reduce((n, x) => n + x.moves, 0), bestOf: se.bestOf, score: sv.score, games: items.length, admin: !!se.admin, account: u, items };
}
/* A PvP game in the history of `u` (H15): by its host mark or its guest mark, once
 * the guest joined; `you` is u's seat, the host's when u holds both (H16). */
function ownPvp(p, u) {
  if (!u || !p.guest || p.expiredAt || (p.account !== u && p.guestAccount !== u)) return null;
  enforce(p);
  const r = p.g.result;
  // As the server (H15): `account` is the reader's own, and the other seat's account never shows.
  const d = pvpDetail(p.g.passes, { id: p.id, size: p.size, startedAt: isoOf(p.createdAt), lastMoveAt: isoOf(p.lastAt), joinedAt: isoOf(p.joinedAt), result: r, state: r ? "over" : "on",
    host: p.host.nickname, guest: p.guest.nickname, hostSeat: p.host.seat, admin: false, account: u,
    you: p.account === u ? p.host.seat : p.guest.seat });
  delete d.guestAccount;
  return d;
}
/* The top-level own entries of `u` (H5, H6): single games, series and PvP games, newest start first. */
function ownTop(u) {
  const out = [];
  for (const p of pvps.values()) { const e = ownPvp(p, u); if (e) out.push(e); }
  for (const g of games.values()) if (u && g.account === u && !g.seriesRef) out.push(ownGame(g));
  for (const se of series.values()) if (u && se.account === u && se.games.every((id) => games.has(id))) out.push(ownSeries(se, u));
  return out.sort((a, b) => (a.startedAt < b.startedAt ? 1 : a.startedAt > b.startedAt ? -1 : a.id < b.id ? -1 : 1));
}
/* GET /api/v1/account/history and …/history/{kind}/{id} (H8): only the session's own account; not a visit. */
function historyApi(req, res, path, query) {
  if (req.method !== "GET") return fail(res, 404, "not-found", "unknown API path");
  const u = accounts.sessionUser(sessionToken(req));
  if (!u) return fail(res, 401, "unauthorized", "no valid session");
  if (path === "/api/v1/account/history") {
    const nat = (v, def) => (v === null ? def : /^\d+$/.test(v) ? Number(v) : NaN);
    const offset = nat(query.get("offset"), 0), limit = nat(query.get("limit"), 100);
    if (!Number.isSafeInteger(offset) || !Number.isSafeInteger(limit) || limit < 1 || limit > 500) return fail(res, 400, "bad-request", "offset and limit are whole numbers, limit 1–500");
    const all = ownTop(u);
    return send(res, 200, { total: all.length, entries: all.slice(offset, offset + limit).map(listItem) });
  }
  const m = path.match(/^\/api\/v1\/account\/history\/([^/]+)\/([^/]+)$/);
  let e = null;
  if (m && m[1] === "game") { const g = games.get(m[2]); if (g && g.account === u && !g.seriesRef) e = ownGame(g); }
  else if (m && m[1] === "pvp") { const p = pvps.get(m[2]); if (p) e = ownPvp(p, u); }
  else if (m && m[1] === "series") { const se = series.get(m[2]); if (se && se.account === u && se.games.every((id) => games.has(id))) e = ownSeries(se, u); }
  // Another account's entry, an unmarked one, an unknown id and another kind: the same 404.
  if (!e) return fail(res, 404, "not-found", "no such entry");
  accounts.countOpen(u);
  return send(res, 200, e);
}

/* POST /api/v1/account/games (#415): one finished game saved to the session's account, with the
 * proof of who played (X-Browser-Id for a game against the bot, X-Seat-Token for a pvp seat). */
let saveFails = 0; // POST /__mock/save-fail {"count": n}: the next n saves answer 500
function saveOwnGame(req, res, b) {
  const u = accounts.sessionUser(sessionToken(req));
  if (!u) return fail(res, 401, "unauthorized", "no valid session");
  if (saveFails > 0) { saveFails--; return fail(res, 500, "internal", "mock: a failed save"); }
  const id = typeof b.id === "string" ? b.id : "";
  if (b.kind === "game" && id) {
    const g = games.get(id);
    if (!g) return fail(res, 404, "not-found", "no such game");
    if (g.training) return fail(res, 409, "training-not-saved", "a training game is never saved");
    if (!g.result) return fail(res, 409, "game-not-over", "only a finished game can be saved");
    if (!req.headers["x-browser-id"] || req.headers["x-browser-id"] !== g.browser) return fail(res, 403, "not-your-game", "this browser did not play this game");
    const se = g.seriesRef ? series.get(g.seriesRef.id) : null;
    if ((g.account && g.account !== u) || (se && se.account && se.account !== u)) return fail(res, 409, "seat-taken", "another account's game");
    g.account = u;
    if (se) {
      se.account = u;
      for (const gid of se.games) { const o = games.get(gid); if (o && o.result && !o.account && o.browser === g.browser) o.account = u; }
      return send(res, 200, { saved: { kind: "series", id: se.id } });
    }
    return send(res, 200, { saved: { kind: "game", id: g.id } });
  }
  if (b.kind === "pvp" && id) {
    const p = pvps.get(id);
    if (!p) return fail(res, 404, "not-found", "no such game");
    const role = roleOfToken(p, req.headers["x-seat-token"]);
    if (!role) return fail(res, 403, "not-your-game", "this needs the seat token");
    if (!p.g.result) return fail(res, 409, "game-not-over", "only a finished game can be saved");
    const k = role === "host" ? "account" : "guestAccount";
    if (p[k] && p[k] !== u) return fail(res, 409, "seat-taken", "another account's seat");
    p[k] = u;
    return send(res, 200, { saved: { kind: "pvp", id: p.id } });
  }
  return fail(res, 400, "bad-request", "expected {kind: game or pvp, id}");
}

async function accountApi(req, res, path, query) {
  if (!ACCOUNTS) return fail(res, 404, "not-found", "unknown API path");
  if (path === "/api/v1/account/history" || path.startsWith("/api/v1/account/history/")) return historyApi(req, res, path, query);
  let b = {};
  if (req.method === "POST") {
    if (!/^application\/json\b/i.test(req.headers["content-type"] || "")) return fail(res, 400, "bad-request", "Content-Type must be application/json", "content-type");
    try { b = await body(req); } catch { return fail(res, 400, "bad-request", "malformed JSON"); }
    if (!b || typeof b !== "object") b = {};
  }
  if (path === "/api/v1/account/games" && req.method === "POST") return saveOwnGame(req, res, b);
  const r = accounts.handle(req.method, path, b, sessionToken(req));
  if (!r) return fail(res, 404, "not-found", "unknown API path");
  return send(res, r.status, r.body, r.cookie);
}

/* ---------- Admin endpoints (spec 2026-12-07-admin-view) ---------- */
let admin = null;
function adminApi(req, res, path, query) {
  if (!ADMIN_TOKEN) return fail(res, 404, "not-found", "unknown API path");
  if (req.headers["x-admin-token"] !== ADMIN_TOKEN) return fail(res, 401, "unauthorized", "the admin token is missing or wrong");
  if (path === "/api/v1/admin/accounts" || path.startsWith("/api/v1/admin/accounts/")) {
    if (!ACCOUNTS) return fail(res, 404, "not-found", "unknown API path");
    if (req.method === "GET" && path === "/api/v1/admin/accounts") { const r = accounts.adminList(); return send(res, r.status, r.body); }
    const rm = req.method === "POST" && path.match(/^\/api\/v1\/admin\/accounts\/([^/]+)\/reset$/);
    if (rm) { let u; try { u = decodeURIComponent(rm[1]); } catch { u = rm[1]; } const r = accounts.adminReset(u); return send(res, r.status, r.body); }
    const dm = req.method === "POST" && path.match(/^\/api\/v1\/admin\/accounts\/([^/]+)\/delete$/);
    if (dm) { let u; try { u = decodeURIComponent(dm[1]); } catch { u = dm[1]; } const r = accounts.adminDelete(u); return send(res, r.status, r.body); }
    const jm = req.method === "POST" && path.match(/^\/api\/v1\/admin\/accounts\/([^/]+)\/reject-delete$/);
    if (jm) { let u; try { u = decodeURIComponent(jm[1]); } catch { u = jm[1]; } const r = accounts.adminReject(u); return send(res, r.status, r.body); }
    return fail(res, 404, "not-found", "unknown API path");
  }
  if (req.method !== "GET") return fail(res, 404, "not-found", "unknown API path");
  if (!admin) admin = createAdmin({ newGame, applyPass, legal: (g) => g.M.legal(g.st), seeded, sizes: CONFIG.sizes, now: Date.now() });
  const reply = (r) => send(res, r.status, r.body);
  if (path === "/api/v1/admin/session") return send(res, 200, { admin: true, dataDir: false });
  if (path === "/api/v1/admin/entries") return reply(admin.list(query));
  if (path === "/api/v1/admin/stats") return reply(admin.stats(query));
  const m = path.match(/^\/api\/v1\/admin\/entries\/([^/]+)\/([^/]+)$/);
  if (m) return reply(admin.detail(m[1], m[2]));
  return fail(res, 404, "not-found", "unknown API path");
}

async function api(req, res, path, query) {
  if (path === "/api/v1/account" || path.startsWith("/api/v1/account/")) return accountApi(req, res, path, query);
  if (path === "/api/v1/admin" || path.startsWith("/api/v1/admin/")) return adminApi(req, res, path, query);
  if (path === "/api/v1/pvp" || path.startsWith("/api/v1/pvp/")) return pvpApi(req, res, path);
  if (path === "/api/v1/tournaments" || path.startsWith("/api/v1/tournaments/")) return tournamentApi(req, res, path);
  if (CREATOR && path.startsWith("/api/v1/matches")) return matchApi(req, res, path);
  if (CREATOR && (path === "/api/v1/match-series" || path.startsWith("/api/v1/match-series/"))) return mseriesApi(req, res, path);
  if (path === "/api/v1/series" || path.startsWith("/api/v1/series/")) return seriesApi(req, res, path);
  const m = path.match(/^\/api\/v1\/games\/([^/]+)(\/passes|\/passes\/undo|\/confirm|\/resign|\/takeback)?$/);
  if (req.method === "GET" && path === "/api/v1/config") return send(res, 200, CONFIG);
  if (req.method === "POST" && path === "/api/v1/games") {
    let b; try { b = await body(req); } catch { return fail(res, 400, "bad-request", "malformed JSON"); }
    const s = b && typeof b === "object" ? setupFrom(b) : null;
    if (!s) return fail(res, 400, "bad-request", "unknown size, level or first");
    if (b.training !== undefined && typeof b.training !== "boolean") return fail(res, 400, "bad-request", "training must be true or false");
    const g = newGame(s.size, s.level.id, s.first);
    g.training = b.training === true;
    // a training game is never marked for an own history (R19)
    g.account = g.training ? null : startMark(req); g.admin = isAdmin(req);
    g.browser = req.headers["x-browser-id"] || null; // #415: the proof of who played
    remember(g);
    const bm = botMove(g);
    if (bm.length) g.lastAt = Date.now();
    return send(res, 201, view(g, bm));
  }
  if (m) {
    const g = games.get(m[1]);
    if (!g) return fail(res, 404, "not-found", "no such game");
    enforceGame(g);
    if (!m[2] && req.method === "GET") return send(res, 200, view(g));
    if ((m[2] === "/passes/undo" || m[2] === "/confirm") && req.method === "POST") {
      let b; try { b = await body(req); } catch { return fail(res, 400, "bad-request", "malformed JSON"); }
      const err = heldStep(g, m[2] === "/confirm" ? "confirm" : "undo", b);
      if (err) return fail(res, err[0], err[1], err[2]);
      if (m[2] === "/passes/undo") { undoHeld(g); return send(res, 200, view(g)); }
      confirmHeld(g); g.lastAt = Date.now();
      const bm = !g.result && g.toMove !== g.human ? botMove(g) : [];
      if (bm.length) g.lastAt = Date.now();
      return send(res, 200, view(g, bm));
    }
    if (m[2] === "/takeback" && req.method === "POST") {
      if (g.busy > 0) { g.busy--; return fail(res, 409, "busy", "a pass of this game is being processed; try again when it answers"); }
      if (!g.training) return fail(res, 409, "not-training", "only a training game takes moves back");
      if (heldN(g)) { restore(g, g.held[0]); g.held = null; return send(res, 200, view(g)); } // held passes go first (#440)
      if (!takeback(g)) return fail(res, 409, "nothing-to-take-back", "there is no move of yours to take back");
      return send(res, 200, view(g));
    }
    if (m[2] === "/resign" && req.method === "POST") {
      if (g.result && !heldN(g)) return fail(res, 409, "game-over", "the game is over (R06)");
      if (heldN(g)) { restore(g, g.held[0]); g.held = null; }
      g.result = { kind: "resign", by: "human", winner: "bot", rule: null };
      g.lastAt = Date.now();
      return send(res, 200, view(g));
    }
    if (m[2] === "/passes" && req.method === "POST") {
      let b; try { b = await body(req); } catch { return fail(res, 400, "bad-request", "malformed JSON"); }
      if (!b || !isPoint(b.to)) return fail(res, 400, "bad-request", "missing or malformed to");
      if (heldEnds(g)) return fail(res, 409, "move-not-confirmed", "the held passes end the move: confirm it or take a pass back first");
      if (g.result) return fail(res, 409, "game-over", "the game is over (R06)");
      if (g.toMove !== g.human) return fail(res, 409, "not-your-turn", "the bot is to move");
      const why = g.M.reason(g.st, b.to);
      if (why) return fail(res, 409, "illegal-pass", MESSAGES[why], why);
      if (b.hold === true) { holdPass(g, { x: b.to.x, y: b.to.y }); return send(res, 200, view(g)); }
      if (heldN(g)) confirmHeld(g);
      applyPass(g, { x: b.to.x, y: b.to.y });
      g.lastAt = Date.now();
      const bm = !g.result && g.toMove !== g.human ? botMove(g) : [];
      return send(res, 200, view(g, bm));
    }
  }
  return fail(res, 404, "not-found", "unknown API path");
}

async function mock(req, res, path) {
  if (req.method === "GET" && path === "/__mock/log") return send(res, 200, log);
  if (req.method === "POST" && path.startsWith("/__mock/pvp/")) return pvpMock(req, res, path);
  if (req.method === "POST" && path.startsWith("/__mock/tournament/")) {
    let b; try { b = await body(req); } catch { return fail(res, 400, "bad-request", "malformed JSON"); }
    const r = tournaments.hook(path, b || {});
    return r ? send(res, r.status, r.body) : fail(res, 404, "not-found", "unknown mock path");
  }
  if (req.method === "POST" && path === "/__mock/account/expire-setups") return send(res, 200, { expired: accounts.expireSetups() });
  if (req.method === "POST" && path === "/__mock/account/age-delete-request") {
    let b; try { b = await body(req); } catch { return fail(res, 400, "bad-request", "malformed JSON"); }
    return send(res, 200, { aged: accounts.ageDeleteRequest(b && b.username, b && b.days) });
  }
  if (req.method === "POST" && path === "/__mock/drop") {
    let b; try { b = await body(req); } catch { return fail(res, 400, "bad-request", "malformed JSON"); }
    dropGets = Math.max(0, Number(b && b.count) || 0);
    return send(res, 200, { drop: dropGets });
  }
  if (req.method === "POST" && path === "/__mock/save-fail") {
    let b; try { b = await body(req); } catch { return fail(res, 400, "bad-request", "malformed JSON"); }
    saveFails = Math.max(0, Number(b && b.count) || 0);
    return send(res, 200, { count: saveFails });
  }
  if (req.method === "POST" && path === "/__mock/build") {
    let b; try { b = await body(req); } catch { return fail(res, 400, "bad-request", "malformed JSON"); }
    if (b && b.build === "absent") delete CONFIG.build; else CONFIG.build = b ? b.build : null;
    return send(res, 200, { build: CONFIG.build === undefined ? "absent" : CONFIG.build });
  }
  if (req.method === "POST" && path === "/__mock/game-age") {
    let b; try { b = await body(req); } catch { return fail(res, 400, "bad-request", "malformed JSON"); }
    const g = games.get(b && b.game), ms = b && typeof b.ms === "number" ? b.ms : 0;
    if (!g) return fail(res, 404, "not-found", "no such game");
    if (g.lastAt) g.lastAt -= ms; else g.startedAt -= ms;
    if (g.heldEndedAt) g.heldEndedAt -= ms;
    return send(res, 200, { aged: ms });
  }
  if (req.method === "POST" && path === "/__mock/busy") {
    let b; try { b = await body(req); } catch { return fail(res, 400, "bad-request", "malformed JSON"); }
    const g = games.get(b && b.game);
    if (!g) return fail(res, 404, "not-found", "no such game");
    g.busy = Math.max(0, Number(b.count ?? 1) || 0);
    return send(res, 200, { busy: g.busy });
  }
  if (req.method === "POST" && path === "/__mock/forget") {
    let b; try { b = await body(req); } catch { return fail(res, 400, "bad-request", "malformed JSON"); }
    const gone = series.delete(b && b.series) || mseries.delete(b && b.series);
    return gone ? send(res, 200, { forgotten: b.series }) : fail(res, 404, "not-found", "no such series");
  }
  if (req.method === "POST" && path === "/__mock/scenario") {
    let b; try { b = await body(req); } catch { return fail(res, 400, "bad-request", "malformed JSON"); }
    const s = setupFrom(b || {});
    if (!s) return fail(res, 400, "bad-request", "unknown size, level or first");
    const found = scenario(s.size, s.level.id, s.first, b.outcome);
    if (!found) return fail(res, 404, "not-found", "no such scenario found");
    remember(found.game);
    return send(res, 201, { id: found.game.id, hint: found.hint });
  }
  return fail(res, 404, "not-found", "unknown mock path");
}

async function file(req, res, path) {
  if (req.method !== "GET" && req.method !== "HEAD") { res.writeHead(405); return res.end(); }
  let rel;
  try { rel = decodeURIComponent(path); } catch { res.writeHead(400); return res.end(); }
  if (rel === "/" || rel === "") rel = "/index.html";
  let full = normalize(join(WEB, rel));
  if (full !== WEB && !full.startsWith(WEB + sep)) { res.writeHead(403); return res.end(); }
  if (STUB_ENGINE && full === join(WEB, "engine", "worker.mjs")) full = join(here, "stub-engine.mjs");
  if (ENGINE_DOWN && full === join(WEB, "engine", "worker.mjs")) {
    res.writeHead(200, { "Content-Type": TYPES[".mjs"], "Cache-Control": "no-cache" });
    return res.end(req.method === "HEAD" ? undefined : "postMessage({ ready: false, error: \"mock-server --engine-down\" });\n");
  }
  try {
    const st = await stat(full);
    if (!st.isFile()) throw new Error("not a file");
    const data = await readFile(full);
    res.writeHead(200, { "Content-Type": TYPES[extname(full)] || "application/octet-stream", "Cache-Control": "no-cache" });
    res.end(req.method === "HEAD" ? undefined : data);
  } catch {
    res.writeHead(404, { "Content-Type": "text/plain; charset=utf-8" });
    res.end("not found");
  }
}

const server = createServer(async (req, res) => {
  const url = new URL(req.url, "http://mock.invalid"), path = url.pathname;
  res.on("finish", () => {
    if (path.startsWith("/api/")) {
      log.push({ seq: ++logSeq, method: req.method, path, status: res.statusCode, adminToken: req.headers["x-admin-token"] ?? null, browserId: req.headers["x-browser-id"] ?? null, seatToken: req.headers["x-seat-token"] ?? null });
      if (log.length > 200) log.shift();
    }
  });
  try {
    if (path.startsWith("/api/")) return await api(req, res, path, url.searchParams);
    if (path.startsWith("/__mock/")) return await mock(req, res, path);
    return await file(req, res, path);
  } catch (e) {
    console.error(e);
    if (!res.headersSent) fail(res, 500, "internal", String(e && e.message || e));
  }
});
// --port 0 picks a free port; the line below names the one actually bound (ui.test.mjs reads it).
server.listen(PORT, HOST, () => console.log(`mock API + web/ on http://${HOST}:${server.address().port}/`));
