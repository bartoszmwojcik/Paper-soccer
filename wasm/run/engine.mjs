// Loads the training-mode reactor (engine-wasm.wasm) under Node for the tests
// in this directory, through the minimal WASI shim (wasi-shim.mjs). DIR is the
// directory wasm/build.sh writes to (web/engine/ by default), holding the
// module and its JSFFI glue ghc_wasm_jsffi.js. Returns the two exports of
// docs/engine-protocol.md, each answering with the parsed JSON object and the
// call's wall time in ms.
import { readFile } from "node:fs/promises";
import { pathToFileURL } from "node:url";
import { resolve } from "node:path";
import { makeWasi } from "./wasi-shim.mjs";

export const defaultDir = new URL("../../web/engine/", import.meta.url);

export async function loadEngine(dir = defaultDir) {
  const base = typeof dir === "string" ? pathToFileURL(resolve(dir) + "/") : dir;
  const jsffi = (await import(new URL("ghc_wasm_jsffi.js", base))).default;
  const wasi = makeWasi();
  const exportsRef = {};
  const { instance } = await WebAssembly.instantiate(await readFile(new URL("engine-wasm.wasm", base)), {
    wasi_snapshot_preview1: wasi.wasiImport,
    ghc_wasm_jsffi: jsffi(exportsRef),
  });
  Object.assign(exportsRef, instance.exports);
  wasi.setMemory(instance.exports.memory);
  instance.exports._initialize();
  instance.exports.hs_init(0, 0);
  const call = (f) => {
    let out = null;
    const t0 = performance.now();
    f((json) => (out = json));
    const ms = performance.now() - t0;
    if (out === null) throw new Error("the reactor did not call back");
    return { json: out, result: JSON.parse(out), ms };
  };
  return {
    evaluate: (size, passes, budget) => call((cb) => instance.exports.evaluate(size, passes, budget, cb)),
    verdict: (size, passesBefore, move, before, after, best, budget) =>
      call((cb) => instance.exports.verdict(size, passesBefore, move, before, after, best, budget, cb)),
  };
}
