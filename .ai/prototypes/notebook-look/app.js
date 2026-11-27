/* app.js — draws the hard-coded game in the squared-notebook look.
 *
 * Every pen stroke is drawn by Rough.js with a fixed seed per segment, so the
 * wobble is the same after every redraw, resize or theme change. If Rough.js
 * fails to load (offline), plain straight lines are drawn instead.
 *
 * URL parameters for screenshots: ?lang=en|pl &theme=light|dark &wobble=0..2.5
 * &dots=1 &still=1 (no drawing animation).
 */
(function () {
  "use strict";
  var R = window.PaperSoccerRules, GAME = window.PaperSoccerGame;
  var C = 40; // one board square in SVG units
  var SVGNS = "http://www.w3.org/2000/svg";

  var STR = {
    pl: {
      title: "Piłkarzyki na kartce",
      subtitle: "Ty kontra bot · boisko 10 × 8",
      moves: "Ruchy",
      you: "Ty", bot: "Bot · poziom 1",
      bluePen: "niebieski długopis, pojedyncza linia",
      redPen: "czerwony długopis, podwójna linia",
      newGame: "Nowa gra", undo: "Cofnij ruch", resign: "Poddaj partię", inert: "prototyp — nie działa",
      protoOnly: "Tylko w prototypie", theme: "Motyw", light: "jasny", dark: "przyciemniony",
      language: "Język", wobble: "Drżenie ręki", dots: "Zaznacz zajęte punkty",
      replay: "Narysuj ostatni ruch jeszcze raz",
      turnBlue: "Twój ruch — <span class=\"pen-blue\">niebieski długopis</span>",
      turnRed: "Ruch bota — <span class=\"pen-red\">czerwony długopis</span>",
      lastMove: function (who, n, bounces) {
        var s = who + " zagrał " + n + (n === 1 ? " podanie" : n < 5 ? " podania" : " podań");
        if (bounces) s += " i odbił się " + bounces + (bounces === 1 ? " raz" : " razy") + " — zajęty punkt oznacza kolejne podanie";
        return s + ".";
      },
      blueName: "Niebieski", redName: "Czerwony",
      goalTop: "tu strzela niebieski", goalBottom: "tu strzela czerwony",
      boardLabel: function (passes, x, y) {
        return "Boisko 10 na 8. Narysowano " + passes + " podań. Piłka w punkcie kolumna " + (x + 1) + ", rząd " + (y + 1) + ".";
      }
    },
    en: {
      title: "Paper Soccer",
      subtitle: "You vs the bot · 10 × 8 pitch",
      moves: "Moves",
      you: "You", bot: "Bot · level 1",
      bluePen: "blue pen, single line",
      redPen: "red pen, double line",
      newGame: "New game", undo: "Undo move", resign: "Resign", inert: "prototype — does nothing",
      protoOnly: "Prototype only", theme: "Theme", light: "light", dark: "dimmed",
      language: "Language", wobble: "Hand wobble", dots: "Mark occupied points",
      replay: "Draw the last move again",
      turnBlue: "Your move — <span class=\"pen-blue\">blue pen</span>",
      turnRed: "Bot's move — <span class=\"pen-red\">red pen</span>",
      lastMove: function (who, n, bounces) {
        var s = who + " made " + n + (n === 1 ? " pass" : " passes");
        if (bounces) s += " and bounced " + (bounces === 1 ? "once" : bounces + " times") + " — landing on an occupied point means passing again";
        return s + ".";
      },
      blueName: "Blue", redName: "Red",
      goalTop: "blue scores here", goalBottom: "red scores here",
      boardLabel: function (passes, x, y) {
        return "10 by 8 pitch. " + passes + " passes drawn. The ball is at column " + (x + 1) + ", row " + (y + 1) + ".";
      }
    }
  };

  var ARROWS = { "0,-1": "↑", "1,-1": "↗", "1,0": "→", "1,1": "↘", "0,1": "↓", "-1,1": "↙", "-1,0": "←", "-1,-1": "↖" };

  var params = new URLSearchParams(location.search);
  var state = {
    lang: params.get("lang") === "en" ? "en" : "pl",
    theme: params.get("theme") === "dark" ? "dark" : "light",
    wobble: clamp(parseFloat(params.get("wobble") || "1"), 0, 2.5),
    dots: params.get("dots") === "1",
    animate: params.get("still") !== "1" && !matchMedia("(prefers-reduced-motion: reduce)").matches
  };
  function clamp(v, lo, hi) { return isNaN(v) ? 1 : Math.min(hi, Math.max(lo, v)); }

  var replayed = R.replay(GAME.moves);
  var passes = replayed.passes;
  var lastMoveIndex = GAME.moves.length - 1;

  function css(name) { return getComputedStyle(document.documentElement).getPropertyValue(name).trim(); }
  function el(name, attrs, parent) {
    var e = document.createElementNS(SVGNS, name);
    for (var k in attrs) e.setAttribute(k, attrs[k]);
    if (parent) parent.appendChild(e);
    return e;
  }
  function px(p) { return [p[0] * C, p[1] * C]; }

  /* A pen stroke: Rough.js when available, a plain line otherwise. Blue is a
   * single stroke, red a double one (the cue that does not rely on colour). */
  function penLine(rc, g, a, b, color, double, seed, width) {
    var A = px(a), B = px(b);
    // Red's double line: two strokes offset across the segment's direction.
    var dx = B[0] - A[0], dy = B[1] - A[1], len = Math.sqrt(dx * dx + dy * dy);
    var nx = -dy / len, ny = dx / len, gap = 2.4;
    var offsets = double ? [-gap, gap] : [0];
    offsets.forEach(function (o, k) {
      var x1 = A[0] + nx * o, y1 = A[1] + ny * o, x2 = B[0] + nx * o, y2 = B[1] + ny * o;
      if (rc) {
        g.appendChild(rc.line(x1, y1, x2, y2, {
          stroke: color, strokeWidth: width, roughness: state.wobble, bowing: state.wobble * 0.9,
          seed: seed + k, disableMultiStroke: true
        }));
      } else {
        el("line", { x1: x1, y1: y1, x2: x2, y2: y2, stroke: color, "stroke-width": width, "stroke-linecap": "round" }, g);
      }
    });
  }

  function drawBoard() {
    var svg = document.getElementById("board");
    while (svg.firstChild) svg.removeChild(svg.firstChild);
    var rc = window.rough ? window.rough.svg(svg) : null;
    var ink = css("--ink"), blue = css("--pen-blue"), red = css("--pen-red");
    var gridC = css("--grid"), hl = css("--highlighter"), t = STR[state.lang];

    // The squared paper of the sheet.
    var defs = el("defs", {}, svg);
    // One paper square per board square, as when the pitch is drawn in a real notebook.
    var pat = el("pattern", { id: "sq", width: C, height: C, patternUnits: "userSpaceOnUse" }, defs);
    el("path", { d: "M " + C + " 0 L 0 0 0 " + C, fill: "none", stroke: gridC, "stroke-width": 1.2 }, pat);
    el("rect", { x: -48, y: -76, width: 416, height: 552, fill: "url(#sq)" }, svg);

    // Goal nets (decoration) and the pitch outline in pencil.
    var deco = el("g", {}, svg);
    if (rc) {
      [[3, -1], [3, 10]].forEach(function (g, i) {
        deco.appendChild(rc.rectangle(g[0] * C, g[1] * C, 2 * C, C, {
          stroke: "none", fill: ink, fillStyle: "cross-hatch", fillWeight: 0.5, hachureGap: 7,
          roughness: 0.8, seed: 900 + i
        }));
      });
    }
    var outline = [[0, 0], [3, 0], [3, -1], [5, -1], [5, 0], [8, 0], [8, 10], [5, 10], [5, 11], [3, 11], [3, 10], [0, 10], [0, 0]].map(px);
    if (rc) {
      deco.appendChild(rc.linearPath(outline, { stroke: ink, strokeWidth: 2.4, roughness: Math.min(state.wobble, 1.2) * 0.7, bowing: 0.4, seed: 777 }));
    } else {
      el("polyline", { points: outline.join(" "), fill: "none", stroke: ink, "stroke-width": 2.4 }, deco);
    }
    // The centre spot (R01) and the goal labels.
    el("circle", { cx: 4 * C, cy: 5 * C, r: 3, fill: ink }, deco);
    label(svg, t.goalTop, 4 * C, -1.35 * C, ink);
    label(svg, t.goalBottom, 4 * C, 11.75 * C, ink);

    // Highlighter under the last move (yellow marker, as in a real notebook).
    var marks = el("g", { "stroke-linecap": "round", style: "mix-blend-mode: multiply" }, svg);
    passes.forEach(function (p) {
      if (p.move !== lastMoveIndex) return;
      var A = px(p.from), B = px(p.to);
      el("line", { x1: A[0], y1: A[1], x2: B[0], y2: B[1], stroke: hl, "stroke-width": 14 }, marks);
    });

    // The passes, one pen stroke each, with a fixed seed per segment.
    var lines = el("g", {}, svg);
    passes.forEach(function (p, i) {
      var g = el("g", {}, lines);
      var isBlue = p.player === 0;
      penLine(rc, g, p.from, p.to, isBlue ? blue : red, !isBlue, 101 + i * 13, isBlue ? 2.8 : 1.5);
      if (state.animate && p.move === lastMoveIndex) {
        g.classList.add("draw-in");
        var k = passes.filter(function (q, j) { return j < i && q.move === lastMoveIndex; }).length;
        Array.prototype.forEach.call(g.querySelectorAll("path, line"), function (path) {
          path.setAttribute("pathLength", "1");
          path.style.animationDelay = (300 + k * 260) + "ms";
        });
      }
    });

    // Optional: dots on every occupied point inside the pitch.
    if (state.dots) {
      var dots = el("g", {}, svg);
      Object.keys(replayed.state.touched).forEach(function (k) {
        var p = k.split(",").map(Number);
        if (R.onBorder(p)) return;
        el("circle", { cx: p[0] * C, cy: p[1] * C, r: 3.2, fill: ink }, dots);
      });
    }

    // The ball: an inked dot with a pencil ring.
    var ball = px(replayed.state.ball);
    var bg = el("g", {}, svg);
    if (rc) {
      bg.appendChild(rc.circle(ball[0], ball[1], 30, { stroke: ink, strokeWidth: 1.6, roughness: 0.9, seed: 31 }));
    } else {
      el("circle", { cx: ball[0], cy: ball[1], r: 15, fill: "none", stroke: ink, "stroke-width": 1.6 }, bg);
    }
    el("circle", { cx: ball[0], cy: ball[1], r: 7.5, fill: ink }, bg);

    svg.setAttribute("aria-label", t.boardLabel(passes.length, ball[0] / C, ball[1] / C));
  }

  function label(svg, text, x, y, color) {
    var e = el("text", { x: x, y: y, "text-anchor": "middle", fill: color, "font-size": 21, "font-family": "Caveat, cursive", "font-weight": 700 }, svg);
    e.textContent = text;
  }

  function drawSamples() {
    [["sample-blue", "--pen-blue", false, 2.8], ["sample-red", "--pen-red", true, 1.5]].forEach(function (s, i) {
      var svg = document.getElementById(s[0]);
      while (svg.firstChild) svg.removeChild(svg.firstChild);
      var color = css(s[1]);
      var rc = window.rough ? window.rough.svg(svg) : null;
      (s[2] ? [4.6, 9.4] : [7]).forEach(function (y, k) {
        if (rc) svg.appendChild(rc.line(4, y, 56, y, { stroke: color, strokeWidth: s[3], roughness: state.wobble, bowing: state.wobble, seed: 50 + i * 2 + k, disableMultiStroke: true }));
        else el("line", { x1: 4, y1: y, x2: 56, y2: y, stroke: color, "stroke-width": s[3] }, svg);
      });
    });
  }

  function writeMoves() {
    var ol = document.getElementById("moves");
    ol.innerHTML = "";
    GAME.moves.forEach(function (move, m) {
      var li = document.createElement("li");
      li.className = "p" + (m % 2) + (m === lastMoveIndex ? " last" : "");
      var arrows = passes.filter(function (p) { return p.move === m; }).map(function (p) {
        return ARROWS[(p.to[0] - p.from[0]) + "," + (p.to[1] - p.from[1])];
      }).join("");
      li.innerHTML = "<span class=\"n\">" + (m + 1) + ".</span><span class=\"arrows\">" + arrows + "</span>";
      ol.appendChild(li);
    });
  }

  function writeTexts() {
    var t = STR[state.lang];
    document.documentElement.lang = state.lang;
    document.title = t.title + " — " + (state.lang === "pl" ? "prototyp wyglądu" : "look prototype");
    Array.prototype.forEach.call(document.querySelectorAll("[data-i18n]"), function (n) {
      var v = t[n.getAttribute("data-i18n")];
      if (typeof v === "string") n.textContent = v;
    });
    Array.prototype.forEach.call(document.querySelectorAll("[data-i18n-title]"), function (n) {
      n.title = t[n.getAttribute("data-i18n-title")];
    });
    document.getElementById("turn").innerHTML = replayed.nextPlayer === 0 ? t.turnBlue : t.turnRed;
    var last = passes.filter(function (p) { return p.move === lastMoveIndex; });
    var bounces = last.filter(function (p) { return p.bounce; }).length;
    var who = last[0].player === 0 ? t.blueName : t.redName;
    document.getElementById("explain").innerHTML = t.lastMove(who, last.length, bounces) + (bounces ? "<span class=\"rule\">R03</span>" : "");
    Array.prototype.forEach.call(document.querySelectorAll("[data-set-lang]"), function (b) {
      b.setAttribute("aria-pressed", String(b.getAttribute("data-set-lang") === state.lang));
    });
    Array.prototype.forEach.call(document.querySelectorAll("[data-set-theme]"), function (b) {
      b.setAttribute("aria-pressed", String(b.getAttribute("data-set-theme") === state.theme));
    });
  }

  function renderAll() {
    document.documentElement.setAttribute("data-theme", state.theme);
    writeTexts();
    writeMoves();
    drawBoard();
    drawSamples();
  }

  document.addEventListener("click", function (e) {
    var b = e.target.closest("button");
    if (!b) return;
    if (b.hasAttribute("data-set-lang")) { state.lang = b.getAttribute("data-set-lang"); state.animate = false; renderAll(); }
    else if (b.hasAttribute("data-set-theme")) { state.theme = b.getAttribute("data-set-theme"); state.animate = false; renderAll(); }
    else if (b.id === "replay") { state.animate = !matchMedia("(prefers-reduced-motion: reduce)").matches; drawBoard(); state.animate = false; }
  });
  var wob = document.getElementById("wobble"), wobOut = document.getElementById("wobble-out");
  wob.value = state.wobble; wobOut.textContent = state.wobble.toFixed(1);
  wob.addEventListener("input", function () {
    state.wobble = parseFloat(wob.value); wobOut.textContent = state.wobble.toFixed(1);
    state.animate = false; drawBoard(); drawSamples();
  });
  var dots = document.getElementById("dots");
  dots.checked = state.dots;
  dots.addEventListener("change", function () { state.dots = dots.checked; state.animate = false; drawBoard(); });

  renderAll();
  state.animate = false;
})();
