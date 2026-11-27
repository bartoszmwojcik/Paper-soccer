/* board.js — the Board component and pen samples of the notebook design system.
 *
 * Every visual measure comes from tokens.css (read at draw time), so a theme
 * switch only needs a redraw. Pen strokes use Rough.js with a fixed seed per
 * segment: a line keeps its wobble after every redraw, resize and theme change.
 * Without Rough.js (offline) straight lines are drawn instead.
 *
 * The non-colour cue between players is the stroke WIDTH: blue (first player)
 * is the thick pen, red (second player) the thin pen.
 */
(function (root) {
  "use strict";
  var SVGNS = "http://www.w3.org/2000/svg";

  // Tokens are read from the element being drawn, so a themed panel works too.
  var scope = null;
  function css(name) { return getComputedStyle(scope || document.documentElement).getPropertyValue("--" + name).trim(); }
  function num(name) { return parseFloat(css(name)); }
  function el(name, attrs, parent) {
    var e = document.createElementNS(SVGNS, name);
    for (var k in attrs) e.setAttribute(k, attrs[k]);
    if (parent) parent.appendChild(e);
    return e;
  }
  function clear(svg) { while (svg.firstChild) svg.removeChild(svg.firstChild); }
  function reducedMotion() { return matchMedia("(prefers-reduced-motion: reduce)").matches; }

  function pen(player) {
    return player === 0
      ? { color: css("pen-blue"), width: num("stroke-pen-blue") }
      : { color: css("pen-red"), width: num("stroke-pen-red") };
  }

  function line(rc, g, x1, y1, x2, y2, o) {
    if (rc) {
      g.appendChild(rc.line(x1, y1, x2, y2, {
        stroke: o.color, strokeWidth: o.width, roughness: o.wobble, bowing: o.wobble * 0.9,
        seed: o.seed, disableMultiStroke: true
      }));
    } else {
      el("line", { x1: x1, y1: y1, x2: x2, y2: y2, stroke: o.color, "stroke-width": o.width, "stroke-linecap": "round" }, g);
    }
  }

  /* opts: {
   *   R: rules instance, passes, ball: [x,y], touched: {key:true},
   *   lastMove: move index under the highlighter | -1,
 *   animateFrom: first pass index to draw with the pen animation | -1,
   *   dots: bool, targets: [[x,y]], targetPlayer: 0|1, onTarget(p),
   *   labels: {top, bottom}, ariaLabel, dirName(dx,dy) -> string,
   *   goalMark: "top"|"bottom"|null, stuck: bool, compact: bool
   * } */
  function draw(svg, opts) {
    scope = svg;
    try { drawIn(svg, opts); } finally { scope = null; }
  }
  function drawIn(svg, opts) {
    clear(svg);
    var R = opts.R, C = num("board-unit"), W = R.W, L = R.L;
    var wobble = opts.wobble != null ? opts.wobble : num("wobble");
    var pad = opts.compact ? { x: 10, top: C + 10, bottom: C + 10 } : { x: 48, top: 80, bottom: 80 };
    svg.setAttribute("viewBox", [-pad.x, -pad.top, W * C + 2 * pad.x, L * C + pad.top + pad.bottom].join(" "));
    var rc = root.rough ? root.rough.svg(svg) : null;
    var ink = css("ink"), inkSoft = css("ink-soft");
    function px(p) { return [p[0] * C, p[1] * C]; }
    var uid = "b" + Math.random().toString(36).slice(2, 8);

    // Squared paper: one paper square per board square.
    var defs = el("defs", {}, svg);
    var pat = el("pattern", { id: uid + "sq", width: C, height: C, patternUnits: "userSpaceOnUse" }, defs);
    el("path", { d: "M " + C + " 0 L 0 0 0 " + C, fill: "none", stroke: css("grid"), "stroke-width": 1.2 }, pat);
    el("rect", { x: -pad.x, y: -pad.top, width: W * C + 2 * pad.x, height: L * C + pad.top + pad.bottom, fill: "url(#" + uid + "sq)" }, svg);

    // Goal nets, the pitch outline in pencil, the centre spot (R01).
    var deco = el("g", { "aria-hidden": "true" }, svg);
    var gl = R.GOAL_LO, gh = R.GOAL_HI;
    if (rc) {
      [[gl, -1], [gl, L]].forEach(function (g, i) {
        deco.appendChild(rc.rectangle(g[0] * C, g[1] * C, (gh - gl) * C, C, {
          stroke: "none", fill: ink, fillStyle: "cross-hatch", fillWeight: 0.5, hachureGap: 7, roughness: 0.8, seed: 900 + i
        }));
      });
    }
    var outline = [[0, 0], [gl, 0], [gl, -1], [gh, -1], [gh, 0], [W, 0], [W, L], [gh, L], [gh, L + 1], [gl, L + 1], [gl, L], [0, L], [0, 0]].map(px);
    if (rc) deco.appendChild(rc.linearPath(outline, { stroke: ink, strokeWidth: num("stroke-outline"), roughness: Math.min(wobble, 1.2) * 0.7, bowing: 0.4, seed: 777 }));
    else el("polyline", { points: outline.join(" "), fill: "none", stroke: ink, "stroke-width": num("stroke-outline") }, deco);
    el("circle", { cx: R.START[0] * C, cy: R.START[1] * C, r: 3, fill: ink }, deco);

    if (!opts.compact && opts.labels) {
      text(svg, opts.labels.top, (W / 2) * C, -1.45 * C, ink);
      text(svg, opts.labels.bottom, (W / 2) * C, (L + 1.85) * C, ink);
    }

    // The result: the goal that decided the game is circled in pencil.
    if (opts.goalMark) {
      var gy = opts.goalMark === "top" ? -0.5 * C : (L + 0.5) * C;
      if (rc) deco.appendChild(rc.ellipse((W / 2) * C, gy, (gh - gl + 1.2) * C, 1.2 * C, { stroke: ink, strokeWidth: 2, roughness: 1.3, seed: 4242 }));
    }

    var passes = opts.passes || [];
    // Highlighter under the last move.
    var marks = el("g", { "stroke-linecap": "round", style: "mix-blend-mode:" + css("highlighter-blend"), "aria-hidden": "true" }, svg);
    passes.forEach(function (p) {
      if (p.move !== opts.lastMove) return;
      var A = px(p.from), B = px(p.to);
      el("line", { x1: A[0], y1: A[1], x2: B[0], y2: B[1], stroke: css("highlighter"), "stroke-width": num("highlighter-width") }, marks);
    });

    // Pen lines: one stroke per pass, with a fixed seed per segment.
    var lines = el("g", { "aria-hidden": "true" }, svg);
    var animate = opts.animateFrom != null && opts.animateFrom >= 0 && !reducedMotion();
    var k = 0;
    passes.forEach(function (p, i) {
      var g = el("g", {}, lines), A = px(p.from), B = px(p.to), pn = pen(p.player);
      line(rc, g, A[0], A[1], B[0], B[1], { color: pn.color, width: pn.width, wobble: wobble, seed: 101 + i * 13 });
      if (animate && i >= opts.animateFrom) {
        g.classList.add("draw-in");
        var delay = 120 + k++ * parseFloat(css("motion-pen-stagger"));
        Array.prototype.forEach.call(g.querySelectorAll("path, line"), function (path) {
          path.setAttribute("pathLength", "1");
          path.style.animationDelay = delay + "ms";
        });
      }
    });

    // Optional setting: dots on occupied points inside the pitch.
    if (opts.dots && opts.touched) {
      var dots = el("g", { "aria-hidden": "true" }, svg);
      Object.keys(opts.touched).forEach(function (key) {
        var p = key.split(",").map(Number);
        if (R.onBorder(p) || R.goalOf(p)) return;
        el("circle", { cx: p[0] * C, cy: p[1] * C, r: num("occupied-dot-radius"), fill: ink }, dots);
      });
    }

    // The ball: an inked dot with a pencil ring. A stuck ball gets a second, dashed ring.
    if (opts.ball) {
      var b = px(opts.ball), bg = el("g", { "aria-hidden": "true" }, svg), br = num("ball-radius");
      if (rc) bg.appendChild(rc.circle(b[0], b[1], br * 4, { stroke: ink, strokeWidth: 1.6, roughness: 0.9, seed: 31 }));
      else el("circle", { cx: b[0], cy: b[1], r: br * 2, fill: "none", stroke: ink, "stroke-width": 1.6 }, bg);
      if (opts.stuck) el("circle", { cx: b[0], cy: b[1], r: br * 3, fill: "none", stroke: ink, "stroke-width": 1.6, "stroke-dasharray": "4 4" }, bg);
      el("circle", { cx: b[0], cy: b[1], r: br, fill: ink }, bg);
    }

    // Targets: the points the ball may be passed to now. Pencil rings in the
    // pen of the player on turn; keyboard-focusable; tap area target-hit-radius.
    if (opts.targets && opts.targets.length) {
      var tg = el("g", { class: "targets" }, svg), tp = pen(opts.targetPlayer || 0);
      opts.targets.forEach(function (p) {
        var c = px(p), dx = p[0] - opts.ball[0], dy = p[1] - opts.ball[1];
        var t = el("g", { class: "target", role: "button", tabindex: "0", "aria-label": opts.dirName ? opts.dirName(dx, dy, !!R.goalOf(p)) : dx + "," + dy }, tg);
        el("circle", { class: "hit", cx: c[0], cy: c[1], r: num("target-hit-radius"), fill: "transparent" }, t);
        el("circle", { class: "focus", cx: c[0], cy: c[1], r: num("target-radius") * 2.6, fill: "none", stroke: ink, "stroke-width": 2, "stroke-dasharray": "3 3" }, t);
        el("circle", { class: "ring", cx: c[0], cy: c[1], r: num("target-radius"), fill: css("paper-sheet"), stroke: tp.color, "stroke-width": 2 }, t);
        function go(e) { e.preventDefault(); opts.onTarget && opts.onTarget(p); }
        t.addEventListener("click", go);
        t.addEventListener("keydown", function (e) { if (e.key === "Enter" || e.key === " ") go(e); });
      });
    }

    if (opts.ariaLabel) { svg.setAttribute("role", "img"); svg.setAttribute("aria-label", opts.ariaLabel); }
    if (opts.targets && opts.targets.length) svg.setAttribute("role", "group");
  }

  function text(svg, s, x, y, color) {
    var e = el("text", { x: x, y: y, "text-anchor": "middle", fill: color, "font-size": 21, "font-family": css("font-hand"), "font-weight": 700 }, svg);
    e.textContent = s;
  }

  // A short pen line used in legends and the design guide.
  function penSample(svg, player, seed) {
    scope = svg;
    clear(svg);
    svg.setAttribute("viewBox", "0 0 60 14");
    var rc = root.rough ? root.rough.svg(svg) : null, p = pen(player);
    line(rc, svg, 4, 7, 56, 7, { color: p.color, width: p.width, wobble: num("wobble"), seed: seed || 50 + player });
    scope = null;
  }

  root.PSBoard = { draw: draw, penSample: penSample, pen: pen, css: css, num: num };
})(this);
