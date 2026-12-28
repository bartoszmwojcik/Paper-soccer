// stub-engine.mjs — a stand-in for web/engine/worker.mjs in the UI tests: a module
// Worker that speaks docs/engine-protocol.md without the wasm engine. mock-server.mjs
// serves it at /engine/worker.mjs with --stub-engine. TEST TOOL ONLY: its answers are
// canned and deterministic (no search, no rules), shaped like the real reactor's:
//   evaluate  {ok, ended: false, toMove: "first", chance, line, …}; chance grows with the
//             number of passes and with the rung; the empty 8x8 board alone is proven (fact "W", endIn 3, #380); the line is two made-up moves from the ball (the last
//             pass's `to`, or the centre of the size).
//             A position whose last pass goes straight up (the stub's own move) scores 600 less
//             for the side to move, so the engine's move is better for the mover by more than the pass-count term can undo (~7 points or more) (#400).
//   verdict   "mistake" (not exact) at 20k and 200k, "good" at 1M; `top: false`, so the
//             page shows "Lepszy był"; before/after/suggested are the mover's chances from the
//             Evals (suggested from `best`, the position after the engine's move; = after when
//             `best` is null, the engine's own move), factSuggested "-" (or from an ended best).
// It is ready after 150 ms (so "Wczytuję analizę…" shows for a moment) and answers one
// job at a time, 1M jobs after 250 ms, the others after 10 ms.
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let queue = sleep(150).then(() => postMessage({ ready: true }));

function ballOf(size, passes) {
  if (passes.length) return passes[passes.length - 1].to;
  const [length, width] = String(size).split("x").map(Number);
  return { x: width / 2, y: length / 2 };
}

function evaluate(job) {
  const n = job.passes.length, b = ballOf(job.size, job.passes);
  const up = { x: b.x, y: b.y - 1 }, side = { x: b.x > 0 ? b.x - 1 : b.x + 1, y: b.y - 1 };
  // The empty 8x8 board is "proven" (#380): a win for the first player in 3 complete
  // moves (2 of its own); every other position is open (endIn null).
  if (n === 0 && job.size === "8x8") return {
    ok: true, ended: false, toMove: "first", single: false, score: 999997, chance: 1, fact: "W", solved: true, endIn: 3,
    top: "0000000000000000", nodes: job.budget, depth: 5, line: [[up], [side]]
  };
  // A deeper rung says a little more for the side to move, so the page's rungs differ.
  const last = n ? job.passes[n - 1] : null, upLast = !!last && last.to.x === last.from.x && last.to.y === last.from.y - 1;
  const score = (n % 9) * 40 - 120 + (job.budget >= 1000000 ? 400 : job.budget >= 200000 ? 200 : 0) - (upLast ? 600 : 0);
  return {
    ok: true, ended: false, toMove: "first", single: false, score,
    chance: Number((1 / (1 + Math.exp(-score / 1000))).toFixed(6)), fact: "-", solved: false, endIn: null,
    top: "0000000000000000", nodes: job.budget, depth: 5, line: [[up], [side]]
  };
}

function verdict(job) {
  const deep = job.budget >= 1000000, after = 1 - job.after.chance, best = job.best;
  const suggested = !best ? after : best.ended ? (best.winner === "first" ? 0 : 1) : 1 - best.chance;
  return {
    ok: true, k: 0, side: "first", verdict: deep ? "good" : "mistake", exact: false,
    before: job.before.chance, after, suggested, factBefore: "-", factAfter: "-",
    factSuggested: best && best.ended ? (suggested === 1 ? "W" : "L") : "-",
    top: false, alt: null, only: false, nodes: job.budget, depth: 5
  };
}

onmessage = (ev) => {
  const job = ev.data;
  queue = queue.then(async () => {
    await sleep(job.budget >= 1000000 ? 250 : 10);
    const result = job.op === "evaluate" ? evaluate(job) : job.op === "verdict" ? verdict(job) : { ok: false, error: "unknown op" };
    postMessage({ id: job.id, result, ms: 5 });
  });
};
