// Loads the engine's reactor (engine-wasm.wasm) and returns its one entry:
//   analyse(position, nodes, ms, onResult)
// onResult gets an object per finished iteration, then {done: true, ...}.
// Works in a browser Worker and in Node (the caller supplies the bytes and
// the JSFFI glue that GHC's post-link.mjs generated, ghc_wasm_jsffi.js).
import { makeWasi } from "./wasi-shim.mjs";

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
  return {
    analyse(position, nodes, ms, onResult) {
      instance.exports.analyse(position, nodes, ms, (json) => onResult(JSON.parse(json)));
    },
  };
}
