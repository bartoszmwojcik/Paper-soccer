#!/usr/bin/env node
// replay.test.mjs — the cursor arithmetic of web/replay.js (E28), no browser.
//   node test/web/replay.test.mjs
// Run by `node web/check.mjs` (the "replay" check). Exit code: 0 pass, 1 failure.
import assert from "node:assert/strict";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const R = await import(pathToFileURL(join(here, "..", "..", "web", "replay.js")).href);

// Moves 0..3 with 1, 3, 1 and 2 passes: 7 passes.
const all = [0, 1, 1, 1, 2, 3, 3].map((move, i) => ({ from: { x: i, y: 0 }, to: { x: i + 1, y: 0 }, move }));
let failed = 0;
function test(name, fn) {
  try { fn(); console.log("  ok   " + name); } catch (e) { failed++; console.log("  FAIL " + name + "\n       " + e.message.split("\n").join("\n       ")); }
}
const at = (cursor, unit = "move") => Object.assign(R.create("k", all, unit), { cursor });

test("opens at the final position with the chosen unit", () => {
  const rp = R.create("k", all, "pass");
  assert.equal(rp.cursor, 7); assert.equal(rp.unit, "pass"); assert.ok(R.atEnd(rp));
  assert.equal(R.create("k", all, "bogus").unit, "move");
});
test("move ends follow the move index", () => assert.deepEqual(R.ends(all), [1, 4, 5, 7]));
test("end of a move", () => { assert.equal(R.endOfMove(all, 1), 4); assert.equal(R.endOfMove(all, 3), 7); assert.equal(R.endOfMove(all, 9), -1); });
test("by pass: one pass, clamped", () => {
  assert.equal(R.step(at(4), -1, "pass"), 3); assert.equal(R.step(at(4), 1, "pass"), 5);
  assert.equal(R.step(at(0), -1, "pass"), 0); assert.equal(R.step(at(7), 1, "pass"), 7);
});
test("by move: from a move end to the previous / next end", () => {
  assert.equal(R.step(at(4), -1, "move"), 1); assert.equal(R.step(at(4), 1, "move"), 5);
  assert.equal(R.step(at(1), -1, "move"), 0); assert.equal(R.step(at(0), 1, "move"), 1);
  assert.equal(R.step(at(7), 1, "move"), 7);
});
test("by move from mid-move: back to the start of the move, forward to its end", () => {
  assert.equal(R.step(at(2), -1, "move"), 1); assert.equal(R.step(at(3), -1, "move"), 1);
  assert.equal(R.step(at(2), 1, "move"), 4); assert.equal(R.step(at(6), 1, "move"), 7);
});
test("position: the empty board", () => {
  const p = R.position(at(0));
  assert.deepEqual([p.move, p.moves, p.pass, p.passes, p.moveIndex, p.atEnd], [0, 4, 0, 0, -1, false]);
});
test("position: mid-move and at the end", () => {
  let p = R.position(at(3));
  assert.deepEqual([p.move, p.moves, p.pass, p.passes, p.moveIndex], [2, 4, 2, 3, 1]);
  p = R.position(at(7));
  assert.deepEqual([p.move, p.moves, p.pass, p.passes, p.atEnd], [4, 4, 2, 2, true]);
});
test("a game with no pass: ruch 0 / 0", () => {
  const rp = R.create("k", [], "move");
  const p = R.position(rp);
  assert.deepEqual([p.move, p.moves, p.passes, p.atEnd], [0, 0, 0, true]);
  assert.equal(R.step(rp, 1, "move"), 0); assert.equal(R.step(rp, -1, "pass"), 0);
});
test("a partial last move (resigned mid-move) counts as one move", () => {
  const part = all.slice(0, 6); // move 3 has 1 of its passes
  const rp = R.create("k", part, "move");
  assert.deepEqual(R.ends(part), [1, 4, 5, 6]);
  assert.equal(R.position(rp).moves, 4);
  assert.equal(R.step(rp, -1, "move"), 5);
});
test("the shown prefix", () => assert.deepEqual(R.shownPasses(at(2)), all.slice(0, 2)));

console.log(failed ? `\nreplay.test: ${failed} failed` : "\nreplay.test: all passed");
process.exit(failed ? 1 : 0);
