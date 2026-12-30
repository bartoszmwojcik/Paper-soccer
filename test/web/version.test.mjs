#!/usr/bin/env node
// version.test.mjs — the installed version (#411), no browser.
//   node test/web/version.test.mjs
// Run by `node web/check.mjs` (the "version" check). Two parts:
// - web/version.js › versionLine: what the line shows for each Config.build (a release, a commit,
//   unknown, and malformed values that must never make a link);
// - deploy/build-info.sh, as deploy/prodesk1.sh runs it: in a scratch git repository, a commit that
//   is exactly a tag vX.Y.Z gives {"version": "X.Y.Z"}, a later commit gives version null, and a
//   tag that is not vX.Y.Z does not count. Skipped without git or bash.
// Exit code: 0 pass, 1 failure.
import assert from "node:assert/strict";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { spawnSync } from "node:child_process";
import { fileURLToPath, pathToFileURL } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, "..", "..");
const V = await import(pathToFileURL(join(root, "web", "version.js")).href);
const S = { release: (v) => "Wersja " + v, commit: (c) => "Wersja, commit " + c, dev: "Wersja dev" };

let failed = 0;
function test(name, fn) {
  try { fn(); console.log("  ok   " + name); } catch (e) { failed++; console.log("  FAIL " + name + "\n       " + e.message.split("\n").join("\n       ")); }
}

test("a release shows vX.Y.Z and links to its release", () => {
  assert.deepEqual(V.versionLine({ build: { version: "0.4.0", commit: "c31b491" } }, S),
    { text: "v0.4.0", href: V.REPO + "/releases/tag/v0.4.0", aria: "Wersja 0.4.0" });
});
test("another commit shows its short number and links to the commit", () => {
  const full = "aac96e6f00112233445566778899aabbccddeeff";
  assert.deepEqual(V.versionLine({ build: { version: null, commit: full } }, S), { text: "aac96e6", href: V.REPO + "/commit/" + full, aria: "Wersja, commit aac96e6" });
  assert.deepEqual(V.versionLine({ build: { commit: "aac96e6" } }, S), { text: "aac96e6", href: V.REPO + "/commit/aac96e6", aria: "Wersja, commit aac96e6" });
});
test("unknown (build null) shows dev without a link", () => {
  assert.deepEqual(V.versionLine({ build: null }, S), { text: "dev", href: null, aria: "Wersja dev" });
});
test("no Config, an older server without build, or a malformed build hides the line (no link from bad values)", () => {
  for (const cfg of [null, false, undefined, {}, { build: 1 }, { build: "v0.4.0" }, { build: {} }, { build: { version: "0.4.0" } },
    { build: { version: "0.4.0", commit: "ABC" } }, { build: { version: "0.4.0", commit: "AAC96E6" } }, { build: { version: null, commit: "aac96e" } },
    { build: { version: null, commit: "a".repeat(41) } }, { build: { version: null, commit: "javascript:x" } },
    { build: { version: "v0.4.0", commit: "aac96e6" } }, { build: { version: "0.4", commit: "aac96e6" } },
    { build: { version: "0.4.0\"><b>", commit: "aac96e6" } }, { build: { version: 4, commit: "aac96e6" } }]) {
    assert.equal(V.versionLine(cfg, S), null, JSON.stringify(cfg));
  }
});

const git = spawnSync("git", ["--version"], { encoding: "utf8" });
const bash = spawnSync("bash", ["--version"], { encoding: "utf8" });
if (git.status !== 0 || bash.status !== 0) console.log("  skip deploy/build-info.sh: no git or bash");
else {
  const dir = mkdtempSync(join(tmpdir(), "ps-build-info-"));
  const run = (cmd, args) => {
    const r = spawnSync(cmd, args, { cwd: dir, encoding: "utf8", env: Object.assign({}, process.env, { GIT_AUTHOR_NAME: "t", GIT_AUTHOR_EMAIL: "t@example.org", GIT_COMMITTER_NAME: "t", GIT_COMMITTER_EMAIL: "t@example.org", GIT_CONFIG_GLOBAL: "/dev/null" }) });
    if (r.status !== 0) throw new Error(cmd + " " + args.join(" ") + ": " + r.stderr);
    return r.stdout.trim();
  };
  const info = (ref) => JSON.parse(run("bash", [join(root, "deploy", "build-info.sh"), "--repo", dir, ref]));
  try {
    run("git", ["init", "-q"]);
    writeFileSync(join(dir, "a"), "1");
    run("git", ["add", "a"]); run("git", ["commit", "-qm", "one"]);
    run("git", ["tag", "v0.4.0"]);
    const tagged = run("git", ["rev-parse", "HEAD"]);
    writeFileSync(join(dir, "a"), "2");
    run("git", ["commit", "-qam", "two"]);
    run("git", ["tag", "-a", "-m", "not a release", "nightly"]);
    const later = run("git", ["rev-parse", "HEAD"]);
    test("deploy/build-info.sh: a tagged commit gives the release's version", () => {
      assert.deepEqual(info("v0.4.0"), { version: "0.4.0", commit: tagged });
      assert.deepEqual(info(tagged.slice(0, 7)), { version: "0.4.0", commit: tagged });
    });
    test("deploy/build-info.sh: a later commit (the package version unchanged) gives only the commit, never v0.4.0", () => {
      assert.deepEqual(info("HEAD"), { version: null, commit: later });
    });
    test("deploy/build-info.sh: an annotated release tag counts, a tag that is not vX.Y.Z does not", () => {
      run("git", ["tag", "-a", "-m", "release", "v0.5.0"]);
      assert.deepEqual(info("HEAD"), { version: "0.5.0", commit: later });
    });
    test("deploy/build-info.sh: an unknown ref fails", () => {
      const r = spawnSync("bash", [join(root, "deploy", "build-info.sh"), "--repo", dir, "nope"], { encoding: "utf8" });
      assert.notEqual(r.status, 0);
    });
  } finally { rmSync(dir, { recursive: true, force: true }); }
}

if (failed) { console.log(failed + " version test(s) failed"); process.exit(1); }
console.log("version: all tests passed");
