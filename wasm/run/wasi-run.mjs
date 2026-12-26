// Runs a WASI command module (grade-wasm.wasm) under Node's V8, the engine of
// Chrome, with the current directory preopened:
//   node wasi-run.mjs grade-wasm.wasm ARGS...
import { readFile } from "node:fs/promises";
import { WASI } from "node:wasi";
import { argv, exit } from "node:process";

const [file, ...args] = argv.slice(2);
const wasi = new WASI({ version: "preview1", args: [file, ...args], env: {}, preopens: { ".": "." }, returnOnExit: true });
const mod = await WebAssembly.compile(await readFile(file));
const inst = await WebAssembly.instantiate(mod, wasi.getImportObject());
exit(wasi.start(inst));
