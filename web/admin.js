/* admin.js — the admin view (spec .ai/specs/2026-12-07-admin-view.md, C4; E38).
 *
 * Three parts over the admin endpoints (api.js, header X-Admin-Token):
 * - the list of saved entries, newest first, with kind and state filters,
 *   "Hide my games" (on by default) and "More" paging by 100;
 * - the review of any entry: the board and the move replay of E28 (replay.js),
 *   read-only; a series or bot series shows its score and a game picker; an
 *   unfinished entry opens at its current position (V6);
 * - statistics as tables and plain CSS bars (no chart library).
 *
 * Without a stored token it says so; on 401 it says the server refused the
 * token and offers Log out, which forgets the token and returns to the game.
 * Nothing here knows a rule: the board draws the passes the server saved.
 * A person-vs-person entry (kind `pvp`, E52) names both players by nickname
 * (`players`, by seat), always escaped like every other text here.
 *
 * Accounts (E53, S13, S14): with the server's accounts on (Config `accounts:
 * true`) the "Konta" tab lists the accounts and resets one, after a
 * confirmation, in a dialog that shows the returned reset code once; closing it
 * forgets the code. Usernames are escaped like every other text here.
 *
 * Own history (E54, H9–H10): an entry stored by a player with the box ticked
 * names its `account` in its list row and its facts; the Accounts tab shows each
 * account's box, its number of own entries and how often it opened one. A PvP
 * entry also names its guest's account (`guestAccount`, H14) beside `account`.
 *
 * The trainer in the review (#407, web/trainer-view.js, shared with the player's review): the
 * "Trener" switch in the replay options, off by default and only with the browser engine
 * (Config `engine`) and WebAssembly. On, the browser grades the complete moves, and the bar
 * follows the player of a game against a bot (as that player sees it), or the side that started
 * a person-vs-person game or a bot match (named by nickname or bot id); the proposal works on
 * both sides' moves in every kind of entry (#420). Another game, another entry, the
 * list or logging out stops the analysis; finished rungs are kept while the page is open.
 * Nothing of it is sent to the server.
 *
 * Routes (location.hash): #list, #stats, #entry/<kind>/<id>, #accounts.
 * Query: ?lang=pl|en &theme=light|dark &still=1 (no pen animation, no pauses).
 */
import * as api from "./api.js";
import * as Board from "./board.js";
import * as Replay from "./replay.js";
import { STR } from "./strings.js";
import * as TrainerView from "./trainer-view.js";
import { renderVersion } from "./version.js";

const $ = (id) => document.getElementById(id);
const PAGE = 100;
const KINDS = ["game", "series", "match", "match-series", "pvp"];
const STATES = ["on", "over", "abandoned"];
const SPEEDS = { slow: 1500, normal: 600, fast: 150 };
const ARROWS = { "0,-1": "↑", "1,-1": "↗", "1,0": "→", "1,1": "↘", "0,1": "↓", "-1,1": "↙", "-1,0": "←", "-1,-1": "↖" };

/* ---------- Preferences (shared with the game page) ---------- */
const params = new URLSearchParams(location.search);
function stored(key) { try { return localStorage.getItem("paper-soccer." + key); } catch { return null; } }
function store(key, v) { try { localStorage.setItem("paper-soccer." + key, v); } catch { /* private mode */ } }
const pick = (q, s, ok, def) => (ok.includes(q) ? q : ok.includes(s) ? s : def);
const ui = {
  lang: pick(params.get("lang"), stored("lang"), ["pl", "en"], "pl"),
  theme: pick(params.get("theme"), stored("theme"), ["light", "dark"], "light"),
  still: params.get("still") === "1"
};

/* ---------- State ---------- */
let mode = "loading";              // none | refused | loading | main
let refusedKey = "refused";        // refused | noAdmin | network | server
let session = null;                // GET admin/session
let view = "list";                 // list | review | stats
let hideAdmin = true;              // "Hide my games", on by default (C4)
const filters = { kind: "", state: "" };
const list = { entries: [], total: 0, loaded: false, busy: false, gen: 0 };
let stats = null, statsGen = 0, statsFor = null;
let warnKey = null;
/* The review: the EntryDetail, the index of the shown game (series), the replay. */
let review = null;
let rp = null, animateFrom = -1, rpScroll = false;
let replayUnit = stored("replay-unit") === "pass" ? "pass" : "move";
let speed = "normal";
/* Accounts (E53): the server has them on; the list; the reset in the dialog. */
let accountsOn = false;
let config = null;                 // GET /api/v1/config: `engine` lets the trainer in
let trainerOn = false;             // the review's "Trener" switch (#407), off for every entry opened
const accts = { rows: [], loaded: false, gen: 0 };
const reset = { username: null, busy: false, warn: null, result: null };
/* #408: the account deletion's dialog, and the line saying which account went. */
const del = { username: null, busy: false, warn: null, done: null };
/* #417: rejecting a deletion request: the username being rejected, the last one rejected, a warning. */
const rej = { busy: null, done: null, warn: null };

const t = () => STR[ui.lang];
const A = () => t().admin;
const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", "\"": "&quot;" })[c]);
const sleep = (ms) => new Promise((r) => setTimeout(r, ui.still ? 0 : ms));
const motion = (name) => parseFloat(Board.css(name)) || 0;
const lookup = (path) => path.split(".").reduce((o, k) => (o && typeof o === "object" ? o[k] : undefined), t());

/* ---------- Formatting ---------- */
function fmtTime(iso) {
  if (!iso) return "—";
  const d = new Date(iso);
  if (isNaN(d)) return String(iso);
  return d.toLocaleString(ui.lang === "pl" ? "pl-PL" : "en-GB", { year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit" });
}
const sizeText = (z) => (z && typeof z === "object" ? z.length + " × " + z.width : String(z || "—").replace("x", " × "));
const botKind = (e) => e.kind === "match" || e.kind === "match-series";
/* E66 (#436): the {id, match} of a tournament game, or null (absent on older servers and entries). */
const tourOf = (e) => (e && e.tournament && typeof e.tournament === "object" && typeof e.tournament.id === "string" ? e.tournament : null);
/* #408: the server's nickname of a deleted account's seat, shown in the page's language. */
const DELETED_NICKNAME = "(deleted account)";
const shownNick = (n) => (n === DELETED_NICKNAME ? t().deletedAccount : n);
/* A PvP entry's nickname of a seat ("first"/"second"): from the detail's host/guest, else from `players`. */
function pvpNick(e, seat) {
  if (e.host !== undefined && e.hostSeat) return shownNick(seat === e.hostSeat ? e.host : e.guest);
  const p = e.players || [];
  return shownNick((seat === "first" ? p[0] : p[1]) || "—");
}
/* A side of a game or series ("human"/"bot") in words; a catalogue id or a nickname as it is. */
const who = (e, v) => (v === null || v === undefined ? "—" : botKind(e) || e.kind === "pvp" ? String(v) : v === "human" ? A().player : v === "bot" ? A().bot : String(v));
const players = (e) => (e.players ? e.players.map((n) => (n === null ? "(" + A().waitingGuest + ")" : shownNick(n))).join(" – ") : "—");
const levelOrBots = (e) => (e.kind === "pvp" ? players(e) : e.level ? e.level : e.bots ? e.bots.join(" – ") : "—");
/* The seat of a match or PvP pass's `by` as a catalogue id or a nickname. */
const seatId = (e, by) => (e.kind === "pvp" ? pvpNick(e, by) : e.bots ? (by === "first" ? e.bots[0] : e.bots[1]) : by);
function endingText(e) {
  const parts = [A().state[e.state] || e.state];
  const r = e.result;
  if (r) {
    let end = A().ending[r.kind] || r.kind;
    if (r.kind === "stuck" || r.kind === "own-goal" || (e.kind === "pvp" && r.by)) end += " (" + (e.kind === "match" || e.kind === "pvp" ? seatId(e, r.by) : who(e, r.by)) + ")";
    parts.push(end);
  }
  if (e.winner !== null && e.winner !== undefined) parts.push(A().wins(who(e, e.winner)));
  return parts.join(" · ");
}
function scoreText(e) {
  if (!e.score) return "—";
  if (e.kind === "series") return A().player + " " + e.score.human + " : " + e.score.bot + " " + A().bot;
  if (e.kind === "match-series" && e.bots) return e.bots[0] + " " + e.score[0] + " : " + e.score[1] + " " + e.bots[1];
  return "—";
}
const seriesLine = (e) => (e.kind === "series"
  ? t().seriesScore(A().player, e.score.human, e.score.bot, A().bot)
  : t().seriesScore(e.bots[0], e.score[0], e.score[1], e.bots[1])) + (e.bestOf ? " · " + t().bestOf(e.bestOf) : "");

/* ---------- Texts and modes ---------- */
function renderTexts() {
  document.documentElement.lang = ui.lang;
  document.documentElement.setAttribute("data-theme", ui.theme);
  document.title = A().title;
  document.querySelectorAll("[data-i18n]").forEach((n) => {
    const v = lookup(n.getAttribute("data-i18n"));
    if (typeof v === "string") n.textContent = v;
  });
  document.querySelectorAll("[data-set-lang]").forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.setLang === ui.lang)));
  document.querySelectorAll("[data-set-theme]").forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.setTheme === ui.theme)));
  document.querySelectorAll("[data-speed]").forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.speed === speed)));
}

function renderAll() {
  renderTexts();
  syncTrainer();
  $("state-none").hidden = mode !== "none";
  $("state-refused").hidden = mode !== "refused";
  $("state-loading").hidden = mode !== "loading";
  $("admin-main").hidden = mode !== "main";
  $("btn-logout").hidden = mode === "none";
  if (mode === "refused") {
    $("refused-msg").textContent = refusedKey === "refused" ? A().refused : refusedKey === "noAdmin" ? A().noAdmin : t().warn[refusedKey] || t().warn.server;
    $("btn-retry").hidden = refusedKey !== "network" && refusedKey !== "server";
  }
  if (mode !== "main") return;
  renderVersion($("version-line"), config, t().version); // #411: under every tab
  $("memory-note").hidden = !session || session.dataDir !== false;
  $("hide-admin").checked = hideAdmin;
  const w = $("admin-warn");
  w.hidden = !warnKey;
  if (warnKey) $("admin-warn-msg").textContent = t().warn[warnKey] || t().accountWarn[warnKey] || t().warn.server;
  $("tab-list").setAttribute("aria-current", String(view === "list" || view === "review" ? "page" : false));
  $("tab-stats").setAttribute("aria-current", String(view === "stats" ? "page" : false));
  $("tab-accounts").setAttribute("aria-current", String(view === "accounts" ? "page" : false));
  $("tab-accounts").hidden = !accountsOn;
  $("hide-admin-box").hidden = view === "accounts";
  $("view-list").hidden = view !== "list";
  $("view-review").hidden = view !== "review";
  $("view-stats").hidden = view !== "stats";
  $("view-accounts").hidden = view !== "accounts";
  if (view === "list") renderList();
  else if (view === "review") renderReview();
  else if (view === "accounts") renderAccounts();
  else renderStats();
  renderReset();
  renderDelete();
  TV.render();
  document.body.dataset.busy = String(list.busy);
}

/* A failed admin request: 401 (and 404, no admin view) leave the main view. */
function failed(e, where) {
  if (e instanceof api.ApiError && e.status === 401) { mode = "refused"; refusedKey = "refused"; }
  else if (e instanceof api.ApiError && e.status === 404 && where === "session") { mode = "refused"; refusedKey = "noAdmin"; }
  else if (where === "session") { mode = "refused"; refusedKey = e instanceof api.ApiError && e.status === 0 ? "network" : "server"; }
  else warnKey = e instanceof api.ApiError && e.status === 0 ? "network" : e instanceof api.ApiError && e.status === 404 ? "lost" : "server";
  renderAll();
}

/* ---------- List ---------- */
function renderFilters() {
  const opt = (v, label, sel) => "<option value=\"" + esc(v) + "\"" + (v === sel ? " selected" : "") + ">" + esc(label) + "</option>";
  $("filter-kind").innerHTML = opt("", A().any, filters.kind) + KINDS.map((k) => opt(k, A().kind[k], filters.kind)).join("");
  $("filter-state").innerHTML = opt("", A().any, filters.state) + STATES.map((k) => opt(k, A().state[k], filters.state)).join("");
}

function renderList() {
  renderFilters();
  const c = A().col;
  $("entries-head").innerHTML = [c.kind, c.started, c.lastMove, c.size, c.bots, c.starter, c.state, c.moves, c.score, c.admin]
    .map((h) => "<th scope=\"col\">" + esc(h) + "</th>").join("");
  if (!list.loaded) { $("entries").innerHTML = "<tr><td colspan=\"10\" class=\"t-soft\">" + esc(A().loading) + "</td></tr>"; $("entries-shown").textContent = ""; $("btn-more").hidden = true; return; }
  if (!list.entries.length) $("entries").innerHTML = "<tr><td colspan=\"10\" class=\"t-soft\">" + esc(A().empty) + "</td></tr>";
  else $("entries").innerHTML = list.entries.map((e) => {
    const kind = A().kind[e.kind] || e.kind;
    return "<tr class=\"entry" + (e.admin ? " is-mine" : "") + "\" data-kind=\"" + esc(e.kind) + "\" data-id=\"" + esc(e.id) + "\" data-state=\"" + esc(e.state) + "\">" +
      "<td><button type=\"button\" class=\"open-entry\" data-kind=\"" + esc(e.kind) + "\" data-id=\"" + esc(e.id) + "\" aria-label=\"" + esc(A().openEntry(kind, fmtTime(e.startedAt))) + "\">" + esc(kind) + "</button>" +
        // E54 (H9): the account whose own history holds the entry, only when it has one.
        (e.account ? "<span class=\"entry-account\">" + esc(A().accountTag(e.account)) + "</span>" : "") +
        (e.guestAccount ? "<span class=\"entry-guest-account\">" + esc(A().guestAccountTag(e.guestAccount)) + "</span>" : "") +
        // E66 (#436): a tournament game carries {id, match}; an entry without the field renders as before.
        (tourOf(e) ? "<span class=\"entry-tournament\" title=\"" + esc(tourOf(e).id) + "\">" + esc(A().tournamentTag) + "</span>" : "") + "</td>" +
      "<td class=\"time\">" + esc(fmtTime(e.startedAt)) + "</td>" +
      "<td class=\"time\">" + esc(fmtTime(e.lastMoveAt)) + "</td>" +
      "<td class=\"nowrap\">" + esc(sizeText(e.size)) + "</td>" +
      "<td class=\"bot-id\">" + esc(levelOrBots(e)) + "</td>" +
      "<td>" + esc(who(e, e.starter)) + "</td>" +
      "<td class=\"state s-" + esc(e.state) + "\">" + esc(endingText(e)) + "</td>" +
      "<td class=\"num\">" + esc(e.moves) + "</td>" +
      "<td class=\"nowrap\">" + esc(scoreText(e)) + "</td>" +
      "<td>" + (e.admin ? "<span class=\"mine\">✓ " + esc(A().mine) + "</span>" : "") + "</td></tr>";
  }).join("");
  $("entries-shown").textContent = A().shown(list.entries.length, list.total);
  $("btn-more").hidden = list.entries.length >= list.total;
  $("btn-more").disabled = list.busy;
}

/* The list from the start (reset) or its next page of 100. */
async function loadList(reset) {
  const my = ++list.gen;
  if (reset) { list.entries = []; list.total = 0; list.loaded = false; }
  list.busy = true; warnKey = null;
  renderAll();
  try {
    const r = await api.adminEntries({ kind: filters.kind, state: filters.state, hideAdmin: hideAdmin ? 1 : undefined, offset: list.entries.length, limit: PAGE });
    if (my !== list.gen) return;
    list.entries = list.entries.concat(r.entries || []);
    list.total = r.total || 0; list.loaded = true; list.busy = false;
    renderAll();
  } catch (e) {
    if (my !== list.gen) return;
    list.busy = false; list.loaded = true;
    failed(e, "list");
  }
}

/* ---------- Review (read-only, E28 replay) ---------- */
/* The game or match on the board: the entry itself, or the picked item of a series. */
const shownItem = () => (review && review.detail ? (review.detail.items ? review.detail.items[review.index] || null : review.detail) : null);
const humanSeat = (g) => (g.human === "first" ? 0 : 1);
function viewPasses(item) {
  if (item.kind === "match" || item.kind === "pvp") return (item.passes || []).map((p) => ({ from: p.from, to: p.to, seat: p.by === "first" ? 0 : 1, move: p.move, bounce: p.bounce, opening: !!p.opening }));
  const h = humanSeat(item);
  return (item.passes || []).map((p) => ({ from: p.from, to: p.to, seat: p.by === "human" ? h : 1 - h, move: p.move, bounce: p.bounce }));
}
const flipOf = (item) => item.kind === "game" && item.human !== "first";
function movesOf(passes) {
  const out = [];
  passes.forEach((p) => { (out[p.move] = out[p.move] || []).push(p); });
  return out;
}
function dir(flip, from, to) { const k = flip ? -1 : 1; return (k * (to.x - from.x)) + "," + (k * (to.y - from.y)); }

/* Opens the shown item in replay, at its last recorded position (V6: an
 * unfinished entry opens where it stands). */
function openItem() {
  rp = null;
  const item = shownItem();
  if (!item) return;
  rp = Replay.create(item.kind + item.id, viewPasses(item), replayUnit);
  rpScroll = true;
}

async function loadReview(kind, id) {
  const my = { kind, id };
  stopReplay();
  review = { kind, id, detail: null, index: 0, loading: true };
  rp = null; warnKey = null; trainerOn = false;
  renderAll();
  try {
    const d = await api.adminEntry(kind, id);
    if (!review || review.kind !== my.kind || review.id !== my.id) return;
    review.detail = d; review.loading = false;
    review.index = d.items && d.items.length ? d.items.length - 1 : 0;
    openItem();
    renderAll();
  } catch (e) {
    if (!review || review.kind !== my.kind || review.id !== my.id) return;
    review.loading = false;
    failed(e, "review");
  }
}

function renderReview() {
  const s = t(), a = A();
  const d = review && review.detail;
  $("review-h").textContent = d ? (a.kind[d.kind] || d.kind) + " · " + levelOrBots(d) + " · " + sizeText(d.size) : review && review.loading ? a.loading : "";
  const score = $("review-score");
  score.hidden = !(d && d.score);
  if (d && d.score) {
    score.innerHTML = "<strong>" + esc(seriesLine(d)) + "</strong>";
    score.dataset.decided = String(d.winner !== null && d.winner !== undefined);
  }
  const picker = $("review-games");
  picker.hidden = !(d && d.items);
  if (d && d.items) {
    $("review-games-list").innerHTML = d.items.map((it, i) => "<button type=\"button\" class=\"chip game-pick\" data-game=\"" + i + "\" aria-pressed=\"" + (i === review.index) + "\">" +
      esc(a.gameN(i + 1) + (it.winner !== null && it.winner !== undefined ? " · " + who(it, it.winner) : " · " + (a.state[it.state] || it.state))) + "</button>").join(" ");
  }
  const item = shownItem();
  const grid = document.querySelector("#view-review .review-grid");
  grid.hidden = !item;
  if (!item) return;
  $("review-unfinished").hidden = item.state === "over";
  $("review-ending").textContent = endingText(item);
  const facts = [[a.facts.kind, a.kind[item.kind] || item.kind], [a.facts.started, fmtTime(item.startedAt)], [a.facts.lastMove, fmtTime(item.lastMoveAt)],
    [a.facts.size, sizeText(item.size)]];
  if (item.kind === "match") facts.push([a.facts.bots, (item.first || "") + " – " + (item.second || "")]);
  else if (item.kind === "pvp") {
    facts.push([a.facts.players, players(item)], [a.facts.host, shownNick(item.host) || "—"], [a.facts.guest, shownNick(item.guest) || "—"]);
    if (item.hostSeat) facts.push([a.facts.hostSeat, a.humanSeat[item.hostSeat] || item.hostSeat]);
  } else facts.push([a.facts.level, item.level], [a.facts.human, a.humanSeat[item.human] || item.human]);
  facts.push([a.facts.starter, who(item, item.starter)], [a.facts.state, endingText(item)], [a.facts.moves, item.moves], [a.facts.passes, (item.passes || []).length]);
  if (item.kind === "match") {
    facts.push([a.facts.seed, item.seed]);
    if (item.opening) facts.push([a.facts.opening, s.openingFact(item.opening)]);
  }
  facts.push([a.facts.admin, item.admin ? a.yes : a.no]);
  // E54 (H9): the player's account, set only for a game stored with the box ticked.
  const acct = item.account || (review.detail && review.detail.account) || null;
  facts.push([a.facts.account, acct || "—"]);
  // E54 (H14): a PvP game's guest seat is marked on its own.
  if (item.kind === "pvp") facts.push([a.facts.guestAccount, item.guestAccount || "—"]);
  // E66 (#436): the tournament of a tournament game, with its match number.
  const tour = tourOf(item) || tourOf(review.detail);
  if (tour) facts.push([a.facts.tournament, tour.id + " · #" + tour.match]);
  facts.push([a.facts.id, item.id]);
  $("review-facts").innerHTML = facts.map((f) => "<dt>" + esc(f[0]) + "</dt><dd>" + esc(f[1]) + "</dd>").join("");
  renderLegend(item);
  const cut = TV.syncCut();
  renderBoard(item, cut);
  renderMoves(item);
  renderReplay();
  $("eval-who").textContent = TV.key() ? A().trainer.winChance(whose(item)) : "";
}

function renderLegend(item) {
  const s = t(), a = A();
  const name = (seat) => (item.kind === "match" ? (seat === 0 ? item.first : item.second) : item.kind === "pvp" ? pvpNick(item, seat === 0 ? "first" : "second")
    : seat === humanSeat(item) ? a.player : a.bot + " · " + item.level);
  const op = (item.passes || []).some((p) => p.opening);
  $("review-legend").innerHTML = [0, 1].map((seat) => "<li><svg class=\"pen-sample\" data-pen=\"" + seat + "\" aria-hidden=\"true\"></svg><span><strong class=\"bot-id\">" +
    esc(name(seat)) + "</strong> — " + esc(s.penName[seat]) + ", " + esc(s.penLine[seat]) + "</span></li>").join("") +
    (op ? "<li><svg class=\"pen-sample\" data-pen=\"0\" data-dashed=\"1\" aria-hidden=\"true\"></svg><span>" + esc(s.openingLegend) + "</span></li>" : "");
  $("review-legend").querySelectorAll("svg[data-pen]").forEach((svg) => Board.penSample(svg, Number(svg.dataset.pen), 0, svg.dataset.dashed === "1"));
}

/* The board; `cut` >= 0 while the trainer's proposal stands in for a played move: the
 * position before that move shows. */
function renderBoard(item, cut = -1) {
  const s = t(), a = A(), flip = flipOf(item), size = item.size;
  const shownPs = rp ? Replay.shownPasses(rp) : [], all = rp ? rp.all : [];
  const passes = cut >= 0 ? shownPs.slice(0, cut) : shownPs;
  const ball = passes.length ? passes[passes.length - 1].to : startBall(item);
  const end = (!rp || Replay.atEnd(rp)) && cut < 0, r = item.result;
  let goalMark = null;
  if (end && r && (r.kind === "goal" || r.kind === "own-goal") && all.length) {
    const top = all[all.length - 1].to.y < 0;
    goalMark = top !== flip ? "top" : "bottom";
  }
  const twoSeats = item.kind === "match" || item.kind === "pvp";
  const hs = twoSeats ? 0 : humanSeat(item);
  const bv = flip ? { x: size.width - ball.x, y: size.length - ball.y } : ball;
  Board.draw($("board"), {
    size, flip, passes, ball,
    lastMove: passes.length ? passes[passes.length - 1].move : -1,
    animateFrom: ui.still ? -1 : animateFrom, dots: params.get("dots") === "1",
    padX: matchMedia("(max-width: 720px)").matches ? Board.num("board-pad-x-phone") : Board.num("board-pad-x"),
    targets: [], onMiss: null,
    labels: item.kind === "match" ? { top: s.goalFor(item.first), bottom: s.goalFor(item.second) }
      : item.kind === "pvp" ? { top: s.goalFor(pvpNick(item, "first")), bottom: s.goalFor(pvpNick(item, "second")) } : { top: a.goalPlayer, bottom: a.goalBot },
    labelSeats: twoSeats ? { top: 0, bottom: 1 } : { top: hs, bottom: 1 - hs },
    ariaLabel: s.boardLabel(sizeText(size), passes.length, bv.x, bv.y),
    goalMark, stuck: end && !!r && r.kind === "stuck"
  });
  animateFrom = -1;
}

/* The move list: every entry jumps to the position after that move (D16). With the trainer
 * on, each complete move has its verdict pill; "Analiza niedostępna" when the engine is down. */
function renderMoves(item) {
  const ol = $("moves"), s = t();
  const a = document.activeElement, refocus = a && a.classList && a.classList.contains("move-jump") && ol.contains(a) ? a.dataset.move : null;
  if (!rp || !rp.all.length) { ol.innerHTML = "<li class=\"empty\">" + esc(s.noMoves) + "</li>"; return; }
  const moves = movesOf(rp.all), cur = rp.cursor ? rp.all[rp.cursor - 1].move : -1, flip = flipOf(item);
  const ls = TV.listState(), pill = (m) => (ls.graded && !ls.down && m < ls.n ? TV.verdictHtml(m) : "");
  ol.innerHTML = (ls.down ? "<li class=\"trainer-off\">" + esc(s.trainer.unavailable) + "</li>" : "") + moves.map((ps, m) => {
    if (!ps) return "";
    const op = ps.some((p) => p.opening);
    const ds = ps.map((p) => dir(flip, p.from, p.to)), said = ds.map((d) => s.dirs[d]).join(", ") + (op ? " (" + s.opening + ")" : "");
    const cls = "p" + ps[0].seat + (op ? " is-opening" : "") + (m === cur ? " mark-last" : "") + (m > cur ? " is-later" : "");
    const arrows = ds.map((d, i) => (ps[i].opening ? "<span class=\"op\">" + ARROWS[d] + "</span>" : ARROWS[d])).join("");
    const tag = op ? "<span class=\"tag\" aria-hidden=\"true\">" + esc(s.opening) + "</span>" : "";
    return "<li class=\"" + cls + "\"" + (m === cur ? " aria-current=\"step\"" : "") + "><button type=\"button\" class=\"move-jump\" data-move=\"" + m +
      "\" aria-label=\"" + esc(s.jumpTo(m + 1) + ": " + said) + "\"><span class=\"n\">" + (m + 1) + ".</span><span class=\"arrows\">" + arrows + "</span>" + tag + "</button>" + pill(m) + "</li>";
  }).join("");
  // preventScroll: focusing must never scroll the window (the board would leave the screen).
  if (refocus !== null) { const b = ol.querySelector(".move-jump[data-move=\"" + refocus + "\"]"); if (b) b.focus({ preventScroll: true }); }
  if (rpScroll) {
    rpScroll = false;
    const c = ol.querySelector("[aria-current]");
    if (c) scrollListTo(c);
  }
}

/* Brings the current move into view inside the move list only (#369), as the player's review
 * does: scrollIntoView would also scroll the window and push the board up. Beside the board the
 * list scrolls on its own (admin.css › .review-grid .margin); on a phone nothing moves. */
function scrollListTo(c) {
  const box = $("margin");
  if (box.scrollHeight <= box.clientHeight) return;
  const r = c.getBoundingClientRect(), b = box.getBoundingClientRect(), gap = r.height;
  if (r.top < b.top) box.scrollTop -= b.top - r.top + gap;
  else if (r.bottom > b.bottom) box.scrollTop += r.bottom - b.bottom + gap;
}

function renderReplay() {
  const s = t();
  const n = rp ? rp.all.length : 0, c = rp ? rp.cursor : 0;
  const pos = rp ? Replay.position(rp) : { move: 0, moves: 0, pass: 0, passes: 0 };
  $("replay-pos").textContent = s.replayPos(pos.move, pos.moves, pos.pass, pos.passes);
  const set = (id, off, label) => { const b = $(id); b.disabled = off; b.setAttribute("aria-label", label); b.title = label; };
  set("rp-first", c === 0, s.replayBtn.first);
  set("rp-prev", c === 0, s.replayBtn.prev);
  set("rp-play", n === 0, rp && rp.playing ? s.replayBtn.pause : s.replayBtn.play);
  $("rp-play").setAttribute("aria-pressed", String(!!(rp && rp.playing)));
  set("rp-next", c === n, s.replayBtn.next);
  set("rp-last", c === n, s.replayBtn.last);
  document.querySelectorAll("[data-unit]").forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.unit === (rp ? rp.unit : replayUnit))));
  // The trainer switch (#407): with the engine served and WebAssembly, as for the player.
  $("rp-trainer-row").hidden = !TrainerView.engineOk(config);
  $("rp-trainer").setAttribute("aria-pressed", String(trainerOn));
}

function stopReplay() { if (rp && rp.playing) { rp.playing = false; rp.gen++; } }

function replayGo(cursor, animate) {
  if (!rp) return;
  cursor = Math.max(0, Math.min(rp.all.length, cursor));
  if (cursor !== rp.cursor) {
    TV.dropProposal(); // stepping to another move removes the trainer's proposal
    animateFrom = animate && cursor > rp.cursor ? rp.cursor : -1;
    // The verdict badge waits for the pen to draw the stepped passes (board.js › draw-in).
    const drawn = animateFrom >= 0 ? 60 + (cursor - animateFrom - 1) * motion("motion-pen-stagger") + motion("motion-pen") : 0;
    TV.afterStep(cursor, drawn);
    rp.cursor = cursor;
    rpScroll = true;
  }
  renderAll();
}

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

/* ⏯: forward by the chosen unit at the chosen speed; from the end it starts at the empty board. */
async function replayToggle() {
  if (!rp || !rp.all.length) return;
  if (rp.playing) { stopReplay(); renderAll(); return; }
  const me = rp, my = ++me.gen;
  if (Replay.atEnd(me)) { me.cursor = 0; rpScroll = true; }
  me.playing = true;
  renderAll();
  const live = () => rp === me && me.playing && me.gen === my && view === "review";
  while (live() && !Replay.atEnd(me)) {
    await sleep(SPEEDS[speed]);
    if (!live()) return;
    const from = me.cursor;
    replayGo(Replay.step(me, 1, me.unit), true);
    await sleep(Math.max(0, me.cursor - from - 1) * motion("motion-pen-stagger") + motion("motion-pen"));
  }
  if (rp === me && me.gen === my) { me.playing = false; renderAll(); }
}

/* ---------- The trainer (#407; web/trainer-view.js, shared with the player's review) ---------- */
/* The ball before any pass: where the first pass started, else the centre. */
function startBall(item) {
  const ps = item.passes || [];
  return ps.length ? ps[0].from : { x: item.size.width / 2, y: item.size.length / 2 };
}
/* The side the bar follows, named: the player of a game against a bot, else the side that
 * started (`first`), by nickname or bot id. */
const whose = (item) => (item.kind === "game" ? A().player : item.kind === "pvp" ? pvpNick(item, "first") : item.first || (item.bots && item.bots[0]) || "—");
/* The trainer the review wants, or null: the switch on, the engine usable, an item on the board. */
function trainerWant() {
  const item = mode === "main" && view === "review" && trainerOn && TrainerView.engineOk(config) && rp ? shownItem() : null;
  if (!item) return null;
  const bot = item.kind === "game";
  return {
    key: "a:" + review.kind + "/" + review.id + "/" + review.index, mode: "review", size: TrainerView.sizeName(item.size),
    passes: item.passes || [], over: TrainerView.boardOver(item.result),
    // A game against a bot: as its player sees it (the player's chance); the proposal on both sides'
    // moves, the player's and the bot's (#420). Person vs person and bot matches: the first seat's chance.
    seat: bot ? humanSeat(item) : 0, isHuman: bot ? (p) => p.by === "human" : () => true
  };
}
const syncTrainer = () => TV.sync(trainerWant());
/* The trainer's words for the review: the administrator is not a player, so the bar names whose
 * chance it shows, and the proposal's texts speak of the player, not of "you". */
let tvWords = { lang: null, who: null, s: null };
function trainerStrings() {
  const item = shownItem(), who = item ? whose(item) : "";
  if (tvWords.lang === ui.lang && tvWords.who === who) return tvWords.s;
  const s = t(), a = A().trainer;
  const tr = Object.assign({}, s.trainer, { winChance: a.winChance(who), bar: (p, d) => a.bar(who, p, d),
    // One wording for both sides' moves (#420, #421): the administrator is neither side.
    proposalSame: a.proposalSame, proposalSameOpp: a.proposalSame, proposalTitle: a.proposalTitle, proposalTitleOpp: a.proposalTitle,
    proposalLost: a.proposalLost, proposalLostOpp: a.proposalLost, proposalNoBetter: a.proposalNoBetter, proposalNoBetterOpp: a.proposalNoBetter,
    proofTitle: a.proofTitle });
  tvWords = { lang: ui.lang, who, s: Object.assign({}, s, { trainer: tr }) };
  return tvWords.s;
}
const TV = TrainerView.createTrainerView({
  t: trainerStrings,
  active: () => mode === "main" && view === "review" && !!shownItem(),
  reviewing: () => mode === "main" && view === "review",
  playing: () => false,
  rp: () => rp,
  shownCount: () => (rp ? rp.cursor : 0),
  startBall: () => startBall(shownItem()),
  flip: () => flipOf(shownItem()),
  canPass: () => false,
  busy: () => false,
  game: () => null,
  render: () => renderAll(),
  renderMoves: () => { const it = shownItem(); if (it && view === "review") renderMoves(it); },
  stopReplay: () => stopReplay()
});

/* ---------- Statistics ---------- */
async function loadStats() {
  const my = ++statsGen, want = hideAdmin;
  warnKey = null;
  try {
    const st = await api.adminStats({ hideAdmin: want ? 1 : undefined });
    if (my !== statsGen) return;
    stats = st; statsFor = want;
    renderAll();
  } catch (e) {
    if (my !== statsGen) return;
    failed(e, "stats");
  }
}

/* A table of labelled counts with a bar each, scaled to the largest. */
function barTable(title, rows, note) {
  const max = Math.max(1, ...rows.map((r) => (typeof r[1] === "number" ? r[1] : 0)));
  return "<section class=\"stats-block\"><table class=\"stats-table\"><caption class=\"t-heading\">" + esc(title) + "</caption><tbody>" +
    rows.map(([label, n, bar]) => "<tr><th scope=\"row\">" + esc(label) + "</th><td class=\"num\">" + esc(n === null || n === undefined ? A().stats.none : n) + "</td>" +
      "<td class=\"bar-cell\">" + (bar === false || typeof n !== "number" ? "" : "<span class=\"bar\" style=\"width:" + (100 * n / max).toFixed(1) + "%\"></span>") + "</td></tr>").join("") +
    "</tbody></table>" + (note ? "<p class=\"note\">" + esc(note) + "</p>" : "") + "</section>";
}

/* A column chart of counts in time (plain divs): one column per hour or day. */
function columns(id, rows, label) {
  const max = Math.max(1, ...rows.map((r) => r.games));
  const el = $(id);
  if (!rows.length) { el.innerHTML = "<p class=\"t-soft\">" + esc(A().stats.none) + "</p>"; return; }
  el.innerHTML = "<div class=\"cols\" role=\"list\">" + rows.map((r) => {
    const txt = A().stats.barLabel(label(r), r.games);
    return "<div class=\"col\" role=\"listitem\" title=\"" + esc(txt) + "\" aria-label=\"" + esc(txt) + "\"><span class=\"colbar" + (r.games ? "" : " zero") + "\" style=\"height:" + (100 * r.games / max).toFixed(1) + "%\"></span></div>";
  }).join("") + "</div><div class=\"axis\"><span>" + esc(label(rows[0])) + "</span><span class=\"max\">max " + esc(max) + "</span><span>" + esc(label(rows[rows.length - 1])) + "</span></div>";
}

function renderStats() {
  const a = A(), st = a.stats;
  if (!stats || statsFor !== hideAdmin) {
    $("stats-generated").textContent = a.loading;
    $("stats-grid").innerHTML = ""; $("stats-hour").innerHTML = ""; $("stats-day").innerHTML = "";
    return;
  }
  const S = stats, T = S.totals || {}, K = S.byKind || {}, E = S.endings || {}, M = S.averageMoves || {}, PE = S.pvpEndings || null;
  const avg = (v) => (v === null || v === undefined ? null : (Math.round(v * 10) / 10).toLocaleString(ui.lang === "pl" ? "pl-PL" : "en-GB"));
  $("stats-generated").textContent = st.generated(fmtTime(S.generatedAt));
  $("stats-grid").innerHTML =
    barTable(st.totalsH, [[st.totals.games, T.games, false], [st.totals.series, T.series, false], [st.totals.matches, T.matches, false],
      [st.totals.matchSeries, T.matchSeries, false], [st.totals.pvp, T.pvp, false], [st.browsers, S.browsers, false]], st.browsersNote) +
    barTable(st.byKindH, [[st.byKind.single, K.single], [st.byKind.inSeries, K.inSeries], [st.byKind.match, K.match], [st.byKind.pvp, K.pvp]]) +
    barTable(st.byLevelH, (S.byLevel || []).map((l) => [l.level, l.games])) +
    barTable(st.endingsH, ["humanWon", "botWon", "resign", "unfinished", "abandoned"].map((k) => [st.endings[k], E[k]]), st.abandonedNote(S.abandonAfterMinutes ?? 60)) +
    barTable(st.stuckH, ["human", "bot"].map((k) => [st.stuck[k], (S.stuck || {})[k]]), st.stuckNote) +
    (PE ? barTable(st.pvpEndingsH, ["won", "resign", "timeout", "inviteExpired", "unfinished", "abandoned"].map((k) => [st.pvpEndings[k], PE[k]]), st.pvpEndingsNote) : "") +
    barTable(st.averageH, [[st.average.game, avg(M.game), false], [st.average.match, avg(M.match), false], [st.average.pvp, avg(M.pvp), false]]);
  columns("stats-hour", S.perHour || [], (r) => String(r.hour).slice(11, 16));
  columns("stats-day", S.perDay || [], (r) => String(r.day));
}

/* ---------- Accounts (E53, S13, S14) ---------- */
function renderAccounts() {
  const a = A().accounts, c = a.col;
  $("accounts-head").innerHTML = [c.username, c.state, c.createdAt, c.lastSeenAt, c.sessions, c.storeGames, c.historyGames, c.historyOpens, a.requestCol, c.action]
    .map((h) => "<th scope=\"col\">" + esc(h) + "</th>").join("");
  renderRequests();
  if (!accts.loaded) { $("accounts").innerHTML = "<tr><td colspan=\"10\" class=\"t-soft\">" + esc(A().loading) + "</td></tr>"; return; }
  if (!accts.rows.length) { $("accounts").innerHTML = "<tr><td colspan=\"10\" class=\"t-soft\">" + esc(a.empty) + "</td></tr>"; return; }
  // #417: a waiting deletion request, "to decide" once it has waited 30 days
  const reqOf = (r) => (r.deleteRequest && typeof r.deleteRequest.requestedAt === "string" ? r.deleteRequest : null);
  const reqCell = (q) => !q ? "<td class=\"delete-request\" data-request=\"none\">" + esc(a.requestNone) + "</td>"
    : "<td class=\"delete-request\" data-request=\"" + (q.ready === true ? "ready" : "waiting") + "\">" +
      esc(q.ready === true ? a.requestReady(fmtTime(q.requestedAt)) : a.requestWaiting(fmtTime(q.requestedAt), fmtTime(q.readyAt))) + "</td>";
  const rejectBtn = (r) => !reqOf(r) ? "" : " <button type=\"button\" class=\"btn-doodle reject-delete\" data-username=\"" + esc(r.username) + "\" aria-label=\"" + esc(a.rejectLabel(r.username)) + "\"" + (rej.busy ? " disabled" : "") + ">" + esc(a.reject) + "</button>";
  const num = (v) => (typeof v === "number" ? v : "—");
  $("accounts").innerHTML = accts.rows.map((r) =>
    "<tr class=\"account-row\" data-username=\"" + esc(r.username) + "\">" +
    "<td class=\"bot-id\">" + esc(r.username) + "</td>" +
    "<td class=\"s-" + esc(r.state) + "\">" + esc(a.state[r.state] || r.state) + "</td>" +
    "<td class=\"time\">" + esc(fmtTime(r.createdAt)) + "</td>" +
    "<td class=\"time\">" + esc(fmtTime(r.lastSeenAt)) + "</td>" +
    "<td class=\"num\">" + esc(r.sessions) + "</td>" +
    // E54 (H10): the box, the account's own entries and how often it opened one.
    "<td class=\"store-games\">" + esc(r.storeGames === true ? A().yes : A().no) + "</td>" +
    "<td class=\"num history-games\">" + esc(num(r.historyGames)) + "</td>" +
    "<td class=\"num history-opens\">" + esc(num(r.historyOpens)) + "</td>" +
    reqCell(reqOf(r)) +
    "<td class=\"account-actions\"><button type=\"button\" class=\"btn-doodle reset-account\" data-username=\"" + esc(r.username) + "\" aria-label=\"" + esc(a.resetLabel(r.username)) + "\">" + esc(a.reset) + "</button>" +
    // #408: beside the reset, behind a confirmation
    " <button type=\"button\" class=\"btn-doodle delete-account\" data-username=\"" + esc(r.username) + "\" aria-label=\"" + esc(a.deleteLabel(r.username)) + "\">" + esc(a.delete) + "</button>" + rejectBtn(r) + "</td></tr>").join("");
  const note = del.done ? a.deleted(del.done) : rej.done ? a.rejected(rej.done) : rej.warn ? (rej.warn === "refused" ? A().refused : rej.warn === "gone" ? a.rejectGone : t().warn[rej.warn] || t().warn.server) : "";
  $("accounts-note").hidden = !note;
  $("accounts-note").textContent = note;
}
/* #417: the count of waiting requests and of those past 30 days, above the table. */
function renderRequests() {
  const a = A().accounts, qs = accts.loaded ? accts.rows.map((r) => r.deleteRequest).filter((q) => q && typeof q.requestedAt === "string") : [];
  const ready = qs.filter((q) => q.ready === true).length;
  $("accounts-requests").hidden = !qs.length;
  $("accounts-requests").textContent = qs.length ? a.requests(qs.length - ready, ready) : "";
}
/* #417: rejecting removes the request and leaves the account as it is. */
async function doReject(username) {
  if (rej.busy) return;
  Object.assign(rej, { busy: username, done: null, warn: null });
  del.done = null;
  renderAll();
  try {
    const r = await api.adminRejectDelete(username);
    Object.assign(rej, { busy: null, done: (r && r.username) || username });
    await loadAccounts();
  } catch (e) {
    rej.busy = null;
    rej.warn = !(e instanceof api.ApiError) ? "server" : e.status === 401 ? "refused" : e.status === 0 ? "network" : e.status === 404 ? "gone" : "server";
    if (rej.warn === "gone") await loadAccounts(); else renderAll();
  }
}
async function loadAccounts() {
  const my = ++accts.gen;
  warnKey = null;
  try {
    const r = await api.adminAccounts();
    if (my !== accts.gen) return;
    accts.rows = (r && r.accounts) || []; accts.loaded = true;
    renderAll();
  } catch (e) {
    if (my !== accts.gen) return;
    accts.loaded = true; accts.rows = [];
    // 404: the server has no accounts (any more), e.g. restarted without the flag.
    if (e instanceof api.ApiError && e.status === 404) { warnKey = "off"; renderAll(); } else failed(e, "accounts");
  }
}
/* The dialog: the confirmation, then the reset code (shown once). */
function renderReset() {
  const d = $("reset-dialog"), a = A().accounts;
  if (!reset.username) { if (d.open) d.close(); return; }
  const done = !!reset.result;
  $("reset-h").textContent = done ? a.codeH : a.confirmH;
  $("reset-ask").hidden = done;
  $("reset-done").hidden = !done;
  if (done) {
    $("reset-for").innerHTML = esc(a.codeFor(reset.result.username));
    $("reset-code").textContent = reset.result.resetCode;
    $("reset-until").textContent = a.codeUntil(fmtTime(reset.result.resetExpiresAt));
  } else {
    $("reset-text").innerHTML = esc(a.confirmText(reset.username));
    $("btn-reset-yes").disabled = reset.busy;
    $("btn-reset-yes").textContent = reset.busy ? a.resetting : a.confirmBtn;
    $("reset-warn").hidden = !reset.warn;
    if (reset.warn) $("reset-warn-msg").textContent = reset.warn === "refused" ? A().refused : t().warn[reset.warn] || t().warn.server;
  }
  if (!d.open) d.showModal();
}
function openReset(username) {
  Object.assign(reset, { username, busy: false, warn: null, result: null });
  renderAll();
  $("btn-reset-no").focus();
}
/* Closing forgets the reset code: it is shown once (S14). */
function closeReset() {
  const had = !!reset.result;
  Object.assign(reset, { username: null, busy: false, warn: null, result: null });
  $("reset-code").textContent = "";
  renderAll();
  if (had) loadAccounts();
}
async function doReset() {
  if (!reset.username || reset.busy || reset.result) return;
  reset.busy = true; reset.warn = null; renderAll();
  try {
    reset.result = await api.adminReset(reset.username);
    reset.busy = false;
    renderAll();
    $("btn-reset-close").focus();
  } catch (e) {
    reset.busy = false;
    reset.warn = e instanceof api.ApiError && e.status === 401 ? "refused" : e instanceof api.ApiError && e.status === 0 ? "network" : e instanceof api.ApiError && e.status === 404 ? "lost" : "server";
    renderAll();
  }
}

/* #408: the deletion's dialog: what goes, what stays, that it cannot be undone. */
function renderDelete() {
  const d = $("delete-dialog"), a = A().accounts;
  if (!del.username) { if (d.open) d.close(); return; }
  $("delete-text").textContent = a.deleteText(del.username);
  $("btn-delete-yes").disabled = del.busy;
  $("btn-delete-yes").textContent = del.busy ? a.deleting : a.deleteBtn;
  $("delete-warn").hidden = !del.warn;
  if (del.warn) $("delete-warn-msg").textContent = del.warn === "refused" ? A().refused : del.warn === "unreadable" ? a.unreadable : del.warn === "gone" ? a.gone : t().warn[del.warn] || t().warn.server;
  if (!d.open) d.showModal();
}
function openDelete(username) {
  Object.assign(del, { username, busy: false, warn: null, done: null });
  renderAll();
  $("btn-delete-no").focus();
}
function closeDelete() {
  const u = del.username;
  Object.assign(del, { username: null, busy: false, warn: null });
  renderAll();
  const b = u && document.querySelector(".delete-account[data-username=\"" + CSS.escape(u) + "\"]");
  if (b) b.focus();
}
async function doDelete() {
  if (!del.username || del.busy) return;
  del.busy = true; del.warn = null; renderAll();
  try {
    const r = await api.adminDeleteAccount(del.username);
    Object.assign(del, { username: null, busy: false, warn: null, done: (r && r.username) || del.username });
    renderAll();
    loadAccounts();
  } catch (e) {
    del.busy = false;
    del.warn = !(e instanceof api.ApiError) ? "server" : e.status === 401 ? "refused" : e.status === 0 ? "network" : e.status === 404 ? "gone" : e.status === 409 && e.code === "account-unreadable" ? "unreadable" : "server";
    renderAll();
  }
}

/* ---------- Routes ---------- */
function route() {
  if (mode !== "main") return;
  const h = (location.hash || "#list").slice(1);
  if (h === "accounts" && accountsOn) {
    stopReplay();
    view = "accounts"; accts.loaded = false;
    renderAll();
    loadAccounts();
    return;
  }
  const m = /^entry\/([a-z-]+)\/([A-Za-z0-9_-]+)$/.exec(h);
  if (m) {
    view = "review";
    if (!review || review.kind !== m[1] || review.id !== m[2]) loadReview(m[1], m[2]); else renderAll();
    return;
  }
  stopReplay();
  if (h === "stats") {
    view = "stats";
    renderAll();
    if (!stats || statsFor !== hideAdmin) loadStats();
    return;
  }
  view = "list";
  renderAll();
  if (!list.loaded && !list.busy) loadList(true);
}

async function start() {
  if (!api.adminToken()) { mode = "none"; renderAll(); return; }
  mode = "loading"; renderAll();
  // Accounts on? (Config `accounts`); without an answer the tab stays hidden.
  const cfg = api.getConfig().then((c) => { config = c; accountsOn = !!(c && c.accounts === true); }, () => { accountsOn = false; });
  try {
    session = await api.adminSession();
    await cfg;
    mode = "main";
    route();
  } catch (e) { failed(e, "session"); }
}

function logOut() {
  stopReplay();
  TV.close();
  api.clearAdminToken();
  location.assign("./");
}

/* ---------- Controls ---------- */
document.addEventListener("change", (e) => {
  const n = e.target;
  if (n.id === "hide-admin") {
    hideAdmin = n.checked;
    stats = null;
    loadList(true);
    if (view === "stats") loadStats();
  } else if (n.id === "filter-kind" || n.id === "filter-state") {
    filters[n.id === "filter-kind" ? "kind" : "state"] = n.value;
    loadList(true);
  }
});
document.addEventListener("click", (e) => {
  const b = e.target.closest("button");
  const row = !b && e.target.closest("tr.entry");
  if (row) { location.hash = "#entry/" + row.dataset.kind + "/" + row.dataset.id; return; }
  if (!b) return;
  if (b.dataset.setLang) { ui.lang = b.dataset.setLang; store("lang", ui.lang); renderAll(); }
  else if (b.dataset.setTheme) { ui.theme = b.dataset.setTheme; store("theme", ui.theme); renderAll(); }
  else if (b.id === "btn-logout" || b.id === "btn-logout-refused") logOut();
  else if (b.id === "btn-retry") start();
  else if (b.id === "btn-more") loadList(false);
  else if (b.classList.contains("open-entry")) location.hash = "#entry/" + b.dataset.kind + "/" + b.dataset.id;
  else if (b.classList.contains("game-pick") && review && review.detail) { stopReplay(); review.index = Number(b.dataset.game) || 0; openItem(); renderAll(); }
  else if (b.dataset.rp) replayAction(b.dataset.rp, e.shiftKey);
  else if (b.dataset.unit && rp) { replayUnit = rp.unit = b.dataset.unit === "pass" ? "pass" : "move"; store("replay-unit", replayUnit); renderAll(); }
  else if (b.classList.contains("move-jump") && rp) {
    stopReplay();
    // With the trainer on, selecting a move takes it to 1M first, past the device cap too.
    TV.deepen(Number(b.dataset.move));
    replayGo(Replay.endOfMove(rp.all, Number(b.dataset.move)), false);
  }
  else if (b.id === "rp-trainer" && view === "review") {
    // "Analiza gry" (#413): turning it on rewinds the game to the empty board, as ⏮ does,
    // and stops auto-play; turning it off keeps the position.
    trainerOn = !trainerOn;
    if (trainerOn && rp) { stopReplay(); if (rp.cursor !== 0) { replayGo(0, false); return; } }
    renderAll();
  }
  else if (b.id === "btn-proposal") TV.toggleProposal();
  else if (b.dataset.speed) { speed = b.dataset.speed; renderAll(); }
  else if (b.classList.contains("reset-account")) openReset(b.dataset.username);
  else if (b.id === "btn-reset-yes") doReset();
  else if (b.id === "btn-reset-no" || b.id === "btn-reset-close") closeReset();
  else if (b.classList.contains("delete-account")) { rej.done = null; rej.warn = null; openDelete(b.dataset.username); }
  else if (b.classList.contains("reject-delete")) doReject(b.dataset.username);
  else if (b.id === "btn-delete-yes") doDelete();
  else if (b.id === "btn-delete-no") closeDelete();
});
/* Escape closes the dialog as Cancel or Close does. */
$("reset-dialog").addEventListener("cancel", (e) => { e.preventDefault(); if (!reset.busy) closeReset(); });
$("delete-dialog").addEventListener("cancel", (e) => { e.preventDefault(); if (!del.busy) closeDelete(); });
const REPLAY_KEYS = { ArrowLeft: "prev", ArrowRight: "next", Home: "first", End: "last" };
document.addEventListener("keydown", (e) => {
  const act = REPLAY_KEYS[e.key];
  if (!act || !rp || view !== "review" || mode !== "main" || e.altKey || e.ctrlKey || e.metaKey) return;
  if (e.target && e.target.closest && e.target.closest("input, select, textarea, [contenteditable]")) return;
  e.preventDefault();
  replayAction(act, e.shiftKey);
});
let resizeTimer = null;
window.addEventListener("resize", () => {
  clearTimeout(resizeTimer);
  resizeTimer = setTimeout(() => { if (view === "review" && mode === "main") renderAll(); }, 150);
});
window.addEventListener("hashchange", route);

/* Links back to the game: the page's own folder (the server serves index.html there). */
document.querySelectorAll(".back-link:not([href])").forEach((a) => { a.href = "./"; });
start();
