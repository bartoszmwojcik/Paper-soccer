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
  // XML namespace identifiers are names, not loads.
  const allowed = /^https?:\/\/www\.w3\.org\/(?:2000\/svg|1999\/xlink|1999\/xhtml)$/;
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
}

await asyncChecks();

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
  const r = spawnSync(process.execPath, [UI_TEST], { encoding: "utf8", timeout: 180000 });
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
