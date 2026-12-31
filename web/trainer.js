/* trainer.js — the training mode's analysis queue (spec .ai/specs/2026-12-26-training-mode.md
 * › Analysis ladder, Architecture › Worker and queue; protocol docs/engine-protocol.md).
 * Loaded only when the trainer is used (import("./trainer.js")). It holds no rules: positions
 * are the board size plus a prefix of the Game's passes, cut at complete-move boundaries
 * read from the passes' `move` and `bounce` fields (wire data). The engine is advisory.
 *
 * API
 *   const t = createTrainer({ size, passes, mode, isHuman, workerFactory, cache, constants })
 *     size           the size name as on the wire ("10x8")
 *     passes         the Game's passes (optional; also setPasses)
 *     mode           "game" (a training game: the whole ladder, the human's moves first;
 *                    the live position, the one on the board, climbs it too) or
 *                    "review" (an own game: everything at 20k in game order, then 200k;
 *                    1M only through deepen). In both an early move (k < earlyMoves) runs
 *                    at 20k only, unless it is looked at or selected.
 *     isHuman        (pass) => boolean, who made a move (default pass.by === "human")
 *     workerFactory  () => Worker-like {postMessage, terminate, onmessage, onerror};
 *                    default: the module Worker web/engine/worker.mjs. Tests pass a fake.
 *     cache          a Map to share finished rungs between trainers (default: a new one)
 *     constants      overrides of DEFAULTS (rungs, the device cap, the early-move rule)
 *   t.setPasses(passes, over)  (over: the game ended on the board, not by a resignation
 *                        or on time, so a last bouncing pass still closes its move)
 *                        the game moved on: new complete moves join the queue, nothing is
 *                        cancelled. A bouncing pass (an unfinished move) enqueues nothing.
 *   t.takeback(passes)   cancel (terminate and restart the Worker), then setPasses.
 *   t.look(k)            the player looks at complete move k (null: none): after the 20k pass
 *                        its whole ladder runs ahead of the rest (an early move's too).
 *   t.deepen(k)          the player selected move k: look(k), and it goes to the top rung (1M)
 *                        even when the device cap stops the others at 200k.
 *   t.close()            leaving the screen: terminate the Worker; the trainer stops.
 *   t.cancel()           terminate and restart the Worker; the rung in flight is queued again.
 *   t.subscribe(fn)      fn(event) on every change; returns an unsubscribe function. Events:
 *                          {type: "status", status}     "loading" | "ready" | "unavailable"
 *                          {type: "position", index}    a position's evaluation deepened
 *                          {type: "move", index}        a move's display state changed
 *                          {type: "cap"}                the device cap was hit (stops at 200k)
 *                          {type: "progress", progress} after every finished job
 *   t.status()           "loading" | "ready" | "unavailable" (the engine failed to start)
 *   t.moveCount()        the number of complete moves
 *   t.move(k)            the display state of complete move k:
 *                          {k, human, status, verdict, budget, label, depth, mark, final, running, failed}
 *                          status   "pending" (no verdict yet), "ready", "unavailable" (the
 *                                   Worker crashed or the engine is down: "Analiza niedostępna"),
 *                                   "error" (the reactor refused the position: shown as "—")
 *                          verdict  the Verdict of the deepest rung finished (null before)
 *                          budget   its node budget; label "20k" | "200k" | "1M" | "proof" (null before)
 *                          depth    0…3, the --depth-N token: 0 nothing yet, 1 20k, 2 200k, 3 1M or proof
 *                          mark     the icon key: best | only | good | inaccuracy | mistake |
 *                                   blunder | missed-win | lost | single | early ("—": k < 10 and
 *                                   not exact) | null before a verdict
 *                          final    a proof (exact) or no choice: no deeper rung will run
 *                          failed   null, "crash" or "error": a deeper rung failed, the shown
 *                                   verdict (if any) stays
 *   t.position(i)        the position after i complete moves: {i, eval, budget, label, depth, running, failed}
 *                        (the bar and the line: eval.chance is the side to move's, eval.line the line;
 *                        failed: null, or "crash" | "error" when it has no Eval and never will get one:
 *                        its first rung failed, or every move next to it failed; null while pending)
 *   t.suggested(k, b)    the position after the engine's move from position k (#400): the first move
 *                        of the line of position k's Eval at rung b (the green move the page draws:
 *                        a better move from its verdict's rung, t.move(k).budget, so the move, the
 *                        grade and the numbers agree), or without b of its deepest Eval
 *                        (t.position(k).eval, a review's proposal), in the same shape as position(i)
 *                        plus {k, key, pts: the move's points, lineBudget: the rung of that line}
 *                        (eval at the deepest rung it has been evaluated at; failed also when move k
 *                        failed). null when nothing is known
 *                        (position k has no Eval, no line, is over or single). When that move is the
 *                        played one, the state of position k + 1 (a review's proposal of the played move).
 *   t.proposalCheck(k)   a review's proposal checked against its own result (#421): the proposal of
 *                        t.suggested(k) (position k's deepest line) against the played move, by the
 *                        mover's chance after each at one rung (the deepest at which both positions have
 *                        an Eval: never two rungs mixed). null when there is no proposal; {state: "same"}
 *                        when it is the played move; {state: "pending"} while no rung has both (the
 *                        page marks the proposal provisional); else {state: "ok" | "worse", rung,
 *                        proposal, played}: "worse" when the proposal is more than PROPOSAL_WORSE_BY (2
 *                        points, showBetter's threshold) worse for the mover than the played move.
 *   t.progress()         {rung, done, total}: "Analiza 200k: 12 / 37" (rung is a budget); a rung
 *                        counts the moves due at it (an early move only at 20k)
 *   t.capped()           the device cap was hit
 *   t.deepening()        on a capped device: a selected move is still on its way past the cap
 * Also exported: DEFAULTS, rungLabel(budget), positionKey(size, passes), moveBoundaries(passes),
 * proven(eval) (a position proven won or lost for its side to move), defaultWorkerFactory(),
 * and the rules of a training game's last-move box: latestMoves(t), playerChance(st), showBetter(st);
 * PROPOSAL_WORSE_BY and moverChanceAfter(eval, mover) (a review proposal's check, #421).
 * A proof found at any rung holds at every rung: the position takes it on all of them, and the
 * moves next to it graded without it are graded again (a move from a proven loss is "lost"). The UI's words, icons and aria labels are in strings.js › trainer.
 *
 * The verdict compares the positions after both moves (#400, docs/engine-protocol.md › Verdict):
 * for move k at rung b, after positions k and k + 1, when the played move is not the engine's
 * (the first move of position k's line at b), one more evaluate runs for the position after the
 * engine's move (cache key "e|b|" + its positionKey: the suggestion can change between rungs),
 * and the verdict job carries it as `best` (null for the engine's own move). A proof or a game
 * over there is kept on every rung too, and the verdicts graded without it are graded again.
 */

export const DEFAULTS = Object.freeze({
  rungs: [20000, 200000, 1000000],
  slowRung: 20000,     // the rung whose time decides the device cap
  slowMs: 1500,        // slower than this (not counting a Worker's first job): the device is slow
  capRung: 200000,     // a slow device stops here, except for a move the player selects
  earlyMoves: 10,      // moves k < earlyMoves show only exact verdicts
});

const LABEL = { 20000: "20k", 200000: "200k", 1000000: "1M" };
/** The label of a rung's budget: "20k", "200k", "1M" (the keys of STR.*.trainer.rung). */
export const rungLabel = (budget) => LABEL[budget] || String(budget);

/* A training game's last-move box (app.js › renderTrainerLast). */

/** The latest complete move of each side (the human's, the other's), in game order. */
export function latestMoves(t) {
  const out = [];
  for (const human of [true, false]) {
    let k = t.moveCount() - 1;
    while (k >= 0 && t.move(k).human !== human) k--;
    if (k >= 0) out.push(k);
  }
  return out.sort((a, b) => a - b);
}

/** The player's win chance around move `st` (a t.move(k)), or null before a verdict:
 *  {before, after, best}, best the chance after the better of the played and the engine's move
 *  (#400: the mover's max(suggested, after); absent from a verdict without `suggested`, the box
 *  then shows `before`), so the box's numbers match the grade. The verdict counts the mover's chance: the other side's is flipped. */
export function playerChance(st) {
  const v = st && st.verdict;
  if (!v || typeof v.before !== "number" || typeof v.after !== "number") return null;
  const flip = (x) => (st.human ? x : 1 - x);
  const out = { before: flip(v.before), after: flip(v.after) };
  if (typeof v.suggested === "number") out.best = flip(Math.max(v.suggested, v.after));
  return out;
}

/** Whether the box names the engine's better move under move `st`: only when, at the shown
 *  verdict's rung, the engine's move is more than 2 points better for the mover (#400:
 *  suggested − after > 2%), or it keeps a proven win the played move gave up; then the
 *  player's whenever it was not a top move; the other side's only for a mistake or worse (a
 *  weak bot's inaccuracies would fill the box); neither from a position proven lost. A verdict
 *  without `suggested` (an older shape) skips the 2-point test. */
export const BETTER_FOR_OTHER = Object.freeze(["mistake", "blunder", "missed-win"]);
export const BETTER_BY = 0.02;
export function showBetter(st) {
  const v = st && st.verdict;
  if (!v) return false;
  if (v.factBefore === "L") return false; // from a position proven lost every move loses: none was better
  if (typeof v.suggested === "number" && typeof v.after === "number") {
    // a proven win the played move gave up: proven before the move or after the engine's move
    const winGivenUp = (v.factSuggested === "W" || v.factBefore === "W") && v.factAfter !== "W";
    if (!winGivenUp && !(v.suggested - v.after > BETTER_BY + 1e-9)) return false;
  }
  return st.human ? v.top === false : BETTER_FOR_OTHER.includes(st.mark);
}

/** A review's proposal more than this much worse for the mover than the played move is not drawn
 *  (#421: the threshold of showBetter, the other way round). */
export const PROPOSAL_WORSE_BY = BETTER_BY;
/** The mover's chance after a complete move, from the Eval of the position after it: the other
 *  side moves next (as the verdict counts, docs/engine-protocol.md › Verdict), or the game is over. */
export function moverChanceAfter(ev, mover) {
  if (!ev || ev.ok === false) return null;
  if (ev.ended) return ev.winner === mover ? 1 : 0;
  return typeof ev.chance === "number" ? 1 - ev.chance : null;
}

export function defaultWorkerFactory() {
  return new Worker(new URL("./engine/worker.mjs", import.meta.url), { type: "module" });
}

/** The cache key of a position: the size plus the points of its passes. */
export function positionKey(size, passes) {
  const start = passes.length ? passes[0].from.x + "," + passes[0].from.y : "";
  return size + "|" + start + "|" + passes.map((p) => p.to.x + "," + p.to.y).join(" ");
}

/** The pass counts at the complete-move boundaries: ends[i] passes precede position i.
 *  A move is complete when the next pass has another move number, or when the last pass
 *  did not bounce, or when the game ended on the board after it (`over`: a stuck ball
 *  ends the game right after a bounce). Only wire fields are read. */
export function moveBoundaries(passes, over = false) {
  const ends = [0];
  for (let j = 0; j < passes.length; j++) {
    const closes = j === passes.length - 1 ? !passes[j].bounce || over : passes[j + 1].move !== passes[j].move;
    if (closes) ends.push(j + 1);
  }
  return ends;
}

/** A position proven for its side to move (by the solver or a mate score), not over. */
export const proven = (ev) => !!ev && ev.ok !== false && !ev.ended && (ev.fact === "W" || ev.fact === "L");

const strip = (ps) => ps.map((p) => ({ from: { x: p.from.x, y: p.from.y }, to: { x: p.to.x, y: p.to.y } }));
const samePoints = (a, b) => a.length === b.length && a.every((p, j) => p.x === b[j].x && p.y === b[j].y);

export function createTrainer(opts) {
  const C = { ...DEFAULTS, ...(opts.constants || {}) };
  const size = opts.size;
  const mode = opts.mode === "review" ? "review" : "game";
  const isHuman = opts.isHuman || ((p) => p.by === "human");
  const factory = opts.workerFactory || defaultWorkerFactory;
  const cache = opts.cache || new Map();      // "e|budget|key" → Eval, "v|budget|key" → Verdict
  const failures = new Map();                 // same keys → "crash" | "error"
  const listeners = new Set();
  let over = false;                           // the game ended on the board (setPasses › isOver)

  let passes = [];
  let positions = [];  // [{key, passes}]
  let moves = [];      // [{k, human, move}]
  let deepened = new Set();
  let sugMemo = new Map(); // "k|b" → {ev, s}: suggestionOf, while position k's Eval at b is the same object
  let focus = null;    // the move looked at or selected last: its rungs go first
  let capped = false;
  let status = "loading";
  let worker = null;
  let workerReady = false;
  let everReady = false;
  let workerJobs = 0;  // jobs answered by this Worker: its first one warms the wasm up
  let inflight = null; // {id, job}
  let nextId = 1;
  let closed = false;

  const emit = (ev) => { for (const fn of [...listeners]) { try { fn(ev); } catch (e) { console.error(e); } } };
  const setStatus = (s) => { if (status !== s) { status = s; emit({ type: "status", status }); } };

  const evalKey = (i, b) => "e|" + b + "|" + positions[i].key;
  const verdictKey = (k, b) => "v|" + b + "|" + positions[k + 1].key; // the position after fixes the move
  const top = () => C.rungs[C.rungs.length - 1];
  const limit = () => (capped ? Math.min(C.capRung, top()) : top());
  // An early move (k < earlyMoves) shows only exact verdicts, so on its own it stops at the
  // first rung; it goes further only on demand: looked at (focus) or selected (deepened).
  const autoTarget = (k) => (k < C.earlyMoves ? C.rungs[0] : limit());
  const targetOf = (k) => (deepened.has(k) ? top() : k === focus ? limit() : autoTarget(k));
  const rungsUpTo = (t) => C.rungs.filter((b) => b <= t);
  const sugKey = (pos, b) => "e|" + b + "|" + pos;

  /* The engine's move from position k by the Eval `before` (its line's first move): null when
   * there is none (no Eval, over, single, an empty line); {same: true} when it is the played
   * move; else {pos, passes}: the position after it (each pass from the point before it, the
   * first from the ball of position k) and its positionKey. */
  function suggestionOf(k, before) {
    if (!before || before.ok === false || before.ended || before.single || !moves[k]) return null;
    const line = Array.isArray(before.line) && Array.isArray(before.line[0]) ? before.line[0] : null;
    if (!line || !line.length) return null;
    if (samePoints(line, moves[k].move.map((p) => p.to))) return { same: true };
    const base = positions[k].passes, ps = base.slice();
    let at = base.length ? base[base.length - 1].to : passes[0].from;
    for (const p of line) { ps.push({ from: { x: at.x, y: at.y }, to: { x: p.x, y: p.y } }); at = p; }
    return { same: false, pos: positionKey(size, ps), passes: ps };
  }
  /* The engine's move from position k at rung b (memoised per Eval object). */
  function suggestionAt(k, b) {
    const ev = cache.get(evalKey(k, b)), id = k + "|" + b, m = sugMemo.get(id);
    if (m && m.ev === ev) return m.s;
    const s = suggestionOf(k, ev);
    sugMemo.set(id, { ev, s });
    return s;
  }
  /* The green move the page draws for move k: from position k's Eval at rung `at` (a better
   * move: its verdict's rung), or by default from its deepest Eval (positionState: a proposal). */
  function shownSuggestion(k, at = null) {
    let b = null;
    if (at !== null) b = cache.get(evalKey(k, at)) ? at : null;
    else for (const r of C.rungs) { if (!cache.get(evalKey(k, r))) break; b = r; }
    return b === null ? null : { b, s: suggestionAt(k, b) };
  }

  /* The deepest rung of move k with a verdict; whether it is final; the first failure. */
  function moveInfo(k) {
    let verdict = null, budget = null, failed = null;
    for (const b of C.rungs) {
      const s = suggestionAt(k, b);
      const f = failures.get(evalKey(k, b)) || failures.get(evalKey(k + 1, b)) ||
        (s && !s.same && failures.get(sugKey(s.pos, b))) || failures.get(verdictKey(k, b));
      if (f) { failed = f; break; }
      const v = cache.get(verdictKey(k, b));
      if (!v) break;
      verdict = v; budget = b;
      if (v.exact || v.verdict === "single") break;
    }
    const final = !!verdict && (verdict.exact || verdict.verdict === "single");
    return { verdict, budget, failed, final };
  }

  /* The jobs, in order. Breadth first by rung; the focused move first; in a game the
   * human's moves before the others; then game order. */
  function nextJob() {
    const order = moves.map((m) => m.k);
    if (mode === "game") order.sort((a, b) => (moves[b].human - moves[a].human) || a - b);
    if (focus !== null && focus < moves.length) order.sort((a, b) => (b === focus) - (a === focus));
    const seen = new Set();
    const evalJob = (i, b) => {
      const key = evalKey(i, b);
      if (seen.has(key) || cache.has(key) || failures.has(key)) return null;
      seen.add(key);
      return { op: "evaluate", i, pos: positions[i].key, budget: b, key };
    };
    // The position after the engine's move (#400), when it is not the played one.
    const sugJob = (k, b, s) => {
      const key = sugKey(s.pos, b);
      if (seen.has(key) || cache.has(key) || failures.has(key)) return null;
      seen.add(key);
      return { op: "evaluate", k, sug: true, pos: s.pos, passes: s.passes, budget: b, key };
    };
    const forMove = (k, b) => {
      const info = moveInfo(k);
      if (info.failed || info.final || b > targetOf(k)) return null;
      if (info.budget !== null && info.budget >= b) return null;
      const e = evalJob(k, b) || evalJob(k + 1, b);
      if (e) return e;
      if (!cache.has(evalKey(k, b)) || !cache.has(evalKey(k + 1, b))) return null;
      const s = suggestionAt(k, b);
      if (s && !s.same && !cache.has(sugKey(s.pos, b))) return sugJob(k, b, s);
      return { op: "verdict", k, budget: b, key: verdictKey(k, b) };
    };
    const hasFocus = focus !== null && focus < moves.length;
    for (const b of C.rungs) {
      // after the first rung's pass, the focused move runs its whole ladder first
      if (hasFocus && b > C.rungs[0]) for (const fb of rungsUpTo(targetOf(focus))) { const j = forMove(focus, fb); if (j) return j; }
      for (const k of order) { const j = forMove(k, b); if (j) return j; }
      // the position on the board: in a training game it climbs on its own (an evaluation
      // only: an early move into it stays at 20k); in a review only before any move
      const live = mode === "game" || !moves.length ? positions.length - 1 : -1;
      if (live >= 0 && b <= limit()) { const j = evalJob(live, b); if (j) return j; }
    }
    // Last, in a review: the proposal's position never evaluated at any rung (position k's
    // deepest line differs from the one its verdicts used, e.g. a move final at a lower rung),
    // so the bar under "Propozycja trenera" (t.suggested without a rung) gets a result too: at
    // the rung of that line, at most the move's own target. A better move needs none: it is
    // drawn from its verdict's rung, whose position the verdict evaluated.
    if (mode === "review") for (const k of order) {
      const sh = shownSuggestion(k);
      if (!sh || !sh.s || sh.s.same || moveInfo(k).failed) continue;
      if (C.rungs.some((b) => cache.has(sugKey(sh.s.pos, b)))) continue;
      const j = sugJob(k, Math.min(sh.b, targetOf(k)), sh.s);
      if (j) return { ...j, bar: true };
    }
    return null;
  }

  function message(job, id) {
    if (job.op === "evaluate") return { id, op: "evaluate", size, passes: job.sug ? job.passes : positions[job.i].passes, budget: job.budget };
    const k = job.k, s = suggestionAt(k, job.budget);
    return {
      id, op: "verdict", size, passesBefore: positions[k].passes, move: moves[k].move,
      before: cache.get(evalKey(k, job.budget)), after: cache.get(evalKey(k + 1, job.budget)),
      best: s && !s.same ? cache.get(sugKey(s.pos, job.budget)) || null : null, budget: job.budget,
    };
  }

  function touched(job) {
    if (job.op === "evaluate" && job.sug) emit({ type: "move", index: job.k });
    else if (job.op === "evaluate") {
      emit({ type: "position", index: job.i });
      if (job.i > 0) emit({ type: "move", index: job.i - 1 });
      if (job.i < moves.length) emit({ type: "move", index: job.i });
    } else emit({ type: "move", index: job.k });
  }

  function startWorker() {
    if (worker || closed || status === "unavailable") return;
    workerReady = false;
    workerJobs = 0;
    let w;
    try { w = factory(); } catch (e) { setStatus("unavailable"); emit({ type: "progress", progress: progress() }); return; }
    worker = w;
    if (!everReady) setStatus("loading"); // a restart after a cancel or a crash stays "ready"
    w.onmessage = (ev) => { if (worker === w) onMessage(ev.data); };
    w.onerror = (ev) => { if (ev && ev.preventDefault) ev.preventDefault(); if (worker === w) onCrash(); };
    w.onmessageerror = () => { if (worker === w) onCrash(); };
  }

  function stopWorker() {
    if (worker) { try { worker.terminate(); } catch (e) { /* already gone */ } }
    worker = null; workerReady = false; inflight = null;
  }

  function onMessage(data) {
    if (!data || typeof data !== "object") return;
    if ("ready" in data && !("id" in data)) {
      if (data.ready) { workerReady = everReady = true; setStatus("ready"); pump(); }
      else { stopWorker(); setStatus("unavailable"); emit({ type: "progress", progress: progress() }); }
      return;
    }
    if (!inflight || data.id !== inflight.id) return; // an answer to a cancelled job
    const { job } = inflight;
    inflight = null;
    const r = data.result;
    if (!r || r.ok === false) failures.set(job.key, "error");
    else if (job.op === "evaluate" && (r.ended || proven(r))) adoptProof(job.pos, r);
    else cache.set(job.key, r);
    // The device cap; a Worker's first job is left out (it includes the wasm warm-up).
    const warmUp = workerJobs++ === 0;
    if (!warmUp && job.op === "evaluate" && job.budget === C.slowRung && data.ms > C.slowMs && !capped) {
      capped = true;
      emit({ type: "cap" });
    }
    touched(job);
    emit({ type: "progress", progress: progress() });
    pump();
  }

  /* A proof holds at every budget (spec › A proof is final): an ended or proven position
   * (its positionKey `pos`: a game position or one after the engine's move) takes it on every
   * rung, lower ones included, so nothing deeper runs for it. A move graded at a lower rung
   * without it is graded again from it: move i (the proof is the position before it: a proven
   * loss there makes it "lost", not a blunder), move i - 1 (the position after it), and a move
   * whose engine's move leads there (#400: factSuggested). */
  function adoptProof(pos, r) {
    for (const b of C.rungs) cache.set(sugKey(pos, b), r);
    if (r.ended) return;
    const drop = (k, b, fact) => { const v = cache.get(verdictKey(k, b)); if (v && v[fact] === "-") { cache.delete(verdictKey(k, b)); emit({ type: "move", index: k }); } };
    positions.forEach((p, i) => {
      if (p.key !== pos) return;
      for (const b of C.rungs) {
        if (i < moves.length) drop(i, b, "factBefore");
        if (i > 0) drop(i - 1, b, "factAfter");
      }
    });
    for (const m of moves) for (const b of C.rungs) {
      const s = suggestionAt(m.k, b);
      if (s && !s.same && s.pos === pos) drop(m.k, b, "factSuggested");
    }
  }

  function onCrash() {
    const wasReady = workerReady;
    const job = inflight && inflight.job;
    stopWorker();
    if (!wasReady) { setStatus("unavailable"); emit({ type: "progress", progress: progress() }); return; }
    if (job) { failures.set(job.key, "crash"); touched(job); emit({ type: "progress", progress: progress() }); }
    pump(); // a new Worker for the next job
  }

  function pump() {
    if (closed || status === "unavailable" || inflight) return;
    const job = nextJob();
    if (!job) return;
    if (!worker) { startWorker(); return; } // pump again once it is ready
    if (!workerReady) return;
    const id = nextId++;
    inflight = { id, job };
    worker.postMessage(message(job, id));
    touched(job);
  }

  function setPasses(ps, isOver = false) {
    if (closed) return;
    passes = ps || [];
    over = !!isOver;
    const ends = moveBoundaries(passes, over);
    positions = ends.map((n) => { const p = strip(passes.slice(0, n)); return { key: positionKey(size, p), passes: p }; });
    moves = [];
    for (let k = 0; k + 1 < ends.length; k++) {
      moves.push({ k, human: isHuman(passes[ends[k]]) ? 1 : 0, move: positions[k + 1].passes.slice(ends[k]) });
    }
    sugMemo = new Map();
    for (const k of [...deepened]) if (k >= moves.length) deepened.delete(k);
    if (focus !== null && focus >= moves.length) focus = null;
    emit({ type: "progress", progress: progress() });
    pump();
  }

  function cancel() {
    if (closed) return;
    const had = !!worker;
    stopWorker();
    if (had && status !== "unavailable") pump();
  }

  function moveState(k) {
    const m = moves[k];
    if (!m) return null;
    const info = moveInfo(k);
    // a job above the move's target (the live position climbing past an early move) does not change it
    const j = inflight && inflight.job;
    // (the proposal's own bar evaluation does not run the move's verdict)
    const running = !!j && !j.bar && j.budget <= targetOf(k) && (j.k === k || (j.op === "evaluate" && (j.i === k || j.i === k + 1)));
    const v = info.verdict;
    let st = "pending";
    if (v) st = "ready";
    else if (status === "unavailable" || info.failed === "crash") st = "unavailable";
    else if (info.failed === "error") st = "error";
    let mark = null;
    if (v) mark = m.k < C.earlyMoves && !v.exact ? "early" : v.verdict === "best" && v.only ? "only" : v.verdict;
    return {
      k, human: !!m.human, status: st, verdict: v, budget: info.budget,
      label: v ? (v.exact ? "proof" : rungLabel(info.budget)) : null,
      depth: v ? (v.exact ? 3 : C.rungs.indexOf(info.budget) + 1) : 0,
      mark, final: info.final, running, failed: info.failed,
    };
  }

  function positionState(i) {
    if (!positions[i]) return null;
    let ev = null, budget = null;
    for (const b of C.rungs) { const e = cache.get(evalKey(i, b)); if (!e) break; ev = e; budget = b; }
    const proof = !!ev && (ev.ended || ev.solved);
    return {
      i, eval: ev, budget,
      label: ev ? (proof ? "proof" : rungLabel(budget)) : null,
      depth: ev ? (proof ? 3 : C.rungs.indexOf(budget) + 1) : 0,
      running: !!inflight && inflight.job.op === "evaluate" && inflight.job.i === i,
      failed: ev ? null : positionFailed(i),
    };
  }

  /* The position after the engine's move from position k (#400; API › t.suggested). */
  function suggestedState(k, at = null) {
    if (!moves[k]) return null;
    const sh = shownSuggestion(k, at);
    if (!sh || !sh.s) return null;
    const pts = cache.get(evalKey(k, sh.b)).line[0];
    if (sh.s.same) { const st = positionState(k + 1); return st && { ...st, pts, lineBudget: sh.b }; }
    let ev = null, budget = null;
    for (const b of C.rungs) { const e = cache.get(sugKey(sh.s.pos, b)); if (e) { ev = e; budget = b; } }
    const proof = !!ev && (ev.ended || ev.solved);
    return {
      k, key: sh.s.pos, eval: ev, budget, pts, lineBudget: sh.b,
      label: ev ? (proof ? "proof" : rungLabel(budget)) : null,
      depth: ev ? (proof ? 3 : C.rungs.indexOf(budget) + 1) : 0,
      running: !!inflight && !!inflight.job.sug && inflight.job.pos === sh.s.pos,
      failed: ev ? null : C.rungs.map((b) => failures.get(sugKey(sh.s.pos, b))).find(Boolean) || moveInfo(k).failed || null,
    };
  }

  /* A review's proposal against the played move (#421; API › t.proposalCheck). */
  function proposalCheck(k) {
    if (!moves[k]) return null;
    const sh = shownSuggestion(k);
    if (!sh || !sh.s) return null;
    if (sh.s.same) return { state: "same", rung: sh.b };
    const mover = cache.get(evalKey(k, sh.b)).toMove;
    for (const b of [...C.rungs].reverse()) {
      const s = moverChanceAfter(cache.get(sugKey(sh.s.pos, b)), mover), p = moverChanceAfter(cache.get(evalKey(k + 1, b)), mover);
      if (s === null || p === null) continue;
      return { state: p - s > PROPOSAL_WORSE_BY + 1e-9 ? "worse" : "ok", rung: b, proposal: s, played: p };
    }
    return { state: "pending", rung: null };
  }

  /* A position with no Eval that will never get one (not pending): its first rung failed, or
   * every move next to it failed, so nothing asks for it (nextJob › forMove skips a failed move).
   * The live position of a training game is asked for on its own (nextJob), so only its own
   * failure counts. */
  function positionFailed(i) {
    const own = failures.get(evalKey(i, C.rungs[0]));
    if (own) return own;
    if (mode === "game" && i === positions.length - 1) return null;
    const fs = [i - 1, i].filter((k) => k >= 0 && k < moves.length).map((k) => moveInfo(k).failed);
    return fs.length && fs.every(Boolean) ? fs[0] : null;
  }

  /* The lowest rung (up to the automatic target) that not every move due at it has reached.
   * A rung counts only the moves whose automatic target reaches it: an early move counts at
   * the first rung alone, also while it is looked at or selected (so the counter does not
   * jump back), and a rung no move is due at is skipped (a game of early moves ends at 20k). */
  function progress() {
    const rungs = rungsUpTo(limit());
    const infos = moves.map((m) => ({ ...moveInfo(m.k), target: autoTarget(m.k) }));
    let last = { rung: rungs[0], done: 0, total: 0 };
    for (const b of rungs) {
      const due = infos.filter((x) => x.target >= b);
      if (!due.length && b > rungs[0]) continue;
      const done = due.filter((x) => x.final || x.failed || (x.budget !== null && x.budget >= b)).length;
      if (done < due.length || status === "unavailable") return { rung: b, done, total: due.length };
      last = { rung: b, done, total: due.length };
    }
    return last;
  }

  const api = {
    setPasses,
    takeback(ps, isOver = false) { cancel(); setPasses(ps, isOver); },
    look(k) {
      if (closed) return;
      focus = k !== null && moves[k] ? k : null;
      pump();
    },
    deepen(k) {
      if (closed || !moves[k]) return;
      deepened.add(k); focus = k;
      emit({ type: "move", index: k });
      pump();
    },
    cancel,
    close() { closed = true; stopWorker(); listeners.clear(); },
    subscribe(fn) { listeners.add(fn); return () => listeners.delete(fn); },
    status: () => status,
    moveCount: () => moves.length,
    move: moveState,
    position: positionState,
    suggested: suggestedState,
    proposalCheck,
    progress,
    capped: () => capped,
    deepening: () => capped && status !== "unavailable" && [...deepened].some((k) => {
      const x = moveInfo(k);
      return !x.final && !x.failed && x.budget !== top();
    }),
  };
  setPasses(opts.passes || [], !!opts.over);
  return api;
}
