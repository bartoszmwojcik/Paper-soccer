/* tournament.js — the tournament screens (E64–E66, spec 2026-12-30-tournament,
 * docs/api.md "Tournaments"). Only with accounts on (Config.accounts).
 *
 * - The front page, logged in: "Utwórz turniej" and "Moje turnieje" (GET
 *   /tournaments, those open or running); the account screen: "Minione turnieje"
 *   (ended or cancelled). Each item opens #t/<id>.
 * - #t/new: the title, the pitch, the length of a match, the period (presets or
 *   hours), the bots at public levels, "Gram też ja" with the name. Logged out it
 *   only asks to log in (nothing is created). After 201 the tournament's page shows
 *   the invitation link pageBase()#t/<id>.
 * - #t/<id>: the state, the time, the contestants, the table and the matches. While
 *   open: the sign-up (or the way to log in and come back here), the creator's start;
 *   running: the reader's matches with "Zagraj" / "Dołącz do gry" / "Graj dalej" /
 *   "Następna gra". Polled every 5 s while shown, open or running, and the tab visible.
 * - Play: POST …/play answers the game; a game against a bot opens #game/<id>, a game
 *   against a person #pvp/<id> (its seat stored by api.playMatch). The game's
 *   tournament {id, match} is kept in sessionStorage per game id, so its result screen
 *   offers "Wróć do turnieju" instead of a rematch, a new game or a takeback.
 *
 * The server is the only source of the rules, the pairing and the table: the page
 * shows what it sends. Names are always escaped. app.js owns the routes and the
 * screens; it calls the functions this module returns. */
import * as api from "./api.js";

const GAME_KEY = "paper-soccer.tournament-game.";   // sessionStorage: {id, match} of a game opened from a tournament
const RETURN_KEY = "paper-soccer.tournament-return"; // sessionStorage: the route to come back to after logging in
const POLL_MS = 5000;
const PRESETS = [24, 72, 168, 336];
const BEST_OF = [1, 3, 5];
const MAX_BOTS = 8;

function readSession(key) { try { return sessionStorage.getItem(key); } catch { return null; } }
function writeSession(key, v) { try { if (v === null) sessionStorage.removeItem(key); else sessionStorage.setItem(key, v); } catch { /* private mode: this page only */ } }

/** The tournament a game opened from a tournament belongs to: {id, match}, or null. */
export function gameContext(gameId) {
  try {
    const v = JSON.parse(readSession(GAME_KEY + gameId) || "null");
    return v && typeof v.id === "string" && v.id && Number.isInteger(v.match) ? v : null;
  } catch { return null; }
}
function keepGame(gameId, id, match) { writeSession(GAME_KEY + gameId, JSON.stringify({ id, match })); }

/* ctx: { $, t, esc, go, show, screen(), epoch(), config(), me(), accountReady(), pageBase(), copyText(text), fmtTime(iso), sizeLabel(size) } */
export function createTournaments(ctx) {
  const { $, esc } = ctx;
  const S = () => ctx.t().tour;
  const on = () => { const c = ctx.config(); return !!(c && c.accounts === true); };
  const form = { title: "", size: null, bestOf: 1, hours: 168, bots: [], play: true, name: null, busy: false, warn: null };
  const page = { id: null, data: null, state: "loading", warn: null, busy: null, net: false, copyNote: null, joinName: null, skew: 0, waitSaid: "" };
  const mine = { list: null, gen: 0, said: "" };
  let pollTimer = null;
  const html = new Map();
  /* innerHTML only when it changed, so a poll leaves focus and selection alone. */
  function setHtml(id, h) { if (html.get(id) === h && $(id).innerHTML !== "") return; html.set(id, h); $(id).innerHTML = h; }

  /* ---------- Words ---------- */
  function failure(e) {
    const w = S().warn;
    if (!(e instanceof api.ApiError)) return "server";
    if (e.status === 0) return "network";
    if (e.status === 400 && e.reason && w[e.reason]) return e.reason;
    if (e.status === 401) return "unauthorized";
    if (e.code && w[e.code]) return e.code;
    if (e.status === 404) return "gone";
    return "server";
  }
  const warnText = (k) => S().warn[k] || S().warn.server;
  const titleOf = (x) => (x && typeof x.title === "string" && x.title ? x.title : S().untitled);
  const levelOf = (id) => { const c = ctx.config(); return c ? c.levels.find((l) => l.id === id) : null; };
  const botName = (id) => { const l = levelOf(id); return l ? S().bot(l.rank) : String(id); };
  function nameOf(d, no) {
    const c = d.contestants.find((x) => x.no === no);
    if (!c) return "?";
    if (c.kind === "bot") return botName(c.level);
    if (c.deleted || c.name === null || c.name === undefined) return S().deleted;
    return String(c.name);
  }
  const serverNow = () => Date.now() + page.skew;

  /* ---------- Logging in and coming back (#429) ---------- */
  function askLogin(route) { writeSession(RETURN_KEY, route); ctx.go("account"); }
  /** The route that asked for the login, once (it is forgotten). */
  function takeReturn() { const r = readSession(RETURN_KEY); writeSession(RETURN_KEY, null); return r && /^t\/[A-Za-z0-9_-]+$/.test(r) ? r : null; }
  function dropReturn() { if (readSession(RETURN_KEY) !== null) writeSession(RETURN_KEY, null); }

  /* ---------- The session's tournaments (#428, #435) ---------- */
  async function loadMine() {
    const my = ++mine.gen;
    if (!on() || !ctx.me()) { mine.list = null; return; }
    try {
      const r = await api.tournaments();
      if (my !== mine.gen) return;
      mine.list = Array.isArray(r && r.tournaments) ? r.tournaments : [];
    } catch { if (my === mine.gen) mine.list = null; }
    if (my === mine.gen && (ctx.screen() === "start" || ctx.screen() === "account")) {
      const said = ctx.screen() === "start" ? (mine.list || []).filter((x) => x.state === "running" && Array.isArray(x.waiting) && x.waiting.length).map((x) => S().frontWaits(x.waiting) + ": " + titleOf(x)).join(". ") : "";
      if (said !== mine.said) { mine.said = said; $("tour-front-said").textContent = said; }
      ctx.render();
    }
    mineSchedule();
  }
  /* #442: while the start screen shows, the player has a running tournament and the tab is
   * visible, "Moje turnieje" is read again every 15 s, so who waits appears and goes by itself. */
  const MINE_POLL_MS = 15000;
  let mineTimer = null;
  function mineWanted() { return on() && !!ctx.me() && ctx.screen() === "start" && !document.hidden && (mine.list || []).some((x) => x.state === "running"); }
  function mineSchedule() {
    clearTimeout(mineTimer); mineTimer = null;
    if (mineWanted()) mineTimer = setTimeout(() => { mineTimer = null; if (mineWanted()) loadMine(); }, MINE_POLL_MS);
  }
  function forget() { mine.gen++; mine.list = null; html.clear(); }
  function itemHtml(x) {
    const s = S(), title = titleOf(x);
    const meta = [s.state[x.state] || x.state, s.people(Number(x.contestants) || 0)];
    if (x.state === "running" && x.endsAt) meta.push(s.endsOn(ctx.fmtTime(x.endsAt)));
    if ((x.state === "ended" || x.state === "cancelled") && x.endedAt) meta.push(s.endedOn(ctx.fmtTime(x.endedAt)));
    if (x.place !== null && x.place !== undefined && x.points !== null && x.points !== undefined) meta.push(s.placePoints(x.place, x.points));
    // #442: who waits for this reader in that tournament (names only, T14).
    const waits = x.state === "running" && Array.isArray(x.waiting) ? x.waiting.filter((n) => typeof n === "string" && n) : [];
    const w = waits.length ? s.frontWaits(waits) : "";
    return "<li class=\"tour-item\" data-id=\"" + esc(x.id) + "\" data-state=\"" + esc(x.state) + "\"" + (w ? " data-waits=\"you\"" : "") + "><a class=\"tour-open\" href=\"#t/" + esc(encodeURIComponent(x.id)) + "\" aria-label=\"" +
      esc(s.open(title) + ", " + (w ? w + ", " : "") + meta.join(", ")) + "\"><span class=\"ti-title\">" + esc(title) + "</span>" +
      (w ? "<span class=\"ti-wait\">⏳ " + esc(w) + "</span>" : "") + "<span class=\"ti-meta\">" + esc(meta.join(" · ")) + "</span></a></li>";
  }
  function renderFront() {
    const show = on() && !!ctx.me();
    $("tour-front").hidden = !show;
    if (!show) return;
    const list = (mine.list || []).filter((x) => x.state === "open" || x.state === "running");
    $("tour-mine-box").hidden = !list.length;
    setHtml("tour-mine", list.map(itemHtml).join(""));
  }
  function renderPast() {
    const show = on() && !!ctx.me();
    $("tour-past").hidden = !show;
    if (!show) return;
    const list = (mine.list || []).filter((x) => x.state === "ended" || x.state === "cancelled");
    $("tour-past-empty").hidden = !(mine.list && !list.length);
    $("tour-past-list").hidden = !list.length;
    setHtml("tour-past-list", list.map(itemHtml).join(""));
  }

  /* ---------- #t/new (#426) ---------- */
  function resetForm() {
    const c = ctx.config();
    Object.assign(form, { title: "", bestOf: 1, hours: 168, bots: [], play: true, name: null, busy: false, warn: null });
    form.size = c && c.sizes.length ? (c.sizes.some((z) => z.id === (c.defaults || {}).size) ? c.defaults.size : c.sizes[0].id) : null;
    $("tour-title").value = ""; $("tour-hours").value = String(form.hours); $("tour-play").checked = true; $("tour-name").value = "";
  }
  async function routeNew() {
    if (!on()) { history.replaceState(null, "", "#start"); ctx.show("start"); return; }
    const my = ctx.epoch();
    if (ctx.accountReady()) { await ctx.accountReady(); if (my !== ctx.epoch()) return; }
    if (!form.busy) resetForm();
    ctx.show("tour-new");
  }
  function chips(name, items, checked) {
    return items.map((it) => "<label class=\"choice\"><input type=\"radio\" name=\"" + name + "\" value=\"" + esc(it.v) + "\"" + (String(checked) === String(it.v) ? " checked" : "") + ">" +
      "<span class=\"face\"><span class=\"name\">" + esc(it.l) + "</span></span></label>").join("");
  }
  function renderNew() {
    const s = S(), c = ctx.config(), me = ctx.me();
    $("tour-new-login").hidden = !!me;
    $("tour-form").hidden = !me;
    if (!me || !c) return;
    if (form.name === null) form.name = me.username;
    const nm = $("tour-name");
    if (nm.value !== form.name && document.activeElement !== nm) nm.value = form.name;
    setHtml("tour-sizes", chips("tour-size", c.sizes.map((z) => ({ v: z.id, l: ctx.sizeLabel(z) })), form.size));
    setHtml("tour-bestof", chips("tour-bestof", BEST_OF.map((b) => ({ v: b, l: s.bestOf[b] })), form.bestOf));
    setHtml("tour-presets", chips("tour-preset", PRESETS.map((h) => ({ v: h, l: s.preset[h] })), PRESETS.includes(form.hours) ? form.hours : ""));
    const hrs = $("tour-hours");
    if (document.activeElement !== hrs && hrs.value !== String(form.hours)) hrs.value = Number.isFinite(form.hours) ? String(form.hours) : "";
    const levels = c.levels.slice().sort((a, b) => a.rank - b.rank);
    setHtml("tour-bots", form.bots.length ? form.bots.map((id, i) =>
      "<li class=\"tour-bot\"><label class=\"picker\"><span class=\"lbl\">" + esc(s.botN(i + 1)) + "</span><select data-bot=\"" + i + "\">" +
        levels.map((l) => "<option value=\"" + esc(l.id) + "\"" + (l.id === id ? " selected" : "") + ">" + esc(ctx.t().levelName(l.rank)) + "</option>").join("") + "</select></label>" +
        "<button type=\"button\" class=\"btn-doodle tour-bot-remove\" data-bot-remove=\"" + i + "\" aria-label=\"" + esc(s.removeBot(i + 1)) + "\">✕</button></li>").join("")
      : "<li class=\"t-soft tour-no-bots\">" + esc(s.noBots) + "</li>");
    $("btn-tour-add-bot").disabled = form.bots.length >= MAX_BOTS || form.busy;
    $("tour-play").checked = form.play;
    $("tour-name-box").hidden = !form.play;
    $("tour-name-hint").hidden = !form.play;
    $("btn-tour-make").disabled = form.busy;
    $("btn-tour-make").textContent = form.busy ? s.creating : s.createBtn;
    $("tour-new-warn").hidden = !form.warn;
    if (form.warn) $("tour-new-warn-msg").textContent = warnText(form.warn);
  }
  async function create() {
    if (form.busy || !ctx.me()) return;
    const body = { size: form.size, bestOf: form.bestOf, hours: form.hours, bots: form.bots.slice(), play: form.play };
    const title = form.title.trim();
    if (title) body.title = title;
    if (form.play) body.name = form.name === null ? ctx.me().username : form.name;
    form.busy = true; form.warn = null; ctx.render();
    try {
      const d = await api.newTournament(body);
      form.busy = false;
      if (d && d.id) {
        page.id = d.id; apply(d);
        loadMine();
        ctx.go("t/" + d.id);
        return;
      }
      form.warn = "server";
    } catch (e) {
      form.busy = false;
      form.warn = failure(e);
      if (form.warn === "gone") form.warn = "server";
    }
    ctx.render();
    const focus = { title: "tour-title", hours: "tour-hours", nickname: "tour-name" }[form.warn];
    if (focus && $(focus)) $(focus).focus();
  }

  /* ---------- #t/<id> (#427, #429–#434) ---------- */
  function apply(d) {
    page.data = d; page.state = "ready";
    if (d && d.now) { const n = Date.parse(d.now); if (!isNaN(n)) page.skew = n - Date.now(); }
  }
  async function routeTour(id) {
    if (!on()) { history.replaceState(null, "", "#start"); ctx.show("start"); return; }
    if (page.id !== id) Object.assign(page, { id, data: null, state: "loading", joinName: null });
    Object.assign(page, { warn: null, busy: null, net: false, copyNote: null });
    const my = ctx.epoch();
    ctx.show("tour");
    if (ctx.accountReady()) { await ctx.accountReady(); if (my !== ctx.epoch()) return; }
    await load(false);
  }
  async function load(quiet) {
    const id = page.id, my = ctx.epoch();
    try {
      const d = await api.getTournament(id);
      if (id !== page.id || my !== ctx.epoch()) return;
      apply(d); page.net = false;
    } catch (e) {
      if (id !== page.id || my !== ctx.epoch()) return;
      if (e instanceof api.ApiError && e.status === 404) { page.state = "gone"; page.data = null; }
      else if (quiet || page.data) page.net = true;
      else { page.state = "gone"; page.warn = failure(e); }
    }
    if (ctx.screen() === "tour") ctx.render();
    schedule();
  }
  const wantPoll = () => ctx.screen() === "tour" && !!page.data && (page.data.state === "open" || page.data.state === "running") && !document.hidden;
  function leave() { clearTimeout(pollTimer); pollTimer = null; }
  function schedule() {
    leave();
    if (wantPoll()) pollTimer = setTimeout(() => { pollTimer = null; if (!wantPoll()) return; if (page.busy) { schedule(); return; } load(true); }, POLL_MS);
  }
  function visible() {
    if (document.hidden) { leave(); clearTimeout(mineTimer); mineTimer = null; }
    else { if (wantPoll() && !pollTimer) load(true); if (mineWanted() && !mineTimer) loadMine(); }
  }

  const link = () => ctx.pageBase() + "#t/" + page.id;
  const youNo = (d) => (d.you && Number.isInteger(d.you.no) ? d.you.no : null);
  /* A match whose opponent opened its game and waits for the reader (#442). */
  const waitsFor = (m, me) => !m.result && !!m.live && m.live.kind === "pvp" && !!m.live.waiting && me !== null && m.live.by !== me && (m.a === me || m.b === me);
  function matchText(d, m, own) {
    const s = S(), me = youNo(d);
    if (m.result) return m.result.winner === null || m.result.winner === undefined ? s.result.zero : s.result.won(nameOf(d, m.result.winner));
    if (m.live && m.live.kind === "pvp" && m.live.waiting) {
      // In the reader's own list the wording is theirs: who waits for them, or that they wait.
      if (own && waitsFor(m, me)) return s.live.waitsForYou(nameOf(d, m.live.by));
      if (own && m.live.by === me) return s.live.youWait;
      return s.live.waiting(nameOf(d, m.live.by));
    }
    if (m.live) return s.live[m.live.kind] || s.live.game;
    return s.result.none;
  }
  function matchRow(d, m, withButton) {
    const s = S(), me = youNo(d);
    const a = nameOf(d, m.a), b = nameOf(d, m.b);
    const sc = Array.isArray(m.score) ? m.score : [0, 0];
    const tag = (no, n) => "<span class=\"tm-name" + (no === me ? " is-you" : "") + "\">" + esc(n) + "</span>";
    let btn = "";
    if (withButton && !m.result) {
      const label = !m.live ? (Array.isArray(m.wins) && m.wins.length ? s.nextGame : s.play) : m.live.waiting && m.live.by !== me ? s.join : s.cont;
      const closed = d.state !== "running" || (d.endsAt && Date.parse(d.endsAt) <= serverNow());
      btn = "<button type=\"button\" class=\"btn-doodle tm-play\" data-tour-play=\"" + m.no + "\"" + (page.busy || closed ? " disabled" : "") + ">" +
        esc(page.busy === "play" + m.no ? s.opening : label) + "</button>";
    }
    const waits = withButton && waitsFor(m, me);
    return "<li class=\"tour-match\" data-no=\"" + m.no + "\" data-result=\"" + (m.result ? "decided" : m.live ? "live" : "none") + "\"" + (waits ? " data-waits=\"you\"" : "") + ">" +
      (waits ? "<span class=\"tm-wait\">⏳ " + esc(s.waitMark) + "</span>" : "") +
      "<span class=\"tm-pair\">" + tag(m.a, a) + " – " + tag(m.b, b) + "</span>" +
      (d.bestOf > 1 || m.result || (Array.isArray(m.wins) && m.wins.length) ? "<span class=\"tm-score\">" + esc(sc[0] + " : " + sc[1]) + "</span>" : "") +
      "<span class=\"tm-state\">" + esc(matchText(d, m, withButton)) + "</span>" + btn + "</li>";
  }
  function renderTour() {
    const s = S(), d = page.data, me = ctx.me();
    const parts = ["tour-invite", "tour-signup", "tour-start", "tour-mine-matches", "tour-table-part", "tour-people-part", "tour-matches-part"];
    $("tour-net").hidden = !page.net;
    $("tour-net").textContent = page.net ? ctx.t().netLost : "";
    $("tour-warn").hidden = !page.warn || page.state === "gone";
    if (page.warn) $("tour-warn-msg").textContent = warnText(page.warn);
    if (page.state !== "ready" || !d) {
      $("tour-h").textContent = page.state === "gone" ? s.goneH : s.loading;
      $("tour-status").textContent = page.state === "gone" ? (page.warn && page.warn !== "gone" ? warnText(page.warn) : s.goneText) : "";
      $("tour-facts").innerHTML = ""; html.delete("tour-facts");
      parts.forEach((id) => { $(id).hidden = true; });
      return;
    }
    $("tour-h").textContent = titleOf(d);
    const no = youNo(d), creator = !!(d.you && d.you.creator), contestant = no !== null;
    // The line under the title: what this reader can do now, in words.
    let status = "";
    if (d.state === "cancelled") status = s.cancelledText;
    else if (d.state === "ended") status = s.endedText;
    else if (d.state === "open" && contestant) status = s.signedUp;
    else if (d.state === "running" && !contestant) status = s.closed;
    $("tour-status").textContent = status;
    // The facts: state, pitch, match length, period, and its times.
    const f = s.facts, facts = [[f.state, s.state[d.state] || d.state], [f.size, d.size ? ctx.sizeLabel(d.size) : "—"], [f.match, s.bestOf[d.bestOf] || String(d.bestOf)], [f.period, s.hours(Number(d.hours) || 0)]];
    if (d.startedAt) facts.push([f.startedAt, ctx.fmtTime(d.startedAt)]);
    if (d.endsAt && d.state === "running") {
      const left = Math.floor((Date.parse(d.endsAt) - serverNow()) / 1000);
      facts.push([f.endsAt, ctx.fmtTime(d.endsAt)], [f.left, left > 0 ? s.leftText(left) : s.over]);
    }
    if (d.endedAt) facts.push([f.endedAt, ctx.fmtTime(d.endedAt)]);
    setHtml("tour-facts", facts.map((x) => "<div><dt>" + esc(x[0]) + "</dt><dd>" + esc(x[1]) + "</dd></div>").join(""));
    // The invitation link (#427): the creator, while the sign-up is open.
    $("tour-invite").hidden = !(d.state === "open" && creator);
    $("tour-link").textContent = link();
    $("tour-copy-note").hidden = !page.copyNote;
    $("tour-copy-note").textContent = page.copyNote ? s[page.copyNote] : "";
    // The sign-up (#429): open, not a contestant yet. Logged out: log in or create an account, then back here.
    const signup = d.state === "open" && !contestant;
    $("tour-signup").hidden = !signup;
    $("tour-signup-form").hidden = !me;
    $("tour-signup-login").hidden = !!me;
    if (signup && me) {
      if (page.joinName === null) page.joinName = me.username;
      const nm = $("tour-join-name");
      if (nm.value !== page.joinName && document.activeElement !== nm) nm.value = page.joinName;
      $("btn-tour-join").disabled = !!page.busy;
      $("btn-tour-join").textContent = page.busy === "join" ? s.signingUp : s.signUpBtn;
    }
    // The start (#430): the creator, while open.
    $("tour-start").hidden = !(d.state === "open" && creator);
    $("btn-tour-start").disabled = !!page.busy;
    $("btn-tour-start").textContent = page.busy === "start" ? s.starting : s.startBtn;
    // The reader's matches (#431–#433).
    // #442: still to play first (those whose opponent waits for the reader at the top), then the decided ones.
    const own = contestant && d.state === "running" ? d.matches.filter((m) => m.a === no || m.b === no) : [];
    const todo = own.filter((m) => !m.result), done = own.filter((m) => !!m.result);
    todo.sort((x, y) => Number(waitsFor(y, no)) - Number(waitsFor(x, no)));
    $("tour-mine-matches").hidden = !own.length;
    $("tour-your-todo-h").textContent = s.todoH(todo.length);
    $("tour-your-none").hidden = !!todo.length || !own.length;
    $("tour-your-none").textContent = s.nothingLeft;
    $("tour-your").hidden = !todo.length;
    setHtml("tour-your", todo.map((m) => matchRow(d, m, true)).join(""));
    $("tour-your-done-h").hidden = $("tour-your-done").hidden = !done.length;
    $("tour-your-done-h").textContent = s.doneH(done.length);
    setHtml("tour-your-done", done.map((m) => matchRow(d, m, true)).join(""));
    // A screen reader hears once that someone waits, not at every refresh.
    const waiting = todo.filter((m) => waitsFor(m, no)).map((m) => nameOf(d, m.live.by));
    const said = waiting.length ? s.waitsSaid(waiting) : "";
    if (said !== page.waitSaid) { page.waitSaid = said; $("tour-wait-said").textContent = said; }
    // The table (#434): place, name, points, played, left.
    const table = Array.isArray(d.table) ? d.table : [];
    $("tour-table-part").hidden = !table.length;
    const c = s.col;
    setHtml("tour-table", table.length ? "<thead><tr>" + [c.place, c.name, c.points, c.played, c.left].map((h, i) => "<th scope=\"col\"" + (i === 1 ? "" : " class=\"num\"") + ">" + esc(h) + "</th>").join("") + "</tr></thead><tbody>" +
      table.map((r) => "<tr" + (r.no === no ? " class=\"is-you\"" : "") + " data-no=\"" + r.no + "\"><td class=\"num\">" + esc(r.place) + "</td><td>" + esc(nameOf(d, r.no)) + (r.no === no ? " <span class=\"t-soft\">(" + esc(s.you) + ")</span>" : "") +
        "</td><td class=\"num\">" + esc(r.points) + "</td><td class=\"num\">" + esc(r.played) + "</td><td class=\"num\">" + esc(r.left) + "</td></tr>").join("") + "</tbody>" : "");
    // The contestants, in sign-up order.
    $("tour-people-part").hidden = false;
    setHtml("tour-people", d.contestants.map((x) => {
      const tags = [];
      if (x.no === no) tags.push(s.you);
      if (creator && x.no === no) tags.push(s.creator);
      return "<li data-no=\"" + x.no + "\" data-kind=\"" + esc(x.kind) + "\"" + (x.deleted ? " data-deleted=\"true\"" : "") + ">" + esc(nameOf(d, x.no)) +
        (tags.length ? " <span class=\"t-soft\">(" + esc(tags.join(", ")) + ")</span>" : "") + "</li>";
    }).join(""));
    // Every match, with its score and result.
    // #442: while running, the unplayed pairs first with their number; an ended tournament keeps the pairing order.
    $("tour-matches-part").hidden = !d.matches.length;
    const running = d.state === "running", left = running ? d.matches.filter((m) => !m.result) : [];
    $("tour-matches-todo").hidden = !running;
    $("tour-matches-todo").textContent = running ? s.unplayed(left.length) : "";
    const ordered = running ? left.concat(d.matches.filter((m) => !!m.result)) : d.matches;
    setHtml("tour-matches", ordered.map((m) => matchRow(d, m, false)).join(""));
  }

  async function act(kind, fn) {
    if (page.busy || !page.data) return;
    page.busy = kind; page.warn = null; ctx.render();
    const id = page.id, my = ctx.epoch();
    try {
      const r = await fn(id);
      page.busy = null;
      if (id !== page.id || my !== ctx.epoch()) return null;
      return r;
    } catch (e) {
      page.busy = null;
      if (id !== page.id || my !== ctx.epoch()) return null;
      page.warn = failure(e);
      if (page.warn === "gone") { page.state = "gone"; page.data = null; page.warn = null; }
      ctx.render();
      // The refusal may be stale: read the tournament again so the page shows what is true now.
      if (page.state !== "gone") load(true);
      return null;
    }
  }
  async function join() {
    const name = page.joinName === null ? (ctx.me() ? ctx.me().username : "") : page.joinName;
    const d = await act("join", (id) => api.joinTournament(id, name));
    if (!d) { if (page.warn === "nickname") $("tour-join-name").focus(); return; }
    apply(d); loadMine(); ctx.render(); schedule();
  }
  async function start() {
    const d = await act("start", (id) => api.startTournament(id));
    if (!d) return;
    apply(d); loadMine(); ctx.render(); schedule();
  }
  async function play(no) {
    const r = await act("play" + no, (id) => api.playMatch(id, no));
    if (!r) return;
    if (r.tournament) apply(r.tournament);
    const g = r.game;
    if (!g || !g.id) { page.warn = "server"; ctx.render(); return; }
    keepGame(g.id, page.id, no);
    ctx.go((g.kind === "pvp" ? "pvp/" : "game/") + g.id);
  }
  async function copy() {
    const ok = await ctx.copyText(link());
    if (!ok) { try { const r = document.createRange(); r.selectNodeContents($("tour-link")); const sel = getSelection(); sel.removeAllRanges(); sel.addRange(r); } catch { /* nothing to select */ } }
    page.copyNote = ok ? "copied" : "copyFailed";
    ctx.render();
  }

  /* ---------- Controls (app.js forwards its events) ---------- */
  function click(b) {
    if (b.dataset.tourPlay !== undefined) { play(Number(b.dataset.tourPlay)); return true; }
    if (b.dataset.botRemove !== undefined) { form.bots.splice(Number(b.dataset.botRemove), 1); ctx.render(); $("btn-tour-add-bot").focus(); return true; }
    switch (b.id) {
      case "btn-tour-add-bot": {
        const c = ctx.config();
        if (c && form.bots.length < MAX_BOTS) { const levels = c.levels.slice().sort((x, y) => x.rank - y.rank); form.bots.push(levels[0].id); ctx.render(); }
        const sel = document.querySelector("#tour-bots select[data-bot=\"" + (form.bots.length - 1) + "\"]");
        if (sel) sel.focus();
        return true;
      }
      case "btn-tour-join": join(); return true;
      case "btn-tour-start": start(); return true;
      case "btn-tour-copy": copy(); return true;
      case "btn-tour-login": case "btn-tour-account": askLogin("t/" + page.id); return true;
      case "btn-tour-new-login": case "btn-tour-new-account": askLogin("t/new"); return true;
      default: return false;
    }
  }
  function input(el) {
    if (el.id === "tour-title") form.title = el.value;
    else if (el.id === "tour-name") form.name = el.value;
    else if (el.id === "tour-join-name") page.joinName = el.value;
    else if (el.id === "tour-hours") {
      form.hours = el.value.trim() === "" ? NaN : Number(el.value);
      document.querySelectorAll("input[name=tour-preset]").forEach((r) => { r.checked = Number(r.value) === form.hours; });
    } else return false;
    return true;
  }
  function change(el) {
    if (el.name === "tour-size") form.size = el.value;
    else if (el.name === "tour-bestof") form.bestOf = Number(el.value) || 1;
    else if (el.name === "tour-preset") { form.hours = Number(el.value); $("tour-hours").value = el.value; }
    else if (el.id === "tour-play") { form.play = el.checked; ctx.render(); }
    else if (el.dataset && el.dataset.bot !== undefined) form.bots[Number(el.dataset.bot)] = el.value;
    else return false;
    return true;
  }

  return {
    routeNew, routeTour, renderNew, renderTour, renderFront, renderPast, loadMine, forget, leave, visible,
    takeReturn, dropReturn, create, click, input, change,
    /** The tournament {id, match} of a game (by id) opened from one, or null. */
    contextOf: gameContext
  };
}
