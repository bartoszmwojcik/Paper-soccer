// The reactor under Node, through the browser's WASI shim and loader:
//   node engine-node.mjs NODES MS "10x8:NE NE SE ..."
import { readFile } from "node:fs/promises";
import { loadEngine } from "../web/engine.mjs";

const [nodes, ms, position] = process.argv.slice(2);
const web = new URL("../web/", import.meta.url);
const jsffi = (await import(new URL("ghc_wasm_jsffi.js", web))).default;
const engine = await loadEngine(await readFile(new URL("engine-wasm.wasm", web)), jsffi);
engine.analyse(position, Number(nodes), Number(ms), (r) => console.log(JSON.stringify(r)));
