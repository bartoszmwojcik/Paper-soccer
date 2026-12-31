/* board.js — the Board component: pitch, pens, highlighter, ball, targets,
 * optional occupied dots and the circle round a deciding goal.
 *
 * It only DRAWS what the server reported (ADR 0001 §6): the passes, the ball
 * and the legal points. It knows nothing about which pass is legal.
 *
 * Coordinates in, as in docs/api.md: x 0..width across, y 0..length goal to
 * goal, goal points at y = -1 and y = length + 1. With `flip` the board is
 * turned half a circle, so a human who plays second still attacks the goal at
 * the top of the screen.
 *
 * Every visual measure comes from tokens.css (read at draw time), so a theme
 * switch only needs a redraw. The non-colour cue between pens is the stroke
 * WIDTH: blue (first player) thick, red (second player) thin.
 *
 * A pass of a bot series' random opening (`opening`, E05 / D22) is drawn in
 * its seat's pen but dashed, so it never reads as a move the bot chose. A held pass
 * (`provisional`, #440: made but not confirmed yet) is dashed and lighter too.
 *
 * Training mode: proposal() draws the trainer's proposal (one complete move) in
 * the trainer's green pen, hollow (a paper core inside the green line), in a
 * layer of its own above the pens.
 */
import * as W from "./wobble.js";

const SVGNS = "http://www.w3.org/2000/svg";

let scope = null;
export function css(name) { return getComputedStyle(scope || document.documentElement).getPropertyValue("--" + name).trim(); }
export function num(name) { return parseFloat(css(name)); }

function el(name, attrs, parent) {
  const e = document.createElementNS(SVGNS, name);
  for (const k in attrs) e.setAttribute(k, attrs[k]);
  if (parent) parent.appendChild(e);
  return e;
}
function clear(svg) { while (svg.firstChild) svg.removeChild(svg.firstChild); }
function reducedMotion() { return matchMedia("(prefers-reduced-motion: reduce)").matches; }

/** Pen of a seat: 0 = first player (blue, thick), 1 = second player (red, thin). */
export function pen(seat) {
  return seat === 0
    ? { color: css("pen-blue"), width: num("stroke-pen-blue") }
    : { color: css("pen-red"), width: num("stroke-pen-red") };
}

function path(d, attrs, parent) { return el("path", Object.assign({ d, fill: "none", "stroke-linecap": "round", "stroke-linejoin": "round" }, attrs), parent); }

/* opts: {
 *   size: {width, length}, flip: bool, compact: bool, wobble?: number, padX?: number,
 *   passes: [{from, to, seat, move, opening?}], ball: {x,y} | null, lastMove: number | -1,
 *   animateFrom: index of the first pass drawn with the pen animation | -1,
 *   dots: bool, targets: [{x,y}], targetSeat: 0|1, onTarget(p), onMiss(p),
 *   labels: {top, bottom}, labelSeats?: {top, bottom} (seat whose pen colours each label),
 *   ariaLabel, dirName(dx, dy, goal) -> string (screen directions),
 *   goalMark: "top" | "bottom" | null (screen side), stuck: bool
 * } */
export function draw(svg, opts) {
  scope = svg;
  try { drawIn(svg, opts); } finally { scope = null; }
}

function drawIn(svg, opts) {
  clear(svg);
  const C = num("board-unit"), Wd = opts.size.width, L = opts.size.length;
  const wobble = opts.wobble != null ? opts.wobble : num("wobble");
  const padX = opts.padX != null ? opts.padX : num("board-pad-x");
  const pad = opts.compact ? { x: 10, top: C + 10, bottom: C + 10 } : { x: padX, top: 76, bottom: 76 };
  const vb = [-pad.x, -pad.top, Wd * C + 2 * pad.x, L * C + pad.top + pad.bottom];
  svg.setAttribute("viewBox", vb.join(" "));
  svg.dataset.flip = String(!!opts.flip);
  const view = (p) => (opts.flip ? [Wd - p.x, L - p.y] : [p.x, p.y]);
  const px = (p) => { const v = view(p); return [v[0] * C, v[1] * C]; };
  const ink = css("ink");
  const uid = "b" + Math.random().toString(36).slice(2, 8);
  const gl = Wd / 2 - 1, gh = Wd / 2 + 1;

  // Squared paper: one paper square per board square.
  const defs = el("defs", {}, svg);
  const pat = el("pattern", { id: uid + "sq", width: C, height: C, patternUnits: "userSpaceOnUse" }, defs);
  el("path", { d: "M " + C + " 0 L 0 0 0 " + C, fill: "none", stroke: css("grid"), "stroke-width": 1.2 }, pat);
  el("rect", { x: vb[0], y: vb[1], width: vb[2], height: vb[3], fill: "url(#" + uid + "sq)" }, svg);

  // Goal nets (cross-hatched), the pitch outline in pencil, the centre spot (R01).
  const deco = el("g", { "aria-hidden": "true" }, svg);
  [[gl, -1, 900], [gl, L, 901]].forEach(([x, y, seed]) => {
    path(W.hatch(x * C, y * C, (gh - gl) * C, C, { gap: 7, wobble: Math.min(wobble, 1), seed }), { stroke: ink, "stroke-width": 0.6, opacity: 0.75 }, deco);
  });
  const outline = [[0, 0], [gl, 0], [gl, -1], [gh, -1], [gh, 0], [Wd, 0], [Wd, L], [gh, L], [gh, L + 1], [gl, L + 1], [gl, L], [0, L], [0, 0]]
    .map(([x, y]) => [x * C, y * C]);
  path(W.polyline(outline, { wobble: Math.min(wobble, 1.2) * 0.7, seed: 777 }), { stroke: ink, "stroke-width": num("stroke-outline") }, deco);
  el("circle", { cx: (Wd / 2) * C, cy: (L / 2) * C, r: 3, fill: ink }, deco);

  if (!opts.compact && opts.labels) {
    // With `labelSeats` each label is written in the pen of the seat that scores there.
    const seats = opts.labelSeats || {};
    const labelInk = (seat) => (seat === 0 || seat === 1 ? pen(seat).color : ink);
    text(svg, opts.labels.top, (Wd / 2) * C, -1.45 * C, labelInk(seats.top), "label-top");
    text(svg, opts.labels.bottom, (Wd / 2) * C, (L + 1.85) * C, labelInk(seats.bottom), "label-bottom");
  }

  // The result: the goal that decided the game is circled in pencil.
  if (opts.goalMark) {
    const gy = opts.goalMark === "top" ? -0.5 * C : (L + 0.5) * C;
    path(W.ellipse((Wd / 2) * C, gy, (gh - gl + 1.2) * C, 1.25 * C, { wobble: 1.3, seed: 4242 }), { stroke: ink, "stroke-width": 2, class: "goal-mark" }, deco);
  }

  const passes = opts.passes || [];
  // Highlighter under the last move.
  const marks = el("g", { "stroke-linecap": "round", style: "mix-blend-mode:" + css("highlighter-blend"), "aria-hidden": "true" }, svg);
  passes.forEach((p) => {
    if (p.move !== opts.lastMove) return;
    const A = px(p.from), B = px(p.to);
    el("line", { x1: A[0], y1: A[1], x2: B[0], y2: B[1], stroke: css("highlighter"), "stroke-width": num("highlighter-width") }, marks);
  });

  // Pen lines: one stroke per pass, with a fixed seed per pass index.
  const lines = el("g", { "aria-hidden": "true", class: "pens" }, svg);
  const animate = opts.animateFrom != null && opts.animateFrom >= 0 && !reducedMotion();
  const stagger = parseFloat(css("motion-pen-stagger"));
  let k = 0;
  passes.forEach((p, i) => {
    const A = px(p.from), B = px(p.to), pn = pen(p.seat);
    const attrs = { stroke: pn.color, "stroke-width": pn.width, "data-seat": p.seat };
    if (p.opening) Object.assign(attrs, { class: "opening", "stroke-dasharray": dashes(pn.width) });
    // A held pass not confirmed yet (#440): dashed and lighter, for both players, never by colour alone.
    if (p.provisional) Object.assign(attrs, { class: "provisional", "stroke-dasharray": dashes(pn.width), opacity: 0.6 });
    const e = path(W.line(A[0], A[1], B[0], B[1], { wobble, seed: 101 + i * 13 }), attrs, lines);
    // The pen animation runs on stroke-dasharray, so a dashed pass appears at once.
    if (animate && i >= opts.animateFrom && !p.opening) {
      e.classList.add("draw-in");
      e.setAttribute("pathLength", "1");
      e.style.animationDelay = (60 + k++ * stagger) + "ms";
    }
  });

  // The trainer's proposal (E62, E63): a layer above the pens, below the targets, filled by proposal().
  const propLayer = el("g", { "aria-hidden": "true", class: "trainer-proposal", "pointer-events": "none" }, svg);
  svg.__proposal = { layer: propLayer, px, view, wobble, C, Wd };

  // Optional setting: dots on occupied points. Side points are occupied anyway
  // and are not dotted; the middle of a goal line (R12) is not a side point, so
  // it gets a dot only once a segment touches it.
  if (opts.dots) {
    const dots = el("g", { "aria-hidden": "true", class: "dots" }, svg), seen = new Set();
    passes.forEach((p) => [p.from, p.to].forEach((q) => {
      const key = q.x + "," + q.y;
      if (seen.has(key)) return;
      seen.add(key);
      if (q.y < 0 || q.y > L) return; // inside a goal
      const goalMiddle = q.x === Wd / 2 && (q.y === 0 || q.y === L);
      if (!goalMiddle && (q.x === 0 || q.x === Wd || q.y === 0 || q.y === L)) return;
      const c = px(q);
      el("circle", { cx: c[0], cy: c[1], r: num("occupied-dot-radius"), fill: ink, "data-x": q.x, "data-y": q.y }, dots);
    }));
  }

  // The ball: an inked dot with a pencil ring. A stuck ball gets a second, dashed ring.
  if (opts.ball) {
    const b = px(opts.ball), bg = el("g", { "aria-hidden": "true", class: "ball" }, svg), br = num("ball-radius");
    path(W.ellipse(b[0], b[1], br * 4, br * 4, { wobble: 0.9, seed: 31 }), { stroke: ink, "stroke-width": 1.6 }, bg);
    if (opts.stuck) el("circle", { cx: b[0], cy: b[1], r: br * 3, fill: "none", stroke: ink, "stroke-width": 1.6, "stroke-dasharray": "4 4" }, bg);
    el("circle", { cx: b[0], cy: b[1], r: br, fill: ink }, bg);
  }

  // Targets: the legal points from the server. Pencil rings in the pen of the
  // player on turn; keyboard-focusable. The tap area is a square of side
  // 2 × target-hit-radius, so neighbouring targets tile without a gap.
  const targets = opts.targets || [];
  if (targets.length) {
    const tg = el("g", { class: "targets" }, svg), tp = pen(opts.targetSeat || 0), hr = num("target-hit-radius");
    const bv = view(opts.ball);
    targets.forEach((p) => {
      const c = px(p), v = view(p), dx = v[0] - bv[0], dy = v[1] - bv[1];
      const goal = p.y < 0 || p.y > L;
      const t = el("g", { class: "target", role: "button", tabindex: "0", "data-x": p.x, "data-y": p.y,
        "aria-label": opts.dirName ? opts.dirName(dx, dy, goal) : dx + "," + dy }, tg);
      el("rect", { class: "hit", x: c[0] - hr, y: c[1] - hr, width: 2 * hr, height: 2 * hr, fill: "transparent" }, t);
      el("circle", { class: "focus", cx: c[0], cy: c[1], r: num("target-radius") * 2.6, fill: "none", stroke: ink, "stroke-width": 2, "stroke-dasharray": "3 3" }, t);
      el("circle", { class: "ring", cx: c[0], cy: c[1], r: num("target-radius"), fill: css("paper-sheet"), stroke: tp.color, "stroke-width": 2 }, t);
      const go = (e) => { e.preventDefault(); e.stopPropagation(); if (opts.onTarget) opts.onTarget({ x: p.x, y: p.y }); };
      t.addEventListener("click", go);
      t.addEventListener("keydown", (e) => { if (e.key === "Enter" || e.key === " ") go(e); });
    });
  }

  // A tap that misses every target: report the nearest board point (server coords).
  svg.onclick = opts.onMiss && !opts.compact ? (e) => {
    if (e.target.closest && e.target.closest(".target")) return;
    const m = svg.getScreenCTM();
    if (!m) return;
    const pt = svg.createSVGPoint();
    pt.x = e.clientX; pt.y = e.clientY;
    const q = pt.matrixTransform(m.inverse());
    const vx = Math.round(q.x / C), vy = Math.round(q.y / C);
    if (vx < 0 || vx > Wd || vy < -1 || vy > L + 1) return;
    opts.onMiss(opts.flip ? { x: Wd - vx, y: L - vy } : { x: vx, y: vy });
  } : null;

  // The verdict badge (training mode): an empty top layer, filled by badge().
  const badgeLayer = el("g", { "aria-hidden": "true", class: "badge-layer" }, svg);
  svg.__badge = { layer: badgeLayer, px, view, C, Wd, L };

  svg.setAttribute("role", targets.length ? "group" : "img");
  if (opts.ariaLabel) svg.setAttribute("aria-label", opts.ariaLabel);
}

function text(svg, s, x, y, color, cls) {
  const e = el("text", { x, y, "text-anchor": "middle", fill: color, "font-size": 21, "font-family": css("font-hand"), "font-weight": 700, class: cls || "" }, svg);
  e.textContent = s;
}

/* The dash pattern of an opening pass: dashes a few pen widths long. */
function dashes(width) { const d = Math.max(6, width * 2.6); return d + " " + d * 0.8; }

/** The trainer's proposal (E62, E63; spec 2026-12-26-training-mode › Addendum): `p` =
 * {start: {x,y}, pts: [{x,y}…], label?} — one complete move, the points the ball visits
 * from `start` (as the engine reports them; nothing is checked here), drawn in the trainer's
 * green pen, hollow: a wide green stroke with a paper core, so it never reads as either
 * player's solid pen or as an opening pass's dashes. A ring marks where the ball stops, with the
 * rung `label` beside it. `null` clears the layer. Only this layer is redrawn. */
export function proposal(svg, p) {
  const ctx = svg && svg.__proposal;
  if (!ctx) return;
  clear(ctx.layer);
  const pts = p && Array.isArray(p.pts) ? p.pts.filter((q) => q && typeof q.x === "number" && typeof q.y === "number") : [];
  ctx.layer.dataset.passes = String(p && p.start ? pts.length : 0);
  ctx.layer.dataset.label = p && pts.length ? p.label || "" : "";
  if (!pts.length || !p.start) return;
  scope = svg;
  try {
    const green = css("pen-trainer"), core = css("paper-sheet"), w = num("stroke-pen-trainer"), cw = num("stroke-pen-trainer-core");
    const g = el("g", { class: "proposal-move" }, ctx.layer);
    let at = p.start;
    pts.forEach((q, i) => {
      const A = ctx.px(at), B = ctx.px(q), d = W.line(A[0], A[1], B[0], B[1], { wobble: ctx.wobble * 0.6, seed: 901 + i * 11 });
      path(d, { stroke: green, "stroke-width": w, class: "proposal-pen" }, g);
      path(d, { stroke: core, "stroke-width": cw, class: "proposal-core" }, g);
      at = q;
    });
    const c = ctx.px(at), r = num("ball-radius") * 1.25;
    el("circle", { cx: c[0], cy: c[1], r, fill: core, stroke: green, "stroke-width": 3, class: "proposal-end" }, g);
    el("circle", { cx: c[0], cy: c[1], r: r * 0.4, fill: green }, g);
    if (p.label) {
      const v = ctx.view(at), dx = v[0] > ctx.Wd - 1.5 ? -1 : 1, x = c[0] + dx * (r + 6);
      const tx = el("text", { x, y: c[1] - r - 2, "text-anchor": dx > 0 ? "start" : "end", fill: green, stroke: core, "stroke-width": 3, "paint-order": "stroke",
        "font-size": 15, "font-family": css("font-text"), "font-weight": 700, class: "proposal-label" }, g);
      tx.textContent = p.label;
    }
  } finally { scope = null; }
}

/* The grade glyphs of the badge, as pen strokes in a box of ±10 around (0, 0), so they are
 * centred by their own shape and not by a font's metrics. Each part: [path, dots]; the
 * star is filled. "?" and "!" are drawn at an offset `ox` and scale `s` to pair them. */
const QUERY = (ox, s) => ["M" + (ox - 3.6 * s) + " " + -3.8 * s + " C" + (ox - 3.6 * s) + " " + -8.6 * s + " " + (ox + 3.8 * s) + " " + -8.6 * s + " " +
  (ox + 3.8 * s) + " " + -3.8 * s + " C" + (ox + 3.8 * s) + " " + -0.6 * s + " " + ox + " " + -0.8 * s + " " + ox + " " + 2.6 * s, [[ox, 6.6 * s]]];
const BANG = (ox, s) => ["M" + ox + " " + -7.5 * s + " L" + (ox + 0.3 * s) + " " + 2.6 * s, [[ox + 0.2 * s, 6.6 * s]]];
const GLYPHS = {
  best: [["M0 -8 L2.4 -2.6 8 -2.4 3.6 1.2 5.2 7 0 3.8 -5.2 7 -3.6 1.2 -8 -2.4 -2.4 -2.6 Z", []]],
  only: [BANG(0, 1)],
  good: [["M-6 0.5 L-1.8 5.5 L7 -6.5", []]],
  inaccuracy: [QUERY(-3.4, 0.85), BANG(4.4, 0.85)],
  mistake: [QUERY(0, 1)],
  blunder: [QUERY(-4.2, 0.82), QUERY(4.4, 0.82)],
  "missed-win": [["M-5.5 -5.5 L5.5 5.5 M5.6 -5.4 L-5.4 5.6", []]],
};
/* Pencil → ink, by the analysis depth: 1 = 20k (a dashed sketch), 2 = 200k (a solid ring),
 * 3 = 1M (a thicker ring), 4 = a proof (a double ring, a seal). */
const INK = { 1: { width: 1.2, opacity: 0.6, dash: true }, 2: { width: 1.5, opacity: 0.85 }, 3: { width: 2.1, opacity: 1 }, 4: { width: 1.7, opacity: 1, seal: true } };

/** The verdict badge (training mode): a pen-drawn ring beside the point a move ended on,
 * with the grade's glyph inside, both in the grade's colour (--grade-<mark>); the ring is
 * filled with paper, so the lines beneath do not show through. `b` = {at: {x,y}, mark,
 * icon (kept in data-icon), depth: 0…3, proof?: bool, seed?: the move, delay?: ms before it
 * pops in} or null (clears it). A mark without a glyph ("—" grades) draws nothing.
 * How deep the analysis went shows in the ring (INK). A deeper rung with the same grade
 * inks the ring in place, without a second pop; a new grade pops in afresh.
 * It sits up and to the right of the point, or inwards near the board's edge. Only this
 * layer is redrawn, so the pens and their animation are untouched. */
export function badge(svg, b) {
  const ctx = svg && svg.__badge;
  if (!ctx) return;
  const spot = b && b.at && GLYPHS[b.mark] ? [b.seed || 0, b.at.x, b.at.y, b.mark].join("|") : "";
  const level = !spot ? 0 : b.proof ? 4 : Math.max(1, Math.min(3, b.depth || 1));
  const layer = ctx.layer, same = !!spot && layer.dataset.spot === spot;
  // The same badge again (a burst of trainer events): leave it, so it does not pop twice.
  if ((same || !spot && !layer.dataset.spot) && layer.dataset.level === String(level)) return;
  layer.dataset.spot = spot;
  layer.dataset.level = String(level);
  if (!spot) { clear(layer); return; }
  scope = svg;
  try {
    const C = ctx.C, v = ctx.view(b.at), c = ctx.px(b.at), r = C * 0.294;
    const dx = v[0] > ctx.Wd - 1 ? -1 : 1, dy = v[1] < 0.5 ? 1 : -1;
    const x = c[0] + dx * C * 0.55, y = c[1] + dy * C * 0.55;
    const ink = INK[level], color = css("grade-" + b.mark), seed = 600 + (b.seed || 0) * 17;
    // Only deeper: the badge stays (its opacity eases, app.css › .badge) and is redrawn inside.
    let g = same ? layer.firstChild : null;
    if (!g) { clear(layer); g = el("g", { class: "badge" }, layer); }
    g.setAttribute("data-mark", b.mark);
    g.setAttribute("data-icon", b.icon || "");
    g.setAttribute("data-depth", String(b.depth || 0));
    g.setAttribute("data-ink", String(level));
    g.style.opacity = String(ink.opacity);
    clear(g);
    const inner = el("g", same ? {} : { class: "badge-pop", style: "transform-origin:" + x + "px " + y + "px;animation-delay:" + Math.max(0, b.delay || 0) + "ms" }, g);
    el("circle", { cx: x, cy: y, r: r * 0.98, fill: css("paper-sheet") }, inner);
    const ring = path(W.ellipse(x, y, 2 * r, 2 * r, { wobble: 1, seed }), { stroke: color, "stroke-width": ink.width }, inner);
    if (ink.dash) ring.setAttribute("stroke-dasharray", (C * 0.065).toFixed(1) + " " + (C * 0.055).toFixed(1));
    if (ink.seal) path(W.ellipse(x, y, 2 * r + C * 0.11, 2 * r + C * 0.11, { wobble: 1, seed: seed + 3 }), { stroke: color, "stroke-width": 1.1 }, inner);
    const s = r / 12, tilt = (W.random(seed)() - 0.5) * 8;
    const glyph = el("g", { transform: "translate(" + x + " " + y + ") scale(" + s.toFixed(3) + ") rotate(" + tilt.toFixed(1) + ")" }, inner);
    for (const [d, dots] of GLYPHS[b.mark]) {
      path(d, { stroke: color, "stroke-width": (1.8 / s).toFixed(2), fill: b.mark === "best" ? color : "none" }, glyph);
      for (const [cx, cy] of dots) el("circle", { cx, cy, r: 1.25, fill: color }, glyph);
    }
  } finally { scope = null; }
}

/** A short pen line used in legends; `dashed` draws it as an opening pass. */
export function penSample(svg, seat, seed, dashed) {
  scope = svg;
  try {
    clear(svg);
    svg.setAttribute("viewBox", "0 0 60 14");
    const p = pen(seat), attrs = { stroke: p.color, "stroke-width": p.width };
    if (dashed) attrs["stroke-dasharray"] = dashes(p.width);
    path(W.line(4, 7, 56, 7, { wobble: num("wobble"), seed: seed || 50 + seat }), attrs, svg);
  } finally { scope = null; }
}
