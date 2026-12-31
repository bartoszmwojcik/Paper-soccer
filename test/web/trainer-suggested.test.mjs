#!/usr/bin/env node
// trainer-suggested.test.mjs — the trainer's comparison of the positions after both moves
// (#400; docs/engine-protocol.md › Verdict, verdict(…, best, …)) with a fake Worker, no browser:
// web/trainer.js queues one evaluate for the position after the engine's move (the right
// passes, before the verdict, cache key by position), sends it as `best` (null for the engine's
// own move), keeps a proof or a game over there on every rung, counts its failure as the move's,
// and exposes it as t.suggested(k); showBetter's 2-point rule and playerChance's numbers; and
// web/engine/worker.mjs passing `best` to the reactor before the budget.
//   node test/web/trainer-suggested.test.mjs      (ui.test.mjs runs it first, so check.mjs does)
// Exports run() → the list of failed checks; run directly it prints them and exits 1 on any.
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const WEB = join(dirname(fileURLToPath(import.meta.url)), "..", "..", "web");

export async function run(log = () => {}) {
  const T = await import(pathToFileURL(join(WEB, "trainer.js")).href);
  const W = await import(pathToFileURL(join(WEB, "engine", "worker.mjs")).href);
  const bad = [];
  let passed = 0;
  const expect = (cond, what, got) => { if (cond) { passed++; log("  ok   " + what); } else { bad.push(what + (got !== undefined ? " — got " + JSON.stringify(got) : "")); log("  FAIL " + what); } };
  const settle = async () => { for (let i = 0; i < 400; i++) await new Promise((r) => setImmediate(r)); };

  /* Synthetic passes along y = 0 (the trainer reads no geometry): [by, passesInMove] each. */
  const game = (spec) => {
    const out = []; let x = 0;
    spec.forEach(([by, n], move) => {
      for (let j = 0; j < n; j++) { out.push({ from: { x, y: 0 }, to: { x: x + 1, y: 0 }, by, move, bounce: j < n - 1 }); x++; }
    });
    return out;
  };
  const ballOf = (ps) => (ps.length ? ps[ps.length - 1].to : null);
  // Every position's line goes down from the ball (y + 1, then y + 2): never a played move.
  const lineFrom = (b) => [[{ x: b.x, y: b.y + 1 }, { x: b.x, y: b.y + 2 }], [{ x: b.x + 1, y: b.y + 2 }]];
  const evalOf = (msg, extra = {}) => ({ ok: true, ended: false, toMove: "first", single: false, score: 0, chance: 0.5, fact: "-", solved: false, endIn: null,
    top: "0", nodes: msg.budget, depth: 1, line: lineFrom(ballOf(msg.passes) || { x: 0, y: 0 }), ...extra });
  const verdictOf = (msg, extra = {}) => ({ ok: true, k: 0, side: "first", verdict: "mistake", exact: false, before: 0.5, after: 0.4,
    suggested: msg.best ? 0.55 : 0.4, factBefore: "-", factAfter: "-", factSuggested: "-", top: !msg.best, alt: null, only: false, nodes: 1, depth: 1, ...extra });
  // A position after the engine's move: its last pass goes down (y grows).
  const isSug = (msg) => msg.op === "evaluate" && msg.passes.length > 0 && msg.passes[msg.passes.length - 1].to.y !== 0;

  function fakeFactory(respond) {
    const f = { sent: [] };
    f.make = () => {
      const w = {
        terminated: false, onmessage: null, onerror: null,
        postMessage(msg) {
          f.sent.push(msg);
          setImmediate(() => {
            if (w.terminated) return;
            const r = respond(msg);
            if (r) w.onmessage && w.onmessage({ data: { id: msg.id, result: r, ms: 10 } });
          });
        },
        terminate() { w.terminated = true; },
      };
      setImmediate(() => { if (!w.terminated && w.onmessage) w.onmessage({ data: { ready: true } }); });
      return w;
    };
    return f;
  }
  const answer = (sug = (m) => evalOf(m)) => (msg) => (msg.op === "verdict" ? verdictOf(msg) : isSug(msg) ? sug(msg) : evalOf(msg));

  // 1. One evaluate for the position after the engine's move, before the verdict, with its passes.
  {
    const ps = game([["human", 1], ["bot", 2]]);
    const f = fakeFactory(answer());
    const t = T.createTrainer({ size: "10x8", passes: ps, mode: "game", workerFactory: f.make, constants: { rungs: [20000], earlyMoves: 0 } });
    await settle();
    const ops = f.sent.map((m) => (m.op === "verdict" ? "v" + m.passesBefore.length : isSug(m) ? "s" + m.passes.length : "e" + m.passes.length));
    // the human's move first: e0, e1, then s(0+2) for the position after its engine's move, then its verdict
    expect(JSON.stringify(ops.slice(0, 4)) === JSON.stringify(["e0", "e1", "s2", "v0"]), "the suggested position is evaluated after both positions and before the verdict", ops);
    const s0 = f.sent.find((m) => isSug(m) && m.passes.length === 2);
    expect(!!s0 && JSON.stringify(s0.passes) === JSON.stringify([{ from: { x: 0, y: 0 }, to: { x: 0, y: 1 } }, { from: { x: 0, y: 1 }, to: { x: 0, y: 2 } }]),
      "move 0: the engine's move starts from the game's first pass's `from` (the ball of the empty board), each pass from the point before it", s0 && s0.passes);
    const s1 = f.sent.find((m) => isSug(m) && m.passes.length === 3);
    expect(!!s1 && JSON.stringify(s1.passes.slice(0, 1)) === JSON.stringify([{ from: { x: 0, y: 0 }, to: { x: 1, y: 0 } }]) && s1.passes[1].from.x === 1 && s1.passes[1].from.y === 0 && s1.passes[2].to.y === 2,
      "move 1: position 1's passes plus the engine's move from its ball (the last pass's `to`)", s1 && s1.passes);
    const v0 = f.sent.find((m) => m.op === "verdict" && m.passesBefore.length === 0);
    expect(!!v0 && v0.best && v0.best.nodes === 20000 && v0.best.line[0][0].y === 3, "the verdict carries the suggested position's Eval as `best`", v0 && v0.best);
    expect(f.sent.filter(isSug).length === 2 && f.sent.filter((m) => m.op === "verdict").length === 2, "one suggested evaluate per move and rung", ops);
    const st = t.suggested(0);
    expect(!!st && st.eval && st.label === "20k" && st.depth === 1 && !st.running && st.failed === null && st.k === 0, "t.suggested(k): the suggested position's state at its rung", st);
    expect(t.suggested(5) === null, "t.suggested of no move is null");
    t.close();
  }

  // 2. The engine's own move: no extra evaluate, `best: null`; t.suggested is the position after it.
  {
    const ps = game([["human", 2]]);
    const f = fakeFactory((msg) => (msg.op === "verdict" ? verdictOf(msg) : evalOf(msg, msg.passes.length === 0 ? { line: [[{ x: 1, y: 0 }, { x: 2, y: 0 }]] } : {})));
    const t = T.createTrainer({ size: "10x8", passes: ps, mode: "review", workerFactory: f.make, constants: { rungs: [20000], earlyMoves: 0 } });
    await settle();
    const v = f.sent.find((m) => m.op === "verdict");
    expect(f.sent.filter(isSug).length === 0 && f.sent.length === 3, "the engine's own move asks for no further evaluate", f.sent.map((m) => m.op + m.passes?.length));
    expect(!!v && v.best === null && "best" in v, "the engine's own move: the verdict sends `best: null`", v && v.best);
    const st = t.suggested(0), p1 = t.position(1);
    expect(!!st && st.i === 1 && st.eval === p1.eval, "t.suggested of the engine's own move is the position after the played move", st);
    t.close();
  }

  // 3. Breadth first by rung, also for the suggested position; a new line at a deeper rung, a new key.
  {
    const ps = game([["human", 1]]);
    // The line at 200k goes another way, so the suggested position differs between the rungs.
    const f = fakeFactory((msg) => (msg.op === "verdict" ? verdictOf(msg) : isSug(msg) ? evalOf(msg) :
      evalOf(msg, msg.budget >= 200000 && msg.passes.length === 0 ? { line: [[{ x: 0, y: 1 }, { x: 1, y: 1 }]] } : {})));
    const t = T.createTrainer({ size: "10x8", passes: ps, mode: "review", workerFactory: f.make, constants: { rungs: [20000, 200000], earlyMoves: 0 } });
    await settle();
    const sug = f.sent.filter(isSug).map((m) => m.budget + ":" + m.passes.map((p) => p.to.x + "," + p.to.y).join(" "));
    expect(JSON.stringify(sug) === JSON.stringify(["20000:0,1 0,2", "200000:0,1 1,1"]), "each rung evaluates the suggested position of its own line", sug);
    const budgets = f.sent.map((m) => m.budget);
    expect(budgets.every((b, i) => i === 0 || budgets[i - 1] <= b), "breadth first by rung", budgets);
    const st = t.suggested(0);
    expect(st.label === "200k" && st.eval.nodes === 200000, "t.suggested follows the deepest line (a proposal's green move)", st);
    // the review's review comment on #401: a better move is drawn from its verdict's rung
    const at20 = t.suggested(0, 20000);
    expect(!!at20 && at20.lineBudget === 20000 && JSON.stringify(at20.pts) === JSON.stringify([{ x: 0, y: 1 }, { x: 0, y: 2 }]) && at20.eval.nodes === 20000,
      "t.suggested(k, b): the move and the position of the line at rung b", at20);
    expect(JSON.stringify(st.pts) === JSON.stringify([{ x: 0, y: 1 }, { x: 1, y: 1 }]) && st.lineBudget === 200000, "t.suggested(k): the deepest line's move", st);
    t.close();
  }

  // 3b. The review of #401: position 0 climbs to 200k while it is the live position; the move then
  // played from it is early (20k only). Its better move is the 20k line's, the one its verdict
  // judged, not the deeper line; a training game runs no extra job for the deeper line.
  {
    const ps = game([["human", 1]]);
    const f = fakeFactory((msg) => (msg.op === "verdict" ? verdictOf(msg) : isSug(msg) ? evalOf(msg) :
      evalOf(msg, msg.budget >= 200000 && msg.passes.length === 0 ? { line: [[{ x: 0, y: 1 }, { x: 1, y: 1 }]] } : {})));
    const t = T.createTrainer({ size: "10x8", passes: [], mode: "game", workerFactory: f.make, constants: { rungs: [20000, 200000], earlyMoves: 10 } });
    await settle();
    expect(t.position(0).budget === 200000, "the live empty board climbed to 200k", t.position(0));
    t.setPasses(ps);
    await settle();
    const m = t.move(0);
    expect(m.budget === 20000 && !!m.verdict, "the early move's verdict is at 20k", m);
    const sg = t.suggested(0, m.budget);
    expect(!!sg && sg.lineBudget === 20000 && JSON.stringify(sg.pts) === JSON.stringify([{ x: 0, y: 1 }, { x: 0, y: 2 }]) && sg.eval && sg.eval.nodes === 20000,
      "the better move and its bar: the 20k line's move and position", sg);
    expect(t.suggested(0).lineBudget === 200000, "without a rung: the deepest line (a proposal)", t.suggested(0));
    const deeper = f.sent.filter((x) => isSug(x) && x.passes[x.passes.length - 1].to.x === 1);
    expect(deeper.length === 0, "no evaluation for the deeper line's position in a training game", deeper.length);
    t.close();
  }

  // 4. A proven suggested position is kept on every rung: no deeper search, the lower verdict graded again.
  {
    const ps = game([["human", 1]]);
    let proveAt = 200000;
    const f = fakeFactory((msg) => {
      if (msg.op === "verdict") return verdictOf(msg, msg.best && msg.best.fact === "L" ? { factSuggested: "W", suggested: 1 } : {});
      if (isSug(msg)) return msg.budget >= proveAt ? evalOf(msg, { fact: "L", solved: true, chance: 0, endIn: 2 }) : evalOf(msg);
      return evalOf(msg);
    });
    // Prove it at 200k only after the 20k verdict (one rung at a time: rungs [20k] first).
    const cache = new Map();
    const a = T.createTrainer({ size: "10x8", passes: ps, mode: "review", workerFactory: f.make, cache, constants: { rungs: [20000, 200000], earlyMoves: 0 } });
    await settle();
    a.close();
    const vKeys = () => [...cache.keys()].filter((k) => k.startsWith("v|"));
    expect(vKeys().length === 2, "both rungs graded", vKeys());
    // The other side's proof (fact "L" for the side to move after the engine's move) is the mover's proven win.
    const sk = [...cache.keys()].filter((k) => k.startsWith("e|") && k.endsWith("|0,1 0,2"));
    expect(sk.length === 2 && sk.every((k) => cache.get(k).fact === "L"), "a proof found at 200k for the suggested position is stored on every rung (lower included)", sk);
    // Proven at the first rung: nothing deeper runs for it.
    const cache2 = new Map(); proveAt = 20000; f.sent.length = 0;
    const b = T.createTrainer({ size: "10x8", passes: ps, mode: "review", workerFactory: f.make, cache: cache2, constants: { rungs: [20000, 200000], earlyMoves: 0 } });
    await settle();
    const sugJobs = f.sent.filter(isSug).map((m) => m.budget);
    expect(JSON.stringify(sugJobs) === JSON.stringify([20000]), "a proven suggested position runs no deeper search", sugJobs);
    b.close();
    // A verdict graded before the proof (factSuggested "-") is dropped once the proof arrives.
    const cache3 = new Map(); f.sent.length = 0; proveAt = 200000;
    const c = T.createTrainer({ size: "10x8", passes: ps, mode: "review", workerFactory: f.make, cache: cache3, constants: { rungs: [20000, 200000], earlyMoves: 0 } });
    await settle();
    const v20 = f.sent.filter((m) => m.op === "verdict" && m.passesBefore.length === 0).map((m) => m.budget);
    const again = f.sent.filter((m) => m.op === "verdict")[1];
    expect(JSON.stringify(v20) === JSON.stringify([20000, 20000, 200000]) && again.best.fact === "L" && c.move(0).verdict.factSuggested === "W",
      "the 20k verdict graded without the proof is graded again after it, with the proof as `best`", v20);
    c.close();
  }

  // 5. An ended suggested position (the engine's move ends the game) is kept on every rung; its failure is the move's.
  {
    const ps = game([["human", 1]]);
    const f = fakeFactory((msg) => (msg.op === "verdict" ? verdictOf(msg) : isSug(msg) ? { ok: true, ended: true, winner: "first" } : evalOf(msg)));
    const t = T.createTrainer({ size: "10x8", passes: ps, mode: "review", workerFactory: f.make, constants: { rungs: [20000, 200000], earlyMoves: 0 } });
    await settle();
    const sugJobs = f.sent.filter(isSug).map((m) => m.budget);
    const vs = f.sent.filter((m) => m.op === "verdict");
    expect(JSON.stringify(sugJobs) === JSON.stringify([20000]) && vs.length === 2 && vs.every((v) => v.best && v.best.ended),
      "an ended answer is kept on every rung: asked once, sent as `best` at both", { sugJobs, best: vs.map((v) => v.best) });
    const st = t.suggested(0);
    expect(st.eval.ended && st.label === "proof" && st.depth === 3, "t.suggested of a game over: a proof", st);
    t.close();
    const g = fakeFactory((msg) => (isSug(msg) ? { ok: false, error: "refused" } : msg.op === "verdict" ? verdictOf(msg) : evalOf(msg)));
    const u = T.createTrainer({ size: "10x8", passes: ps, mode: "review", workerFactory: g.make, constants: { rungs: [20000], earlyMoves: 0 } });
    await settle();
    expect(u.move(0).status === "error" && u.move(0).failed === "error" && g.sent.every((m) => m.op !== "verdict"), "a refused suggested evaluation is the move's failure: no verdict", u.move(0));
    expect(u.suggested(0).failed === "error" && !u.suggested(0).eval, "t.suggested says it failed", u.suggested(0));
    u.close();
  }

  // 6. showBetter: the 2-point rule; playerChance: the better move's chance first.
  {
    const st = (v, human = true, mark = "mistake") => ({ human, mark, verdict: { top: false, factBefore: "-", factAfter: "-", factSuggested: "-", before: 0.6, ...v } });
    expect(!T.showBetter(st({ suggested: 0.5, after: 0.5 })), "equal results: no better move");
    expect(!T.showBetter(st({ suggested: 0.52, after: 0.5 })), "2 points better: not shown");
    expect(T.showBetter(st({ suggested: 0.53, after: 0.5 })), "3 points better: shown");
    expect(T.showBetter(st({ suggested: 1, after: 1, factSuggested: "W", factAfter: "-" })), "a proven win given up: shown");
    expect(T.showBetter(st({ suggested: 0.97, after: 0.96, factBefore: "W", factAfter: "-" })), "a win proven before the move and given up: shown, whatever the gap");
    expect(!T.showBetter(st({ suggested: 0.9, after: 0.5, factBefore: "L" })), "from a proven loss: never");
    expect(!T.showBetter({ ...st({ suggested: 0.9, after: 0.5 }), verdict: { ...st({ suggested: 0.9, after: 0.5 }).verdict, top: true } }), "a top move: never for the player");
    expect(!T.showBetter(st({ suggested: 0.9, after: 0.5 }, false, "inaccuracy")) && T.showBetter(st({ suggested: 0.9, after: 0.5 }, false, "mistake")), "the bot's: from a mistake up");
    expect(T.showBetter(st({ after: 0.5 })), "an older verdict without `suggested`: today's rule");
    const c = T.playerChance(st({ suggested: 0.5, after: 0.5 }));
    expect(c.best === 0.5 && c.after === 0.5, "the box's numbers: 50% → 50% for equal results (not 60% before)", c);
    const b = T.playerChance(st({ suggested: 0.7, after: 0.4 }, false));
    expect(Math.abs(b.best - 0.3) < 1e-9 && Math.abs(b.after - 0.6) < 1e-9, "the bot's move: flipped to the player's chance", b);
    expect(!("best" in T.playerChance(st({ after: 0.4 }))), "without `suggested` there is no `best` (the box shows the chance before)");
  }

  // 8. #421: a review's proposal checked against the played move, by the mover's chance after each
  // at one rung (the deepest both have), withdrawn ("worse") more than 2 points below it.
  {
    const ps = game([["human", 1]]), R = { rungs: [20000, 200000], earlyMoves: 0 };
    const run1 = async (sugAt, playedAt) => {
      const f = fakeFactory((msg) => (msg.op === "verdict" ? verdictOf(msg) : isSug(msg) ? sugAt(msg) : msg.passes.length === 1 ? playedAt(msg) : evalOf(msg)));
      const t = T.createTrainer({ size: "10x8", passes: ps, mode: "review", workerFactory: f.make, constants: R });
      t.deepen(0);
      await settle();
      const c = t.proposalCheck(0);
      t.close();
      return c;
    };
    const lostFor = (msg) => evalOf(msg, { chance: 1, fact: "W", solved: true, endIn: 1, score: 999999 }); // the opponent to move wins: the mover lost
    let c = await run1((m) => evalOf(m, { chance: 0.3 }), (m) => evalOf(m, { chance: 0.5 }));
    expect(c && c.state === "ok" && c.rung === 200000 && Math.abs(c.proposal - 0.7) < 1e-9 && Math.abs(c.played - 0.5) < 1e-9, "a better proposal: \"ok\" at the deepest rung, the mover's chances 70% and 50%", c);
    c = await run1(lostFor, (m) => evalOf(m, { chance: 0.56 }));
    expect(c && c.state === "worse" && c.proposal === 0 && Math.abs(c.played - 0.44) < 1e-9, "a proposal proven lost (0%) against a played move at 44%: \"worse\"", c);
    c = await run1((m) => (m.budget >= 200000 ? lostFor(m) : evalOf(m, { chance: 0.45 })), (m) => evalOf(m, { chance: 0.5 }));
    expect(c && c.state === "worse" && c.rung === 200000, "a loss proven only at the deeper rung withdraws a proposal that was fine at 20k", c);
    c = await run1((m) => evalOf(m, { chance: 0.52 }), (m) => evalOf(m, { chance: 0.5 }));
    expect(c && c.state === "ok", "2 points worse is not more than 2: \"ok\"", c);
    c = await run1((m) => evalOf(m, { chance: 0.53 }), (m) => evalOf(m, { chance: 0.5 }));
    expect(c && c.state === "worse", "3 points worse: \"worse\"", c);
    // the result after the proposal at 20k only, the played move's at both: compared at 20k, never 20k against 200k
    c = await run1((m) => (m.budget >= 200000 ? null : evalOf(m, { chance: 0.3 })), (m) => evalOf(m, { chance: m.budget >= 200000 ? 0.9 : 0.5 }));
    expect(c && c.state === "ok" && c.rung === 20000 && Math.abs(c.played - 0.5) < 1e-9, "the same rung only: 20k against 20k, though the played move has a 200k result", c);
    c = await run1(() => null, (m) => evalOf(m));
    expect(c && c.state === "pending" && c.rung === null, "no result after the proposal yet: \"pending\" (the page marks it provisional)", c);
    // the engine's move is the played one
    const f = fakeFactory((msg) => (msg.op === "verdict" ? verdictOf(msg) : evalOf(msg, msg.passes.length === 0 ? { line: [[{ x: 1, y: 0 }]] } : {})));
    const t = T.createTrainer({ size: "10x8", passes: ps, mode: "review", workerFactory: f.make, constants: R });
    await settle();
    expect(t.proposalCheck(0)?.state === "same" && t.proposalCheck(3) === null, "the played move as the proposal: \"same\"; no move: null", t.proposalCheck(0));
    t.close();
    expect(T.moverChanceAfter({ ok: true, ended: true, winner: "second" }, "second") === 1 && T.moverChanceAfter({ ok: true, ended: false, chance: 0.25 }, "first") === 0.75 && T.moverChanceAfter(null, "first") === null,
      "moverChanceAfter: a game over by its winner, else the other side's chance flipped");
  }

  // 7. The Worker passes `best` to the reactor before the budget (JSON null for null).
  {
    let args = null;
    const engine = { evaluate: () => ({}), verdict: (...a) => { args = a; return { ok: true }; } };
    W.runJob(engine, { id: 1, op: "verdict", size: "10x8", passesBefore: [], move: [], before: { a: 1 }, after: { b: 2 }, best: { c: 3 }, budget: 20000 });
    expect(args && args.length === 7 && args[5].c === 3 && args[6] === 20000, "runJob: verdict(size, passesBefore, move, before, after, best, budget)", args);
    W.runJob(engine, { id: 2, op: "verdict", size: "10x8", passesBefore: [], move: [], before: {}, after: {}, budget: 20000 });
    expect(args[5] === null, "a missing `best` is null", args);
  }
  return { bad, passed };
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  const { bad, passed } = await run(console.log);
  console.log(bad.length ? `\ntrainer-suggested: ${bad.length} failed, ${passed} passed\n` + bad.join("\n") : `\ntrainer-suggested: all ${passed} checks passed`);
  process.exit(bad.length ? 1 : 0);
}
