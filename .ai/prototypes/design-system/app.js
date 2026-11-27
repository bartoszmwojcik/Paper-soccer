/* app.js — the connected screens (start → game → result) of the notebook design system.
 *
 * Routes (location.hash): #start, #game, #game-sample, #game-sample-bot,
 * #game-warn, #result-goal, #result-bot-goal, #result-own-goal, #result-stuck,
 * #result-bot-stuck, #result-resign. Query: ?lang=pl|en &theme=light|dark
 * &dots=1 &still=1 (no pen animation).
 * The bot is simulated (game.js); nothing talks to a server.
 */
(function () {
  "use strict";
  var B = window.PSBoard, Game = window.PSGame.Game;

  var STR = window.PSStrings;
  var ARROWS = { "0,-1": "↑", "1,-1": "↗", "1,0": "→", "1,1": "↘", "0,1": "↓", "-1,1": "↙", "-1,0": "←", "-1,-1": "↖" };

  var params = new URLSearchParams(location.search);
  var ui = {
    lang: params.get("lang") === "en" ? "en" : "pl",
    theme: params.get("theme") === "dark" ? "dark" : "light",
    dots: params.get("dots") === "1",
    still: params.get("still") === "1"
  };
  var setup = { size: 10, level: "1", first: "human" };
  var game = null, screen = "start", warnKey = null, freezeBot = false, botTimer = null, animateFrom = -1;
  var $ = function (id) { return document.getElementById(id); };
  function t() { return STR[ui.lang]; }
  function boardSize() { return (game ? game.R.L : setup.size) + "\u00a0×\u00a08"; }
  function esc(s) { return String(s).replace(/[&<>"]/g, function (c) { return { "&": "&amp;", "<": "&lt;", ">": "&gt;", "\"": "&quot;" }[c]; }); }
  function penWord(player) { return "<span class=\"pen-word p" + player + "\">" + esc(t().penName[player]) + "</span>"; }

  /* ---------- Rendering ---------- */
  function renderTexts() {
    var s = t();
    document.documentElement.lang = ui.lang;
    document.documentElement.setAttribute("data-theme", ui.theme);
    document.title = s.title;
    Array.prototype.forEach.call(document.querySelectorAll("[data-i18n]"), function (n) {
      var v = s[n.getAttribute("data-i18n")];
      if (typeof v === "string") n.textContent = v;
    });
    Array.prototype.forEach.call(document.querySelectorAll("[data-set-lang]"), function (b) { b.setAttribute("aria-pressed", String(b.dataset.setLang === ui.lang)); });
    Array.prototype.forEach.call(document.querySelectorAll("[data-set-theme]"), function (b) { b.setAttribute("aria-pressed", String(b.dataset.setTheme === ui.theme)); });
    $("opt-dots").checked = ui.dots;
    $("subtitle").textContent = screen === "start" ? s.subStart : s.subGame(game ? game.opts.level : setup.level, boardSize());
  }

  function renderStart() {
    var s = t(), lv = $("levels");
    lv.innerHTML = s.levels.map(function (l) {
      return "<label class=\"choice wide\"><input type=\"radio\" name=\"level\" value=\"" + l[0] + "\"" + (setup.level === l[0] ? " checked" : "") + ">" +
        "<span class=\"face\"><span class=\"name\">" + l[0] + " · " + esc(l[1]) + "</span><span class=\"hint\">" + esc(l[2]) + "</span></span></label>";
    }).join("");
    document.querySelector("input[name=size][value=\"" + setup.size + "\"]").checked = true;
    document.querySelector("input[name=first][value=\"" + setup.first + "\"]").checked = true;
    [10, 8].forEach(function (L) {
      B.draw($("thumb-" + L), { R: window.PSRules.create({ W: 8, L: L }), passes: [], compact: true, wobble: 0.6 });
    });
  }

  function legendHtml(g) {
    var s = t(), h = g.human;
    return [0, 1].map(function (p) {
      var who = p === h ? "<strong>" + esc(s.you) + "</strong>" : "<strong>" + esc(s.bot(g.opts.level)) + "</strong>";
      return "<li><svg class=\"pen-sample\" data-pen=\"" + p + "\" aria-hidden=\"true\"></svg><span>" + who + " — " + esc(s.penName[p]) + ", " + esc(s.penLine[p]) + "</span></li>";
    }).join("");
  }
  function drawSamples(root) {
    Array.prototype.forEach.call(root.querySelectorAll("svg[data-pen]"), function (svg) { B.penSample(svg, Number(svg.dataset.pen)); });
  }

  function renderMoves() {
    var ol = $("moves"), s = t();
    ol.innerHTML = "";
    if (!game.passes.length) { ol.innerHTML = "<li class=\"empty\">" + esc(s.noMoves) + "</li>"; return; }
    var last = game.passes[game.passes.length - 1].move;
    for (var m = 0; m <= last; m++) {
      var ps = game.passesOfMove(m);
      if (!ps.length) continue;
      var li = document.createElement("li");
      li.className = "p" + ps[0].player + (m === last ? " mark-last" : "");
      li.innerHTML = "<span class=\"n\">" + (m + 1) + ".</span><span class=\"arrows\" aria-label=\"" +
        esc(ps.map(function (p) { return s.dirs[(p.to[0] - p.from[0]) + "," + (p.to[1] - p.from[1])]; }).join(", ")) + "\">" +
        ps.map(function (p) { return ARROWS[(p.to[0] - p.from[0]) + "," + (p.to[1] - p.from[1])]; }).join("") + "</span>";
      ol.appendChild(li);
    }
  }

  function renderBoard() {
    var s = t(), g = game, humanTurn = g.isHumanTurn() && !botTimer && !freezeBot;
    var last = g.passes.length ? g.passes[g.passes.length - 1].move : -1;
    var goalMark = null;
    if (g.result && (g.result.kind === "goal" || g.result.kind === "own-goal")) goalMark = g.R.goalOf(g.state.ball);
    B.draw($("board"), {
      R: g.R, passes: g.passes, ball: g.state.ball, touched: g.state.touched,
      lastMove: last, animateFrom: ui.still ? -1 : animateFrom, dots: ui.dots,
      targets: humanTurn ? g.targets() : [], targetPlayer: g.player,
      onTarget: humanPass,
      labels: { top: g.human === 0 ? s.goalTopYou : s.goalTopBot, bottom: g.human === 0 ? s.goalTopBot : s.goalTopYou },
      dirName: function (dx, dy, goal) { return s.passTo(s.dirs[dx + "," + dy], goal); },
      ariaLabel: s.boardLabel(boardSize(), g.passes.length, g.state.ball[0], g.state.ball[1]),
      goalMark: goalMark, stuck: g.result && g.result.kind === "stuck"
    });
    animateFrom = -1;
  }

  function renderGame() {
    var s = t(), g = game, me = g.human, bot = 1 - me;
    var turn = $("turn"), explain = $("explain");
    var curr = g.passesOfMove(g.move);
    if (g.player === me) {
      turn.innerHTML = esc(curr.length ? s.turnAgain : s.turnYou) + penWord(me);
      if (curr.length) explain.innerHTML = esc(s.bounceHint) + "<span class=\"rule-badge\">R03</span>";
      else explain.innerHTML = lastMoveText(g.move - 1);
    } else {
      turn.innerHTML = esc(s.turnBot) + penWord(bot) + "<span class=\"thinking\" aria-hidden=\"true\"><i></i><i></i><i></i></span>";
      explain.innerHTML = g.passes.length ? lastMoveText(g.move - 1) : esc(s.botStart);
    }
    var w = $("warn");
    if (warnKey) { $("warn-msg").innerHTML = esc(s.warn[warnKey]) + (warnKey !== "botTurn" ? "<span class=\"rule-badge\">R02</span>" : ""); w.hidden = false; }
    else w.hidden = true;
    $("legend").innerHTML = legendHtml(g);
    drawSamples($("legend"));
    var hasMine = g.passes.some(function (p) { return p.player === me; });
    $("btn-undo").disabled = !hasMine || !g.isHumanTurn() || !!botTimer;
  }

  function lastMoveText(m) {
    var s = t();
    if (m < 0) return esc(s.startHint) + "<span class=\"rule-badge\">R01</span>";
    var ps = game.passesOfMove(m);
    if (!ps.length) return esc(s.startHint);
    var bounces = ps.filter(function (p) { return p.bounce; }).length;
    var txt = ps[0].player === game.human ? s.youPlayed(ps.length, bounces) : s.lastMove(s.botName, ps.length, bounces);
    return esc(txt) + (bounces ? "<span class=\"rule-badge\">R03</span>" : "");
  }

  function resultKind(r) {
    if (r.kind === "resign") return "resign";
    var mine = r.player === game.human;
    if (r.kind === "goal") return mine ? "goal" : "bot-goal";
    if (r.kind === "own-goal") return mine ? "own-goal" : "bot-own-goal";
    return mine ? "stuck" : "bot-stuck";
  }

  function renderResult() {
    var s = t(), r = game.result, k = resultKind(r), txt = s.result[k];
    $("result-h").textContent = txt[0];
    $("result-verdict").textContent = txt[1];
    var rules = r.kind === "stuck" ? ["R07"] : r.kind === "resign" ? [] : ["R04", "R06"];
    $("result-why").innerHTML = esc(txt[2]) + rules.map(function (x) { return "<span class=\"rule-badge\">" + x + "</span>"; }).join("");
    var moves = game.passes.length ? game.passes[game.passes.length - 1].move + 1 : 0;
    $("result-facts").innerHTML = [
      [s.facts.board, boardSize()], [s.facts.level, s.levelN(game.opts.level)],
      [s.facts.moves, moves], [s.facts.passes, game.passes.length]
    ].map(function (f) { return "<dt>" + esc(f[0]) + "</dt><dd>" + esc(f[1]) + "</dd>"; }).join("") +
      "<dt>" + esc(s.facts.pen) + "</dt><dd>" + penWord(game.human) + "</dd>";
    $("legend-r").innerHTML = legendHtml(game);
    drawSamples($("legend-r"));
  }

  function show(name) {
    screen = name;
    var app = $("app");
    app.classList.toggle("is-start", name === "start");
    $("start").hidden = name !== "start";
    $("margin").hidden = name === "start";
    $("board-col").hidden = name === "start";
    $("game").hidden = name !== "game";
    $("game-tools").hidden = name !== "game";
    $("result").hidden = name !== "result";
    renderAll();
  }

  function renderAll() {
    renderTexts();
    if (screen === "start") renderStart();
    else {
      renderMoves();
      renderBoard();
      if (screen === "game") renderGame(); else renderResult();
    }
  }

  /* ---------- Play ---------- */
  function newGame() {
    stopBot();
    game = new Game({ W: 8, L: setup.size, human: setup.first === "human" ? 0 : 1, level: setup.level, seed: Date.now() & 0xffff });
    warnKey = null; freezeBot = false;
  }

  function humanPass(p) {
    if (!game.isHumanTurn() || botTimer) return;
    warnKey = null;
    animateFrom = game.passes.length;
    game.pass(p);
    afterPass();
  }

  function afterPass() {
    if (game.result) { go("result"); return; }
    renderAll();
    if (!game.isHumanTurn()) scheduleBot();
    else focusFirstTarget();
  }

  function focusFirstTarget() {
    var tgt = document.querySelector("#board .target");
    if (tgt && document.activeElement && document.activeElement.closest && document.activeElement.closest("#board")) tgt.focus();
  }

  function scheduleBot() {
    if (freezeBot || botTimer) return;
    var think = parseFloat(B.css("motion-bot-think")), step = parseFloat(B.css("motion-pen-stagger"));
    botTimer = setTimeout(function stepFn() {
      if (!game || game.result || game.isHumanTurn()) { botTimer = null; return; }
      animateFrom = game.passes.length;
      var to = game.botPass();
      game.pass(to);
      if (game.result) { botTimer = null; go("result"); return; }
      if (!game.isHumanTurn()) { renderAll(); botTimer = setTimeout(stepFn, step + 120); return; }
      botTimer = null;
      renderAll();
    }, think);
    renderAll();
  }
  function stopBot() { if (botTimer) clearTimeout(botTimer); botTimer = null; }

  // A click on the board that misses a target: explain why with a warning.
  $("board").addEventListener("click", function (e) {
    if (screen !== "game" || !game || e.target.closest(".target")) return;
    var svg = $("board"), pt = svg.createSVGPoint(), C = B.num("board-unit");
    pt.x = e.clientX; pt.y = e.clientY;
    var q = pt.matrixTransform(svg.getScreenCTM().inverse());
    var p = [Math.round(q.x / C), Math.round(q.y / C)];
    if (Math.hypot(q.x - p[0] * C, q.y - p[1] * C) > C * 0.4) return;
    if (p[0] === game.state.ball[0] && p[1] === game.state.ball[1]) return;
    if (!game.isHumanTurn() || botTimer) warnKey = "botTurn";
    else warnKey = game.R.legalPass(game.state, p) || null;
    renderGame();
  });

  /* ---------- Routes ---------- */
  var cache = {};
  function outcomeGame(kind) {
    if (!cache[kind]) {
      var g = Game.findOutcome(kind, 8, 10, 400, 30);
      g.opts.level = setup.level;
      cache[kind] = g;
    }
    // A fresh copy so undo/redo in another state never changes it.
    return Game.fromPasses(cache[kind]);
  }
  function sampleGame(human) {
    return Game.fromMoves({ W: 8, L: 10, human: human, level: setup.level, seed: 7 }, window.PaperSoccerGame.moves);
  }

  function go(name) {
    if (location.hash !== "#" + name) history.pushState(null, "", "#" + name);
    route();
  }

  function route() {
    var h = (location.hash || "#start").slice(1);
    stopBot(); freezeBot = false; warnKey = null;
    if (h === "start") return show("start");
    if (h === "game") {
      if (!game || game.result) newGame();
      show("game");
      if (!game.isHumanTurn()) scheduleBot();
      return;
    }
    if (h === "game-sample") { game = sampleGame(0); return show("game"); }
    if (h === "game-sample-bot") { game = sampleGame(1); freezeBot = true; return show("game"); }
    if (h === "game-warn") { game = sampleGame(0); warnKey = "used"; return show("game"); }
    if (h === "result") { if (game && game.result) return show("result"); return go("start"); }
    var m = /^result-(.+)$/.exec(h);
    if (m) {
      if (m[1] === "resign") { game = sampleGame(0); game.resign(); }
      else game = outcomeGame(m[1]);
      if (!game || !game.result) return go("start");
      return show("result");
    }
    show("start");
  }
  window.addEventListener("hashchange", route);
  window.addEventListener("popstate", route);

  /* ---------- Controls ---------- */
  document.addEventListener("change", function (e) {
    var n = e.target;
    if (n.name === "size") setup.size = Number(n.value);
    else if (n.name === "level") setup.level = n.value;
    else if (n.name === "first") setup.first = n.value;
    else if (n.id === "opt-dots") { ui.dots = n.checked; if (screen !== "start") renderBoard(); }
  });
  document.addEventListener("click", function (e) {
    var b = e.target.closest("button");
    if (!b) return;
    if (b.dataset.setLang) { ui.lang = b.dataset.setLang; renderAll(); }
    else if (b.dataset.setTheme) { ui.theme = b.dataset.setTheme; renderAll(); }
    else if (b.id === "btn-start") { newGame(); go("game"); }
    else if (b.id === "btn-undo") { if (game.undo()) { warnKey = null; renderAll(); } }
    else if (b.id === "btn-resign") { stopBot(); game.resign(); go("result"); }
    else if (b.id === "btn-again") { newGame(); go("game"); }
    else if (b.id === "btn-change") { go("start"); }
  });
  document.addEventListener("keydown", function (e) {
    if (e.key === "Escape" && $("settings").open) { $("settings").open = false; $("settings").querySelector("summary").focus(); }
  });

  route();
})();
