import { makeWasi } from "./wasi-shim.mjs";
import jsffi from "./engine/ghc_wasm_jsffi.js";
const wasi = makeWasi();
const ref = {};
const { instance } = await WebAssembly.instantiateStreaming(fetch("./engine/engine-wasm.wasm"), { wasi_snapshot_preview1: wasi.wasiImport, ghc_wasm_jsffi: jsffi(ref) });
Object.assign(ref, instance.exports);
wasi.setMemory(instance.exports.memory);
instance.exports._initialize();
instance.exports.hs_init(0, 0);
const call = (f) => { let out = null; const t0 = performance.now(); f((j) => (out = j)); return { json: out, ms: performance.now() - t0 }; };
const game = await (await fetch("./fixtures/training-game.json")).json();
const bounds = [0];
for (const n of game.moves) bounds.push(bounds[bounds.length - 1] + n);
const prefix = (k) => game.passes.slice(0, bounds[k]);
const moveOf = (k) => game.passes.slice(bounds[k], bounds[k + 1]);
const report = {};
for (const n of [20000, 200000]) {
  const want = new Map((await (await fetch(`./fixtures/training-game-${n}.jsonl`)).text()).trim().split("\n").map((l) => [JSON.parse(l).k, l.slice(l.indexOf('"eval":') + 7, -1)]));
  const ev = [], vd = [];
  let same = 0;
  for (let k = 0; k <= game.moves.length; k++) {
    const r = call((cb) => instance.exports.evaluate(game.size, prefix(k), n, cb));
    ev.push(r);
    if (r.json === want.get(k)) same++;
  }
  for (let k = 0; k < game.moves.length; k++) vd.push(call((cb) => instance.exports.verdict(game.size, prefix(k), moveOf(k), ev[k].json, ev[k + 1].json, n, cb)).ms);
  report[n] = { evalMs: ev.reduce((a, r) => a + r.ms, 0), verdictMs: vd.reduce((a, b) => a + b, 0), evals: ev.length, identicalEvals: same, maxEvalMs: Math.max(...ev.map((r) => r.ms)), verdictOk: vd.length };
}
postMessage(report);
