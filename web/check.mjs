#!/usr/bin/env node
// check.mjs — dependency-free source checks of the web frontend (Node 18+).
//   node web/check.mjs        (from the repository root, as CI runs it)
// Exits non-zero when any check fails. Checks:
//   syntax       every web/**/*.js and *.mjs parses as an ES module
//   references   every relative import / href / src / url() resolves to a file
//   no-remote    no http(s) URL is loaded at runtime from HTML, CSS or JS (ADR 0001 §4)
//   fonts        each vendored font has its OFL licence beside it
//   strings      PL and EN strings have the same keys (and functions the same arity); every data-i18n key exists
//   tokens       tokens.css is up to date with tokens.json (build-tokens.mjs)
//   no-rules     no rule logic in the browser (ADR 0001 §6)
//   replay       test/web/replay.test.mjs: the replay cursor arithmetic (web/replay.js)
//   privacy      test/web/privacy.test.mjs: the privacy page's localStorage keys and cookie match the code (#408)
//   version      test/web/version.test.mjs: the version line (web/version.js) and deploy/build-info.sh (#411)
//   tokens       also: the depth ramp --depth-0…3 keeps ink readable (≥ 4.5:1) in both themes,
//                and each --grade-* colour stands out from the paper (≥ 3:1)
//   trainer      web/trainer.js with a fake Worker (queue, cache, ladder, device cap, cancel, crash)
//                and web/engine/worker.mjs with a fake engine (docs/engine-protocol.md)
//   ui           test/web/ui.test.mjs in headless Chrome (skips without Chrome; --no-ui skips it)
import { readFileSync, readdirSync, statSync, existsSync } from "node:fs";
import { dirname, join, relative, extname, sep } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { spawnSync } from "node:child_process";

const WEB = dirname(fileURLToPath(import.meta.url));
const rel = (p) => relative(process.cwd(), p) || p;
const results = [];
function check(name, fn) {
  const problems = [];
  try { fn(problems); } catch (e) { problems.push("check crashed: " + (e && e.stack || e)); }
  results.push({ name, problems });
}

function walk(dir, out = []) {
  for (const name of readdirSync(dir)) {
    if (name.startsWith(".") || name === "node_modules") continue;
    const p = join(dir, name);
    if (statSync(p).isDirectory()) walk(p, out); else out.push(p);
  }
  return out;
}
const files = walk(WEB);
const ofType = (...exts) => files.filter((f) => exts.includes(extname(f)));
const read = (f) => readFileSync(f, "utf8");
// Files that run in the browser (the developer scripts are .mjs and run in Node).
const browserJs = ofType(".js");
const runtime = [...ofType(".html", ".css", ".svg"), ...browserJs];

/* Strip comments so commented-out code and prose do not count. Keeps strings. */
function stripJsComments(src) {
  let out = "", i = 0, q = null;
  while (i < src.length) {
    const c = src[i], n = src[i + 1];
    if (q) { out += c; if (c === "\\") { out += n; i += 2; continue; } if (c === q) q = null; i++; continue; }
    if (c === "\"" || c === "'" || c === "`") { q = c; out += c; i++; continue; }
    if (c === "/" && n === "/") { while (i < src.length && src[i] !== "\n") i++; continue; }
    if (c === "/" && n === "*") { const e = src.indexOf("*/", i + 2); i = e < 0 ? src.length : e + 2; continue; }
    out += c; i++;
  }
  return out;
}
const stripCssComments = (s) => s.replace(/\/\*[\s\S]*?\*\//g, "");
const stripHtmlComments = (s) => s.replace(/<!--[\s\S]*?-->/g, "");

check("syntax", (bad) => {
  for (const f of ofType(".js", ".mjs")) {
    const r = spawnSync(process.execPath, ["--input-type=module", "--check"], { input: read(f), encoding: "utf8" });
    if (r.status !== 0) bad.push(rel(f) + ": " + (r.stderr || "").split("\n").slice(0, 5).join(" ").trim());
  }
});

/* Relative references from one file. Returns [{ref, line}]. */
function references(f) {
  const ext = extname(f), refs = [];
  let src = read(f);
  if (ext === ".html") {
    src = stripHtmlComments(src);
    for (const m of src.matchAll(/\b(?:href|src)\s*=\s*["']([^"']+)["']/g)) refs.push(m[1]);
    for (const m of src.matchAll(/<style[^>]*>([\s\S]*?)<\/style>/g)) for (const u of m[1].matchAll(/url\(\s*["']?([^"')]+)["']?\s*\)/g)) refs.push(u[1]);
  } else if (ext === ".css") {
    src = stripCssComments(src);
    for (const m of src.matchAll(/url\(\s*["']?([^"')]+)["']?\s*\)/g)) refs.push(m[1]);
    for (const m of src.matchAll(/@import\s+["']([^"']+)["']/g)) refs.push(m[1]);
  } else if (ext === ".js") {
    src = stripJsComments(src);
    for (const m of src.matchAll(/\b(?:import|export)\s[^;"'`]*?\bfrom\s*["']([^"']+)["']/g)) refs.push(m[1]);
    for (const m of src.matchAll(/\bimport\s*["']([^"']+)["']/g)) refs.push(m[1]);
    for (const m of src.matchAll(/\bimport\(\s*["']([^"']+)["']\s*\)/g)) refs.push(m[1]);
  }
  return refs;
}

check("references", (bad) => {
  for (const f of runtime) {
    for (const ref of references(f)) {
      if (/^(?:[a-z][a-z0-9+.-]*:|#|\/\/)/i.test(ref)) continue; // absolute URLs are checked by no-remote; fragments are local
      if (ref.startsWith("/")) { bad.push(rel(f) + ": root-absolute reference " + ref + " (use a relative path)"); continue; }
      const target = join(dirname(f), ref.split(/[?#]/)[0]);
      if (!target.startsWith(WEB + sep)) { bad.push(rel(f) + ": " + ref + " points outside web/"); continue; }
      if (!existsSync(target) || !statSync(target).isFile()) bad.push(rel(f) + ": " + ref + " does not resolve to a file");
      if (extname(f) === ".js" && !/\.m?js$/.test(target)) bad.push(rel(f) + ": import " + ref + " must name a .js file");
    }
  }
});

check("no-remote", (bad) => {
  // XML namespace identifiers are names, not loads; the repository's address in web/version.js
  // is a link the user follows (#411), never loaded by the page.
  const allowed = /^https?:\/\/www\.w3\.org\/(?:2000\/svg|1999\/xlink|1999\/xhtml)$|^https:\/\/github\.com\/bartoszmwojcik\/Paper-soccer$/;
  for (const f of runtime) {
    const ext = extname(f), raw = read(f);
    const src = ext === ".js" ? stripJsComments(raw) : ext === ".css" ? stripCssComments(raw) : stripHtmlComments(raw);
    for (const m of src.matchAll(/https?:\/\/[^\s"'`)<>]+/gi)) {
      if (!allowed.test(m[0])) bad.push(rel(f) + ": remote URL " + m[0]);
    }
    for (const m of src.matchAll(/(?:src|href)\s*=\s*["']\/\/[^"']+/gi)) bad.push(rel(f) + ": protocol-relative URL " + m[0]);
    if (/url\(\s*["']?\/\//i.test(src)) bad.push(rel(f) + ": protocol-relative url()");
  }
});

check("fonts", (bad) => {
  const fonts = files.filter((f) => /\.(ttf|otf|woff2?)$/i.test(f));
  if (!fonts.length) bad.push("no vendored font files in web/fonts/");
  for (const f of fonts) {
    const family = relative(join(WEB, "fonts"), f).split(/[-.]/)[0];
    const lic = join(dirname(f), family + "-OFL.txt");
    if (!existsSync(lic)) bad.push(rel(f) + ": missing licence " + rel(lic));
    else if (!/SIL Open Font License/.test(read(lic))) bad.push(rel(lic) + ": not an OFL licence text");
  }
  const css = stripCssComments(read(join(WEB, "fonts.css")));
  for (const fam of ["Caveat", "Patrick Hand"]) if (!css.includes("\"" + fam + "\"")) bad.push("fonts.css: no @font-face for " + fam);
});

// strings and tokens need an async import: they run in asyncChecks() below.
results.push({ name: "strings", problems: [] }, { name: "tokens", problems: [] });

check("no-rules", (bad) => {
  if (files.some((f) => /(^|[\\/])rules\.m?js$/.test(f))) bad.push("web/ must not contain rules.js: rules live on the server");
  const banned = /\b(legalPass(?:es)?|legalMoves?|isLegal|isSideSegment|applyPass|isOccupied|goalOf|onBorder|findOutcome|botPass)\b/;
  for (const f of browserJs) {
    const src = stripJsComments(read(f));
    const m = src.match(banned);
    if (m) bad.push(rel(f) + ": rule logic '" + m[1] + "' in the browser (ADR 0001 §6)");
  }
});

/* The async checks. */
async function asyncChecks() {
  const strings = results.find((r) => r.name === "strings");
  try {
    const { STR } = await import(pathToFileURL(join(WEB, "strings.js")).href);
    const walkKeys = (o, p, out) => {
      for (const [k, v] of Object.entries(o)) {
        const path = p ? p + "." + k : k;
        if (v && typeof v === "object" && !Array.isArray(v)) walkKeys(v, path, out);
        else out.set(path, typeof v === "function" ? "fn/" + v.length : Array.isArray(v) ? "array/" + v.length : typeof v);
      }
      return out;
    };
    const langs = Object.keys(STR);
    if (!langs.includes("pl") || !langs.includes("en")) strings.problems.push("strings.js must export STR.pl and STR.en");
    const pl = walkKeys(STR.pl, "", new Map()), en = walkKeys(STR.en, "", new Map());
    for (const [k, v] of pl) if (!en.has(k)) strings.problems.push("en is missing " + k); else if (en.get(k) !== v) strings.problems.push(k + ": pl " + v + " vs en " + en.get(k));
    for (const k of en.keys()) if (!pl.has(k)) strings.problems.push("pl is missing " + k);
    // Every data-i18n key used in a page (index.html, admin.html) exists; a dotted key names a nested string.
    for (const f of ofType(".html")) for (const m of read(f).matchAll(/data-i18n="([^"]+)"/g)) if (pl.get(m[1]) !== "string") strings.problems.push(rel(f) + " uses unknown string key " + m[1]);
  } catch (e) { strings.problems.push("cannot load strings.js: " + e.message); }

  const tokens = results.find((r) => r.name === "tokens");
  try {
    const { buildTokensCss, TOKENS_JSON, TOKENS_CSS } = await import(pathToFileURL(join(WEB, "build-tokens.mjs")).href);
    const want = buildTokensCss(JSON.parse(read(TOKENS_JSON)));
    if (!existsSync(TOKENS_CSS) || read(TOKENS_CSS) !== want) tokens.problems.push("web/tokens.css is out of date: run node web/build-tokens.mjs");
    // Every var(--x) used by app.css and the modules is a defined token.
    const defined = new Set([...want.matchAll(/--([a-z0-9-]+):/g)].map((m) => m[1]));
    for (const f of [...ofType(".css"), ...browserJs]) {
      const src = extname(f) === ".css" ? stripCssComments(read(f)) : stripJsComments(read(f));
      for (const m of src.matchAll(/var\(--([a-z0-9-]+)/g)) if (!defined.has(m[1])) tokens.problems.push(rel(f) + ": unknown token --" + m[1]);
      if (extname(f) === ".js") for (const m of src.matchAll(/\b(?:css|num)\(\s*"([a-z0-9-]+)"\s*\)/g)) if (!defined.has(m[1])) tokens.problems.push(rel(f) + ": unknown token " + m[1]);
    }
  } catch (e) { tokens.problems.push("cannot check tokens: " + e.message); }

  // The depth ramp (training mode): ink stays readable on every step, in both themes.
  try {
    const src = JSON.parse(read(join(WEB, "tokens.json"))).tokens;
    const lum = (hex) => {
      const c = hex.match(/^#([0-9a-f]{2})([0-9a-f]{2})([0-9a-f]{2})$/i);
      if (!c) throw new Error("not a #rrggbb colour: " + hex);
      const [r, g, b] = c.slice(1).map((h) => { const v = parseInt(h, 16) / 255; return v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4; });
      return 0.2126 * r + 0.7152 * g + 0.0722 * b;
    };
    const ratio = (a, b) => { const [x, y] = [lum(a), lum(b)].sort((p, q) => q - p); return (x + 0.05) / (y + 0.05); };
    for (const theme of ["light", "dark"]) {
      // The sticky note's text (#404): --sticky-ink is one value for both themes.
      if (src.sticky && src["sticky-ink"]) {
        const ink = src["sticky-ink"].value || src["sticky-ink"][theme];
        const r = ratio(ink, src.sticky[theme]);
        if (r < 4.5) tokens.problems.push(`sticky-ink on sticky (${theme}): contrast ${r.toFixed(2)} < 4.5`);
      } else tokens.problems.push("tokens.json: no sticky or sticky-ink");
      let prev = null;
      for (let n = 0; n <= 3; n++) {
        const t = src["depth-" + n];
        if (!t) { tokens.problems.push("tokens.json: no depth-" + n); continue; }
        const r = ratio(t[theme], src.ink[theme]);
        if (r < 4.5) tokens.problems.push(`depth-${n} (${theme}): ink contrast ${r.toFixed(2)} < 4.5`);
        if (prev && t[theme].toLowerCase() === prev.toLowerCase()) tokens.problems.push(`depth-${n} (${theme}) equals depth-${n - 1}`);
        prev = t[theme];
      }
      if (src["depth-0"] && src["depth-0"][theme] !== src.paper[theme]) tokens.problems.push(`depth-0 (${theme}) must be the paper colour`);
      // The grade colours (the badge's ring and glyph, the move list's pill): 3:1 on paper (WCAG 1.4.11).
      for (const g of ["best", "only", "good", "inaccuracy", "mistake", "blunder", "missed-win"]) {
        const t = src["grade-" + g];
        if (!t) { tokens.problems.push("tokens.json: no grade-" + g); continue; }
        const r = ratio(t[theme], src.paper[theme]);
        if (r < 3) tokens.problems.push(`grade-${g} (${theme}): paper contrast ${r.toFixed(2)} < 3`);
      }
    }
  } catch (e) { tokens.problems.push("cannot check the depth ramp: " + e.message); }
}

await asyncChecks();

/* The training-mode queue (web/trainer.js) with a fake Worker, and the Worker's
 * protocol (web/engine/worker.mjs) with a fake engine. No browser, no wasm. */
const trainerResult = { name: "trainer", problems: [] };
results.push(trainerResult);
try { await trainerChecks(trainerResult.problems); } catch (e) { trainerResult.problems.push("check crashed: " + (e && e.stack || e)); }

async function trainerChecks(bad) {
  const T = await import(pathToFileURL(join(WEB, "trainer.js")).href);
  const { STR } = await import(pathToFileURL(join(WEB, "strings.js")).href);
  const W = await import(pathToFileURL(join(WEB, "engine", "worker.mjs")).href);
  const expect = (cond, what) => { if (!cond) bad.push(what); };
  const settle = async () => { for (let i = 0; i < 400; i++) await new Promise((r) => setImmediate(r)); };

  /* Synthetic passes: each entry [by, passesInMove]; every pass but a move's last bounces.
   * The points only need to be distinct: the trainer reads no geometry. */
  const game = (spec, from = 0) => {
    const out = []; let x = from;
    spec.forEach(([by, n], move) => {
      for (let j = 0; j < n; j++) { out.push({ from: { x, y: 0 }, to: { x: x + 1, y: 0 }, by, move, bounce: j < n - 1 }); x++; }
    });
    return out;
  };
  const evalOf = (budget, extra = {}) => ({ ok: true, ended: false, toMove: "first", single: false, score: 0, chance: 0.5, fact: "-", solved: false, top: "0", nodes: budget, depth: 1, line: [], ...extra });
  const verdictOf = (v = "good", extra = {}) => ({ ok: true, k: 0, side: "first", verdict: v, exact: false, before: 0.5, after: 0.48, factBefore: "-", factAfter: "-", top: false, alt: null, only: false, nodes: 1, depth: 1, ...extra });

  /* A fake Worker. respond(msg, n) returns {result, ms}, "crash", or null (keep it in flight). */
  function fakeFactory(respond = () => null, { ready = true } = {}) {
    const f = { workers: [], sent: [] };
    f.make = () => {
      const w = {
        terminated: false, sent: [], onmessage: null, onerror: null,
        postMessage(msg) {
          if (w.terminated) throw new Error("postMessage after terminate");
          w.sent.push(msg); f.sent.push(msg);
          setImmediate(() => {
            if (w.terminated) return;
            const r = respond(msg, f.sent.length - 1);
            if (r === "crash") w.onerror && w.onerror({ message: "out of memory" });
            else if (r) w.onmessage && w.onmessage({ data: { id: msg.id, result: r.result, ms: r.ms ?? 10 } });
          });
        },
        terminate() { w.terminated = true; },
      };
      f.workers.push(w);
      setImmediate(() => { if (!w.terminated && w.onmessage) w.onmessage({ data: ready ? { ready: true } : { ready: false, error: "no WebAssembly" } }); });
      return w;
    };
    return f;
  }
  const answer = (overrides = {}) => (msg) => msg.op === "evaluate"
    ? { result: evalOf(msg.budget), ms: 10 }
    : { result: (overrides.verdict || (() => verdictOf()))(msg), ms: 10 };
  const nonDecreasing = (xs) => xs.every((x, i) => i === 0 || xs[i - 1] <= x);

  // Boundaries: only complete moves; a bounce in progress adds nothing.
  {
    const ps = game([["bot", 1], ["human", 3], ["bot", 2]]);
    expect(JSON.stringify(T.moveBoundaries(ps)) === "[0,1,4,6]", "moveBoundaries: " + JSON.stringify(T.moveBoundaries(ps)));
    expect(JSON.stringify(T.moveBoundaries(ps.slice(0, 3))) === "[0,1]", "moveBoundaries with a bounce in progress");
    expect(JSON.stringify(T.moveBoundaries(ps.slice(0, 3), true)) === "[0,1,3]", "moveBoundaries closes a last bouncing move when the game ended on the board");
    expect(T.positionKey("10x8", ps.slice(0, 1)) !== T.positionKey("8x6", ps.slice(0, 1)), "positionKey includes the size");
  }

  // 1. Breadth first, the human's move first (a training game: bot, human, bot).
  {
    const f = fakeFactory(answer());
    const ps = game([["bot", 1], ["human", 2], ["bot", 1]]);
    const t = T.createTrainer({ size: "10x8", passes: ps, mode: "game", workerFactory: f.make, constants: { earlyMoves: 0 } });
    expect(t.status() === "loading", "status before ready: " + t.status());
    await settle();
    expect(t.status() === "ready", "status after ready: " + t.status());
    const budgets = f.sent.map((m) => m.budget);
    expect(nonDecreasing(budgets), "breadth first: budgets in order " + budgets.join(","));
    expect(f.sent.length === 3 * (4 + 3), "jobs for 4 positions and 3 moves at 3 rungs: " + f.sent.length);
    const first = f.sent[0], firstVerdict = f.sent.find((m) => m.op === "verdict");
    expect(first.op === "evaluate" && first.passes.length === 1, "the human's move first: first job evaluates the position before it");
    expect(firstVerdict && firstVerdict.passesBefore.length === 1 && firstVerdict.move.length === 2, "the human's move gets the first verdict");
    expect(firstVerdict.before && firstVerdict.after && firstVerdict.before.nodes === 20000, "verdict carries both cached evals at its rung");
    expect(first.passes.every((p) => Object.keys(p).join() === "from,to"), "passes are sent as from/to only");
    const m = t.move(1);
    expect(m.status === "ready" && m.budget === 1000000 && m.label === "1M" && m.depth === 3, "move 1 at 1M: " + JSON.stringify(m));
    expect(t.position(3).label === "1M", "the last position at 1M");
    expect(JSON.stringify(t.progress()) === JSON.stringify({ rung: 1000000, done: 3, total: 3 }), "progress at the end: " + JSON.stringify(t.progress()));

    // 2. Cache hits: the same passes again ask nothing; a bounce enqueues nothing.
    const n = f.sent.length;
    t.setPasses(ps);
    t.setPasses([...ps, { from: { x: 4, y: 0 }, to: { x: 5, y: 0 }, by: "human", move: 3, bounce: true }]);
    await settle();
    expect(f.sent.length === n, "a cached rung or a bouncing pass asked the Worker again: " + (f.sent.length - n) + " jobs");
    expect(t.moveCount() === 3, "a bouncing pass made a complete move");
    // the move completes: only the new position and the new verdict, per rung
    t.setPasses(game([["bot", 1], ["human", 2], ["bot", 1], ["human", 2]]));
    await settle();
    const added = f.sent.slice(n);
    expect(added.length === 3 * 2 && added.filter((x) => x.op === "evaluate").every((x) => x.passes.length === 6), "a new move adds one position and one verdict per rung: " + added.length);
    // another trainer on the same cache asks nothing
    const f2 = fakeFactory(answer());
    const cache = new Map();
    const a = T.createTrainer({ size: "10x8", passes: ps, workerFactory: fakeFactory(answer()).make, cache });
    await settle();
    const b = T.createTrainer({ size: "10x8", passes: ps, workerFactory: f2.make, cache });
    await settle();
    expect(f2.sent.length === 0, "a shared cache still asked the Worker " + f2.sent.length + " times");
    expect(b.move(0).status === "ready", "cached verdicts show at once");

    // 3. Leaving terminates the Worker, and nothing more is asked.
    const w = f.workers[f.workers.length - 1];
    t.close(); a.close(); b.close();
    expect(w.terminated, "close() did not terminate the Worker");
    const m2 = f.sent.length;
    t.setPasses(game([["bot", 1], ["human", 1], ["bot", 1], ["human", 1], ["bot", 1]]));
    await settle();
    expect(f.sent.length === m2, "a closed trainer still asked the Worker");
  }

  // 4. A takeback cancels: terminate and restart; the cache is kept, the rung in flight runs again.
  {
    let hold = true;
    const f = fakeFactory((msg) => (hold && msg.budget === 200000 ? null : answer()(msg)));
    const ps = game([["human", 1], ["bot", 1], ["human", 1]]);
    const t = T.createTrainer({ size: "10x8", passes: ps, workerFactory: f.make, constants: { rungs: [20000, 200000], earlyMoves: 0 } });
    await settle();
    const before = f.sent.length;
    expect(f.sent[before - 1].budget === 200000, "a 200k job is in flight");
    hold = false;
    t.takeback(ps.slice(0, 2));
    await settle();
    expect(f.workers.length === 2 && f.workers[0].terminated, "takeback did not terminate and restart the Worker");
    const again = f.workers[1].sent;
    expect(again.every((m) => m.budget === 200000), "after a takeback a 20k rung ran again (the cache was lost)");
    expect(again.length === 3 + 2, "after the takeback: 3 positions and 2 verdicts at 200k, got " + again.length);
    expect(t.moveCount() === 2 && t.move(1).budget === 200000, "the shorter game is analysed");
    t.close();
  }

  // 5. Device cap: a 20k rung slower than 2 s stops the ladder at 200k.
  {
    const f = fakeFactory((msg) => ({ ...answer()(msg), ms: msg.budget === 20000 && msg.op === "evaluate" ? 2100 : 10 }));
    const events = [];
    const t = T.createTrainer({ size: "10x8", passes: game([["human", 1], ["bot", 1]]), workerFactory: f.make, constants: { earlyMoves: 0 } });
    t.subscribe((e) => events.push(e.type));
    await settle();
    expect(t.capped() && events.includes("cap"), "the device cap was not hit");
    const top = Math.max(...f.sent.map((m) => m.budget));
    expect(top === 200000, "a slow device still ran " + top);
    expect(t.move(0).budget === 200000 && JSON.stringify(t.progress()) === JSON.stringify({ rung: 200000, done: 2, total: 2 }), "capped move state or progress: " + JSON.stringify(t.progress()));
    t.close();
    // a Worker's first job (the wasm warm-up) does not count
    const c = fakeFactory((msg, n) => ({ ...answer()(msg), ms: n === 0 ? 3000 : 10 }));
    const w = T.createTrainer({ size: "10x8", passes: game([["human", 1]]), workerFactory: c.make });
    await settle();
    expect(!w.capped(), "a slow first job (the warm-up) capped the device");
    w.close();
    // 1.9 s and exactly 2 s at 20k are not slow: the ladder goes on to 1M
    for (const ms of [1900, 2000]) {
      const g = fakeFactory((msg) => ({ ...answer()(msg), ms }));
      const u = T.createTrainer({ size: "10x8", passes: game([["human", 1]]), workerFactory: g.make });
      await settle();
      expect(!u.capped() && Math.max(...g.sent.map((m) => m.budget)) === 1000000, ms / 1000 + " s at 20k capped the device");
      u.close();
    }
  }

  // 6. A crash while a job is in flight: that move is unavailable, the next job still runs.
  {
    let crashed = 0;
    const f = fakeFactory((msg) => (msg.op === "verdict" && !crashed++ ? "crash" : answer()(msg)));
    const t = T.createTrainer({ size: "10x8", passes: game([["bot", 1], ["human", 1], ["bot", 1]]), workerFactory: f.make, constants: { rungs: [20000] } });
    await settle();
    expect(f.workers.length === 2 && f.workers[0].terminated, "the crashed Worker was not replaced");
    expect(t.move(1).status === "unavailable" && t.move(1).failed === "crash", "the crashed move: " + JSON.stringify(t.move(1)));
    expect(t.move(0).status === "ready" && t.move(2).status === "ready", "the next jobs did not run after a crash");
    expect(t.status() === "ready", "a crash after a start is not the engine down: " + t.status());
    t.close();
    // a crash at a deeper rung keeps the shallower verdict
    let n200 = 0;
    const g = fakeFactory((msg) => (msg.budget === 200000 && msg.op === "verdict" && !n200++ ? "crash" : answer()(msg)));
    const u = T.createTrainer({ size: "10x8", passes: game([["human", 1]]), workerFactory: g.make, constants: { earlyMoves: 0 } });
    await settle();
    expect(u.move(0).status === "ready" && u.move(0).budget === 20000 && u.move(0).failed === "crash", "a deeper crash dropped the 20k verdict: " + JSON.stringify(u.move(0)));
    expect(!g.sent.some((m) => m.budget === 1000000 && m.op === "verdict"), "a crashed move went on deepening");
    u.close();
    // the reactor refuses a position: "—" (status error), the rest goes on
    const h = fakeFactory((msg) => (msg.op === "evaluate" && msg.passes.length === 2 ? { result: { ok: false, error: "passes do not replay" } } : answer()(msg)));
    const v = T.createTrainer({ size: "10x8", passes: game([["human", 1], ["bot", 1], ["human", 1]]), workerFactory: h.make, constants: { rungs: [20000] } });
    await settle();
    expect(v.move(1).status === "error" && v.move(2).status === "error" && v.move(0).status === "ready", "a refused position: " + [0, 1, 2].map((k) => v.move(k).status));
    // the bar tells a refused position from a pending one (#391): position().failed. In a training
    // game position 3 is the live one: asked for on its own (#389), so analysed, never "failed"
    expect(v.position(2).failed === "error" && !v.position(2).eval && v.position(1).failed === null && !!v.position(3).eval && v.position(3).failed === null,
      "position().failed: " + [1, 2, 3].map((i) => v.position(i).failed));
    v.close();
    // in a review position 3 is never asked for: both moves next to it failed, so it is not pending either
    const vr = T.createTrainer({ size: "10x8", passes: game([["human", 1], ["bot", 1], ["human", 1]]), mode: "review", workerFactory: h.make, constants: { rungs: [20000] } });
    await settle();
    expect(!vr.position(3).eval && vr.position(3).failed === "error", "review: a position no one asks for: " + vr.position(3).failed);
    vr.close();
    // and a crash on a position's first rung
    let ec = 0;
    const cr = fakeFactory((msg) => (msg.op === "evaluate" && msg.passes.length === 1 && !ec++ ? "crash" : answer()(msg)));
    const w = T.createTrainer({ size: "10x8", passes: game([["human", 1], ["bot", 1]]), workerFactory: cr.make, constants: { rungs: [20000] } });
    expect(w.position(1).failed === null, "a pending position is not failed");
    await settle();
    expect(w.position(1).failed === "crash" && w.position(0).failed === null, "a crashed position: " + w.position(1).failed);
    w.close();
  }

  // 7. An engine that fails to start: unavailable, nothing asked.
  {
    const f = fakeFactory(answer(), { ready: false });
    const statuses = [];
    const t = T.createTrainer({ size: "10x8", passes: game([["human", 1]]), workerFactory: f.make });
    t.subscribe((e) => e.type === "status" && statuses.push(e.status));
    await settle();
    expect(t.status() === "unavailable" && statuses.includes("unavailable"), "a failed start is not unavailable: " + t.status());
    expect(t.move(0).status === "unavailable" && f.sent.length === 0, "a failed start: " + JSON.stringify(t.move(0)));
    const u = T.createTrainer({ size: "10x8", passes: [], workerFactory: () => { throw new Error("no Worker"); } });
    expect(u.status() === "unavailable", "a Worker that cannot be created is not unavailable");
    let errored = 0;
    const g = { make: () => { const w = { postMessage() {}, terminate() { w.terminated = true; } }; setImmediate(() => w.onerror && (errored++, w.onerror({}))); return w; } };
    const v = T.createTrainer({ size: "10x8", passes: [], workerFactory: g.make });
    await settle();
    expect(errored === 1 && v.status() === "unavailable", "a Worker failing before ready is not unavailable");
  }

  // 8. The early-move rule, a proof is final, the only-move mark.
  {
    const verdict = (msg) => {
      const k = msg.passesBefore.length; // one pass per move: the move's number
      if (k === 3) return verdictOf("mistake", { exact: true, factAfter: "L" });
      if (k === 4) return verdictOf("best", { only: true });
      if (k === 11) return verdictOf("inaccuracy");
      return verdictOf("mistake");
    };
    const f = fakeFactory(answer({ verdict }));
    const spec = Array.from({ length: 12 }, (_, i) => [i % 2 ? "bot" : "human", 1]);
    const t = T.createTrainer({ size: "10x8", passes: game(spec), workerFactory: f.make });
    await settle();
    expect(t.move(2).mark === "early", "k 2, not exact: " + t.move(2).mark);
    expect(t.move(9).mark === "early" && t.move(10).mark === "mistake" && t.move(11).mark === "inaccuracy", "k 9 / 10 / 11: " + [9, 10, 11].map((k) => t.move(k).mark));
    const p = t.move(3);
    expect(p.mark === "mistake" && p.final && p.label === "proof" && p.depth === 3 && p.budget === 20000, "an exact early move: " + JSON.stringify(p));
    expect(f.sent.filter((m) => m.op === "verdict" && m.passesBefore.length === 3).length === 1, "a proven verdict was deepened");
    expect(t.move(4).mark === "early", "an inexact early only move is still —");
    for (const k of [0, 1, 2]) expect(t.move(k).budget === 20000, "early move " + k + " not at 20k only: " + t.move(k).budget);
    for (const k of [10, 11]) expect(t.move(k).budget === 1000000, "move " + k + " not at 1M");
    t.close();
    const g = fakeFactory(answer({ verdict: () => verdictOf("best", { only: true }) }));
    const u = T.createTrainer({ size: "10x8", passes: game(spec), workerFactory: g.make, constants: { earlyMoves: 0 } });
    await settle();
    expect(u.move(0).mark === "only", "the only-move mark: " + u.move(0).mark);
    u.close();
  }

  // 9. Review: the whole game at 20k in game order, then 200k, then 1M; the move looked at first; past the cap on demand.
  {
    const f = fakeFactory(answer());
    const ps = game([["bot", 1], ["human", 1], ["bot", 1], ["human", 1]]);
    const progressSeen = [];
    const t = T.createTrainer({ size: "10x8", passes: ps, mode: "review", workerFactory: f.make, constants: { earlyMoves: 0 } });
    t.subscribe((e) => e.type === "progress" && progressSeen.push(e.progress.rung + ":" + e.progress.done + "/" + e.progress.total));
    await settle();
    const evals20 = f.sent.filter((m) => m.budget === 20000 && m.op === "evaluate").map((m) => m.passes.length);
    expect(evals20.join() === "0,1,2,3,4", "review 20k in game order: " + evals20);
    expect(nonDecreasing(f.sent.map((m) => m.budget)) && Math.max(...f.sent.map((m) => m.budget)) === 1000000, "review goes on to 1M");
    expect(progressSeen.includes("20000:2/4") && progressSeen.includes("200000:2/4") && progressSeen[progressSeen.length - 1] === "1000000:4/4", "review progress: " + progressSeen.join(" "));
    expect([0, 1, 2, 3].every((k) => t.move(k).budget === 1000000), "every reviewed move at 1M");
    t.close();
    // a slow device stops at 200k; a selected move, and only it, goes past the cap
    const h = fakeFactory((msg) => ({ ...answer()(msg), ms: 2100 }));
    const v = T.createTrainer({ size: "10x8", passes: ps, mode: "review", workerFactory: h.make, constants: { earlyMoves: 0 } });
    await settle();
    const n = h.sent.length;
    expect(v.capped() && !v.deepening() && Math.max(...h.sent.map((m) => m.budget)) === 200000, "a slow device's review stops at 200k");
    v.look(1);
    await settle();
    expect(h.sent.length === n, "looking at a move went past the cap");
    v.deepen(2);
    expect(v.deepening(), "deepening() while a selected move runs past the cap");
    await settle();
    const deep = h.sent.slice(n);
    expect(deep.length === 3 && deep.every((m) => m.budget === 1000000), "deepen(2) ran " + deep.map((m) => m.op + m.budget).join(","));
    expect(v.move(2).budget === 1000000 && v.move(1).budget === 200000 && !v.deepening(), "deepen reached only that move");
    v.close();
    // the move looked at goes ahead of the others' 200k
    const g = fakeFactory(answer());
    const u = T.createTrainer({ size: "10x8", passes: ps, mode: "review", workerFactory: g.make, constants: { earlyMoves: 0 } });
    u.look(3);
    await settle();
    const order = g.sent.map((m) => m.budget);
    const first1M = order.indexOf(1000000), last200 = order.lastIndexOf(200000);
    expect(first1M >= 0 && first1M < last200, "the move looked at waited for the whole 200k pass");
    expect(order.indexOf(200000) > order.lastIndexOf(20000), "the move looked at jumped the 20k pass");
    expect(T.rungLabel(200000) === "200k", "rungLabel");
    u.close();
  }

  // 10. A proof found at a deeper rung holds at every rung (game 75dd427822c0a4f8, move 42): the
  // position before move 2 is proven lost only at 1M, the position after it at 20k already.
  // Move 2's exact 20k "blunder" is graded again from the proof: "lost", not a blunder.
  {
    const evaluate = (msg) => {
      const i = msg.passes.length; // one pass per move: the position's number
      if (i === 2 && msg.budget === 1000000) return evalOf(msg.budget, { chance: 0, fact: "L", solved: true });
      if (i === 3) return evalOf(msg.budget, { chance: 1, fact: "W", solved: true });
      return evalOf(msg.budget);
    };
    const verdict = (msg) => {
      if (msg.before.fact === "L") return verdictOf("lost", { exact: true, before: 0, after: 0, factBefore: "L", factAfter: "L" });
      if (msg.after.fact === "W") return verdictOf("blunder", { exact: true, after: 0, factAfter: "L" });
      if (msg.after.fact === "L") return verdictOf("best", { exact: true, after: 1, factAfter: "W" });
      return verdictOf("good");
    };
    const f = fakeFactory((msg) => ({ result: msg.op === "evaluate" ? evaluate(msg) : verdict(msg), ms: 10 }));
    const ps = game([["bot", 1], ["human", 1], ["human", 1]]);
    const t = T.createTrainer({ size: "10x8", passes: ps, mode: "review", workerFactory: f.make, constants: { earlyMoves: 0 } });
    await settle();
    const m = t.move(2);
    expect(m.mark === "lost" && m.final && m.label === "proof", "a move from a position proven lost at a deeper rung: " + JSON.stringify(m));
    expect(t.move(1).mark === "best" && t.move(1).verdict.factAfter === "W", "the move into it graded again from the proof: " + JSON.stringify(t.move(1)));
    expect([20000, 200000, 1000000].every((b) => f.sent.filter((x) => x.op === "evaluate" && x.passes.length === 2 && x.budget === b).length === 1), "the proven position evaluated once per rung");
    expect(t.position(2).label === "proof" && T.proven(t.position(2).eval), "the position shows its proof");
    t.close();
  }

  // 11. Early moves (k < 10) run at 20k only, deeper on demand (#389). One pass per move, so a
  // job's pass count is its position's number (evaluate) or its move's (verdict).
  {
    const idx = (m) => (m.op === "evaluate" ? m.passes.length : m.passesBefore.length);
    const deepest = (sent, op, i) => Math.max(0, ...sent.filter((m) => m.op === op && idx(m) === i).map((m) => m.budget));
    const spec = Array.from({ length: 12 }, (_, i) => [i % 2 ? "bot" : "human", 1]);
    for (const mode of ["game", "review"]) {
      const f = fakeFactory(answer());
      const seen = [];
      const t = T.createTrainer({ size: "10x8", passes: game(spec), mode, workerFactory: f.make });
      t.subscribe((e) => e.type === "progress" && seen.push(e.progress.rung + ":" + e.progress.done + "/" + e.progress.total));
      await settle();
      const early = Array.from({ length: 10 }, (_, k) => k);
      expect(early.every((k) => deepest(f.sent, "verdict", k) === 20000 && t.move(k).budget === 20000 && t.move(k).mark === "early"), mode + ": an early move went past 20k: " + early.map((k) => deepest(f.sent, "verdict", k)));
      expect(early.every((i) => deepest(f.sent, "evaluate", i) === 20000), mode + ": a position before an early move went past 20k: " + early.map((i) => deepest(f.sent, "evaluate", i)));
      expect([10, 11, 12].every((i) => deepest(f.sent, "evaluate", i) === 1000000) && [10, 11].every((k) => t.move(k).budget === 1000000), mode + ": position 10 and the moves from it did not climb to 1M");
      expect(f.sent.length === 3 * 13 + 3 * 12 - 2 * (10 + 10), mode + ": jobs: 13 positions and 12 verdicts at 20k, 3 + 2 at 200k and 1M, got " + f.sent.length);
      expect(nonDecreasing(f.sent.map((m) => m.budget)), mode + ": not breadth first");
      expect(seen.includes("20000:11/12") && seen.includes("200000:0/2") && seen.includes("1000000:1/2"), mode + ": progress counts only the moves due at a rung: " + seen.join(" "));
      expect(JSON.stringify(t.progress()) === JSON.stringify({ rung: 1000000, done: 2, total: 2 }), mode + ": progress at the end: " + JSON.stringify(t.progress()));
      // looking at an early move takes it up the ladder; the counter stays at its end
      const n = f.sent.length;
      t.look(2);
      await settle();
      const more = f.sent.slice(n);
      expect(more.length === 6 && t.move(2).budget === 1000000 && t.move(3).budget === 20000, mode + ": look(2) ran " + more.map((m) => m.op + idx(m) + "@" + m.budget).join(","));
      expect(JSON.stringify(t.progress()) === JSON.stringify({ rung: 1000000, done: 2, total: 2 }), mode + ": looking at an early move moved the counter: " + JSON.stringify(t.progress()));
      t.close();
    }
    // a game of early moves only: the counter ends at 20k; in a training game the live
    // position (an evaluation only) still climbs, in a review it does not
    for (const mode of ["game", "review"]) {
      const f = fakeFactory(answer());
      const t = T.createTrainer({ size: "10x8", passes: game(spec.slice(0, 4)), mode, workerFactory: f.make });
      await settle();
      expect(JSON.stringify(t.progress()) === JSON.stringify({ rung: 20000, done: 4, total: 4 }), mode + ": early moves only, progress: " + JSON.stringify(t.progress()));
      expect(!f.sent.some((m) => m.op === "verdict" && m.budget > 20000) && [0, 1, 2, 3].every((i) => deepest(f.sent, "evaluate", i) === 20000), mode + ": an early move went past 20k");
      const live = deepest(f.sent, "evaluate", 4);
      expect(mode === "game" ? live === 1000000 && t.position(4).label === "1M" : live === 20000, mode + ": the last position reached " + live);
      t.close();
    }
    // the live position on a slow device stops at the cap
    {
      const f = fakeFactory((msg) => ({ ...answer()(msg), ms: 2100 }));
      const t = T.createTrainer({ size: "10x8", passes: game(spec.slice(0, 2)), workerFactory: f.make });
      await settle();
      expect(t.capped() && deepest(f.sent, "evaluate", 2) === 200000 && deepest(f.sent, "evaluate", 1) === 20000, "a slow device's live position: " + [1, 2].map((i) => deepest(f.sent, "evaluate", i)));
      t.close();
    }
    // the game moves on: a position no longer live starts no further rungs; the one in flight finishes
    {
      let held = null;
      const f = fakeFactory((msg) => (msg.op === "evaluate" && msg.passes.length === 3 && msg.budget === 200000 ? (held = msg, null) : answer()(msg)));
      const t = T.createTrainer({ size: "10x8", passes: game(spec.slice(0, 3)), workerFactory: f.make });
      await settle();
      expect(held && f.sent[f.sent.length - 1] === held, "the live position's 200k is in flight");
      expect(!t.move(2).running && t.position(3).running, "the early move into the live position is not shown running while the position climbs past its 20k");
      t.setPasses(game(spec.slice(0, 4)));
      await settle();
      expect(f.sent[f.sent.length - 1] === held, "a job started while one was in flight");
      f.workers[0].onmessage({ data: { id: held.id, result: evalOf(200000), ms: 10 } });
      await settle();
      expect(t.position(3).budget === 200000 && deepest(f.sent, "evaluate", 3) === 200000, "the old live position: the rung in flight finished, nothing deeper: " + deepest(f.sent, "evaluate", 3));
      expect(deepest(f.sent, "evaluate", 4) === 1000000 && t.move(3).budget === 20000, "the new live position climbs, the early move into it stays at 20k");
      // Cofnij: the position on the board is live again and climbs on
      t.takeback(game(spec.slice(0, 3)));
      await settle();
      expect(deepest(f.sent, "evaluate", 3) === 1000000, "after a takeback the live position did not climb: " + deepest(f.sent, "evaluate", 3));
      t.close();
    }
    // a capped review: looking at an early move stops at the cap, selecting it goes to 1M
    {
      const f = fakeFactory((msg) => ({ ...answer()(msg), ms: 2100 }));
      const t = T.createTrainer({ size: "10x8", passes: game(spec.slice(0, 4)), mode: "review", workerFactory: f.make });
      await settle();
      t.look(1);
      await settle();
      expect(t.capped() && t.move(1).budget === 200000 && t.move(0).budget === 20000, "a capped review, look(1): " + t.move(1).budget);
      t.deepen(1);
      await settle();
      expect(t.move(1).budget === 1000000 && t.move(2).budget === 20000, "a capped review, deepen(1): " + t.move(1).budget);
      t.close();
    }
  }

  // Strings: every mark and label the trainer gives has an icon, a word and a rung text.
  for (const lang of ["pl", "en"]) {
    const s = STR[lang].trainer;
    if (!s) { bad.push("strings: no " + lang + ".trainer"); continue; }
    for (const mark of ["best", "only", "good", "inaccuracy", "mistake", "blunder", "missed-win", "lost", "single", "early"]) {
      if (typeof s.icon[mark] !== "string" || typeof s.verdict[mark] !== "string") bad.push(`strings ${lang}: no icon or word for ${mark}`);
    }
    for (const label of ["20k", "200k", "1M", "proof"]) if (typeof s.rung[label] !== "string" || typeof s.depthAria[label] !== "string") bad.push(`strings ${lang}: no rung text for ${label}`);
  }
  expect(STR.pl.trainer.aria(STR.pl.trainer.verdict.mistake, STR.pl.trainer.depthAria["200k"]) === "błąd, analiza 200k", "the Polish aria label: " + STR.pl.trainer.aria(STR.pl.trainer.verdict.mistake, STR.pl.trainer.depthAria["200k"]));
  expect(STR.pl.trainer.progress("200k", 12, 37) === "Analiza 200k: 12 / 37", "the Polish progress text");

  // A training game's last-move box: the latest move of each side, the player's chance, the better move.
  {
    const fake = (sides) => ({ moveCount: () => sides.length, move: (k) => ({ k, human: sides[k] }) });
    const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
    expect(same(T.latestMoves(fake([])), []), "latestMoves: no move, no row");
    expect(same(T.latestMoves(fake([false])), [0]), "latestMoves: the bot started: only its row");
    expect(same(T.latestMoves(fake([true, false, true, false])), [2, 3]), "latestMoves: the player's move, then the bot's reply");
    expect(same(T.latestMoves(fake([true, false, true])), [1, 2]), "latestMoves: the bot's move, then the player's, in game order");
    const v = (o) => Object.assign({ verdict: "good", before: 0.62, after: 0.19, top: true }, o);
    expect(same(T.playerChance({ human: true, verdict: v() }), { before: 0.62, after: 0.19 }), "playerChance: the player's own move as graded");
    const flipped = T.playerChance({ human: false, verdict: v() });
    expect(Math.abs(flipped.before - 0.38) < 1e-9 && Math.abs(flipped.after - 0.81) < 1e-9, "playerChance: the bot's move flipped to the player's chance");
    expect(T.playerChance({ human: false, verdict: null }) === null, "playerChance: nothing before a verdict");
    expect(T.showBetter({ human: true, mark: "inaccuracy", verdict: v({ top: false }) }), "showBetter: the player's non-top move");
    expect(!T.showBetter({ human: true, mark: "best", verdict: v({ top: true }) }), "showBetter: not under the player's top move");
    for (const mark of ["mistake", "blunder", "missed-win"]) expect(T.showBetter({ human: false, mark, verdict: v({ top: false }) }), "showBetter: under the bot's " + mark);
    expect(!T.showBetter({ human: true, mark: "lost", verdict: v({ top: false, factBefore: "L" }) }) && !T.showBetter({ human: false, mark: "blunder", verdict: v({ top: false, factBefore: "L" }) }), "showBetter: not from a position proven lost");
    for (const mark of ["inaccuracy", "good", "early"]) expect(!T.showBetter({ human: false, mark, verdict: v({ top: false }) }), "showBetter: not under the bot's " + mark);
    expect(STR.pl.trainer.botBetter("↙↓") === "Bot powinien był: ↙↓" && STR.pl.trainer.yourChance("38% → 81%") === "Twoja szansa: 38% → 81%", "the Polish box texts");
    expect(typeof STR.en.trainer.botBetter === "function" && typeof STR.en.trainer.yourChance === "function", "the English box texts");
  }

  // The Worker's protocol with a fake engine: ready, one job at a time in order, ms, errors.
  {
    const scope = () => { const s = { out: [], handlers: [], postMessage: (m) => s.out.push(m), addEventListener: (_t, fn) => s.handlers.push(fn) }; s.send = (data) => s.handlers.forEach((fn) => fn({ data })); return s; };
    const calls = [];
    const engine = {
      evaluate: (size, passes, budget) => { calls.push("e" + passes.length); return evalOf(budget); },
      verdict: (size, pb, move, before, after, best, budget) => { calls.push("v"); if (budget === 1) throw new Error("boom"); return verdictOf(); },
    };
    const s = scope();
    W.serve(s, async () => engine);
    s.send({ id: 1, op: "evaluate", size: "10x8", passes: [{}, {}], budget: 20000 });
    s.send({ id: 2, op: "verdict", size: "10x8", passesBefore: [], move: [], before: {}, after: {}, budget: 1 });
    s.send({ id: 3, op: "nonsense" });
    await settle();
    expect(JSON.stringify(s.out[0]) === '{"ready":true}', "worker: first message " + JSON.stringify(s.out[0]));
    expect(s.out.slice(1).map((m) => m.id).join() === "1,2,3" && calls.join() === "e2,v", "worker: jobs in order " + JSON.stringify(s.out));
    expect(s.out[1].result.nodes === 20000 && typeof s.out[1].ms === "number", "worker: {id, result, ms}");
    expect(s.out[2].result.ok === false && /boom/.test(s.out[2].result.error) && s.out[3].result.ok === false, "worker: a throwing engine answers an Error");
    const z = scope();
    W.serve(z, async () => { throw new Error("engine-wasm.wasm: HTTP 404"); });
    z.send({ id: 9, op: "evaluate" });
    await settle();
    expect(z.out[0].ready === false && /404/.test(z.out[0].error) && z.out[1].id === 9 && z.out[1].result.ok === false, "worker: a failed load " + JSON.stringify(z.out));
  }
}

/* The privacy page matches the code (#408, no browser): its localStorage keys and cookie. */
const PRIVACY_TEST = join(WEB, "..", "test", "web", "privacy.test.mjs");
if (existsSync(PRIVACY_TEST)) check("privacy", (bad) => {
  const r = spawnSync(process.execPath, [PRIVACY_TEST], { encoding: "utf8", timeout: 60000 });
  if (r.status !== 0) bad.push(rel(PRIVACY_TEST) + " failed:\n" + ((r.stdout || "") + (r.stderr || "")).trim().split("\n").map((l) => "       " + l).join("\n"));
});

/* The installed version (#411, no browser): web/version.js and deploy/build-info.sh. */
const VERSION_TEST = join(WEB, "..", "test", "web", "version.test.mjs");
if (existsSync(VERSION_TEST)) check("version", (bad) => {
  const r = spawnSync(process.execPath, [VERSION_TEST], { encoding: "utf8", timeout: 60000 });
  if (r.status !== 0) bad.push(rel(VERSION_TEST) + " failed:\n" + ((r.stdout || "") + (r.stderr || "")).trim().split("\n").map((l) => "       " + l).join("\n"));
});

/* The replay unit test (no browser). */
const REPLAY_TEST = join(WEB, "..", "test", "web", "replay.test.mjs");
if (existsSync(REPLAY_TEST)) check("replay", (bad) => {
  const r = spawnSync(process.execPath, [REPLAY_TEST], { encoding: "utf8", timeout: 60000 });
  if (r.status !== 0) bad.push(rel(REPLAY_TEST) + " failed:\n" + ((r.stdout || "") + (r.stderr || "")).trim().split("\n").map((l) => "       " + l).join("\n"));
});

/* The browser test (test/web/ui.test.mjs): the start screen, creator mode and the
 * match screen in headless Chrome against test/web/mock-server.mjs. It skips
 * itself when no Chrome is found; `--no-ui` skips it here. */
const notes = [];
const UI_TEST = join(WEB, "..", "test", "web", "ui.test.mjs");
if (process.argv.includes("--no-ui")) notes.push("ui skipped (--no-ui)");
else if (existsSync(UI_TEST)) check("ui", (bad) => {
  const r = spawnSync(process.execPath, [UI_TEST], { encoding: "utf8", timeout: 360000 });
  const out = ((r.stdout || "") + (r.stderr || "")).trim();
  if (r.status !== 0) bad.push(rel(UI_TEST) + " failed" + (r.error ? " (" + r.error.message + ")" : "") + ":\n" + out.split("\n").map((l) => "       " + l).join("\n"));
  else if (/^skipped/m.test(out)) notes.push("ui " + out.split("\n").find((l) => l.startsWith("skipped")));
});

let failed = 0;
for (const r of results) {
  if (r.problems.length) { failed++; console.log("FAIL " + r.name); for (const p of r.problems) console.log("     " + p); }
  else console.log("ok   " + r.name);
}
for (const n of notes) console.log("note " + n);
console.log(failed ? `\n${failed} of ${results.length} checks failed` : `\nall ${results.length} checks passed (${files.length} files in web/)`);
process.exit(failed ? 1 : 0);
