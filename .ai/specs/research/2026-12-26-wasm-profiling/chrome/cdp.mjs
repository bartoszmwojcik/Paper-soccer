// Launches headless Chrome on a page and polls window.result over the DevTools protocol.
import { spawn } from "node:child_process";
const [chrome, url] = process.argv.slice(2);
const p = spawn(chrome, ["--headless=new", "--no-sandbox", "--disable-gpu", "--remote-debugging-port=9333", "--user-data-dir=/tmp/ad0a/chrome-prof", "about:blank"], { stdio: ["ignore", "ignore", "inherit"], env: { ...process.env, TMPDIR: "/tmp" } });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let target;
for (let i = 0; i < 100 && !target; i++) { await sleep(200); try { target = (await (await fetch("http://127.0.0.1:9333/json")).json()).find((t) => t.type === "page"); } catch {} }
const ws = new WebSocket(target.webSocketDebuggerUrl);
await new Promise((r) => (ws.onopen = r));
let id = 0; const pending = new Map();
ws.onmessage = (m) => { const d = JSON.parse(m.data); if (pending.has(d.id)) { pending.get(d.id)(d); pending.delete(d.id); } };
const send = (method, params = {}) => new Promise((r) => { pending.set(++id, r); ws.send(JSON.stringify({ id, method, params })); });
const ver = await (await fetch("http://127.0.0.1:9333/json/version")).json();
await send("Page.navigate", { url });
const t0 = Date.now();
let res = null;
while (!res && Date.now() - t0 < 900000) { await sleep(2000); const r = await send("Runtime.evaluate", { expression: "JSON.stringify(window.result ?? null)", returnByValue: true }); res = JSON.parse(r.result.result.value ?? "null"); }
console.log(JSON.stringify({ browser: ver.Browser, result: res }, null, 1));
p.kill(); process.exit(res && !res.error ? 0 : 1);
