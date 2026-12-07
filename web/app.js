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
 * Routes (location.hash): #start, #game/<id>, #result/<id>, #match/<id>.
 * `#admin=<token>` (admin view, C1) stores the token, drops the hash and opens
 * admin.html; with a stored token the start screen shows a small Admin link (C3).
 * Query: ?lang=pl|en &theme=light|dark &dots=1 &still=1 (no pen animation, no pauses).
 * Theme, language and the dots setting are remembered in localStorage.
 */
import * as api from "./api.js";
import * as Board from "./board.js";
import * as Replay from "./replay.js";
import { STR } from "./strings.js";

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
  dots: params.has("dots") ? params.get("dots") === "1" : stored("dots") === "1",
  still: params.get("still") === "1"
};

/* ---------- State ---------- */
let config = null;                 // GET /api/v1/config
const setup = { size: null, level: null, first: null, bestOf: 1, mFirst: null, mSecond: null, mSize: null, mBestOf: 1, mSeed: "" };
const BEST_OF = [1, 3, 5];
let game = null;                   // the last Game the server sent
let shown = null;                  // what the board shows: {passes, turn} — lags behind `game` while drawing
/* How long a pass request may take before the bot-thinking indicator shows. */
const THINKING_AFTER_MS = 350;
let busy = false;                  // a request is out or the bot's passes are being drawn
let warnKey = null, startWarn = null;
let screen = "start", epoch = 0, animateFrom = -1;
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
/* The ball of the shown position; before any pass it is where the first pass
 * started (the centre, R01), not where the game ended. */
function shownBall() {
  if (shown.passes.length) return shown.passes[shown.passes.length - 1].to;
  const src = screen === "match" ? match : game;
  return src.passes.length ? src.passes[0].from : src.ball;
}
/* The final position shows (no replay, or replay at its end): only then the goal
 * or stuck mark and the result card (D16). */
const atFinal = () => !rp || Replay.atEnd(rp);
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
    const v = s[n.getAttribute("data-i18n")];
    if (typeof v === "string") n.textContent = v;
  });
  document.querySelectorAll("[data-set-lang]").forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.setLang === ui.lang)));
  document.querySelectorAll("[data-set-theme]").forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.setTheme === ui.theme)));
  $("opt-dots").checked = ui.dots;
  document.querySelectorAll("[data-speed]").forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.speed === speed)));
  $("subtitle").textContent = screen === "match" && match ? s.subMatch(match.first, match.second, sizeLabel(match.size))
    : screen === "start" || !game ? s.subStart : s.subGame(botLabel(game.level), sizeLabel(game.size));
  renderSeriesBar();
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

function renderStart() {
  const s = t();
  const sw = $("start-warn");
  if (startWarn) { $("start-warn-msg").textContent = s.warn[startWarn] || s.warn.server; sw.hidden = false; } else sw.hidden = true;
  $("btn-retry").hidden = !!config;
  $("admin-entry").hidden = !api.adminToken();
  $("btn-start").disabled = !config || busy;
  $("btn-start").textContent = busy ? s.starting : s.startGame;
  if (!config) { $("sizes").innerHTML = "<p class=\"t-soft\">" + esc(s.loading) + "</p>"; $("levels").innerHTML = ""; return; }
  $("sizes").innerHTML = config.sizes.map((z) =>
    "<label class=\"choice\"><input type=\"radio\" name=\"size\" value=\"" + esc(z.id) + "\"" + (setup.size === z.id ? " checked" : "") + ">" +
    "<span class=\"face\"><svg class=\"thumb\" data-thumb=\"" + esc(z.id) + "\" aria-hidden=\"true\"></svg><span class=\"name\">" + esc(sizeLabel(z)) +
    "</span><span class=\"hint\">" + esc(z.length > z.width ? s.sizeLong : s.sizeSquare) + "</span></span></label>").join("");
  config.sizes.forEach((z) => Board.draw(document.querySelector("svg[data-thumb=\"" + z.id + "\"]"), { size: z, passes: [], compact: true, wobble: 0.6 }));
  const levels = config.levels.slice().sort((a, b) => a.rank - b.rank);
  $("levels").innerHTML = levels.map((l) =>
    "<label class=\"choice wide\"><input type=\"radio\" name=\"level\" value=\"" + esc(l.id) + "\"" + (setup.level === l.id ? " checked" : "") + ">" +
    "<span class=\"face\"><span class=\"name\">" + esc(s.levelName(l.rank)) + "</span><span class=\"hint\">" + esc(s.levelHint(l)) + "</span></span></label>").join("");
  const first = document.querySelector("input[name=first][value=\"" + setup.first + "\"]");
  if (first) first.checked = true;
  const bo = document.querySelector("input[name=bestof][value=\"" + setup.bestOf + "\"]");
  if (bo) bo.checked = true;
  // A series draws who starts (SR3), so the choice hides (C1).
  $("first-choice").hidden = setup.bestOf > 1;
  $("series-note").hidden = setup.bestOf === 1;
  renderCreator();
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
  const flip = screen !== "match" && game.human !== "first";
  ol.innerHTML = moves.map((ps, m) => {
    if (!ps) return "";
    // A random opening pass (a bot series, E05) is underlined dashed and the move is labelled.
    const op = ps.some((p) => p.opening);
    const ds = ps.map((p) => dir(flip, p.from, p.to)), said = ds.map((d) => s.dirs[d]).join(", ") + (op ? " (" + s.opening + ")" : "");
    const cls = "p" + ps[0].seat + (op ? " is-opening" : "") + (m === cur ? " mark-last" : "") + (rp && m > cur ? " is-later" : "");
    const n = "<span class=\"n\">" + (m + 1) + ".</span>";
    const arrows = ds.map((d, i) => (ps[i].opening ? "<span class=\"op\">" + ARROWS[d] + "</span>" : ARROWS[d])).join("");
    const tag = op ? "<span class=\"tag\" aria-hidden=\"true\">" + esc(s.opening) + "</span>" : "";
    if (!rp) return "<li class=\"" + cls + "\">" + n + "<span class=\"arrows\" aria-label=\"" + esc(said) + "\">" + arrows + "</span>" + tag + "</li>";
    return "<li class=\"" + cls + "\"" + (m === cur ? " aria-current=\"step\"" : "") + "><button type=\"button\" class=\"move-jump\" data-move=\"" + m +
      "\" aria-label=\"" + esc(s.jumpTo(m + 1) + ": " + said) + "\">" + n + "<span class=\"arrows\">" + arrows + "</span>" + tag + "</button></li>";
  }).join("");
  if (rp && refocus !== null) { const b = ol.querySelector(".move-jump[data-move=\"" + refocus + "\"]"); if (b) b.focus(); }
  if (rp && rpScroll) {
    rpScroll = false;
    const c = ol.querySelector("[aria-current]");
    // On a phone the list is under the board: scrolling to it would hide the board.
    if (c && !matchMedia("(max-width: 720px)").matches) c.scrollIntoView({ block: "nearest" });
  }
}

function humanCanPass() { return screen === "game" && !busy && !game.result && game.turn === "human"; }

function renderBoard() {
  const s = t(), g = game, L = g.size.length, flip = g.human !== "first";
  const ball = shownBall(), passes = shown.passes;
  let goalMark = null;
  if (screen === "result" && g.result && atFinal() && (g.result.kind === "goal" || g.result.kind === "own-goal")) {
    const top = g.ball.y < 0;
    goalMark = (top !== flip) ? "top" : "bottom";
  }
  const bv = flip ? { x: g.size.width - ball.x, y: L - ball.y } : ball;
  Board.draw($("board"), {
    size: g.size, flip, passes, ball,
    lastMove: passes.length ? passes[passes.length - 1].move : -1,
    animateFrom: ui.still ? -1 : animateFrom, dots: ui.dots,
    padX: matchMedia("(max-width: 720px)").matches ? Board.num("board-pad-x-phone") : Board.num("board-pad-x"),
    targets: humanCanPass() ? g.legal : [], targetSeat: humanSeat(g),
    onTarget: humanPass, onMiss: screen === "game" ? missTap : null,
    labels: { top: s.goalTopYou, bottom: s.goalTopBot },
    dirName: (dx, dy, goal) => s.passTo(s.dirs[dx + "," + dy], goal),
    ariaLabel: s.boardLabel(sizeLabel(g.size), passes.length, bv.x, bv.y),
    goalMark, stuck: screen === "result" && !!g.result && atFinal() && g.result.kind === "stuck"
  });
  animateFrom = -1;
}

function lastMoveText(m) {
  const s = t();
  if (m < 0) return esc(s.startHint) + badge("R01");
  const ps = movesOf(shown.passes)[m];
  if (!ps || !ps.length) return esc(s.startHint);
  const bounces = ps.filter((p) => p.bounce).length;
  const txt = ps[0].seat === humanSeat(game) ? s.youPlayed(ps.length, bounces) : s.lastMove(s.botName, ps.length, bounces);
  return esc(txt) + (bounces ? badge("R03") : "");
}

function renderGame() {
  const s = t(), g = game, me = humanSeat(g), botSeat = 1 - me;
  const passes = shown.passes, last = passes.length ? passes[passes.length - 1] : null;
  if (shown.turn === "bot") {
    $("turn").innerHTML = esc(s.turnBot) + penWord(botSeat) + "<span class=\"thinking\" aria-hidden=\"true\"><i></i><i></i><i></i></span>";
    const botDrawing = last && last.seat === botSeat;
    $("explain").innerHTML = !passes.length ? esc(s.botStart) : botDrawing ? lastMoveText(last.move - 1) : esc(s.botThinking);
  } else {
    const again = !!(last && last.seat === me && last.bounce);
    $("turn").innerHTML = esc(again ? s.turnAgain : s.turnYou) + penWord(me);
    if (again) $("explain").innerHTML = esc(s.bounceHint) + badge("R03");
    else $("explain").innerHTML = lastMoveText(last ? last.move : -1);
  }
  const w = $("warn");
  if (warnKey) {
    $("warn-msg").innerHTML = esc(s.warn[warnKey] || s.warn.server) + (WARN_RULE[warnKey] ? badge(WARN_RULE[warnKey]) : "");
    w.hidden = false;
  } else w.hidden = true;
  $("legend").innerHTML = legendHtml(g);
  drawSamples($("legend"));
  $("btn-resign").disabled = busy || !!g.result;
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
  $("btn-again").hidden = inSeries;
  $("btn-change").hidden = inSeries;
  $("btn-next-game").hidden = !goesOn;
  $("btn-next-game").disabled = busy;
  $("btn-new-game").hidden = !inSeries;
  $("btn-new-game").className = goesOn ? "btn-doodle" : "btn-sticky";
  const rw = $("result-warn");
  if (resultWarn) { $("result-warn-msg").textContent = s.warn[resultWarn] || s.warn.server; rw.hidden = false; } else rw.hidden = true;
}

function show(name) {
  screen = name;
  $("app").classList.toggle("is-start", name === "start");
  $("app").dataset.screen = name;
  $("start").hidden = name !== "start";
  $("margin").hidden = name === "start";
  $("board-col").hidden = name === "start";
  $("game").hidden = name !== "game";
  $("game-tools").hidden = name !== "game";
  $("result").hidden = name !== "result";
  $("match").hidden = name !== "match";
  $("match-tools").hidden = name !== "match";
  renderAll();
}

function renderAll() {
  renderTexts();
  syncReplay();
  renderReplay();
  if (screen === "start") return renderStart();
  renderMoves();
  if (screen === "match") { renderMatchBoard(); renderMatch(); }
  else {
    renderBoard();
    if (screen === "game") renderGame(); else renderResult();
  }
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
    if (thinking) $("match-explain").innerHTML = esc(s.matchThinking(id));
    else if (!last) $("match-explain").innerHTML = esc(s.matchStart) + badge("R01");
    else if (last.opening) $("match-explain").innerHTML = esc(s.openingDone(passes.filter((p) => p.opening).length)) + badge("R16");
    else {
      const ps = movesOf(passes)[last.move] || [], bounces = ps.filter((p) => p.bounce).length;
      $("match-explain").innerHTML = esc(s.lastMove(matchIdOf(m, last.seat), ps.length, bounces)) + (bounces ? badge("R03") : "");
    }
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
    if (screen === "match") { matchWarn = failure(e); renderAll(); } else { startWarn = failure(e); renderAll(); }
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
    animateFrom = animate && cursor > rp.cursor ? rp.cursor : -1;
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
  const all = viewPasses(g, g.passes), botStart = all.length - g.botMove.length;
  shown = { passes: all.slice(0, botStart), turn: g.botMove.length ? "bot" : "human" };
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
  focusFirstTarget();
}

/* A new game, or with "Rozgrywka" set to a series its first game (C1:
 * NewSeries, without `first`: the series draws who starts). */
async function startGame(single = false) {
  if (!config || busy) return;
  closeReplay();
  busy = true; startWarn = null; resultWarn = null; renderAll();
  const started = performance.now();
  try {
    let g;
    if (setup.bestOf > 1 && !single) {
      const se = await api.newSeries({ bestOf: setup.bestOf, size: setup.size, level: setup.level });
      series = se; g = se.game;
    } else {
      g = await api.newGame({ size: setup.size, level: setup.level, first: setup.first });
      series = null;
    }
    busy = false;
    warnKey = null;
    history.pushState(null, "", "#game/" + g.id);
    await present(g, 0, false, started);
  } catch (e) {
    busy = false; startWarn = failure(e);
    if (screen !== "start") show("start"); else renderAll();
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
    const g = await api.pass(game.id, p);
    clearTimeout(thinking);
    busy = false;
    await present(g, from, true, started);
  } catch (e) {
    clearTimeout(thinking);
    busy = false;
    warnKey = failure(e);
    shown = { passes: viewPasses(game, game.passes), turn: game.turn === "bot" ? "bot" : "human" };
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
  if (p.x === ball.x && p.y === ball.y) return;
  busy = true;
  const started = performance.now(), from = game.passes.length;
  try {
    const g = await api.pass(game.id, p);
    busy = false;
    await present(g, from, false, started); // the server accepted it after all
  } catch (e) {
    busy = false;
    warnKey = failure(e);
    renderAll();
  }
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
    game = g; shown = { passes: viewPasses(g, g.passes), turn: g.turn === "bot" ? "bot" : "human" };
    if (g.result) go("result/" + g.id); else renderAll();
  } catch { /* keep the warning */ }
}

function focusFirstTarget() {
  const tgt = document.querySelector("#board .target");
  const a = document.activeElement;
  if (tgt && a && a.closest && a.closest("#board")) tgt.focus();
}

/* ---------- Routes ---------- */
function go(hash) {
  if (location.hash !== "#" + hash) history.pushState(null, "", "#" + hash);
  route();
}

async function route() {
  if (captureAdmin()) return;
  const h = (location.hash || "#start").slice(1);
  const m = /^(game|result|match)\/([A-Za-z0-9_-]+)$/.exec(h);
  ++epoch;
  playing = false; thinking = false;
  stopReplay(); rp = null;
  if (!m) { busy = false; show("start"); return; }
  const [, want, id] = m;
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
  shown = { passes: viewPasses(game, game.passes), turn: game.turn === "bot" ? "bot" : "human" };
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
    const cat = config.catalogue || [];
    setup.mFirst = cat.length ? cat[0].id : null;
    setup.mSecond = cat.length > 1 ? cat[1].id : setup.mFirst;
    setup.mSize = setup.size;
  } catch (e) {
    config = null; startWarn = failure(e);
  }
  renderAll();
}

/* ---------- Controls ---------- */
document.addEventListener("change", (e) => {
  const n = e.target;
  if (n.name === "size") setup.size = n.value;
  else if (n.name === "level") setup.level = n.value;
  else if (n.name === "first") setup.first = n.value;
  else if (n.id === "match-first") setup.mFirst = n.value;
  else if (n.id === "match-second") setup.mSecond = n.value;
  else if (n.id === "match-size") setup.mSize = n.value;
  else if (n.name === "bestof") { setup.bestOf = Number(n.value) || 1; $("first-choice").hidden = setup.bestOf > 1; $("series-note").hidden = setup.bestOf === 1; }
  else if (n.id === "match-bestof") setup.mBestOf = Number(n.value) || 1;
  else if (n.id === "match-seed") setup.mSeed = n.value;
  else if (n.id === "opt-dots") { ui.dots = n.checked; store("dots", ui.dots ? "1" : "0"); if (screen === "match") renderMatchBoard(); else if (screen !== "start") renderBoard(); }
});
document.addEventListener("click", (e) => {
  const b = e.target.closest("button");
  if (!b) return;
  if (b.dataset.setLang) { ui.lang = b.dataset.setLang; store("lang", ui.lang); renderAll(); }
  else if (b.dataset.setTheme) { ui.theme = b.dataset.setTheme; store("theme", ui.theme); renderAll(); }
  else if (b.id === "btn-start") startGame();
  else if (b.id === "btn-retry") loadConfig();
  else if (b.id === "btn-resign") resign();
  else if (b.id === "btn-again") startGame(true); // shown for a single game only: play another single game
  else if (b.id === "btn-change" || b.id === "btn-match-change") { startWarn = null; go("start"); }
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
  else if (b.id === "btn-new-game") { startWarn = null; go("start"); }
  else if (b.id === "btn-step") matchStep();
  else if (b.id === "btn-play") togglePlay();
  else if (b.dataset.rp) replayAction(b.dataset.rp, e.shiftKey);
  else if (b.dataset.unit && rp) { replayUnit = rp.unit = b.dataset.unit === "pass" ? "pass" : "move"; store("replay-unit", replayUnit); renderAll(); }
  else if (b.classList.contains("move-jump") && rp) { stopReplay(); replayGo(Replay.endOfMove(rp.all, Number(b.dataset.move)), false); }
  else if (b.dataset.speed) { speed = b.dataset.speed; renderAll(); }
});
/* Replay keys (D16): ← → by the chosen unit, Shift+← → by the other, Home and
 * End. Only while replay is open, and never while typing in a form control. */
const REPLAY_KEYS = { ArrowLeft: "prev", ArrowRight: "next", Home: "first", End: "last" };
document.addEventListener("keydown", (e) => {
  if (e.key === "Escape" && $("settings").open) { $("settings").open = false; $("settings").querySelector("summary").focus(); return; }
  const act = REPLAY_KEYS[e.key];
  if (!act || !rp || e.altKey || e.ctrlKey || e.metaKey) return;
  if (e.target && e.target.closest && e.target.closest("input, select, textarea, [contenteditable]")) return;
  e.preventDefault();
  replayAction(act, e.shiftKey);
});
let resizeTimer = null;
window.addEventListener("resize", () => {
  clearTimeout(resizeTimer);
  resizeTimer = setTimeout(() => { if (screen === "match" && match) renderMatchBoard(); else if (screen !== "start" && game) renderBoard(); }, 150);
});
window.addEventListener("popstate", route);
window.addEventListener("hashchange", route);

if (!leaving) {
  renderTexts();
  loadConfig().then(() => { if (location.hash && location.hash !== "#start") route(); else show("start"); });
}
