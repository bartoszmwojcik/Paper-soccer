// The wasm identity test of the training mode (E59-S03, spec
// .ai/specs/2026-12-26-training-mode.md, Architecture › CI): the reactor's
// evaluate and verdict on the committed fixture game, against native
// `bot-tune grade --scheme 2 --no-ladder` (test/fixtures/training-game-N.csv
// and its --evals, training-game-N.jsonl, written by native-fixture.sh), at
// 20 000 and 200 000 nodes. Every Eval must equal native's JSON byte for byte
// (score, chance, fact, top, nodes, depth and the line), the Evals of the
// positions after the engine's move too (#400: built as the page builds them,
// from the line), and every Verdict the native row. Then the negative cases: passes that do not replay, a move that
// is not one complete move, a bad budget give an Error.
//
//   node wasm/run/identity.mjs [--budgets 20000,200000] [--dir web/engine] [--times FILE]
//
// --times writes one line per call (rung,op,k,ms) for the profiling note.
import { readFile, writeFile } from "node:fs/promises";
import { argv, exit } from "node:process";
import { loadEngine, defaultDir } from "./engine.mjs";

const opt = (name, dflt) => {
  const i = argv.indexOf(name);
  return i >= 0 ? argv[i + 1] : dflt;
};
const budgets = opt("--budgets", "20000,200000").split(",").map(Number);
const dir = opt("--dir", null) ?? defaultDir;
const timesFile = opt("--times", null);
const fixtures = new URL("../../test/fixtures/", import.meta.url);

const game = JSON.parse(await readFile(new URL("training-game.json", fixtures), "utf8"));
const engine = await loadEngine(dir);
let failures = 0;
const fail = (msg) => {
  failures++;
  console.log("FAIL " + msg);
};
const times = ["rung,op,k,ms"];

// the passes before complete move k, for k = 0 .. moves
const bounds = [0];
for (const n of game.moves) bounds.push(bounds[bounds.length - 1] + n);
const prefix = (k) => game.passes.slice(0, bounds[k]);
const moveOf = (k) => game.passes.slice(bounds[k], bounds[k + 1]);

const fmt = (x) => x.toFixed(6);

for (const n of budgets) {
  const csv = (await readFile(new URL(`training-game-${n}.csv`, fixtures), "utf8")).trim().split("\n");
  const header = csv[0].split(",");
  const rows = csv.slice(1).map((l) => Object.fromEntries(l.split(",").map((v, i) => [header[i], v])));
  const evals = new Map();
  const suggested = new Map(); // k → the Eval after the engine's move, when it is not the played one
  for (const l of (await readFile(new URL(`training-game-${n}.jsonl`, fixtures), "utf8")).trim().split("\n")) {
    const o = JSON.parse(l);
    // the Eval exactly as native rendered it: the text after "eval":
    (o.suggested ? suggested : evals).set(o.k, l.slice(l.indexOf('"eval":') + 7, -1));
  }
  const t0 = performance.now();
  // every position once, as the page does
  const got = new Map();
  let evalMs = 0;
  for (const k of evals.keys()) {
    const r = engine.evaluate(game.size, prefix(k), n);
    evalMs += r.ms;
    times.push(`${n},evaluate,${k},${r.ms.toFixed(1)}`);
    got.set(k, r);
    if (r.json !== evals.get(k)) fail(`${n} evaluate k=${k}:\n  wasm   ${r.json}\n  native ${evals.get(k)}`);
  }
  let verdictMs = 0;
  for (const row of rows) {
    const k = Number(row.k);
    const before = got.get(k)?.json;
    const after = got.get(k + 1)?.json;
    if (before === undefined || after === undefined) {
      fail(`${n} k=${k}: no evaluation`);
      continue;
    }
    // the position after the engine's move, as the page builds it: the passes
    // before the move plus the points of the line's first move, each pass from
    // the point before it (the first from the ball)
    let best = null, bestNodes = 0;
    if (suggested.has(k)) {
      const pre = prefix(k);
      let at = pre.length ? pre[pre.length - 1].to : game.passes[0].from;
      const extra = JSON.parse(before).line[0].map((to) => { const p = { from: at, to }; at = to; return p; });
      const s = engine.evaluate(game.size, pre.concat(extra), n);
      evalMs += s.ms;
      times.push(`${n},evaluate-suggested,${k},${s.ms.toFixed(1)}`);
      if (s.json !== suggested.get(k)) fail(`${n} evaluate suggested k=${k}:\n  wasm   ${s.json}\n  native ${suggested.get(k)}`);
      best = s.json;
      bestNodes = s.result.ended ? 0 : s.result.nodes;
    }
    // the page passes the Evals back as objects; the reactor takes them all
    const r = engine.verdict(game.size, prefix(k), moveOf(k), JSON.parse(before), after, best === null ? null : JSON.parse(best), n);
    verdictMs += r.ms;
    times.push(`${n},verdict,${k},${r.ms.toFixed(1)}`);
    const v = r.result;
    if (!v.ok) {
      fail(`${n} verdict k=${k}: ${r.json}`);
      continue;
    }
    // the last row of a game that ends with its move carries no evaluation
    // after it (the fixture ends with the game over), so nodes compare as they are
    const want = {
      k: row.k,
      side: row.side === "1" ? "first" : "second",
      verdict: row.verdict,
      exact: row.exact === "1",
      before: row.before,
      after: row.after,
      suggested: row.suggested,
      factBefore: row.fact_before,
      factAfter: row.fact_after,
      factSuggested: row.fact_suggested,
      top: row.top === "1",
      alt: row.alt === "" ? null : row.alt,
      only: row.only === "1",
      nodes: row.nodes,
      depth: row.depth,
    };
    const have = {
      k: String(v.k),
      side: v.side,
      verdict: v.verdict,
      exact: v.exact,
      before: fmt(v.before),
      after: fmt(v.after),
      suggested: v.suggested === null ? "" : fmt(v.suggested),
      factBefore: v.factBefore,
      factAfter: v.factAfter,
      factSuggested: v.factSuggested ?? "",
      top: v.top,
      alt: v.alt === null ? null : fmt(v.alt),
      only: v.only,
      // a native row also counts the evaluation after the engine's move
      nodes: String(v.nodes + bestNodes),
      depth: String(v.depth),
    };
    if (JSON.stringify(have) !== JSON.stringify(want)) fail(`${n} verdict k=${k}:\n  wasm   ${JSON.stringify(have)}\n  native ${JSON.stringify(want)}`);
    if (row.brilliant !== "0" || row.rungs !== "") fail(`${n} k=${k}: native row has a ladder`);
  }
  const s = (performance.now() - t0) / 1000;
  console.log(
    `${n} nodes: ${evals.size} evaluations (${(evalMs / 1000).toFixed(1)} s), ${rows.length} verdicts (${(verdictMs / 1000).toFixed(1)} s), ${s.toFixed(1)} s in all`,
  );
}

// negative cases: an Error, never a grade
const bad = [
  ["a pass that is not one step", () => engine.evaluate(game.size, [{ from: { x: 4, y: 5 }, to: { x: 4, y: 3 } }], 20000)],
  ["a pass that does not start at the ball", () => engine.evaluate(game.size, [{ from: { x: 1, y: 1 }, to: { x: 1, y: 2 } }], 20000)],
  ["a pass back along a line", () => engine.evaluate(game.size, [game.passes[0], { from: game.passes[0].to, to: game.passes[0].from }], 20000)],
  ["passes that are not JSON", () => engine.evaluate(game.size, "[{", 20000)],
  ["an unknown size", () => engine.evaluate("3x3", [], 20000)],
  ["a bad budget", () => engine.evaluate(game.size, [], 0)],
  ["a move that is not complete", () => {
    const k = game.moves.findIndex((m) => m > 1);
    const e0 = engine.evaluate(game.size, prefix(k), 2000).json;
    const e1 = engine.evaluate(game.size, prefix(k + 1), 2000).json;
    return engine.verdict(game.size, prefix(k), moveOf(k).slice(0, 1), e0, e1, null, 2000);
  }],
  ["passesBefore in the middle of a move", () => {
    const k = game.moves.findIndex((m) => m > 1);
    const e0 = engine.evaluate(game.size, prefix(k), 2000).json;
    return engine.verdict(game.size, game.passes.slice(0, bounds[k] + 1), moveOf(k).slice(1), e0, e0, null, 2000);
  }],
  ["an Eval that does not parse", () => engine.verdict(game.size, prefix(0), moveOf(0), "{}", "{}", null, 2000)],
  ["no best for a move that is not the engine's", () => {
    const k = [...Array(game.moves.length).keys()].find((j) => {
      const e = engine.evaluate(game.size, prefix(j), 2000).result;
      const pts = moveOf(j).map((p) => p.to);
      return !e.ended && e.line.length && JSON.stringify(e.line[0]) !== JSON.stringify(pts);
    });
    const e0 = engine.evaluate(game.size, prefix(k), 2000).json;
    const e1 = engine.evaluate(game.size, prefix(k + 1), 2000).json;
    return engine.verdict(game.size, prefix(k), moveOf(k), e0, e1, null, 2000);
  }],
];
for (const [what, f] of bad) {
  const r = f();
  if (r.result.ok !== false || typeof r.result.error !== "string") fail(`negative (${what}): ${r.json}`);
  else console.log(`error as expected (${what}): ${r.result.error}`);
}

if (timesFile) await writeFile(timesFile, times.join("\n") + "\n");
if (failures > 0) {
  console.log(`${failures} failures`);
  exit(1);
}
console.log("wasm identity: every evaluation and verdict equals native");
