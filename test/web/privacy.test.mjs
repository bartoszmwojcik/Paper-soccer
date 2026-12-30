#!/usr/bin/env node
// privacy.test.mjs — the privacy page matches the code (issue #408), no browser.
//   node test/web/privacy.test.mjs
// Run by `node web/check.mjs` (the "privacy" check). It reads every web/*.js file and
// collects the localStorage keys the client uses: the "paper-soccer.…" string literals
// and the keys behind the pages' stored("x") / store("x", …) helpers (which prefix
// "paper-soccer."). A key only ever removed (an old one cleaned up) is not stored, so it
// is left out. That set must equal web/privacy-text.js › STORAGE_KEYS. The cookie it
// lists must be the server's (src/PaperSoccer/Server.hs › cookieName) and the mock's, and
// no client code may write document.cookie. Both languages describe every key.
// Exit code: 0 pass, 1 failure.
import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, "..", "..");
const web = join(root, "web");
const P = await import(pathToFileURL(join(web, "privacy-text.js")).href);

/* Comments out, strings kept (as web/check.mjs does). */
function stripComments(src) {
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

const sources = readdirSync(web).filter((f) => f.endsWith(".js") && f !== "privacy-text.js").map((f) => ({ f, src: stripComments(readFileSync(join(web, f), "utf8")) }));
const used = new Set(), removedOnly = new Set();
for (const { src } of sources) {
  // The bare "paper-soccer." is the stored()/store() helpers' prefix, counted below by key.
  for (const m of src.matchAll(/["'`](paper-soccer\.[A-Za-z0-9._-]+)["'`]/g)) used.add(m[1]);
  for (const m of src.matchAll(/\bstored?\(\s*["']([A-Za-z0-9._-]+)["']/g)) used.add("paper-soccer." + m[1]);
  for (const m of src.matchAll(/localStorage\.removeItem\(\s*["'](paper-soccer\.[A-Za-z0-9._-]*)["']\s*\)/g)) removedOnly.add(m[1]);
}
// A key whose every literal is a removeItem of it is an old key being cleaned up, not stored.
for (const k of removedOnly) {
  const n = sources.reduce((a, { src }) => a + [...src.matchAll(new RegExp("[\"'`]" + k.replace(/[.]/g, "\\.") + "[\"'`]", "g"))].length, 0);
  const r = sources.reduce((a, { src }) => a + [...src.matchAll(new RegExp("removeItem\\(\\s*[\"']" + k.replace(/[.]/g, "\\.") + "[\"']", "g"))].length, 0);
  if (n === r) used.delete(k);
}

let failed = 0;
function test(name, fn) {
  try { fn(); console.log("  ok   " + name); } catch (e) { failed++; console.log("  FAIL " + name + "\n       " + e.message.split("\n").join("\n       ")); }
}

test("the localStorage keys on the page are exactly those the client uses", () => {
  const listed = P.STORAGE_KEYS.map((k) => k.key).sort();
  assert.deepEqual(listed, [...used].sort(), "web/privacy-text.js STORAGE_KEYS vs the keys in web/*.js");
});
test("the cookie on the page is the server's and the mock's, and the client never writes a cookie", () => {
  const server = readFileSync(join(root, "src", "PaperSoccer", "Server.hs"), "utf8");
  const m = /cookieName = "([^"]+)"/.exec(server);
  assert.ok(m, "cookieName in Server.hs");
  assert.equal(P.COOKIE, m[1]);
  assert.match(readFileSync(join(here, "mock-accounts.mjs"), "utf8"), new RegExp("const COOKIE = \"" + P.COOKIE + "\""));
  for (const { f, src } of sources) assert.ok(!/document\.cookie\s*=/.test(src), f + " writes document.cookie");
});
test("both languages describe every key, the cookie and the same parts", () => {
  for (const lang of ["pl", "en"]) {
    for (const k of P.STORAGE_KEYS) assert.equal(typeof P.PRIVACY[lang].keys[k.what], "string", lang + ": " + k.what);
    assert.equal(typeof P.PRIVACY[lang].cookie, "string");
  }
  assert.deepEqual(Object.keys(P.PRIVACY.pl).sort(), Object.keys(P.PRIVACY.en).sort());
  assert.deepEqual(Object.keys(P.PRIVACY.pl.keys).sort(), Object.keys(P.PRIVACY.en.keys).sort());
});
test("storing one's games is never called a consent (D54)", () => {
  const all = JSON.stringify(P.PRIVACY) + readFileSync(join(web, "strings.js"), "utf8");
  assert.ok(!/zgod[aęy]|consent/i.test(all), "a text calls something a consent");
});
test("\"what there is not\" says we do not ask who the player is, and no legal-advice line is left (#416)", () => {
  assert.ok(P.PRIVACY.pl.not.some((x) => x.startsWith("Nie prosimy o dane, które mówią, kim jesteś")));
  assert.ok(P.PRIVACY.en.not.some((x) => x.startsWith("We do not ask for anything that says who you are")));
  const page = JSON.stringify(P.PRIVACY) + readFileSync(join(web, "privacy.js"), "utf8");
  assert.ok(!/porad[ąa] prawn|legal advice|\.draft\b/i.test(page), "the legal-advice sentence is still there");
});

if (failed) { console.log(failed + " privacy test(s) failed"); process.exit(1); }
console.log("privacy: all tests passed");
