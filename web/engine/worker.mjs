// worker.mjs — the training-mode analysis Worker (a module Worker), per
// docs/engine-protocol.md. It loads the wasm reactor once (engine-wasm.wasm and
// its JSFFI glue ghc_wasm_jsffi.js, both built by wasm/build.sh, not committed),
// posts {ready: true} or {ready: false, error}, then answers one job at a time,
// in the order received:
//   {id, op: "evaluate", size, passes, budget}
//   {id, op: "verdict", size, passesBefore, move, before, after, best, budget}
// (best, #400: the Eval of the position after the engine's move, or null for its own move;
// passed to the reactor before the budget, JSON null when null)
// with {id, result, ms}: result is the reactor's Eval, Verdict or Error object,
// ms the wall time of the call. Cancelling is terminating the Worker.
// The engine is advisory and the Worker holds no rules: positions are the
// board size plus the Game's passes, as on the wire.
import { makeWasi } from "./shim.mjs";

/** Instantiates the reactor from its bytes and the JSFFI glue's factory. */
export async function loadEngine(wasmBytes, jsffiFactory, log) {
  const wasi = makeWasi(log);
  const exportsRef = {};
  const { instance } = await WebAssembly.instantiate(wasmBytes, {
    wasi_snapshot_preview1: wasi.wasiImport,
    ghc_wasm_jsffi: jsffiFactory(exportsRef),
  });
  Object.assign(exportsRef, instance.exports);
  wasi.setMemory(instance.exports.memory);
  instance.exports._initialize();
  instance.exports.hs_init(0, 0);
  const x = instance.exports;
  // Each export calls its callback once, synchronously, with a JSON string.
  const call = (fn, args) => {
    let out = null;
    fn(...args, (json) => { out = json; });
    if (out === null) throw new Error("the engine gave no answer");
    return JSON.parse(out);
  };
  return {
    evaluate: (size, passes, budget) => call(x.evaluate, [size, JSON.stringify(passes), budget]),
    verdict: (size, passesBefore, move, before, after, best, budget) =>
      call(x.verdict, [size, JSON.stringify(passesBefore), JSON.stringify(move), JSON.stringify(before), JSON.stringify(after), JSON.stringify(best ?? null), budget]),
  };
}

/** The default loader: the glue and the wasm file beside this module. */
async function loadFromFiles(log) {
  if (typeof WebAssembly !== "object") throw new Error("no WebAssembly");
  const [glue, bytes] = await Promise.all([
    import("./ghc_wasm_jsffi.js"),
    fetch(new URL("engine-wasm.wasm", import.meta.url)).then((r) => {
      if (!r.ok) throw new Error("engine-wasm.wasm: HTTP " + r.status);
      return r.arrayBuffer();
    }),
  ]);
  return loadEngine(bytes, glue.default, log);
}

/** Runs one job against a loaded engine; never throws. */
export function runJob(engine, job) {
  const t0 = performance.now();
  let result;
  try {
    if (job.op === "evaluate") result = engine.evaluate(job.size, job.passes, job.budget);
    else if (job.op === "verdict") result = engine.verdict(job.size, job.passesBefore, job.move, job.before, job.after, job.best ?? null, job.budget);
    else result = { ok: false, error: "unknown op " + job.op };
  } catch (e) {
    result = { ok: false, error: String((e && e.message) || e) };
  }
  return { id: job.id, result, ms: Math.round(performance.now() - t0) };
}

/** Serves the protocol on a Worker scope (self, or a fake one in a test). */
export function serve(scope, load = loadFromFiles) {
  const log = (fd, line) => (fd === 2 ? console.error : console.log)("engine: " + line);
  const ready = Promise.resolve().then(() => load(log));
  ready.then(
    () => scope.postMessage({ ready: true }),
    (e) => scope.postMessage({ ready: false, error: String((e && e.message) || e) }),
  );
  // One job at a time, in the order received.
  let chain = ready.catch(() => null);
  scope.addEventListener("message", ({ data }) => {
    chain = chain.then((engine) => {
      if (engine) scope.postMessage(runJob(engine, data));
      else scope.postMessage({ id: data.id, result: { ok: false, error: "the engine did not start" }, ms: 0 });
      return engine;
    });
  });
  return ready;
}

// In a real Worker, serve at once; imported elsewhere (a test), do nothing.
if (typeof WorkerGlobalScope !== "undefined" && typeof self !== "undefined" && self instanceof WorkerGlobalScope) serve(self);
