// The analysis Worker: loads the reactor once, then for each message
// {id, position, nodes, ms} posts {id, ...result} per finished iteration and
// a last {id, done: true, ...}. The page stays responsive because the search
// runs here; a page that must stop sooner than the time limit terminates
// the Worker.
import jsffi from "./ghc_wasm_jsffi.js";
import { loadEngine } from "./engine.mjs";

const t0 = performance.now();
const ready = fetch("engine-wasm.wasm")
  .then((r) => r.arrayBuffer())
  .then((bytes) => loadEngine(bytes, jsffi, (fd, line) => postMessage({ log: line, fd })));

ready.then(
  () => postMessage({ ready: true, loadMs: Math.round(performance.now() - t0) }),
  (e) => postMessage({ error: String(e) }),
);

onmessage = async ({ data }) => {
  const engine = await ready;
  try {
    engine.analyse(data.position, data.nodes, data.ms, (r) => postMessage({ id: data.id, ...r }));
  } catch (e) {
    postMessage({ id: data.id, done: true, error: String(e) });
  }
};
