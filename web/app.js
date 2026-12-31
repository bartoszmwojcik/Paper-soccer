/* app.js — the screens of Paper Soccer: start → game → result.
 *
 * The server is the only source of rules (ADR 0001 §6, docs/api.md): the app
 * shows the `legal` points it receives, sends the point the player picked and
 * draws the passes it gets back, the bot's `botMove` one pass at a time.
 *
 * Creator mode (the config lists `catalogue`) adds every catalogue bot to the
 * start screen and the match screen, where two bots play each other one
 * `next` request at a time (step, or play/pause at a chosen speed).
 *
 * Once a game or a match is over, the replay bar (E28) moves the board through
 * it by whole moves or single passes: the board shows a prefix of `passes`,
 * with no server request (replay.js).
 *
 * A series (E05, docs/api.md "Series"): best of 3 or 5 against one bot. The
 * server owns the series (who starts, the score, when it is decided); its games
 * are ordinary Games on the usual routes, each naming its series, and the app
 * fetches the Series to show the series bar and the score on the result card.
 * In creator mode a MatchSeries does the same for two bots; its matches open
 * with random passes (`opening`), drawn dashed and listed as "losowe otwarcie".
 *
 * Person vs person (E52, spec 2026-12-24-person-vs-person): "Przeciwnik:
 * człowiek" creates an invite (POST /pvp); the host waits on #pvp/<id> with the
 * invite link and the 6-character join code; the guest opens #join/<id>, or types
 * the code under "Dołącz kodem" on the start screen (GET /pvp/code/<code> → #join/<id>). The seat token lives in localStorage
 * (api.js) and goes with every request of that game. The page polls GET
 * /pvp/<id> every 2 s only while it waits for a guest or for the other side's
 * move, never while the tab is hidden, and draws only the passes not drawn yet.
 * The countdowns run from the server's `now`, never from the browser's clock.
 *
 * Accounts (E53, spec 2026-12-24-login-authenticator-code, W2–W3): only when the
 * config says `accounts: true`. Then every page load asks GET /account (a visit,
 * which keeps the login for 30 more days), the header shows "Zaloguj się" or
 * "Zalogowano jako {username} · Wyloguj", and #account has "Zaloguj się" (the
 * username and a code) and "Załóż konto" (a username → the setup: the QR code
 * drawn as SVG from the server's `qr` rows, the key in groups of 4 and the
 * otpauth link → the code), with "Mam kod resetu" for a reset account. The login
 * is an HttpOnly cookie: the page never sees it. Usernames are always escaped.
 *
 * Own history (E54, spec 2026-12-25-own-game-history, W2–W3): logged in, #account
 * has the box "Chcę zapisywać swoje gry do późniejszego przeglądu" (POST
 * /account/store-games) and the header adds "Moje gry". #history lists the own
 * games and series (GET /account/history, newest first, 100 at a time) and
 * #history/<kind>/<id> shows one read-only with the result screen's replay (a
 * series' games as buttons, one at a time). A PvP game (W6, H16) lists as "vs
 * {nickname}" with the result from the player's seat `you`, and opens on the PvP
 * board turned to that seat, its pens and card named by nickname. Not logged in,
 * #history shows the login prompt; with accounts off it is the start screen.
 *
 * Start screen redesign (E55–E58, spec 2026-12-25-start-screen-redesign): #start is
 * a front page (a pitch, a recorded sample rally from demo-rally.json, two cards,
 * the code row, three rule notes); "Zagraj z botem" opens #new/bot (level chips,
 * games, who starts, then the pitch), "Trening" (only with the browser engine,
 * issue #383) #new/training (the same without games) and "Zagraj z kimś" #new/person (the
 * nickname, then the pitch); the choices are remembered in `paper-soccer.setup`.
 * A corner toolbar (PL | EN, the theme button, the account button and its menu)
 * sits on every screen. The host's waiting screen leads with the code and the
 * short link #k/<code> (its QR code when the server sends `qr`), and one share
 * message carries both; a guest opening #k/<code> lands on the join form.
 *
 * Tournaments (E64–E66, spec 2026-12-30-tournament): only with accounts on; the screens
 * live in tournament.js (#t/new, #t/<id>, "Moje turnieje" on the front page, "Minione
 * turnieje" on the account screen). A game opened from a tournament is an ordinary game
 * or PvP game whose result screen offers "Wróć do turnieju" instead of a rematch, a new
 * game or a takeback.
 *
 * Routes (location.hash): #start, #new/bot, #new/training, #new/person, #k/<code>, #game/<id>, #result/<id>, #match/<id>,
 * #join/<id>, #pvp/<id>, #account, #history, #history/<game|series>/<id>, #t/new, #t/<id>.
 * `#admin=<token>` (admin view, C1) stores the token, drops the hash and opens
 * admin.html; with a stored token the front page shows a small Admin link (C3).
 * Query: ?lang=pl|en &theme=light|dark &dots=1 (occupied points, unadvertised, A3) &still=1 (no pen animation, no pauses).
 * Theme and language are remembered in localStorage.
 */
import * as api from "./api.js";
import * as Board from "./board.js";
import * as Replay from "./replay.js";
import { STR } from "./strings.js";
import * as TrainerView from "./trainer-view.js";
import { renderVersion } from "./version.js";
import { createTournaments } from "./tournament.js";

const ARROWS = { "0,-1": "↑", "1,-1": "↗", "1,0": "→", "1,1": "↘", "0,1": "↓", "-1,1": "↙", "-1,0": "←", "-1,-1": "↖" };
const WARN_RULE = { "segment-used": "R02", "along-side": "R02", "not-neighbour": "R02", "off-board": "R02", illegal: "R02" };
const $ = (id) => document.getElementById(id);

/* ---------- The admin token in the address (C1) ---------- */
/* `#admin=<token>`: store the token (URL-decoded), replace the address with one
 * without the hash, and open the admin page. Nothing else reads the hash token. */
function captureAdmin() {
  if (!location.hash.startsWith("#admin=")) return false;
  const raw = location.hash.slice("#admin=".length);
  let token = raw;
  try { token = decodeURIComponent(raw); } catch { /* keep it as typed */ }
  token = token.trim();
  if (token) api.setAdminToken(token);
  history.replaceState(null, "", location.pathname + location.search);
  location.assign("admin.html");
  return true;
}
const leaving = captureAdmin();
/* Back from the admin page may restore this page as it was left, never started: start it afresh. */
if (leaving) window.addEventListener("pageshow", (e) => { if (e.persisted) location.reload(); });

/* ---------- Preferences ---------- */
const params = new URLSearchParams(location.search);
function stored(key) { try { return localStorage.getItem("paper-soccer." + key); } catch { return null; } }
function store(key, v) { try { localStorage.setItem("paper-soccer." + key, v); } catch { /* private mode */ } }
const pick = (q, s, ok, def) => (ok.includes(q) ? q : ok.includes(s) ? s : def);
const ui = {
  lang: pick(params.get("lang"), stored("lang"), ["pl", "en"], "pl"),
  theme: pick(params.get("theme"), stored("theme"), ["light", "dark"], "light"),
  // Occupied-point dots (H, A3): only the unadvertised ?dots=1; the old stored setting is dropped.
  dots: params.get("dots") === "1",
  still: params.get("still") === "1"
};
try { localStorage.removeItem("paper-soccer.dots"); } catch { /* private mode */ }

/* ---------- State ---------- */
let config = null;                 // GET /api/v1/config
const setup = { nickname: stored("nickname") || "", size: null, level: null, first: null, bestOf: 1, mFirst: null, mSecond: null, mSize: null, mBestOf: 1, mSeed: "" };
const BEST_OF = [1, 3, 5];
/* Remembered choices (E55-S02): `paper-soccer.setup` = {level, bestOf, first, size},
 * written when a game, a series or an invite starts. A missing or unparsable value,
 * or a level or size Config no longer lists, means the defaults. */
function rememberedSetup() {
  try { const v = JSON.parse(stored("setup") || "null"); return v && typeof v === "object" && !Array.isArray(v) ? v : {}; } catch { return {}; }
}
function rememberSetup() {
  store("setup", JSON.stringify({ level: setup.level, bestOf: setup.bestOf, first: setup.first, size: setup.size }));
}
let game = null;                   // the last Game the server sent
let shown = null;                  // what the board shows: {passes, turn} — lags behind `game` while drawing
/* How long a pass request may take before the bot-thinking indicator shows. */
const THINKING_AFTER_MS = 350;
let busy = false;                  // a request is out or the bot's passes are being drawn
let warnKey = null, startWarn = null;
let screen = "start", epoch = 0, animateFrom = -1;
/* The forms that are not a board: the front page, the setup steps, the PvP waiting and join screens, the account and the history list. */
const FORM_SCREENS = ["start", "new-bot", "new-training", "new-person", "pvp-wait", "pvp-join", "account", "history", "tour-new", "tour"];
let match = null;                  // the last Match the server sent (creator mode)
let series = null;                 // the last Series the server sent, while a game of it shows
let mseries = null;                // the last MatchSeries the server sent, while a match of it shows
let resultWarn = null;
let matchWarn = null;
let playing = false, thinking = false;
/* The pause between moves while a match plays, by speed. */
const SPEEDS = { slow: 1500, normal: 600, fast: 150 };
let speed = "normal";
/* Move replay (E28): null, or the cursor over a finished Game's or Match's passes. */
let rp = null;
let replayUnit = stored("replay-unit") === "pass" ? "pass" : "move";
let rpScroll = false;              // scroll the current move-list entry into view on the next render
/* Person vs person (E52). */
let pvp = null;                    // the last PvpGame the server sent
let pvpId = null;                  // the PvP game of the current route, or null (no polling off its route)
let pvpWarn = null, pvpNet = false, nickWarn = null, copyNote = null, qrOpen = false;
let joinCode = "", codeWarn = null, codeBusy = false;  // the front page's code row, its message, a lookup running
let joinState = "loading", joinFor = null, joinWarn = null, pvpMsg = null, joinNick = stored("nickname") || "";
let clockSkew = 0;                 // the server's clock minus this browser's (T4)
let gameNowSeen = null;            // the game answer's now the skew was last taken from (#441)
const POLL_MS = 2000;
const POLL_OWN_MS = 10000;         // on this browser's own turn: slowly, so an opponent's resignation still shows (J8)
let pollTimer = null, polling = false;
/* Rematch (#395): the result screen polls for the other player's proposal while it
 * is pending, and otherwise for REMATCH_WATCH_MS after the game ended or the last
 * change of the proposal; then it stops (no endless polling of a finished game). */
const POLL_REMATCH_MS = 5000;
const REMATCH_WATCH_MS = 15 * 60000;
let rematchWatchEnd = 0, rematchBusy = false, rematchWarn = null, rematchFollowing = false;
let rematchSeq = 0;                // bumped by each rematch request: a poll sent before it is stale
/* Accounts (E53). `me` is the logged-in {username, createdAt}, or null; `meKnown`
 * once GET /account has answered. `acc` is the #account screen's state. */
let me = null, meKnown = false;
let accountReady = null;           // the GET /account of this page load, once asked
const acc = { reset: false, setup: null, setupGone: false, busy: null, loginWarn: null, createWarn: null, confirmWarn: null, keyNote: null, forHistory: false, deleted: false };
/* Own history (E54). `hist` is the #history list, `own` the entry open on
 * #history/<kind>/<id>, and `box` the account screen's box while it saves. */
const HISTORY_PAGE = 100;
const hist = { entries: [], total: 0, loaded: false, busy: false, warn: null, gen: 0 };
const own = { kind: null, id: null, detail: null, index: 0 };
const box = { busy: false, want: false, note: null, warn: null };

const t = () => STR[ui.lang];
const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", "\"": "&quot;" })[c]);
const sleep = (ms) => new Promise((r) => setTimeout(r, ui.still ? 0 : ms));
const motion = (name) => parseFloat(Board.css(name)) || 0;

const humanSeat = (g) => (g.human === "first" ? 0 : 1);
const seatOf = (g, by) => (by === "human" ? humanSeat(g) : 1 - humanSeat(g));
const sizeLabel = (s) => s.length + " × " + s.width;
const levelOf = (id) => (config ? config.levels.find((l) => l.id === id) : null);
const levelRank = (id) => { const l = levelOf(id); return l ? l.rank : "?"; };
/* A public level by its rank; a creator game's bot by its catalogue id (U3). */
const botLabel = (id) => { const l = levelOf(id); return l ? t().levelShort(l.rank) : id; };
const botTitle = (id) => { const l = levelOf(id); return l ? t().levelName(l.rank) : id; };
const GROUPS = ["public", "classic", "experiment", "rejected"];
const penWord = (seat) => "<span class=\"pen-word p" + seat + "\">" + esc(t().penName[seat]) + "</span>";
const badge = (r) => "<span class=\"rule-badge\">" + r + "</span>";

/* Screen direction of a pass: the board is turned when the human plays second
 * (a match is never turned). */
function dir(flip, from, to) {
  const k = flip ? -1 : 1;
  return (k * (to.x - from.x)) + "," + (k * (to.y - from.y));
}
/* The Series of the game on screen, or null (a single game, or not loaded). */
const seriesOf = (g) => (g && g.series && series && series.id === g.series.id ? series : null);
const mseriesOf = (m) => (m && m.series && mseries && mseries.id === m.series.id ? mseries : null);
const target = (bestOf) => (bestOf + 1) / 2;
function viewPasses(g, passes) {
  return passes.map((p) => ({ from: p.from, to: p.to, seat: seatOf(g, p.by), move: p.move, bounce: p.bounce }));
}
/* Held passes (#440): the passes of the move in progress the player has not confirmed
 * yet. They are drawn after the game's own passes, dashed (Board: `provisional`). */
const heldCount = (src) => (src && Array.isArray(src.pending) ? src.pending.length : 0);
const heldView = (g) => viewPasses(g, g.pending || []).map((p) => Object.assign(p, { provisional: true }));
const gameShown = (g) => viewPasses(g, g.passes).concat(heldView(g));
const HELD_CODES = ["move-not-confirmed", "pending-changed", "nothing-pending", "move-not-finished"];
/* A held-pass request refused because the held passes changed (a double press, another tab). */
const heldFailure = (e) => (e instanceof api.ApiError && HELD_CODES.includes(e.code) ? "heldChanged" : null);
const DOUBLE_TAP_MS = 500;         // a second tap on the ball sooner than this after the pass never confirms
let heldAt = 0;                    // when this page's last held pass was answered
let heldNotice = null;             // the other player's take-back, shown until their next change (#440)
/* The ball of the shown position; before any pass it is where the first pass
 * started (the centre, R01), not where the game ended. */
function shownBall() {
  if (shown.passes.length) return shown.passes[shown.passes.length - 1].to;
  const src = screen === "match" ? match : isPvpBoard() ? pvp : screen === "own" ? ownItem() : game;
  return src.passes.length ? src.passes[0].from : src.ball || { x: src.size.width / 2, y: src.size.length / 2 };
}
/* The final position shows (no replay, or replay at its end): only then the goal
 * or stuck mark and the result card (D16). */
const atFinal = () => (!rp || Replay.atEnd(rp)) && TV.cut() < 0;
const matchSeat = (by) => (by === "first" ? 0 : 1);
const matchView = (m) => m.passes.map((p) => ({ from: p.from, to: p.to, seat: matchSeat(p.by), move: p.move, bounce: p.bounce, opening: !!p.opening }));
const matchIdOf = (m, seat) => (seat === 0 ? m.first : m.second);
function movesOf(passes) {
  const out = [];
  passes.forEach((p) => { (out[p.move] = out[p.move] || []).push(p); });
  return out;
}

/* ---------- Rendering ---------- */
function renderTexts() {
  const s = t();
  document.documentElement.lang = ui.lang;
  document.documentElement.setAttribute("data-theme", ui.theme);
  document.title = s.title;
  document.querySelectorAll("[data-i18n]").forEach((n) => {
    const k = n.getAttribute("data-i18n");
    // The tournament texts (tour.…) are nested; other dotted keys are set by their own render.
    const v = k.startsWith("tour.") ? s.tour[k.slice(5)] : s[k];
    if (typeof v === "string") n.textContent = v;
  });
  document.querySelectorAll("[data-set-lang]").forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.setLang === ui.lang)));
  $("lang-switch").setAttribute("aria-label", s.language);
  // The theme button names the theme it switches to (F).
  const other = ui.theme === "dark" ? "light" : "dark";
  $("btn-theme").setAttribute("aria-label", s.themeTo[other]);
  $("btn-theme").title = s.themeTo[other];
  $("rules").setAttribute("aria-label", s.rulesLabel);
  // The privacy page (#408) opens in the game's language and theme.
  document.querySelectorAll("a[href^=\"privacy.html\"]").forEach((a) => { a.href = "privacy.html?lang=" + ui.lang + "&theme=" + ui.theme; });
  document.querySelectorAll("[data-speed]").forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.speed === speed)));
  $("subtitle").textContent = (screen === "pvp-wait" || isPvpBoard()) && pvp ? (pvp.guest ? s.subPvp(pvpNick(pvp, "first"), pvpNick(pvp, "second"), sizeLabel(pvp.size)) : s.subPvpWait(sizeLabel(pvp.size)))
    : screen === "pvp-join" ? (joinFor ? s.subPvpWait(sizeLabel(joinFor.size)) : s.subStart)
    : screen === "match" && match ? s.subMatch(match.first, match.second, sizeLabel(match.size))
    : screen === "own" && ownPv() ? s.subPvp(pvpNick(ownPv(), "first"), pvpNick(ownPv(), "second"), sizeText(ownPv().size))
    : screen === "own" && ownItem() ? s.subGame(botLabel(ownItem().level), sizeText(ownItem().size))
    : screen === "new-bot" || screen === "new-training" || screen === "new-person" ? ""
    : FORM_SCREENS.includes(screen) || !game ? s.subStart : s.subGame(botLabel(game.level), sizeLabel(game.size)) + (game.training ? " · " + s.trainer.subTag : "");
  renderSeriesBar();
  renderCorner();
}

/* The series bar (C2, C4): "Seria do 2 wygranych · gra 2 · Ty 1 : 0 bot". */
function renderSeriesBar() {
  const s = t(), bar = $("series-bar");
  let txt = null;
  if (screen === "match" && match) {
    const ms = mseriesOf(match);
    if (ms) txt = s.seriesBar(target(ms.bestOf), match.series.index + 1, ms.bots[0], ms.score[0], ms.score[1], ms.bots[1]);
  } else if ((screen === "game" || screen === "result") && game) {
    const se = seriesOf(game);
    if (se) txt = s.seriesBar(target(se.bestOf), game.series.index + 1, s.seriesYou, se.score.human, se.score.bot, s.seriesBot);
  }
  bar.hidden = txt === null;
  bar.textContent = txt || "";
}

/* A start warning (a failed Config, a lost game, a refused start) on the screen that shows it. */
function renderStartWarn(id) {
  const s = t();
  $(id).hidden = !startWarn;
  if (startWarn) $(id + "-msg").textContent = s.warn[startWarn] || s.warn.server;
}

/* The front page (E55, § A): the cards are disabled until Config is in; the code row (E52). */
function renderFront() {
  const s = t();
  renderStartWarn("start-warn");
  $("retry-row").hidden = !!config;
  $("admin-entry").hidden = !api.adminToken();
  renderVersion($("version-line"), config, s.version);
  $("card-bot").disabled = !config;
  $("card-person").disabled = !config;
  // Training (issue #383): its own door, only with the browser engine (Config.engine and WebAssembly).
  $("card-training").hidden = !engineOk();
  $("card-training").disabled = !config;
  $("card-bot-hint").textContent = s.cardBotHint(config ? config.levels.length : 5);
  const code = $("join-code");
  if (code.value !== joinCode && document.activeElement !== code) code.value = joinCode;
  $("btn-join-code").disabled = busy;
  $("btn-join-code").textContent = busy && codeBusy ? s.joinCodeBusy : s.joinCodeBtn;
  $("join-code-warn").hidden = !codeWarn;
  if (codeWarn) $("join-code-warn-msg").textContent = s.codeWarn[codeWarn] || s.warn[codeWarn] || s.warn.server;
  renderDemo();
  Tour.renderFront();
}

/* The pitch chips of a setup step, asked last (§ B 7, § C). */
function renderSizes(id) {
  const s = t();
  if (!config) { $(id).innerHTML = "<p class=\"t-soft\">" + esc(s.loading) + "</p>"; return; }
  const name = id === "sizes-bot" ? "size-bot" : "size-person";
  $(id).innerHTML = config.sizes.map((z) =>
    "<label class=\"choice\"><input type=\"radio\" name=\"" + name + "\" value=\"" + esc(z.id) + "\"" + (setup.size === z.id ? " checked" : "") + ">" +
    "<span class=\"face\"><span class=\"name\">" + esc(sizeLabel(z) + (z.length > z.width ? "" : " (" + s.sizeShorter + ")")) +
    "</span></span></label>").join("");
}

/* #new/bot (§ B): level chips (rank only), games, who starts, "Zacznij grę", the pitch; creator sections last.
 * #new/training (issue #383) is the same section for one training game: its own title and
 * button, no "Rozgrywka" and no creator sections; without the engine it falls back to #new/bot. */
function renderNewBot() {
  const s = t();
  const training = screen === "new-training";
  if (training && config && !engineOk()) { history.replaceState(null, "", "#new/bot"); show("new-bot"); return; }
  renderStartWarn("bot-warn");
  $("new-bot-h").textContent = training ? s.trainer.newH : s.newBotH;
  $("btn-start").disabled = !config || busy;
  $("btn-start").textContent = busy ? s.starting : training ? s.trainer.start : s.startGame;
  renderSizes("sizes-bot");
  if (!config) { $("levels").innerHTML = ""; return; }
  const levels = config.levels.slice().sort((a, b) => a.rank - b.rank);
  $("levels").innerHTML = levels.map((l) =>
    "<label class=\"choice level-chip\"><input type=\"radio\" name=\"level\" value=\"" + esc(l.id) + "\" aria-label=\"" + esc(s.levelChip(l.rank)) + "\"" + (setup.level === l.id ? " checked" : "") + ">" +
    "<span class=\"face\"><span class=\"name\">" + esc(l.rank) + "</span></span></label>").join("");
  const first = document.querySelector("input[name=first][value=\"" + setup.first + "\"]");
  if (first) first.checked = true;
  const bo = document.querySelector("input[name=bestof][value=\"" + setup.bestOf + "\"]");
  if (bo) bo.checked = true;
  // A training game is a single game, so "Rozgrywka" hides.
  $("series-choice").hidden = training;
  // A series draws who starts (SR3), so the choice hides (C1).
  $("first-choice").hidden = setup.bestOf > 1 && !training;
  $("series-note").hidden = setup.bestOf === 1 || training;
  renderCreator();
  if (training) { $("creator-game").hidden = true; $("creator-match").hidden = true; }
}

/* #new/person (§ C): the nickname (or "Grasz jako …" when logged in), "Utwórz zaproszenie", the pitch. */
function renderNewPerson() {
  const s = t();
  renderStartWarn("person-warn");
  renderSizes("sizes-person");
  $("btn-invite").disabled = !config || busy;
  $("btn-invite").textContent = busy ? s.creatingInvite : s.createInvite;
  const nick = $("nickname");
  if (nick.value !== setup.nickname && document.activeElement !== nick) nick.value = setup.nickname;
  renderPlayingAs("nickname");
  $("nickname-warn").hidden = !nickWarn;
  if (nickWarn) $("nickname-warn-msg").textContent = s.warn[nickWarn] || s.warn.server;
}

/* ---------- The sample rally (E55-S03, § A) ---------- */
/* A checked-in recording (demo-rally.json): drawn one pass every 600 ms, then the
 * goal circle, a 2 s pause and a restart. Still (the final position) under
 * prefers-reduced-motion or ?still=1. The browser judges nothing: it only draws. */
const demo = { data: null, failed: false, step: -1, timer: null, loading: false };
const demoStill = () => ui.still || matchMedia("(prefers-reduced-motion: reduce)").matches;
async function loadDemo() {
  if (demo.data || demo.loading || demo.failed) return;
  demo.loading = true;
  try {
    const r = await fetch("demo-rally.json");
    if (!r.ok) throw new Error("demo-rally.json: " + r.status);
    demo.data = demoOf(await r.json());
  } catch { demo.failed = true; }
  demo.loading = false;
  if (screen === "start") renderDemo();
}
/* demo-rally.json → what Board.draw needs. The file lists the points the ball reaches, in order,
 * from the centre, each with its pen (`seat`) and whether it bounced; a pass after a bounce
 * belongs to the same move. Only drawing: the engines checked the recording (DemoRallySpec). */
function demoOf(j) {
  const m = /^(\d+)x(\d+)$/.exec(String(j && j.size));
  const size = m ? { id: j.size, length: Number(m[1]), width: Number(m[2]) } : null;
  const raw = j && Array.isArray(j.passes) ? j.passes : [];
  if (!size || !raw.length || !raw.every((p) => Number.isInteger(p.x) && Number.isInteger(p.y))) throw new Error("demo-rally.json: no size or passes");
  const start = { x: size.width / 2, y: size.length / 2 };
  let from = start, move = 0;
  const passes = raw.map((p, i) => {
    if (i > 0 && !raw[i - 1].bounce) move++;
    const pass = { from, to: { x: p.x, y: p.y }, seat: p.seat === 1 ? 1 : 0, move, bounce: !!p.bounce };
    from = pass.to;
    return pass;
  });
  const end = from;
  return { size, passes, start, goal: end.y < 0 ? "top" : end.y > size.length ? "bottom" : null };
}
function drawDemo() {
  const d = demo.data, s = t(), n = demo.step < 0 ? d.passes.length : demo.step;
  const passes = d.passes.slice(0, n), ball = n ? passes[n - 1].to : d.start;
  Board.draw($("demo-board"), {
    size: d.size, flip: false, passes, ball,
    lastMove: n ? passes[n - 1].move : -1,
    animateFrom: demoStill() || demo.step < 0 ? -1 : n - 1, dots: false,
    padX: Board.num("board-pad-x-phone"),
    targets: [], targetSeat: 0, onTarget: () => {}, onMiss: null,
    labels: null,
    dirName: () => "", ariaLabel: s.demoLabel,
    goalMark: n === d.passes.length && d.goal ? d.goal : null, stuck: false
  });
  const svg = $("demo-board");
  svg.setAttribute("role", "img");
  svg.setAttribute("aria-label", s.demoLabel);
}
function stopDemo() { clearTimeout(demo.timer); demo.timer = null; }
function demoTick() {
  demo.timer = null;
  if (screen !== "start" || !demo.data || document.hidden) return;
  const all = demo.data.passes.length;
  demo.step = demo.step < 0 || demo.step >= all ? 0 : demo.step + 1;
  drawDemo();
  demo.timer = setTimeout(demoTick, demo.step >= all ? 2000 : 600);
}
function renderDemo() {
  if (!demo.data) { $("demo").hidden = true; loadDemo(); return; }
  $("demo").hidden = false;
  if (demoStill()) { stopDemo(); demo.step = -1; drawDemo(); return; }
  // Running: the timer draws each pass; a re-render of the page leaves the drawing alone.
  if (!demo.timer) { if (demo.step < 0) demo.step = 0; drawDemo(); demo.timer = setTimeout(demoTick, 600); }
}

/* The creator sections (U2), only when the config lists the catalogue. */
function renderCreator() {
  const s = t(), cat = config && config.catalogue;
  $("creator-game").hidden = !cat;
  $("creator-match").hidden = !cat;
  if (!cat) return;
  const groups = GROUPS.concat(cat.map((e) => e.group).filter((g, i, a) => !GROUPS.includes(g) && a.indexOf(g) === i));
  const byGroup = groups.map((g) => [g, cat.filter((e) => e.group === g)]).filter(([, es]) => es.length);
  // a public level is checked in the levels above; the same id here shares the radio group
  $("catalogue").innerHTML = byGroup.map(([g, es]) =>
    "<h3 class=\"cat-group\">" + esc(s.groupName[g] || g) + "</h3><div class=\"opts\">" + es.map((e) =>
      "<label class=\"choice wide cat\"><input type=\"radio\" name=\"level\" value=\"" + esc(e.id) + "\"" + (setup.level === e.id && !levelOf(e.id) ? " checked" : "") + ">" +
      "<span class=\"face\"><span class=\"name bot-id\">" + esc(e.id) + "</span><span class=\"hint\">" + esc(e.description) + "</span></span></label>").join("") + "</div>").join("");
  const options = (sel) => byGroup.map(([g, es]) => "<optgroup label=\"" + esc(s.groupName[g] || g) + "\">" +
    es.map((e) => "<option value=\"" + esc(e.id) + "\"" + (sel === e.id ? " selected" : "") + ">" + esc(e.id) + "</option>").join("") + "</optgroup>").join("");
  $("match-first").innerHTML = options(setup.mFirst);
  $("match-second").innerHTML = options(setup.mSecond);
  $("match-size").innerHTML = config.sizes.map((z) => "<option value=\"" + esc(z.id) + "\"" + (setup.mSize === z.id ? " selected" : "") + ">" + esc(sizeLabel(z)) + "</option>").join("");
  $("match-bestof").innerHTML = BEST_OF.map((n) => "<option value=\"" + n + "\"" + (setup.mBestOf === n ? " selected" : "") + ">" + esc(s.bestOf(n)) + "</option>").join("");
  const seed = $("match-seed");
  if (seed.value !== setup.mSeed) seed.value = setup.mSeed;
  seed.placeholder = s.seedHint;
  $("btn-match").disabled = busy;
}

function legendHtml(g) {
  const s = t(), h = humanSeat(g);
  return [0, 1].map((seat) => {
    const who = "<strong>" + esc(seat === h ? s.you : s.bot(botLabel(g.level))) + "</strong>";
    return "<li><svg class=\"pen-sample\" data-pen=\"" + seat + "\" aria-hidden=\"true\"></svg><span>" + who + " — " + esc(s.penName[seat]) + ", " + esc(s.penLine[seat]) + "</span></li>";
  }).join("");
}
function drawSamples(root) { root.querySelectorAll("svg[data-pen]").forEach((svg) => Board.penSample(svg, Number(svg.dataset.pen), 0, svg.dataset.dashed === "1")); }

/* The move list. In replay every entry is a button that jumps to the position
 * after that move; the current entry is marked and later ones are faded (D16). */
function renderMoves() {
  const ol = $("moves"), s = t(), passes = rp ? rp.all : shown.passes;
  // Keep keyboard focus on a move-list button across the redraw.
  const a = document.activeElement, refocus = a && a.classList && a.classList.contains("move-jump") && ol.contains(a) ? a.dataset.move : null;
  if (!passes.length) { ol.innerHTML = "<li class=\"empty\">" + esc(s.noMoves) + "</li>"; return; }
  const moves = movesOf(passes);
  const cur = rp ? (rp.cursor ? rp.all[rp.cursor - 1].move : -1) : passes[passes.length - 1].move;
  const flip = screen === "match" ? false : isPvpBoard() ? pvpFlip(pvp) : ownPv() ? pvpFlip(ownPv()) : (screen === "own" ? ownItem() : game).human !== "first";
  // Training mode: each complete move's verdict pill; "Analiza niedostępna" when the engine is down.
  const ls = TV.listState(), graded = ls.graded, nGraded = ls.n;
  const isDown = ls.down;
  const pill = (m) => (graded && !isDown && m < nGraded ? TV.verdictHtml(m) : "");
  const down = isDown ? "<li class=\"trainer-off\">" + esc(s.trainer.unavailable) + "</li>" : "";
  ol.innerHTML = down + moves.map((ps, m) => {
    if (!ps) return "";
    // A random opening pass (a bot series, E05) is underlined dashed and the move is labelled.
    const op = ps.some((p) => p.opening);
    const ds = ps.map((p) => dir(flip, p.from, p.to)), said = ds.map((d) => s.dirs[d]).join(", ") + (op ? " (" + s.opening + ")" : "");
    const cls = "p" + ps[0].seat + (op ? " is-opening" : "") + (m === cur ? " mark-last" : "") + (rp && m > cur ? " is-later" : "");
    const n = "<span class=\"n\">" + (m + 1) + ".</span>";
    const arrows = ds.map((d, i) => (ps[i].opening ? "<span class=\"op\">" + ARROWS[d] + "</span>" : ARROWS[d])).join("");
    const tag = op ? "<span class=\"tag\" aria-hidden=\"true\">" + esc(s.opening) + "</span>" : "";
    if (!rp) return "<li class=\"" + cls + "\">" + n + "<span class=\"arrows\" aria-label=\"" + esc(said) + "\">" + arrows + "</span>" + tag + pill(m) + "</li>";
    return "<li class=\"" + cls + "\"" + (m === cur ? " aria-current=\"step\"" : "") + "><button type=\"button\" class=\"move-jump\" data-move=\"" + m +
      "\" aria-label=\"" + esc(s.jumpTo(m + 1) + ": " + said) + "\">" + n + "<span class=\"arrows\">" + arrows + "</span>" + tag + "</button>" + pill(m) + "</li>";
  }).join("");
  // preventScroll: focusing must never scroll the window (the board would leave the screen).
  if (rp && refocus !== null) { const b = ol.querySelector(".move-jump[data-move=\"" + refocus + "\"]"); if (b) b.focus({ preventScroll: true }); }
  if (rp && rpScroll) {
    rpScroll = false;
    const c = ol.querySelector("[aria-current]");
    if (c) scrollListTo(c);
  }
}

/* Brings the current move into view inside the move list only. scrollIntoView would also
 * scroll the window and push the board up; beside the board the list scrolls on its own
 * (app.css › .margin), and on a phone (the list under the board) nothing moves. */
function scrollListTo(c) {
  const box = $("margin");
  if (box.scrollHeight <= box.clientHeight) return;
  const r = c.getBoundingClientRect(), b = box.getBoundingClientRect(), gap = r.height;
  if (r.top < b.top) box.scrollTop -= b.top - r.top + gap;
  else if (r.bottom > b.bottom) box.scrollTop += r.bottom - b.bottom + gap;
}

function humanCanPass() { return screen === "game" && !busy && !game.result && game.turn === "human" && !game.awaitingConfirm; }

/* The board of a game against the bot: the live game, its result, or (#history,
 * E54) an own entry `g`, read-only (no target, no tap). */
function renderBoard(g = game) {
  const s = t(), L = g.size.length, flip = g.human !== "first";
  // A training game's better move (#385) shows the position before the move it stands in for.
  const propCut = TV.cut(), cut = !rp && propCut >= 0 && screen === "game";
  const passes = cut ? shown.passes.slice(0, propCut) : shown.passes, over = screen === "result" || screen === "own";
  const ball = cut ? (passes.length ? passes[passes.length - 1].to : shown.passes.length ? shown.passes[0].from : shownBall()) : shownBall();
  let goalMark = null;
  const end = g.ball || (g.passes.length ? g.passes[g.passes.length - 1].to : null);
  if (over && end && g.result && atFinal() && (g.result.kind === "goal" || g.result.kind === "own-goal")) {
    const top = end.y < 0;
    goalMark = (top !== flip) ? "top" : "bottom";
  }
  const bv = flip ? { x: g.size.width - ball.x, y: L - ball.y } : ball;
  Board.draw($("board"), {
    size: g.size, flip, passes, ball,
    lastMove: passes.length ? passes[passes.length - 1].move : -1,
    animateFrom: ui.still ? -1 : animateFrom, dots: ui.dots,
    padX: matchMedia("(max-width: 720px)").matches ? Board.num("board-pad-x-phone") : Board.num("board-pad-x"),
    targets: humanCanPass() && !cut ? g.legal : [], targetSeat: humanSeat(g),
    onTarget: humanPass, onMiss: screen === "game" ? (cut ? TV.leaveBetter : missTap) : null,
    labels: { top: s.goalTopYou, bottom: s.goalTopBot },
    dirName: (dx, dy, goal) => s.passTo(s.dirs[dx + "," + dy], goal),
    ariaLabel: s.boardLabel(sizeLabel(g.size), passes.length, bv.x, bv.y),
    goalMark, stuck: over && !!g.result && atFinal() && g.result.kind === "stuck"
  });
  animateFrom = -1;
}

/* The explanation line under the turn: only what the board and the turn line do not
 * already show (an empty board's hint, a waiting state). Empty: hidden, no space taken. */
function setExplain(id, html) {
  const el = $(id);
  if (el.innerHTML !== html) el.innerHTML = html;
  el.hidden = !html;
}
/* The last move in words, for screen readers only (the section is a polite live region). */
function setSaid(id, txt) {
  const el = $(id);
  if (el.textContent !== txt) el.textContent = txt;
}
const bouncesOf = (ps) => ps.filter((p) => p.bounce).length;

function lastMoveSaid(m) {
  const s = t(), ps = m < 0 ? null : movesOf(shown.passes)[m];
  if (!ps || !ps.length) return "";
  const n = ps.length, b = bouncesOf(ps);
  return ps[0].seat === humanSeat(game) ? s.youPlayed(n, b) : s.lastMove(s.botName, n, b);
}

function renderGame() {
  const s = t(), g = game, me = humanSeat(g), botSeat = 1 - me;
  const passes = shown.passes, last = passes.length ? passes[passes.length - 1] : null;
  if (shown.turn === "bot") {
    $("turn").innerHTML = esc(s.turnBot) + penWord(botSeat) + "<span class=\"thinking\" aria-hidden=\"true\"><i></i><i></i><i></i></span>";
    const botDrawing = last && last.seat === botSeat;
    setExplain("explain", !passes.length ? esc(s.botStart) : "");
    setSaid("said", botDrawing ? lastMoveSaid(last.move - 1) : "");
  } else {
    const again = !!(last && last.seat === me && last.bounce);
    $("turn").innerHTML = esc(again ? s.turnAgain : s.turnYou) + penWord(me);
    setExplain("explain", !passes.length ? esc(s.startHint) + badge("R01") : "");
    setSaid("said", again ? s.bounceHint : last ? lastMoveSaid(last.move) : "");
  }
  const w = $("warn");
  if (warnKey) {
    $("warn-msg").innerHTML = esc(s.warn[warnKey] || s.trainer[warnKey] || s.warn.server) + (WARN_RULE[warnKey] ? badge(WARN_RULE[warnKey]) : "");
    w.hidden = false;
  } else w.hidden = true;
  $("legend").innerHTML = legendHtml(g);
  drawSamples($("legend"));
  $("btn-resign").disabled = busy || !!g.result;
  // "Cofnij": a training game only, disabled while a pass request is out (or the bot's passes are drawn).
  $("btn-takeback").hidden = !g.training || !!Tour.contextOf(g.id);
  $("btn-takeback").disabled = busy;
  $("btn-takeback").textContent = s.trainer.takeback;
}

function resultKind(r) {
  if (r.kind === "resign") return "resign";
  const mine = r.by === "human";
  if (r.kind === "goal") return mine ? "goal" : "bot-goal";
  if (r.kind === "own-goal") return mine ? "own-goal" : "bot-own-goal";
  return mine ? "stuck" : "bot-stuck";
}

function renderResult() {
  const s = t(), g = game, r = g.result, k = resultKind(r), txt = s.result[k];
  $("result-card").dataset.kind = k;
  replayNote("result");
  $("result-h").textContent = txt[0];
  $("result-verdict").textContent = txt[1];
  $("result-why").innerHTML = esc(txt[2]) + (r.rule ? badge(r.rule) : "") + (r.kind === "goal" || r.kind === "own-goal" ? badge("R06") : "");
  const moves = g.passes.length ? g.passes[g.passes.length - 1].move + 1 : 0;
  const facts = [[s.facts.board, sizeLabel(g.size)], [s.facts.level, botTitle(g.level)], [s.facts.moves, moves], [s.facts.passes, g.passes.length]];
  if (r.kind === "stuck") facts.unshift([s.facts.stuck, s.stuckWho[r.by]]);
  $("result-facts").innerHTML = facts.map((f) => "<dt>" + esc(f[0]) + "</dt><dd>" + esc(f[1]) + "</dd>").join("") +
    "<dt>" + esc(s.facts.pen) + "</dt><dd>" + penWord(humanSeat(g)) + "</dd>";
  $("legend-r").innerHTML = legendHtml(g);
  drawSamples($("legend-r"));
  // A game of a series (C3): the series score, then the next game or the series winner.
  const se = seriesOf(g), inSeries = !!g.series, line = $("result-series");
  line.hidden = !se;
  if (se) {
    const sc = se.score, w = se.winner;
    line.innerHTML = "<strong>" + esc(w === "human" ? s.seriesWonYou(sc.human, sc.bot) : w === "bot" ? s.seriesWonBot(sc.bot, sc.human)
      : s.seriesScore(s.seriesYou, sc.human, sc.bot, s.seriesBot)) + "</strong>";
    line.dataset.decided = String(!!w);
  }
  const goesOn = !!se && !se.winner;
  // A tournament game (E65): no "again", no "change", no new game; the way back to the tournament instead.
  const inTour = !!Tour.contextOf(g.id);
  $("btn-again").hidden = inSeries || inTour;
  $("btn-change").hidden = inSeries || inTour;
  $("btn-tour-back").hidden = !inTour;
  $("btn-next-game").hidden = !goesOn || inTour;
  $("btn-next-game").disabled = busy;
  $("btn-new-game").hidden = !inSeries || inTour;
  $("btn-new-game").className = goesOn ? "btn-doodle" : "btn-sticky";
  const rw = $("result-warn");
  if (resultWarn) { $("result-warn-msg").textContent = s.warn[resultWarn] || s.trainer[resultWarn] || s.warn.server; rw.hidden = false; } else rw.hidden = true;
  $("btn-takeback-r").hidden = !g.training || inTour;
  $("btn-takeback-r").disabled = busy;
  $("btn-takeback-r").textContent = s.trainer.takeback;
}

function show(name) {
  const prev = screen;
  if (name !== screen) closeMenu(false);
  // Leaving a screen, or starting another game, turns the analysis off (#414): the next result opens without it.
  if (name !== screen) { trainerOn = false; dropSaveDialog(); }
  screen = name;
  // #415: a reload while logging in to keep this game (the phone switched to the authenticator app)
  // finds the analysis on again, with the offer.
  if (name !== prev && (name === "result" || name === "pvp-result")) { const sub = saveSubject(); if (sub && pendingSave() === sub.key) trainerOn = true; }
  if (name !== "start") stopDemo();
  const form = FORM_SCREENS.includes(name);
  $("app").classList.toggle("is-start", form);
  $("app").dataset.screen = name;
  $("start").hidden = name !== "start";
  $("new-bot").hidden = name !== "new-bot" && name !== "new-training";
  $("new-person").hidden = name !== "new-person";
  $("account").hidden = name !== "account";
  $("history").hidden = name !== "history";
  $("tour-new").hidden = name !== "tour-new";
  $("tour").hidden = name !== "tour";
  $("own").hidden = name !== "own";
  $("pvp-wait").hidden = name !== "pvp-wait";
  $("pvp-join").hidden = name !== "pvp-join";
  $("pvp-game").hidden = name !== "pvp-game";
  $("pvp-tools").hidden = name !== "pvp-game";
  $("pvp-result").hidden = name !== "pvp-result";
  $("margin").hidden = form;
  $("board-col").hidden = form;
  $("game").hidden = name !== "game";
  $("game-tools").hidden = name !== "game";
  $("result").hidden = name !== "result";
  $("match").hidden = name !== "match";
  $("match-tools").hidden = name !== "match";
  renderAll();
}

function renderAll() {
  document.body.dataset.busy = String(busy);
  renderTexts();
  syncReplay();
  syncTrainer();
  syncProposal();
  renderReplay();
  renderAnalysisButton();
  renderSaveOffer();
  if (screen === "start") return renderFront();
  if (screen === "new-bot" || screen === "new-training") return renderNewBot();
  if (screen === "new-person") return renderNewPerson();
  if (screen === "account") return renderAccount();
  if (screen === "pvp-wait") return renderPvpWait();
  if (screen === "pvp-join") return renderPvpJoin();
  if (screen === "history") return renderHistory();
  if (screen === "tour-new") return Tour.renderNew();
  if (screen === "tour") return Tour.renderTour();
  renderMoves();
  if (screen === "match") { renderMatchBoard(); renderMatch(); }
  else if (isPvpBoard()) { renderPvpBoard(); if (screen === "pvp-game") renderPvpGame(); else renderPvpResult(); }
  else if (screen === "own") { if (ownPv()) renderPvpBoard(ownPv()); else renderBoard(ownItem()); renderOwn(); }
  else {
    renderBoard();
    if (screen === "game") renderGame(); else renderResult();
  }
  renderTrainer();
  renderHeld();
  renderClock();
  document.body.dataset.busy = String(busy);
}

/* ---------- Match screen (creator mode, U4) ---------- */
/* Is the whole match drawn? The result shows only once its last pass is. */
const matchDrawn = () => !!match && shown.passes.length === match.passes.length;

function renderMatchBoard() {
  const s = t(), m = match, passes = shown.passes, ball = shownBall();
  const over = !!m.result && (rp ? atFinal() : matchDrawn());
  let goalMark = null;
  if (over && (m.result.kind === "goal" || m.result.kind === "own-goal")) goalMark = m.ball.y < 0 ? "top" : "bottom";
  Board.draw($("board"), {
    size: m.size, flip: false, passes, ball,
    lastMove: passes.length ? passes[passes.length - 1].move : -1,
    animateFrom: ui.still ? -1 : animateFrom, dots: ui.dots,
    padX: matchMedia("(max-width: 720px)").matches ? Board.num("board-pad-x-phone") : Board.num("board-pad-x"),
    targets: [], targetSeat: 0, onTarget: () => {}, onMiss: null,
    labels: { top: s.goalFor(m.first), bottom: s.goalFor(m.second) },
    labelSeats: { top: 0, bottom: 1 },
    dirName: (dx, dy, goal) => s.passTo(s.dirs[dx + "," + dy], goal),
    ariaLabel: s.boardLabel(sizeLabel(m.size), passes.length, ball.x, ball.y),
    goalMark, stuck: over && m.result.kind === "stuck"
  });
  animateFrom = -1;
}

function renderMatch() {
  const s = t(), m = match, passes = shown.passes, last = passes.length ? passes[passes.length - 1] : null;
  const over = !!m.result && (!!rp || matchDrawn());
  $("match-legend").innerHTML = [0, 1].map((seat) =>
    "<li><svg class=\"pen-sample\" data-pen=\"" + seat + "\" aria-hidden=\"true\"></svg><span><strong class=\"bot-id\">" + esc(matchIdOf(m, seat)) + "</strong> — " +
    esc(s.seatName[seat]) + ", " + esc(s.penName[seat]) + ", " + esc(s.penLine[seat]) + "</span></li>").join("") +
    (m.opening ? "<li><svg class=\"pen-sample\" data-pen=\"0\" data-dashed=\"1\" aria-hidden=\"true\"></svg><span>" + esc(s.openingLegend) + "</span></li>" : "");
  drawSamples($("match-legend"));
  if (over) {
    $("match-turn").hidden = true; $("match-explain").hidden = true;
  } else {
    $("match-turn").hidden = false; $("match-explain").hidden = false;
    const seat = shown.turn === "second" ? 1 : 0, id = matchIdOf(m, seat);
    $("match-turn").innerHTML = esc(s.matchTurn) + "<span class=\"bot-id\">" + esc(id) + "</span> " + penWord(seat) +
      (thinking ? "<span class=\"thinking\" aria-hidden=\"true\"><i></i><i></i><i></i></span>" : "");
    // Only the start and the random opening are explained; a move is in words for screen readers.
    setExplain("match-explain", !last ? esc(s.matchStart) + badge("R01")
      : last.opening && !thinking ? esc(s.openingDone(passes.filter((p) => p.opening).length)) + badge("R16") : "");
    const ps = last && !last.opening ? movesOf(passes)[last.move] || [] : [];
    setSaid("match-said", thinking ? s.matchThinking(id) : ps.length ? s.lastMove(matchIdOf(m, last.seat), ps.length, bouncesOf(ps)) : "");
  }
  const w = $("match-warn");
  if (matchWarn) { $("match-warn-msg").textContent = s.warn[matchWarn] || s.warn.server; w.hidden = false; } else w.hidden = true;
  const card = $("match-result");
  card.hidden = !over;
  if (over) {
    const r = m.result, by = matchIdOf(m, matchSeat(r.by)), win = matchIdOf(m, matchSeat(r.winner));
    const txt = s.matchResult(r.kind, by, win);
    card.dataset.kind = r.kind;
    $("match-result-h").textContent = txt[0];
    $("match-result-verdict").textContent = txt[1];
    $("match-result-why").innerHTML = esc(txt[2]) + (r.rule ? badge(r.rule) : "") + (r.kind !== "stuck" ? badge("R06") : "");
    const moves = m.passes.length ? m.passes[m.passes.length - 1].move + 1 : 0;
    const facts = [[s.facts.first, m.first], [s.facts.second, m.second], [s.facts.board, sizeLabel(m.size)], [s.facts.moves, moves], [s.facts.passes, m.passes.length], [s.facts.seed, m.seed]];
    if (m.opening) facts.push([s.facts.opening, s.openingFact(m.opening)]);
    const msx = mseriesOf(m);
    if (msx) facts.push([s.facts.seriesSeed, msx.seed]);
    $("match-result-facts").innerHTML = facts.map((f) => "<dt>" + esc(f[0]) + "</dt><dd>" + esc(f[1]) + "</dd>").join("");
    replayNote("match-result");
  }
  // A match of a bot series (C4): the series score, then "Następny mecz" or the series winner.
  const ms = mseriesOf(m), line = $("match-result-series");
  line.hidden = !over || !ms;
  if (over && ms) {
    const w = ms.winner, sc = ms.score;
    line.innerHTML = "<strong>" + esc(w === 0 || w === 1 ? s.seriesWonBy(ms.bots[w], sc[w], sc[1 - w]) : s.seriesScore(ms.bots[0], sc[0], sc[1], ms.bots[1])) + "</strong>";
    line.dataset.decided = String(w === 0 || w === 1);
  }
  const inSeries = !!m.series, decided = !!ms && (ms.winner === 0 || ms.winner === 1);
  $("btn-new-match").hidden = inSeries;
  $("btn-next-match").hidden = !(over && ms && !decided);
  $("btn-next-match").disabled = busy;
  $("btn-new-series").hidden = !(inSeries && (decided || (over && !ms)));
  $("btn-new-series").disabled = busy;
  // In replay the live controls (step, play/pause, speed) give way to the replay bar.
  $("match").querySelector(".match-controls").hidden = !!rp;
  $("match").querySelector(".speeds").hidden = !!rp;
  $("btn-step").disabled = busy || playing || !!m.result;
  $("btn-play").disabled = !!m.result;
  $("btn-play").textContent = playing ? s.pause : s.play;
  $("btn-play").setAttribute("aria-pressed", String(playing));
  $("btn-new-match").disabled = busy;
}

/* One `next`: the side to move plays one complete move, drawn pass by pass.
 * While the request is out longer than THINKING_AFTER_MS the thinking
 * indicator shows. Resolves true when a move was drawn. */
async function matchStep() {
  if (!match || busy || match.result) return false;
  const my = epoch, from = match.passes.length;
  busy = true; matchWarn = null; renderAll();
  const timer = setTimeout(() => { if (busy && my === epoch && screen === "match") { thinking = true; renderAll(); } }, THINKING_AFTER_MS);
  try {
    const m = await api.nextMove(match.id);
    clearTimeout(timer); thinking = false;
    if (my !== epoch) return false;
    match = m;
    const all = matchView(m);
    for (let i = from; i < all.length; i++) {
      shown = { passes: all.slice(0, i + 1), turn: shown.turn };
      animateFrom = i;
      renderAll();
      await sleep(motion("motion-pen-stagger") + 60);
      if (my !== epoch) return false;
    }
    // The match is over: fetch its series for the score (C4). A forgotten series → start (C5).
    if (m.result && m.series) {
      try { await loadMatchSeries(m); } catch (e) {
        if (my !== epoch) return false;
        if (e instanceof api.ApiError && e.status === 404) { busy = false; lostSeries(); return false; }
      }
      if (my !== epoch) return false;
    }
    shown = { passes: all, turn: m.turn };
    busy = false;
    renderAll();
    return true;
  } catch (e) {
    clearTimeout(timer); thinking = false;
    if (my !== epoch) return false;
    busy = false; playing = false; matchWarn = failure(e);
    renderAll();
    if (e instanceof api.ApiError && e.code === "game-over") reloadMatch();
    return false;
  }
}

/* Play/pause: `next` after `next`, with the chosen pause between moves. A
 * pause takes effect after the move in progress. */
async function togglePlay() {
  if (!match || match.result) return;
  if (playing) { playing = false; renderAll(); return; }
  playing = true; renderAll();
  const my = epoch;
  while (playing && my === epoch && !match.result) {
    if (!(await matchStep())) break;
    if (!playing || match.result) break;
    await sleep(SPEEDS[speed]);
  }
  if (my === epoch) { playing = false; renderAll(); }
}

function enterMatch(m) {
  match = m; matchWarn = null; playing = false; thinking = false; busy = false;
  stopReplay(); rp = null;
  shown = { passes: matchView(m), turn: m.turn };
  show("match");
}

/* A new match, or with `bestOf` 3 or 5 a new bot series (C4: NewMatchSeries,
 * whose `seed` is the series seed). From the match screen: the same bots and
 * pitch, another seed. */
async function startMatch(first, second, size, bestOf, seed) {
  if (!config || busy) return;
  closeReplay();
  busy = true; startWarn = null; matchWarn = null; playing = false; renderAll();
  try {
    let m;
    if (bestOf > 1) {
      const ms = await api.newMatchSeries({ bestOf, size, bots: [first, second], seed });
      mseries = ms; m = ms.match;
    } else {
      m = await api.newMatch({ first, second, size, seed });
      mseries = null;
    }
    busy = false; ++epoch;
    history.pushState(null, "", "#match/" + m.id);
    enterMatch(m);
  } catch (e) {
    busy = false;
    if (screen === "match") { matchWarn = failure(e); renderAll(); }
    else { startWarn = failure(e); if (screen !== "new-bot") { history.pushState(null, "", "#new/bot"); show("new-bot"); } else renderAll(); }
  }
}

/* The seed field of the match form: empty → none (the server picks one). */
function formSeed() {
  const v = setup.mSeed.trim();
  if (!v) return { ok: true, seed: undefined };
  const n = Number(v);
  return /^\d+$/.test(v) && Number.isSafeInteger(n) ? { ok: true, seed: n } : { ok: false };
}

/* "Następny mecz": the next match of the bot series. Play/pause never gets
 * here by itself: it stops at the end of each game (A6). */
async function nextMatch() {
  const ms = mseriesOf(match);
  if (!ms || busy) return;
  closeReplay();
  busy = true; matchWarn = null; playing = false; renderAll();
  try {
    const n = await api.nextMatchSeries(ms.id);
    mseries = n; busy = false; ++epoch;
    history.pushState(null, "", "#match/" + n.match.id);
    enterMatch(n.match);
  } catch (e) {
    busy = false;
    if (e instanceof api.ApiError && e.status === 404) return lostSeries();
    matchWarn = failure(e);
    try { mseries = await api.getMatchSeries(ms.id); } catch { /* keep the warning */ }
    renderAll();
  }
}

/* The MatchSeries of match `m`, fetched unless the one held already knows how
 * this match ended. Throws the ApiError of a failed request. */
async function loadMatchSeries(m) {
  if (!m.series) { mseries = null; return; }
  const held = mseriesOf(m), entry = held && held.games.find((e) => e.id === m.id);
  if (entry && (!m.result || entry.winner !== null)) return;
  mseries = await api.getMatchSeries(m.series.id);
}

async function reloadMatch() {
  if (!match) return;
  try { const m = await api.getMatch(match.id); match = m; shown = { passes: matchView(m), turn: m.turn }; renderAll(); } catch { /* keep the warning */ }
}

/* ---------- Move replay (E28, D14–D16) ---------- */
/* What replay can open on, or null: the result screen of a game with a result
 * (a resigned one included), and in creator mode a match with a result whose
 * last pass is drawn (no request out). Never during an unfinished game (N04). */
function replaySource() {
  if (screen === "result" && game && game.result && !busy) return { key: "g" + game.id + ":" + game.passes.length, all: () => viewPasses(game, game.passes) };
  if (screen === "match" && match && match.result && !busy) return { key: "m" + match.id + ":" + match.passes.length, all: () => matchView(match) };
  if (screen === "pvp-result" && pvp && pvp.result && !busy) return { key: "p" + pvp.id + ":" + pvp.passes.length, all: () => pvpView(pvp) };
  // An own entry (E54, R9), finished or not (A6): read-only, so it is always in replay.
  const it = screen === "own" ? ownItem() : null;
  if (it) return { key: "h" + it.kind + "/" + it.id + ":" + it.passes.length, all: () => (it.kind === "pvp" ? pvpView(it) : viewPasses(it, it.passes)) };
  return null;
}

/* Opens replay at the final position when its source appears, closes it when
 * it goes, and points `shown` at the replayed prefix. */
function syncReplay() {
  const src = replaySource();
  // Gone: whoever left replay has already set `shown` (a new game, a route).
  if (!src) { stopReplay(); rp = null; return; }
  if (!rp || rp.key !== src.key) rp = Replay.create(src.key, src.all(), replayUnit);
  shown = { passes: Replay.shownPasses(rp), turn: shown ? shown.turn : null };
}

/* Leaves replay before "new game" or "new match": the board shows every pass
 * again while the request is out. */
function closeReplay() {
  if (!rp) return;
  stopReplay();
  if (shown) shown = { passes: rp.all, turn: shown.turn };
  rp = null;
  TV.resetCut();
}

function stopReplay() { if (rp && rp.playing) { rp.playing = false; rp.gen++; } }

function renderReplay() {
  const bar = $("replay");
  bar.hidden = !rp;
  if (!rp) return;
  const s = t(), pos = Replay.position(rp), n = rp.all.length;
  $("replay-pos").textContent = s.replayPos(pos.move, pos.moves, pos.pass, pos.passes);
  const set = (id, off, label) => { const b = $(id); b.disabled = off; b.setAttribute("aria-label", label); b.title = label; };
  set("rp-first", rp.cursor === 0, s.replayBtn.first);
  set("rp-prev", rp.cursor === 0, s.replayBtn.prev);
  set("rp-play", n === 0, rp.playing ? s.replayBtn.pause : s.replayBtn.play);
  $("rp-play").setAttribute("aria-pressed", String(rp.playing));
  set("rp-next", rp.cursor === n, s.replayBtn.next);
  set("rp-last", rp.cursor === n, s.replayBtn.last);
  document.querySelectorAll("[data-unit]").forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.unit === rp.unit)));
  // The trainer switch (E60-S02): the replay of an own game only, with the engine served and WebAssembly.
  // A result screen has its own "Analiza gry" button among its actions instead (#414).
  $("rp-trainer-row").hidden = !(screen === "own" && engineOk());
  $("rp-trainer").textContent = s.trainer.switch;
  $("rp-trainer").setAttribute("aria-pressed", String(trainerOn));
}

/* "Analiza gry" on a result screen (#414): the game just ended, with the engine served and
 * WebAssembly, a game with passes, and for a person-vs-person game only its two players. */
function analysisOffered() {
  if (!engineOk() || !rp || !rp.all.length) return false;
  if (screen === "result") return !!(game && game.result);
  if (screen === "pvp-result") return !!(pvp && pvp.result && myPvpSeat(pvp));
  return false;
}
function renderAnalysisButton() {
  const s = t(), on = analysisOffered();
  for (const [id, scr] of [["btn-analysis", "result"], ["btn-analysis-p", "pvp-result"]]) {
    const b = $(id);
    b.hidden = !(on && screen === scr);
    b.textContent = s.trainer.switch;
    b.setAttribute("aria-pressed", String(trainerOn && !b.hidden));
  }
}

/* The result card away from the final position: the outcome hides and the card
 * says which position is shown (D16). `id` is the card's id prefix. */
function replayNote(id) {
  const fin = atFinal(), note = $(id + "-replay");
  ["-h", "-verdict", "-why"].forEach((x) => { $(id + x).hidden = !fin; });
  note.hidden = fin;
  if (!fin) {
    const s = t(), p = Replay.position(rp);
    note.innerHTML = "<strong>" + esc(s.replayAt(p.move, p.pass, p.passes)) + "</strong> " + esc(s.replayHint);
  }
}

/* Shows the position at `cursor`. A single forward step draws with the pen
 * animation; a jump (or a step back) redraws at once. */
function replayGo(cursor, animate) {
  if (!rp) return;
  cursor = Math.max(0, Math.min(rp.all.length, cursor));
  if (cursor !== rp.cursor) {
    TV.dropProposal(); // stepping to another move removes the trainer's proposal (E62)
    animateFrom = animate && cursor > rp.cursor ? rp.cursor : -1;
    // The verdict badge waits for the pen to draw the stepped passes (board.js › draw-in).
    const drawn = animateFrom >= 0 ? 60 + (cursor - animateFrom - 1) * motion("motion-pen-stagger") + motion("motion-pen") : 0;
    TV.afterStep(cursor, drawn);
    rp.cursor = cursor;
    rpScroll = true;
  }
  renderAll();
}

/* A replay control: first, prev, next, last or play. `other` steps by the
 * other unit (Shift with ← →, D16). Any control stops auto-play first. */
function replayAction(what, other) {
  if (!rp) return;
  if (what === "play") return replayToggle();
  stopReplay();
  const unit = other ? (rp.unit === "move" ? "pass" : "move") : rp.unit;
  if (what === "first") replayGo(0, false);
  else if (what === "last") replayGo(rp.all.length, false);
  else if (what === "prev") replayGo(Replay.step(rp, -1, unit), false);
  else if (what === "next") replayGo(Replay.step(rp, 1, unit), true);
}

/* ⏯: plays forward by the chosen unit at the chosen speed (SPEEDS, the match
 * screen's choice) and stops at the end. At the final position it starts from
 * the empty board. Pressing it again stops. */
async function replayToggle() {
  if (!rp || !rp.all.length) return;
  if (rp.playing) { stopReplay(); renderAll(); return; }
  const me = rp, my = ++me.gen;
  if (Replay.atEnd(me)) { me.cursor = 0; rpScroll = true; }
  me.playing = true;
  renderAll();
  const live = () => rp === me && me.playing && me.gen === my;
  while (live() && !Replay.atEnd(me)) {
    await sleep(SPEEDS[speed]);
    if (!live()) return;
    const from = me.cursor;
    replayGo(Replay.step(me, 1, me.unit), true);
    await sleep(Math.max(0, me.cursor - from - 1) * motion("motion-pen-stagger") + motion("motion-pen"));
  }
  if (rp === me && me.gen === my) { me.playing = false; renderAll(); }
}

/* ---------- Training mode (E60-S02, E61-S02/S03; spec 2026-12-26-training-mode › UI/UX) ---------- */
/* The trainer's screen parts live in web/trainer-view.js (shared with the admin view's review,
 * #407): a training game, or the "Trener" switch in the replay of an own game. This page says
 * which trainer it wants (trainerWant) and where its board stands. */
const engineOk = () => TrainerView.engineOk(config);
let trainerOn = false;               // the "Analiza gry" switch of an own game's replay

/* "Analiza gry" (#413): turning it on rewinds the game to the empty board at once, as ⏮
 * does, and stops auto-play; turning it off keeps the position. The same on a result
 * screen (#414), from the passes the browser holds. */
function toggleAnalysis() {
  trainerOn = !trainerOn;
  if (trainerOn && rp) { stopReplay(); if (rp.cursor !== 0) { replayGo(0, false); return; } }
  renderAll();
}

/* ---------- Keeping a game just analysed (#415) ---------- */
/* During the analysis on a result screen a guest is told the game is not saved, and may log in or
 * create an account in a dialog (the account screen's own forms, moved in while it is open), after
 * which the game is saved to that account at once (POST /account/games). A logged-in player sees
 * nothing; a training game is never saved; with accounts off only the notice shows. While the
 * dialog is open the game's key waits in sessionStorage, so a reload brings the analysis back. */
const SAVE_KEY = "paper-soccer.save-pending";
const save = { key: null, state: null, warn: null, saved: null, open: false, home: null };
function pendingSave() { try { return sessionStorage.getItem(SAVE_KEY); } catch { return null; } }
function keepPending(k) { try { if (k) sessionStorage.setItem(SAVE_KEY, k); else sessionStorage.removeItem(SAVE_KEY); } catch { /* private mode */ } }
/* The game on the result screen that could be kept: {kind, id, training, key}, or null. */
function saveSubject() {
  if (screen === "result" && game && game.result) return { kind: "game", id: game.id, training: !!game.training, key: "game/" + game.id };
  if (screen === "pvp-result" && pvp && pvp.result && myPvpSeat(pvp)) return { kind: "pvp", id: pvp.id, training: false, key: "pvp/" + pvp.id };
  return null;
}
function saveFailure(e) {
  if (!(e instanceof api.ApiError) || e.status === 0) return "network";
  if (e.status === 404) return "gone";
  if (e.status === 403) return "notYours";
  if (e.code === "seat-taken") return "taken";
  if (e.code === "training-not-saved") return "training";
  if (e.code === "game-not-over") return "notOver";
  return "server";
}
function renderSaveOffer() {
  const s = t().save;
  for (const [id, scr] of [["result-save", "result"], ["pvp-result-save", "pvp-result"]]) {
    const el = $(id), sub = screen === scr && trainerOn && analysisOffered() ? saveSubject() : null;
    if (sub && save.key !== sub.key) Object.assign(save, { key: sub.key, state: null, warn: null, saved: null });
    let html = "";
    if (!sub) html = "";
    else if (save.state === "saved" && save.saved) {
      html = "<p id=\"save-done\" tabindex=\"-1\"><strong>" + esc(s.saved) + "</strong></p><p><a class=\"account-link\" id=\"save-link\" href=\"#history/" +
        encodeURIComponent(save.saved.kind) + "/" + encodeURIComponent(save.saved.id) + "\">" + esc(s.open) + "</a></p>";
    } else if (save.state === "saving") html = "<p>" + esc(s.saving) + "</p>";
    else if (save.state === "failed") {
      const retry = save.warn === "network" || save.warn === "server";
      html = "<p id=\"save-failed\" tabindex=\"-1\">" + esc(s.failed[save.warn] || s.failed.server) + "</p>" +
        (retry ? "<div class=\"actions\"><button type=\"button\" class=\"btn-doodle\" id=\"btn-save-retry\">" + esc(s.retry) + "</button></div>" : "");
    } else if (sub.training) html = "<p>" + esc(s.training) + "</p>";
    else if (!accountsOn()) html = "<p>" + esc(s.notSaved) + "</p>";
    else if (me || !meKnown) html = "";
    else {
      html = "<p><strong>" + esc(s.notSaved) + "</strong> " + esc(s.keep) + "</p><div class=\"actions\">" +
        "<button type=\"button\" class=\"btn-sticky\" id=\"btn-save-login\">" + esc(s.login) + "</button>" +
        "<button type=\"button\" class=\"btn-doodle\" id=\"btn-save-create\">" + esc(s.create) + "</button></div>";
    }
    el.hidden = !html;
    if (el.dataset.html !== html) { el.dataset.html = html; el.innerHTML = html; }
  }
  if (save.open) renderAccount();
}
function openSaveDialog(which) {
  const sub = saveSubject();
  if (!sub || sub.training || me || !accountsOn() || save.open) return;
  const forms = $("account-forms");
  save.home = { parent: forms.parentNode, next: forms.nextSibling };
  $("save-dialog-forms").appendChild(forms);
  resetAccountForms(); acc.reset = false; acc.deleted = false;
  save.open = true;
  keepPending(sub.key);
  renderAll();
  const d = $("save-dialog");
  if (!d.open) d.showModal();
  $(which === "create" ? "create-username" : "login-username").focus();
}
/* Puts the account forms back where they live, without drawing (a screen change). */
function dropSaveDialog() {
  if (!save.open) return;
  save.open = false;
  const d = $("save-dialog");
  if (d.open) d.close();
  const forms = $("account-forms");
  if (save.home && save.home.parent) save.home.parent.insertBefore(forms, save.home.next);
  save.home = null;
  resetAccountForms();
}
/* "Anuluj" or Esc: back to the analysis, at the same position. */
function cancelSaveDialog() {
  if (!save.open || acc.busy) return;
  dropSaveDialog();
  keepPending(null);
  renderAll();
  const b = $("btn-save-login");
  if (b) b.focus();
}
async function doSave() {
  const sub = saveSubject();
  if (!sub || !me || sub.training || save.state === "saving") return;
  Object.assign(save, { key: sub.key, state: "saving", warn: null, saved: null });
  renderAll();
  try {
    const r = await api.saveGame(sub.kind, sub.id);
    Object.assign(save, { state: "saved", saved: r && r.saved ? r.saved : { kind: sub.kind, id: sub.id } });
    keepPending(null);
    hist.loaded = false; // "Moje gry" reads the list again
  } catch (e) {
    // the login ended meanwhile: the offer comes back
    if (e instanceof api.ApiError && e.status === 401) { me = null; forgetOwn(); Object.assign(save, { state: null, warn: null }); }
    else Object.assign(save, { state: "failed", warn: saveFailure(e) });
  }
  renderAll();
  const f = $("save-done") || $("save-failed");
  if (f && f.offsetParent) f.focus();
}

/* The trainer the screen wants, or null. */
function trainerWant() {
  if (!engineOk()) return null;
  // The analysis of a game just ended, on its result screen (#414): a review of the passes held here.
  if (trainerOn && screen === "result" && game && game.result && rp) {
    return { key: "r:" + game.id, mode: "review", size: TrainerView.sizeName(game.size), passes: game.passes, over: TrainerView.boardOver(game.result), seat: humanSeat(game), isHuman: (p) => p.by === "human" };
  }
  if (trainerOn && screen === "pvp-result" && pvp && pvp.result && rp && myPvpSeat(pvp)) {
    const me = myPvpSeat(pvp);
    return { key: "rp:" + pvp.id, mode: "review", size: TrainerView.sizeName(pvp.size), passes: pvp.passes, over: TrainerView.boardOver(pvp.result), seat: pvpSeatIdx(me), isHuman: (p) => p.by === me };
  }
  if ((screen === "game" || screen === "result") && game && game.training) {
    return { key: "g:" + game.id, mode: "game", size: TrainerView.sizeName(game.size), passes: game.passes, over: TrainerView.boardOver(game.result), seat: humanSeat(game), isHuman: (p) => p.by === "human" };
  }
  const it = screen === "own" && trainerOn ? ownItem() : null;
  if (!it) return null;
  const pv = it.kind === "pvp", you = pv ? youSeat(it) : null;
  return {
    key: "h:" + own.kind + "/" + own.id + "/" + own.index, mode: "review", size: TrainerView.sizeName(pv ? it.pv.size : it.size), passes: it.passes,
    over: TrainerView.boardOver(it.result || (it.pv && it.pv.result)),
    seat: pv ? pvpSeatIdx(you) : humanSeat(it), isHuman: pv ? (p) => p.by === you : (p) => p.by === "human"
  };
}
const syncTrainer = () => TV.sync(trainerWant());
const renderTrainer = () => TV.render();
const boardFlip = () => (screen === "own" ? (ownPv() ? pvpFlip(ownPv()) : ownItem().human !== "first") : isPvpBoard() ? pvpFlip(pvp) : game.human !== "first");
const TV = TrainerView.createTrainerView({
  t,
  active: () => ["game", "result", "own", "pvp-result"].includes(screen),
  // a review: an own game's replay, or the analysis on a result screen (#414)
  reviewing: () => screen === "own" || (trainerOn && (screen === "result" || screen === "pvp-result")),
  playing: () => screen === "game",
  rp: () => rp,
  shownCount: () => (shown ? shown.passes.length : 0),
  startBall: () => shownBall(),
  flip: boardFlip,
  canPass: () => humanCanPass() && !!shown,
  busy: () => busy,
  game: () => (shown ? game : null),
  render: () => renderAll(),
  renderMoves: () => renderMoves(),
  stopReplay: () => stopReplay()
});
/* A review's proposal (E62): the board shows the position before the selected move, so the
 * played move is hidden while the proposal stands in its place. A training game's better move
 * (#385) cuts the board at render time instead: `shown` is the live game there, never cut.
 * After syncReplay and syncTrainer. */
function syncProposal() {
  const c = TV.syncCut();
  if (c >= 0 && rp) shown.passes = shown.passes.slice(0, c);
}

/* "Cofnij" (E61-S03): takes back the human's unfinished move, or their last complete
 * move with the bot's reply; the trainer drops the removed grades (cancelling the
 * Worker), and a finished training game reopens on the game screen. */
async function takeback() {
  if (!game || !game.training || busy) return;
  busy = true; warnKey = null; resultWarn = null; TV.dropProposal(); TV.dropBetter(); renderAll();
  try {
    const g = await api.takeback(game.id);
    busy = false; ++epoch;
    game = g;
    closeReplay();
    shown = { passes: gameShown(g), turn: g.turn === "bot" ? "bot" : "human" };
    TV.takeback("g:" + g.id, g.passes, TrainerView.boardOver(g.result));
    if (screen !== "game") { history.replaceState(null, "", "#game/" + g.id); show("game"); } else renderAll();
  } catch (e) {
    busy = false;
    const k = e instanceof api.ApiError && e.code === "nothing-to-take-back" ? "nothingBack" : e instanceof api.ApiError && e.code === "busy" ? "busyBack" : failure(e);
    if (screen === "game") warnKey = k; else resultWarn = k;
    renderAll();
  }
}

/* ---------- Play ---------- */
function failure(e) {
  if (e instanceof api.ApiError) {
    if (e.status === 0) return "network";
    if (e.status === 404) return "lost";
    if (e.code === "illegal-pass") return WARN_RULE[e.reason] ? e.reason : "illegal";
    if (e.code === "not-your-turn") return "botTurn";
  }
  return "server";
}

/* Shows a Game the server sent. Passes from index `from` on are new: the
 * human's own pass (already drawn when `drawn`), then the bot's passes, one by
 * one after a short thinking pause. */
async function present(g, from, drawn, started) {
  const my = ++epoch;
  game = g;
  TV.dropBetter(); // the game moved on (#385)
  const all = viewPasses(g, g.passes), botStart = all.length - g.botMove.length;
  shown = { passes: all.slice(0, botStart).concat(heldView(g)), turn: g.botMove.length ? "bot" : "human" };
  clockAsked = null;
  animateFrom = drawn || from >= botStart ? -1 : from;
  busy = g.botMove.length > 0;
  if (screen !== "game") show("game"); else renderAll();
  if (g.botMove.length) {
    const think = motion("motion-bot-think") - (performance.now() - started);
    await sleep(Math.max(think, 0) + (from < botStart && !drawn ? motion("motion-pen") : 0));
    for (let i = botStart; i < all.length; i++) {
      if (my !== epoch) return;
      shown.passes = all.slice(0, i + 1);
      animateFrom = i;
      renderAll();
      await sleep(motion("motion-pen-stagger") + 120);
    }
    if (my !== epoch) return;
    busy = false;
  }
  shown.turn = g.turn === "bot" ? "bot" : "human";
  if (warnKey === "botTurn") warnKey = null; // it is the player's turn again
  if (g.result) {
    renderAll();
    await sleep(motion("motion-pen") + 250);
    if (my !== epoch) return;
    go("result/" + g.id);
  } else renderAll();
  focusHeldOrTarget(g);
}

/* After a held pass that ends the move, the keyboard goes to "Zatwierdź ruch" (Enter
 * confirms); otherwise to the first target, as before. */
function focusHeldOrTarget(src) {
  const a = document.activeElement, onBoard = a && a.closest && a.closest("#board, #held-bar");
  if (src && src.awaitingConfirm) { if (onBoard && !$("btn-confirm-move").hidden) $("btn-confirm-move").focus(); return; }
  focusFirstTarget();
}

/* A new game, or with "Rozgrywka" set to a series its first game (C1:
 * NewSeries, without `first`: the series draws who starts). From #new/training
 * (issue #383) it is one training game. */
async function startGame(single = false, training = !single && screen === "new-training") {
  if (!config || busy) return;
  closeReplay();
  busy = true; startWarn = null; resultWarn = null; renderAll();
  const started = performance.now();
  try {
    let g;
    if (!single) rememberSetup();
    training = !!training && engineOk();
    if (setup.bestOf > 1 && !single && !training) {
      const se = await api.newSeries({ bestOf: setup.bestOf, size: setup.size, level: setup.level });
      series = se; g = se.game;
    } else {
      g = await api.newGame(Object.assign({ size: setup.size, level: setup.level, first: setup.first }, training ? { training: true } : {}));
      series = null;
    }
    busy = false;
    warnKey = null;
    history.pushState(null, "", "#game/" + g.id);
    await present(g, 0, false, started);
  } catch (e) {
    busy = false; startWarn = failure(e);
    const back = training ? "new-training" : "new-bot";
    if (screen !== back) { history.pushState(null, "", "#" + back.replace("-", "/")); show(back); } else renderAll();
  }
}

/* "Następna gra" (C3): the next game of the series, the other side starting. */
async function nextGame() {
  const se = seriesOf(game);
  if (!se || busy) return;
  closeReplay();
  busy = true; resultWarn = null; renderAll();
  const started = performance.now();
  try {
    const n = await api.nextSeries(se.id);
    series = n; busy = false; warnKey = null;
    history.pushState(null, "", "#game/" + n.game.id);
    await present(n.game, 0, false, started);
  } catch (e) {
    busy = false;
    if (e instanceof api.ApiError && e.status === 404) return lostSeries();
    resultWarn = failure(e);
    try { series = await api.getSeries(se.id); } catch { /* keep the warning */ }
    renderAll();
  }
}

/* The Series of game `g`, fetched unless the one held already knows how this
 * game ended. Throws the ApiError of a failed request. */
async function loadSeries(g) {
  if (!g.series) { series = null; return; }
  const held = seriesOf(g), entry = held && held.games.find((e) => e.id === g.id);
  if (entry && (!g.result || entry.winner !== null)) return;
  series = await api.getSeries(g.series.id);
}

/* C5: the server forgot the series (a restart, or the store limit): back to the
 * start screen with the "lost" note, as for a lost game. */
function lostSeries() {
  ++epoch;
  startWarn = "lost"; series = null; mseries = null; game = null; match = null;
  busy = false; playing = false; thinking = false;
  stopReplay(); rp = null;
  history.replaceState(null, "", "#start");
  show("start");
}

async function humanPass(p) {
  if (!humanCanPass()) return;
  const ball = shownBall(), started = performance.now(), from = game.passes.length;
  const last = shown.passes[shown.passes.length - 1];
  warnKey = null; busy = true;
  TV.dropProposal(); // the player's first pass removes the trainer's proposal (E63)
  TV.dropBetter();
  // Draw the picked pass at once; the server confirms it (it is one of `legal`).
  shown.passes = shown.passes.concat([{ from: ball, to: p, seat: humanSeat(game), move: last ? (last.seat === humanSeat(game) && last.bounce ? last.move : last.move + 1) : 0, bounce: false }]);
  animateFrom = shown.passes.length - 1;
  renderAll();
  // A bounce is answered at once; a request still out after a moment means the
  // bot is thinking (up to the level's time limit), so say so while waiting.
  // The browser does not judge whether the pass bounced (no rules here).
  const my = epoch;
  const thinking = setTimeout(() => {
    if (busy && my === epoch && screen === "game") { shown.turn = "bot"; renderAll(); }
  }, THINKING_AFTER_MS);
  try {
    // Held (#440): the bot waits until the player confirms the move.
    const g = await api.pass(game.id, p, true);
    clearTimeout(thinking);
    busy = false; heldAt = Date.now();
    await present(g, from, true, started);
  } catch (e) {
    clearTimeout(thinking);
    busy = false;
    warnKey = heldFailure(e) || failure(e);
    shown = { passes: gameShown(game), turn: game.turn === "bot" ? "bot" : "human" };
    renderAll();
    if (e instanceof api.ApiError && (e.code === "game-over" || e.code === "not-your-turn")) reload();
  }
}

/* A tap that is not on a ring. The browser does not judge legality: during the
 * bot's turn it only says so; on the human's turn it asks the server, which
 * rejects the pass and names the reason (a rejected pass changes nothing). */
async function missTap(p) {
  if (screen !== "game" || !game || game.result) return;
  if (busy) {
    if (shown.turn === "bot") { warnKey = "botTurn"; renderGame(); }
    return;
  }
  const ball = shownBall();
  // A second tap on the ball confirms a finished held move (#440), never a fast double tap.
  if (p.x === ball.x && p.y === ball.y) { if (game.awaitingConfirm && Date.now() - heldAt > DOUBLE_TAP_MS) confirmHeld(); return; }
  if (game.awaitingConfirm) { warnKey = "heldWaiting"; renderGame(); return; }
  busy = true;
  const started = performance.now(), from = game.passes.length;
  try {
    const g = await api.pass(game.id, p, true);
    busy = false;
    heldAt = Date.now();
    await present(g, from, false, started); // the server accepted it after all
  } catch (e) {
    busy = false;
    warnKey = failure(e);
    renderAll();
  }
}

/* "Zatwierdź ruch" (#440): the held move enters the game and the bot answers. */
async function confirmHeld() {
  if (isPvpBoard()) return pvpConfirmNow();
  if (screen !== "game" || !game || busy || !game.awaitingConfirm) return;
  const started = performance.now(), from = game.passes.length, n = heldCount(game);
  busy = true; warnKey = null; renderAll();
  try {
    const g = await api.confirmMove(game.id, n);
    busy = false;
    await present(g, from, true, started);
  } catch (e) {
    busy = false; warnKey = heldFailure(e) || failure(e); renderAll(); reload();
  }
}
/* "Cofnij podanie" (#440): the newest held pass is taken back. */
async function unpassHeld() {
  if (isPvpBoard()) return pvpUnpassNow();
  if (screen !== "game" || !game || busy || !heldCount(game)) return;
  busy = true; warnKey = null; renderAll();
  try {
    const g = await api.unpass(game.id, heldCount(game));
    busy = false; ++epoch; game = g;
    shown = { passes: gameShown(g), turn: "human" };
    renderAll();
    const a = document.activeElement;
    if (a && a.closest && a.closest("#held-bar") && !heldCount(g)) focusFirstTarget(); else if (!a || a === document.body || a.hidden) focusFirstTarget();
  } catch (e) {
    busy = false; warnKey = heldFailure(e) || failure(e); renderAll(); reload();
  }
}

/* The bar under the board while held passes wait (#440): the player's own buttons, or
 * what the other player is doing. It sits under the board, so it never moves it. */
function renderHeld() {
  const s = t().held, bar = $("held-bar");
  const src = screen === "game" ? game : screen === "pvp-game" ? pvp : null;
  const pvpOn = src && src === pvp, on = !!src && (pvpOn ? src.state === "on" : !src.result);
  const mine = on && (pvpOn ? pvpMyTurn(src) : src.turn === "human");
  const n = on ? heldCount(src) : 0;
  const nick = pvpOn && src.turn ? pvpNick(src, src.turn) : "";
  let note = "";
  if (on && mine && n) {
    const r = src.pendingResult, byMe = r && (r.by === "human" || (pvpOn && r.by === myPvpSeat(src)));
    const end = !r ? "" : r.kind === "goal" ? (byMe ? s.goal : s.lose) : r.kind === "own-goal" ? (byMe ? s.ownGoal : s.win) : byMe ? s.stuckMe : s.stuckThem;
    note = src.awaitingConfirm ? (end || s.waiting) + " " + s.tapBall : s.canUndo;
  } else if (on && !mine && pvpOn) {
    note = src.awaitingConfirm ? (src.pendingResult ? s.oppGoal(nick) : s.oppConfirming(nick)) : heldNotice === "undo" ? s.oppUndid(nick) : n ? s.oppHeld(nick) : "";
  }
  bar.hidden = !note;
  const nt = $("held-note");
  if (nt.textContent !== note) nt.textContent = note;
  bar.dataset.kind = !note ? "" : mine ? (src.awaitingConfirm ? "confirm" : "held") : "other";
  bar.dataset.end = mine && src.pendingResult ? src.pendingResult.kind : "";
  const ok = $("btn-confirm-move"), back = $("btn-unpass");
  ok.hidden = !(mine && n && src.awaitingConfirm);
  back.hidden = !(mine && n);
  ok.disabled = back.disabled = busy;
  ok.textContent = s.confirm; back.textContent = s.unpass;
}

async function resign() {
  if (!game || busy || game.result) return;
  busy = true; renderAll();
  try {
    const g = await api.resign(game.id);
    busy = false; ++epoch; game = g;
    shown = { passes: viewPasses(g, g.passes), turn: "human" };
    go("result/" + g.id);
  } catch (e) {
    busy = false; warnKey = failure(e); renderAll();
  }
}

async function reload() {
  if (!game) return;
  try {
    const g = await api.getGame(game.id);
    game = g; shown = { passes: gameShown(g), turn: g.turn === "bot" ? "bot" : "human" };
    if (g.result) go("result/" + g.id); else renderAll();
  } catch { /* keep the warning */ }
}

function focusFirstTarget() {
  const tgt = document.querySelector("#board .target");
  const a = document.activeElement;
  if (tgt && a && a.closest && a.closest("#board")) tgt.focus();
}

/* ---------- Person vs person (E52) ---------- */
/* A seat ("first" | "second") as a pen index; the first seat moves first, in blue. */
const pvpSeatIdx = (seat) => (seat === "second" ? 1 : 0);
/* This browser's seat in PvP game p ("first" | "second"), or null: a viewer, or no seat drawn yet. */
const myPvpSeat = (p) => (p.you === "host" && p.host ? p.host.seat : p.you === "guest" && p.guest ? p.guest.seat : null);
const pvpNick = (p, seat) => (p.host && p.host.seat === seat ? p.host.nickname : p.guest && p.guest.seat === seat ? p.guest.nickname : "?");
const pvpOther = (seat) => (seat === "first" ? "second" : "first");
const pvpView = (p) => p.passes.map((x) => ({ from: x.from, to: x.to, seat: pvpSeatIdx(x.by), move: x.move, bounce: x.bounce }));
/* The confirmed passes and the held ones of the side to move (#440), drawn dashed for both players. */
const pvpShown = (p) => pvpView(p).concat((p.pending || []).map((x) => ({ from: x.from, to: x.to, seat: pvpSeatIdx(x.by), move: x.move, bounce: x.bounce, provisional: true })));
const samePass = (a, b) => a.from.x === b.from.x && a.from.y === b.from.y && a.to.x === b.to.x && a.to.y === b.to.y && a.seat === b.seat;
/* The board is turned for the second seat, as for a human who plays second against a bot. */
const pvpFlip = (p) => myPvpSeat(p) === "second";
const pvpMyTurn = (p) => p.state === "on" && !!p.turn && p.turn === myPvpSeat(p);
const isPvpBoard = () => screen === "pvp-game" || screen === "pvp-result";
/* The tournament {id, match} of a PvP game: the game's own field, or the one kept when it was opened from the tournament. */
const pvpTour = (p) => (p && p.tournament && typeof p.tournament.id === "string" ? p.tournament : p ? Tour.contextOf(p.id) : null);
/* The tournament of the game on screen, for "Wróć do turnieju". */
const tourOfScreen = () => (isPvpBoard() || screen === "pvp-wait" ? pvpTour(pvp) : game ? Tour.contextOf(game.id) : null);
const serverNow = () => Date.now() + clockSkew;
/* The page address the short link starts with: origin and path, no query, no hash. */
const pageBase = () => location.origin + location.pathname;
/* The short link (E58, A5): the page address plus #k/<code>; the long #join/<id> keeps working elsewhere. */
const shortLink = (code) => pageBase() + "#k/" + code;
/* `linkBase` for NewPvp (API contract): sent only when the page address meets the server's rules
 * (http(s)://, at most 200 characters, no '#', no whitespace or control characters), so a long
 * deployment path costs the QR code, never the invite. */
function linkBase() {
  const b = pageBase();
  return b.length <= 200 && /^https?:\/\//.test(b) && !/[#\s\u0000-\u001f\u007f-\u009f]/.test(b) ? b : null;
}
/* `{host}` in the invite texts: location.host plus the path when it is not "/". */
const siteName = () => location.host + (location.pathname === "/" ? "" : location.pathname);
/* A link shown without its scheme (§ D). */
const noScheme = (u) => u.replace(/^https?:\/\//, "");
/* The join code as shown: 3 + 3 characters ("K7M 2QX"); typed with or without the space, it works. */
const groupCode = (c) => (c && c.length === 6 ? c.slice(0, 3) + " " + c.slice(3) : c || "");
function fmtLeft(ms) {
  const sec = Math.max(0, Math.ceil(ms / 1000));
  return Math.floor(sec / 60) + ":" + String(sec % 60).padStart(2, "0");
}
/* The board of whichever screen shows one (resize, the dots setting). */
function drawBoard() {
  if (screen === "match" && match) renderMatchBoard();
  else if (isPvpBoard() && pvp) renderPvpBoard();
  else if ((screen === "game" || screen === "result") && game) renderBoard();
  else if (screen === "own" && ownPv()) renderPvpBoard(ownPv());
  else if (screen === "own" && ownItem()) renderBoard(ownItem());
  // Board.draw cleared the trainer's layers (the line, the badge, the proposal): fill them again.
  if (TV.key() && ["game", "result", "own"].includes(screen)) renderTrainer();
}

function renderPvpWait() {
  const s = t(), p = pvp, expired = p.state === "expired", inTour = !!pvpTour(p);
  $("pvp-wait-h").textContent = expired ? s.inviteExpiredH : s.inviteH;
  $("pvp-wait-open").hidden = expired;
  $("pvp-wait-expired").hidden = !expired;
  // A tournament game (E65): no code, no link, no new invite; the opponent joins from the tournament page.
  document.querySelector("#pvp-wait-open .invite-grid").hidden = inTour;
  $("pvp-wait-tour").hidden = !inTour;
  $("btn-new-invite").hidden = inTour;
  const code = typeof p.code === "string" ? p.code : "", link = code ? shortLink(code) : "";
  $("invite-code").textContent = groupCode(code);
  $("invite-link").textContent = noScheme(link);
  // The QR code (A2): only from the server's `qr`; without it the code and its "scan" hint are absent.
  const qr = Array.isArray(p.qr) && p.qr.length ? p.qr : null;
  $("invite-qr-box").dataset.has = String(!!qr);
  $("invite-qr-box").hidden = !qr;
  $("invite-qr-box").classList.toggle("is-open", qrOpen);
  if (qr) drawQr($("invite-qr"), qr, s.inviteQrLabel(noScheme(link)));
  $("qr-toggle-row").hidden = !qr;
  $("btn-qr").setAttribute("aria-expanded", String(qrOpen));
  $("btn-qr").textContent = qrOpen ? s.hideQr : s.showQr;
  $("btn-share").disabled = !code;
  $("btn-copy").disabled = !code;
  const hint = (h, cls) => "<li class=\"" + cls + "\"><strong>" + esc(h[0]) + "</strong> " + esc(h[1]) + "</li>";
  $("invite-hints").innerHTML = (qr ? hint(s.hintNear, "on-desk") : "") + hint(s.hintFar, "") + hint(s.hintComputer(siteName()), "on-desk") +
    hint(qr ? s.hintNearPhone : s.hintNearPhoneNoQr, "on-phone");
  $("copy-note").hidden = !copyNote;
  $("copy-note").textContent = copyNote ? s[copyNote] : "";
  $("btn-new-invite").disabled = busy;
  $("pvp-wait-net").hidden = !pvpNet;
  $("pvp-wait-net").textContent = s.netLost;
  tickClocks();
}

function renderPvpJoin() {
  const s = t();
  const msg = joinState === "msg" ? (s.pvpMsg[pvpMsg] || [s.joinH, s.warn[pvpMsg] || s.warn.server]) : null;
  $("pvp-join-h").textContent = msg ? msg[0] : s.joinH;
  $("pvp-join-text").textContent = msg ? msg[1] : joinState === "form" && joinFor ? s.joinIntro(joinFor.host.nickname, sizeLabel(joinFor.size)) : s.joinLoading;
  $("pvp-join-form").hidden = joinState !== "form";
  $("pvp-join-back").hidden = joinState !== "msg";
  if (joinState !== "form") return;
  const nick = $("join-nickname");
  if (nick.value !== joinNick && document.activeElement !== nick) nick.value = joinNick;
  renderPlayingAs("join");
  $("btn-join").disabled = busy;
  $("btn-join").textContent = busy ? s.joining : s.join;
  $("join-warn").hidden = !joinWarn;
  if (joinWarn) $("join-warn-msg").textContent = s.warn[joinWarn] || s.warn.server;
}

function pvpCanPass() { return screen === "pvp-game" && !busy && !!pvp && pvpMyTurn(pvp) && !pvp.awaitingConfirm; }

/* The board of a PvP game: the live game, its result, or (#history, E54 H16) an own
 * pvp entry `p` as pvpOfEntry gives it, read-only, turned to the reader's seat. */
function renderPvpBoard(p = pvp) {
  const s = t(), L = p.size.length, flip = pvpFlip(p), mine = myPvpSeat(p);
  const ball = shownBall(), passes = shown.passes, over = screen === "pvp-result" || screen === "own";
  let goalMark = null;
  if (over && p.result && atFinal() && (p.result.kind === "goal" || p.result.kind === "own-goal")) {
    const top = p.ball.y < 0;
    goalMark = (top !== flip) ? "top" : "bottom";
  }
  // The seat attacking the goal at the top of the screen: the first seat, or the second on a turned board.
  const topSeat = flip ? "second" : "first";
  const label = (seat) => (seat === mine ? s.pvpGoalYou : s.goalFor(pvpNick(p, seat)));
  const bv = flip ? { x: p.size.width - ball.x, y: L - ball.y } : ball;
  Board.draw($("board"), {
    size: p.size, flip, passes, ball,
    lastMove: passes.length ? passes[passes.length - 1].move : -1,
    animateFrom: ui.still ? -1 : animateFrom, dots: ui.dots,
    padX: matchMedia("(max-width: 720px)").matches ? Board.num("board-pad-x-phone") : Board.num("board-pad-x"),
    targets: pvpCanPass() ? p.legal : [], targetSeat: pvpSeatIdx(mine),
    onTarget: pvpPassTo, onMiss: screen === "pvp-game" ? pvpMiss : null,
    labels: { top: label(topSeat), bottom: label(pvpOther(topSeat)) },
    labelSeats: { top: pvpSeatIdx(topSeat), bottom: pvpSeatIdx(pvpOther(topSeat)) },
    dirName: (dx, dy, goal) => s.passTo(s.dirs[dx + "," + dy], goal),
    ariaLabel: s.boardLabel(sizeLabel(p.size), passes.length, bv.x, bv.y),
    goalMark, stuck: over && !!p.result && atFinal() && p.result.kind === "stuck"
  });
  animateFrom = -1;
}

/* Both nicknames, each in its seat's pen colour (J7); nicknames are always escaped. */
function pvpLegend(p) {
  const s = t(), mine = myPvpSeat(p);
  return ["first", "second"].map((seat) => {
    const i = pvpSeatIdx(seat);
    return "<li><svg class=\"pen-sample\" data-pen=\"" + i + "\" aria-hidden=\"true\"></svg><span><strong class=\"pen-word p" + i + "\">" + esc(pvpNick(p, seat)) + "</strong>" +
      (seat === mine ? " (" + esc(s.youTag) + ")" : "") + " — " + esc(s.penName[i]) + ", " + esc(s.penLine[i]) + "</span></li>";
  }).join("");
}

function renderPvpGame() {
  const s = t(), p = pvp, mine = myPvpSeat(p);
  const passes = shown.passes, last = passes.length ? passes[passes.length - 1] : null;
  const turn = shown.turn || p.turn;
  if (turn && turn === mine) {
    const me = pvpSeatIdx(mine), again = !!(last && last.seat === me && last.bounce);
    $("pvp-turn").innerHTML = esc(again ? s.turnAgain : s.turnYou) + penWord(me);
    setExplain("pvp-explain", last ? "" : esc(s.pvpYouStart) + badge("R01"));
    if (again) setSaid("pvp-said", s.bounceHint);
    else if (last) {
      const ps = movesOf(passes)[last.move] || [];
      setSaid("pvp-said", s.pvpLastMove(pvpNick(p, pvpOther(mine)), ps.length, bouncesOf(ps)));
    } else setSaid("pvp-said", "");
  } else if (turn) {
    const nick = pvpNick(p, turn);
    $("pvp-turn").innerHTML = esc(s.pvpTurnOther(nick)) + penWord(pvpSeatIdx(turn)) + "<span class=\"thinking\" aria-hidden=\"true\"><i></i><i></i><i></i></span>";
    setExplain("pvp-explain", esc(mine ? s.pvpWaitMove(nick) : s.pvpViewer));
    setSaid("pvp-said", "");
  } else { $("pvp-turn").textContent = ""; setExplain("pvp-explain", ""); setSaid("pvp-said", ""); }
  const w = $("pvp-warn");
  if (pvpWarn) {
    const txt = pvpWarn === "theirTurn" && mine ? s.pvpTheirTurn(pvpNick(p, pvpOther(mine))) : s.warn[pvpWarn] || s.warn.server;
    $("pvp-warn-msg").innerHTML = esc(txt) + (WARN_RULE[pvpWarn] ? badge(WARN_RULE[pvpWarn]) : "");
    w.hidden = false;
  } else w.hidden = true;
  $("pvp-net").hidden = !pvpNet;
  $("pvp-net").textContent = s.netLost;
  $("pvp-legend").innerHTML = pvpLegend(p);
  drawSamples($("pvp-legend"));
  $("btn-pvp-resign").hidden = !mine;
  $("btn-pvp-resign").disabled = busy || p.state !== "on";
  tickClocks();
}

function renderPvpResult() {
  const s = t(), p = pvp, r = p.result, mine = myPvpSeat(p);
  const by = r.by ? pvpNick(p, r.by) : null, win = r.winner ? pvpNick(p, r.winner) : null;
  const youWon = mine && r.winner ? r.winner === mine : null;
  const txt = s.pvpResult(r.kind, by, win, !!mine && r.by === mine, youWon);
  const card = $("pvp-result-card");
  card.dataset.kind = r.kind;
  card.dataset.outcome = youWon === true ? "won" : youWon === false ? "lost" : "none";
  replayNote("pvp-result");
  $("pvp-result-h").textContent = txt[0];
  $("pvp-result-verdict").textContent = txt[1];
  $("pvp-result-why").innerHTML = esc(txt[2]) + (r.rule ? badge(r.rule) : "") + (r.kind === "goal" || r.kind === "own-goal" ? badge("R06") : "");
  const moves = p.passes.length ? p.passes[p.passes.length - 1].move + 1 : 0;
  const facts = [[s.facts.board, sizeLabel(p.size)], [s.facts.first, pvpNick(p, "first")], [s.facts.second, pvpNick(p, "second")], [s.facts.moves, moves], [s.facts.passes, p.passes.length]];
  $("pvp-result-facts").innerHTML = facts.map((f) => "<dt>" + esc(f[0]) + "</dt><dd>" + esc(f[1]) + "</dd>").join("") +
    (mine ? "<dt>" + esc(s.facts.pen) + "</dt><dd>" + penWord(pvpSeatIdx(mine)) + "</dd>" : "");
  $("pvp-legend-r").innerHTML = pvpLegend(p);
  drawSamples($("pvp-legend-r"));
  renderRematch();
}

/* The rematch controls of the result screen (#395): only for the two players of a
 * game that was played (a viewer and an expired invite see nothing). A poll redraws
 * only this part, so the end is not replayed. */
function renderRematch() {
  const s = t(), p = pvp, box = $("pvp-rematch");
  const mine = p ? myPvpSeat(p) : null;
  const inTour = !!p && !!pvpTour(p);
  const on = !!p && screen === "pvp-result" && p.state === "over" && !!mine && p.result && p.result.kind !== "invite-expired" && !inTour;
  box.hidden = !on;
  $("btn-pvp-new").className = on ? "btn-doodle" : "btn-sticky";
  // A tournament game (E65): no rematch and no new game, the way back instead.
  $("btn-pvp-new").hidden = inTour;
  $("btn-tour-back-p").hidden = !inTour;
  if (!on) return;
  const r = p.rematch, other = pvpNick(p, pvpOther(mine));
  const byMe = !!r && r.by === p.you;
  const yes = $("btn-rematch"), no = $("btn-rematch-no");
  let text = "";
  yes.hidden = false; no.hidden = true;
  yes.textContent = s.rematch;
  if (r && r.state === "proposed" && byMe) { text = s.rematchWaiting(other); yes.hidden = true; no.hidden = false; no.textContent = s.rematchWithdraw; }
  else if (r && r.state === "proposed") { text = s.rematchOffer(other); yes.textContent = s.rematchPlay; no.hidden = false; no.textContent = s.rematchNo; }
  else if (r && r.state === "agreed" && rematchFollowing) { text = s.rematchAgreed; yes.hidden = true; }
  // Agreed earlier (a reload, or back from the new game): no jump, a button instead.
  else if (r && r.state === "agreed") { text = s.rematchAgreedEarlier; yes.textContent = s.rematchGo; }
  else if (r && r.state === "declined") text = byMe ? s.rematchDeclinedOther(other) : s.rematchDeclinedYou;
  else if (r && r.state === "withdrawn") text = byMe ? s.rematchWithdrawnYou : s.rematchWithdrawnOther(other);
  else if (r && r.state === "lapsed") text = s.rematchLapsed;
  if (rematchWarn) text = s.warn[rematchWarn] || s.warn.server;
  $("pvp-rematch-text").textContent = text;
  $("pvp-rematch-text").hidden = !text;
  box.dataset.state = r ? r.state + (byMe ? "-mine" : "-theirs") : "none";
  yes.disabled = rematchBusy; no.disabled = rematchBusy;
}
const rematchPending = (p) => !!(p && p.rematch && p.rematch.state === "proposed");
/* The result screen of this browser's seat: show it and start watching for a rematch. */
function showPvpResult() {
  rematchWarn = null; rematchWatchEnd = Date.now() + REMATCH_WATCH_MS;
  show("pvp-result");
  schedulePoll();
}
/* "Rewanż" / "Zagraj" (propose or accept) and "Nie, dziękuję" / "Wycofaj" (decline or withdraw). */
async function rematchAct(cancel) {
  if (!pvp || rematchBusy || screen !== "pvp-result" || !myPvpSeat(pvp)) return;
  if (!cancel && pvp.rematch && pvp.rematch.state === "agreed") { followRematch(); return; }
  rematchBusy = true; rematchWarn = null; renderRematch();
  rematchSeq++;
  const my = epoch, id = pvp.id;
  try {
    const p = cancel ? await api.pvpRematchCancel(id) : await api.pvpRematch(id);
    rematchBusy = false;
    if (my !== epoch || id !== pvpId) return;
    await applyPvp(p);
  } catch (e) {
    rematchBusy = false;
    if (my !== epoch || id !== pvpId) return;
    if (e instanceof api.ApiError && e.status === 404) { pvpGone(); return; }
    // The other side changed it first (withdrew, accepted): show the server's state.
    if (e instanceof api.ApiError && e.code === "no-proposal") await reloadPvp();
    else { rematchWarn = failure(e); renderRematch(); }
  }
  schedulePoll();
}
/* Agreed: fetch this seat's token of the new game by its own request if this browser
 * has none yet (the proposer learns of the agreement by polling), then go there. */
async function followRematch() {
  const p = pvp, r = p && p.rematch;
  if (!r || r.state !== "agreed" || !r.game || rematchFollowing || screen !== "pvp-result" || !myPvpSeat(p)) return;
  rematchFollowing = true;
  renderRematch();
  const my = epoch;
  try {
    if (!api.pvpSeat(r.game)) await api.pvpRematch(p.id);
    if (my !== epoch) return;
    go("pvp/" + r.game);
  } catch (e) {
    if (my !== epoch) return;
    if (e instanceof api.ApiError && e.status === 404) { pvpGone(); return; }
    rematchFollowing = false;
    rematchWarn = failure(e); renderRematch();
  } finally { rematchFollowing = false; }
}

/* The countdowns (C4, J7) from the server's times, once a second without a full redraw. */
function tickClocks() {
  if (!pvp) return;
  const s = t(), now = serverNow();
  if (screen === "pvp-wait") {
    $("invite-left").textContent = pvp.state === "waiting" && pvp.inviteExpiresAt ? s.inviteLeft(fmtLeft(Date.parse(pvp.inviteExpiresAt) - now)) : "";
  }
}
setInterval(() => { tickClocks(); renderClock(); }, 1000);

/* ---- The turn clock (#441, #440) ----
 * A small clock above the board, the same for both players: it appears once a turn has
 * lasted 2 minutes (8:00 left) and stays until the turn ends; the minute to confirm a
 * held move shows at once. Games with a limit only: person vs person, and a tournament
 * game against a bot (its Game carries `now` and `turnDeadline`). The place is reserved
 * from the start, so the board never moves. A screen reader hears it when it appears and
 * at the last minute, not every second. */
const CLOCK_SHOW_MS = 8 * 60000;
let clockShownKey = null, clockSaidKey = null, clockAsked = null;
function clockSource() {
  if (screen === "pvp-game" && pvp) {
    if (pvp.state !== "on" || !pvp.turn || !pvp.turnDeadline) return { limit: true };
    const mine = myPvpSeat(pvp);
    return {
      limit: true, key: pvp.id + ":" + pvp.turn + ":" + pvp.passes.filter((x) => x.by !== pvp.turn).length,
      you: pvp.turn === mine, nick: pvpNick(pvp, pvp.turn), deadline: pvp.turnDeadline, confirm: pvp.confirmDeadline || null,
      // past a deadline: ask the server at once, so the timeout or the confirmation shows (T2)
      ask: () => { if (!polling && (!pollTimer || pollDue > Date.now() + POLL_MS)) schedulePoll(); }
    };
  }
  if (screen === "game" && game && typeof game.now === "string") {
    if (game.result || game.turn !== "human" || !game.turnDeadline) return { limit: true };
    // the skew is taken once per answer, not every tick, so the clock runs between answers
    if (game.now !== gameNowSeen) { gameNowSeen = game.now; const n = Date.parse(game.now); if (!isNaN(n)) clockSkew = n - Date.now(); }
    const key = game.id + ":human:" + game.passes.filter((x) => x.by === "bot").length;
    return {
      limit: true, key, you: true, nick: null, deadline: game.turnDeadline, confirm: game.confirmDeadline || null,
      ask: () => { if (!busy && clockAsked !== key + (game.confirmDeadline ? ":c" : "")) { clockAsked = key + (game.confirmDeadline ? ":c" : ""); reload(); } }
    };
  }
  return null;
}
function renderClock() {
  const el = $("turn-clock"), said = $("turn-clock-said");
  if (!el) return;
  const s = t(), src = clockSource();
  el.hidden = !src || !src.limit;
  const off = () => { el.dataset.on = "false"; if (el.innerHTML) el.innerHTML = ""; el.removeAttribute("aria-label"); };
  if (!src || !src.key) return off();
  const now = serverNow(), left = Date.parse(src.deadline) - now, conf = src.confirm ? Date.parse(src.confirm) - now : null;
  if (left <= CLOCK_SHOW_MS || conf !== null) clockShownKey = src.key;
  if (clockShownKey !== src.key) return off();
  const ms = Math.max(0, conf !== null ? conf : left), low = ms < 60000, time = fmtLeft(ms);
  el.dataset.on = "true"; el.dataset.low = String(low); el.dataset.kind = conf !== null ? "confirm" : "turn";
  el.dataset.who = src.you ? "you" : "other";
  const who = conf !== null ? s.held.clockConfirm : src.you ? s.clockYou : src.nick;
  const html = "<span class=\"tc-icon\" aria-hidden=\"true\">" + (low ? "⚠" : "⏱") + "</span><span class=\"tc-time\">" + esc(time) + "</span><span class=\"tc-who\">" + esc(who) + "</span>";
  if (el.innerHTML !== html) el.innerHTML = html;
  const label = conf !== null ? (src.you ? s.held.confirmLeft(time) : s.held.confirmLeftOther(src.nick, time)) : ms <= 0 ? s.pvpTimeUp : src.you ? s.pvpTimeYou(time) : s.pvpTimeOther(src.nick, time);
  el.setAttribute("aria-label", label);
  const stage = src.key + ":" + (conf !== null ? "c" : "t") + (low ? "!" : "");
  if (stage !== clockSaidKey) { clockSaidKey = stage; said.textContent = label + (low && conf === null ? " " + s.clockLast : ""); }
  if (ms <= 0) src.ask();
}

/* ---- Polling (P5, W4) ---- */
function wantPoll() {
  if (!pvp || !pvpId || pvp.id !== pvpId) return false;
  // The result (#395): a seat holder watches for the other player's rematch proposal, with an end.
  if (screen === "pvp-result") return !pvpTour(pvp) && pvp.state === "over" && !!myPvpSeat(pvp) && !rematchFollowing && !(pvp.rematch && pvp.rematch.state === "agreed") && (rematchPending(pvp) || Date.now() < rematchWatchEnd);
  if (screen !== "pvp-wait" && screen !== "pvp-game") return false;
  if (pvp.state === "waiting") return true;
  if (pvp.state !== "on") return false;
  return true;
}
/* Every 2 s while waiting for the guest or the other side's move; every 10 s on
 * this browser's own turn (the other side may resign), and at once past the
 * deadline of that turn, so the timeout shows (T2). */
function pollDelay() {
  if (screen === "pvp-result") return rematchPending(pvp) ? POLL_MS : POLL_REMATCH_MS;
  if (pvp && pvp.state === "on" && pvpMyTurn(pvp)) {
    const left = pvp.turnDeadline ? Date.parse(pvp.turnDeadline) - serverNow() : Infinity;
    return left <= 0 ? POLL_MS : Math.min(POLL_OWN_MS, Math.max(POLL_MS, left));
  }
  return POLL_MS;
}
let pollDue = 0;                   // when the pending poll fires
function stopPoll() { clearTimeout(pollTimer); pollTimer = null; }
function schedulePoll() {
  stopPoll();
  if (wantPoll() && !document.hidden) { const d = pollDelay(); pollDue = Date.now() + d; pollTimer = setTimeout(pollOnce, d); }
}
async function pollOnce() {
  pollTimer = null;
  if (!wantPoll() || document.hidden) return;
  if (busy || polling) { schedulePoll(); return; }
  const id = pvpId, my = epoch, seq = rematchSeq;
  polling = true;
  try {
    const p = await api.getPvp(id);
    polling = false;
    if (my !== epoch || id !== pvpId) return;
    // Sent before this page's own rematch request: its answer may predate it (#395).
    if (seq !== rematchSeq) { schedulePoll(); return; }
    if (pvpNet) { pvpNet = false; renderAll(); }
    await applyPvp(p);
  } catch (e) {
    polling = false;
    if (my !== epoch || id !== pvpId) return;
    if (e instanceof api.ApiError && e.status === 404) { pvpGone(); return; }
    // A network or server failure: keep the screen, say so, try again at the next tick.
    pvpNet = true; renderAll();
  }
  schedulePoll();
}
document.addEventListener("visibilitychange", () => {
  if (screen === "start") { if (document.hidden) stopDemo(); else renderDemo(); }
  if (document.hidden) stopPoll();
  else if (wantPoll()) { stopPoll(); pollOnce(); }
  Tour.visible();
});

/* The game is gone (a restart, the store limit): say so on the message screen. */
function pvpGone() {
  stopPoll(); busy = false;
  joinState = "msg"; pvpMsg = "gone"; joinFor = null;
  show("pvp-join");
}

/* Shows a PvpGame the server sent: the screen by its state, and the passes not
 * drawn yet one by one (W5). \`fresh\`: nothing of it is drawn (a load, a join). */
async function applyPvp(p, fresh) {
  if (p.now) { const n = Date.parse(p.now); if (!isNaN(n)) clockSkew = n - Date.now(); }
  const same = !fresh && pvp && pvp.id === p.id;
  if (same && p.passes.length < pvp.passes.length) return; // an older answer than the one shown
  // On the result screen a poll or a rematch answer updates only the rematch (#395): the end is not replayed.
  if (same && screen === "pvp-result" && pvp.state === "over" && p.state === "over") {
    const was = pvp.rematch;
    if (JSON.stringify(p.rematch) !== JSON.stringify(was)) { rematchWatchEnd = Date.now() + REMATCH_WATCH_MS; rematchWarn = null; }
    pvp = p;
    // Agreed while this screen was open: both browsers move to the new game by themselves.
    if (p.rematch && p.rematch.state === "agreed" && !(was && was.state === "agreed") && !rematchFollowing) followRematch();
    renderRematch();
    return;
  }
  // What is drawn already: the passes shown that still stand (a held pass taken back does not, #440).
  const full = pvpShown(p);
  let before = !same ? null : pvp.state === "waiting" ? 0 : null;
  if (same && before === null && isPvpBoard() && shown) { before = 0; while (before < shown.passes.length && before < full.length && samePass(shown.passes[before], full[before])) before++; }
  // The other player took a held pass back (#440): say so until their next change.
  if (same && p.state === "on" && p.turn === pvp.turn && p.passes.length === pvp.passes.length && p.turn !== myPvpSeat(p)) {
    if (heldCount(p) < heldCount(pvp)) heldNotice = "undo"; else if (heldCount(p) > heldCount(pvp)) heldNotice = null;
  } else if (!same || p.passes.length !== pvp.passes.length) heldNotice = null;
  pvp = p; pvpId = p.id;
  if (p.state === "waiting" || p.state === "expired") {
    if (p.you === "host") { if (screen !== "pvp-wait") show("pvp-wait"); else renderAll(); return; }
    // Not the host: the join screen (waiting) or the expired note (T1).
    if (p.state === "waiting") { joinFor = p; joinState = "form"; joinWarn = null; history.replaceState(null, "", "#join/" + p.id); }
    else { joinState = "msg"; pvpMsg = "expired"; }
    stopPoll(); show("pvp-join"); return;
  }
  const all = full, from = before === null ? all.length : Math.min(before, all.length);
  const byAt = (i) => (i < p.passes.length ? p.passes[i].by : p.turn);
  const ep = epoch;
  shown = { passes: all.slice(0, from), turn: from < all.length ? byAt(from) : p.turn };
  if (before === null && p.state === "over") { showPvpResult(); return; }
  if (screen !== "pvp-game") show("pvp-game"); else renderAll();
  if (from < all.length) {
    busy = true; renderAll();
    for (let i = from; i < all.length; i++) {
      shown.passes = all.slice(0, i + 1);
      shown.turn = byAt(i);
      animateFrom = i;
      renderAll();
      await sleep(motion("motion-pen-stagger") + 120);
      if (ep !== epoch || pvp !== p) { busy = false; return; }
    }
    busy = false;
  }
  shown.turn = p.turn;
  if (p.state === "over") {
    renderAll();
    await sleep(motion("motion-pen") + 250);
    if (ep !== epoch || pvp !== p) return;
    stopPoll();
    showPvpResult();
    return;
  }
  if (pvpWarn === "theirTurn" && pvpMyTurn(p)) pvpWarn = null;
  renderAll();
  focusHeldOrTarget(pvpMyTurn(p) ? p : null);
}

function pvpFailure(e) {
  if (e instanceof api.ApiError) {
    if (e.code === "not-your-turn") return "theirTurn";
    if (e.code === "not-your-seat") return "notYourSeat";
    if (e.code === "not-started") return "notStarted";
  }
  return failure(e);
}
async function reloadPvp() {
  if (!pvpId) return;
  const id = pvpId, my = epoch;
  try { const p = await api.getPvp(id); if (my === epoch && id === pvpId) await applyPvp(p); } catch { /* keep the warning */ }
  schedulePoll();
}

/* The player's own pass: drawn at once, then the server's answer (its legal points if the turn goes on). */
async function pvpPassTo(pt) {
  if (!pvpCanPass()) return;
  const me = pvpSeatIdx(myPvpSeat(pvp)), ball = shownBall(), last = shown.passes[shown.passes.length - 1];
  pvpWarn = null; busy = true;
  shown.passes = shown.passes.concat([{ from: ball, to: pt, seat: me, move: last ? (last.seat === me && last.bounce ? last.move : last.move + 1) : 0, bounce: false }]);
  animateFrom = shown.passes.length - 1;
  renderAll();
  await sendPvpPass(pt);
}
async function sendPvpPass(pt) {
  const my = epoch, id = pvp.id;
  try {
    // Held (#440): the other player may move only after this player confirms the move.
    const p = await api.pvpPass(id, pt, true);
    busy = false; heldAt = Date.now();
    if (my !== epoch) return;
    await applyPvp(p);
  } catch (e) {
    busy = false;
    if (my !== epoch) return;
    pvpWarn = heldFailure(e) || pvpFailure(e);
    shown = { passes: pvpShown(pvp), turn: pvp.turn };
    renderAll();
    if (e instanceof api.ApiError && ["game-over", "not-your-turn", "not-started", "not-your-seat"].includes(e.code)) await reloadPvp();
  }
  schedulePoll();
}
/* A tap that is not on a ring: the server judges it, as in a game against a bot. */
async function pvpMiss(pt) {
  if (screen !== "pvp-game" || !pvp || pvp.state !== "on" || !myPvpSeat(pvp)) return;
  if (busy || !pvpMyTurn(pvp)) {
    if (!pvpMyTurn(pvp) || shown.turn !== myPvpSeat(pvp)) { pvpWarn = "theirTurn"; renderPvpGame(); }
    return;
  }
  const ball = shownBall();
  if (pt.x === ball.x && pt.y === ball.y) { if (pvp.awaitingConfirm && Date.now() - heldAt > DOUBLE_TAP_MS) pvpConfirmNow(); return; }
  if (pvp.awaitingConfirm) { pvpWarn = "heldWaiting"; renderPvpGame(); return; }
  busy = true;
  await sendPvpPass(pt);
}

/* "Zatwierdź ruch" and "Cofnij podanie" in a game between two people (#440). */
async function pvpHeldStep(confirm) {
  if (screen !== "pvp-game" || !pvp || busy || !pvpMyTurn(pvp) || !heldCount(pvp) || (confirm && !pvp.awaitingConfirm)) return;
  busy = true; pvpWarn = null; renderAll();
  const my = epoch, id = pvp.id, n = heldCount(pvp);
  try {
    const p = await (confirm ? api.pvpConfirm(id, n) : api.pvpUnpass(id, n));
    busy = false;
    if (my === epoch) await applyPvp(p);
  } catch (e) {
    busy = false;
    if (my !== epoch) return;
    pvpWarn = heldFailure(e) || pvpFailure(e); renderAll();
    await reloadPvp();
  }
  schedulePoll();
}
const pvpConfirmNow = () => pvpHeldStep(true);
const pvpUnpassNow = () => pvpHeldStep(false);

async function pvpResignNow() {
  if (!pvp || busy || pvp.state !== "on" || !myPvpSeat(pvp)) return;
  busy = true; pvpWarn = null; renderAll();
  const my = epoch;
  try {
    const p = await api.pvpResign(pvp.id);
    busy = false;
    if (my === epoch) await applyPvp(p);
  } catch (e) {
    busy = false;
    if (my !== epoch) return;
    pvpWarn = pvpFailure(e); renderAll();
    if (e instanceof api.ApiError && e.code === "game-over") await reloadPvp();
  }
}

/* Logged in (E53), a person-vs-person game takes the username as the nickname: the
 * nickname field and its hint hide and "Grasz jako {username}" shows instead. A
 * username (L9) is always a valid nickname. The nickname typed when logged out stays
 * remembered for the next game without a login. */
const loginNick = () => (accountsOn() && me ? me.username : null);
function renderPlayingAs(pre) {
  const u = loginNick();
  $(pre + "-pick").hidden = !!u;
  $(pre + "-hint").hidden = !!u;
  $(pre + "-as").hidden = !u;
  $(pre + "-as").innerHTML = u ? esc(t().playingAs) + " <strong class=\"account-name\">" + esc(u) + "</strong>" : "";
}

/* "Utwórz zaproszenie" (C1, W1); also "Nowe zaproszenie" on an expired invite (T1). */
async function createInvite() {
  if (!config || busy) return;
  closeReplay();
  busy = true; nickWarn = null; startWarn = null; copyNote = null; renderAll();
  try {
    rememberSetup();
    const lb = linkBase(), opts = { size: setup.size, nickname: loginNick() || setup.nickname };
    if (lb) opts.linkBase = lb;
    const p = await api.newPvp(opts);
    busy = false; qrOpen = false;
    if (!loginNick()) { setup.nickname = joinNick = p.host.nickname; store("nickname", p.host.nickname); }
    history.pushState(null, "", "#pvp/" + p.id);
    ++epoch; stopPoll(); pvpWarn = null; pvpNet = false;
    await applyPvp(p, true);
    schedulePoll();
  } catch (e) {
    busy = false;
    if (e instanceof api.ApiError && e.status === 400 && e.reason === "nickname") nickWarn = "nickname";
    else startWarn = failure(e);
    if (screen !== "new-person") { history.pushState(null, "", "#new/person"); show("new-person"); } else renderAll();
    if (nickWarn) $("nickname").focus();
  }
}

/* Copies `text`; where the clipboard is refused, selects the shown link for a manual copy. */
async function copyText(text, quiet) {
  let ok = false;
  try { if (navigator.clipboard && navigator.clipboard.writeText) { await navigator.clipboard.writeText(text); ok = true; } } catch { /* not allowed here */ }
  if (!ok) {
    try {
      const ta = document.createElement("textarea");
      ta.value = text; ta.setAttribute("readonly", ""); ta.style.position = "fixed"; ta.style.opacity = "0";
      document.body.appendChild(ta); ta.select(); ok = document.execCommand("copy"); ta.remove();
    } catch { ok = false; }
  }
  if (!ok && !quiet) { try { const r = document.createRange(); r.selectNodeContents($("invite-link")); const sel = getSelection(); sel.removeAllRanges(); sel.addRange(r); } catch { /* nothing to select */ } }
  return ok;
}
/* "Kopiuj link" (§ D): the short link only. */
async function copyLink() {
  if (!pvp || !pvp.code) return;
  copyNote = (await copyText(shortLink(pvp.code))) ? "copied" : "copyFailed";
  renderAll();
}
/* The invite message (§ D): the short link, the site and the code, grouped 3 + 3. */
function inviteMessage(withLink) {
  const s = t(), code = groupCode(pvp.code);
  return withLink ? s.inviteMessage(shortLink(pvp.code), siteName(), code) : s.inviteMessageNoLink(siteName(), code);
}
/* "Wyślij zaproszenie" (§ D): the system share sheet with the message and the short link, or the message copied. */
async function shareInvite() {
  if (!pvp || !pvp.code) return;
  const s = t();
  if (typeof navigator.share === "function") {
    copyNote = null; renderAll();
    navigator.share({ title: s.title, text: inviteMessage(false), url: shortLink(pvp.code) }).catch(() => { /* cancelled: nothing to say */ });
    return;
  }
  copyNote = (await copyText(inviteMessage(true))) ? "copiedMessage" : "copyFailed";
  renderAll();
}

/* The code row on the front page: the code resolves to a waiting game,
 * then the usual join screen #join/<id> asks for the nickname. */
async function joinByCode() {
  if (busy || screen !== "start") return;
  const typed = joinCode.replace(/[\s-]/g, "");
  if (!typed) { codeWarn = "empty"; renderAll(); $("join-code").focus(); return; }
  busy = codeBusy = true; codeWarn = null; renderAll();
  const my = epoch;
  try {
    const p = await api.pvpByCode(typed);
    if (my !== epoch) return;
    busy = codeBusy = false; joinCode = "";
    go("join/" + p.id);
  } catch (e) {
    if (my !== epoch) return;
    busy = codeBusy = false;
    const c = e instanceof api.ApiError ? e.code : null;
    codeWarn = e instanceof api.ApiError && e.status === 404 ? "unknown" : c === "invite-expired" ? "expired" : c === "game-taken" ? "taken" : failure(e);
    renderAll();
    $("join-code").focus();
  }
}

/* #k/<code> (E58-S01, § E): the short link. The code resolves as typing it does,
 * then #join/<id> replaces the address; a failure shows on the front page's code
 * row with the code filled in. */
async function routeShort(raw) {
  let typed = raw;
  try { typed = decodeURIComponent(raw); } catch { /* keep it as given */ }
  typed = typed.toUpperCase();
  joinCode = typed.replace(/[\s-]/g, "").length === 6 ? groupCode(typed.replace(/[\s-]/g, "")) : typed;
  codeWarn = null; busy = codeBusy = true;
  show("start");
  const my = epoch;
  try {
    const p = await api.pvpByCode(typed.replace(/[\s-]/g, ""));
    if (my !== epoch) return;
    busy = codeBusy = false; joinCode = "";
    history.replaceState(null, "", "#join/" + p.id);
    return routeJoin(p.id);
  } catch (e) {
    if (my !== epoch) return;
    busy = codeBusy = false;
    const c = e instanceof api.ApiError ? e.code : null;
    codeWarn = e instanceof api.ApiError && e.status === 404 ? "kUnknown" : c === "invite-expired" ? "kExpired" : c === "game-taken" ? "kTaken" : failure(e) === "lost" ? "kUnknown" : failure(e);
    history.replaceState(null, "", "#start");
    renderAll();
  }
}

/* #join/<id> (W2, W3): a browser holding a seat of it goes to #pvp/<id>. */
async function routeJoin(id) {
  if (api.pvpSeat(id)) { history.replaceState(null, "", "#pvp/" + id); return routePvp(id); }
  busy = false; joinState = "loading"; joinFor = null; joinWarn = null; pvpMsg = null;
  show("pvp-join");
  const my = epoch;
  try {
    const p = await api.getPvp(id);
    if (my !== epoch) return;
    if (p.now) clockSkew = Date.parse(p.now) - Date.now();
    if (p.state === "waiting") { joinFor = p; joinState = "form"; }
    else { joinState = "msg"; pvpMsg = p.state === "expired" ? "expired" : "taken"; }
  } catch (e) {
    if (my !== epoch) return;
    joinState = "msg"; pvpMsg = e instanceof api.ApiError && e.status === 404 ? "gone" : failure(e);
  }
  renderAll();
}

async function joinNow() {
  if (!joinFor || busy || screen !== "pvp-join") return;
  const id = joinFor.id;
  busy = true; joinWarn = null; renderAll();
  try {
    const p = await api.joinPvp(id, loginNick() || joinNick);
    busy = false;
    if (!loginNick()) {
      joinNick = p.guest ? p.guest.nickname : joinNick;
      store("nickname", joinNick);
      if (!setup.nickname) setup.nickname = joinNick;
    }
    history.replaceState(null, "", "#pvp/" + id);
    ++epoch; stopPoll(); pvpWarn = null; pvpNet = false;
    await applyPvp(p, true);
    schedulePoll();
  } catch (e) {
    busy = false;
    const code = e instanceof api.ApiError ? e.code : null;
    if (e instanceof api.ApiError && e.status === 400 && e.reason === "nickname") joinWarn = "nickname";
    else if (code === "game-taken" || code === "invite-expired") { joinState = "msg"; pvpMsg = code === "game-taken" ? "taken" : "expired"; }
    else if (e instanceof api.ApiError && e.status === 404) { joinState = "msg"; pvpMsg = "gone"; }
    else joinWarn = failure(e);
    renderAll();
    if (joinWarn === "nickname") $("join-nickname").focus();
  }
}

/* #pvp/<id> (W2): the waiting screen, the game or the result, by the game's state. */
async function routePvp(id) {
  busy = false; pvpWarn = null; pvpNet = false; copyNote = null;
  const my = epoch;
  try {
    const p = await api.getPvp(id);
    if (my !== epoch) return;
    await applyPvp(p, true);
  } catch (e) {
    if (my !== epoch) return;
    busy = false; joinState = "msg"; joinFor = null;
    pvpMsg = e instanceof api.ApiError && e.status === 404 ? "gone" : failure(e);
    show("pvp-join");
    return;
  }
  if (my === epoch) schedulePoll();
}

/* ---------- Accounts (E53, W2–W3) ---------- */
const accountsOn = () => !!(config && config.accounts === true);

/* The corner toolbar's account part (E56, § F): "Zaloguj się", or a button with the
 * username (cut at 12 characters, the whole name in its title) that opens a menu:
 * "Moje gry", "Konto", "Wyloguj". Only with accounts on. */
const shortName = (u) => (u.length > 12 ? u.slice(0, 12) + "…" : u);
function renderCorner() {
  renderDeleteNotice();
  const s = t(), on = accountsOn() && meKnown;
  $("account-box").hidden = !on;
  $("account-login").hidden = !on || !!me;
  $("btn-account").hidden = !on || !me;
  if (!on || !me) { closeMenu(false); $("account-user").textContent = ""; return; }
  $("account-user").textContent = shortName(me.username);
  $("btn-account").title = me.username;
  $("btn-account").setAttribute("aria-label", s.accountMenu(me.username));
  // aria-current="page" marks the current screen; an empty value would mean "false" to assistive tech.
  const current = (id, on) => { if (on) $(id).setAttribute("aria-current", "page"); else $(id).removeAttribute("aria-current"); };
  current("menu-history", screen === "history" || screen === "own");
  current("menu-account", screen === "account");
}

/* #417: someone asked for this account's deletion and a use cancelled it. The page tells the player once,
 * under the masthead, and tells the server at once that it was shown (POST delete-notice-seen); "Rozumiem"
 * closes it. If that POST fails the next page load shows it again. */
const delNotice = { shown: false, closed: false };
function renderDeleteNotice() {
  if (me && me.deleteRequestCancelled === true && !delNotice.shown) {
    delNotice.shown = true;
    me.deleteRequestCancelled = false;
    api.deleteNoticeSeen().catch(() => { /* shown again at the next page load */ });
  }
  let el = $("delete-notice");
  const on = delNotice.shown && !delNotice.closed;
  if (!on) { if (el) el.hidden = true; return; }
  if (!el) {
    el = document.createElement("div");
    el.id = "delete-notice"; el.className = "delete-notice"; el.setAttribute("role", "status");
    el.innerHTML = "<p id=\"delete-notice-msg\"></p><button type=\"button\" class=\"btn-doodle\" id=\"btn-delete-notice\"></button>";
    document.querySelector(".masthead").after(el);
    $("btn-delete-notice").addEventListener("click", () => { delNotice.closed = true; renderDeleteNotice(); });
  }
  el.hidden = false;
  $("delete-notice-msg").textContent = t().deleteNotice;
  $("btn-delete-notice").textContent = t().deleteNoticeOk;
}

/* The account menu (§ F): Esc closes it and focus returns to the button; a tap outside closes it and focus stays
 * where the user tapped; arrows move between items. */
const menuItems = () => [...$("account-menu").querySelectorAll("[role=menuitem]")];
function openMenu(focusLast) {
  if (!me) return;
  $("account-menu").hidden = false;
  $("btn-account").setAttribute("aria-expanded", "true");
  const items = menuItems();
  (focusLast ? items[items.length - 1] : items[0]).focus();
}
function closeMenu(refocus) {
  const m = $("account-menu");
  if (m.hidden) return;
  m.hidden = true;
  $("btn-account").setAttribute("aria-expanded", "false");
  if (refocus) $("btn-account").focus();
}

/* A warning as {k, sec?}: the text in the page's language. */
function accWarnText(w) {
  const s = t(), aw = s.accountWarn;
  if (w.k === "tooMany") return aw.tooMany(s.duration(w.sec || 0));
  return aw[w.k] || s.warn[w.k] || s.warn.server;
}
function showWarn(id, w) {
  $(id).hidden = !w;
  if (w) $(id + "-msg").textContent = accWarnText(w);
}
/* An account request's failure as a warning (S3, S4, S11, S15). */
function accFailure(e, where) {
  if (!(e instanceof api.ApiError)) return { k: "server" };
  if (e.status === 0) return { k: "network" };
  if (e.status === 400 && (e.reason === "username" || e.reason === "code")) return { k: e.reason };
  if (e.status === 401 && e.code === "bad-code") return { k: where === "setup" ? "badReset" : "badCode" };
  if (e.status === 409 && e.code === "username-taken") return { k: "taken" };
  if (e.status === 429) return { k: "tooMany", sec: e.retryAfter || 0 };
  if (e.status === 503) return { k: "busy" };
  if (e.status === 404) return { k: where === "confirm" ? "expired" : "off" };
  return { k: "server" };
}

/* The QR code (W3): the server's module rows (1 dark, no quiet zone) as SVG,
 * with a 4-module margin, black on white in both themes so a camera reads it. */
function drawQr(svg, rows, label) {
  const n = rows.length, q = 4, side = n + 2 * q;
  const ok = n > 0 && rows.every((r) => typeof r === "string" && r.length === n && /^[01]+$/.test(r));
  let d = "";
  if (ok) rows.forEach((r, y) => {
    for (let x = 0; x < n;) {
      if (r[x] !== "1") { x++; continue; }
      let w = 1;
      while (r[x + w] === "1") w++;
      d += "M" + (x + q) + " " + (y + q) + "h" + w + "v1h-" + w + "z";
      x += w;
    }
  });
  svg.setAttribute("viewBox", "0 0 " + side + " " + side);
  svg.setAttribute("shape-rendering", "crispEdges");
  svg.setAttribute("aria-label", label);
  svg.innerHTML = "<rect width=\"" + side + "\" height=\"" + side + "\" fill=\"#fff\"/><path fill=\"#000\" d=\"" + d + "\"/>";
  svg.toggleAttribute("hidden", !ok);
}
const keyGroups = (k) => String(k || "").replace(/(.{4})(?=.)/g, "$1 ");

function renderAccount() {
  const s = t();
  if (!accountsOn()) return;
  $("account-intro").hidden = !!me;
  $("account-in").hidden = !me;
  $("account-forms").hidden = !!me;
  $("account-history-note").hidden = !!me || !acc.forHistory;
  // #408: once deleted, the forms say so
  $("account-deleted").hidden = !!me || !acc.deleted;
  if (me) { $("account-in-who").innerHTML = esc(s.accountAs) + " <strong class=\"account-name\">" + esc(me.username) + "</strong>"; renderStoreGames(); Tour.renderPast(); return; }
  // Log in (S8, S11)
  $("btn-login").disabled = !!acc.busy;
  $("btn-login").textContent = acc.busy === "login" ? s.loggingIn : s.loginBtn;
  showWarn("login-warn", acc.loginWarn);
  // Create an account (S2), or with a reset code (S15)
  const st = acc.setup;
  $("create-form").hidden = !!st;
  $("setup-step").hidden = !st;
  $("create-reset-box").hidden = !acc.reset;
  $("create-reset-hint").hidden = !acc.reset;
  // #409: the new account's box; a reset-code setup keeps the account's own choice (H11)
  $("create-store-box").hidden = !!acc.reset;
  $("btn-reset-toggle").textContent = acc.reset ? s.noReset : s.haveReset;
  $("btn-reset-toggle").setAttribute("aria-expanded", String(acc.reset));
  $("btn-next").disabled = !!acc.busy;
  $("btn-next").textContent = acc.busy === "setup" ? s.preparing : s.nextBtn;
  showWarn("create-warn", acc.createWarn);
  if (!st) return;
  $("setup-for").innerHTML = esc(s.setupFor) + " <strong class=\"account-name\">" + esc(st.username) + "</strong>";
  drawQr($("setup-qr"), Array.isArray(st.qr) ? st.qr : [], s.qrLabel(st.username));
  const link = $("setup-link");
  if (typeof st.otpauth === "string" && st.otpauth.startsWith("otpauth://")) link.setAttribute("href", st.otpauth); else link.removeAttribute("href");
  $("setup-key").textContent = keyGroups(st.secret);
  $("key-note").hidden = !acc.keyNote;
  $("key-note").textContent = acc.keyNote ? s[acc.keyNote] : "";
  $("btn-confirm").hidden = acc.setupGone;
  $("btn-confirm").disabled = !!acc.busy;
  $("btn-confirm").textContent = acc.busy === "confirm" ? s.confirming : s.confirmBtn;
  $("btn-setup-again").className = acc.setupGone ? "btn-sticky" : "btn-doodle";
  $("setup-code").disabled = acc.setupGone;
  showWarn("confirm-warn", acc.confirmWarn);
}

/* The box of own history (R1): the saved `storeGames`, or the wanted value while it saves. */
function renderStoreGames() {
  const s = t(), el = $("store-games");
  el.checked = box.busy ? box.want : me.storeGames === true;
  el.disabled = box.busy;
  const saved = $("store-games-saved");
  saved.hidden = !box.busy && !box.note;
  saved.textContent = box.busy ? s.storeSaving : box.note ? s[box.note] : "";
  showWarn("store-games-warn", box.warn);
}
async function setStoreGames(on) {
  if (!me || box.busy) return;
  Object.assign(box, { busy: true, want: on, note: null, warn: null });
  renderAll();
  try {
    const r = await api.storeGames(on);
    if (r && r.account) me = r.account;
    box.note = me.storeGames === true ? "storeOn" : "storeOff";
  } catch (e) {
    box.busy = false;
    // The login ended elsewhere (a reset, 30 days): the account screen offers the login again.
    if (e instanceof api.ApiError && e.status === 401) { me = null; forgetOwn(); renderAll(); return; }
    box.warn = accFailure(e, "store");
  }
  box.busy = false;
  renderAll();
  $("store-games").focus();
}

/* GET /account at every page load (S9, L11): the visit that keeps the login. */
async function loadAccount() {
  if (!accountsOn()) { me = null; meKnown = false; return; }
  try {
    const r = await api.account();
    me = r && r.account ? r.account : null;
  } catch { me = null; }
  meKnown = true;
  renderAll();
  // Only the screens that list tournaments ask for them (R12: a review asks only its own entry).
  const h = (location.hash || "#start").slice(1);
  if (me && (h === "start" || h === "account")) Tour.loadMine();
}
/* ---------- "Usuń konto" (#408): a fresh code in a dialog; Esc and "Anuluj" change nothing ---------- */
const delAcc = { busy: false, warn: null };
function renderDeleteDialog() {
  const s = t();
  $("btn-delete-yes").disabled = delAcc.busy;
  $("btn-delete-yes").textContent = delAcc.busy ? s.deleting : s.deleteBtn;
  $("btn-delete-no").disabled = delAcc.busy;
  $("delete-code").disabled = delAcc.busy;
  showWarn("delete-warn", delAcc.warn);
}
function openDelete() {
  if (!me) return;
  Object.assign(delAcc, { busy: false, warn: null });
  $("delete-code").value = "";
  renderDeleteDialog();
  const d = $("delete-dialog");
  if (!d.open) d.showModal();
  $("delete-code").focus();
}
function closeDelete(refocus) {
  if (delAcc.busy) return;
  const d = $("delete-dialog");
  if (d.open) d.close();
  Object.assign(delAcc, { busy: false, warn: null });
  $("delete-code").value = "";
  if (refocus !== false && !$("btn-delete-open").hidden && $("btn-delete-open").offsetParent) $("btn-delete-open").focus();
}
async function doDelete() {
  if (!me || delAcc.busy) return;
  Object.assign(delAcc, { busy: true, warn: null });
  renderDeleteDialog();
  try {
    await api.deleteAccount($("delete-code").value);
    delAcc.busy = false;
    closeDelete(false);
    me = null; meKnown = true;
    resetAccountForms(); acc.reset = false; acc.forHistory = false;
    forgetOwn();
    Tour.forget();
    acc.deleted = true;
    if (screen !== "account") go("account"); else renderAll();
    $("account-deleted").focus();
  } catch (e) {
    delAcc.busy = false;
    // The login ended elsewhere meanwhile (a reset, another device's deletion): nothing to delete here.
    if (e instanceof api.ApiError && e.status === 401 && e.code === "unauthorized") { closeDelete(false); me = null; forgetOwn(); renderAll(); return; }
    delAcc.warn = accFailure(e, "delete");
    $("delete-code").value = "";
    renderDeleteDialog();
    $("delete-code").focus();
  }
}

function resetAccountForms() {
  Object.assign(acc, { setup: null, setupGone: false, busy: null, loginWarn: null, createWarn: null, confirmWarn: null, keyNote: null });
  Object.assign(box, { busy: false, note: null, warn: null });
  ["login-code", "setup-code", "create-reset"].forEach((id) => { $(id).value = ""; });
}
/* Logged in (S3, S8): the header names the account and the page returns to the start screen (W3). */
function loggedIn(a) {
  me = a; meKnown = true;
  resetAccountForms(); acc.reset = false; acc.deleted = false;
  ["login-username", "create-username"].forEach((id) => { $(id).value = ""; });
  // #409: the next account made on this page starts with the box ticked again
  $("create-store").checked = true;
  // #415: logged in from the offer to keep a game: back to the analysis, and the game is saved at once
  if (save.open) { dropSaveDialog(); renderAll(); doSave(); return; }
  // Asked to log in by a tournament (#426, #429): back to it; by #history (R11): back to the list it asked for.
  const back = Tour.takeReturn();
  go(back || (acc.forHistory ? "history" : "start"));
}

async function doLogin() {
  if (acc.busy) return;
  acc.busy = "login"; acc.loginWarn = null; acc.deleted = false; renderAll();
  try {
    const r = await api.login($("login-username").value, $("login-code").value);
    loggedIn(r.account);
  } catch (e) {
    acc.busy = null; acc.loginWarn = accFailure(e, "login");
    $("login-code").value = "";
    renderAll();
    $(acc.loginWarn.k === "username" ? "login-username" : "login-code").focus();
  }
}
async function doSetup() {
  if (acc.busy) return;
  acc.busy = "setup"; acc.createWarn = null; acc.deleted = false; renderAll();
  try {
    const st = await api.setup($("create-username").value, acc.reset ? $("create-reset").value : undefined);
    Object.assign(acc, { busy: null, setup: Object.assign({}, st, { reset: !!acc.reset }), setupGone: false, confirmWarn: null, keyNote: null });
    $("setup-code").value = "";
    renderAll();
    $("setup-code").focus();
  } catch (e) {
    acc.busy = null; acc.createWarn = accFailure(e, "setup");
    renderAll();
    $(acc.reset && (acc.createWarn.k === "badReset" || acc.createWarn.k === "tooMany") ? "create-reset" : "create-username").focus();
  }
}
async function doConfirm() {
  if (acc.busy || !acc.setup || acc.setupGone) return;
  acc.busy = "confirm"; acc.confirmWarn = null; renderAll();
  try {
    // #409: the box goes with confirm, saved with the account in one write; a reset setup sends none
    const r = await api.confirm(acc.setup.setupId, $("setup-code").value, acc.setup.reset ? undefined : $("create-store").checked);
    loggedIn(r.account);
  } catch (e) {
    acc.busy = null; acc.confirmWarn = accFailure(e, "confirm");
    // An unknown or expired setup (404), or a name taken meanwhile (409): only a new setup helps.
    acc.setupGone = acc.confirmWarn.k === "expired" || acc.confirmWarn.k === "taken";
    $("setup-code").value = "";
    renderAll();
    $(acc.setupGone ? "btn-setup-again" : "setup-code").focus();
  }
}
function setupAgain() {
  acc.setup = null; acc.setupGone = false; acc.confirmWarn = null; acc.keyNote = null;
  renderAll();
  $("create-username").focus();
}
async function copyKey() {
  if (!acc.setup) return;
  let ok = false;
  try { if (navigator.clipboard && navigator.clipboard.writeText) { await navigator.clipboard.writeText(acc.setup.secret); ok = true; } } catch { /* not allowed here */ }
  if (!ok) {
    try { const r = document.createRange(); r.selectNodeContents($("setup-key")); const sel = getSelection(); sel.removeAllRanges(); sel.addRange(r); ok = document.execCommand("copy"); } catch { ok = false; }
  }
  acc.keyNote = ok ? "keyCopied" : "keyCopyFailed";
  renderAll();
}
/* "Wyloguj" (S10): this device only. The header shows "Zaloguj się" again. */
async function doLogout() {
  try { await api.logout(); me = null; } catch { await loadAccount(); return; }
  meKnown = true;
  resetAccountForms();
  forgetOwn();
  Tour.forget();
  // The history screens show the login prompt in place of the list (R11).
  if (screen === "history" || screen === "own") { route(); return; }
  // the setup and join screens show the nickname field again (no login, no username)
  renderAll();
}

/* ---------- Own history (E54, spec 2026-12-25-own-game-history, W2–W3) ---------- */
/* Only the session's own account reads these (H8): no admin token, no browser id.
 * The list is the server's EntryList; an entry is its EntryDetail, shown with the
 * result screen's board, move list and replay bar, read-only. */
function fmtTime(iso) {
  const d = new Date(iso);
  if (!iso || isNaN(d)) return "—";
  return d.toLocaleString(ui.lang === "pl" ? "pl-PL" : "en-GB", { year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit" });
}
/* A size as the list ("10x8") or the detail ({length, width}) sends it. */
const sizeText = (z) => (z && typeof z === "object" ? sizeLabel(z) : String(z || "—").replace("x", " × "));
/* The game on the board: the entry itself, or the picked game of a series. */
function ownItem() {
  const d = own.detail;
  if (!d) return null;
  return d.items ? d.items[own.index] || null : d;
}
/* Won, lost, resigned or unfinished, from the player's side (R8); a PvP game also
 * won or lost on time (R15). */
function outcomeOf(e) {
  if (e.kind === "pvp") return pvpOutcome(e);
  if (e.kind === "series") return e.winner === "human" ? "won" : e.winner === "bot" ? "lost" : "unfinished";
  if (!e.result) return "unfinished";
  if (e.result.kind === "resign") return "resigned";
  return e.winner === "human" || e.result.winner === "human" ? "won" : "lost";
}
/* An own pvp entry (list item or detail) from the reader's seat `you` (H16): the
 * winner's seat in the result, else the winner's nickname against the reader's. */
const youSeat = (e) => (e.you === "second" ? "second" : "first");
const playersOf = (e) => (Array.isArray(e.players) ? e.players : []);
function pvpOutcome(e) {
  const r = e.result, you = youSeat(e);
  if (!r) return "unfinished";
  if (r.kind === "resign" && r.by === you) return "resigned";
  const won = r.winner ? r.winner === you : e.winner !== null && e.winner !== undefined ? e.winner === playersOf(e)[pvpSeatIdx(you)] : null;
  if (won === null) return "unfinished";
  if (r.kind === "timeout") return won ? "wonTime" : "lostTime";
  return won ? "won" : "lost";
}
/* #408: the server's nickname of a deleted account's seat, shown in the page's language.
 * A real nickname has no parentheses (P6), so it is never someone's. */
const DELETED_NICKNAME = "(deleted account)";
const shownNick = (n) => (n === DELETED_NICKNAME ? t().deletedAccount : n);
/* The other player's nickname of an own pvp entry. */
const pvpOpponent = (e) => { const n = playersOf(e)[1 - pvpSeatIdx(youSeat(e))]; return n === null || n === undefined ? "?" : shownNick(String(n)); };
/* An own pvp EntryDetail as the PvP screens read a PvpGame: host and guest with their
 * seats and nicknames, `you` as the role of the reader's seat ("host" when the same
 * account holds both, H16), the ball where the last pass ended. */
function pvpOfEntry(d) {
  const you = youSeat(d), pl = playersOf(d);
  const hostSeat = d.hostSeat === "first" || d.hostSeat === "second" ? d.hostSeat : you;
  const nickAt = (seat, fallback) => { const n = pl[pvpSeatIdx(seat)]; return shownNick(String(n === null || n === undefined ? fallback || "?" : n)); };
  const size = d.size && typeof d.size === "object" ? d.size : (config && config.sizes.find((z) => z.id === d.size)) || { length: 10, width: 8 };
  const last = d.passes.length ? d.passes[d.passes.length - 1].to : null;
  return {
    id: d.id, size, passes: d.passes, result: d.result || null, state: d.result ? "over" : "on", turn: null, legal: [],
    host: { nickname: nickAt(hostSeat, d.host), seat: hostSeat }, guest: { nickname: nickAt(pvpOther(hostSeat), d.guest), seat: pvpOther(hostSeat) },
    you: hostSeat === you ? "host" : "guest", ball: last || { x: size.width / 2, y: size.length / 2 }
  };
}
const ownPv = () => { const it = screen === "own" ? ownItem() : null; return it && it.kind === "pvp" ? it.pv : null; };

/* Leaving the login (log out, an ended session): nothing of the history stays on screen. */
function forgetOwn() {
  hist.gen++;
  Object.assign(hist, { entries: [], total: 0, loaded: false, busy: false, warn: null });
  Object.assign(own, { kind: null, id: null, detail: null, index: 0 });
  ["history-list", "own-tabs", "own-result-facts", "own-legend"].forEach((id) => { $(id).innerHTML = ""; });
}

function renderHistory() {
  const s = t();
  const w = $("history-warn");
  w.hidden = !hist.warn;
  if (hist.warn) $("history-warn-msg").textContent = s[hist.warn] || s.warn[hist.warn] || s.warn.server;
  const empty = hist.loaded && !hist.entries.length && !hist.busy;
  $("history-empty").hidden = !empty;
  // R10: while the box is unticked, say where to tick it.
  const tick = $("history-tick");
  tick.hidden = !empty || !me || me.storeGames === true;
  tick.innerHTML = esc(s.historyTick) + " <a class=\"account-link\" href=\"#account\">" + esc(s.historyTickLink) + "</a>.";
  const ol = $("history-list");
  ol.hidden = !hist.entries.length && hist.loaded;
  ol.innerHTML = !hist.loaded ? "<li class=\"t-soft\">" + esc(s.historyLoading) + "</li>" : hist.entries.map((e) => {
    const series = e.kind === "series", pvpRow = e.kind === "pvp", out = outcomeOf(e), when = fmtTime(e.startedAt);
    const what = series ? s.historySeries(e.bestOf) : pvpRow ? s.historyPvp(pvpOpponent(e)) : s.historyGame;
    const scoreText = series && e.score ? s.historyScore(e.score.human, e.score.bot) : "", moves = s.historyMoves(Number(e.moves) || 0);
    // #396: the row is one line, so a long nickname is cut with "…" in its own span; the link's
    // aria-label (which replaces the row's text for a screen reader) carries all of it in full.
    const nick = pvpRow ? pvpOpponent(e) : "";
    const whatHtml = pvpRow ? esc(s.historyPvp("\u0001")).replace("\u0001", () => "<span class=\"h-nick\" title=\"" + esc(nick) + "\">" + esc(nick) + "</span>") : esc(what);
    const parts = (series ? [what] : []).concat(pvpRow ? [what] : [botTitle(e.level)], [sizeText(e.size)]);
    const label = s.historyOpen(parts.join(" · "), [when, s.outcome[out] + (scoreText ? " " + scoreText : ""), moves].join(", "));
    return "<li class=\"history-row\" data-kind=\"" + esc(e.kind) + "\" data-id=\"" + esc(e.id) + "\" data-outcome=\"" + out + "\">" +
      "<a class=\"history-open\" href=\"#history/" + esc(encodeURIComponent(e.kind)) + "/" + esc(encodeURIComponent(e.id)) + "\" aria-label=\"" + esc(label) + "\">" +
      "<span class=\"h-when\">" + esc(when) + "</span>" +
      "<span class=\"h-what\">" + (series ? "<strong>" + whatHtml + "</strong> · " : "") + (pvpRow ? "<strong>" + whatHtml + "</strong>" : esc(botTitle(e.level))) + " · " + esc(sizeText(e.size)) + "</span>" +
      "<span class=\"h-result\"><span class=\"h-outcome\">" + esc(s.outcome[out]) + "</span>" + (scoreText ? " <span class=\"h-score\">" + esc(scoreText) + "</span>" : "") + "</span>" +
      "<span class=\"h-moves\">" + esc(moves) + "</span></a></li>";
  }).join("");
  $("history-shown").textContent = hist.loaded && hist.entries.length ? s.historyShown(hist.entries.length, hist.total) : "";
  $("btn-history-more").hidden = !hist.loaded || hist.entries.length >= hist.total;
  $("btn-history-more").disabled = hist.busy;
}

/* The list from the start (reset) or its next page (H6: newest first, 100 at a time). */
async function loadHistory(reset) {
  const my = ++hist.gen;
  if (reset) Object.assign(hist, { entries: [], total: 0, loaded: false });
  hist.busy = true;
  if (screen === "history") renderAll();
  try {
    const r = await api.ownHistory(hist.entries.length, HISTORY_PAGE);
    if (my !== hist.gen) return;
    hist.entries = hist.entries.concat(Array.isArray(r && r.entries) ? r.entries : []);
    hist.total = Number(r && r.total) || 0;
  } catch (e) {
    if (my !== hist.gen) return;
    if (e instanceof api.ApiError && e.status === 401) { me = null; forgetOwn(); if (screen === "history") route(); return; }
    hist.warn = failure(e) === "lost" ? "server" : failure(e);
  }
  hist.loaded = true; hist.busy = false;
  if (screen === "history") renderAll();
}

function renderOwn() {
  const s = t(), d = own.detail, item = ownItem();
  if (!d || !item) return;
  // A series: its score and its games, one at a time on the board (R9).
  const line = $("own-series");
  line.hidden = !d.items;
  $("own-bestof").hidden = !d.items;
  if (d.items) {
    $("own-bestof").textContent = s.historySeries(d.bestOf);
    const sc = d.score || { human: 0, bot: 0 }, w = d.winner;
    line.innerHTML = "<strong>" + esc(w === "human" ? s.seriesWonYou(sc.human, sc.bot) : w === "bot" ? s.seriesWonBot(sc.bot, sc.human)
      : s.seriesScore(s.seriesYou, sc.human, sc.bot, s.seriesBot)) + "</strong>";
    line.dataset.decided = String(w === "human" || w === "bot");
  }
  const tabs = $("own-tabs");
  tabs.hidden = !d.items;
  if (d.items) {
    tabs.setAttribute("aria-label", s.ownGames);
    tabs.innerHTML = d.items.map((it, i) => "<button type=\"button\" class=\"chip own-tab\" data-game=\"" + i + "\" aria-pressed=\"" + (i === own.index) + "\">" +
      esc(s.ownGameN(i + 1)) + " <span class=\"tab-out\">· " + esc(s.outcome[outcomeOf(it)]) + "</span></button>").join("");
  }
  $("own-warn").hidden = true;
  if (item.kind === "pvp") return renderOwnPvp(item);
  const r = item.result, k = r ? resultKind(r) : "unfinished", txt = r ? s.result[k] : s.ownUnfinished;
  $("own-result-card").dataset.kind = k;
  $("own-result-card").dataset.outcome = outcomeOf(item);
  replayNote("own-result");
  $("own-result-h").textContent = txt[0];
  $("own-result-verdict").textContent = txt[1];
  $("own-result-why").innerHTML = esc(txt[2]) + (r && r.rule ? badge(r.rule) : "") + (r && (r.kind === "goal" || r.kind === "own-goal") ? badge("R06") : "");
  const passes = item.passes, moves = passes.length ? passes[passes.length - 1].move + 1 : 0;
  const facts = [[s.ownFacts.started, fmtTime(item.startedAt)], [s.ownFacts.level, botTitle(item.level)], [s.ownFacts.board, sizeText(item.size)],
    [s.ownFacts.moves, moves], [s.ownFacts.passes, passes.length]];
  if (r && r.kind === "stuck") facts.unshift([s.facts.stuck, s.stuckWho[r.by] || r.by]);
  $("own-result-facts").innerHTML = facts.map((f) => "<dt>" + esc(f[0]) + "</dt><dd>" + esc(f[1]) + "</dd>").join("") +
    "<dt>" + esc(s.ownFacts.pen) + "</dt><dd>" + penWord(humanSeat(item)) + "</dd>";
  $("own-legend").innerHTML = legendHtml(item);
  drawSamples($("own-legend"));
}

/* The result card of an own pvp entry (R15, H16): the PvP result screen's texts from
 * the reader's seat, both nicknames in the facts and the legend, all escaped. */
function renderOwnPvp(item) {
  const s = t(), p = item.pv, r = p.result, mine = myPvpSeat(p);
  let txt = s.ownUnfinished;
  if (r) {
    const by = r.by ? pvpNick(p, r.by) : null, win = r.winner ? pvpNick(p, r.winner) : null;
    txt = s.pvpResult(r.kind, by, win, !!mine && r.by === mine, mine && r.winner ? r.winner === mine : null);
  }
  const card = $("own-result-card");
  card.dataset.kind = r ? r.kind : "unfinished";
  card.dataset.outcome = outcomeOf(item);
  replayNote("own-result");
  $("own-result-h").textContent = txt[0];
  $("own-result-verdict").textContent = txt[1];
  $("own-result-why").innerHTML = esc(txt[2]) + (r && r.rule ? badge(r.rule) : "") + (r && (r.kind === "goal" || r.kind === "own-goal") ? badge("R06") : "");
  const moves = p.passes.length ? p.passes[p.passes.length - 1].move + 1 : 0;
  const facts = [[s.ownFacts.started, fmtTime(item.startedAt)], [s.ownFacts.board, sizeText(p.size)], [s.ownFacts.first, pvpNick(p, "first")], [s.ownFacts.second, pvpNick(p, "second")],
    [s.ownFacts.moves, moves], [s.ownFacts.passes, p.passes.length]];
  $("own-result-facts").innerHTML = facts.map((f) => "<dt>" + esc(f[0]) + "</dt><dd>" + esc(f[1]) + "</dd>").join("") +
    (mine ? "<dt>" + esc(s.ownFacts.pen) + "</dt><dd>" + penWord(pvpSeatIdx(mine)) + "</dd>" : "");
  $("own-legend").innerHTML = pvpLegend(p);
  drawSamples($("own-legend"));
}

/* An EntryDetail as the screens read it: every game with its passes (a list); a pvp
 * entry also as the PvP screens read a game (`pv`). */
function ownDetail(d) {
  const fix = (g) => { const o = Object.assign({}, g, { passes: Array.isArray(g.passes) ? g.passes : [] }); if (o.kind === "pvp") o.pv = pvpOfEntry(o); return o; };
  return d.items ? Object.assign({}, d, { items: (Array.isArray(d.items) ? d.items : []).map(fix) }) : fix(d);
}

/* #history and #history/<kind>/<id> (R8–R11). With accounts off: the start
 * screen. Not logged in: the account screen's login prompt. */
async function routeHistory(kind, id) {
  busy = false;
  if (!accountsOn()) { history.replaceState(null, "", "#start"); show("start"); return; }
  const my = epoch;
  if (!meKnown && accountReady) { await accountReady; if (my !== epoch) return; }
  if (!me) { acc.forHistory = true; show("account"); return; }
  acc.forHistory = false;
  if (!kind) { hist.warn = null; show("history"); loadHistory(true); return; }
  try {
    const d = ownDetail(await api.ownEntry(kind, id));
    if (my !== epoch) return;
    // A series opens on its latest game, as the admin review does; coming back keeps the picked one.
    if (own.kind !== kind || own.id !== id) own.index = d.items && d.items.length ? d.items.length - 1 : 0;
    if (d.items && !d.items[own.index]) own.index = Math.max(0, d.items.length - 1);
    Object.assign(own, { kind, id, detail: d });
    if (d.items && !d.items.length) throw new api.ApiError(404, "not-found");
    rpScroll = true;
    show("own");
  } catch (e) {
    if (my !== epoch) return;
    if (e instanceof api.ApiError && e.status === 401) { me = null; forgetOwn(); acc.forHistory = true; show("account"); return; }
    // Another account's entry, an unmarked one and an unknown id are the same 404 (H8).
    Object.assign(own, { kind: null, id: null, detail: null, index: 0 });
    history.replaceState(null, "", "#history");
    show("history");
    await loadHistory(true);
    if (my !== epoch) return;
    hist.warn = e instanceof api.ApiError && e.status === 404 ? "ownGone" : failure(e);
    renderAll();
  }
}

/* ---------- Tournaments (E64–E66): tournament.js, with what it needs from here ---------- */
const Tour = createTournaments({
  $, esc, t, go, show, render: () => renderAll(),
  screen: () => screen, epoch: () => epoch, config: () => config, me: () => (accountsOn() ? me : null),
  accountReady: () => (meKnown ? null : accountReady), pageBase, fmtTime, sizeLabel,
  copyText: (text) => copyText(text, true)
});

/* ---------- Routes ---------- */
function go(hash) {
  if (location.hash !== "#" + hash) history.pushState(null, "", "#" + hash);
  route();
}

/* The address the last route() read: a click on a "#…" link fires popstate and
 * then hashchange for the same address, and an own entry must be fetched once
 * (each fetch counts as an open, H10). */
let routedHref = null;
async function route() {
  routedHref = location.href;
  if (captureAdmin()) return;
  const h = (location.hash || "#start").slice(1);
  const m = /^(game|result|match|join|pvp)\/([A-Za-z0-9_-]+)$/.exec(h);
  ++epoch;
  playing = false; thinking = false;
  stopReplay(); rp = null;
  trainerOn = false; // leaving the replay closes the trainer
  stopPoll(); pvpId = null;
  Tour.leave();
  // A login asked for by a tournament waits only while the account screen shows.
  if (h !== "account") Tour.dropReturn();
  const tm = /^t\/([A-Za-z0-9_-]+)$/.exec(h);
  if (tm) { busy = false; acc.forHistory = false; return tm[1] === "new" ? Tour.routeNew() : Tour.routeTour(tm[1]); }
  const hm = /^history(?:\/(game|series|pvp)\/([A-Za-z0-9_-]+))?$/.exec(h);
  if (hm) return routeHistory(hm[1], hm[2]);
  acc.forHistory = false;
  if (h === "account" && accountsOn()) { busy = false; box.note = null; box.warn = null; show("account"); if (me) Tour.loadMine(); return; }
  if (h === "new/bot" || h === "new/training" || h === "new/person") { busy = false; show(h.replace("/", "-")); return; }
  const k = /^k\/(.*)$/.exec(h);
  if (k) return routeShort(k[1]);
  if (!m) { busy = false; show("start"); if (me) Tour.loadMine(); return; }
  const [, want, id] = m;
  if (want === "join") return routeJoin(id);
  if (want === "pvp") return routePvp(id);
  if (want === "match") {
    if (match && match.id === id && !match.series) { enterMatch(match); return; }
    try {
      const mm = match && match.id === id ? match : await api.getMatch(id);
      await loadMatchSeries(mm);
      enterMatch(mm);
    } catch (e) {
      startWarn = failure(e); match = null; mseries = null; busy = false;
      history.replaceState(null, "", "#start");
      show("start");
    }
    return;
  }
  if (!game || game.id !== id) {
    try {
      const g = await api.getGame(id);
      game = g;
    } catch (e) {
      startWarn = failure(e); game = null; busy = false;
      history.replaceState(null, "", "#start");
      show("start");
      return;
    }
  }
  // A game of a series: its Series for the bar and the result card (C2, C3).
  // A forgotten series → the start screen (C5); another failure leaves the bar out.
  try { await loadSeries(game); } catch (e) {
    if (e instanceof api.ApiError && e.status === 404) return lostSeries();
    if (!seriesOf(game)) series = null;
  }
  busy = false;
  shown = { passes: gameShown(game), turn: game.turn === "bot" ? "bot" : "human" };
  resultWarn = null;
  if (game.result && want === "game") { history.replaceState(null, "", "#result/" + id); show("result"); return; }
  if (!game.result && want === "result") { history.replaceState(null, "", "#game/" + id); show("game"); return; }
  warnKey = null;
  show(want);
}

async function loadConfig() {
  startWarn = null; renderAll();
  try {
    config = await api.getConfig();
    const d = config.defaults || {};
    setup.size = config.sizes.some((z) => z.id === d.size) ? d.size : config.sizes[0].id;
    const levels = config.levels.slice().sort((a, b) => a.rank - b.rank);
    setup.level = levels.some((l) => l.id === d.level) ? d.level : levels[0].id;
    setup.first = d.first === "bot" ? "bot" : "human";
    // Remembered choices (E55-S02): a level or size Config no longer lists falls back to the default.
    const mem = rememberedSetup();
    if (config.sizes.some((z) => z.id === mem.size)) setup.size = mem.size;
    if (levels.some((l) => l.id === mem.level) || (config.catalogue || []).some((e) => e.id === mem.level)) setup.level = mem.level;
    if (BEST_OF.includes(mem.bestOf)) setup.bestOf = mem.bestOf;
    if (mem.first === "human" || mem.first === "bot") setup.first = mem.first;
    const cat = config.catalogue || [];
    setup.mFirst = cat.length ? cat[0].id : null;
    setup.mSecond = cat.length > 1 ? cat[1].id : setup.mFirst;
    setup.mSize = setup.size;
    accountReady = loadAccount();
  } catch (e) {
    config = null; startWarn = failure(e);
  }
  renderAll();
}

/* ---------- Controls ---------- */
document.addEventListener("change", (e) => {
  const n = e.target;
  if (n.name === "size-bot" || n.name === "size-person") setup.size = n.value;
  else if (n.name === "level") setup.level = n.value;
  else if (n.name === "first") setup.first = n.value;
  else if (n.id === "match-first") setup.mFirst = n.value;
  else if (n.id === "match-second") setup.mSecond = n.value;
  else if (n.id === "match-size") setup.mSize = n.value;
  else if (n.name === "bestof") { setup.bestOf = Number(n.value) || 1; renderAll(); }
  else if (n.id === "match-bestof") setup.mBestOf = Number(n.value) || 1;
  else if (n.id === "match-seed") setup.mSeed = n.value;
  else if (n.id === "store-games") setStoreGames(n.checked);
  else Tour.change(n);
});
document.addEventListener("input", (e) => {
  if (e.target.id === "nickname") setup.nickname = e.target.value;
  else if (e.target.id === "join-nickname") joinNick = e.target.value;
  else if (e.target.id === "join-code") {
    // upper-case as typed, keeping the caret where it was
    const el = e.target, up = el.value.toUpperCase();
    if (up !== el.value) { const a = el.selectionStart, b = el.selectionEnd; el.value = up; try { el.setSelectionRange(a, b); } catch { /* not a text input */ } }
    joinCode = el.value;
    if (codeWarn) { codeWarn = null; $("join-code-warn").hidden = true; }
  }
  else Tour.input(e.target);
});
document.addEventListener("click", (e) => {
  // A tap outside the open account menu closes it (§ F).
  if (!$("account-menu").hidden && !e.target.closest("#account-menu, #btn-account")) closeMenu(false);
  if (e.target.closest("#account-menu a[role=menuitem]")) { closeMenu(false); return; }
  const b = e.target.closest("button");
  if (!b) return;
  if (Tour.click(b)) return;
  if (b.id === "btn-tour-back" || b.id === "btn-tour-back-p" || b.id === "btn-tour-back-w") { const tc = tourOfScreen(); if (tc) go("t/" + tc.id); return; }
  if (b.dataset.setLang) { ui.lang = b.dataset.setLang; store("lang", ui.lang); renderAll(); if (screen === "start" && demo.data) drawDemo(); }
  else if (b.id === "btn-theme") { ui.theme = ui.theme === "dark" ? "light" : "dark"; store("theme", ui.theme); renderAll(); }
  else if (b.id === "btn-account") { if ($("account-menu").hidden) openMenu(false); else closeMenu(true); }
  else if (b.id === "menu-logout") { closeMenu(false); doLogout().then(() => { const l = $("account-login"); if (!l.hidden) l.focus(); }); }
  else if (b.id === "card-bot") go("new/bot");
  else if (b.id === "card-training") go("new/training");
  else if (b.id === "card-person") go("new/person");
  else if (b.id === "btn-qr") { qrOpen = !qrOpen; renderAll(); }
  else if (b.id === "btn-start") startGame();
  else if (b.id === "btn-retry") loadConfig();
  else if (b.id === "btn-resign") resign();
  else if (b.id === "btn-confirm-move") confirmHeld();
  else if (b.id === "btn-unpass") unpassHeld();
  else if (b.id === "btn-again") startGame(true, !!(game && game.training)); // shown for a single game only: play another single game (a training one after training)
  else if (b.id === "btn-takeback" || b.id === "btn-takeback-r") takeback();
  else if (b.id === "rp-trainer" && screen === "own") toggleAnalysis();
  else if ((b.id === "btn-analysis" && screen === "result") || (b.id === "btn-analysis-p" && screen === "pvp-result")) { if (analysisOffered()) toggleAnalysis(); }
  else if (b.id === "btn-save-login" || b.id === "btn-save-create") openSaveDialog(b.id === "btn-save-create" ? "create" : "login");
  else if (b.id === "btn-save-cancel") cancelSaveDialog();
  else if (b.id === "btn-save-retry") doSave();
  else if (b.id === "btn-proposal") TV.toggleProposal();
  else if (b.dataset.better && screen === "game") TV.toggleBetter(Number(b.dataset.better));
  else if (b.id === "btn-change" || b.id === "btn-match-change") { startWarn = null; go(b.id === "btn-change" && game && game.training ? "new/training" : "new/bot"); }
  else if (b.id === "btn-match") {
    const sd = formSeed();
    if (!sd.ok) { startWarn = "seed"; renderAll(); $("match-seed").focus(); }
    else startMatch(setup.mFirst, setup.mSecond, setup.mSize, setup.mBestOf, sd.seed);
  }
  else if (b.id === "btn-new-match" && match) startMatch(match.first, match.second, match.size.id, 1);
  else if (b.id === "btn-next-match") nextMatch();
  else if (b.id === "btn-new-series" && match) {
    const ms = mseriesOf(match);
    startMatch(ms ? ms.bots[0] : match.first, ms ? ms.bots[1] : match.second, match.size.id, ms ? ms.bestOf : Math.max(3, setup.mBestOf));
  }
  else if (b.id === "btn-next-game") nextGame();
  else if (b.id === "btn-new-game") { startWarn = null; go("new/bot"); }
  else if (b.id === "btn-step") matchStep();
  else if (b.id === "btn-play") togglePlay();
  else if (b.dataset.rp) replayAction(b.dataset.rp, e.shiftKey);
  else if (b.dataset.unit && rp) { replayUnit = rp.unit = b.dataset.unit === "pass" ? "pass" : "move"; store("replay-unit", replayUnit); renderAll(); }
  else if (b.classList.contains("move-jump") && rp) {
    stopReplay();
    // With the trainer on, selecting a move takes it to 1M first, past the device cap too (E60-S02).
    TV.deepen(Number(b.dataset.move));
    replayGo(Replay.endOfMove(rp.all, Number(b.dataset.move)), false);
  }
  else if (b.dataset.speed) { speed = b.dataset.speed; renderAll(); }
  else if (b.id === "btn-invite") createInvite();
  else if (b.id === "btn-new-invite" && pvp) { setup.size = pvp.size.id; if (!loginNick()) setup.nickname = pvp.host.nickname; createInvite(); }
  else if (b.id === "btn-copy") copyLink();
  else if (b.id === "btn-share") shareInvite();
  else if (b.id === "btn-join") joinNow();
  else if (b.id === "btn-join-code") joinByCode();
  else if (b.id === "btn-pvp-resign") pvpResignNow();
  else if (b.id === "btn-account-out") doLogout();
  else if (b.id === "btn-delete-open") openDelete();
  else if (b.id === "btn-delete-no") closeDelete();
  else if (b.id === "btn-account-start") go("start");
  else if (b.id === "btn-reset-toggle") { acc.reset = !acc.reset; acc.createWarn = null; renderAll(); $(acc.reset ? "create-reset" : "create-username").focus(); }
  else if (b.id === "btn-setup-again") setupAgain();
  else if (b.id === "btn-copy-key") copyKey();
  else if (b.id === "btn-history-more") loadHistory(false);
  else if (b.classList.contains("own-tab") && own.detail && own.detail.items) { stopReplay(); rp = null; own.index = Number(b.dataset.game) || 0; rpScroll = true; renderAll(); }
  else if (b.id === "btn-pvp-new") { startWarn = null; go("new/person"); }
  else if (b.id === "btn-rematch") rematchAct(false);
  else if (b.id === "btn-rematch-no") rematchAct(true);
  else if (b.id === "btn-wait-start" || b.id === "btn-join-start") { startWarn = null; go("start"); }
});
/* #408: Escape closes the deletion's dialog as "Anuluj" does (not while it deletes). */
$("delete-dialog").addEventListener("cancel", (e) => { e.preventDefault(); closeDelete(); });
/* #415: Escape closes the keep-the-game dialog as "Anuluj" does. */
$("save-dialog").addEventListener("cancel", (e) => { e.preventDefault(); cancelSaveDialog(); });
/* The account forms (W3): Enter or the button submits; nothing is sent as a page navigation. */
document.addEventListener("submit", (e) => {
  const f = e.target;
  if (!f || !["login-form", "create-form", "confirm-form", "delete-form", "tour-form"].includes(f.id)) return;
  e.preventDefault();
  if (f.id === "tour-form") { Tour.create(); return; }
  if (f.id === "login-form") doLogin(); else if (f.id === "create-form") doSetup(); else if (f.id === "delete-form") doDelete(); else doConfirm();
});
/* Replay keys (D16): ← → by the chosen unit, Shift+← → by the other, Home and
 * End. Only while replay is open, and never while typing in a form control. */
const REPLAY_KEYS = { ArrowLeft: "prev", ArrowRight: "next", Home: "first", End: "last" };
document.addEventListener("keydown", (e) => {
  // The account menu (§ F): Esc closes it, the arrows (and Home, End) move between its items.
  if (!$("account-menu").hidden) {
    const items = menuItems(), i = items.indexOf(document.activeElement);
    if (e.key === "Escape") { e.preventDefault(); closeMenu(true); return; }
    const to = e.key === "ArrowDown" ? (i + 1) % items.length : e.key === "ArrowUp" ? (i - 1 + items.length) % items.length : e.key === "Home" ? 0 : e.key === "End" ? items.length - 1 : null;
    if (to !== null) { e.preventDefault(); items[to].focus(); return; }
    if (e.key === "Tab") closeMenu(false);
  } else if (e.target && e.target.id === "btn-account" && (e.key === "ArrowDown" || e.key === "ArrowUp")) { e.preventDefault(); openMenu(e.key === "ArrowUp"); return; }
  if (e.key === "Enter" && e.target && (e.target.id === "nickname" || e.target.id === "join-nickname" || e.target.id === "join-code")) {
    e.preventDefault();
    if (e.target.id === "nickname") createInvite(); else if (e.target.id === "join-code") joinByCode(); else joinNow();
    return;
  }
  // Backspace or Ctrl+Z takes back the newest held pass (#440); Enter on "Zatwierdź ruch" confirms.
  if ((e.key === "Backspace" || ((e.ctrlKey || e.metaKey) && !e.shiftKey && (e.key === "z" || e.key === "Z"))) && (screen === "game" || screen === "pvp-game") &&
      !(e.target && e.target.closest && e.target.closest("dialog, input, select, textarea, [contenteditable]"))) {
    const src = screen === "game" ? game : pvp;
    if (src && heldCount(src) && (screen === "game" || pvpMyTurn(pvp))) { e.preventDefault(); unpassHeld(); return; }
  }
  // Escape takes a training game's board back from the trainer's better move (#385).
  if (e.key === "Escape" && TV.betterActive() && !(e.target && e.target.closest && e.target.closest("dialog, input, select, textarea, [contenteditable]"))) { e.preventDefault(); TV.leaveBetter(); return; }
  const act = REPLAY_KEYS[e.key];
  if (!act || !rp || e.altKey || e.ctrlKey || e.metaKey) return;
  if (e.target && e.target.closest && e.target.closest("input, select, textarea, [contenteditable]")) return;
  e.preventDefault();
  replayAction(act, e.shiftKey);
});
let resizeTimer = null;
window.addEventListener("resize", () => {
  clearTimeout(resizeTimer);
  resizeTimer = setTimeout(drawBoard, 150);
});
window.addEventListener("popstate", route);
window.addEventListener("hashchange", () => { if (location.href !== routedHref) route(); });

if (!leaving) {
  renderTexts();
  loadConfig().then(() => { if (location.hash && location.hash !== "#start") route(); else show("start"); });
}
