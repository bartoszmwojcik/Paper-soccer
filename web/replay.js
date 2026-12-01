/* replay.js — move replay after the end (E28, brief Key flows › Move replay).
 *
 * A replay is a cursor over the finished Game's or Match's `passes`: the board
 * shows `passes.slice(0, cursor)`. Nothing here knows a rule: move boundaries
 * come from each pass's `move` index, as the server reported it (N05: no
 * request, no wire-format change). Used by the result screen and, in creator
 * mode, by a finished match on the match screen.
 *
 * The step unit is a whole move or a single pass (D15). Stepping back by a move
 * from a mid-move position goes to the start of that move; forward, to its end.
 */

/** A replay over `all` (view passes, each with `move`), opened at the final position. */
export function create(key, all, unit) {
  return { key, all, cursor: all.length, unit: unit === "pass" ? "pass" : "move", playing: false, gen: 0 };
}

/* Cursor positions that end a move, in order. The last one is all.length. */
export function ends(all) {
  const out = [];
  all.forEach((p, i) => { if (i === all.length - 1 || all[i + 1].move !== p.move) out.push(i + 1); });
  return out;
}

/* The cursor that shows the position right after the move with index `move`. */
export function endOfMove(all, move) {
  let c = -1;
  all.forEach((p, i) => { if (p.move === move) c = i + 1; });
  return c;
}

const clamp = (c, all) => Math.max(0, Math.min(all.length, c));

/** The cursor one step away (dir -1 or +1) by `unit`. */
export function step(rp, dir, unit) {
  const all = rp.all, c = rp.cursor;
  if (unit === "pass") return clamp(c + dir, all);
  const stops = [0].concat(ends(all));
  if (dir > 0) { const n = stops.find((s) => s > c); return n === undefined ? all.length : n; }
  let back = 0;
  stops.forEach((s) => { if (s < c) back = s; });
  return back;
}

/** Where the cursor stands: the move ordinal (1-based, 0 at the empty board) and
 * the pass within that move, out of the totals. */
export function position(rp) {
  const all = rp.all, c = rp.cursor, e = ends(all);
  const total = e.length;
  if (c === 0) return { move: 0, moves: total, pass: 0, passes: 0, moveIndex: -1, atEnd: c === all.length };
  const mi = all[c - 1].move;
  const ord = e.findIndex((s) => s >= c);
  const start = ord > 0 ? e[ord - 1] : 0;
  return { move: ord + 1, moves: total, pass: c - start, passes: e[ord] - start, moveIndex: mi, atEnd: c === all.length };
}

export const atEnd = (rp) => rp.cursor === rp.all.length;
export const shownPasses = (rp) => rp.all.slice(0, rp.cursor);
