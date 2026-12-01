#!/usr/bin/env node
// ui.test.mjs — a dependency-free browser test of the start screen, creator mode
// and the bot-vs-bot match screen (issue #90). Node 18+ and a Chrome or Chromium
// binary; no npm package, no build step, nothing fetched from the network.
//
//   node test/web/ui.test.mjs [--shots <dir>] [--require] [--headed]
//
// It starts test/web/mock-server.mjs twice on free ports — once without flags
// and once with `--creator --seed 1` — and drives headless Chrome through the
// DevTools protocol over a pipe (--remote-debugging-pipe). Clicks are real mouse
// events at the element's centre, so a hidden or covered button fails the test;
// only the Odtwarzaj → Pauza pair is clicked in-page, in one task, to read the
// state right after each click.
//
// Chrome is found through $CHROME_BIN, then google-chrome / chromium on PATH,
// then the Chrome for Testing cached by agent-browser (~/.agent-browser/browsers).
// With no browser it prints "skipped" and exits 0, unless --require (or
// UI_TEST_REQUIRE=1, or CI=true as on GitHub Actions) makes a missing browser a
// failure. A CHROME_BIN that names no file is always a failure.
// --shots <dir> saves a PNG per scenario. Exit code: 0 pass or skip, 1 failure.
import { spawn } from "node:child_process";
import { existsSync, mkdtempSync, readdirSync, rmSync, writeFileSync, mkdirSync, statSync } from "node:fs";
import { delimiter, dirname, join, resolve } from "node:path";
import { homedir, tmpdir } from "node:os";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const argv = process.argv.slice(2);
const flag = (n) => argv.includes("--" + n);
const opt = (n) => { const i = argv.indexOf("--" + n); return i >= 0 ? argv[i + 1] : null; };
const REQUIRE = flag("require") || process.env.UI_TEST_REQUIRE === "1" || process.env.CI === "true";
const SHOTS = opt("shots") ? resolve(opt("shots")) : null;
const WAIT_MS = 15000;

/* ---------- Finding a browser ---------- */
function findChrome() {
  if (process.env.CHROME_BIN) {
    if (existsSync(process.env.CHROME_BIN)) return process.env.CHROME_BIN;
    console.error("FAIL ui.test: CHROME_BIN names no file: " + process.env.CHROME_BIN);
    process.exit(1);
  }
  const names = ["google-chrome", "google-chrome-stable", "chromium", "chromium-browser", "chrome"];
  for (const d of (process.env.PATH || "").split(delimiter)) for (const n of names) {
    const p = join(d, n);
    try { if (statSync(p).isFile()) return p; } catch { /* not here */ }
  }
  const cache = join(homedir(), ".agent-browser", "browsers");
  if (existsSync(cache)) {
    const dirs = readdirSync(cache).filter((n) => n.startsWith("chrome-")).sort().reverse();
    for (const n of dirs) for (const exe of ["chrome", "chrome-linux64/chrome", "Google Chrome for Testing.app/Contents/MacOS/Google Chrome for Testing"]) {
      const p = join(cache, n, exe);
      if (existsSync(p)) return p;
    }
  }
  return null;
}

/* ---------- Processes we own (stopped in teardown) ---------- */
const owned = [];
const tempDirs = [];
function stopAll() {
  for (const p of owned) if (p.exitCode === null && p.signalCode === null) { try { p.kill("SIGKILL"); } catch { /* gone */ } }
  for (const d of tempDirs) { try { rmSync(d, { recursive: true, force: true }); } catch { /* best effort */ } }
}
process.on("exit", stopAll);
for (const s of ["SIGINT", "SIGTERM"]) process.on(s, () => { stopAll(); process.exit(130); });

/* Starts the mock on a free port and resolves its base URL. */
function startMock(args) {
  return new Promise((ok, bad) => {
    const p = spawn(process.execPath, [join(here, "mock-server.mjs"), "--port", "0", ...args], { stdio: ["ignore", "pipe", "pipe"] });
    owned.push(p);
    let out = "";
    const timer = setTimeout(() => bad(new Error("mock-server did not start: " + out)), WAIT_MS);
    p.stdout.on("data", (d) => {
      out += d;
      const m = /on (http:\/\/[^\s]+\/)/.exec(out);
      if (m) { clearTimeout(timer); ok({ url: m[1], proc: p }); }
    });
    p.stderr.on("data", (d) => { out += d; });
    p.on("exit", (c) => { clearTimeout(timer); bad(new Error("mock-server exited (" + c + "): " + out)); });
  });
}

/* ---------- A minimal DevTools-protocol client over the pipe ---------- */
function launchChrome(bin) {
  // A short temp root: Chrome's singleton socket path must fit in 108 bytes.
  const base = tmpdir().length > 40 && existsSync("/tmp") ? "/tmp" : tmpdir();
  const profile = mkdtempSync(join(base, "ps-ui-"));
  tempDirs.push(profile);
  const args = [
    "--remote-debugging-pipe", "--user-data-dir=" + profile, "--no-first-run", "--no-default-browser-check",
    "--disable-extensions", "--disable-background-networking", "--disable-sync", "--disable-gpu",
    "--disable-dev-shm-usage", "--mute-audio", "--window-size=1280,900",
    // Local pages from our own mock only; the sandbox needs user namespaces that CI hosts often block.
    "--no-sandbox",
    ...(flag("headed") ? [] : ["--headless=new"]),
    "about:blank"
  ];
  const proc = spawn(bin, args, { stdio: ["ignore", "ignore", "pipe", "pipe", "pipe"], env: { ...process.env, TMPDIR: base } });
  owned.push(proc);
  let stderr = "";
  proc.stderr.on("data", (d) => { stderr = (stderr + d).slice(-4000); });
  const toChrome = proc.stdio[3], fromChrome = proc.stdio[4];
  let nextId = 1, buf = "";
  const pending = new Map(), listeners = [];
  fromChrome.setEncoding("utf8"); // keeps a multi-byte character split across chunks whole
  fromChrome.on("data", (d) => {
    buf += d;
    let i;
    while ((i = buf.indexOf("\0")) >= 0) {
      const msg = JSON.parse(buf.slice(0, i));
      buf = buf.slice(i + 1);
      if (msg.id && pending.has(msg.id)) {
        const { ok, bad, method } = pending.get(msg.id);
        pending.delete(msg.id);
        if (msg.error) bad(new Error(method + ": " + msg.error.message)); else ok(msg.result);
      } else if (msg.method) for (const l of listeners) l(msg);
    }
  });
  const dead = new Promise((_, bad) => proc.on("exit", (c, s) => bad(new Error("Chrome exited (" + (c ?? s) + "): " + stderr.trim().split("\n").slice(-3).join(" | ")))));
  dead.catch(() => {});
  const send = (method, params = {}, sessionId) => {
    const id = nextId++;
    const msg = { id, method, params };
    if (sessionId) msg.sessionId = sessionId;
    const p = new Promise((ok, bad) => pending.set(id, { ok, bad, method }));
    toChrome.write(JSON.stringify(msg) + "\0");
    let timer;
    const late = new Promise((_, bad) => { timer = setTimeout(() => bad(new Error(method + ": no answer from Chrome in " + (2 * WAIT_MS) + " ms")), 2 * WAIT_MS); });
    return Promise.race([p, dead, late]).finally(() => clearTimeout(timer));
  };
  return { send, on: (f) => listeners.push(f), proc };
}

/* One page (tab) with the helpers a test needs. */
async function openPage(chrome) {
  const { targetId } = await chrome.send("Target.createTarget", { url: "about:blank" });
  const { sessionId } = await chrome.send("Target.attachToTarget", { targetId, flatten: true });
  const send = (m, p) => chrome.send(m, p, sessionId);
  const errors = [];
  chrome.on((msg) => {
    if (msg.sessionId !== sessionId) return;
    if (msg.method === "Runtime.exceptionThrown") errors.push(msg.params.exceptionDetails.exception?.description || msg.params.exceptionDetails.text);
  });
  await send("Page.enable");
  await send("Runtime.enable");
  await send("Emulation.setDeviceMetricsOverride", { width: 1280, height: 900, deviceScaleFactor: 1, mobile: false });

  async function evaluate(fn, ...args) {
    const expression = "(" + fn.toString() + ")(..." + JSON.stringify(args) + ")";
    const r = await send("Runtime.evaluate", { expression, awaitPromise: true, returnByValue: true });
    if (r.exceptionDetails) throw new Error("in page: " + (r.exceptionDetails.exception?.description || r.exceptionDetails.text));
    return r.result.value;
  }
  async function waitFor(what, fn, ...args) {
    const end = Date.now() + WAIT_MS;
    let last;
    while (Date.now() < end) {
      last = await evaluate(fn, ...args);
      if (last) return last;
      await new Promise((r) => setTimeout(r, 50));
    }
    throw new Error("timed out waiting for " + what + (last !== undefined ? " (last: " + JSON.stringify(last) + ")" : ""));
  }
  async function goto(url) {
    await send("Page.navigate", { url });
    await waitFor("the page to load", () => document.readyState === "complete");
  }
  /* A real mouse click at the centre of the element; it must be visible, enabled and on top. */
  async function click(selector) {
    const box = await waitFor("a clickable " + selector, (sel) => {
      const el = document.querySelector(sel);
      if (!el || el.disabled) return null;
      el.scrollIntoView({ block: "center", inline: "center" });
      const r = el.getBoundingClientRect();
      if (!r.width || !r.height) return null;
      const x = r.left + r.width / 2, y = r.top + r.height / 2;
      const top = document.elementFromPoint(x, y);
      return top && (top === el || el.contains(top) || top.contains(el) || (el.control && el.control === top)) ? { x, y } : null;
    }, selector);
    for (const type of ["mouseMoved", "mousePressed", "mouseReleased"])
      await send("Input.dispatchMouseEvent", { type, x: box.x, y: box.y, button: "left", clickCount: type === "mouseMoved" ? 0 : 1 });
  }
  async function shot(name) {
    if (!SHOTS) return;
    mkdirSync(SHOTS, { recursive: true });
    const { data } = await send("Page.captureScreenshot", { format: "png", captureBeyondViewport: true });
    writeFileSync(join(SHOTS, name + ".png"), Buffer.from(data, "base64"));
  }
  /* A real key press (Input.dispatchKeyEvent), optionally with Shift. */
  const KEYS = { ArrowLeft: 37, ArrowRight: 39, Home: 36, End: 35 };
  async function key(name, shift) {
    const k = { key: name, code: name, windowsVirtualKeyCode: KEYS[name], nativeVirtualKeyCode: KEYS[name], modifiers: shift ? 8 : 0 };
    await send("Input.dispatchKeyEvent", { type: "rawKeyDown", ...k });
    await send("Input.dispatchKeyEvent", { type: "keyUp", ...k });
  }
  return { evaluate, waitFor, goto, click, key, shot, errors, close: () => chrome.send("Target.closeTarget", { targetId }) };
}

/* ---------- Assertions ---------- */
let passed = 0;
const failures = [];
function expect(cond, msg, got) {
  if (cond) { passed++; console.log("  ok   " + msg); }
  else { failures.push(msg); console.log("  FAIL " + msg + (got !== undefined ? " — got " + JSON.stringify(got) : "")); }
}

/* ---------- In-page probes (run in the browser) ---------- */
const startState = () => {
  const visible = (el) => !!el && !el.hidden && !!el.offsetParent;
  return {
    levels: [...document.querySelectorAll("#levels input[type=radio][name=level]")].map((i) => i.value),
    catalogue: [...document.querySelectorAll("#catalogue input[type=radio]")].map((i) => i.value),
    creatorGame: visible(document.getElementById("creator-game")),
    creatorMatch: visible(document.getElementById("creator-match")),
    text: document.body.innerText
  };
};
const matchState = () => {
  const b = (id) => document.getElementById(id);
  return {
    busy: document.body.dataset.busy,
    moves: document.querySelectorAll("#moves li:not(.empty)").length,
    step: b("btn-step").disabled, play: b("btn-play").disabled, playText: b("btn-play").textContent.trim(),
    pressed: b("btn-play").getAttribute("aria-pressed"), newMatch: b("btn-new-match").disabled,
    over: !b("match-result").hidden, subtitle: b("subtitle").textContent
  };
};

/* The replay bar and the board as shown (E28). */
const replayState = () => {
  const b = (id) => document.getElementById(id), bar = b("replay");
  const cur = document.querySelector("#moves li[aria-current]");
  const all = [...document.querySelectorAll("#moves li:not(.empty)")];
  return {
    bar: !!bar && !bar.hidden && !!bar.offsetParent,
    pos: b("replay-pos").textContent,
    pens: document.querySelectorAll("#board .pens path").length,
    goalMark: !!document.querySelector("#board .goal-mark"),
    first: b("rp-first").disabled, prev: b("rp-prev").disabled, play: b("rp-play").disabled,
    next: b("rp-next").disabled, last: b("rp-last").disabled, playing: b("rp-play").getAttribute("aria-pressed"),
    unit: document.querySelector("#replay [data-unit][aria-pressed=true]")?.dataset.unit,
    jumps: document.querySelectorAll("#moves .move-jump").length,
    current: cur ? all.indexOf(cur) : -1, later: document.querySelectorAll("#moves li.is-later").length, entries: all.length
  };
};
const apiCount = (url) => fetch(url + "__mock/log").then((r) => r.json()).then((l) => l.length);

/* ---------- Scenarios ---------- */
async function defaultMode(page, url) {
  console.log("default mode (mock-server.mjs, no flags)");
  await page.goto(url + "?lang=pl&still=1#start");
  await page.waitFor("the level radios", () => document.querySelectorAll("#levels input[name=level]").length > 0);
  const s = await page.evaluate(startState);
  expect(s.levels.length === 5, "the start screen has exactly five level radios", s.levels);
  expect(s.catalogue.length === 0, "no catalogue radios", s.catalogue);
  expect(!s.creatorGame && !/Gra z botem twórcy/.test(s.text), "no \"Gra z botem twórcy\" region");
  expect(!s.creatorMatch && !/Bot kontra bot/.test(s.text), "no \"Bot kontra bot\" region");
  await page.shot("01-default-start");
}

async function creatorGame(page, url, botId) {
  console.log("creator mode (mock-server.mjs --creator --seed 1): a game against " + botId);
  await page.goto(url + "?lang=pl&still=1#start");
  await page.waitFor("the catalogue", () => document.querySelectorAll("#catalogue input[type=radio]").length > 0);
  const s = await page.evaluate(startState);
  expect(s.levels.length === 5, "the five public levels are still listed", s.levels);
  expect(s.creatorGame && /Gra z botem twórcy/.test(s.text), "the \"Gra z botem twórcy\" region shows");
  expect(s.creatorMatch && /Bot kontra bot/.test(s.text), "the \"Bot kontra bot\" region shows");
  expect(s.catalogue.includes(botId), "the catalogue lists " + botId, s.catalogue);
  // E27 (U1, Q5): the four groups, in order, under their localized names
  const heads = await page.evaluate(() => [...document.querySelectorAll("#catalogue h3.cat-group")].map((h) => h.textContent));
  expect(JSON.stringify(heads) === JSON.stringify(["publiczne poziomy", "klasyczne", "eksperymentalne", "odrzucone"]),
    "the catalogue sections are public, classic, experiment, rejected", heads);
  const optgroups = await page.evaluate(() => ["#match-first", "#match-second"].map((sel) => [...document.querySelectorAll(sel + " optgroup")].map((g) => g.label)));
  expect(optgroups.every((o) => JSON.stringify(o) === JSON.stringify(heads)), "both match pickers group the bots the same way", optgroups);
  await page.shot("02-creator-start");
  await page.click("#catalogue input[value=\"" + botId + "\"]");
  const checked = await page.evaluate((id) => document.querySelector("input[name=level]:checked")?.value === id, botId);
  expect(checked, "picking " + botId + " checks it (one level radio group)");
  await page.click("#btn-start");
  const sub = await page.waitFor("the game screen", () => !document.getElementById("game").hidden && document.getElementById("subtitle").textContent);
  expect(sub.includes(botId), "the game header names " + botId, sub);
  const legend = await page.evaluate(() => document.getElementById("legend").textContent);
  expect(legend.includes(botId), "the legend names " + botId, legend);
  await page.shot("03-creator-game");
}

async function creatorMatch(page, url, first, second) {
  console.log("creator mode: a match " + first + " vs " + second + " on 8 × 8");
  await page.goto(url + "?lang=pl&still=1#start");
  await page.waitFor("the match form", () => document.querySelectorAll("#match-first option").length > 0);
  await page.evaluate((a, b) => {
    for (const [id, v] of [["match-first", a], ["match-second", b], ["match-size", "8x8"]]) {
      const sel = document.getElementById(id);
      sel.value = v;
      sel.dispatchEvent(new Event("change", { bubbles: true }));
    }
  }, first, second);
  await page.click("#btn-match");
  let m = await page.waitFor("the match screen", () => !document.getElementById("match").hidden && document.body.dataset.busy === "false").then(() => page.evaluate(matchState));
  expect(m.moves === 0 && !m.step && !m.play && !m.newMatch, "a new match has no moves and Krok, Odtwarzaj and Nowy mecz are enabled", m);
  expect(m.subtitle.includes(first) && m.subtitle.includes(second), "the header names both bots", m.subtitle);

  // One Krok adds exactly one move.
  await page.click("#btn-step");
  m = await page.waitFor("the step to finish", () => document.body.dataset.busy === "false" && document.querySelectorAll("#moves li:not(.empty)").length > 0).then(() => page.evaluate(matchState));
  expect(m.moves === 1, "one Krok adds one move", m.moves);
  await page.shot("04-match-one-step");

  // Odtwarzaj, then Pauza. Clicked in one task so the states read are the ones
  // right after each click: while a move is out, Krok and Nowy mecz are disabled.
  const pp = await page.evaluate((probe) => {
    const read = new Function("return (" + probe + ")()");
    document.getElementById("btn-play").click();
    const playing = read();
    document.getElementById("btn-play").click();
    return { playing, paused: read() };
  }, matchState.toString());
  expect(pp.playing.step && pp.playing.newMatch, "Odtwarzaj disables Krok and Nowy mecz", pp.playing);
  expect(pp.playing.playText === "Pauza" && pp.playing.pressed === "true", "Odtwarzaj turns into a pressed Pauza", pp.playing);
  expect(pp.paused.playText === "Odtwarzaj" && pp.paused.pressed === "false", "Pauza turns back into Odtwarzaj", pp.paused);
  m = await page.waitFor("the move in progress to finish", () => document.body.dataset.busy === "false").then(() => page.evaluate(matchState));
  expect(!m.over && !m.step && !m.newMatch, "after Pauza (the move in progress drawn) Krok and Nowy mecz are enabled again", m);
  expect(m.moves === 2, "the pause took effect after the move in progress", m.moves);

  // Between moves while playing (no request out), Krok stays disabled. This
  // needs real pauses, so the same match is reopened without still=1, at "wolno".
  const id = await page.evaluate(() => location.hash.replace(/^#match\//, ""));
  await page.goto(url + "?lang=pl#match/" + id);
  await page.waitFor("the reopened match", () => !document.getElementById("match").hidden && document.querySelectorAll("#moves li:not(.empty)").length === 2);
  await page.click("#match [data-speed=slow]");
  await page.click("#btn-play");
  m = await page.waitFor("a pause between moves while playing", () => {
    const b = document.getElementById("btn-play");
    return document.body.dataset.busy === "false" && b.getAttribute("aria-pressed") === "true" && document.querySelectorAll("#moves li:not(.empty)").length > 2;
  }).then(() => page.evaluate(matchState));
  expect(m.step && m.pressed === "true", "between moves while playing, Krok stays disabled", m);
  await page.click("#btn-play");
  m = await page.waitFor("the pause", () => document.body.dataset.busy === "false" && document.getElementById("btn-play").getAttribute("aria-pressed") === "false").then(() => page.evaluate(matchState));
  expect(!m.step || m.over, "after Pauza, Krok is enabled again", m);

  // Play to the end (still=1 again, so it is quick).
  await page.goto(url + "?lang=pl&still=1#match/" + id);
  await page.waitFor("the reopened match", () => !document.getElementById("match").hidden && document.body.dataset.busy === "false");
  if (!(await page.evaluate(() => !document.getElementById("match-result").hidden))) await page.click("#btn-play");
  m = await page.waitFor("the result card", () => !document.getElementById("match-result").hidden && document.body.dataset.busy === "false").then(() => page.evaluate(matchState));
  expect(m.over && m.step && m.play, "at the end Krok and Odtwarzaj are disabled", m);
  const seed = await page.evaluate(() => {
    const dts = [...document.querySelectorAll("#match-result-facts dt")];
    const dt = dts.find((d) => d.textContent.trim() === "Ziarno");
    return dt ? dt.nextElementSibling.textContent.trim() : null;
  });
  expect(/^\d+$/.test(seed || "") && Number.isSafeInteger(Number(seed)), "the result card shows Ziarno as a non-negative integer", seed);
  await page.shot("05-match-finished");
  await matchReplay(page);

  await page.click("#btn-new-match");
  m = await page.waitFor("a fresh match", () => document.body.dataset.busy === "false" && document.getElementById("match-result").hidden).then(() => page.evaluate(matchState));
  expect(m.moves === 0 && !m.step && !m.play, "Nowy mecz clears the move list and enables Krok and Odtwarzaj", m);
  const fresh = await page.evaluate(replayState);
  expect(!fresh.bar && fresh.jumps === 0, "a new match has no replay bar", fresh);
}

/* E28: replay on the result screen of a finished game (default mode). */
async function resultReplay(page, url) {
  console.log("move replay on the result screen (E28-S01…S04)");
  await page.goto(url + "?lang=pl&still=1#start");
  const sc = await page.evaluate((u) => fetch(u + "__mock/scenario", { method: "POST", headers: { "content-type": "application/json" },
    body: JSON.stringify({ size: "8x8", first: "human", outcome: "goal" }) }).then((r) => r.json()), url);
  await page.goto(url + "?lang=pl&still=1#game/" + sc.id);
  let r = await page.waitFor("the game screen", () => !document.getElementById("game").hidden && document.body.dataset.busy === "false").then(() => page.evaluate(replayState));
  expect(!r.bar && r.jumps === 0 && r.later === 0, "during a game there is no replay bar and the move list cannot be clicked (N04)", r);
  await page.key("ArrowLeft"); await page.key("Home");
  const midGame = await page.evaluate(() => ({ pens: document.querySelectorAll("#board .pens path").length, game: !document.getElementById("game").hidden }));
  expect(midGame.game && midGame.pens === r.pens, "replay keys do nothing during a game", midGame);
  for (const p of sc.hint) await page.click("#board .target[data-x=\"" + p.x + "\"][data-y=\"" + p.y + "\"]");
  r = await page.waitFor("the result screen with the replay bar", () => !document.getElementById("result").hidden && !document.getElementById("replay").hidden).then(() => page.evaluate(replayState));
  const total = r.pens, moves = r.entries;
  const m = /^ruch (\d+) \/ (\d+) · podanie (\d+) \/ (\d+)$/.exec(r.pos);
  expect(r.bar && m && m[1] === m[2] && Number(m[2]) === moves && m[3] === m[4], "the result screen opens at the final position: ruch M / M · podanie k / k", r.pos);
  expect(r.goalMark && r.next && r.last && !r.prev && !r.first, "at the final position the goal mark shows and ▶ ⏭ are disabled", r);
  expect(r.jumps === moves && r.current === moves - 1 && r.later === 0, "every move-list entry is a button and the last one is current", r);
  await page.shot("06-replay-final");
  const before = await page.evaluate(apiCount, url);

  // By pass: ◀ removes exactly one pass, ▶ brings it back.
  await page.click("#replay [data-unit=pass]");
  await page.click("#rp-prev");
  r = await page.evaluate(replayState);
  expect(r.unit === "pass" && r.pens === total - 1 && !r.goalMark, "by pass, ◀ takes exactly one pass off and hides the goal mark", r);
  const note = await page.evaluate(() => ({ note: document.getElementById("result-replay").textContent, h: document.getElementById("result-h").hidden }));
  expect(note.h && /Przeglądasz pozycję/.test(note.note), "away from the end the result card says which position shows", note);
  await page.click("#rp-next");
  r = await page.evaluate(replayState);
  expect(r.pens === total && r.goalMark, "▶ draws the pass again and the mark returns", r);

  // By move: ◀ goes to the end of the previous move.
  await page.click("#replay [data-unit=move]");
  await page.click("#rp-prev");
  r = await page.evaluate(replayState);
  expect(r.current === moves - 2 && new RegExp("^ruch " + (moves - 1) + " / " + moves).test(r.pos) && r.later === 1, "by move, ◀ shows the end of the previous move", r);
  const afterPrev = await page.evaluate(() => /po ruchu (\d+)/.exec(document.getElementById("result-replay").textContent)?.[1]);
  expect(Number(afterPrev) === moves - 1, "the card reads \"przeglądasz pozycję po ruchu N\"", afterPrev);

  // ⏮ and ⏭.
  await page.click("#rp-first");
  r = await page.evaluate(replayState);
  const ball = await page.evaluate(() => document.getElementById("board").getAttribute("aria-label"));
  expect(r.pens === 0 && r.pos === "ruch 0 / " + moves && r.first && r.prev && r.later === moves, "⏮ shows the empty board, ruch 0 / M, every entry faded", r);
  expect(/kolumnie 5, rzędzie 5/.test(ball), "the empty board has the ball at the centre (R01)", ball);
  await page.shot("07-replay-start");
  await page.click("#rp-last");
  r = await page.evaluate(replayState);
  expect(r.pens === total && r.goalMark, "⏭ shows the final position", r);

  // The move list: jump to move 2.
  await page.click("#moves li:nth-child(2) .move-jump");
  r = await page.evaluate(replayState);
  expect(r.current === 1 && r.later === moves - 2 && r.pos.startsWith("ruch 2 / " + moves), "clicking move 2 shows the position after it; later entries fade", r);
  await page.shot("08-replay-move-list");
  await page.click("#moves li:nth-child(" + moves + ") .move-jump");
  r = await page.evaluate(replayState);
  expect(r.pens === total && r.later === 0, "a faded later entry jumps forward again", r);

  // Keys: Home, → (by move), Shift+→ (by pass), ←, End.
  await page.key("Home");
  r = await page.evaluate(replayState);
  expect(r.pens === 0, "Home shows the empty board", r);
  await page.key("ArrowRight");
  r = await page.evaluate(replayState);
  expect(r.pos.startsWith("ruch 1 / ") && r.current === 0, "→ steps one move forward", r);
  const oneMove = r.pens;
  await page.key("ArrowRight", true);
  r = await page.evaluate(replayState);
  expect(r.pens === oneMove + 1, "Shift+→ steps one pass (the other unit)", r);
  await page.key("ArrowLeft", true);
  r = await page.evaluate(replayState);
  expect(r.pens === oneMove, "Shift+← steps one pass back", r);
  await page.key("End");
  r = await page.evaluate(replayState);
  expect(r.pens === total, "End shows the final position", r);

  // ⏯ from the end starts from the empty board and stops at the end (still=1: quick).
  await page.click("#replay [data-speed=fast]");
  await page.click("#rp-play");
  r = await page.waitFor("auto-play to finish", () => document.getElementById("rp-play").getAttribute("aria-pressed") === "false" && document.getElementById("rp-next").disabled).then(() => page.evaluate(replayState));
  expect(r.pens === total && r.goalMark && r.playing === "false", "⏯ plays forward to the final position and stops", r);
  const after = await page.evaluate(apiCount, url);
  expect(after === before, "replay made no API request", { before, after });

  // "Zagraj jeszcze raz" leaves replay.
  await page.click("#btn-again");
  r = await page.waitFor("a new game", () => !document.getElementById("game").hidden && document.body.dataset.busy === "false").then(() => page.evaluate(replayState));
  expect(!r.bar && r.jumps === 0, "a new game has no replay bar", r);
  expect(r.pens === 0 && r.entries === 0, "the new game's board and move list are empty (human first), not the old game's", r);

  // Focus stays on a move-list button after it is activated with the keyboard.
  await page.goto(url + "?lang=pl&still=1#result/" + sc.id);
  await page.waitFor("the replay bar", () => !document.getElementById("replay").hidden);
  const kept = await page.evaluate(() => {
    const b = document.querySelector("#moves li:nth-child(2) .move-jump");
    b.focus(); b.click();
    const f = document.activeElement;
    return !!f && f.classList.contains("move-jump") && f.dataset.move === "1";
  });
  expect(kept, "a move-list button keeps focus after it is activated");
}

/* E28-S01: a game resigned before any pass. */
async function resignedReplay(page, url) {
  console.log("move replay of a game resigned before any pass");
  await page.goto(url + "?lang=pl&still=1#start");
  await page.waitFor("the start form", () => !document.getElementById("btn-start").disabled);
  await page.click("input[name=first][value=human]");
  await page.click("#btn-start");
  await page.waitFor("the game screen", () => !document.getElementById("game").hidden && document.body.dataset.busy === "false");
  await page.click("#btn-resign");
  const r = await page.waitFor("the result screen", () => !document.getElementById("result").hidden && !document.getElementById("replay").hidden).then(() => page.evaluate(replayState));
  expect(r.pos === "ruch 0 / 0" && r.first && r.prev && r.play && r.next && r.last, "a game resigned before any pass reads ruch 0 / 0 with the step buttons disabled", r);
}

/* E28-S05: a finished bot match replays on the match screen (creator mode). */
async function matchReplay(page) {
  console.log("move replay of a finished match (E28-S05)");
  let r = await page.evaluate(replayState);
  const total = r.pens;
  const live = await page.evaluate(() => ({ step: !!document.getElementById("btn-step").offsetParent, speeds: !!document.querySelector("#match .speeds").offsetParent }));
  expect(r.bar && r.next && r.jumps === r.entries, "a finished match opens the replay bar at the end, with a clickable move list", r);
  expect(!live.step && !live.speeds, "in replay the live Krok / Odtwarzaj / Tempo controls give way to the replay bar", live);
  await page.click("#rp-prev");
  r = await page.evaluate(replayState);
  const card = await page.evaluate(() => ({ h: document.getElementById("match-result-h").hidden, note: document.getElementById("match-result-replay").textContent }));
  expect(r.pens < total && card.h && /Przeglądasz/.test(card.note), "◀ steps back and the card says which position shows", { r, card });
  await page.key("Home");
  r = await page.evaluate(replayState);
  expect(r.pens === 0, "Home shows the empty board on the match screen", r);
  await page.click("#moves li:nth-child(1) .move-jump");
  r = await page.evaluate(replayState);
  expect(r.current === 0 && r.pos.startsWith("ruch 1 / "), "the move list jumps on the match screen", r);
  await page.shot("09-match-replay");
  await page.key("End");
}

/* ---------- Main ---------- */
const bin = findChrome();
if (!bin) {
  const msg = "no Chrome or Chromium found (set CHROME_BIN)";
  if (REQUIRE) { console.error("FAIL ui.test: " + msg); process.exit(1); }
  console.log("skipped ui.test: " + msg);
  process.exit(0);
}

let page;
try {
  const [plain, creator] = await Promise.all([startMock([]), startMock(["--creator", "--seed", "1"])]);
  const chrome = launchChrome(bin);
  await chrome.send("Browser.getVersion");
  page = await openPage(chrome);
  await defaultMode(page, plain.url);
  await resultReplay(page, plain.url);
  await resignedReplay(page, plain.url);
  await creatorGame(page, creator.url, "ab-trap:4");
  await creatorMatch(page, creator.url, "ab-trap:4", "ab:3");
  expect(page.errors.length === 0, "no uncaught errors in the page", page.errors);
  await chrome.send("Browser.close").catch(() => {});
} catch (e) {
  failures.push(String(e && e.message || e));
  console.log("  FAIL " + (e && e.stack || e));
  if (page) await page.shot("error").catch(() => {});
} finally {
  stopAll();
}
console.log(failures.length ? `\nui.test: ${failures.length} failed, ${passed} passed` : `\nui.test: all ${passed} assertions passed`);
process.exit(failures.length ? 1 : 0);
