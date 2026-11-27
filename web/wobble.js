/* wobble.js — our own hand-drawn line wobble (ADR 0001 §3; replaces Rough.js).
 *
 * Every function returns an SVG path "d" string. The shape depends only on the
 * arguments and the seed, so a line keeps its wobble across redraws, resizes and
 * theme changes. `wobble` comes from the design token of the same name:
 * 0 draws ruler-straight lines, 1 is the notebook look.
 */

/** A small seeded PRNG (mulberry32) returning numbers in [0, 1). */
export function random(seed) {
  let a = (seed >>> 0) || 0x9e3779b9;
  return function () {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const f = (n) => (Math.round(n * 100) / 100).toString();
const sym = (r) => r() * 2 - 1;

/* One wobbly stroke from A to B as a cubic curve: the ends wander a little,
 * the middle bows to one side like a quick pen stroke. `exact` keeps the ends
 * fixed (used for joined outlines). */
function stroke(x1, y1, x2, y2, wobble, r, exact, first) {
  const dx = x2 - x1, dy = y2 - y1, len = Math.hypot(dx, dy) || 1;
  const nx = -dy / len, ny = dx / len;
  const jitter = exact ? 0 : wobble * Math.min(1.6, len * 0.03);
  const bow = wobble * Math.min(len * 0.025, 2.2) * sym(r);
  const along = wobble * Math.min(len * 0.04, 2);
  const a = [x1 + sym(r) * jitter, y1 + sym(r) * jitter];
  const b = [x2 + sym(r) * jitter, y2 + sym(r) * jitter];
  const k1 = bow + sym(r) * wobble * 0.6, k2 = bow + sym(r) * wobble * 0.6;
  const c1 = [x1 + dx / 3 + nx * k1 + (dx / len) * sym(r) * along, y1 + dy / 3 + ny * k1 + (dy / len) * sym(r) * along];
  const c2 = [x1 + (2 * dx) / 3 + nx * k2, y1 + (2 * dy) / 3 + ny * k2];
  return (first ? "M" + f(a[0]) + " " + f(a[1]) : "") +
    " C" + f(c1[0]) + " " + f(c1[1]) + " " + f(c2[0]) + " " + f(c2[1]) + " " + f(b[0]) + " " + f(b[1]);
}

/** A single pen line. */
export function line(x1, y1, x2, y2, { wobble = 1, seed = 1 } = {}) {
  return stroke(x1, y1, x2, y2, wobble, random(seed), false, true).trim();
}

/** A joined pencil polyline (the pitch outline): corners stay exact. */
export function polyline(points, { wobble = 1, seed = 1 } = {}) {
  const r = random(seed);
  let d = "";
  for (let i = 1; i < points.length; i++) {
    const [x1, y1] = points[i - 1], [x2, y2] = points[i];
    d += stroke(x1, y1, x2, y2, wobble, r, true, i === 1);
  }
  return d.trim();
}

/* Catmull-Rom through the points, as cubic Bézier segments. */
function smooth(pts) {
  let d = "M" + f(pts[0][0]) + " " + f(pts[0][1]);
  for (let i = 0; i < pts.length - 1; i++) {
    const p0 = pts[Math.max(0, i - 1)], p1 = pts[i], p2 = pts[i + 1], p3 = pts[Math.min(pts.length - 1, i + 2)];
    d += " C" + f(p1[0] + (p2[0] - p0[0]) / 6) + " " + f(p1[1] + (p2[1] - p0[1]) / 6) + " " +
      f(p2[0] - (p3[0] - p1[0]) / 6) + " " + f(p2[1] - (p3[1] - p1[1]) / 6) + " " + f(p2[0]) + " " + f(p2[1]);
  }
  return d;
}

/** A pencil ellipse (ball ring, the circle round a deciding goal). It is drawn
 * in one go that overshoots its start a little, as a hand does. */
export function ellipse(cx, cy, w, h, { wobble = 1, seed = 1 } = {}) {
  const r = random(seed), n = 22;
  const start = r() * Math.PI * 2, over = 0.25 + r() * 0.25;
  const ph1 = r() * 6.28, ph2 = r() * 6.28, amp = 0.035 * wobble;
  const pts = [];
  for (let i = 0; i <= n; i++) {
    const t = start + (i / n) * (Math.PI * 2 + over);
    const k = 1 + amp * Math.sin(2 * t + ph1) + amp * 0.6 * Math.sin(3 * t + ph2) + (i === n ? amp : 0);
    pts.push([cx + Math.cos(t) * (w / 2) * k, cy + Math.sin(t) * (h / 2) * k]);
  }
  return smooth(pts);
}

/** Cross-hatching inside a rectangle (goal nets): two sets of diagonal strokes. */
export function hatch(x, y, w, h, { gap = 7, wobble = 1, seed = 1 } = {}) {
  const r = random(seed);
  let d = "";
  for (const dir of [1, -1]) {
    // Lines x' = c + dir * t; walk c so the lines cover the rectangle.
    for (let c = -h; c <= w + h; c += gap) {
      const pts = [];
      // Parametrise by v (0..h): point (x + c + dir * v, y + v), clipped to x..x+w.
      for (const v of [0, h]) pts.push([c + dir * v, v]);
      let [a, b] = pts;
      const clip = (p, q) => {
        const t0 = (0 - p[0]) / (q[0] - p[0]), t1 = (w - p[0]) / (q[0] - p[0]);
        let lo = Math.max(0, Math.min(t0, t1)), hi = Math.min(1, Math.max(t0, t1));
        if (lo >= hi) return null;
        return [[p[0] + (q[0] - p[0]) * lo, p[1] + (q[1] - p[1]) * lo], [p[0] + (q[0] - p[0]) * hi, p[1] + (q[1] - p[1]) * hi]];
      };
      const s = clip(a, b);
      if (!s || Math.hypot(s[1][0] - s[0][0], s[1][1] - s[0][1]) < 2) continue;
      d += " " + stroke(x + s[0][0], y + s[0][1], x + s[1][0], y + s[1][1], wobble * 0.5, r, false, true);
    }
  }
  return d.trim();
}
