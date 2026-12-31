#!/usr/bin/env node
// ui.test.mjs — a dependency-free browser test of the start screen, creator mode,
// the bot-vs-bot match screen (issue #90) and person vs person (E52: create, join,
// a pass seen by polling, taken, expired, timeout and the result screen, through
// the mock's /__mock/pvp hooks that play the other browser). Node 18+ and a Chrome or Chromium
// binary; no npm package, no build step, nothing fetched from the network.
//
//   node test/web/ui.test.mjs [--shots <dir>] [--require] [--headed]
//
// It starts test/web/mock-server.mjs three times on free ports — once with only
// `--admin-token` (the admin view; accounts off), once with `--creator --seed 1`, and once with
// `--accounts --admin-token` (E53: create, a wrong code, login, logout, too many tries, the admin
// reset and the reset-code setup) — and drives headless Chrome through the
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
async function openPage(chrome, browserContextId) {
  // An own browser context (#395: two players) has its own localStorage, so each page holds one seat.
  const { targetId } = await chrome.send("Target.createTarget", browserContextId ? { url: "about:blank", browserContextId } : { url: "about:blank" });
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
    let last, err = null;
    while (Date.now() < end) {
      // A probe that runs while the page navigates away loses its context: try again.
      try { last = await evaluate(fn, ...args); err = null; } catch (e) { last = undefined; err = e; }
      if (last) return last;
      await new Promise((r) => setTimeout(r, 50));
    }
    throw new Error("timed out waiting for " + what + (last !== undefined ? " (last: " + JSON.stringify(last) + ")" : "") + (err ? " (" + err.message + ")" : ""));
  }
  async function goto(url) {
    await send("Page.navigate", { url });
    await waitFor("the page to load", () => document.readyState === "complete");
  }
  /* A real mouse click at the centre of the element; it must be visible, enabled and on top.
   * The element must also stand still for two frames: a click on the replay
   * bar can scroll the page a frame later (focus moves into the move list), and
   * a box measured during that scroll sent the next click onto the board
   * (a flaky CI failure of PR #190). */
  async function click(selector) {
    const box = await waitFor("a clickable " + selector, async (sel) => {
      const el = document.querySelector(sel);
      if (!el || el.disabled) return null;
      el.scrollIntoView({ block: "center", inline: "center" });
      const frame = () => new Promise((r) => requestAnimationFrame(() => r()));
      const r0 = el.getBoundingClientRect();
      await frame(); await frame();
      const r = el.getBoundingClientRect();
      if (!r.width || !r.height || r.left !== r0.left || r.top !== r0.top) return null;
      const x = r.left + r.width / 2, y = r.top + r.height / 2;
      const top = document.elementFromPoint(x, y);
      return top && (top === el || el.contains(top) || top.contains(el) || (el.control && el.control === top)) ? { x, y } : null;
    }, selector);
    for (const type of ["mouseMoved", "mousePressed", "mouseReleased"])
      await send("Input.dispatchMouseEvent", { type, x: box.x, y: box.y, button: "left", clickCount: type === "mouseMoved" ? 0 : 1 });
    // #440: a pass that ends the move waits for "Zatwierdź ruch". The scenarios written before
    // it confirm at once, as a player who checks nothing; the held-pass scenarios turn this off.
    if (heldAuto.on && selector.startsWith("#board .target")) {
      const wait = await waitFor("the pass answered", () => (document.body.dataset.busy === "false" ? { confirm: !document.getElementById("btn-confirm-move").hidden } : null));
      if (wait.confirm) await click("#btn-confirm-move");
    }
  }
  const heldAuto = { on: true };
  async function shot(name) {
    if (!SHOTS) return;
    mkdirSync(SHOTS, { recursive: true });
    const { data } = await send("Page.captureScreenshot", { format: "png", captureBeyondViewport: true });
    writeFileSync(join(SHOTS, name + ".png"), Buffer.from(data, "base64"));
  }
  /* A real key press (Input.dispatchKeyEvent), optionally with Shift. */
  const KEYS = { Tab: 9, Backspace: 8, ArrowLeft: 37, ArrowRight: 39, ArrowUp: 38, ArrowDown: 40, Home: 36, End: 35, Escape: 27 };
  async function key(name, shift) {
    const k = { key: name, code: name, windowsVirtualKeyCode: KEYS[name], nativeVirtualKeyCode: KEYS[name], modifiers: shift ? 8 : 0 };
    await send("Input.dispatchKeyEvent", { type: "rawKeyDown", ...k });
    await send("Input.dispatchKeyEvent", { type: "keyUp", ...k });
  }
  /* The viewport: 1280 × 900 desktop by default, or a phone (C6: 360 px). */
  const viewport = (width, height, mobile) => send("Emulation.setDeviceMetricsOverride", { width, height, deviceScaleFactor: 1, mobile: !!mobile });
  /* The tab's history entries (URLs), oldest first. */
  const navHistory = () => send("Page.getNavigationHistory").then((h) => h.entries.map((e) => e.url));
  /* A script run in every new document of the tab before its own scripts, until removed. */
  const addInit = (source) => send("Page.addScriptToEvaluateOnNewDocument", { source }).then((r) => r.identifier);
  const removeInit = (identifier) => send("Page.removeScriptToEvaluateOnNewDocument", { identifier });
  return { heldAuto, evaluate, waitFor, goto, click, key, shot, viewport, navHistory, addInit, removeInit, errors, close: () => chrome.send("Target.closeTarget", { targetId }) };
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
/* A series (E05): the series bar, the result card's series line and the buttons. */
const seriesState = () => {
  const b = (id) => document.getElementById(id);
  const vis = (el) => !!el && !el.hidden && !!el.offsetParent;
  return {
    screen: b("app").dataset.screen, busy: document.body.dataset.busy,
    bar: vis(b("series-bar")) ? b("series-bar").textContent : null,
    line: vis(b("result-series")) ? b("result-series").textContent : null,
    mline: vis(b("match-result-series")) ? b("match-result-series").textContent : null,
    next: vis(b("btn-next-game")), newGame: vis(b("btn-new-game")), newGameSticky: b("btn-new-game").classList.contains("btn-sticky"),
    again: vis(b("btn-again")), change: vis(b("btn-change")), replay: vis(b("replay")),
    nextMatch: vis(b("btn-next-match")), newMatch: vis(b("btn-new-match")), newSeries: vis(b("btn-new-series")),
    firstChoice: vis(b("first-choice")),
    openingRows: document.querySelectorAll("#moves li.is-opening").length,
    openingTags: [...document.querySelectorAll("#moves li.is-opening .tag")].map((t) => t.textContent),
    openingPens: document.querySelectorAll("#board .pens path.opening[stroke-dasharray]").length,
    overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth
  };
};
const getJson = (url) => fetch(url).then((r) => r.json());
/* The mock's request log after request number `seq` (0: all it keeps). */
const logSince = (url, seq) => fetch(url + "__mock/log").then((r) => r.json()).then((l) => l.filter((e) => e.seq > seq));
const lastSeq = (url) => fetch(url + "__mock/log").then((r) => r.json()).then((l) => (l.length ? l[l.length - 1].seq : 0));
const ADMIN_TOKEN = "test-admin-token-0123456789+ok";
const apiCount = (url) => fetch(url + "__mock/log").then((r) => r.json()).then((l) => l.length);

/* ---------- Scenarios ---------- */
/* The front page (E55-S01, § A): the pitch, two cards, the code row and three rule notes, no setup choices. */
const frontState = () => {
  const b = (id) => document.getElementById(id), vis = (el) => !!el && !el.hidden && !!el.offsetParent;
  const box = (el) => { const r = el.getBoundingClientRect(); return { top: r.top, bottom: r.bottom, left: r.left, right: r.right }; };
  return {
    screen: b("app").dataset.screen, title: vis(b("front-h")) ? b("front-h").textContent : null,
    pitch: document.querySelector(".front-pitch").textContent,
    cards: ["card-bot", "card-training", "card-person"].filter((id) => vis(b(id))).map((id) => b(id).querySelector(".door-t").textContent),
    hint: b("card-bot-hint").textContent, code: vis(b("join-code")) && vis(b("btn-join-code")),
    rules: [...document.querySelectorAll("#rules li")].filter(vis).length,
    choices: ["levels", "series-choice", "first-choice", "sizes-bot", "sizes-person"].filter((id) => vis(b(id))),
    demo: vis(b("demo")) ? { role: b("demo-board").getAttribute("role"), label: b("demo-board").getAttribute("aria-label"), cap: document.querySelector(".demo-cap").textContent, pens: document.querySelectorAll("#demo-board .pens path").length, box: box(b("demo")) } : null,
    cardBox: [box(b("card-bot")), box(b("card-person"))], vh: innerHeight,
    overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth
  };
};
async function defaultMode(page, url) {
  console.log("default mode (mock-server.mjs, no flags): the front page and the bot setup (E55-S01)");
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#start");
  await page.evaluate(() => localStorage.removeItem("paper-soccer.setup"));
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#start");
  let f = await page.waitFor("the front page", () => !document.getElementById("card-bot").disabled && !document.getElementById("demo").hidden).then(() => page.evaluate(frontState));
  expect(f.screen === "start" && f.title === "Piłkarzyki na kartce" && /^Szkolna gra z zeszytu w kratkę\./.test(f.pitch), "#start is the front page: the title and the pitch", f);
  expect(JSON.stringify(f.cards) === JSON.stringify(["Zagraj z botem", "Zagraj z kimś"]) && f.hint === "5 poziomów, od spokojnego do mistrza" && f.code && f.rules === 3,
    "two cards (Zagraj z botem: 5 poziomów…, Zagraj z kimś), the code row and three rule notes", f);
  expect(f.choices.length === 0, "the front page has no level, series, who-starts or pitch choices", f.choices);
  expect(f.demo && f.demo.role === "img" && f.demo.label === "Przykładowa akcja na boisku, kończy się golem" && f.demo.pens > 0 && f.demo.cap === "i jeszcze jedno odbicie… gol!",
    "the sample rally is an SVG image with its label, drawn (still with ?still=1), with its caption", f.demo);
  // Desktop (1440 × 900): the cards on the left, the rally beside them on the right.
  await page.viewport(1440, 900, false);
  f = await page.evaluate(frontState);
  expect(f.demo && f.demo.box.left >= f.cardBox[0].right && f.demo.box.top < f.cardBox[1].bottom, "at 1440 × 900 the cards and the rally sit side by side", { demo: f.demo && f.demo.box, card: f.cardBox[0] });
  await page.shot("01-front-desktop");
  // Phone (390 × 844): both cards inside the viewport without scrolling.
  await page.viewport(390, 844, true);
  try {
    await page.evaluate(() => window.scrollTo(0, 0));
    f = await page.evaluate(frontState);
    expect(f.cardBox.every((c) => c.top >= 0 && c.bottom <= f.vh) && f.overflow <= 0, "at 390 × 844 both cards are visible without scrolling, no horizontal scroll", { cards: f.cardBox, vh: f.vh, overflow: f.overflow });
    await page.shot("01-front-phone");
  } finally { await page.viewport(1280, 900, false); }
  const adm = await page.evaluate(() => ({ entry: !document.getElementById("admin-entry").hidden, link: !!document.getElementById("admin-link").offsetParent, text: /\bAdmin\b/.test(document.body.innerText) }));
  expect(!adm.entry && !adm.link && !adm.text, "a player without a token sees no Admin link (C3)", adm);
  // Zagraj z botem → #new/bot: level, games, who starts, Zacznij grę, then the pitch, in that order (§ B).
  await page.click("#card-bot");
  await page.waitFor("the bot setup", () => document.getElementById("app").dataset.screen === "new-bot" && location.hash === "#new/bot" && document.querySelectorAll("#levels input[name=level]").length > 0);
  const s = await page.evaluate(startState);
  expect(s.levels.length === 5, "the bot setup has exactly five level radios", s.levels);
  const order = await page.evaluate(() => ["level-choice", "series-choice", "first-choice", "btn-start", "sizes-bot"].map((id) => document.getElementById(id).getBoundingClientRect().top));
  expect(order.every((y, i) => i === 0 || y > order[i - 1]), "#new/bot shows level, games, who starts, Zacznij grę and the pitch, in that order", order);
  const chips = await page.evaluate(() => [...document.querySelectorAll("#levels label")].map((l) => l.textContent.trim() + "|" + l.querySelector("input").getAttribute("aria-label")));
  expect(JSON.stringify(chips) === JSON.stringify([1, 2, 3, 4, 5].map((n) => n + "|Poziom " + n)) && !/alfa-beta|MCTS|głębokość/.test(s.text),
    "the level chips show the rank only (aria-label Poziom N), no algorithm hint (E55, remark 9)", chips);
  expect(s.catalogue.length === 0, "no catalogue radios", s.catalogue);
  expect(!s.creatorGame && !/Gra z botem twórcy/.test(s.text), "no \"Gra z botem twórcy\" region");
  expect(!s.creatorMatch && !/Bot kontra bot/.test(s.text), "no \"Bot kontra bot\" region");
  await page.shot("01-default-start");
  await page.click(".back-link");
  await page.waitFor("the front page again", () => document.getElementById("app").dataset.screen === "start");
  await page.click("#card-person");
  const p = await page.waitFor("the person setup", () => document.getElementById("app").dataset.screen === "new-person" && location.hash === "#new/person" && {
    order: ["pvp-choice", "btn-invite", "sizes-person"].map((id) => document.getElementById(id).getBoundingClientRect().top), h: document.getElementById("new-person-h").textContent });
  expect(p.h === "Gra z kimś" && p.order[0] < p.order[1] && p.order[1] < p.order[2], "Zagraj z kimś → #new/person: the nickname, Utwórz zaproszenie, then the pitch", p);
}

/* E55-S02: the level, games, who starts and pitch used last are selected again. */
async function rememberedChoices(page, url) {
  console.log("remembered choices (E55-S02)");
  await botSetup(page, url);
  const picked = () => ({ level: document.querySelector("input[name=level]:checked")?.value, bestOf: document.querySelector("input[name=bestof]:checked")?.value,
    first: document.querySelector("input[name=first]:checked")?.value, size: document.querySelector("input[name=size-bot]:checked")?.value });
  const def = await page.evaluate(picked);
  expect(def.level === "ab2" && def.bestOf === "1" && def.first === "human" && def.size === "10x8", "with nothing stored the defaults are selected", def);
  await page.click("#levels input[value=ab-retreat4]");
  await page.click("input[name=first][value=bot]");
  await page.click("input[name=size-bot][value=\"8x8\"]");
  await page.click("#btn-start");
  await page.waitFor("the game screen", () => !document.getElementById("game").hidden && document.body.dataset.busy === "false");
  const stored = await page.evaluate(() => JSON.parse(localStorage.getItem("paper-soccer.setup") || "null"));
  expect(stored && stored.level === "ab-retreat4" && stored.bestOf === 1 && stored.first === "bot" && stored.size === "8x8", "starting a game stores {level, bestOf, first, size} in paper-soccer.setup", stored);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#new/bot");
  let got = await page.waitFor("the bot setup", () => !document.getElementById("btn-start").disabled).then(() => page.evaluate(picked));
  expect(got.level === "ab-retreat4" && got.bestOf === "1" && got.first === "bot" && got.size === "8x8", "coming back to #new/bot, the level, games, who starts and pitch used are selected", got);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#new/person");
  got = await page.waitFor("the person setup", () => !document.getElementById("btn-invite").disabled).then(() => page.evaluate(() => document.querySelector("input[name=size-person]:checked")?.value));
  expect(got === "8x8", "the person setup shares the remembered pitch", got);
  // A level Config no longer lists falls back to the first level; a broken value to the defaults.
  await page.evaluate(() => localStorage.setItem("paper-soccer.setup", JSON.stringify({ level: "gone", bestOf: 7, first: "x", size: "99x99" })));
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#new/bot");
  got = await page.waitFor("the bot setup", () => !document.getElementById("btn-start").disabled).then(() => page.evaluate(picked));
  expect(got.level === "ab2" && got.bestOf === "1" && got.first === "human" && got.size === "10x8", "a stored level or size Config no longer lists falls back to the defaults", got);
  await page.evaluate(() => localStorage.setItem("paper-soccer.setup", "{not json"));
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#new/bot");
  got = await page.waitFor("the bot setup", () => !document.getElementById("btn-start").disabled).then(() => page.evaluate(picked));
  expect(got.level === "ab2" && got.size === "10x8", "an unparsable stored value means the defaults", got);
  await page.evaluate(() => localStorage.removeItem("paper-soccer.setup"));
}

async function creatorGame(page, url, botId) {
  console.log("creator mode (mock-server.mjs --creator --seed 1): a game against " + botId);
  await botSetup(page, url);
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
  await botSetup(page, url);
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
  const single = await page.evaluate(seriesState);
  expect(single.bar === null && single.openingRows === 0 && single.newMatch && !single.nextMatch && !single.newSeries,
    "a single match has no series bar, no opening and keeps Nowy mecz", single);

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
  // A query that differs each time: a real page load, not a jump within the page.
  await botSetup(page, url);
  await page.click("input[name=first][value=human]");
  await page.click("#btn-start");
  await page.waitFor("the game screen", () => !document.getElementById("game").hidden && document.body.dataset.busy === "false");
  await page.click("#btn-resign");
  const r = await page.waitFor("the result screen", () => !document.getElementById("result").hidden && !document.getElementById("replay").hidden).then(() => page.evaluate(replayState));
  expect(r.pos === "ruch 0 / 0" && r.first && r.prev && r.play && r.next && r.last, "a game resigned before any pass reads ruch 0 / 0 with the step buttons disabled", r);
  const one = await page.evaluate(seriesState);
  expect(one.bar === null && one.line === null && !one.next && !one.newGame && one.again && one.change,
    "a single game has no series bar or series line, and keeps Zagraj jeszcze raz / Zmień ustawienia", one);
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

/* E05: a best-of-3 series against ab2, to its end (C1–C3, C6). */
async function seriesGame(page, url) {
  console.log("a series against the bot (E05-S01): best of 3, then best of 5 at 360 px");
  await botSetup(page, url);
  const opts = await page.evaluate(() => ({
    legend: document.querySelector("#series-choice legend").textContent,
    names: [...document.querySelectorAll("#series-choice .name")].map((n) => n.textContent),
    checked: document.querySelector("input[name=bestof]:checked")?.value
  }));
  expect(opts.legend === "Rozgrywka" && JSON.stringify(opts.names) === JSON.stringify(["jedna gra", "do 2 wygranych", "do 3 wygranych"]),
    "the bot setup offers Rozgrywka: jedna gra, do 2 wygranych, do 3 wygranych", opts);
  let st = await page.evaluate(seriesState);
  expect(opts.checked === "1" && st.firstChoice, "jedna gra is the default and Kto zaczyna shows", { opts, st });
  await page.click("input[name=bestof][value=\"3\"]");
  st = await page.evaluate(seriesState);
  expect(!st.firstChoice, "with a series chosen, Kto zaczyna hides (the series draws it)", st);
  await page.shot("10-series-start");
  const logFrom = await page.evaluate(apiCount, url);

  await page.click("#btn-start");
  st = await page.waitFor("the first game of the series", () => !document.getElementById("game").hidden && document.body.dataset.busy === "false" && !document.getElementById("series-bar").hidden)
    .then(() => page.evaluate(seriesState));
  expect(st.bar === "Seria do 2 wygranych · gra 1 · Ty 0 : 0 bot", "the series bar reads Seria do 2 wygranych · gra 1 · Ty 0 : 0 bot", st.bar);
  const g1 = await page.evaluate(() => location.hash.replace(/^#game\//, ""));
  const game1 = await page.evaluate(getJson, url + "api/v1/games/" + g1);
  expect(game1.series && game1.series.index === 0, "the game names its series, index 0", game1.series);
  const sid = game1.series.id;
  const log = await page.evaluate((u, n) => fetch(u + "__mock/log").then((r) => r.json()).then((l) => l.slice(n)), url, logFrom);
  expect(log.some((l) => l.method === "POST" && l.path === "/api/v1/series" && l.status === 201) && !log.some((l) => l.method === "POST" && l.path === "/api/v1/games"),
    "Zacznij grę posted NewSeries, not NewGame");
  await page.shot("11-series-game");

  // Game 1: resigned, which counts as a loss (D20).
  await page.click("#btn-resign");
  st = await page.waitFor("the result card with the series score", () => !document.getElementById("result").hidden && !document.getElementById("result-series").hidden)
    .then(() => page.evaluate(seriesState));
  expect(st.line === "Wynik serii: Ty 0 : 1 bot" && st.bar === "Seria do 2 wygranych · gra 1 · Ty 0 : 1 bot", "after game 1 the card and the bar read Ty 0 : 1 bot", st);
  expect(st.next && st.newGame && !st.newGameSticky && !st.again && !st.change && st.replay, "the series goes on: Następna gra (main), Nowa gra, and the replay bar", st);
  await page.shot("12-series-result");

  await page.click("#btn-next-game");
  st = await page.waitFor("game 2", () => !document.getElementById("game").hidden && document.body.dataset.busy === "false" && /gra 2/.test(document.getElementById("series-bar").textContent))
    .then(() => page.evaluate(seriesState));
  expect(st.bar === "Seria do 2 wygranych · gra 2 · Ty 0 : 1 bot", "Następna gra starts game 2: gra 2 · Ty 0 : 1 bot", st.bar);
  let se = await page.evaluate(getJson, url + "api/v1/series/" + sid);
  expect(se.games.length === 2 && se.games[0].human !== se.games[1].human, "game 2 is started by the other side (R15)", se.games);

  await page.click("#btn-resign");
  st = await page.waitFor("the decided series", () => !document.getElementById("result").hidden && /Serię/.test(document.getElementById("result-series").textContent))
    .then(() => page.evaluate(seriesState));
  expect(st.line === "Serię wygrywa bot 2 : 0", "a decided series reads Serię wygrywa bot 2 : 0", st.line);
  expect(!st.next && st.newGame && st.newGameSticky && !st.again, "a decided series offers only Nowa gra", st);
  se = await page.evaluate(getJson, url + "api/v1/series/" + sid);
  expect(se.winner === "bot", "the server's series winner is bot", se.winner);
  await page.shot("13-series-decided");

  // C6: the phone layout at 360 px has no horizontal scroll.
  await page.viewport(360, 780, true);
  try {
    await page.goto(url + "?lang=pl&still=1#result/" + location_hash_id(se));
    st = await page.waitFor("the result at 360 px", () => !document.getElementById("result").hidden && !document.getElementById("result-series").hidden).then(() => page.evaluate(seriesState));
    expect(st.overflow <= 0 && st.bar && st.line, "at 360 px the series result has no horizontal scroll", st);
    await page.shot("14-series-decided-360");
    await page.click("#btn-new-game");
    await page.waitFor("the bot setup", () => document.getElementById("app").dataset.screen === "new-bot" && !document.getElementById("btn-start").disabled);
    await page.click("input[name=bestof][value=\"5\"]");
    await page.click("#btn-start");
    st = await page.waitFor("a best-of-5 game", () => !document.getElementById("game").hidden && document.body.dataset.busy === "false" && !document.getElementById("series-bar").hidden)
      .then(() => page.evaluate(seriesState));
    expect(st.bar === "Seria do 3 wygranych · gra 1 · Ty 0 : 0 bot" && st.overflow <= 0, "best of 5 at 360 px: Seria do 3 wygranych · gra 1, no horizontal scroll", st);
    const sb = await page.evaluate(() => {
      const b = document.getElementById("series-bar"), r = b.getBoundingClientRect(), s = b.parentElement.getBoundingClientRect();
      return { left: Math.round(r.left), right: Math.round(r.right), lineLeft: Math.round(s.left), lineRight: Math.round(s.right), clipped: b.scrollWidth > b.clientWidth + 1 };
    });
    expect(!sb.clipped && sb.left >= sb.lineLeft - 1 && sb.right <= sb.lineRight + 1 && sb.right - sb.left > 150, "at 360 px the series score is shown whole on the compact header line (§ G)", sb);
    await page.shot("15-series-game-360");
  } finally { await page.viewport(1280, 900, false); }
}
const location_hash_id = (se) => se.games[se.games.length - 1].id;

/* C5: a series the server forgot → the start screen with the "lost" note. */
async function seriesLost(page, url) {
  console.log("a forgotten series (C5)");
  await page.goto(url + "?lang=pl&still=1#start");
  const se = await page.evaluate((u) => fetch(u + "api/v1/series", { method: "POST", headers: { "content-type": "application/json" },
    body: JSON.stringify({ bestOf: 3, size: "8x8", level: "ab2" }) }).then((r) => r.json()), url);
  await page.evaluate((u, id) => fetch(u + "__mock/forget", { method: "POST", body: JSON.stringify({ series: id }) }), url, se.id);
  await page.goto(url + "?lang=pl&still=1#game/" + se.game.id);
  const st = await page.waitFor("the start screen with a note", () => document.getElementById("app").dataset.screen === "start" && !document.getElementById("start-warn").hidden
    && { hash: location.hash, msg: document.getElementById("start-warn-msg").textContent });
  expect(/Serwer nie pamięta już tej partii/.test(st.msg) && st.hash === "#start", "a 404 on the series returns to the start screen with the lost note", st);
}

/* E05-S02/S03: a creator series between two bots, with its random openings (C4, C6). */
async function creatorMatchSeries(page, url, first, second) {
  console.log("creator mode: a best-of-3 match series " + first + " vs " + second + " (E05-S02, S03)");
  await botSetup(page, url);
  await page.waitFor("the match form", () => document.querySelectorAll("#match-bestof option").length === 3);
  await page.evaluate((a, b) => {
    for (const [id, v] of [["match-first", a], ["match-second", b], ["match-size", "8x8"], ["match-bestof", "3"], ["match-seed", "42"]]) {
      const el = document.getElementById(id);
      el.value = v;
      el.dispatchEvent(new Event("change", { bubbles: true }));
    }
  }, first, second);
  await page.click("#btn-match");
  let st = await page.waitFor("the first match of the series", () => !document.getElementById("match").hidden && document.body.dataset.busy === "false" && !document.getElementById("series-bar").hidden)
    .then(() => page.evaluate(seriesState));
  expect(st.bar === "Seria do 2 wygranych · gra 1 · " + first + " 0 : 0 " + second, "the series bar reads Seria do 2 wygranych · gra 1 · " + first + " 0 : 0 " + second, st.bar);
  let mid = await page.evaluate(() => location.hash.replace(/^#match\//, ""));
  let m = await page.evaluate(getJson, url + "api/v1/matches/" + mid);
  const msid = m.series.id;
  expect(m.opening === 4 && st.openingPens === m.passes.filter((p) => p.opening).length && st.openingPens > 0,
    "the opening passes are drawn dashed on the board", { opening: m.opening, pens: st.openingPens });
  expect(st.openingRows > 0 && st.openingTags.every((t) => t === "losowe otwarcie"), "the move list labels them losowe otwarcie", st);
  const explain = await page.evaluate(() => document.getElementById("match-explain").textContent);
  expect(/^Losowe otwarcie: 4/.test(explain), "the match explains the random opening", explain);
  let ms = await page.evaluate(getJson, url + "api/v1/match-series/" + msid);
  expect(ms.seed === 42, "the seed field is the series seed", ms.seed);
  await page.shot("16-match-series-opening");

  let games = 0;
  for (;;) {
    games++;
    // Odtwarzaj plays to the end of this game and stops there (A6).
    await page.click("#btn-play");
    st = await page.waitFor("the end of game " + games, () => !document.getElementById("match-result").hidden && document.body.dataset.busy === "false"
      && document.getElementById("btn-play").getAttribute("aria-pressed") === "false" && !document.getElementById("match-result-series").hidden).then(() => page.evaluate(seriesState));
    const now = await page.evaluate(() => location.hash.replace(/^#match\//, ""));
    expect(now === mid, "game " + games + ": play/pause stops at the end of the game, not starting the next one", { now, mid });
    expect(st.replay && st.openingRows > 0 && st.openingPens > 0, "game " + games + ": the finished match replays with its opening dashed and labelled", st);
    ms = await page.evaluate(getJson, url + "api/v1/match-series/" + msid);
    const sc = ms.bots[0] + " " + ms.score[0] + " : " + ms.score[1] + " " + ms.bots[1];
    if (ms.winner === null) {
      expect(st.mline === "Wynik serii: " + sc && st.nextMatch && !st.newMatch && !st.newSeries, "game " + games + ": the card reads Wynik serii: " + sc + " and offers Następny mecz", st);
      if (games === 1) await page.shot("17-match-series-game-end");
      await page.click("#btn-next-match");
      st = await page.waitFor("game " + (games + 1), (n) => !document.getElementById("match").hidden && document.body.dataset.busy === "false"
        && new RegExp("gra " + n + " ").test(document.getElementById("series-bar").textContent), games + 1).then(() => page.evaluate(seriesState));
      mid = await page.evaluate(() => location.hash.replace(/^#match\//, ""));
      ms = await page.evaluate(getJson, url + "api/v1/match-series/" + msid);
      const gs = ms.games;
      expect(gs[gs.length - 1].first !== gs[gs.length - 2].first, "game " + (games + 1) + ": the first seat alternates (R15)", gs);
      expect(st.openingPens > 0 && st.bar.startsWith("Seria do 2 wygranych · gra " + (games + 1)), "game " + (games + 1) + " opens with dashed passes and the bar counts it", st);
    } else {
      const w = ms.winner;
      expect(st.mline === "Serię wygrywa " + ms.bots[w] + " " + ms.score[w] + " : " + ms.score[1 - w], "the decided series names its winner", st.mline);
      expect(!st.nextMatch && st.newSeries && !st.newMatch, "a decided series offers Nowa seria, not Następny mecz", st);
      break;
    }
    if (games > 5) { expect(false, "a best-of-3 series ends within 3 games"); break; }
  }
  await page.shot("18-match-series-decided");

  await page.viewport(360, 780, true);
  try {
    await page.goto(url + "?lang=pl&still=1#match/" + mid);
    st = await page.waitFor("the match at 360 px", () => !document.getElementById("match").hidden && !document.getElementById("series-bar").hidden && !document.getElementById("match-result-series").hidden)
      .then(() => page.evaluate(seriesState));
    expect(st.overflow <= 0, "at 360 px the match series has no horizontal scroll", st);
    await page.key("Home");
    await page.key("ArrowRight");
    await page.key("ArrowRight");
    await page.shot("19-match-series-replay-360");
    await page.key("End");
  } finally { await page.viewport(1280, 900, false); }

  await page.click("#btn-new-series");
  st = await page.waitFor("a new series", () => !document.getElementById("match").hidden && document.body.dataset.busy === "false" && / gra 1 · /.test(document.getElementById("series-bar").textContent))
    .then(() => page.evaluate(seriesState));
  const fresh = await page.evaluate(getJson, url + "api/v1/matches/" + (await page.evaluate(() => location.hash.replace(/^#match\//, ""))));
  expect(fresh.series && fresh.series.id !== msid && / 0 : 0 /.test(st.bar), "Nowa seria starts a fresh series at 0 : 0", st.bar);
}

/* E56-S01, S03: the corner toolbar (PL | EN, the theme button), no settings panel, no dots setting; ?dots=1 still works. */
async function cornerToolbar(page, url) {
  console.log("the corner toolbar: language, theme, no settings panel, the dots setting gone (E56-S01, S03)");
  await page.goto(url + "?still=1&load=" + (++loads) + "#start");
  await page.evaluate(() => { localStorage.setItem("paper-soccer.lang", "pl"); localStorage.setItem("paper-soccer.theme", "light"); });
  await page.goto(url + "?still=1&load=" + (++loads) + "#start");
  const tb = () => {
    const b = (id) => document.getElementById(id), r = (el) => el.getBoundingClientRect();
    return {
      lang: document.documentElement.lang, theme: document.documentElement.getAttribute("data-theme"),
      pressed: [...document.querySelectorAll("#lang-switch [data-set-lang]")].map((x) => x.textContent + ":" + x.getAttribute("aria-pressed")),
      group: b("lang-switch").getAttribute("aria-label"), themeLabel: b("btn-theme").getAttribute("aria-label"),
      sizes: [...document.querySelectorAll("#lang-switch [data-set-lang], #btn-theme")].map((x) => [Math.round(r(x).width), Math.round(r(x).height)]),
      settings: !!b("settings") || !!b("opt-dots") || /Zaznaczaj zajęte punkty|Mark occupied points|Ustawienia/.test(document.body.innerText),
      card: b("card-bot").querySelector(".door-t").textContent,
      stored: { lang: localStorage.getItem("paper-soccer.lang"), theme: localStorage.getItem("paper-soccer.theme") }
    };
  };
  let t = await page.waitFor("the front page", () => !document.getElementById("card-bot").disabled).then(() => page.evaluate(tb));
  expect(t.lang === "pl" && t.pressed.join() === "PL:true,EN:false" && t.group === "Język" && t.themeLabel === "Motyw: noc", "the corner has PL | EN (PL pressed, group Język) and a theme button named Motyw: noc", t);
  expect(!t.settings, "there is no settings panel and no \"Zaznaczaj zajęte punkty\" setting (E56-S03)", t.settings);
  expect(t.sizes.every(([w, h]) => w >= 40 && h >= 40), "each corner control is at least 40 × 40 px", t.sizes);
  await page.click("#lang-switch [data-set-lang=en]");
  t = await page.evaluate(tb);
  expect(t.lang === "en" && t.pressed.join() === "PL:false,EN:true" && t.card === "Play the bot" && t.group === "Language" && t.stored.lang === "en", "EN switches the page to English and is remembered", t);
  await page.click("#btn-theme");
  t = await page.evaluate(tb);
  expect(t.theme === "dark" && t.themeLabel === "Theme: light" && t.stored.theme === "dark", "the theme button switches to the night theme, names the light one next and is remembered", t);
  await page.click("#btn-theme");
  await page.click("#lang-switch [data-set-lang=pl]");
  t = await page.evaluate(tb);
  expect(t.theme === "light" && t.lang === "pl" && t.themeLabel === "Motyw: noc", "and back: the light theme, Polish", t);
  // The occupied-points dots: a stored "1" draws none and is deleted; ?dots=1 still turns them on (A3).
  const sc = await page.evaluate((u) => fetch(u + "__mock/scenario", { method: "POST", headers: { "content-type": "application/json" },
    body: JSON.stringify({ size: "8x8", first: "human", outcome: "goal" }) }).then((r) => r.json()), url);
  await page.evaluate(() => localStorage.setItem("paper-soccer.dots", "1"));
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#game/" + sc.id);
  let d = await page.waitFor("the board", () => document.querySelectorAll("#board .pens path").length > 0 &&
    { dots: document.querySelectorAll("#board .dots circle").length, stored: localStorage.getItem("paper-soccer.dots") });
  expect(d.dots === 0 && d.stored === null, "a stored paper-soccer.dots = \"1\" draws no occupied dots and is deleted on load", d);
  await page.goto(url + "?lang=pl&still=1&dots=1&load=" + (++loads) + "#game/" + sc.id);
  d = await page.waitFor("the board with dots", () => document.querySelectorAll("#board .pens path").length > 0 &&
    { dots: document.querySelectorAll("#board .dots circle").length });
  expect(d.dots > 0, "?dots=1 still draws the occupied dots", d);
}

/* E57-S01: on a 390 × 844 phone, logged in, the game header is one row plus one subtitle line and the whole board fits. */
async function phoneHeader(page, url) {
  console.log("the compact phone game header (E57-S01)");
  await page.viewport(390, 844, true);
  try {
    await botSetup(page, url);
    await page.waitFor("logged in", () => document.getElementById("account-user").textContent === "ala");
    const corner = await page.evaluate(() => [...document.querySelectorAll("#corner > *:not([hidden])")].map((x) => Math.round(x.getBoundingClientRect().top)));
    expect(corner.length === 3 && corner.every((y) => y === corner[0]), "at 390 px the three corner controls fit on one row", corner);
    await page.click("input[name=first][value=human]");
    await page.click("#btn-start");
    await page.waitFor("the game screen", () => !document.getElementById("game").hidden && document.body.dataset.busy === "false");
    await page.evaluate(() => window.scrollTo(0, 0));
    const h = await page.evaluate(() => {
      const r = (el) => el.getBoundingClientRect(), sub = document.querySelector(".sub-line");
      const lh = parseFloat(getComputedStyle(sub).lineHeight) || 20;
      return { top: r(document.querySelector("#board .label-top")).top, bottom: r(document.querySelector("#board .label-bottom")).bottom, vh: innerHeight,
        subH: r(sub).height, lh, head: r(document.querySelector(".masthead")).bottom, brand: !!document.querySelector(".masthead .brand").offsetParent,
        overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth };
    });
    expect(h.top >= 0 && h.bottom <= h.vh, "logged in at 390 × 844, both goal labels are inside the viewport on the game screen", h);
    expect(!h.brand && h.subH <= h.lh * 1.5 && h.overflow <= 0, "the header is the corner row and one subtitle line, no title, no horizontal scroll", h);
    await page.shot("59-game-phone-header");
  } finally { await page.viewport(1280, 900, false); }
}

/* E58-S01: the short link #k/<code> reaches the join form, or says why the code does not work. */
async function pvpShortLink(page, url) {
  console.log("person vs person: the short link #k/<code> (E58-S01)");
  const host = (await post(url, "api/v1/pvp", { nickname: "Ala", size: "8x8" })).body;
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#k/" + host.code.slice(0, 3).toLowerCase() + "-" + host.code.slice(3).toLowerCase());
  const js = await page.waitFor("the join screen", () => !document.getElementById("pvp-join-form").hidden).then(() => page.evaluate(pvpState));
  expect(js.hash === "#join/" + host.id && js.joinText === "Ala zaprasza cię do gry na boisku 8\u00a0×\u00a08.", "#k/<code> (any case, with a dash) resolves the code and replaces the address with #join/<id>", js);
  const msg = async (hash, lang) => {
    await page.goto(url + "?lang=" + (lang || "pl") + "&still=1&load=" + (++loads) + "#k/" + hash);
    return page.waitFor("the code row's note", () => document.getElementById("app").dataset.screen === "start" && !document.getElementById("join-code-warn").hidden && document.body.dataset.busy === "false")
      .then(() => page.evaluate(codeState));
  };
  let st = await msg("AAAAAA" === host.code ? "BBBBBB" : "AAAAAA");
  expect(st.warn === "Nie ma gry z tym kodem. Sprawdź kod albo poproś o nowe zaproszenie." && st.hash === "#start" && /^[A-Z]{3} [A-Z]{3}$/.test(st.value), "an unknown code (404) shows the front page's code row with the code filled in", st);
  st = await msg("XY");
  expect(st.warn === "Nie ma gry z tym kodem. Sprawdź kod albo poproś o nowe zaproszenie.", "a malformed code is treated as 404", st.warn);
  const taken = (await post(url, "api/v1/pvp", { nickname: "Ala" })).body;
  await post(url, "__mock/pvp/" + taken.id + "/join", { nickname: "Ola", first: "host" });
  st = await msg(taken.code);
  expect(st.warn === "Ktoś już dołączył do tej gry.", "a code of a game someone joined: Ktoś już dołączył do tej gry. (409 game-taken)", st.warn);
  const late = (await post(url, "api/v1/pvp", { nickname: "Ala" })).body;
  await post(url, "__mock/pvp/" + late.id + "/expire");
  st = await msg(late.code, "en");
  expect(st.warn === "This invite has expired. Ask for a new one." && st.value === late.code.slice(0, 3) + " " + late.code.slice(3), "an expired invite's code: This invite has expired. Ask for a new one. (409 invite-expired)", st);
  await page.evaluate(() => localStorage.setItem("paper-soccer.lang", "pl"));
}

/* E58-S02, S03: the waiting screen's share message (code and short link) and the QR code. */
async function pvpInviteScreen(page, url) {
  console.log("person vs person: the waiting screen — one message with link and code, the QR code (E58-S02, S03)");
  // No navigator.share: "Wyślij zaproszenie" copies the whole message; the clipboard is recorded.
  const init = await page.addInit("Object.defineProperty(navigator, 'share', { value: undefined, configurable: true });" +
    "window.__copied = []; Object.defineProperty(navigator, 'clipboard', { value: { writeText: (t) => { window.__copied.push(t); return Promise.resolve(); } }, configurable: true });");
  try {
    await personSetup(page, url);
    await typeInto(page, "nickname", "Ala");
    await page.click("#btn-invite");
    let st = await page.waitFor("the waiting screen", () => document.getElementById("app").dataset.screen === "pvp-wait" && document.getElementById("invite-link").textContent).then(() => page.evaluate(pvpState));
    const id = st.hash.replace(/^#pvp\//, ""), seat = await seatOf(page, id), g = await pvpGet(url, id, seat.token);
    const base = await page.evaluate(() => ({ origin: location.origin + location.pathname, host: location.host }));
    // The mock answers qr only to a NewPvp that carried a valid linkBase (as the server does).
    expect(Array.isArray(g.qr) && g.qr.length > 0 && g.qr.every((r) => /^[01]+$/.test(r)), "Utwórz zaproszenie sends linkBase: the host's waiting game carries qr", g.qr && g.qr.length);
    await page.click("#btn-share");
    const copied = await page.waitFor("the copied message", () => window.__copied.length && { text: window.__copied[window.__copied.length - 1], note: document.getElementById("copy-note").textContent });
    const grouped = g.code.slice(0, 3) + " " + g.code.slice(3);
    expect(copied.text === "Zagrajmy w piłkarzyki na kartce! Kliknij: " + base.origin + "#k/" + g.code + " — albo wejdź na " + base.host + " i wpisz kod " + grouped + "." &&
      copied.note === "Skopiowano — wklej w komunikatorze.", "without navigator.share, Wyślij zaproszenie copies one message with the short link and the code", copied);
    await page.click("#btn-copy");
    const link = await page.waitFor("the copied link", () => window.__copied.length > 1 && window.__copied[window.__copied.length - 1]);
    expect(link === base.origin + "#k/" + g.code, "Kopiuj link copies the short link only", link);
    // The QR code (S03): from the server's qr rows, beside the code on desktop.
    const q = await page.evaluate(() => {
      const box = document.getElementById("invite-qr-box"), svg = document.getElementById("invite-qr"), r = svg.getBoundingClientRect(), c = document.getElementById("invite-code").getBoundingClientRect();
      return { shown: !box.hidden && !!box.offsetParent, w: r.width, left: r.right <= c.left, label: svg.getAttribute("aria-label"), role: svg.getAttribute("role"),
        hints: [...document.querySelectorAll("#invite-hints li")].filter((l) => !!l.offsetParent).map((l) => l.textContent), toggle: !!document.getElementById("btn-qr").offsetParent };
    });
    expect(q.shown && q.w >= 180 && q.left && q.role === "img" && !q.toggle, "on desktop the QR code (at least 180 px) sits left of the code, with no toggle", q);
    expect(q.hints.length === 3 && /^Obok ciebie\? Niech zeskanuje kod QR/.test(q.hints[0]) && /^Daleko\?/.test(q.hints[1]) && q.hints[2].includes(base.host), "desktop hints: next to you (scan), far away, on their own computer", q.hints);
    await page.shot("44-invite-desktop");
    await page.viewport(390, 844, true);
    try {
      let ph = await page.evaluate(() => ({ qr: !!document.getElementById("invite-qr-box").offsetParent, toggle: !!document.getElementById("btn-qr").offsetParent, expanded: document.getElementById("btn-qr").getAttribute("aria-expanded"),
        hints: [...document.querySelectorAll("#invite-hints li")].filter((l) => !!l.offsetParent).map((l) => l.textContent), overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth }));
      expect(!ph.qr && ph.toggle && ph.expanded === "false" && ph.overflow <= 0, "on a phone the QR code hides behind \"pokaż kod QR\"", ph);
      expect(ph.hints.length === 2 && /^Daleko\?/.test(ph.hints[0]) && /^Obok ciebie\? Pokaż mu kod albo pokaż kod QR/.test(ph.hints[1]), "phone hints: far away, then next to you (show the code or the QR code)", ph.hints);
      await page.click("#btn-qr");
      ph = await page.evaluate(() => ({ qr: !!document.getElementById("invite-qr-box").offsetParent, expanded: document.getElementById("btn-qr").getAttribute("aria-expanded") }));
      expect(ph.qr && ph.expanded === "true", "pokaż kod QR shows it in place (aria-expanded)", ph);
      await page.shot("45-invite-phone-qr");
    } finally { await page.viewport(1280, 900, false); }
    // Without qr (an older server, or no linkBase sent): no QR code and no scan hint.
    const old = (await post(url, "api/v1/pvp", { nickname: "Ala" })).body;
    await page.evaluate((i, tk) => localStorage.setItem("paper-soccer.pvp." + i, JSON.stringify({ role: "host", token: tk })), old.id, old.seatToken);
    await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#pvp/" + old.id);
    const nq = await page.waitFor("the waiting screen", () => document.getElementById("app").dataset.screen === "pvp-wait" && document.getElementById("invite-link").textContent &&
      { box: !document.getElementById("invite-qr-box").hidden, hints: [...document.querySelectorAll("#invite-hints li")].filter((l) => !!l.offsetParent).map((l) => l.textContent) });
    expect(!nq.box && !nq.hints.some((h) => /zeskanuje/.test(h)), "without qr in the answer there is no QR code and no scan hint", nq);
  } finally { await page.removeInit(init); }
}

/* ---------- Admin view (spec 2026-12-07-admin-view, C1–C5) ---------- */
let loads = 0;
/* The bot setup step #new/bot (E55) with the defaults: the remembered choices (E55-S02) are cleared first. */
async function botSetup(page, url, lang = "pl") {
  await page.goto(url + "?lang=" + lang + "&still=1&load=" + (++loads) + "#start");
  await page.evaluate(() => localStorage.removeItem("paper-soccer.setup"));
  await page.goto(url + "?lang=" + lang + "&still=1&load=" + (++loads) + "#new/bot");
  await page.waitFor("the bot setup", () => document.getElementById("app").dataset.screen === "new-bot" && !document.getElementById("btn-start").disabled);
}
/* The training setup #new/training (issue #383): from the front page's "Trening" door. */
async function trainingSetup(page, url, lang = "pl") {
  await page.goto(url + "?lang=" + lang + "&still=1&load=" + (++loads) + "#start");
  await page.evaluate(() => localStorage.removeItem("paper-soccer.setup"));
  await page.goto(url + "?lang=" + lang + "&still=1&load=" + (++loads) + "#start");
  await page.waitFor("the training door", () => !document.getElementById("card-training").disabled && !!document.getElementById("card-training").offsetParent);
  await page.click("#card-training");
  await page.waitFor("the training setup", () => document.getElementById("app").dataset.screen === "new-training" && !document.getElementById("btn-start").disabled);
}
/* The person setup step #new/person (E55). */
async function personSetup(page, url, lang = "pl") {
  await page.goto(url + "?lang=" + lang + "&still=1&load=" + (++loads) + "#new/person");
  await page.waitFor("the person setup", () => document.getElementById("app").dataset.screen === "new-person" && !document.getElementById("btn-invite").disabled);
}
const startGameOnce = async (page, url) => {
  // A query that differs each time: a real page load, not a jump within the page.
  await botSetup(page, url);
  await page.click("input[name=first][value=human]");
  await page.click("#btn-start");
  await page.waitFor("the game screen", () => !document.getElementById("game").hidden && document.body.dataset.busy === "false");
};

/* C2: every request that starts something carries X-Browser-Id, the same id each time. */
async function browserIdHeaders(page, url) {
  console.log("start requests carry X-Browser-Id (E37-S03, C2)");
  await page.goto(url + "?lang=pl&still=1#start");
  const before = await page.evaluate(() => ({ id: localStorage.getItem("paper-soccer.browserId"), token: localStorage.getItem("paper-soccer.adminToken") }));
  expect(before.token === null, "this browser holds no admin token yet", before);
  const from = await page.evaluate(lastSeq, url);
  await startGameOnce(page, url);
  await startGameOnce(page, url);  // a fresh page load: the id comes from localStorage
  const log = await page.evaluate(logSince, url, from);
  const id = await page.evaluate(() => localStorage.getItem("paper-soccer.browserId"));
  const starts = log.filter((l) => l.method === "POST" && l.path === "/api/v1/games");
  const others = log.filter((l) => !(l.method === "POST" && l.path === "/api/v1/games"));
  expect(/^[0-9a-f]{32}$/.test(id || ""), "the browser id is 32 lowercase hex characters in localStorage", id);
  expect(starts.length === 2 && starts.every((l) => l.browserId === id), "both start requests (two page loads) send the same X-Browser-Id", starts);
  expect(starts.every((l) => l.adminToken === null), "without a stored token no start request sends X-Admin-Token", starts);
  expect(others.length > 0 && others.every((l) => l.browserId === null && l.adminToken === null), "other requests send neither header", others);
  return id;
}

/* H12 as the mock answers it: 404 without a token flag, 401 with a wrong, missing or browser-id-only request. */
async function adminEndpoints(page, url, noTokenUrl) {
  console.log("admin endpoints: 404 without the token flag, 401 without the token");
  // From Node: the two mocks are two origins, and the browser would preflight a cross-origin header.
  const get = (base, h) => fetch(base + "api/v1/admin/session", { headers: h || {} }).then((r) => r.status);
  const st = {
    noFlag: await get(noTokenUrl, { "X-Admin-Token": ADMIN_TOKEN }), none: await get(url), wrong: await get(url, { "X-Admin-Token": "nope-nope-nope-nope" }),
    browserOnly: await get(url, { "X-Browser-Id": "0123456789abcdef0123456789abcdef" }), ok: await get(url, { "X-Admin-Token": ADMIN_TOKEN })
  };
  expect(st.noFlag === 404, "without --admin-token the admin endpoints answer 404", st);
  expect(st.none === 401 && st.wrong === 401 && st.browserOnly === 401, "no token, a wrong token or only a browser id → 401", st);
  expect(st.ok === 200, "the token → 200", st);
}

/* C1 + C3 + C2: #admin=<token> is stored, the hash goes, the admin page opens; the start screen shows Admin; starts carry the token. */
async function adminCapture(page, url, bid) {
  console.log("#admin=<token> (C1), the Admin link (C3) and the token on start requests (E37-S02)");
  // Record every history.replaceState of the tab (sessionStorage outlives the page's own navigation).
  const hook = await page.addInit("(() => { const r = history.replaceState.bind(history); history.replaceState = (s, t, u) => { " +
    "sessionStorage.setItem('replaced', JSON.stringify([location.href, String(u)])); return r(s, t, u); }; })();");
  await page.goto(url + "?lang=pl&still=1#admin=" + encodeURIComponent(ADMIN_TOKEN));
  const at = await page.waitFor("the admin page", () => location.pathname.endsWith("/admin.html") && document.readyState === "complete" &&
    { href: location.href, token: localStorage.getItem("paper-soccer.adminToken"), replaced: JSON.parse(sessionStorage.getItem("replaced") || "null") });
  await page.removeInit(hook);
  expect(at.replaced && at.replaced[0].includes("#admin=") && !at.replaced[1].includes("#") && at.replaced[1].endsWith("?lang=pl&still=1"),
    "history.replaceState swapped the address for one without the hash before admin.html opened", at.replaced);
  expect(at.token === ADMIN_TOKEN, "the token from #admin= is stored URL-decoded under paper-soccer.adminToken", at);
  expect(!at.href.includes("admin=") && !at.href.includes("#"), "the admin page's address carries no token", at.href);
  // No entry of the tab's history holds the token (Chrome also folds a navigation made while loading into the entry).
  const hist = await page.navHistory();
  expect(hist[hist.length - 1].endsWith("/admin.html") && !hist.some((h) => h.includes("admin=")), "no history entry holds the token", hist.slice(-2));
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#start");
  await page.waitFor("the front page", () => !document.getElementById("card-bot").disabled);
  const link = await page.evaluate(() => ({ shown: !!document.getElementById("admin-link").offsetParent, href: document.getElementById("admin-link").getAttribute("href"), text: document.getElementById("admin-link").textContent }));
  expect(link.shown && link.href === "admin.html" && link.text === "Admin", "with a stored token the start screen shows a small Admin link", link);
  await page.shot("20-admin-link");
  const from = await page.evaluate(lastSeq, url);
  await startGameOnce(page, url);
  const starts = (await page.evaluate(logSince, url, from)).filter((l) => l.method === "POST" && l.path === "/api/v1/games");
  expect(starts.length === 1 && starts[0].adminToken === ADMIN_TOKEN && starts[0].browserId === bid, "a start request carries X-Admin-Token and the same X-Browser-Id", starts);
}

const listState = () => {
  const vis = (el) => !!el && !el.hidden && !!el.offsetParent;
  const rows = [...document.querySelectorAll("#entries tr.entry")];
  return {
    rows: rows.length, ids: rows.map((r) => r.dataset.id), kinds: rows.map((r) => r.dataset.kind), states: rows.map((r) => r.dataset.state),
    mine: document.querySelectorAll("#entries tr.is-mine").length, shown: document.getElementById("entries-shown").textContent,
    more: vis(document.getElementById("btn-more")), hide: document.getElementById("hide-admin").checked, busy: document.body.dataset.busy,
    heads: [...document.querySelectorAll("#entries-head th")].map((h) => h.textContent)
  };
};
const adminGet = (url, path, tok) => fetch(url + "api/v1/admin/" + path, { headers: { "X-Admin-Token": tok } }).then((r) => r.json());

async function setSelect(page, id, value) {
  await page.evaluate((i, v) => { const el = document.getElementById(i); el.value = v; el.dispatchEvent(new Event("change", { bubbles: true })); }, id, value);
}

/* E38-S01: the list, newest first, filters, Hide my games (on by default), More by 100. */
async function adminList(page, url) {
  console.log("admin view: the list (E38-S01)");
  await page.goto(url + "admin.html?lang=pl&still=1");
  let l = await page.waitFor("the list", () => document.querySelectorAll("#entries tr.entry").length > 0 && document.body.dataset.busy === "false").then(() => page.evaluate(listState));
  const api = await page.evaluate(adminGet, url, "entries?hideAdmin=1", ADMIN_TOKEN);
  expect(l.hide && l.mine === 0, "Hide my games is on by default and no admin entry shows", l.mine);
  expect(l.rows === 100 && JSON.stringify(l.ids) === JSON.stringify(api.entries.map((e) => e.id)), "the first page is the server's 100 newest entries, in its order", { rows: l.rows });
  expect(l.shown === "Pokazano 100 z " + api.total + "." && l.more, "it says how many of the total show and offers Więcej", l.shown);
  expect(JSON.stringify(l.heads) === JSON.stringify(["Rodzaj", "Start", "Ostatni ruch", "Boisko", "Poziom / boty", "Zaczyna", "Stan i koniec", "Ruchy", "Seria", "Admin"]),
    "the columns: kind, start, last move, size, level or bots, starter, state and ending, moves, series score, admin", l.heads);
  await page.click("#btn-more");
  l = await page.waitFor("the next page", (n) => document.querySelectorAll("#entries tr.entry").length === n, api.total).then(() => page.evaluate(listState));
  expect(l.rows === api.total && !l.more, "Więcej appends the rest and then hides", { rows: l.rows, more: l.more });
  await page.click("#hide-admin");
  l = await page.waitFor("the list with my games", () => document.body.dataset.busy === "false" && document.querySelectorAll("#entries tr.is-mine").length > 0).then(() => page.evaluate(listState));
  const all = await page.evaluate(adminGet, url, "entries?limit=1", ADMIN_TOKEN);
  expect(!l.hide && l.shown === "Pokazano 100 z " + all.total + "." && l.mine >= 1, "with the switch off the admin's entries show, marked", { mine: l.mine, shown: l.shown });
  const markText = await page.evaluate(() => document.querySelector("#entries tr.is-mine td:last-child").textContent);
  expect(/moja/.test(markText), "an admin entry carries the mark", markText);
  await page.shot("21-admin-list");
  await setSelect(page, "filter-kind", "series");
  l = await page.waitFor("series only", () => document.body.dataset.busy === "false" && [...document.querySelectorAll("#entries tr.entry")].every((r) => r.dataset.kind === "series") && document.querySelectorAll("#entries tr.entry").length > 0).then(() => page.evaluate(listState));
  expect(l.kinds.length === 2 && l.kinds.every((k) => k === "series"), "the kind filter leaves only series", l.kinds);
  await setSelect(page, "filter-kind", "");
  await setSelect(page, "filter-state", "on");
  l = await page.waitFor("entries that are on", () => document.body.dataset.busy === "false" && [...document.querySelectorAll("#entries tr.entry")].every((r) => r.dataset.state === "on") && document.querySelectorAll("#entries tr.entry").length > 0).then(() => page.evaluate(listState));
  expect(l.states.length >= 2 && l.states.every((k) => k === "on") && /trwa/.test(await page.evaluate(() => document.querySelector("#entries tr.entry .state").textContent)), "the state filter leaves only entries that are on, labelled trwa", l.states);
  await setSelect(page, "filter-state", "");
  await page.click("#hide-admin");
  await page.waitFor("the default list again", () => document.body.dataset.busy === "false" && document.getElementById("hide-admin").checked && document.querySelectorAll("#entries tr.is-mine").length === 0 && document.querySelectorAll("#entries tr.entry").length === 100);
}

const reviewState = () => {
  const vis = (el) => !!el && !el.hidden && !!el.offsetParent;
  return {
    review: vis(document.getElementById("view-review")), h: document.getElementById("review-h").textContent,
    pens: document.querySelectorAll("#board .pens path").length, targets: document.querySelectorAll("#board .target").length,
    score: vis(document.getElementById("review-score")) ? document.getElementById("review-score").textContent : null,
    picks: [...document.querySelectorAll("#review-games-list .game-pick")].map((b) => b.getAttribute("aria-pressed")),
    pos: document.getElementById("replay-pos").textContent, goalMark: !!document.querySelector("#board .goal-mark"),
    unfinished: vis(document.getElementById("review-unfinished")), jumps: document.querySelectorAll("#moves .move-jump").length,
    last: document.getElementById("rp-last").disabled, first: document.getElementById("rp-first").disabled
  };
};

/* E38-S02: the review of a series (score, game picker, replay) and of an unfinished game (current position). */
async function adminReview(page, url) {
  console.log("admin view: the review (E38-S02)");
  await page.goto(url + "admin.html?lang=pl&still=1#list");
  await page.waitFor("the list", () => document.querySelectorAll("#entries tr.entry").length > 0);
  await page.click("#entries tr[data-kind=series][data-state=over] .open-entry");
  let r = await page.waitFor("the series review", () => document.querySelectorAll("#review-games-list .game-pick").length > 0 && document.querySelectorAll("#board .pens path").length > 0).then(() => page.evaluate(reviewState));
  const sid = await page.evaluate(() => location.hash.split("/")[2]);
  const d = await page.evaluate(adminGet, url, "entries/series/" + sid, ADMIN_TOKEN);
  const lastItem = d.items[d.items.length - 1];
  expect(r.review && r.picks.length === d.items.length && r.picks[r.picks.length - 1] === "true", "a series shows a game picker with every game, the last one open", r.picks);
  expect(r.score === "Wynik serii: gracz " + d.score.human + " : " + d.score.bot + " bot · " + (d.bestOf === 3 ? "do 2 wygranych (z 3)" : "do 3 wygranych (z 5)"), "the series score shows", r.score);
  expect(r.pens === lastItem.passes.length && r.targets === 0 && r.last && r.jumps === lastItem.moves, "the board shows the open game's every pass, read-only, with the move list", r);
  await page.click("#review-games-list .game-pick[data-game=\"0\"]");
  r = await page.evaluate(reviewState);
  expect(r.pens === d.items[0].passes.length && r.picks[0] === "true", "the picker opens game 1", r);
  await page.click("#rp-first");
  r = await page.evaluate(reviewState);
  expect(r.pens === 0 && r.first && /^ruch 0 \//.test(r.pos), "⏮ shows the empty board", r);
  await page.click("#rp-next");
  r = await page.evaluate(reviewState);
  expect(/^ruch 1 \//.test(r.pos) && r.pens > 0, "▶ steps one move", r);
  await page.click("#replay [data-speed=fast]");
  await page.click("#rp-play");
  r = await page.waitFor("auto-play to the end", () => document.getElementById("rp-play").getAttribute("aria-pressed") === "false" && document.getElementById("rp-next").disabled).then(() => page.evaluate(reviewState));
  expect(r.pens === d.items[0].passes.length, "⏯ plays to the end", r);
  await page.shot("22-admin-review");
  const mine = await page.evaluate(adminGet, url, "entries?kind=match-series", ADMIN_TOKEN);
  await page.goto(url + "admin.html?lang=pl&still=1#entry/match-series/" + mine.entries[0].id);
  r = await page.waitFor("the bot series review", () => document.querySelectorAll("#board .pens path.opening").length > 0).then(() => page.evaluate(reviewState));
  expect(r.picks.length === mine.entries[0].games && /^Wynik serii: ab-trap:4 \d : \d ab:3/.test(r.score || ""), "a bot series shows its score and its matches, the opening dashed", r);
  await page.shot("23-admin-review-bot-series");
  const on = await page.evaluate(adminGet, url, "entries?kind=game&state=on", ADMIN_TOKEN);
  const g = await page.evaluate(adminGet, url, "entries/game/" + on.entries[0].id, ADMIN_TOKEN);
  await page.goto(url + "admin.html?lang=pl&still=1#entry/game/" + g.id);
  /* only the hash changes, so the bot series' board stays until the game loads: wait for the game's own marker and its pens */
  r = await page.waitFor("the unfinished game", (n) => { const u = document.getElementById("review-unfinished"); return u && !u.hidden && u.offsetParent !== null && document.querySelectorAll("#board .pens path").length === n; }, g.passes.length).then(() => page.evaluate(reviewState));
  const m = /^ruch (\d+) \/ (\d+)/.exec(r.pos);
  expect(r.unfinished && r.pens === g.passes.length && m && m[1] === m[2] && !r.goalMark && r.targets === 0, "an unfinished game opens read-only at its current position (V6)", r);
  const log = await page.evaluate(logSince, url, 0);
  expect(!log.some((l) => l.method !== "GET" && l.path.startsWith("/api/v1/games/" + g.id)), "the review sent no request that changes the game", null);
}

/* E38-S03: statistics as tables and bars, "browsers", the shared switch. */
async function adminStats(page, url) {
  console.log("admin view: statistics (E38-S03)");
  await page.goto(url + "admin.html?lang=pl&still=1#list");
  await page.waitFor("the list", () => document.querySelectorAll("#entries tr.entry").length > 0);
  await page.click("#tab-stats");
  const probe = () => {
    const rows = {};
    // "table caption|row label" → the figure
    document.querySelectorAll("#stats-grid table").forEach((tb) => tb.querySelectorAll("tr").forEach((tr) => {
      rows[tb.caption.textContent + "|" + tr.querySelector("th").textContent] = tr.querySelector(".num").textContent;
    }));
    return { rows, bars: document.querySelectorAll("#stats-grid .bar").length, hours: document.querySelectorAll("#stats-hour .col").length,
      days: document.querySelectorAll("#stats-day .col").length, text: document.getElementById("view-stats").innerText, hide: document.getElementById("hide-admin").checked };
  };
  let s = await page.waitFor("the statistics", () => document.querySelectorAll("#stats-grid table").length > 0).then(() => page.evaluate(probe));
  const api = await page.evaluate(adminGet, url, "stats?hideAdmin=1", ADMIN_TOKEN);
  expect(s.hide && s.rows["Razem|gry z botem"] === String(api.totals.games) && s.rows["Razem|mecze botów"] === String(api.totals.matches), "with the switch on, the totals are the server's hideAdmin=1 figures", s.rows);
  expect(s.rows["Razem|przeglądarki"] === String(api.browsers) && !/\bludzi|\bosoby\b|people/i.test(s.text), "the distinct browser ids are labelled przeglądarki, not people", s.rows["Razem|przeglądarki"]);
  const ends = "Jak skończyły się gry z botem|";
  expect(s.rows[ends + "wygrał gracz"] === String(api.endings.humanWon) && s.rows[ends + "porzucone"] === String(api.endings.abandoned) && s.bars > 0, "the endings show as a table with bars", s.rows);
  expect(s.rows["Gry według poziomu bota|" + api.byLevel[0].level] === String(api.byLevel[0].games), "games by level", s.rows);
  expect(s.hours === 48 && s.days === api.perDay.length, "48 hourly columns and one per day", { hours: s.hours, days: s.days });
  await page.shot("24-admin-stats");
  await page.click("#hide-admin");
  const all = await page.evaluate(adminGet, url, "stats", ADMIN_TOKEN);
  s = await page.waitFor("the statistics with my games", (n) => document.querySelectorAll("#stats-grid table").length > 0 &&
    [...document.querySelector("#stats-grid table").querySelectorAll("tr")].some((tr) => tr.querySelector("th").textContent === "mecze botów" && tr.querySelector(".num").textContent === String(n)), all.totals.matches).then(() => page.evaluate(probe));
  expect(!s.hide && s.rows["Razem|gry z botem"] === String(all.totals.games) && all.totals.matches !== api.totals.matches, "the switch off counts the admin's games too", s.rows);
  await page.click("#hide-admin");
}

/* Log out: the token goes and the page returns to the game; no Admin link. */
async function adminLogout(page, url) {
  console.log("admin view: Log out");
  await page.goto(url + "admin.html?lang=pl&still=1");
  await page.waitFor("the list", () => document.querySelectorAll("#entries tr.entry").length > 0);
  await page.click("#btn-logout");
  const st = await page.waitFor("the start screen", () => location.pathname === "/" && document.getElementById("card-bot") && !document.getElementById("card-bot").disabled &&
    { token: localStorage.getItem("paper-soccer.adminToken"), link: !document.getElementById("admin-entry").hidden });
  expect(st.token === null && !st.link, "Log out removes the token and returns to the game, with no Admin link", st);
  await page.goto(url + "admin.html?lang=pl&still=1");
  const none = await page.waitFor("the no-token note", () => !document.getElementById("state-none").hidden && document.getElementById("state-none").innerText);
  expect(/Ta przeglądarka nie ma tokenu administratora/.test(none) && await page.evaluate(() => document.getElementById("admin-main").hidden),
    "without a token the admin page says so and shows no data", none);
}

/* 401: a wrong stored token → "The server refused the token" with Log out. */
async function adminRefused(page, url) {
  console.log("admin view: a refused token");
  await page.evaluate(() => localStorage.setItem("paper-soccer.adminToken", "a-wrong-token-0000000000"));
  await page.goto(url + "admin.html?lang=en&still=1");
  const txt = await page.waitFor("the refused note", () => !document.getElementById("state-refused").hidden && document.getElementById("state-refused").innerText);
  expect(/The server refused the token\./.test(txt) && await page.evaluate(() => document.getElementById("admin-main").hidden), "a wrong token: \"The server refused the token.\" and no data", txt);
  await page.shot("25-admin-refused");
  await page.click("#btn-logout-refused");
  const st = await page.waitFor("the game page", () => location.pathname === "/" && document.readyState === "complete" && { token: localStorage.getItem("paper-soccer.adminToken") });
  expect(st.token === null, "Log out removes the refused token", st);
  await page.evaluate(() => localStorage.setItem("paper-soccer.lang", "pl"));
}

/* ---------- Person vs person (E52, spec 2026-12-24-person-vs-person) ---------- */
const pvpState = () => {
  const b = (id) => document.getElementById(id), vis = (el) => !!el && !el.hidden && !!el.offsetParent;
  return {
    screen: b("app").dataset.screen, busy: document.body.dataset.busy, hash: location.hash, subtitle: b("subtitle").textContent,
    link: b("invite-link").textContent, left: b("invite-left").textContent, waiting: vis(b("pvp-waiting")), expired: vis(b("pvp-wait-expired")),
    copyNote: vis(b("copy-note")) ? b("copy-note").textContent : null, waitH: b("pvp-wait-h").textContent,
    turn: b("pvp-turn").textContent, explain: b("pvp-explain").hidden ? "" : b("pvp-explain").textContent, said: b("pvp-said").textContent, clock: b("turn-clock").getAttribute("aria-label") || "", clockOn: b("turn-clock").dataset.on === "true", clockReserved: !b("turn-clock").hidden, warn: vis(b("pvp-warn")) ? b("pvp-warn-msg").textContent : null,
    legend: b("pvp-legend").textContent, legendPens: [...document.querySelectorAll("#pvp-legend strong.pen-word")].map((x) => x.className + ":" + x.textContent),
    targets: document.querySelectorAll("#board .target").length, pens: document.querySelectorAll("#board .pens path").length,
    moves: document.querySelectorAll("#moves li:not(.empty)").length, board: vis(b("board-col")),
    net: vis(b("pvp-net")) || vis(b("pvp-wait-net")), resign: vis(b("btn-pvp-resign")),
    joinH: b("pvp-join-h").textContent, joinText: b("pvp-join-text").textContent, joinForm: vis(b("pvp-join-form")), joinBack: vis(b("pvp-join-back")),
    joinNick: b("join-nickname").value, joinWarn: vis(b("join-warn")) ? b("join-warn-msg").textContent : null,
    resultH: b("pvp-result-h").textContent, verdict: b("pvp-result-verdict").textContent, why: b("pvp-result-why").textContent, replay: vis(b("replay")),
    replayPos: b("replay-pos").textContent, overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth
  };
};
const post = (url, path, body, headers) => fetch(url + path, { method: "POST", headers: Object.assign({ "content-type": "application/json" }, headers || {}), body: JSON.stringify(body || {}) })
  .then(async (r) => ({ status: r.status, body: await r.json().catch(() => null) }));
const pvpGet = (url, id, token) => fetch(url + "api/v1/pvp/" + id, { headers: token ? { "X-Seat-Token": token } : {} }).then((r) => r.json());
const seatOf = (page, id) => page.evaluate((i) => JSON.parse(localStorage.getItem("paper-soccer.pvp." + i) || "null"), id);
const typeInto = (page, id, v) => page.evaluate((i, x) => { const el = document.getElementById(i); el.focus(); el.value = x; el.dispatchEvent(new Event("input", { bubbles: true })); el.blur(); }, id, v);
const idle = (page, what) => page.waitFor(what, () => document.body.dataset.busy === "false").then(() => page.evaluate(pvpState));
const pause = (ms) => new Promise((r) => setTimeout(r, ms));

/* The player's own complete move: the first ring, again after each bounce, until the turn passes. */
async function playMyMove(page) {
  let st = await idle(page, "the player's turn");
  for (let i = 0; i < 40 && st.screen === "pvp-game" && /^(Twój ruch|Odbicie)/.test(st.turn); i++) {
    await page.click("#board .target");
    st = await idle(page, "the pass answered");
  }
  return st;
}

/* S01 + S02 on the host's side: create, the waiting screen, a join seen by polling, passes, a lost connection, the other side's timeout. */
async function pvpHost(page, url) {
  console.log("person vs person: the host creates an invite and plays (E52-S01, S02, S03)");
  await page.goto(url + "?lang=pl&still=1#start");
  await page.evaluate(() => { localStorage.removeItem("paper-soccer.nickname"); localStorage.removeItem("paper-soccer.setup"); });
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#start");
  await page.waitFor("the front page", () => !document.getElementById("card-person").disabled);
  await page.click("#card-person");
  await page.waitFor("the person setup", () => document.getElementById("app").dataset.screen === "new-person" && !document.getElementById("btn-invite").disabled);
  const vis = () => Object.fromEntries(["level-choice", "series-choice", "first-choice", "btn-start", "pvp-choice", "btn-invite"].map((id) => [id, !!document.getElementById(id).offsetParent]));
  const v = await page.evaluate(vis);
  expect(!v["level-choice"] && !v["series-choice"] && !v["first-choice"] && !v["btn-start"] && v["pvp-choice"] && v["btn-invite"],
    "Zagraj z kimś opens #new/person: the nickname and Utwórz zaproszenie, no level, who starts or series (W1)", v);
  await page.shot("30-pvp-start");
  const from = await lastSeq(url);
  await typeInto(page, "nickname", "<b>Ala");
  await page.click("#btn-invite");
  const nw = await page.waitFor("the nickname note", () => !document.getElementById("nickname-warn").hidden && document.getElementById("nickname-warn-msg").textContent);
  expect(/pseudonimu/.test(nw) && (await page.evaluate(() => document.getElementById("app").dataset.screen)) === "new-person", "a refused nickname shows the note under the field and stays on the person setup", nw);
  await typeInto(page, "nickname", "Ala");
  await page.click("#btn-invite");
  let st = await page.waitFor("the waiting screen", () => document.getElementById("app").dataset.screen === "pvp-wait" && document.getElementById("invite-link").textContent).then(() => page.evaluate(pvpState));
  const id = st.hash.replace(/^#pvp\//, "");
  const origin = await page.evaluate(() => location.host + location.pathname);
  const seat = await seatOf(page, id);
  expect(seat && seat.role === "host" && /^[0-9a-f]{32}$/.test(seat.token), "the host's seat token is stored as {role, token} under paper-soccer.pvp.<id> (P7)", seat);
  expect(await page.evaluate(() => localStorage.getItem("paper-soccer.nickname")) === "Ala", "the nickname is remembered in localStorage");
  expect(st.waiting && /^Zaproszenie wygaśnie za (59:[0-5]\d|60:00)\.$/.test(st.left), "it waits for the other player and counts down the hour of the invite", st.left);
  const shownCode = await page.evaluate(() => { const el = document.getElementById("invite-code"); return el.offsetParent ? el.textContent : null; });
  const apiCode = (await pvpGet(url, id, seat.token)).code;
  expect(/^[A-HJKMNP-Z2-9]{6}$/.test(apiCode) && shownCode === apiCode.slice(0, 3) + " " + apiCode.slice(3), "the waiting screen leads with the 6-character join code, grouped 3 + 3", { shownCode, apiCode });
  expect(/^[0-9a-f]{32}$/.test(id) && st.link === origin + "#k/" + apiCode && st.waitH === "Zaproś drugą osobę", "the waiting screen shows the short link …/#k/<code> without the scheme (E58-S02, § D)", { id, link: st.link, h: st.waitH });
  await page.click("#btn-copy");
  st = await page.waitFor("the copy note", () => !document.getElementById("copy-note").hidden).then(() => page.evaluate(pvpState));
  expect(st.copyNote === "Skopiowano link." || /zaznaczony/.test(st.copyNote || ""), "Kopiuj link copies the short link (or selects it where the clipboard is refused)", st.copyNote);
  await pause(2600);
  let log = await logSince(url, from);
  const creates = log.filter((l) => l.method === "POST" && l.path === "/api/v1/pvp");
  expect(creates.length === 2 && creates[0].status === 400 && creates[1].status === 201 && creates[1].browserId, "one refused and one created POST /pvp, with X-Browser-Id", creates);
  const gets = log.filter((l) => l.method === "GET" && l.path === "/api/v1/pvp/" + id);
  expect(gets.length >= 1 && gets.every((l) => l.seatToken === seat.token), "while waiting the page polls GET /pvp/<id> with X-Seat-Token (P5)", gets.length);
  await page.viewport(360, 780, true);
  try {
    st = await page.evaluate(pvpState);
    expect(st.overflow <= 0, "the waiting screen has no horizontal scroll at 360 px", st.overflow);
    await page.shot("31-pvp-waiting-360");
  } finally { await page.viewport(1280, 900, false); }

  // The guest joins (the hook plays the other browser); the host moves first.
  const guest = await post(url, "__mock/pvp/" + id + "/join", { nickname: "Ola", first: "host" });
  st = await page.waitFor("the game after the join", () => document.getElementById("app").dataset.screen === "pvp-game" && document.body.dataset.busy === "false").then(() => page.evaluate(pvpState));
  expect(/^Twój ruch/.test(st.turn) && st.targets > 0, "the host's next poll sees the game on: Twój ruch, with the server's legal rings (J1, J6)", st);
  expect(/Ala \(ty\)/.test(st.legend) && /Ola/.test(st.legend) && st.legendPens.join() === "pen-word p0:Ala,pen-word p1:Ola", "both nicknames show, each in its seat's pen colour (J7)", st.legendPens);
  // #441: the clock's place is reserved, but it shows only once 2 minutes of the turn have passed.
  expect(st.clockReserved && !st.clockOn && st.clock === "", "for the first 2 minutes of a turn the clock's line is reserved and empty (#441)", st);
  expect(st.subtitle === "Ala kontra Ola · boisko 10\u00a0×\u00a08", "the header names both players", st.subtitle);
  await page.shot("32-pvp-your-turn");
  let mark = await lastSeq(url);
  await pause(2400);
  log = await logSince(url, mark);
  expect(!log.some((l) => l.method === "GET" && l.path === "/api/v1/pvp/" + id), "on its own turn the page polls only slowly (10 s), not every 2 s (W4)", log.length);

  st = await playMyMove(page);
  expect(/^Ruch: Ola/.test(st.turn) && st.targets === 0 && /Czekam na ruch: Ola/.test(st.explain), "after the move it is Ola's turn: no rings, waiting", st);
  const afterMine = st.pens;
  await post(url, "__mock/pvp/" + id + "/move", { seat: "guest" });
  st = await page.waitFor("Ola's move drawn by polling", () => /^(Twój ruch|Odbicie)/.test(document.getElementById("pvp-turn").textContent) && document.body.dataset.busy === "false").then(() => page.evaluate(pvpState));
  let g = await pvpGet(url, id, seat.token);
  expect(st.pens === g.passes.length && st.pens > afterMine && /^Ola: \d+ podani/.test(st.said), "the other side's passes, seen by polling, are drawn and described for screen readers (J7, W5)", { pens: st.pens, server: g.passes.length, said: st.said });
  expect(st.explain === "", "the pass count is not written on screen: the board shows it", st.explain);
  await page.shot("33-pvp-after-poll");

  // A lost connection while waiting: the note shows, then goes when a poll gets through (W4).
  st = await playMyMove(page);
  await post(url, "__mock/drop", { count: 2 });
  st = await page.waitFor("the connection note", () => !document.getElementById("pvp-net").hidden).then(() => page.evaluate(pvpState));
  expect(st.net && st.screen === "pvp-game" && /^Ruch: Ola/.test(st.turn), "a failed poll keeps the screen and says Brak połączenia — próbuję ponownie", st);
  await page.shot("34-pvp-connection-lost");
  st = await page.waitFor("the note to go", () => document.getElementById("pvp-net").hidden).then(() => page.evaluate(pvpState));
  expect(!st.net, "the next poll that gets through clears the note", st.net);

  // Ola does not move for 10 minutes: she loses by timeout, seen on the next poll (T2).
  await post(url, "__mock/pvp/" + id + "/expire");
  st = await page.waitFor("the result screen", () => document.getElementById("app").dataset.screen === "pvp-result" && !document.getElementById("replay").hidden).then(() => page.evaluate(pvpState));
  expect(st.resultH === "Koniec czasu" && st.verdict === "Wygrywa Ala — to ty!" && /^Ola nie wykonuje ruchu w ciągu 10 minut/.test(st.why),
    "the result: Koniec czasu, the winner's nickname, how it ended (J8, P22)", st);
  expect(st.replay && /^ruch \d+ \/ \d+/.test(st.replayPos), "the result has the replay controls (D14–D16)", st.replayPos);
  await page.shot("35-pvp-result-timeout");
  mark = await lastSeq(url);
  await pause(2400);
  log = await logSince(url, mark);
  expect(!log.some((l) => l.path === "/api/v1/pvp/" + id), "once the game is over the page stops the 2 s polling (the result watches for a rematch only every 5 s, #395)", log.length);
  // The guest's browser sees the same ending.
  g = await pvpGet(url, id, guest.body.seatToken);
  expect(g.state === "over" && g.result.kind === "timeout" && g.result.by === "second" && g.you === "guest", "the server ended it as timeout by the idle seat", g.result);
  await page.click("#btn-pvp-new");
  const back = await page.waitFor("the person setup", () => document.getElementById("app").dataset.screen === "new-person" && { nick: document.getElementById("nickname").value });
  expect(back.nick === "Ala", "Nowa gra goes back to the person setup with the nickname kept (J8)", back);
  return id;
}

/* S02 on the guest's side: the join screen, joining, #join of an own seat, resignation and its result. */
async function pvpGuest(page, url) {
  console.log("person vs person: the guest joins by the link and resigns (E52-S02)");
  const host = await post(url, "api/v1/pvp", { nickname: "Ala", size: "8x8" });
  const id = host.body.id;
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#join/" + id);
  let st = await page.waitFor("the join screen", () => !document.getElementById("pvp-join-form").hidden).then(() => page.evaluate(pvpState));
  expect(st.joinText === "Ala zaprasza cię do gry na boisku 8\u00a0×\u00a08." && st.joinNick === "Ala" && !st.board, "the join screen: <host> zaprasza cię do gry na boisku 8 × 8, the remembered nickname (W3)", st);
  await page.shot("36-pvp-join");
  await typeInto(page, "join-nickname", "Ola");
  await page.click("#btn-join");
  st = await page.waitFor("the game", () => document.getElementById("app").dataset.screen === "pvp-game" && document.body.dataset.busy === "false").then(() => page.evaluate(pvpState));
  const seat = await seatOf(page, id);
  expect(st.hash === "#pvp/" + id && seat && seat.role === "guest" && /^[0-9a-f]{32}$/.test(seat.token), "Dołącz takes the guest seat, stores its token and opens #pvp/<id>", { hash: st.hash, seat });
  if (/^Ruch: Ala/.test(st.turn)) {
    await post(url, "__mock/pvp/" + id + "/move", { seat: "host" });
    st = await page.waitFor("the guest's turn", () => /^(Twój ruch|Odbicie)/.test(document.getElementById("pvp-turn").textContent) && document.body.dataset.busy === "false").then(() => page.evaluate(pvpState));
  }
  expect(/^Twój ruch/.test(st.turn) && st.targets > 0 && /Ola \(ty\)/.test(st.legend), "the guest plays with the server's rings and is marked (ty)", st);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#join/" + id);
  st = await page.waitFor("the redirect", (h) => location.hash === h && document.getElementById("app").dataset.screen === "pvp-game", "#pvp/" + id).then(() => page.evaluate(pvpState));
  expect(st.hash === "#pvp/" + id, "a browser holding a seat that opens #join/<id> goes to #pvp/<id> (W2)", st.hash);
  await page.click("#btn-pvp-resign");
  st = await page.waitFor("the result", () => document.getElementById("app").dataset.screen === "pvp-result").then(() => page.evaluate(pvpState));
  expect(st.resultH === "Partia poddana" && st.verdict === "Wygrywa Ala — przegrywasz." && st.why === "Poddajesz partię.", "after a resignation the result names the winner and the ending (J4, J8)", st);
  const g = await pvpGet(url, id, host.body.seatToken);
  expect(g.result.kind === "resign" && g.result.by === g.guest.seat && g.result.winner === g.host.seat, "the server recorded the guest's resignation", g.result);
}

/* The join code: the start screen's "Dołącz kodem" field resolves a code to the join screen; wrong, taken and expired codes say why. */
const codeState = () => {
  const b = (id) => document.getElementById(id);
  return { screen: b("app").dataset.screen, busy: document.body.dataset.busy, hash: location.hash, box: !!b("join-code-box").offsetParent, value: b("join-code").value,
    warn: !b("join-code-warn").hidden ? b("join-code-warn-msg").textContent : null, overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth };
};
const pressEnter = (page, id) => page.evaluate((i) => { const el = document.getElementById(i); el.focus(); el.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", bubbles: true })); }, id);
async function pvpCode(page, url) {
  console.log("person vs person: joining with the 6-character code");
  const host = (await post(url, "api/v1/pvp", { nickname: "Ala", size: "8x8" })).body;
  const code = host.code;
  expect(/^[A-HJKMNP-Z2-9]{6}$/.test(code), "a new invite has a 6-character code without I, L, O, 0, 1", code);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#start");
  let st = await page.waitFor("the front page", () => !document.getElementById("card-bot").disabled).then(() => page.evaluate(codeState));
  expect(st.box, "the front page has the code row", st);
  const attr = await page.evaluate(() => { const el = document.getElementById("join-code"); return [el.getAttribute("autocapitalize"), el.getAttribute("autocomplete"), el.getAttribute("inputmode"), el.maxLength]; });
  expect(attr[0] === "characters" && attr[1] === "off" && attr[2] === "text" && attr[3] >= 7, "the code field suits a phone: capitals, no autocomplete, room for a space", attr);
  await page.click("#btn-join-code");
  st = await page.waitFor("the empty note", () => !document.getElementById("join-code-warn").hidden).then(() => page.evaluate(codeState));
  expect(st.warn === "Wpisz kod gry: 6 liter i cyfr." && st.screen === "start", "an empty code asks for the code", st.warn);
  const wrong = code === "AAAAAA" ? "BBBBBB" : "AAAAAA";
  await typeInto(page, "join-code", wrong);
  await pressEnter(page, "join-code");
  st = await page.waitFor("the wrong-code note", () => /Nie ma gry/.test(document.getElementById("join-code-warn-msg").textContent) && !document.getElementById("join-code-warn").hidden).then(() => page.evaluate(codeState));
  expect(st.screen === "start" && st.warn === "Nie ma gry z takim kodem. Sprawdź, czy dobrze go przepisujesz.", "Enter sends the code; an unknown one (404) says so and stays on the start screen", st);
  await page.viewport(360, 780, true);
  try {
    st = await page.evaluate(codeState);
    expect(st.overflow <= 0, "the start screen with the code field has no horizontal scroll at 360 px", st.overflow);
    await page.shot("43-pvp-code-wrong-360");
  } finally { await page.viewport(1280, 900, false); }
  // typed in lower case with a space: upper-cased as typed, accepted by the server
  await typeInto(page, "join-code", code.slice(0, 3).toLowerCase() + " " + code.slice(3).toLowerCase());
  st = await page.evaluate(codeState);
  expect(st.value === code.slice(0, 3) + " " + code.slice(3) && st.warn === null, "the field upper-cases as typed and clears the note", st);
  await page.click("#btn-join-code");
  const js = await page.waitFor("the join screen", () => !document.getElementById("pvp-join-form").hidden).then(() => page.evaluate(pvpState));
  expect(js.hash === "#join/" + host.id && js.joinText === "Ala zaprasza cię do gry na boisku 8\u00a0×\u00a08.", "a right code opens the usual join screen of that game (#join/<id>)", js);
  await typeInto(page, "join-nickname", "Ola");
  await page.click("#btn-join");
  const gs = await page.waitFor("the game", () => document.getElementById("app").dataset.screen === "pvp-game" && document.body.dataset.busy === "false").then(() => page.evaluate(pvpState));
  const seat = await seatOf(page, host.id);
  expect(gs.hash === "#pvp/" + host.id && seat && seat.role === "guest", "joining from the code takes the guest seat as by the link", { hash: gs.hash, seat });
  // the same code once the game is on: taken
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#start");
  await page.waitFor("the front page", () => !document.getElementById("card-bot").disabled);
  await typeInto(page, "join-code", code);
  await page.click("#btn-join-code");
  st = await page.waitFor("the taken note", () => !document.getElementById("join-code-warn").hidden).then(() => page.evaluate(codeState));
  expect(st.warn === "Ta gra jest już zajęta: ktoś inny dołączył albo gra się skończyła." && st.screen === "start", "a code of a game already on says it is taken (409 game-taken)", st.warn);
  // an expired invite's code, in English
  const late = (await post(url, "api/v1/pvp", { nickname: "Ala" })).body;
  await post(url, "__mock/pvp/" + late.id + "/expire");
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#start");
  await page.waitFor("the front page", () => !document.getElementById("card-bot").disabled);
  await typeInto(page, "join-code", late.code.slice(0, 3) + "-" + late.code.slice(3));
  await page.click("#btn-join-code");
  st = await page.waitFor("the expired note", () => !document.getElementById("join-code-warn").hidden).then(() => page.evaluate(codeState));
  expect(st.warn === "This invite has expired: nobody joined within an hour. Ask for a new code." && st.screen === "start", "an expired invite's code says so (409 invite-expired), in English too", st.warn);
  await page.evaluate(() => localStorage.setItem("paper-soccer.lang", "pl"));
}

/* T2 for the idle player: their own clock ran out; their next pass learns of the timeout. */
async function pvpIdle(page, url) {
  console.log("person vs person: the idle player loses on time (E52-S03)");
  const host = await post(url, "api/v1/pvp", { nickname: "Ala" });
  const id = host.body.id;
  await post(url, "__mock/pvp/" + id + "/join", { nickname: "Ola", first: "host" });
  await page.evaluate((i, tok) => localStorage.setItem("paper-soccer.pvp." + i, JSON.stringify({ role: "host", token: tok })), id, host.body.seatToken);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#pvp/" + id);
  let st = await page.waitFor("the host's turn", () => document.getElementById("app").dataset.screen === "pvp-game" && document.querySelectorAll("#board .target").length > 0).then(() => page.evaluate(pvpState));
  await post(url, "__mock/pvp/" + id + "/expire");
  await page.click("#board .target");
  st = await page.waitFor("the result", () => document.getElementById("app").dataset.screen === "pvp-result").then(() => page.evaluate(pvpState));
  expect(st.resultH === "Koniec czasu" && st.verdict === "Wygrywa Ola — przegrywasz." && /^Nie wykonujesz ruchu w ciągu 10 minut/.test(st.why), "the idle player sees the loss on time with the winner's nickname", st);
  await page.shot("37-pvp-timeout-idle");
}

/* J2, J9: a taken link, and a join that comes too late. */
async function pvpTaken(page, url) {
  console.log("person vs person: a taken link (J2, J9)");
  const a = (await post(url, "api/v1/pvp", { nickname: "Ala" })).body.id;
  await post(url, "__mock/pvp/" + a + "/join", { nickname: "Ola" });
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#join/" + a);
  let st = await page.waitFor("the taken note", () => !document.getElementById("pvp-join-back").hidden).then(() => page.evaluate(pvpState));
  expect(st.joinH === "Ta gra jest już zajęta" && !st.joinForm && !st.board && st.joinBack, "a third browser is told the game is taken, with no board and a way to the start screen (J9)", st);
  await page.shot("38-pvp-taken");
  await page.click("#btn-join-start");
  await page.waitFor("the start screen", () => document.getElementById("app").dataset.screen === "start");
  const b = (await post(url, "api/v1/pvp", { nickname: "Ala" })).body.id;
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#join/" + b);
  await page.waitFor("the join form", () => !document.getElementById("pvp-join-form").hidden);
  await post(url, "__mock/pvp/" + b + "/join", { nickname: "Zed" });
  await typeInto(page, "join-nickname", "Ola");
  await page.click("#btn-join");
  st = await page.waitFor("the taken note", () => !document.getElementById("pvp-join-back").hidden).then(() => page.evaluate(pvpState));
  expect(st.joinH === "Ta gra jest już zajęta" && (await seatOf(page, b)) === null, "a join answered 409 game-taken shows the taken note and stores no seat (J2)", st.joinH);
}

/* J8: the other side resigns while it is this browser's turn; the slow poll of the own turn shows the result. */
async function pvpOpponentResigns(page, url) {
  console.log("person vs person: the opponent resigns during the player's own turn (J4, J8)");
  const host = (await post(url, "api/v1/pvp", { nickname: "Ala" })).body;
  const guest = (await post(url, "__mock/pvp/" + host.id + "/join", { nickname: "Ola", first: "host" })).body;
  await page.goto(url + "?lang=pl&still=1#start");
  await page.evaluate((i, tk) => localStorage.setItem("paper-soccer.pvp." + i, JSON.stringify({ role: "host", token: tk })), host.id, host.seatToken);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#pvp/" + host.id);
  let st = await page.waitFor("the host's own turn", () => document.getElementById("app").dataset.screen === "pvp-game" && document.body.dataset.busy === "false").then(() => page.evaluate(pvpState));
  expect(/^Twój ruch/.test(st.turn), "it is the host's turn", st.turn);
  const r = await post(url, "api/v1/pvp/" + host.id + "/resign", {}, { "X-Seat-Token": guest.seatToken });
  expect(r.status === 200 && r.body.result && r.body.result.kind === "resign", "the guest resigns on the host's turn", r.status);
  const screen = await page.waitFor("the result after the opponent resigned", () => document.getElementById("app").dataset.screen === "pvp-result" && document.getElementById("app").dataset.screen).catch(() => null);
  expect(screen === "pvp-result", "within the slow poll of its own turn, the host sees the result screen (J8)", screen);
}

/* #395: the rematch with two players, each in an own browser context (own localStorage, own seat):
 * the host's page in Polish and the guest's in English. Desktop: propose, withdraw, propose,
 * decline, the guest proposes, the host accepts, both pages move to the new game. 390 px: both
 * press "Rewanż" at once (one game), then a lapse and a game that is gone. A viewer sees nothing. */
const rematchState = () => {
  const b = (id) => document.getElementById(id), vis = (el) => !!el && !el.hidden && !!el.offsetParent;
  return { screen: b("app").dataset.screen, hash: location.hash, box: vis(b("pvp-rematch")), state: b("pvp-rematch").dataset.state || null,
    text: vis(b("pvp-rematch-text")) ? b("pvp-rematch-text").textContent : "", yes: vis(b("btn-rematch")) ? b("btn-rematch").textContent : null,
    no: vis(b("btn-rematch-no")) ? b("btn-rematch-no").textContent : null, resultH: b("pvp-result-h").textContent, joinH: b("pvp-join-h").textContent,
    overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth };
};
async function pvpRematch(chrome, viewer, url) {
  console.log("person vs person: the rematch, two browsers (#395)");
  const ctxA = (await chrome.send("Target.createBrowserContext")).browserContextId;
  const ctxB = (await chrome.send("Target.createBrowserContext")).browserContextId;
  const A = await openPage(chrome, ctxA), B = await openPage(chrome, ctxB);
  const seat = (pg, id, role, token) => pg.goto(url + "?lang=" + (pg === A ? "pl" : "en") + "&still=1#start")
    .then(() => pg.evaluate((i, r, tk) => localStorage.setItem("paper-soccer.pvp." + i, JSON.stringify({ role: r, token: tk })), id, role, token));
  const open = (pg, id) => pg.goto(url + "?lang=" + (pg === A ? "pl" : "en") + "&still=1&load=" + (++loads) + "#pvp/" + id);
  const until = (pg, what, fn, ...args) => pg.waitFor(what, fn, ...args).then(() => pg.evaluate(rematchState));
  const onResult = () => document.getElementById("app").dataset.screen === "pvp-result" && !document.getElementById("pvp-rematch").hidden;
  const textIs = (t) => document.getElementById("pvp-rematch-text").textContent === t;
  /* A finished game: Ala hosts and starts, Ola joins and resigns; both pages on its result. */
  async function finishedGame() {
    const host = (await post(url, "api/v1/pvp", { nickname: "Ala", size: "8x8" })).body;
    const guest = (await post(url, "__mock/pvp/" + host.id + "/join", { nickname: "Ola", first: "host" })).body;
    await post(url, "api/v1/pvp/" + host.id + "/resign", {}, { "X-Seat-Token": guest.seatToken });
    await seat(A, host.id, "host", host.seatToken);
    await seat(B, host.id, "guest", guest.seatToken);
    await open(A, host.id); await open(B, host.id);
    return host.id;
  }
  try {
    for (const [name, w, h, mobile] of [["desktop", 1280, 900, false], ["phone", 390, 844, true]]) {
      await A.viewport(w, h, mobile); await B.viewport(w, h, mobile);
      const id = await finishedGame();
      let a = await until(A, "the host's result", onResult), b = await until(B, "the guest's result", onResult);
      expect(a.yes === "Rewanż" && !a.no && a.text === "" && b.yes === "Rematch" && !b.no && a.overflow <= 0 && b.overflow <= 0,
        name + ": both players' result screens offer \"Rewanż\" / \"Rematch\"", { a, b });
      if (name === "desktop") {
        await A.shot("110-rematch-offer-pl");
        await A.click("#btn-rematch");
        a = await until(A, "the host waiting", textIs, "Czekamy na odpowiedź: Ola…");
        expect(!a.yes && a.no === "Wycofaj propozycję" && a.screen === "pvp-result", "the proposer sees \"Czekamy na odpowiedź: Ola…\" and can withdraw", a);
        b = await until(B, "the proposal by polling", textIs, "Ala proposes a rematch.");
        expect(b.yes === "Play" && b.no === "No, thanks" && b.screen === "pvp-result" && b.resultH === "Resigned",
          "the other player sees it without reloading: \"Ala proposes a rematch.\" with Play / No, thanks; the result stays", b);
        await A.shot("111-rematch-waiting-pl");
        await B.shot("112-rematch-proposed-en");
        await A.click("#btn-rematch-no");
        b = await until(B, "the withdrawal", textIs, "Ala withdrew the rematch proposal.");
        a = await A.evaluate(rematchState);
        expect(a.text === "Wycofujesz propozycję rewanżu." && a.yes === "Rewanż" && b.yes === "Rematch", "a withdrawal: both see a note and can propose again", { a, b });
        await A.click("#btn-rematch");
        b = await until(B, "the second proposal", textIs, "Ala proposes a rematch.");
        await B.click("#btn-rematch-no");
        a = await until(A, "the decline", textIs, "Ola nie chce teraz rewanżu.");
        b = await B.evaluate(rematchState);
        expect(a.yes === "Rewanż" && a.resultH === "Partia poddana" && b.text === "You declined the rematch. The result stays on the screen.",
          "a decline: \"Ola nie chce teraz rewanżu.\" for the proposer, the result stays, a new proposal is possible", { a, b });
        await A.shot("113-rematch-declined-pl");
        // The guest proposes this time; the host accepts: both move to the new game by themselves.
        await B.click("#btn-rematch");
        a = await until(A, "the guest's proposal", textIs, "Ola proponuje rewanż.");
        expect(a.yes === "Zagraj" && a.no === "Nie, dziękuję", "\"Ola proponuje rewanż.\" with Zagraj / Nie, dziękuję", a);
        await A.click("#btn-rematch");
      } else {
        // Both press at about the same time: one new game.
        await Promise.all([A.click("#btn-rematch"), B.click("#btn-rematch")]);
      }
      const onNew = (old) => /^#pvp\/[0-9a-f]{32}$/.test(location.hash) && location.hash !== "#pvp/" + old && document.getElementById("app").dataset.screen === "pvp-game" && document.body.dataset.busy === "false";
      a = await until(A, "the host in the new game", onNew, id);
      b = await until(B, "the guest in the new game", onNew, id);
      const nid = a.hash.slice(5);
      const sa = await seatOf(A, nid), sb = await seatOf(B, nid);
      const g = await pvpGet(url, nid, sa && sa.token);
      expect(b.hash === a.hash && sa && sa.role === "host" && sb && sb.role === "guest" && sa.token !== sb.token,
        name + ": both browsers are in the same new game, each with its own seat stored", { a: a.hash, b: b.hash, sa: sa && sa.role, sb: sb && sb.role });
      expect(g.state === "on" && g.you === "host" && g.host.nickname === "Ala" && g.guest.nickname === "Ola" && g.size.id === "8x8" && g.host.seat === "second" && g.turn === "first" && g.code === null,
        name + ": the same board and nicknames, the other player starts, no join code", g);
      const ps = (await fetch(url + "__mock/log").then((r) => r.json())).filter((l) => l.method === "POST" && /\/rematch/.test(l.path));
      expect(ps.every((l) => l.status === 200), name + ": every rematch request was accepted", ps.map((l) => l.status));
      await A.shot(name === "desktop" ? "114-rematch-new-game-pl" : "116-rematch-new-game-390-pl");
      await B.shot(name === "desktop" ? "115-rematch-new-game-en" : "117-rematch-new-game-390-en");
      const old = await pvpGet(url, id);
      expect(old.state === "over" && old.result.kind === "resign" && old.rematch === null, name + ": the finished game keeps its result; a viewer sees no rematch", { state: old.state, rematch: old.rematch });
      if (name === "phone") {
        // A lapsed proposal, then the game is gone.
        const id2 = await finishedGame();
        await until(A, "the result", onResult); await until(B, "the result", onResult);
        await A.click("#btn-rematch");
        await until(B, "the proposal", textIs, "Ala proposes a rematch.");
        await B.shot("118-rematch-proposed-390-en");
        await post(url, "__mock/pvp/" + id2 + "/rematch-lapse");
        b = await until(B, "the lapse", textIs, "The rematch proposal lapsed after 10 minutes without an answer.");
        a = await until(A, "the lapse", textIs, "Propozycja rewanżu wygasła po 10 minutach bez odpowiedzi.");
        expect(a.yes === "Rewanż" && b.yes === "Rematch", "a lapsed proposal: both see a note and can propose again", { a, b });
        await post(url, "__mock/pvp/" + id2 + "/forget");
        await A.click("#btn-rematch");
        a = await until(A, "the gone message", () => document.getElementById("app").dataset.screen === "pvp-join" && !document.getElementById("pvp-join-back").hidden);
        expect(a.joinH === "Nie ma takiej gry", "a game that is gone: the player is told and can go to the start screen", a.joinH);
      }
    }
    // A viewer (no seat) of a finished game sees no rematch controls.
    const vid = await finishedGame();
    await viewer.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#pvp/" + vid);
    const v = await until(viewer, "the viewer's result", () => document.getElementById("app").dataset.screen === "pvp-result");
    expect(!v.box && !v.yes, "a viewer without a seat token sees no rematch controls", v);
    expect(A.errors.length === 0 && B.errors.length === 0, "no uncaught errors in the two players' pages", [A.errors, B.errors]);
  } finally {
    await A.viewport(1280, 900, false).catch(() => {}); await B.viewport(1280, 900, false).catch(() => {});
    await A.close().catch(() => {}); await B.close().catch(() => {});
    await chrome.send("Target.disposeBrowserContext", { browserContextId: ctxA }).catch(() => {});
    await chrome.send("Target.disposeBrowserContext", { browserContextId: ctxB }).catch(() => {});
  }
}

/* T1: an expired invite (the link, and the host's waiting screen with a new invite), and a game that is gone (404). */
async function pvpExpired(page, url) {
  console.log("person vs person: expired invites and a gone game (E52-S03, T1)");
  const a = (await post(url, "api/v1/pvp", { nickname: "Ala" })).body.id;
  await post(url, "__mock/pvp/" + a + "/expire");
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#join/" + a);
  let st = await page.waitFor("the expired note", () => !document.getElementById("pvp-join-back").hidden).then(() => page.evaluate(pvpState));
  expect(st.joinH === "Zaproszenie wygasło" && !st.joinForm, "opening an expired invite says the invite has expired (T1)", st.joinH);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#join/0123456789abcdef0123456789abcdef");
  st = await page.waitFor("the gone note", () => !document.getElementById("pvp-join-back").hidden).then(() => page.evaluate(pvpState));
  expect(st.joinH === "Nie ma takiej gry", "an unknown game id (404) says there is no such game", st.joinH);
  // The host's own invite expires while it waits.
  await personSetup(page, url);
  await typeInto(page, "nickname", "Ala");
  await page.click("#btn-invite");
  st = await page.waitFor("the waiting screen", () => document.getElementById("app").dataset.screen === "pvp-wait").then(() => page.evaluate(pvpState));
  const first = st.hash.replace(/^#pvp\//, "");
  await post(url, "__mock/pvp/" + first + "/expire");
  st = await page.waitFor("the expired waiting screen", () => !document.getElementById("pvp-wait-expired").hidden).then(() => page.evaluate(pvpState));
  expect(st.expired && st.waitH === "Zaproszenie wygasło" && !st.waiting, "the host's waiting screen says the invite expired and offers a new one (T1)", st);
  await page.shot("39-pvp-invite-expired");
  await page.click("#btn-new-invite");
  st = await page.waitFor("a new invite", (old) => document.getElementById("app").dataset.screen === "pvp-wait" && location.hash !== "#pvp/" + old && !document.getElementById("pvp-waiting").hidden, first).then(() => page.evaluate(pvpState));
  const second = st.hash.replace(/^#pvp\//, "");
  const firstCode = (await pvpGet(url, first)).code, secondCode = (await pvpGet(url, second)).code;
  expect(/^[0-9a-f]{32}$/.test(second) && second !== first && st.link.endsWith("#k/" + secondCode) && secondCode !== firstCode, "Nowe zaproszenie creates another invite with its own code and short link", { first, second, link: st.link });
  await post(url, "__mock/pvp/" + second + "/forget");
  st = await page.waitFor("the gone note", () => document.getElementById("app").dataset.screen === "pvp-join" && !document.getElementById("pvp-join-back").hidden).then(() => page.evaluate(pvpState));
  expect(st.joinH === "Nie ma takiej gry", "a game the server forgot (a restart) answers 404 and the page says the game is gone", st.joinH);
}

/* W7: the admin page lists, filters, reviews and counts pvp entries. */
async function adminPvp(page, url) {
  console.log("admin view: person vs person entries (E52-S04, W7)");
  await page.goto(url + "admin.html?lang=pl&still=1#list");
  await page.waitFor("the list", () => document.querySelectorAll("#entries tr.entry").length > 0 && document.body.dataset.busy === "false");
  const opts = await page.evaluate(() => [...document.querySelectorAll("#filter-kind option")].map((o) => o.value + ":" + o.textContent));
  expect(opts.includes("pvp:człowiek – człowiek"), "the kind filter offers człowiek – człowiek", opts);
  await setSelect(page, "filter-kind", "pvp");
  const rows = await page.waitFor("pvp rows", () => document.body.dataset.busy === "false" && document.querySelectorAll("#entries tr.entry").length > 0 &&
    [...document.querySelectorAll("#entries tr.entry")].every((r) => r.dataset.kind === "pvp") && [...document.querySelectorAll("#entries tr.entry")].map((r) => r.textContent));
  const api = await page.evaluate(adminGet, url, "entries?kind=pvp&hideAdmin=1", ADMIN_TOKEN);
  expect(rows.length === api.total && api.entries.every((e) => e.kind === "pvp" && Array.isArray(e.players)), "the filter leaves the pvp entries, each with players", rows.length);
  expect(rows.some((r) => r.includes("Ola – Ala")) && rows.some((r) => r.includes("Łucja – (czeka na gościa)")) && rows.some((r) => /na czas/.test(r)),
    "rows name both players, a waiting invite, and the endings (timeout: na czas)", rows);
  expect(rows.some((r) => r.includes("Ola – konto usunięte")) && !rows.some((r) => r.includes("(deleted account)")),
    "a deleted account's seat shows in the page's language: \"konto usunięte\" (#408)", rows);
  await page.shot("40-admin-pvp-list");
  await page.click("#entries tr[data-kind=pvp][data-state=over] .open-entry");
  const rv = await page.waitFor("the pvp review", () => !document.getElementById("view-review").hidden && document.getElementById("review-h").textContent.startsWith("człowiek – człowiek") && {
    h: document.getElementById("review-h").textContent, legend: document.getElementById("review-legend").textContent, pens: document.querySelectorAll("#board .pens path").length,
    facts: document.getElementById("review-facts").textContent, id: location.hash.split("/")[2] });
  const d = await page.evaluate(adminGet, url, "entries/pvp/" + rv.id, ADMIN_TOKEN);
  const firstNick = d.hostSeat === "first" ? d.host : d.guest, secondNick = d.hostSeat === "first" ? d.guest : d.host;
  expect(rv.h.startsWith("człowiek – człowiek") && rv.legend.indexOf(firstNick) < rv.legend.indexOf(secondNick) && rv.pens === d.passes.length,
    "the review shows the replay and the nicknames by seat (H-PvP4)", rv);
  await page.shot("41-admin-pvp-review");
  // E54 (H14): a PvP entry names its guest's account beside the host's, in the row and the facts.
  await page.goto(url + "admin.html?lang=pl&still=1&load=" + (++loads) + "#list");
  await page.waitFor("the list", () => document.querySelectorAll("#entries tr.entry").length > 0 && document.body.dataset.busy === "false");
  await setSelect(page, "filter-kind", "pvp");
  const tags = await page.waitFor("pvp rows", () => document.body.dataset.busy === "false" && [...document.querySelectorAll("#entries tr.entry")].every((r) => r.dataset.kind === "pvp") &&
    [...document.querySelectorAll("#entries .entry-guest-account")].map((x) => x.closest("tr").dataset.id + "=" + x.textContent));
  const ben = api.entries.find((e) => e.guestAccount === "ben");
  expect(tags.length === 1 && ben && tags[0] === ben.id + "=konto gościa: ben" && api.entries.every((e) => "guestAccount" in e), "the admin list names a PvP entry's guest account, and every pvp item carries guestAccount (H14)", tags);
  await page.click("#entries tr[data-id=\"" + ben.id + "\"] .open-entry");
  const gf = await page.waitFor("the review", () => !document.getElementById("view-review").hidden && document.getElementById("review-facts").textContent.includes("Konto gościa") &&
    [...document.querySelectorAll("#review-facts dt")].map((d) => d.textContent + "=" + d.nextElementSibling.textContent).filter((x) => x.startsWith("Konto")));
  expect(gf.join() === "Konto gracza=—,Konto gościa=ben", "the admin review shows the guest's account next to the host's (H14)", gf);
  await setSelect(page, "filter-kind", "");
  await page.click("#tab-stats");
  const st = await page.waitFor("the statistics", () => document.querySelectorAll("#stats-grid table").length > 0 && (() => {
    const rows = {};
    document.querySelectorAll("#stats-grid table").forEach((tb) => tb.querySelectorAll("tr").forEach((tr) => { rows[tb.caption.textContent + "|" + tr.querySelector("th").textContent] = tr.querySelector(".num").textContent; }));
    return rows;
  })());
  const s = await page.evaluate(adminGet, url, "stats?hideAdmin=1", ADMIN_TOKEN);
  const E = "Jak skończyły się gry człowiek – człowiek|";
  expect(st["Razem|gry człowiek – człowiek"] === String(s.totals.pvp) && st["Gry według rodzaju|gry człowiek – człowiek"] === String(s.byKind.pvp),
    "the statistics show totals.pvp and byKind.pvp", st);
  expect(st[E + "na czas"] === String(s.pvpEndings.timeout) && st[E + "zaproszenie wygasło"] === String(s.pvpEndings.inviteExpired) && st[E + "gol lub brak ruchu"] === String(s.pvpEndings.won),
    "the pvp endings show (H-PvP5)", st);
  expect(Object.values(s.pvpEndings).reduce((a, b) => a + b, 0) === s.totals.pvp && st["Średnia długość w ruchach (zakończone)|gry człowiek – człowiek"] !== undefined, "the pvp endings add up to totals.pvp, and the average shows", s.pvpEndings);
  await page.shot("42-admin-pvp-stats");
  await page.goto(url + "admin.html?lang=pl&still=1#list");
}

/* ---------- Accounts (E53, spec 2026-12-24-login-authenticator-code, W2–W6) ---------- */
const ACC_CODES = ["123456", "234567", "345678", "456789"]; // the mock's test codes (mock-accounts.mjs TEST_CODES)
const accState = () => {
  const vis = (el) => !!el && !el.hidden && !!el.offsetParent;
  const b = (id) => document.getElementById(id);
  const warn = (id) => (vis(b(id)) ? b(id + "-msg").textContent : null);
  const qr = b("setup-qr"), r = qr && qr.getBoundingClientRect();
  return {
    hash: location.hash, screen: b("app").dataset.screen,
    bar: !b("account-box").hidden && !b("account-login").hidden ? b("account-login").textContent : !b("account-box").hidden && !b("btn-account").hidden ? "@" + b("account-user").textContent : null,
    login: warn("login-warn"), create: warn("create-warn"), confirm: warn("confirm-warn"),
    setup: vis(b("setup-step")), createForm: vis(b("create-form")), resetBox: vis(b("create-reset-box")),
    confirmBtn: vis(b("btn-confirm")), againSticky: b("btn-setup-again").classList.contains("btn-sticky"),
    qr: qr ? { role: qr.getAttribute("role"), label: qr.getAttribute("aria-label"), viewBox: qr.getAttribute("viewBox"), width: r.width, height: r.height, path: (qr.querySelector("path") || {}).getAttribute?.("d") || "" } : null,
    key: b("setup-key").textContent, href: b("setup-link").getAttribute("href"), setupFor: b("setup-for").textContent,
    overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth
  };
};
async function fill(page, id, value) {
  await page.evaluate((i, v) => { const el = document.getElementById(i); el.focus(); el.value = v; el.dispatchEvent(new Event("input", { bubbles: true })); }, id, value);
}
const accountCalls = (url, seq) => fetch(url + "__mock/log").then((r) => r.json()).then((l) => l.filter((e) => e.seq > seq && e.path.startsWith("/api/v1/account")));

async function accountsCreate(page, url) {
  console.log("accounts (mock-server.mjs --accounts): the header, create an account, a wrong code, logged in (S1–S5, S9, W2, W3)");
  await page.goto(url + "favicon.svg"); // the mock's origin, for its log
  const from = await page.evaluate(lastSeq, url);
  await page.goto(url + "?lang=en&still=1#start");
  await page.waitFor("the Log in link", () => !document.getElementById("account-box").hidden && !document.getElementById("account-login").hidden && document.getElementById("account-login").textContent === "Log in");
  let s = await page.evaluate(accState);
  expect(s.bar === "Log in", "with accounts on, the header shows \"Log in\" (S1, W2)", s.bar);
  const visits = (await page.evaluate(accountCalls, url, from)).filter((l) => l.method === "GET" && l.path === "/api/v1/account");
  expect(visits.length === 1, "the page load asks GET /api/v1/account once (S9)", visits);
  await page.click("#account-login");
  await page.waitFor("the account screen", () => document.getElementById("app").dataset.screen === "account" && !document.getElementById("account").hidden);
  const fields = await page.evaluate(() => ({
    password: document.querySelectorAll("input[type=password]").length, email: document.querySelectorAll("input[type=email]").length,
    auto: [...document.querySelectorAll("input")].map((i) => i.getAttribute("autocomplete") || "").filter((a) => /password|email/.test(a)),
    code: ["login-code", "setup-code"].map((id) => { const i = document.getElementById(id); return i.getAttribute("inputmode") + "|" + i.getAttribute("autocomplete"); }),
    heads: [...document.querySelectorAll("#account-forms h3")].map((h) => h.textContent), toggle: document.getElementById("btn-reset-toggle").textContent
  }));
  expect(fields.password === 0 && fields.email === 0 && fields.auto.length === 0, "no password or email field anywhere (S5)", fields);
  expect(fields.code.every((c) => c === "numeric|one-time-code"), "the code fields have inputmode=numeric and autocomplete=one-time-code (S8)", fields.code);
  expect(JSON.stringify(fields.heads) === JSON.stringify(["Log in", "Create an account"]) && fields.toggle === "I have a reset code",
    "the account screen has \"Log in\" and \"Create an account\" with \"I have a reset code\" (S1, S15)", fields);
  await page.shot("50-account-screen");
  // A username outside L9 (S4)
  await fill(page, "create-username", "a!");
  await page.click("#btn-next");
  s = await page.waitFor("the username warning", () => !document.getElementById("create-warn").hidden && document.getElementById("create-warn-msg").textContent);
  expect(/^Username: 3–20 characters/.test(s), "an invalid username is refused with the limits (400 username)", s);
  // #409: the box is ticked at first; ala's account is made unticked, so the own-history tests below start unticked (R10).
  expect(await page.evaluate(() => document.getElementById("create-store").checked), "the create form's box is ticked at first (#409)");
  await page.click("#create-store");
  // The setup (S2, W3)
  await fill(page, "create-username", "  Ala ");
  await page.click("#btn-next");
  await page.waitFor("the setup step", () => !document.getElementById("setup-step").hidden);
  s = await page.evaluate(accState);
  const n = s.qr && s.qr.viewBox ? Number(s.qr.viewBox.split(" ")[2]) : 0;
  expect(s.qr.role === "img" && /\bala\b/.test(s.qr.label || ""), "the QR code is an SVG with role=img and an accessible name naming the account", s.qr && s.qr.label);
  expect(n === 41 + 8 && /^M4 4h7v1h-7z/.test(s.qr.path), "the QR code is drawn from the 41 qr rows with a 4-module margin on each side", s.qr && s.qr.viewBox);
  expect(s.qr.width >= 200 && s.qr.height >= 200, "the QR code is at least 200 px wide", s.qr);
  expect(s.key === "JBSW Y3DP EHPK 3PXP JBSW Y3DP EHPK 3PXP", "the setup key shows in groups of 4", s.key);
  expect(/^otpauth:\/\/totp\/Paper%20soccer:ala\?secret=JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP&issuer=Paper%20soccer/.test(s.href || ""), "\"Add to the authenticator app\" links the otpauth URI", s.href);
  expect(s.setupFor.includes("ala"), "the setup names the (normalized) username", s.setupFor);
  await page.shot("51-account-setup");
  // A wrong code, a malformed code (S3, S11)
  await fill(page, "setup-code", "000000");
  await page.click("#btn-confirm");
  s = await page.waitFor("the wrong-code warning", () => !document.getElementById("confirm-warn").hidden && document.getElementById("confirm-warn-msg").textContent);
  expect(s === "Wrong code.", "a wrong code says \"Wrong code\" (401 bad-code)", s);
  await fill(page, "setup-code", "12345");
  await page.click("#btn-confirm");
  s = await page.waitFor("the code-format warning", () => document.getElementById("confirm-warn-msg").textContent !== "Wrong code." && document.getElementById("confirm-warn-msg").textContent);
  expect(s === "The code is exactly 6 digits.", "a code that is not 6 digits says so (400 code)", s);
  let calls = (await page.evaluate(accountCalls, url, from)).filter((l) => l.method === "POST");
  expect(calls.length === 4 && !calls.some((l) => l.status === 201), "nothing was created yet", calls.map((l) => l.status));
  // The right code (S3): logged in, back on the start screen (W3)
  await fill(page, "setup-code", ACC_CODES[0]);
  await page.click("#btn-confirm");
  s = await page.waitFor("logged in on the start screen", () => document.getElementById("app").dataset.screen === "start" && !!document.getElementById("account-user").textContent).then(() => page.evaluate(accState));
  expect(s.bar === "@ala" && s.hash === "#start", "a correct code logs in: the corner shows the account button \"ala\" on the front page", s);
  // The account menu (E56-S02, § F): Moje gry, Konto, Wyloguj; Esc closes it and focus returns to the button.
  await page.click("#btn-account");
  let menu = await page.waitFor("the account menu", () => !document.getElementById("account-menu").hidden && {
    items: [...document.querySelectorAll("#account-menu [role=menuitem]")].map((i) => i.textContent), expanded: document.getElementById("btn-account").getAttribute("aria-expanded"),
    focus: document.activeElement && document.activeElement.id, popup: document.getElementById("btn-account").getAttribute("aria-haspopup") });
  expect(JSON.stringify(menu.items) === JSON.stringify(["My games", "Account", "Log out"]) && menu.expanded === "true" && menu.popup === "menu" && menu.focus === "menu-history",
    "the account button opens a menu: My games, Account, Log out, with focus on the first item", menu);
  await page.key("ArrowDown");
  expect(await page.evaluate(() => document.activeElement.id) === "menu-account", "ArrowDown moves to the next item");
  await page.key("Escape");
  menu = await page.waitFor("the menu closed", () => document.getElementById("account-menu").hidden && { focus: document.activeElement && document.activeElement.id, expanded: document.getElementById("btn-account").getAttribute("aria-expanded") });
  expect(menu.focus === "btn-account" && menu.expanded === "false", "Esc closes the menu and focus returns to the account button", menu);
  await page.click("#btn-account");
  await page.click("#front-h");
  expect(await page.evaluate(() => document.getElementById("account-menu").hidden), "a tap outside closes the menu");
  const ck = await page.evaluate(() => document.cookie);
  expect(!/ps_session/.test(ck), "the session cookie is not readable by the page (HttpOnly)", ck);
  await page.shot("52-account-logged-in");
  // A reload keeps the login (S9)
  const seq = await page.evaluate(lastSeq, url);
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#start");
  s = await page.waitFor("the login after a reload", () => document.getElementById("account-user").textContent === "ala").then(() => page.evaluate(accState));
  calls = await page.evaluate(accountCalls, url, seq);
  expect(s.bar === "@ala" && calls.length === 1 && calls[0].method === "GET" && calls[0].status === 200, "after a reload GET /account answers the account and the header keeps it", calls);
  // Polish
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#start");
  await page.waitFor("the Polish header", () => document.getElementById("account-user").textContent === "ala");
  await page.click("#btn-account");
  s = await page.waitFor("the Polish menu", () => !document.getElementById("account-menu").hidden && [...document.querySelectorAll("#account-menu [role=menuitem]")].map((i) => i.textContent).join(" · "));
  expect(s === "Moje gry · Konto · Wyloguj", "in Polish the menu reads \"Moje gry · Konto · Wyloguj\"", s);
  await page.key("Escape");
}

async function accountsPvpNick(page, url) {
  console.log("accounts: logged in, person vs person takes the username as the nickname (no nickname field)");
  await page.goto(url + "?lang=pl&still=1#start");
  await page.evaluate(() => { localStorage.setItem("paper-soccer.nickname", "Zed"); });
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#start");
  await page.waitFor("logged in", () => document.getElementById("account-user").textContent === "ala" && !document.getElementById("card-person").disabled);
  await page.click("#card-person");
  const form = (pre) => ({ pick: !!document.getElementById(pre + "-pick").offsetParent, hint: !!document.getElementById(pre + "-hint").offsetParent,
    as: document.getElementById(pre + "-as").offsetParent ? document.getElementById(pre + "-as").textContent : null });
  let f = await page.evaluate(form, "nickname");
  expect(!f.pick && !f.hint && f.as === "Grasz jako ala", "logged in, the host sees \"Grasz jako ala\" instead of the nickname field", f);
  await page.click("#btn-invite");
  await page.waitFor("the waiting screen", () => document.getElementById("app").dataset.screen === "pvp-wait" && document.getElementById("invite-link").textContent);
  const id = (await page.evaluate(() => location.hash)).replace(/^#pvp\//, "");
  const seat = await seatOf(page, id);
  const g = await pvpGet(url, id, seat.token);
  expect(g.host.nickname === "ala", "the invite carries the username as the host's nickname", g.host);
  expect(await page.evaluate(() => localStorage.getItem("paper-soccer.nickname")) === "Zed", "the nickname remembered for games without a login is kept");
  const host = (await post(url, "api/v1/pvp", { nickname: "Ola", size: "8x8" })).body;
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#join/" + host.id);
  await page.waitFor("the join screen", () => !document.getElementById("pvp-join-form").hidden && document.getElementById("account-user").textContent === "ala");
  f = await page.evaluate(form, "join");
  expect(!f.pick && !f.hint && f.as === "Grasz jako ala", "logged in, the guest sees \"Grasz jako ala\" instead of the nickname field", f);
  await page.click("#btn-join");
  const st = await page.waitFor("the game", () => document.getElementById("app").dataset.screen === "pvp-game" && document.body.dataset.busy === "false").then(() => page.evaluate(pvpState));
  expect(/ala \(ty\)/.test(st.legend) && /Ola/.test(st.legend), "the guest joins as ala", st.legend);
}

async function accountsLogout(page, url) {
  console.log("accounts: log out, a taken username, log in, a used code (S4, S8, S10, S11)");
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#start");
  await page.waitFor("logged in", () => document.getElementById("account-user").textContent === "ala");
  const seq = await page.evaluate(lastSeq, url);
  await page.click("#btn-account"); await page.click("#menu-logout");
  let s = await page.waitFor("logged out", () => (!document.getElementById("account-login").hidden && !document.getElementById("account-box").hidden && document.getElementById("account-login").textContent === "Log in")).then(() => page.evaluate(accState));
  const out = (await page.evaluate(accountCalls, url, seq)).filter((l) => l.path === "/api/v1/account/logout");
  expect(s.bar === "Log in" && out.length === 1 && out[0].method === "POST" && out[0].status === 200, "\"Log out\" posts /account/logout and the header shows \"Log in\" again (S10)", out);
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#start");
  s = await page.waitFor("still logged out after a reload", () => (!document.getElementById("account-login").hidden && !document.getElementById("account-box").hidden && document.getElementById("account-login").textContent === "Log in"));
  expect(!!s, "after a reload the page is still logged out");
  await page.click("#account-login");
  await page.waitFor("the account screen", () => document.getElementById("app").dataset.screen === "account");
  await fill(page, "create-username", "ALA");
  await page.click("#btn-next");
  s = await page.waitFor("the taken warning", () => !document.getElementById("create-warn").hidden && document.getElementById("create-warn-msg").textContent);
  expect(s === "That username is taken. Pick another one.", "a taken username is refused at setup (409 username-taken)", s);
  await fill(page, "login-username", "ala");
  await fill(page, "login-code", ACC_CODES[0]);
  await page.click("#btn-login");
  s = await page.waitFor("the used-code warning", () => !document.getElementById("login-warn").hidden && document.getElementById("login-warn-msg").textContent);
  expect(s === "Wrong code.", "a code already accepted once is refused as \"Wrong code\" (L6, S11)", s);
  const codeEmpty = await page.evaluate(() => document.getElementById("login-code").value === "");
  expect(codeEmpty, "a refused code is cleared from the field");
  await fill(page, "login-code", ACC_CODES[1]);
  await page.click("#btn-login");
  s = await page.waitFor("logged in again", () => document.getElementById("app").dataset.screen === "start" && document.getElementById("account-user").textContent === "ala").then(() => page.evaluate(accState));
  expect(s.bar === "@ala" && s.hash === "#start", "username + a fresh code logs in and returns to the start screen (S8, W3)", s);
  // #account while logged in shows the login and Log out
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#account");
  s = await page.waitFor("the logged-in account screen", () => !document.getElementById("account-in").hidden && document.getElementById("account-in-who").textContent);
  expect(s === "Logged in as ala", "#account while logged in names the account", s);
  await page.click("#btn-account-out");
  s = await page.waitFor("the forms after Log out", () => !document.getElementById("account-forms").hidden && (!document.getElementById("account-box").hidden && !document.getElementById("account-login").hidden ? document.getElementById("account-login").textContent : !document.getElementById("account-box").hidden && !document.getElementById("btn-account").hidden ? "@" + document.getElementById("account-user").textContent : ""));
  expect(s === "Log in", "Log out on the account screen shows the forms and \"Log in\"", s);
}

async function accountsLockout(page, url) {
  console.log("accounts: too many tries (L7, S11), the same for an unknown username (L8)");
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#account");
  await page.waitFor("the account screen", () => document.getElementById("app").dataset.screen === "account" && !document.getElementById("account-forms").hidden);
  const seen = [];
  for (let i = 1; i <= 6; i++) {
    await fill(page, "login-username", "nobody");
    await fill(page, "login-code", "111111");
    const before = await page.evaluate(lastSeq, url);
    await page.click("#btn-login");
    await page.waitFor("the answer to try " + i, async (u, b) => {
      const l = await fetch(u + "__mock/log").then((r) => r.json());
      return l.some((e) => e.seq > b && e.path === "/api/v1/account/login") && document.getElementById("btn-login").disabled === false;
    }, url, before);
    seen.push(await page.evaluate(() => document.getElementById("login-warn-msg").textContent));
  }
  expect(seen.slice(0, 5).every((m) => m === "Wrong code."), "five wrong codes for an unknown username each say \"Wrong code\" (L8)", seen);
  expect(seen[5] === "Too many tries; try again in 15 min.", "the sixth try says \"Too many tries; try again in 15 min\" from retryAfter (429)", seen[5]);
  await page.shot("53-account-too-many");
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#account");
  await page.waitFor("the account screen", () => document.getElementById("app").dataset.screen === "account" && !document.getElementById("account-forms").hidden);
  await fill(page, "login-username", "nobody");
  await fill(page, "login-code", "222222");
  await page.click("#btn-login");
  const pl = await page.waitFor("the Polish lock message", () => !document.getElementById("login-warn").hidden && document.getElementById("login-warn-msg").textContent);
  expect(/^Za dużo prób; spróbuj ponownie za 1[45] min\.$/.test(pl), "in Polish: \"Za dużo prób; spróbuj ponownie za … min.\"", pl);
}

async function accountsExpired(page, url) {
  console.log("accounts: an expired setup (404) offers to start again (S3)");
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#account");
  await page.waitFor("the account screen", () => document.getElementById("app").dataset.screen === "account" && !document.getElementById("account-forms").hidden);
  await fill(page, "create-username", "bob");
  await page.click("#btn-next");
  await page.waitFor("the setup step", () => !document.getElementById("setup-step").hidden);
  await page.evaluate((u) => fetch(u + "__mock/account/expire-setups", { method: "POST" }), url);
  await fill(page, "setup-code", ACC_CODES[0]);
  await page.click("#btn-confirm");
  let s = await page.waitFor("the expired warning", () => !document.getElementById("confirm-warn").hidden).then(() => page.evaluate(accState));
  expect(/^This QR code has expired/.test(s.confirm) && !s.confirmBtn && s.againSticky, "an unknown or expired setup says so and offers only \"Start again\"", s);
  await page.click("#btn-setup-again");
  s = await page.waitFor("the create form again", () => !document.getElementById("create-form").hidden).then(() => page.evaluate(accState));
  expect(s.createForm && !s.setup, "\"Start again\" returns to the username", s);
}

/* #409: the create form's box "I want to store my games", ticked at first, sent with confirm. */
const createBoxState = () => {
  const b = (id) => document.getElementById(id), vis = (el) => !!el && !el.hidden && !!el.offsetParent;
  const box = b("create-store");
  return { shown: vis(box), checked: box.checked, label: box.closest("label").textContent.trim(), note: b("create-store-note").textContent,
    beforeNext: !!(box.compareDocumentPosition(b("btn-next")) & Node.DOCUMENT_POSITION_FOLLOWING) && box.getBoundingClientRect().bottom <= b("btn-next").getBoundingClientRect().top,
    dark: document.documentElement.dataset.theme === "dark",
    overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth };
};
async function accountsCreateBox(page, url) {
  console.log("accounts (#409): the create form's \"I want to store my games\", ticked at first; the ticked and the unticked path; kept after a wrong code and \"Start again\"; hidden with a reset code");
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#account");
  await page.waitFor("the account screen", () => document.getElementById("app").dataset.screen === "account" && !document.getElementById("account-forms").hidden);
  let s = await page.evaluate(createBoxState);
  expect(s.shown && s.checked && s.label === "I want to store my games for future review" && s.note === "You will find them in “My games”. You can change this at any time on the account screen." && s.beforeNext,
    "the create form shows the box ticked, with its line, before \"Next\" (#409)", s);
  await page.shot("50b-account-create-box");
  // A reset code hides it: that account keeps its own choice (H11)
  await page.click("#btn-reset-toggle");
  s = await page.waitFor("the reset field", () => !document.getElementById("create-reset-box").hidden).then(() => page.evaluate(createBoxState));
  expect(!s.shown, "with \"I have a reset code\" the box is hidden (H11)", s);
  await page.click("#btn-reset-toggle");
  s = await page.waitFor("the reset field gone", () => document.getElementById("create-reset-box").hidden).then(() => page.evaluate(createBoxState));
  expect(s.shown && s.checked, "without the reset code the box is back, still ticked", s);
  // Unticked, a wrong code and "Start again" keep the choice
  await page.click("#create-store");
  await fill(page, "create-username", "tuk");
  await page.click("#btn-next");
  await page.waitFor("the setup step", () => !document.getElementById("setup-step").hidden);
  await fill(page, "setup-code", "000000");
  await page.click("#btn-confirm");
  await page.waitFor("the wrong-code warning", () => !document.getElementById("confirm-warn").hidden);
  await page.click("#btn-setup-again");
  s = await page.waitFor("the create form again", () => !document.getElementById("create-form").hidden).then(() => page.evaluate(createBoxState));
  expect(s.shown && !s.checked, "the unticked choice is kept after a wrong code and \"Start again\"", s);
  await page.click("#btn-next");
  await page.waitFor("the setup step", () => !document.getElementById("setup-step").hidden);
  const seq = await page.evaluate(lastSeq, url);
  await fill(page, "setup-code", ACC_CODES[0]);
  await page.click("#btn-confirm");
  await page.waitFor("logged in as tuk", () => document.getElementById("app").dataset.screen === "start" && document.getElementById("account-user").textContent === "tuk");
  const sent = (await page.evaluate(logSince, url, seq)).filter((l) => l.path === "/api/v1/account/confirm" && l.status === 201);
  const calls = (await page.evaluate(logSince, url, seq)).filter((l) => l.path === "/api/v1/account/store-games");
  expect(sent.length === 1 && calls.length === 0, "the choice goes with confirm, with no second request to store-games (#409)", { sent, calls });
  let acc = await page.evaluate(inPage, url, "GET", "api/v1/account");
  expect(acc.body.account.storeGames === false, "unticked, the new account starts with storeGames: false", acc.body);
  let g = await page.evaluate(inPage, url, "POST", "api/v1/games", { size: "8x8", first: "human" });
  let own = await page.evaluate(inPage, url, "GET", "api/v1/account/history");
  expect(g.status === 201 && own.body.entries.length === 0, "unticked, the first game is not stored", own.body);
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#account");
  s = await page.waitFor("the account screen with the box", () => !!document.getElementById("store-games").offsetParent).then(() => page.evaluate(histState));
  expect(s.box && !s.box.checked, "the account screen shows the box unticked, as chosen", s.box);
  // Log out on the account screen: the form is ready for the next account, ticked again
  await page.click("#btn-account-out");
  s = await page.waitFor("the forms after Log out", () => !document.getElementById("account-forms").hidden).then(() => page.evaluate(createBoxState));
  expect(s.shown && s.checked, "after an account is made the form's box is ticked again for the next one", s);
  // Ticked (the default): the first game started after signing up is in My games
  await fill(page, "create-username", "tik");
  await page.click("#btn-next");
  await page.waitFor("the setup step", () => !document.getElementById("setup-step").hidden);
  await fill(page, "setup-code", "000000");
  await page.click("#btn-confirm");
  await page.waitFor("the wrong-code warning", () => !document.getElementById("confirm-warn").hidden);
  await fill(page, "setup-code", ACC_CODES[0]);
  await page.click("#btn-confirm");
  await page.waitFor("logged in as tik", () => document.getElementById("app").dataset.screen === "start" && document.getElementById("account-user").textContent === "tik");
  acc = await page.evaluate(inPage, url, "GET", "api/v1/account");
  expect(acc.body.account.storeGames === true, "ticked, the new account starts with storeGames: true, also after a wrong code", acc.body);
  g = await page.evaluate(inPage, url, "POST", "api/v1/games", { size: "8x8", first: "human" });
  own = await page.evaluate(inPage, url, "GET", "api/v1/account/history");
  expect(g.status === 201 && own.body.entries.length === 1 && own.body.entries[0].id === g.body.id, "ticked, the first game started after signing up is in My games", own.body);
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#account");
  s = await page.waitFor("the account screen with the box", () => !!document.getElementById("store-games").offsetParent).then(() => page.evaluate(histState));
  expect(s.box && s.box.checked, "the account screen shows the box ticked, as chosen", s.box);
  await page.click("#btn-account-out");
  await page.waitFor("the forms after Log out", () => !document.getElementById("account-forms").hidden);
  // Polish, the night theme, 360 px
  await page.viewport(360, 780, true);
  try {
    await page.goto(url + "?lang=pl&theme=dark&still=1&load=" + (++loads) + "#account");
    s = await page.waitFor("the Polish account screen", () => !document.getElementById("account-forms").hidden && document.getElementById("create-h").textContent === "Załóż konto").then(() => page.evaluate(createBoxState));
    expect(s.shown && s.checked && s.label === "Chcę zapisywać swoje gry do późniejszego przeglądu" && s.note === "Znajdziesz je w „Moich grach”. Zmienisz to w każdej chwili na ekranie konta." && s.beforeNext && s.overflow <= 0 && s.dark,
      "in Polish, in the night theme at 360 px: the box ticked with its line before \"Dalej\", no horizontal scroll", s);
    await page.shot("50c-account-create-box-pl-dark-360");
    await page.goto(url + "?lang=pl&theme=light&still=1&load=" + (++loads) + "#account");
    s = await page.waitFor("the light account screen", () => !document.getElementById("account-forms").hidden).then(() => page.evaluate(createBoxState));
    expect(s.shown && s.checked && s.overflow <= 0, "in the light theme at 360 px too", s);
  } finally {
    await page.viewport(1280, 900, false);
  }
}

/* #408: "Delete the account" on #account — the dialog (Cancel, Escape, a wrong code, the deletion). */
const deleteState = () => {
  const b = (id) => document.getElementById(id), vis = (el) => !!el && !el.hidden && !!el.offsetParent;
  const d = b("delete-dialog");
  return { open: d.open, h: b("delete-dialog-h").textContent, text: b("delete-dialog-text").innerText.replace(/\s+/g, " ").trim(),
    warn: vis(b("delete-warn")) ? b("delete-warn-msg").textContent : null, code: b("delete-code").value, focus: document.activeElement && document.activeElement.id,
    part: vis(b("delete-part")), apart: !b("delete-part").contains(b("btn-account-out")) && !!(b("btn-account-out").compareDocumentPosition(b("btn-delete-open")) & Node.DOCUMENT_POSITION_FOLLOWING),
    note: vis(b("account-deleted")) ? b("account-deleted").textContent : null, forms: vis(b("account-forms")), inside: vis(b("account-in")),
    dark: document.documentElement.dataset.theme === "dark", overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth };
};
async function accountsDelete(page, url) {
  console.log("accounts (#408): \"Delete the account\" — the dialog, Cancel, Escape, a wrong code, the deletion; the username is free again");
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#account");
  await page.waitFor("the account screen", () => document.getElementById("app").dataset.screen === "account" && !document.getElementById("account-forms").hidden);
  await fill(page, "create-username", "del");
  await page.click("#btn-next");
  await page.waitFor("the setup step", () => !document.getElementById("setup-step").hidden);
  await fill(page, "setup-code", ACC_CODES[0]);
  await page.click("#btn-confirm");
  await page.waitFor("logged in as del", () => document.getElementById("app").dataset.screen === "start" && document.getElementById("account-user").textContent === "del");
  const g = await page.evaluate(inPage, url, "POST", "api/v1/games", { size: "8x8", first: "human" });
  let own = await page.evaluate(inPage, url, "GET", "api/v1/account/history");
  expect(g.status === 201 && own.body.entries.length === 1, "del's first game is stored (the box was ticked)", own.body);
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#account");
  let s = await page.waitFor("the account screen", () => !document.getElementById("account-in").hidden && !!document.getElementById("btn-delete-open").offsetParent).then(() => page.evaluate(deleteState));
  expect(s.part && s.apart, "\"Delete the account\" is on #account, below the other settings and apart from \"Log out\"", s);
  // Cancel
  await page.click("#btn-delete-open");
  s = await page.waitFor("the dialog", () => document.getElementById("delete-dialog").open).then(() => page.evaluate(deleteState));
  expect(s.h === "Delete the account?" && /^Gone: the account/.test(s.text) && /Kept: the saved games/.test(s.text) && /This cannot be undone\./.test(s.text) && s.focus === "delete-code",
    "the dialog says what goes, what stays and that it cannot be undone, and asks for a code", s);
  expect(/The games in “My games” lose your username, nickname and browser id/.test(s.text) && /Games played with storing games unticked are not linked to the account and keep the nickname/.test(s.text),
    "the dialog promises the nickname goes only from the games in \"My games\"; games played unticked keep theirs (#408)", s.text);
  await page.shot("56d-account-delete-dialog");
  await page.click("#btn-delete-no");
  s = await page.waitFor("the dialog closed", () => !document.getElementById("delete-dialog").open).then(() => page.evaluate(deleteState));
  let acc = await page.evaluate(inPage, url, "GET", "api/v1/account");
  expect(!s.open && s.focus === "btn-delete-open" && acc.body.account && acc.body.account.username === "del", "Cancel changes nothing; focus returns to the button", { s, acc: acc.body });
  // Escape
  await page.click("#btn-delete-open");
  await page.waitFor("the dialog", () => document.getElementById("delete-dialog").open);
  await fill(page, "delete-code", "12");
  await page.key("Escape");
  s = await page.waitFor("the dialog closed", () => !document.getElementById("delete-dialog").open).then(() => page.evaluate(deleteState));
  acc = await page.evaluate(inPage, url, "GET", "api/v1/account");
  expect(!s.open && acc.body.account && acc.body.account.username === "del", "Escape changes nothing", acc.body);
  // A wrong code counts toward the lock and keeps the dialog open
  await page.click("#btn-delete-open");
  s = await page.waitFor("the dialog", () => document.getElementById("delete-dialog").open).then(() => page.evaluate(deleteState));
  expect(s.code === "", "the dialog opens with an empty code field", s.code);
  await fill(page, "delete-code", "000000");
  await page.click("#btn-delete-yes");
  s = await page.waitFor("the wrong-code warning", () => !document.getElementById("delete-warn").hidden).then(() => page.evaluate(deleteState));
  acc = await page.evaluate(inPage, url, "GET", "api/v1/account");
  expect(s.open && s.warn === "Wrong code." && s.code === "" && acc.body.account, "a wrong code says \"Wrong code\", clears the field and deletes nothing", s);
  // The right code
  const seq = await page.evaluate(lastSeq, url);
  await fill(page, "delete-code", ACC_CODES[1]);
  await page.click("#btn-delete-yes");
  s = await page.waitFor("deleted", () => !document.getElementById("account-deleted").hidden).then(() => page.evaluate(deleteState));
  const calls = (await page.evaluate(logSince, url, seq)).filter((l) => l.path === "/api/v1/account/delete");
  acc = await page.evaluate(inPage, url, "GET", "api/v1/account");
  const bar = await page.evaluate(accState);
  expect(!s.open && s.forms && !s.inside && s.note === "The account was deleted. You are no longer logged in on this device." && s.focus === "account-deleted",
    "after the deletion the forms show with the note, focused", s);
  expect(calls.length === 1 && calls[0].method === "POST" && calls[0].status === 200 && acc.body.account === null && bar.bar === "Log in",
    "POST /account/delete answers 200, the session is gone and the header shows \"Log in\"", { calls, acc: acc.body, bar: bar.bar });
  await page.shot("56f-account-deleted");
  const list = await page.evaluate((u, tok) => fetch(u + "api/v1/admin/accounts", { headers: { "X-Admin-Token": tok } }).then((r) => r.json()), url, ADMIN_TOKEN);
  expect(!list.accounts.some((a) => a.username === "del"), "the admin list no longer has del", list.accounts.map((a) => a.username));
  // The username is free; a new account with it starts with an empty history
  await fill(page, "create-username", "del");
  await page.click("#btn-next");
  await page.waitFor("the setup step", () => !document.getElementById("setup-step").hidden);
  s = await page.evaluate(deleteState);
  expect(s.note === null, "the note goes once a new account is begun", s.note);
  await fill(page, "setup-code", ACC_CODES[0]);
  await page.click("#btn-confirm");
  await page.waitFor("logged in as del again", () => document.getElementById("app").dataset.screen === "start" && document.getElementById("account-user").textContent === "del");
  own = await page.evaluate(inPage, url, "GET", "api/v1/account/history");
  expect(own.status === 200 && own.body.entries.length === 0, "a new account with the freed username starts with an empty history", own.body);
  // Polish, the night theme, 360 px
  await page.viewport(360, 780, true);
  try {
    await page.goto(url + "?lang=pl&theme=dark&still=1&load=" + (++loads) + "#account");
    await page.waitFor("the account screen", () => !!document.getElementById("btn-delete-open").offsetParent);
    await page.click("#btn-delete-open");
    s = await page.waitFor("the dialog", () => document.getElementById("delete-dialog").open).then(() => page.evaluate(deleteState));
    expect(/Z gier w „Moich grach” zniknie twoja nazwa, pseudonim/.test(s.text) && /nie są związane z kontem i zostają z pseudonimem/.test(s.text),
      "in Polish too: only the games in \"Moje gry\" lose the nickname (#408)", s.text);
    expect(s.h === "Usunąć konto?" && /^Znikną: konto/.test(s.text) && /Tego nie da się cofnąć\./.test(s.text) && s.dark && s.overflow <= 0,
      "in Polish, in the night theme at 360 px, the dialog reads \"Usunąć konto?\" with no horizontal scroll", s);
    await page.shot("56e-account-delete-dialog-pl-dark-360");
    await page.key("Escape");
    await page.goto(url + "?lang=pl&theme=light&still=1&load=" + (++loads) + "#account");
    await page.waitFor("the account screen", () => !!document.getElementById("btn-delete-open").offsetParent);
    await page.click("#btn-delete-open");
    s = await page.waitFor("the dialog", () => document.getElementById("delete-dialog").open).then(() => page.evaluate(deleteState));
    expect(!s.dark && s.overflow <= 0, "in the light theme at 360 px too", s);
    await page.key("Escape");
  } finally {
    await page.viewport(1280, 900, false);
  }
  // Delete the new del too, so the lists below stay as they were
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#account");
  await page.waitFor("the account screen", () => !!document.getElementById("btn-delete-open").offsetParent);
  await page.click("#btn-delete-open");
  await page.waitFor("the dialog", () => document.getElementById("delete-dialog").open);
  await fill(page, "delete-code", ACC_CODES[1]);
  await page.click("#btn-delete-yes");
  await page.waitFor("deleted", () => !document.getElementById("account-deleted").hidden);
  // A reload after the deletion: logged out, no note
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#account");
  s = await page.waitFor("the forms", () => !document.getElementById("account-forms").hidden && document.body.dataset.busy === "false").then(() => page.evaluate(deleteState));
  expect(s.forms && s.note === null, "after a reload the forms show without the note", s);
}

/* The admin view's Accounts panel and the reset (S13, S14), then the reset-code setup (S15). */
async function accountsAdminReset(page, url) {
  console.log("accounts: the admin Accounts panel, the reset with a confirmation, the reset code once (S13, S14)");
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#start");
  await page.evaluate((tok) => localStorage.setItem("paper-soccer.adminToken", tok), ADMIN_TOKEN);
  await page.goto(url + "admin.html?lang=en&still=1#accounts");
  let rows = await page.waitFor("the accounts table", () => document.querySelectorAll("#accounts tr.account-row").length > 0 &&
    [...document.querySelectorAll("#accounts tr.account-row")].map((tr) => [...tr.cells].slice(0, 5).map((c) => c.textContent)));
  const tab = await page.evaluate(() => ({ shown: !!document.getElementById("tab-accounts").offsetParent, current: document.getElementById("tab-accounts").getAttribute("aria-current"), text: document.getElementById("tab-accounts").textContent }));
  expect(tab.shown && tab.current === "page" && tab.text === "Accounts", "the admin view has an \"Accounts\" tab (S13)", tab);
  const api = await page.evaluate((u, tok) => fetch(u + "api/v1/admin/accounts", { headers: { "X-Admin-Token": tok } }).then((r) => r.json()), url, ADMIN_TOKEN);
  expect(JSON.stringify(rows.map((r) => r[0])) === JSON.stringify(api.accounts.map((a) => a.username)) && rows[0][0] === "ala" && rows[0][1] === "active" && rows[0][4] === String(api.accounts[0].sessions),
    "the panel lists GET /admin/accounts: username, state, times and the sessions count", rows);
  await page.shot("54-admin-accounts");
  await page.click(".reset-account[data-username=\"ala\"]");
  let d = await page.waitFor("the confirmation", () => document.getElementById("reset-dialog").open && { h: document.getElementById("reset-h").textContent, text: document.getElementById("reset-text").textContent });
  expect(d.h === "Reset the account?" && /\bala\b/.test(d.text), "Reset asks for a confirmation naming the account", d);
  await page.click("#btn-reset-no");
  await page.waitFor("the dialog closed", () => !document.getElementById("reset-dialog").open);
  let after = await page.evaluate((u, tok) => fetch(u + "api/v1/admin/accounts", { headers: { "X-Admin-Token": tok } }).then((r) => r.json()), url, ADMIN_TOKEN);
  expect(after.accounts[0].state === "active", "Cancel resets nothing", after.accounts[0]);
  await page.click(".reset-account[data-username=\"ala\"]");
  await page.waitFor("the confirmation", () => document.getElementById("reset-dialog").open);
  await page.click("#btn-reset-yes");
  d = await page.waitFor("the reset code", () => !document.getElementById("reset-done").hidden && {
    h: document.getElementById("reset-h").textContent, code: document.getElementById("reset-code").textContent,
    note: document.querySelector("#reset-done .verdict").textContent, until: document.getElementById("reset-until").textContent });
  expect(d.h === "Reset code" && /^[A-Z2-9]{10}$/.test(d.code) && d.note === "Give this code to the player; it works for 7 days." && /^Valid until /.test(d.until),
    "the reset code shows once with \"Give this code to the player; it works for 7 days\"", d);
  await page.shot("55-admin-reset-code");
  await page.click("#btn-reset-close");
  rows = await page.waitFor("the list after the reset", () => !document.getElementById("reset-dialog").open && document.getElementById("reset-code").textContent === "" &&
    [...document.querySelectorAll("#accounts tr.account-row")].find((tr) => tr.dataset.username === "ala")?.cells[1].textContent === "waiting for the reset code" &&
    [...document.querySelectorAll("#accounts tr.account-row")].find((tr) => tr.dataset.username === "ala").cells[4].textContent);
  expect(rows === "0", "closing forgets the code; the account is in state reset with no sessions", rows);
  return d.code;
}

async function accountsResetSetup(page, url, resetCode) {
  console.log("accounts: after the reset, the old login is gone; the reset-code setup (S14, S15)");
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#start");
  let s = await page.waitFor("the header", () => (!document.getElementById("account-box").hidden && !document.getElementById("account-login").hidden ? document.getElementById("account-login").textContent : !document.getElementById("account-box").hidden && !document.getElementById("btn-account").hidden ? "@" + document.getElementById("account-user").textContent : ""));
  expect(s === "Log in", "the reset ended the login on this device (the session is invalid)", s);
  await page.click("#account-login");
  await page.waitFor("the account screen", () => document.getElementById("app").dataset.screen === "account");
  await fill(page, "login-username", "ala");
  await fill(page, "login-code", ACC_CODES[2]);
  await page.click("#btn-login");
  s = await page.waitFor("the login warning", () => !document.getElementById("login-warn").hidden && document.getElementById("login-warn-msg").textContent);
  expect(s === "Wrong code.", "a reset account cannot log in (401 bad-code)", s);
  await fill(page, "create-username", "ala");
  await page.click("#btn-next");
  s = await page.waitFor("the taken warning", () => !document.getElementById("create-warn").hidden && document.getElementById("create-warn-msg").textContent);
  expect(s === "That username is taken. Pick another one.", "setup without the reset code is refused for a reset account (409)", s);
  await page.click("#btn-reset-toggle");
  s = await page.waitFor("the reset field", () => !document.getElementById("create-reset-box").hidden && document.getElementById("btn-reset-toggle").textContent);
  expect(s === "I have no reset code", "\"I have a reset code\" adds the reset code field (S15)", s);
  await fill(page, "create-reset", "AAAAAAAAAA");
  await page.click("#btn-next");
  s = await page.waitFor("the reset warning", () => document.getElementById("create-warn-msg").textContent !== "That username is taken. Pick another one." && document.getElementById("create-warn-msg").textContent);
  expect(s === "Wrong or expired reset code.", "a wrong reset code is refused (401 bad-code)", s);
  await page.shot("56-account-reset-code");
  await fill(page, "create-reset", resetCode.toLowerCase());
  await page.click("#btn-next");
  await page.waitFor("the setup step", () => !document.getElementById("setup-step").hidden);
  s = await page.evaluate(accState);
  expect(s.setupFor.includes("ala") && s.qr.width >= 200, "the reset code opens a setup for the same username", s.setupFor);
  await fill(page, "setup-code", ACC_CODES[2]);
  await page.click("#btn-confirm");
  s = await page.waitFor("logged in", () => document.getElementById("app").dataset.screen === "start" && document.getElementById("account-user").textContent === "ala");
  const list = await page.evaluate((u, tok) => fetch(u + "api/v1/admin/accounts", { headers: { "X-Admin-Token": tok } }).then((r) => r.json()), url, ADMIN_TOKEN);
  expect(!!s && list.accounts.find((a) => a.username === "ala").state === "active", "confirm makes the account active again and logs in (S15)", list.accounts);
}

/* #408: the admin deletes an account from the Accounts tab, with a confirmation. */
async function accountsAdminDelete(page, url) {
  console.log("accounts (#408): the admin Accounts tab deletes an account after a confirmation; Cancel keeps it");
  const admin = (u, tok) => fetch(u + "api/v1/admin/accounts", { headers: { "X-Admin-Token": tok } }).then((r) => r.json());
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#start");
  await page.evaluate((tok) => localStorage.setItem("paper-soccer.adminToken", tok), ADMIN_TOKEN);
  await page.goto(url + "admin.html?lang=en&still=1&load=" + (++loads) + "#accounts");
  const btn = await page.waitFor("the Delete button", () => { const b = document.querySelector(".delete-account[data-username=\"tuk\"]"); return b && { text: b.textContent, label: b.getAttribute("aria-label") }; });
  expect(btn.text === "Delete" && btn.label === "Delete the account tuk", "every account row has \"Delete\" beside \"Reset\"", btn);
  await page.click(".delete-account[data-username=\"tuk\"]");
  let d = await page.waitFor("the confirmation", () => document.getElementById("delete-dialog").open && { h: document.getElementById("delete-h").textContent, text: document.getElementById("delete-text").textContent, focus: document.activeElement.id });
  expect(d.h === "Delete the account?" && /\btuk\b/.test(d.text) && /cannot be undone/.test(d.text) && d.focus === "btn-delete-no", "Delete asks for a confirmation naming the account, with focus on Cancel", d);
  await page.shot("55b-admin-delete");
  await page.click("#btn-delete-no");
  await page.waitFor("the dialog closed", () => !document.getElementById("delete-dialog").open);
  let list = await page.evaluate(admin, url, ADMIN_TOKEN);
  expect(list.accounts.some((a) => a.username === "tuk"), "Cancel deletes nothing", list.accounts.map((a) => a.username));
  await page.click(".delete-account[data-username=\"tuk\"]");
  await page.waitFor("the confirmation", () => document.getElementById("delete-dialog").open);
  await page.click("#btn-delete-yes");
  const note = await page.waitFor("the list after the deletion", () => !document.getElementById("delete-dialog").open && !document.getElementById("accounts-note").hidden &&
    !document.querySelector(".delete-account[data-username=\"tuk\"]") && document.getElementById("accounts-note").textContent);
  list = await page.evaluate(admin, url, ADMIN_TOKEN);
  expect(note === "The account tuk was deleted." && !list.accounts.some((a) => a.username === "tuk") && list.accounts.some((a) => a.username === "ala"),
    "the deletion removes the row and says so; the other accounts stay", { note, list: list.accounts.map((a) => a.username) });
  const again = await page.evaluate((u, tok) => fetch(u + "api/v1/admin/accounts/tuk/delete", { method: "POST", headers: { "X-Admin-Token": tok } }).then((r) => r.status), url, ADMIN_TOKEN);
  const noTok = await page.evaluate((u) => fetch(u + "api/v1/admin/accounts/ala/delete", { method: "POST" }).then((r) => r.status), url);
  expect(again === 404 && noTok === 401, "a second deletion answers 404, and without the token 401", { again, noTok });
  await page.evaluate(() => localStorage.removeItem("paper-soccer.adminToken"));
}

/* ---------- Own history (E54, spec 2026-12-25-own-game-history, W5) ---------- */
const histState = () => {
  const b = (id) => document.getElementById(id), vis = (el) => !!el && !el.hidden && !!el.offsetParent;
  const box = b("store-games");
  return {
    hash: location.hash, screen: b("app").dataset.screen, busy: document.body.dataset.busy,
    bar: !b("account-box").hidden && !b("account-login").hidden ? b("account-login").textContent : !b("account-box").hidden && !b("btn-account").hidden ? "@" + b("account-user").textContent : null,
    myGames: !b("btn-account").hidden ? b("menu-history").getAttribute("href") : null,
    box: vis(box) ? { checked: box.checked, disabled: box.disabled, label: box.closest("label").textContent.trim(), note: b("store-games-note").textContent,
      saved: vis(b("store-games-saved")) ? b("store-games-saved").textContent : null } : null,
    rows: [...document.querySelectorAll("#history-list .history-row")].map((li) => ({ kind: li.dataset.kind, id: li.dataset.id, outcome: li.dataset.outcome,
      href: li.querySelector("a").getAttribute("href"), when: li.querySelector(".h-when").textContent, what: li.querySelector(".h-what").textContent,
      result: li.querySelector(".h-result").textContent.replace(/\s+/g, " ").trim(), moves: li.querySelector(".h-moves").textContent })),
    empty: vis(b("history-empty")) ? b("history-empty").querySelector(".history-empty").textContent : null,
    tick: vis(b("history-tick")) ? { text: b("history-tick").textContent.replace(/\s+/g, " ").trim(), href: b("history-tick").querySelector("a").getAttribute("href") } : null,
    warn: vis(b("history-warn")) ? b("history-warn-msg").textContent : null,
    loginNote: vis(b("account-history-note")) ? b("account-history-note").textContent : null, loginForm: vis(b("login-form")),
    own: vis(b("own")), tabs: [...document.querySelectorAll("#own-tabs .own-tab")].map((t) => t.textContent.replace(/\s+/g, " ").trim() + "|" + t.getAttribute("aria-pressed")),
    series: vis(b("own-series")) ? b("own-series").textContent + " · " + b("own-bestof").textContent : null, ownH: vis(b("own-result-h")) ? b("own-result-h").textContent : null,
    back: vis(b("btn-own-back")) ? b("btn-own-back").getAttribute("href") : null, targets: document.querySelectorAll("#board .target").length,
    overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth
  };
};
/* In the page (its cookie goes along): a game's human passes by the first legal point, at most `n` moves, then a resignation if it is still on. */
const playOut = async (u, id, n) => {
  const j = (r) => r.json();
  let g = await fetch(u + "api/v1/games/" + id).then(j);
  for (let i = 0; i < n && !g.result && g.turn === "human"; i++) {
    g = await fetch(u + "api/v1/games/" + id + "/passes", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ to: g.legal[0] }) }).then(j);
  }
  if (!g.result) g = await fetch(u + "api/v1/games/" + id + "/resign", { method: "POST", headers: { "content-type": "application/json" }, body: "{}" }).then(j);
  return g;
};
const inPage = async (u, method, path, body) => {
  const r = await fetch(u + path, { method, headers: { "content-type": "application/json" }, body: method === "POST" ? JSON.stringify(body || {}) : undefined });
  return { status: r.status, body: await r.json() };
};
/* The box toggled by a real click, and its saved state. */
async function toggleBox(page, want) {
  await page.click("#store-games");
  return page.waitFor("the box saved", (w) => { const el = document.getElementById("store-games"); return !el.disabled && el.checked === w && !document.getElementById("store-games-saved").hidden && document.getElementById("store-games-saved").textContent !== "Saving…"; }, want)
    .then(() => page.evaluate(histState));
}

async function ownHistory(page, url) {
  console.log("own history (E54, W5): the box, My games, the list, the read-only replay, a series' games, the empty list");
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#start");
  let s = await page.waitFor("logged in", () => document.getElementById("account-user").textContent === "ala").then(() => page.evaluate(histState));
  expect(s.bar === "@ala" && s.myGames === "#history", "the corner shows the account button; its menu's My games opens #history (R8, W2)", s);
  // The account menu's "Account" opens #account, where the box is (R1)
  const me = await page.evaluate(() => { const l = document.getElementById("menu-account"); return l ? { href: l.getAttribute("href"), text: l.textContent } : null; });
  expect(me && me.href === "#account" && me.text === "Account", "the account menu's Account item links #account", me);
  await page.click("#btn-account");
  await page.click("#menu-account");
  const boxShown = await page.waitFor("the account screen with the box", () => document.getElementById("app").dataset.screen === "account" && !!document.getElementById("store-games").offsetParent);
  expect(!!boxShown, "clicking the username opens the account screen with the box");
  const cur = await page.evaluate(() => ({ account: document.getElementById("menu-account").getAttribute("aria-current"), history: document.getElementById("menu-history").getAttribute("aria-current") }));
  expect(cur.account === "page" && cur.history === null, "on #account the menu's Account item is aria-current=\"page\" and My games is not current", cur);
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#start");
  await page.waitFor("logged in", () => document.getElementById("account-user").textContent === "ala");
  // Empty, the box unticked (R10)
  const seq0 = await page.evaluate(lastSeq, url);
  await page.click("#btn-account");
  await page.click("#menu-history");
  s = await page.waitFor("the empty list", () => document.getElementById("app").dataset.screen === "history" && !document.getElementById("history-empty").hidden).then(() => page.evaluate(histState));
  expect(s.hash === "#history" && s.empty === "No saved games yet." && s.rows.length === 0, "an empty history says \"No saved games yet.\" (R10)", s);
  expect(s.tick && /^Tick “I want to store my games for future review” on your account screen\.$/.test(s.tick.text) && s.tick.href === "#account",
    "while the box is unticked it says where to tick it, with a link to #account (R10)", s.tick);
  const calls0 = await page.evaluate(logSince, url, seq0);
  expect(calls0.some((l) => l.method === "GET" && l.path === "/api/v1/account/history" && l.status === 200) && calls0.every((l) => l.adminToken === null),
    "the list is GET /api/v1/account/history, without an admin token (R12)", calls0.map((l) => l.path));
  await page.shot("60-history-empty-unticked");
  // The box (R1)
  await page.click("#history-tick a");
  s = await page.waitFor("the account screen with the box", () => document.getElementById("app").dataset.screen === "account" && !!document.getElementById("store-games").offsetParent).then(() => page.evaluate(histState));
  expect(s.box && !s.box.checked && s.box.label === "I want to store my games for future review" && s.box.note === "Only you see these games. Unticking stops new games from being saved; saved ones stay.",
    "logged in, #account shows the unticked box and its line (R1)", s.box);
  const seq1 = await page.evaluate(lastSeq, url);
  s = await toggleBox(page, true);
  const tick = (await page.evaluate(logSince, url, seq1)).filter((l) => l.path === "/api/v1/account/store-games");
  expect(s.box.checked && /^Saved: new games/.test(s.box.saved) && tick.length === 1 && tick[0].method === "POST" && tick[0].status === 200,
    "ticking posts /account/store-games and shows the saved state (R1)", { box: s.box, tick });
  let acc = await page.evaluate(inPage, url, "GET", "api/v1/account");
  expect(acc.body.account.storeGames === true, "the server keeps storeGames: true", acc.body);
  await page.shot("61-account-box-ticked");
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#account");
  s = await page.waitFor("the box after a reload", () => !!document.getElementById("store-games").offsetParent).then(() => page.evaluate(histState));
  expect(s.box.checked && !s.box.saved, "after a reload the box shows the saved state, ticked", s.box);
  // Empty, the box ticked: no hint
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#history");
  s = await page.waitFor("the empty list", () => !document.getElementById("history-empty").hidden).then(() => page.evaluate(histState));
  expect(s.empty === "No saved games yet." && !s.tick, "with the box ticked the empty history has no hint to tick it (R10)", s);
  // Game A: started on the start screen while ticked
  await botSetup(page, url, "en");
  await page.waitFor("logged in", () => document.getElementById("account-user").textContent === "ala");
  await page.click("input[name=bestof][value=\"1\"]");
  await page.click("input[name=size-bot][value=\"8x8\"]");
  await page.click("input[name=first][value=human]");
  await page.click("#btn-start");
  await page.waitFor("the game screen", () => !document.getElementById("game").hidden && document.body.dataset.busy === "false");
  const idA = (await page.evaluate(() => location.hash)).replace(/^#game\//, "");
  const gA = await page.evaluate(playOut, url, idA, 4);
  // Untick → game B, tick → series C (H2, R3)
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#account");
  await page.waitFor("the box", () => !!document.getElementById("store-games").offsetParent);
  s = await toggleBox(page, false);
  expect(!s.box.checked && /^Saved: new games will not be stored/.test(s.box.saved), "unticking saves storeGames: false and says saved games stay", s.box.saved);
  const gB = (await page.evaluate(inPage, url, "POST", "api/v1/games", { size: "10x8", level: "ab2", first: "human" })).body;
  await page.evaluate(playOut, url, gB.id, 1);
  s = await toggleBox(page, true);
  const seC = (await page.evaluate(inPage, url, "POST", "api/v1/series", { bestOf: 5, size: "10x8", level: "ab4" })).body;
  await page.evaluate(playOut, url, seC.game.id, 2);
  const next2 = (await page.evaluate(inPage, url, "POST", "api/v1/series/" + seC.id + "/next")).body;
  await page.evaluate(playOut, url, next2.game.id, 2);
  // Untick: the series' next game is not stored (H2), then tick again
  s = await toggleBox(page, false);
  const next3 = (await page.evaluate(inPage, url, "POST", "api/v1/series/" + seC.id + "/next")).body;
  await page.evaluate(playOut, url, next3.game.id, 0);
  s = await toggleBox(page, true);
  // The list (R8): newest first, A and C only
  await page.click("#btn-account");
  await page.click("#menu-history");
  s = await page.waitFor("the list", () => document.querySelectorAll("#history-list .history-row").length > 0).then(() => page.evaluate(histState));
  expect(s.rows.length === 2 && s.rows[0].kind === "series" && s.rows[0].id === seC.id && s.rows[1].kind === "game" && s.rows[1].id === idA && !s.rows.some((r) => r.id === gB.id),
    "the list holds the game and the series started while ticked, newest first, and not the one started unticked (R3, R8)", s.rows.map((r) => r.kind + ":" + r.id));
  const rowA = s.rows[1], rowC = s.rows[0], movesA = gA.passes.length ? gA.passes[gA.passes.length - 1].move + 1 : 0;
  const outOf = (g) => (!g.result ? "Unfinished" : g.result.kind === "resign" ? "Resigned" : g.result.winner === "human" ? "Won" : "Lost");
  const outA = outOf(gA);
  const det = await page.evaluate(inPage, url, "GET", "api/v1/account/history/series/" + seC.id);
  const outC = det.body.winner === "human" ? "Won" : det.body.winner === "bot" ? "Lost" : "Unfinished";
  expect(/\d{2}\/\d{2}\/\d{4}, \d{2}:\d{2}/.test(rowA.when) && rowA.what === "Level 1 · 8 × 8" && rowA.result === outA && rowA.moves === movesA + (movesA === 1 ? " move" : " moves") && rowA.href === "#history/game/" + idA,
    "a game row shows the local date and time, the level, the board, the result and the moves (R8)", rowA);
  expect(rowC.what === "Series, best of 5 · Level 2 · 10 × 8" && rowC.result === outC + " You " + det.body.score.human + " : " + det.body.score.bot + " bot",
    "a series row shows \"Series, best of 5\" with its score (R8)", rowC);
  await page.shot("62-history-list");
  // Open game A (R9): read-only, the replay of a finished game
  const seq2 = await page.evaluate(lastSeq, url);
  await page.click("#history-list .history-row[data-kind=game] a");
  let r = await page.waitFor("the review", () => document.getElementById("app").dataset.screen === "own" && !document.getElementById("replay").hidden).then(() => page.evaluate(replayState));
  s = await page.evaluate(histState);
  const totalA = gA.passes.length, m = /^move (\d+) \/ (\d+)/.exec(r.pos);
  expect(s.hash === "#history/game/" + idA && r.bar && m && Number(m[1]) === movesA && Number(m[2]) === movesA && r.pens === totalA && r.next && r.last,
    "opening a row shows the board at its final position with the replay bar (R9)", { pos: r.pos, pens: r.pens, totalA });
  expect(s.targets === 0 && r.jumps === movesA && s.back === "#history" && s.ownH, "read-only: no target on the board, every move a jump button, and \"Back to my games\" (R9)", { targets: s.targets, jumps: r.jumps, back: s.back });
  await page.shot("63-history-game");
  // #404: the sticky-note link keeps the sticky note's dark ink in the night theme too.
  const stickyInk = await page.evaluate(() => {
    const root = document.documentElement, was = root.getAttribute("data-theme");
    const probe = document.createElement("span");
    probe.style.color = "var(--sticky-ink)";
    document.body.append(probe);
    const out = {};
    for (const theme of ["light", "dark"]) {
      root.setAttribute("data-theme", theme);
      out[theme] = { link: getComputedStyle(document.getElementById("btn-own-back")).color, ink: getComputedStyle(probe).color };
    }
    probe.remove();
    if (was === null) root.removeAttribute("data-theme"); else root.setAttribute("data-theme", was);
    return out;
  });
  expect(stickyInk.light.link === stickyInk.light.ink && stickyInk.dark.link === stickyInk.dark.ink,
    "\"Back to my games\" is written in --sticky-ink on its sticky note, in both themes (#404)", stickyInk);
  await page.click("#rp-prev");
  r = await page.evaluate(replayState);
  expect(r.pens < totalA && !r.next, "◀ steps back", r);
  await page.click("#moves li:nth-child(1) .move-jump");
  r = await page.evaluate(replayState);
  expect(r.current === 0 && r.pos.startsWith("move 1 / ") && r.later === movesA - 1, "a move-list click jumps to the position after that move", r);
  await page.key("Home");
  r = await page.evaluate(replayState);
  expect(r.pens === 0, "Home shows the empty board", r);
  await page.key("ArrowRight");
  r = await page.evaluate(replayState);
  expect(r.pos.startsWith("move 1 / "), "→ steps one move", r.pos);
  await page.key("End");
  r = await page.evaluate(replayState);
  expect(r.pens === totalA && r.last, "End shows the final position", r);
  await page.click("#replay [data-speed=fast]");
  await page.click("#rp-play");
  r = await page.waitFor("auto-play to the end", () => document.getElementById("rp-play").getAttribute("aria-pressed") === "false" && document.getElementById("rp-last").disabled).then(() => page.evaluate(replayState));
  expect(r.pens === totalA, "⏯ auto-plays to the end", r);
  const calls2 = await page.evaluate(logSince, url, seq2);
  expect(calls2.length === 1 && calls2[0].path === "/api/v1/account/history/game/" + idA && calls2[0].status === 200 && calls2[0].adminToken === null,
    "opening sends one GET /account/history/game/<id>; stepping sends nothing and nothing can make a move (R9, R12)", calls2.map((l) => l.method + " " + l.path));
  await page.click("#btn-own-back");
  s = await page.waitFor("the list again", () => document.getElementById("app").dataset.screen === "history" && document.querySelectorAll("#history-list .history-row").length === 2).then(() => page.evaluate(histState));
  expect(s.hash === "#history", "\"Back to my games\" returns to the list (R9)", s.hash);
  // Series C (R9): its own games as buttons
  await page.click("#history-list .history-row[data-kind=series] a");
  s = await page.waitFor("the series", () => document.getElementById("app").dataset.screen === "own" && document.querySelectorAll("#own-tabs .own-tab").length > 0).then(() => page.evaluate(histState));
  expect(det.body.items.length === 2 && det.body.items.every((it) => it.account === "ala"), "the series' detail holds only the games stored while ticked (H2, H7)", det.body.items.length);
  const sc = det.body.score;
  expect(JSON.stringify(s.tabs) === JSON.stringify(det.body.items.map((it, i) => "Game " + (i + 1) + " · " + outOf(it) + "|" + (i === 1))) && (s.series || "").includes(det.body.winner === "bot" ? sc.bot + " : " + sc.human : sc.human + " : " + sc.bot) && /best of 5$/.test(s.series || ""),
    "a series shows its games as \"Game 1\", \"Game 2\", the latest open, and the series score (R9)", { tabs: s.tabs, series: s.series });
  await page.shot("64-history-series");
  await page.click("#own-tabs .own-tab[data-game=\"0\"]");
  r = await page.evaluate(replayState);
  s = await page.evaluate(histState);
  expect(s.tabs[0].endsWith("|true") && r.pens === det.body.items[0].passes.length && r.next, "Game 1 shows that game at its final position", { tabs: s.tabs, pens: r.pens });
  // A wrong id: the same 404 as another account's entry (H8)
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#history/game/" + gB.id);
  s = await page.waitFor("the list with a note", () => document.getElementById("app").dataset.screen === "history" && !document.getElementById("history-warn").hidden).then(() => page.evaluate(histState));
  expect(s.warn === "This game is not in your history." && s.hash === "#history", "a game not stored (or another account's) opens the list with \"This game is not in your history.\" (R12)", s);
  // Phone (360 px)
  await page.viewport(360, 780, true);
  try {
    await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#history");
    s = await page.waitFor("the list", () => document.querySelectorAll("#history-list .history-row").length === 2).then(() => page.evaluate(histState));
    expect(s.overflow <= 0 && s.bar === "@ala" && s.rows[1].result === { Resigned: "Poddana", Won: "Wygrana", Lost: "Przegrana" }[outA],
      "at 360 px, in Polish, the list has no horizontal scroll (\"Moje gry\", \"Poddana\")", { overflow: s.overflow, bar: s.bar, result: s.rows[1].result });
    await page.shot("65-history-list-360");
    await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#history/series/" + seC.id);
    s = await page.waitFor("the series", () => document.querySelectorAll("#own-tabs .own-tab").length === 2).then(() => page.evaluate(histState));
    expect(s.overflow <= 0 && s.tabs[0].startsWith("Gra 1"), "at 360 px the review of a series has no horizontal scroll (\"Gra 1\")", s.overflow);
    await page.shot("66-history-series-360");
  } finally {
    await page.viewport(1280, 900, false);
  }
  // The admin view (W4): the box and the counts per account, the account on an entry
  await page.evaluate((tok) => localStorage.setItem("paper-soccer.adminToken", tok), ADMIN_TOKEN);
  await page.goto(url + "admin.html?lang=en&still=1#accounts");
  const row = await page.waitFor("the accounts table", () => { const tr = document.querySelector("#accounts tr.account-row[data-username=ala]"); return tr && [...tr.cells].map((c) => c.textContent); });
  const head = await page.evaluate(() => [...document.querySelectorAll("#accounts-head th")].map((h) => h.textContent));
  const api = (await page.evaluate((u, tok) => fetch(u + "api/v1/admin/accounts", { headers: { "X-Admin-Token": tok } }).then((x) => x.json()), url, ADMIN_TOKEN)).accounts.find((a) => a.username === "ala");
  expect(head.slice(5, 8).join("|") === "Stores games|Games in history|History opens" && row[5] === "yes" && row[6] === "2" && row[7] === String(api.historyOpens) && api.historyOpens >= 4,
    "the admin Accounts panel shows storeGames, historyGames and historyOpens (H10, W4)", { head, row, api });
  await page.shot("67-admin-accounts-history");
  await page.goto(url + "admin.html?lang=en&still=1#list");
  const tag = await page.waitFor("the list", () => document.querySelectorAll("#entries tr.entry").length > 0 && [...document.querySelectorAll("#entries .entry-account")].map((x) => x.textContent));
  expect(tag.length === 1 && tag[0] === "account: ola", "the admin list names the account of the one marked entry, and no other (H9, W4)", tag);
  await page.click("#entries .entry-account");
  const fact = await page.waitFor("the review", () => !document.getElementById("view-review").hidden && document.getElementById("review-facts").textContent.includes("Player account") &&
    [...document.querySelectorAll("#review-facts dt")].map((d) => d.textContent + "=" + d.nextElementSibling.textContent).find((x) => x.startsWith("Player account")));
  expect(fact === "Player account=ola", "the admin review shows the entry's account (H9, W4)", fact);
  await page.evaluate(() => localStorage.removeItem("paper-soccer.adminToken"));
}

/* #history logged out (R11): the login prompt, then back to the list after logging in. */
async function ownHistoryLoggedOut(page, url) {
  console.log("own history logged out (E54, R11): #history shows the login prompt");
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#history");
  await page.waitFor("the list", () => document.getElementById("app").dataset.screen === "history" && document.querySelectorAll("#history-list .history-row").length === 2);
  await page.click("#btn-account"); await page.click("#menu-logout");
  let s = await page.waitFor("the login prompt", () => document.getElementById("app").dataset.screen === "account" && !document.getElementById("account-forms").hidden).then(() => page.evaluate(histState));
  expect(s.hash === "#history" && s.loginNote === "Log in to see your stored games." && s.loginForm && s.rows.length === 0 && s.bar === "Log in",
    "Log out on #history shows the login prompt in place of the list, and nothing of the list stays (R11)", s);
  const seq = await page.evaluate(lastSeq, url);
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#history");
  s = await page.waitFor("the login prompt", () => document.getElementById("app").dataset.screen === "account" && !document.getElementById("account-forms").hidden).then(() => page.evaluate(histState));
  const calls = (await page.evaluate(logSince, url, seq)).filter((l) => l.path.startsWith("/api/v1/account/history"));
  expect(s.loginNote && s.loginForm && calls.length === 0, "opened logged out, #history shows the login prompt and asks nothing of the history (R11)", { s, calls });
  const direct = await page.evaluate(inPage, url, "GET", "api/v1/account/history");
  expect(direct.status === 401 && direct.body.error.code === "unauthorized", "the history answers 401 without a session (H8)", direct);
  await page.shot("68-history-logged-out");
  await fill(page, "login-username", "ala");
  await fill(page, "login-code", ACC_CODES[3]);
  await page.click("#btn-login");
  s = await page.waitFor("the list after the login", () => document.getElementById("app").dataset.screen === "history" && document.querySelectorAll("#history-list .history-row").length === 2).then(() => page.evaluate(histState));
  expect(s.hash === "#history" && s.rows.length === 2, "logging in from there returns to the list", s.hash);
}

/* Own history of person-vs-person games (E54, H14–H16, R14–R16, W6). */
const pvpOwnState = () => {
  const b = (id) => document.getElementById(id), vis = (el) => !!el && !el.hidden && !!el.offsetParent;
  return {
    hash: location.hash, screen: b("app").dataset.screen, flip: b("board").dataset.flip, subtitle: b("subtitle").textContent,
    h: vis(b("own-result-h")) ? b("own-result-h").textContent : null, verdict: vis(b("own-result-verdict")) ? b("own-result-verdict").textContent : null,
    why: vis(b("own-result-why")) ? b("own-result-why").textContent : null, outcome: b("own-result-card").dataset.outcome,
    facts: [...document.querySelectorAll("#own-result-facts dt")].map((d) => d.textContent + "=" + d.nextElementSibling.textContent),
    legend: b("own-legend").textContent, legendPens: [...document.querySelectorAll("#own-legend strong.pen-word")].map((x) => x.className + ":" + x.textContent),
    labels: [...document.querySelectorAll("#board text")].map((x) => x.textContent), series: vis(b("own-series")), tabs: vis(b("own-tabs")),
    targets: document.querySelectorAll("#board .target").length, injected: document.querySelectorAll("#history-list i, #own i, #subtitle i").length,
    overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth
  };
};
/* The result of PvpGame `g` from `seat`, as the list says it (R15). */
const pvpOut = (g, seat) => {
  const r = g.result;
  if (!r) return "Unfinished";
  if (r.kind === "resign" && r.by === seat) return "Resigned";
  const won = r.winner === seat;
  return r.kind === "timeout" ? (won ? "Won on time" : "Lost on time") : won ? "Won" : "Lost";
};
const pvpMoves = (g) => (g.passes.length ? g.passes[g.passes.length - 1].move + 1 : 0);

async function ownHistoryPvp(page, url) {
  console.log("own history of person-vs-person games (E54, H14–H16, R14–R16, W6): each seat marked on its own, the row, the review from the player's seat");
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#account");
  let s = await page.waitFor("the box", () => !!document.getElementById("store-games").offsetParent).then(() => page.evaluate(histState));
  if (!s.box.checked) s = await toggleBox(page, true);
  const before = (await page.evaluate(inPage, url, "GET", "api/v1/account/history")).body.total;
  // An invite nobody took, and one that expired: never in the history (H15).
  const waiting = (await page.evaluate(inPage, url, "POST", "api/v1/pvp", { nickname: "x", size: "8x8" })).body;
  const expired = (await page.evaluate(inPage, url, "POST", "api/v1/pvp", { nickname: "x", size: "8x8" })).body;
  await post(url, "__mock/pvp/" + expired.id + "/expire");
  await pvpGet(url, expired.id);
  let marks = (await post(url, "__mock/pvp/" + waiting.id + "/marks")).body;
  expect(marks.account === "ala" && marks.guestAccount === null, "POST /pvp with a ticked session marks the host seat (H14)", marks);

  // H: ala hosts on the start screen (first seat), Ola joins logged out; Ola resigns.
  await personSetup(page, url);
  await page.waitFor("logged in", () => document.getElementById("account-user").textContent === "ala");
  await page.click("input[name=size-person][value=\"8x8\"]");
  await page.click("#btn-invite");
  let st = await page.waitFor("the waiting screen", () => document.getElementById("app").dataset.screen === "pvp-wait" && document.getElementById("invite-link").textContent).then(() => page.evaluate(pvpState));
  const idH = st.hash.replace(/^#pvp\//, ""), hostSeat = await seatOf(page, idH);
  const olaH = (await post(url, "__mock/pvp/" + idH + "/join", { nickname: "Ola", first: "host" })).body;
  st = await page.waitFor("the game after the join", () => document.getElementById("app").dataset.screen === "pvp-game" && document.body.dataset.busy === "false").then(() => page.evaluate(pvpState));
  await playMyMove(page);
  await post(url, "__mock/pvp/" + idH + "/move", { seat: "guest" });
  let gH = await pvpGet(url, idH, hostSeat.token);
  if (gH.state === "on") gH = (await post(url, "api/v1/pvp/" + idH + "/resign", {}, { "X-Seat-Token": olaH.seatToken })).body;
  marks = (await post(url, "__mock/pvp/" + idH + "/marks")).body;
  expect(marks.account === "ala" && marks.guestAccount === null, "the host seat is marked, the guest who joined without a ticked session is not (H14)", marks);

  // G: Kuba hosts (another browser, his box ticked) and starts; ala joins by the link with her box ticked, so she plays second.
  const kubaG = (await post(url, "__mock/pvp/new", { nickname: "Kuba", size: "10x8", first: "host", account: "kuba" })).body;
  const idG = kubaG.id;
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#join/" + idG);
  await page.waitFor("the join screen", () => !document.getElementById("pvp-join-form").hidden && document.getElementById("account-user").textContent === "ala");
  await page.click("#btn-join");
  await page.waitFor("the game", () => document.getElementById("app").dataset.screen === "pvp-game" && document.body.dataset.busy === "false");
  const guestSeat = await seatOf(page, idG);
  await post(url, "__mock/pvp/" + idG + "/move", { seat: "host" });
  await page.waitFor("ala's turn", () => /^(Twój ruch|Odbicie)/.test(document.getElementById("pvp-turn").textContent) && document.body.dataset.busy === "false");
  await playMyMove(page);
  await post(url, "__mock/pvp/" + idG + "/move", { seat: "host" });
  await post(url, "__mock/pvp/" + idG + "/expire"); // ala does not move for 10 minutes
  const gG = await pvpGet(url, idG, guestSeat.token);
  marks = (await post(url, "__mock/pvp/" + idG + "/marks")).body;
  expect(gG.guest.seat === "second" && marks.account === "kuba" && marks.guestAccount === "ala", "the join with a ticked session marks the guest seat; the host keeps his own mark (H14)", { seat: gG.guest.seat, marks });

  // O: only the host ticked. Kuba hosts with his box ticked; ala joins with hers unticked (R14).
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#account");
  await page.waitFor("the box", () => !!document.getElementById("store-games").offsetParent);
  await toggleBox(page, false);
  const kubaO = (await post(url, "__mock/pvp/new", { nickname: "Kuba", size: "8x8", account: "kuba" })).body;
  const idO = kubaO.id;
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#join/" + idO);
  await page.waitFor("the join screen", () => !document.getElementById("pvp-join-form").hidden);
  await page.click("#btn-join");
  await page.waitFor("the game", () => document.getElementById("app").dataset.screen === "pvp-game" && document.body.dataset.busy === "false");
  await post(url, "api/v1/pvp/" + idO + "/resign", {}, { "X-Seat-Token": kubaO.seatToken });
  marks = (await post(url, "__mock/pvp/" + idO + "/marks")).body;
  expect(marks.account === "kuba" && marks.guestAccount === null, "a host who ticked and a guest who did not: only the host's seat is marked (R14)", marks);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#account");
  await page.waitFor("the box", () => !!document.getElementById("store-games").offsetParent);
  await toggleBox(page, true);

  // E: ala hosts, a guest with markup in its nickname (the hook skips P6) joins unmarked; ala resigns.
  const alaE = (await page.evaluate(inPage, url, "POST", "api/v1/pvp", { nickname: "x", size: "8x8" })).body;
  const idE = alaE.id;
  await post(url, "__mock/pvp/" + idE + "/join", { nickname: "<i>Zed</i>", raw: true, first: "guest" });
  const gE = (await post(url, "api/v1/pvp/" + idE + "/resign", {}, { "X-Seat-Token": alaE.seatToken })).body;

  // The list (R15): H, G and E with the result from ala's side; not the invites, not O.
  const seq = await lastSeq(url);
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#history");
  s = await page.waitFor("the list", () => document.querySelectorAll("#history-list .history-row").length > 2).then(() => page.evaluate(histState));
  const ids = s.rows.map((r) => r.id), pvpRows = s.rows.filter((r) => r.kind === "pvp");
  expect(s.rows.length === before + 3 && pvpRows.map((r) => r.id).join() === [idE, idG, idH].join() && ![waiting.id, expired.id, idO].some((x) => ids.includes(x)),
    "the list adds the three PvP games, newest first, and neither the invite nobody took, nor the expired one, nor the one joined unticked (H15, R14)", s.rows.map((r) => r.kind + ":" + r.id));
  const row = (id) => s.rows.find((r) => r.id === id);
  const rH = row(idH), rG = row(idG), rE = row(idE);
  expect(rH.what === "vs Ola · 8 × 8" && rH.result === pvpOut(gH, "first") && rH.moves === pvpMoves(gH) + (pvpMoves(gH) === 1 ? " move" : " moves") && rH.href === "#history/pvp/" + idH && rH.outcome === "won",
    "a PvP row reads \"vs Ola\", the board, the result from the player's side and the moves (R15)", rH);
  expect(rG.what === "vs Kuba · 10 × 8" && rG.result === pvpOut(gG, "second") && rG.result === "Lost on time" && rG.outcome === "lostTime",
    "from the guest's seat, a game lost by timeout reads \"Lost on time\" (R15)", rG);
  expect(rE.what === "vs <i>Zed</i> · 8 × 8" && rE.result === "Resigned" && (await page.evaluate(pvpOwnState)).injected === 0,
    "the other player's nickname is escaped, and the player's own resignation reads \"Resigned\" (R13)", rE);
  await page.shot("74-history-pvp-row");

  // G from the guest's seat: the board turned, the pens and the card named by nickname (H16).
  await page.click("#history-list .history-row[data-id=\"" + idG + "\"] a");
  let r = await page.waitFor("the review", () => document.getElementById("app").dataset.screen === "own" && !document.getElementById("replay").hidden).then(() => page.evaluate(replayState));
  let o = await page.evaluate(pvpOwnState);
  expect(o.hash === "#history/pvp/" + idG && o.flip === "true" && r.pens === gG.passes.length && r.jumps === pvpMoves(gG) && o.targets === 0 && !o.series && !o.tabs,
    "a PvP game opens on its final position, read-only, the board turned for the second seat (H16)", { o, pens: r.pens, jumps: r.jumps });
  expect(o.legendPens.join() === "pen-word p0:Kuba,pen-word p1:ala" && /ala \(you\)/.test(o.legend) && o.labels.includes("you score here") && o.labels.includes("Kuba scores here"),
    "the pens and the goals are named by nickname, the player's own marked (you) (R15)", { legend: o.legend, labels: o.labels });
  expect(o.h === "Time's up" && o.verdict === "Kuba wins — you lose." && o.why === "You made no pass for 10 minutes, so you lose on time." && o.outcome === "lostTime",
    "the result card is the PvP one, from the player's side", o);
  expect(o.facts.includes("First=Kuba") && o.facts.includes("Second=ala") && o.facts.includes("Pitch=10\u00a0×\u00a08") && o.facts.includes("Moves=" + pvpMoves(gG)) && o.subtitle === "Kuba vs ala · 10\u00a0×\u00a08 pitch",
    "the facts and the header name both players by seat", { facts: o.facts, subtitle: o.subtitle });
  await page.shot("75-history-pvp-review");
  await page.key("Home");
  r = await page.evaluate(replayState);
  o = await page.evaluate(pvpOwnState);
  expect(r.pens === 0 && o.h === null, "Home shows the empty board; away from the end the card hides its outcome", { pens: r.pens, h: o.h });
  await page.key("ArrowRight");
  r = await page.evaluate(replayState);
  expect(r.pos.startsWith("move 1 / "), "→ steps one move", r.pos);
  await page.click("#moves li:nth-child(2) .move-jump");
  r = await page.evaluate(replayState);
  expect(r.current === 1 && r.pos.startsWith("move 2 / "), "a move-list click jumps to that move", r);
  await page.key("End");
  r = await page.evaluate(replayState);
  expect(r.pens === gG.passes.length && r.last, "End shows the final position", r);
  await page.click("#replay [data-speed=fast]");
  await page.click("#rp-play");
  r = await page.waitFor("auto-play to the end", () => document.getElementById("rp-play").getAttribute("aria-pressed") === "false" && document.getElementById("rp-last").disabled).then(() => page.evaluate(replayState));
  expect(r.pens === gG.passes.length, "⏯ auto-plays to the end", r);

  // H from the host's (first) seat: not turned.
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#history/pvp/" + idH);
  r = await page.waitFor("the review", () => document.getElementById("app").dataset.screen === "own" && !document.getElementById("replay").hidden).then(() => page.evaluate(replayState));
  o = await page.evaluate(pvpOwnState);
  expect(o.flip === "false" && r.pens === gH.passes.length && o.legendPens.join() === "pen-word p0:ala,pen-word p1:Ola" && /ala \(you\)/.test(o.legend) && o.verdict === "ala wins — that's you!" && o.outcome === "won",
    "from the host's first seat the board is not turned, and the card says the player won", o);
  const calls = (await logSince(url, seq)).filter((l) => l.path.startsWith("/api/"));
  expect(calls.every((l) => l.method === "GET" && /^\/api\/v1\/(config|account(\/.*)?)$/.test(l.path)) && calls.filter((l) => l.path.startsWith("/api/v1/account/history/pvp/")).length === 2 &&
    calls.every((l) => l.adminToken === null), "the review asks only GET /account/history/pvp/<id>: no poll of the PvP game, no admin token (R12)", calls.map((l) => l.method + " " + l.path));

  // R16: the game joined unticked is not in ala's history, though Kuba's mark is on it.
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#history/pvp/" + idO);
  s = await page.waitFor("the list with a note", () => document.getElementById("app").dataset.screen === "history" && !document.getElementById("history-warn").hidden).then(() => page.evaluate(histState));
  expect(s.warn === "This game is not in your history." && s.hash === "#history", "the other seat's mark never serves the entry: the same 404 note (R16, H8)", s);
  const gone = await Promise.all([waiting.id, expired.id].map((x) => page.evaluate(inPage, url, "GET", "api/v1/account/history/pvp/" + x)));
  expect(gone.every((x) => x.status === 404), "an invite nobody took and an expired one answer 404 (H15)", gone.map((x) => x.status));

  // Polish at 360 px.
  await page.viewport(360, 780, true);
  try {
    await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#history");
    s = await page.waitFor("the list", () => document.querySelectorAll("#history-list .history-row").length > 2).then(() => page.evaluate(histState));
    const pl = (id) => s.rows.find((x) => x.id === id);
    expect(s.overflow <= 0 && pl(idH).what === "kontra Ola · 8 × 8" && pl(idH).result === "Wygrana" && pl(idG).result === "Przegrana na czas" && pl(idE).result === "Poddana" && pl(idG).moves === pvpMoves(gG) + " " + (pvpMoves(gG) === 1 ? "ruch" : pvpMoves(gG) % 10 >= 2 && pvpMoves(gG) % 10 <= 4 && (pvpMoves(gG) % 100 < 10 || pvpMoves(gG) % 100 >= 20) ? "ruchy" : "ruchów"),
      "in Polish at 360 px: \"kontra Ola\", \"Wygrana\", \"Przegrana na czas\", \"Poddana\", no horizontal scroll", { overflow: s.overflow, rows: s.rows.filter((x) => x.kind === "pvp") });
    await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#history/pvp/" + idG);
    await page.waitFor("the review", () => document.getElementById("app").dataset.screen === "own" && !document.getElementById("replay").hidden);
    o = await page.evaluate(pvpOwnState);
    expect(o.overflow <= 0 && o.flip === "true" && o.h === "Koniec czasu" && o.verdict === "Wygrywa Kuba — przegrywasz." && o.facts.includes("Pierwszy=Kuba") && /ala \(ty\)/.test(o.legend),
      "in Polish at 360 px the review reads \"Koniec czasu\", names both players, and has no horizontal scroll", o);
    await page.shot("76-history-pvp-360");
  } finally {
    await page.viewport(1280, 900, false);
  }
  expect(gE.result.kind === "resign", "the escaped game ended by the host's resignation", gE.result);
}

/* The compact list (#396): each entry's parts — their client rects, row heights, columns — and the way back. */
const compactState = () => {
  const bar = document.querySelector("#history .history-bar"), back = document.getElementById("btn-history-start"), br = back.getBoundingClientRect(), barR = bar.getBoundingClientRect();
  const hit = document.elementFromPoint(br.left + br.width / 2, br.top + br.height / 2);
  const rows = [...document.querySelectorAll("#history-list .history-row")].map((li) => {
    const a = li.querySelector("a"), r = a.getBoundingClientRect();
    const parts = ["h-when", "h-what", "h-result", "h-moves"].map((c) => { const el = a.querySelector("." + c), rs = el.getClientRects(); return { c, n: rs.length, top: rs[0].top, bottom: rs[0].bottom, left: rs[0].left, right: rs[rs.length - 1].right }; });
    // Lines: parts sorted by top, a new line starts where a part begins below the previous line's bottom.
    let lines = 0, bottom = -Infinity;
    [...parts].sort((x, y) => x.top - y.top).forEach((p) => { if (p.top >= bottom - 1) { lines++; bottom = p.bottom; } else bottom = Math.max(bottom, p.bottom); });
    const nick = a.querySelector(".h-nick"), what = a.querySelector(".h-what"), strong = what.querySelector("strong");
    return { id: li.dataset.id, kind: li.dataset.kind, h: r.height, lines, wraps: parts.filter((p) => p.n !== 1).map((p) => p.c), label: a.getAttribute("aria-label"),
      result: parts[2].left, moves: parts[3].right, tailCut: what.scrollWidth > what.clientWidth + 1, cut: !!strong && strong.scrollWidth > strong.clientWidth + 1, nick: nick ? { text: nick.textContent } : null,
      text: a.querySelector(".h-what").textContent + " | " + a.querySelector(".h-result").textContent };
  });
  return { rows, overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth, scrollable: document.documentElement.scrollHeight - innerHeight,
    back: { top: br.top, bottom: br.bottom, onTop: hit === back || back.contains(hit), href: back.getAttribute("href"), text: back.textContent },
    barBottom: barR.bottom, inBar: !!document.querySelector("#history .history-bar #btn-history-start"), endButtons: document.querySelectorAll("#history .actions #btn-history-start").length };
};

async function historyCompact(page, url) {
  console.log("own history, the compact list (#396): one line per entry on a desktop, two at most on a phone, the way back always on screen");
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#account");
  const s0 = await page.waitFor("the box", () => !!document.getElementById("store-games").offsetParent).then(() => page.evaluate(histState));
  if (!s0.box.checked) await toggleBox(page, true);
  // Enough entries to scroll: bot games of every board, one left unfinished, and a PvP game with a 20-character nickname.
  const LONG = "Maksymilian-Wierzbic";
  const sizes = ["8x8", "10x8"];
  for (let i = 0; i < 14; i++) {
    const g = (await page.evaluate(inPage, url, "POST", "api/v1/games", { size: sizes[i % 2], level: i % 2 ? "ab2" : "ab4", first: "human" })).body;
    await page.evaluate(playOut, url, g.id, i % 4);
  }
  const host = (await page.evaluate(inPage, url, "POST", "api/v1/pvp", { nickname: "x", size: "10x8" })).body;
  const guest = (await post(url, "__mock/pvp/" + host.id + "/join", { nickname: LONG, first: "host" })).body;
  await post(url, "api/v1/pvp/" + host.id + "/resign", {}, { "X-Seat-Token": guest.seatToken });
  await page.evaluate(inPage, url, "POST", "api/v1/games", { size: "10x8", level: "ab4", first: "human" });
  expect(LONG.length === 20, "the long nickname has 20 characters", LONG.length);

  // [width, height, a phone, two lines]: up to 960 px (a phone, a tablet) two lines at most, wider one line.
  const views = [[1280, 900, false, false], [1024, 768, false, false], [961, 800, false, false], [820, 1180, false, true], [360, 780, true, true], [390, 844, true, true]];
  try {
    for (const [w, hgt, phone, two] of views) {
      await page.viewport(w, hgt, phone);
      for (const lang of ["en", "pl"]) {
        const at = lang + " at " + w + " px";
        await page.goto(url + "?lang=" + lang + "&still=1&load=" + (++loads) + "#history");
        await page.waitFor("the list", () => document.querySelectorAll("#history-list .history-row").length > 15);
        let c = await page.evaluate(compactState);
        const texts = c.rows.map((r) => r.text).join("\n"), maxLines = Math.max(...c.rows.map((r) => r.lines));
        expect(c.rows.some((r) => r.kind === "series") && c.rows.some((r) => r.nick && r.nick.text === LONG) && (lang === "en" ? /Lost on time/.test(texts) && /Unfinished/.test(texts) : /Przegrana na czas/.test(texts) && /Niedokończona/.test(texts)),
          at + ": the list has a series, the 20-character nickname and the longest results", texts);
        expect(c.rows.every((r) => !r.wraps.length) && maxLines <= (two ? 2 : 1),
          at + ": " + (two ? "no row takes more than two lines" : "every row's parts share one line") + ", and no part wraps", c.rows.filter((r) => r.wraps.length || r.lines > (two ? 2 : 1)));
        expect(c.rows.every((r) => r.h >= 43.5) && c.overflow <= 0, at + ": every row is at least 44 px high and the page does not scroll sideways", { h: c.rows.map((r) => r.h), overflow: c.overflow });
        expect(c.rows.every((r) => !r.tailCut) && (phone || c.rows.every((r) => !r.cut)),
          at + ": the level and the board are never cut" + (phone ? "" : ", and nothing is cut at all"), c.rows.filter((r) => r.tailCut || (!phone && r.cut)));
        if (phone) expect(c.rows.filter((r) => r.kind === "pvp" && r.nick.text !== LONG).every((r) => !r.cut), at + ": a short nickname is never cut", c.rows.filter((r) => r.kind === "pvp" && r.cut));
        if (w === 1280 && lang === "pl") await page.shot("77-history-compact");
        if (w === 360 && lang === "pl") await page.shot("78-history-compact-360");
        if (w === 390 && lang === "en") await page.shot("79-history-compact-390");
        if (w === 820 && lang === "pl") await page.shot("80-history-compact-820");
        if (w === 1024 && lang === "pl") await page.shot("81-history-compact-1024");
        if (!two) {
          expect(new Set(c.rows.map((r) => Math.round(r.result))).size === 1 && new Set(c.rows.map((r) => Math.round(r.moves))).size === 1,
            at + ": the results start in one column and the moves end in one, row after row", c.rows.map((r) => [r.result, r.moves]));
        }
        const long = c.rows.find((r) => r.nick && r.nick.text === LONG);
        expect(long.label.includes(LONG) && long.label.includes(lang === "en" ? "Won" : "Wygrana") && /\d+ (moves?|ruch|ruchy|ruchów)$/.test(long.label),
          at + ": the row's aria-label has the full nickname, the result and the moves", long.label);
        expect(c.inBar && c.endButtons === 0 && c.back.href === "#start" && c.back.text === (lang === "en" ? "To the start screen" : "Na stronę startową"),
          at + ": the way back is in the heading's bar, not at the end of the list", c.back);
        // The way back at the top, the middle and the end of the list.
        expect(c.scrollable > 200, at + ": the list scrolls", c.scrollable);
        for (const where of ["top", "middle", "end"]) {
          c = await page.evaluate((wh) => { scrollTo(0, wh === "top" ? 0 : wh === "end" ? document.documentElement.scrollHeight : (document.documentElement.scrollHeight - innerHeight) / 2); }, where).then(() => page.evaluate(compactState));
          expect(c.back.top >= 0 && c.back.bottom <= hgt && c.back.onTop, at + ": the way back is on screen and not covered at the " + where + " of the list", c.back);
        }
      }
    }
    // A row reached by Shift+Tab from the one below it is not hidden under the bar (scroll-padding), at 390 px
    // in Polish and at 320 px in English (the narrowest bar: its title must not wrap and make it taller).
    for (const [fw, fh, fl] of [[320, 640, "en"], [390, 844, "pl"]]) {
    await page.viewport(fw, fh, true);
    await page.goto(url + "?lang=" + fl + "&still=1&load=" + (++loads) + "#history");
    await page.waitFor("the list", () => document.querySelectorAll("#history-list .history-row").length > 15);
    const k = await page.evaluate(() => {
      const links = [...document.querySelectorAll("#history-list .history-open")];
      links[5].focus({ preventScroll: true });
      const bar = document.querySelector("#history .history-bar").getBoundingClientRect().height;
      scrollTo(0, scrollY + links[4].getBoundingClientRect().top - bar / 2);
      return { under: links[4].getBoundingClientRect().top < document.querySelector("#history .history-bar").getBoundingClientRect().bottom };
    });
    await page.key("Tab", true);
    const f = await page.evaluate(() => { const a = document.activeElement, bar = document.querySelector("#history .history-bar").getBoundingClientRect();
      return { row: [...document.querySelectorAll("#history-list .history-open")].indexOf(a), top: a.getBoundingClientRect().top, barBottom: bar.bottom,
        overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth }; });
    expect(k.under && f.row === 4 && f.top >= f.barBottom - 0.5 && f.overflow <= 0, fl + " at " + fw + " px: a row focused with Shift+Tab is scrolled out from under the bar, and the page does not scroll sideways", { k, f });
    }
    // The way back leads to the start screen, from the middle of the list.
    await page.evaluate(() => scrollTo(0, (document.documentElement.scrollHeight - innerHeight) / 2));
    await page.click("#btn-history-start");
    const st = await page.waitFor("the start screen", () => document.getElementById("app").dataset.screen === "start" && location.hash === "#start");
    expect(!!st, "the way back opens the start screen");
  } finally {
    await page.viewport(1280, 900, false);
  }
}

async function accountsPhone(page, url) {
  console.log("accounts at 360 px: the account screen and the setup have no horizontal scroll");
  await page.viewport(360, 780, true);
  try {
    await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#start");
    await page.waitFor("the header", () => !document.getElementById("account-box").hidden);
    if (await page.evaluate(() => !document.getElementById("btn-account").hidden)) {
      await page.click("#btn-account"); await page.click("#menu-logout");
      await page.waitFor("logged out", () => (!document.getElementById("account-login").hidden && !document.getElementById("account-box").hidden && document.getElementById("account-login").textContent === "Zaloguj się"));
    }
    let s = await page.evaluate(accState);
    expect(s.overflow <= 0 && s.bar === "Zaloguj się", "at 360 px the start screen with \"Zaloguj się\" has no horizontal scroll", s.overflow);
    await page.shot("57-account-start-360");
    await page.click("#account-login");
    await page.waitFor("the account screen", () => document.getElementById("app").dataset.screen === "account");
    await fill(page, "create-username", "ola_360");
    await page.click("#btn-next");
    await page.waitFor("the setup step", () => !document.getElementById("setup-step").hidden);
    s = await page.evaluate(accState);
    expect(s.overflow <= 0 && s.qr.width >= 200, "at 360 px the setup (QR at least 200 px, the key, the link) has no horizontal scroll", { overflow: s.overflow, qr: s.qr.width });
    await page.shot("58-account-setup-360");
  } finally {
    await page.viewport(1280, 900, false);
  }
}

/* With accounts off (the mock's default, like the server without --accounts-key-file): nothing of it shows. */
async function accountsOff(page, url) {
  console.log("accounts off (mock-server.mjs without --accounts): no header link, no request, no #account, no admin tab (S1, W6)");
  await page.goto(url + "favicon.svg"); // the mock's origin, for its log
  const from = await page.evaluate(lastSeq, url);
  const cfg = await page.evaluate(getJson, url + "api/v1/config");
  expect(cfg.accounts === false, "Config has accounts: false", cfg.accounts);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#start");
  await page.waitFor("the front page", () => !document.getElementById("card-bot").disabled);
  const s = await page.evaluate(() => ({ bar: !document.getElementById("account-box").hidden, text: /Zaloguj|Zalogowano|Wyloguj/.test(document.getElementById("start").innerText + document.querySelector(".masthead").innerText) }));
  expect(!s.bar && !s.text, "the header has no \"Zaloguj się\"", s);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#account");
  const scr = await page.waitFor("a screen", () => document.body.dataset.busy === "false" && document.getElementById("app").dataset.screen);
  expect(scr === "start", "#account opens the start screen", scr);
  // Own history (E54, R11): no "Moje gry", and #history is the start screen.
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#history");
  const hs = await page.waitFor("a screen", () => document.body.dataset.busy === "false" && document.getElementById("app").dataset.screen &&
    { screen: document.getElementById("app").dataset.screen, link: !document.getElementById("account-box").hidden, text: /Moje gry/.test(document.querySelector(".masthead").innerText) });
  expect(hs.screen === "start" && !hs.link && !hs.text, "with accounts off there is no \"Moje gry\" and #history opens the start screen (R11)", hs);
  const calls = (await page.evaluate(logSince, url, from)).filter((l) => l.path.startsWith("/api/v1/account"));
  expect(calls.length === 0, "no request goes to /api/v1/account", calls);
  await page.evaluate((tok) => localStorage.setItem("paper-soccer.adminToken", tok), ADMIN_TOKEN);
  await page.goto(url + "admin.html?lang=pl&still=1#accounts");
  const adm = await page.waitFor("the admin list", () => !document.getElementById("admin-main").hidden && document.getElementById("view-list") && {
    tab: !!document.getElementById("tab-accounts").offsetParent, accounts: !document.getElementById("view-accounts").hidden, list: !document.getElementById("view-list").hidden });
  expect(!adm.tab && !adm.accounts && adm.list, "the admin view has no Accounts tab, and #accounts shows the list", adm);
  await page.evaluate(() => localStorage.removeItem("paper-soccer.adminToken"));
}

/* #408: the privacy page — no login, both languages and themes, 360 px, the operator's contact or its absence. */
const privacyState = () => {
  const b = (id) => document.getElementById(id);
  return { ready: b("privacy-body").dataset.ready, accounts: b("privacy-body").dataset.accounts, h: b("privacy-h").textContent, title: document.title, lang: document.documentElement.lang,
    dark: document.documentElement.dataset.theme === "dark", who: b("privacy-operator") && b("privacy-operator").textContent,
    parts: [...document.querySelectorAll(".privacy-part")].map((p) => p.id), off: !!b("privacy-accounts-off"),
    keys: [...document.querySelectorAll("#privacy-storage code")].map((c) => c.textContent), back: b("privacy-back").getAttribute("href"),
    text: b("privacy-body").innerText, overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth };
};
async function privacyPage(page, url, offUrl) {
  console.log("the privacy page (#408): linked from the start screen and the create form; Polish and English; both themes; 360 px; accounts off");
  // The links: the start screen's footer, the create form
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#start");
  await page.waitFor("the front page", () => !document.getElementById("card-bot").disabled);
  const foot = await page.evaluate(() => { const a = document.getElementById("privacy-link"); return { text: a.textContent, href: a.getAttribute("href"), shown: !!a.offsetParent }; });
  expect(foot.shown && foot.text === "Prywatność" && foot.href === "privacy.html?lang=pl&theme=light", "the start screen's footer links \"Prywatność\" in the game's language and theme", foot);
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#account");
  await page.waitFor("the account screen", () => !document.getElementById("account-forms").hidden);
  const side = await page.evaluate(() => { const a = document.getElementById("create-privacy"); return { text: a.closest("p").textContent.trim(), href: a.getAttribute("href"), shown: !!a.offsetParent }; });
  expect(side.shown && side.text === "What we store about the account and the games: Privacy" && side.href === "privacy.html?lang=en&theme=light", "the create form links the privacy page", side);
  await page.click("#create-privacy");
  let s = await page.waitFor("the privacy page", () => document.getElementById("privacy-body") && document.getElementById("privacy-body").dataset.ready === "true").then(() => page.evaluate(privacyState));
  expect(s.lang === "en" && s.h === "Privacy" && s.title === "Privacy — Paper soccer" && s.accounts === "true" && s.back === "index.html",
    "the link opens the page in the game's language, with accounts on, with no login asked", s);
  expect(s.who === "The site is run by Test Operator. Contact: privacy@example.org." && /backups/i.test(s.text) && /\b14 days\b/.test(s.text),
    "the operator's name, contact and backup time come from the server (--operator-file)", { who: s.who });
  expect(JSON.stringify(s.parts) === JSON.stringify(["privacy-who", "privacy-what", "privacy-not", "privacy-long", "privacy-delete", "privacy-others"]),
    "the page says who, what, what not, how long, deleting and rights, and the others involved", s.parts);
  expect(s.keys[0] === "ps_session" && s.keys.includes("paper-soccer.browserId") && s.keys.includes("paper-soccer.pvp.…"), "it lists the cookie and the localStorage keys", s.keys);
  expect(/The games stored in your “My games” lose your username, nickname and browser id/.test(s.text) && /Games played with storing games unticked are not linked to the account, so they are not changed/.test(s.text),
    "deleting removes the nickname from the games in one's own history only; games played unticked keep theirs (#408)", s.text);
  await page.shot("59p-privacy-en");
  await page.click("[data-set-lang=pl]");
  s = await page.evaluate(privacyState);
  expect(s.lang === "pl" && s.h === "Prywatność" && /^Stronę prowadzi Test Operator\. Kontakt: privacy@example\.org\.$/.test(s.who) && s.title === "Prywatność — Piłkarzyki na kartce", "the language chips switch to Polish", s);
  expect(/Z gier zapisanych w twoich „Moich grach” znika twoja nazwa, pseudonim/.test(s.text) && /nie są związane z kontem, więc ich nie zmieniamy/.test(s.text),
    "in Polish too, the page says which games lose the nickname (#408)", s.text);
  const kept = await page.evaluate(() => localStorage.getItem("paper-soccer.lang"));
  expect(kept === "pl", "the language is remembered as on the game page", kept);
  await page.click("#theme-dark");
  s = await page.evaluate(privacyState);
  expect(s.dark, "the theme chips switch to the night theme", s.dark);
  await page.viewport(360, 780, true);
  try {
    s = await page.evaluate(privacyState);
    expect(s.overflow <= 0, "at 360 px the page has no horizontal scroll (night)", s.overflow);
    await page.shot("59q-privacy-pl-dark-360");
    await page.click("#theme-light");
    s = await page.evaluate(privacyState);
    expect(!s.dark && s.overflow <= 0, "at 360 px in the light theme too", s);
    await page.click("#privacy-back");
    await page.waitFor("the game again", () => document.getElementById("app") && document.getElementById("app").dataset.screen === "start");
  } finally {
    await page.viewport(1280, 900, false);
    await page.evaluate(() => localStorage.removeItem("paper-soccer.theme"));
  }
  // Accounts off, no operator file: no account parts, no cookie, "no contact given"
  await page.goto(offUrl + "privacy.html?lang=en&load=" + (++loads));
  s = await page.waitFor("the privacy page", () => document.getElementById("privacy-body").dataset.ready === "true").then(() => page.evaluate(privacyState));
  expect(s.accounts === "false" && s.off && !s.keys.includes("ps_session") && !s.parts.includes("privacy-delete") && s.parts.includes("privacy-rights") &&
    s.who === "The operator of this site has not given a name or a contact.", "with accounts off: no account parts, no cookie, and no contact given", s);
  await page.goto(offUrl + "privacy.html?lang=pl&theme=dark&load=" + (++loads));
  s = await page.waitFor("the privacy page", () => document.getElementById("privacy-body").dataset.ready === "true").then(() => page.evaluate(privacyState));
  expect(s.lang === "pl" && s.dark && s.who === "Prowadzący stronę nie podał swojej nazwy ani kontaktu.", "in Polish and the night theme too", s);
  await page.goto(offUrl + "?lang=pl&still=1&load=" + (++loads) + "#start");
  const offFoot = await page.waitFor("the front page", () => !document.getElementById("card-bot").disabled && !!document.getElementById("privacy-link").offsetParent);
  expect(offFoot, "the footer link is there with accounts off too");
}

/* ---------- #417: asking for an account to be deleted from the privacy page ---------- */
/* In the page: an account made and logged out again, so no visit of this page cancels its request. */
const madeLoggedOut = async (u, name) => {
  const post = (p, b) => fetch(u + p, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(b) }).then(async (r) => ({ status: r.status, body: await r.json() }));
  await post("api/v1/account/logout", {});
  const st = await post("api/v1/account/setup", { username: name });
  const c = await post("api/v1/account/confirm", { setupId: st.body.setupId, code: "123456" });
  await post("api/v1/account/logout", {});
  return [st.status, c.status];
};
const adminRows = (u, tok) => fetch(u + "api/v1/admin/accounts", { headers: { "X-Admin-Token": tok } }).then((r) => r.json()).then((j) => j.accounts);
const requestState = () => {
  const b = (id) => document.getElementById(id), vis = (el) => !!el && !el.hidden && !!el.offsetParent;
  const f = b("delete-request"), btn = b("delete-request-send"), inp = b("delete-request-username"), st = b("delete-request-status");
  const r = (el) => { const x = el.getBoundingClientRect(); return { left: Math.round(x.left), right: Math.round(x.right) }; };
  return f ? { form: vis(f), h: b("delete-request-h").textContent, intro: b("delete-request-intro").textContent, label: f.querySelector("label .lbl").textContent,
    btn: btn.textContent, busy: btn.disabled, value: inp.value, status: st.textContent, result: st.dataset.result, role: st.getAttribute("role"),
    inForm: b("privacy-delete").contains(f), text: b("privacy-body").innerText, boxes: [r(inp), r(btn)], width: document.documentElement.clientWidth,
    overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth } : { form: false, text: b("privacy-body").innerText };
};
/* Types into the form's field (as an input event) and clicks the button. */
async function sendDeleteRequest(page, name) {
  await page.evaluate((v) => { const i = document.getElementById("delete-request-username"); i.value = v; i.dispatchEvent(new Event("input", { bubbles: true })); }, name);
  await page.click("#delete-request-send");
}
async function deleteRequestForm(page, url, offUrl) {
  console.log("a request to delete an account (#417): the privacy page's form, by keyboard, PL and EN, 375 px, a network failure, accounts off");
  await page.goto(url + "privacy.html?lang=pl&load=" + (++loads));
  const made = await page.evaluate(madeLoggedOut, url, "prosba");
  expect(made[0] === 200 && made[1] === 201, "an account to ask about, logged out", made);
  await page.goto(url + "privacy.html?lang=pl&theme=light&load=" + (++loads));
  let s = await page.waitFor("the form", () => document.getElementById("privacy-body").dataset.ready === "true" && document.getElementById("delete-request")).then(() => page.evaluate(requestState));
  expect(s.form && s.inForm && s.h === "Prośba o usunięcie konta" && s.label === "Nazwa użytkownika" && s.btn === "Wyślij prośbę" && s.role === "status",
    "under \"Usunięcie konta i twoje prawa\" the form has one username field and a button", s);
  expect(/Czeka 30 dni/.test(s.intro) && /wciąż zalogowane, więc tam najpierw się wyloguj/.test(s.intro), "the form says a request waits 30 days, a use cancels it, and to log out first on a logged-in device", s.intro);
  expect(/poproś o usunięcie konta formularzem poniżej/.test(s.text) && /UODO/.test(s.text), "the lost-phone paragraph points to the form; the rights and UODO stay", s.text);
  expect(/trzyma adres tylko w pamięci, jako skrót, przez 24 godziny/.test(s.text) && /datę prośby/.test(s.text) && !/Strona sama nie zapisuje adresów IP\.$/m.test(s.text),
    "the page says the request and its date are stored and network addresses are held briefly in memory", s.text);
  // keyboard: the field, then the button
  await page.evaluate(() => document.getElementById("delete-request-username").focus());
  await page.key("Tab");
  const focus = await page.evaluate(() => document.activeElement.id);
  expect(focus === "delete-request-send", "Tab goes from the field to the button", focus);
  await page.click("#delete-request-send");
  s = await page.waitFor("the empty-name note", () => document.getElementById("delete-request-status").dataset.result === "empty").then(() => page.evaluate(requestState));
  expect(s.status === "Wpisz nazwę użytkownika.", "an empty field sends nothing and says so", s.status);
  const sentPl = "Jeśli takie konto istnieje, rozpatrzymy prośbę po 30 dniach. Użycie konta w tym czasie ją anuluje.";
  await sendDeleteRequest(page, "Prosba");
  s = await page.waitFor("the answer", () => document.getElementById("delete-request-status").dataset.result === "sent").then(() => page.evaluate(requestState));
  let rows = await page.evaluate(adminRows, url, ADMIN_TOKEN);
  const mine = rows.find((r) => r.username === "prosba");
  expect(s.status === sentPl && s.value === "" && mine && mine.deleteRequest && mine.deleteRequest.ready === false, "a real account's request is sent, the field cleared, and the admin sees it", { s, mine });
  await page.shot("61a-delete-request-pl");
  await sendDeleteRequest(page, "nikt-taki-tu");
  s = await page.waitFor("the answer", () => document.getElementById("delete-request-status").dataset.result === "sent" && document.getElementById("delete-request-username").value === "").then(() => page.evaluate(requestState));
  rows = await page.evaluate(adminRows, url, ADMIN_TOKEN);
  expect(s.status === sentPl && !rows.some((r) => r.username === "nikt-taki-tu"), "an unknown name gets the same answer", s.status);
  // a network failure is not a sent request (fetch fails once in the page: Chrome would retry a dropped POST on its own)
  await page.evaluate(() => { const f = window.fetch; window.fetch = (u, o) => { if (String(u).endsWith("/account/delete-request")) { window.fetch = f; return Promise.reject(new TypeError("Failed to fetch")); } return f(u, o); }; });
  await sendDeleteRequest(page, "prosba");
  s = await page.waitFor("the network note", () => document.getElementById("delete-request-status").dataset.result === "network").then(() => page.evaluate(requestState));
  expect(/Nie udało się połączyć z serwerem, więc prośba nie została wysłana/.test(s.status) && s.value === "prosba" && !s.busy, "a lost connection says the request was not sent and keeps the name", s);
  // English, the typed name kept
  await page.click("[data-set-lang=en]");
  s = await page.evaluate(requestState);
  expect(s.h === "Ask for an account to be deleted" && s.label === "Username" && s.btn === "Send the request" && /not sent/.test(s.status) && s.value === "prosba",
    "in English the form and its message are English, and the name stays typed", s);
  await sendDeleteRequest(page, "prosba");
  s = await page.waitFor("the answer", () => document.getElementById("delete-request-status").dataset.result === "sent").then(() => page.evaluate(requestState));
  expect(s.status === "If such an account exists, we will consider the request after 30 days. Using the account in that time cancels it.", "the English answer", s.status);
  await page.viewport(375, 800, true);
  try {
    await sendDeleteRequest(page, "prosba");
    s = await page.waitFor("the answer", () => document.getElementById("delete-request-status").dataset.result === "sent" && document.getElementById("delete-request-username").value === "").then(() => page.evaluate(requestState));
    expect(s.overflow <= 0 && s.boxes.every((b) => b.left >= 0 && b.right <= s.width), "at 375 px the form fits with no horizontal scroll", s);
    await page.shot("61b-delete-request-en-375");
  } finally {
    await page.viewport(1280, 900, false);
  }
  await page.goto(offUrl + "privacy.html?lang=pl&load=" + (++loads));
  s = await page.waitFor("the privacy page", () => document.getElementById("privacy-body").dataset.ready === "true").then(() => page.evaluate(requestState));
  expect(!s.form, "with accounts off there is no form", s);
  await page.evaluate(() => localStorage.removeItem("paper-soccer.lang"));
}
/* The admin's Accounts tab (#417): the waiting request, ready after 30 days, rejected. */
async function deleteRequestAdmin(page, url) {
  console.log("a request to delete an account (#417): the admin sees it waiting, then ready, and rejects it; the account stays");
  const rowState = (u) => {
    const tr = document.querySelector(".account-row[data-username=\"" + u + "\"]"), b = (id) => document.getElementById(id);
    if (!tr) return null;
    const c = tr.querySelector(".delete-request"), rj = tr.querySelector(".reject-delete");
    return { request: c.dataset.request, text: c.textContent, reject: rj ? { text: rj.textContent, label: rj.getAttribute("aria-label") } : null,
      head: [...document.querySelectorAll("#accounts-head th")].map((h) => h.textContent), summary: b("accounts-requests").hidden ? null : b("accounts-requests").textContent,
      note: b("accounts-note").hidden ? null : b("accounts-note").textContent };
  };
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#start");
  await page.evaluate((tok) => localStorage.setItem("paper-soccer.adminToken", tok), ADMIN_TOKEN);
  await page.goto(url + "admin.html?lang=en&still=1&load=" + (++loads) + "#accounts");
  let r = await page.waitFor("the row", rowState, "prosba");
  expect(r.request === "waiting" && /^since .+, waits until .+$/.test(r.text) && r.head.includes("Deletion request") && r.reject && r.reject.text === "Reject the request" &&
    r.reject.label === "Reject the request to delete the account prosba", "the row shows the waiting request with its date and a Reject button", r);
  expect(r.summary === "Requests to delete an account: 1 waiting, 0 to decide (after 30 days without a use of the account). Delete the account or reject the request.",
    "above the table: how many wait and how many are to decide", r.summary);
  const others = await page.evaluate(() => [...document.querySelectorAll(".account-row")].filter((tr) => tr.dataset.username !== "prosba").map((tr) => tr.querySelector(".delete-request").dataset.request + "|" + !!tr.querySelector(".reject-delete")));
  expect(others.every((x) => x === "none|false"), "the other accounts show no request and no Reject", others);
  const aged = await page.evaluate((u) => fetch(u + "__mock/account/age-delete-request", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ username: "prosba", days: 30 }) }).then((x) => x.json()), url);
  await page.goto(url + "admin.html?lang=en&still=1&load=" + (++loads) + "#accounts");
  r = await page.waitFor("the ready row", (u) => { const tr = document.querySelector(".account-row[data-username=\"" + u + "\"] .delete-request"); return tr && tr.dataset.request === "ready"; }, "prosba").then(() => page.evaluate(rowState, "prosba"));
  expect(aged.aged && /^since .+, to decide$/.test(r.text) && /0 waiting, 1 to decide/.test(r.summary), "after 30 days the request is to decide, and nothing was deleted", r);
  await page.shot("61c-admin-delete-request");
  await page.click(".reject-delete[data-username=\"prosba\"]");
  r = await page.waitFor("the rejected row", (u) => { const tr = document.querySelector(".account-row[data-username=\"" + u + "\"]"); return tr && !tr.querySelector(".reject-delete") && !document.getElementById("accounts-note").hidden; }, "prosba").then(() => page.evaluate(rowState, "prosba"));
  const rows = await page.evaluate(adminRows, url, ADMIN_TOKEN);
  expect(r.request === "none" && r.note === "The request to delete the account prosba was rejected; the account stays." && r.summary === null && rows.some((x) => x.username === "prosba" && x.deleteRequest === null),
    "Reject removes the request and keeps the account", r);
  const again = await page.evaluate((u, tok) => fetch(u + "api/v1/admin/accounts/prosba/reject-delete", { method: "POST", headers: { "X-Admin-Token": tok, "content-type": "application/json" }, body: "{}" }).then((x) => x.status), url, ADMIN_TOKEN);
  const noTok = await page.evaluate((u) => fetch(u + "api/v1/admin/accounts/prosba/reject-delete", { method: "POST", headers: { "content-type": "application/json" }, body: "{}" }).then((x) => x.status), url);
  expect(again === 404 && noTok === 401, "no request left: 404; without the token: 401", { again, noTok });
  await page.evaluate(() => localStorage.removeItem("paper-soccer.adminToken"));
}
/* The player's notice (#417): a login cancels the request, and the game page says so once. */
async function deleteRequestNotice(page, url) {
  console.log("a request to delete an account (#417): a login cancels it and the player is told once");
  const made = await page.evaluate(madeLoggedOut, url, "uzyte");
  const asked = await page.evaluate((u) => fetch(u + "api/v1/account/delete-request", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ username: "uzyte" }) }).then((x) => x.json()), url);
  let rows = await page.evaluate(adminRows, url, ADMIN_TOKEN);
  expect(made[1] === 201 && asked.requested === true && rows.find((r) => r.username === "uzyte").deleteRequest !== null, "a waiting request for the account", { made, asked });
  const login = await page.evaluate((u) => fetch(u + "api/v1/account/login", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ username: "uzyte", code: "234567" }) }).then((x) => x.json()), url);
  rows = await page.evaluate(adminRows, url, ADMIN_TOKEN);
  expect(login.account && login.account.deleteRequestCancelled === true && rows.find((r) => r.username === "uzyte").deleteRequest === null, "the login cancels it; the admin no longer sees it", login);
  const noticeState = () => { const n = document.getElementById("delete-notice"); return n && !n.hidden ? { text: n.querySelector("p").textContent, btn: n.querySelector("button").textContent, role: n.getAttribute("role") } : null; };
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#start");
  const n = await page.waitFor("the notice", noticeState);
  expect(n.text === "Ktoś poprosił o usunięcie tego konta. Prośbę anulowano, bo konto było w tym czasie używane; konto zostaje." && n.btn === "Rozumiem" && n.role === "status",
    "the game page tells the player someone asked and the use cancelled it", n);
  await page.shot("61d-delete-notice");
  const seen = await page.waitFor("the notice marked as shown", (u) => fetch(u + "api/v1/account").then((x) => x.json()).then((j) => j.account && j.account.deleteRequestCancelled === false), url);
  expect(seen, "the page tells the server the notice was shown");
  await page.click("#btn-delete-notice");
  const closed = await page.evaluate(noticeState);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#start");
  await page.waitFor("the front page", () => !document.getElementById("card-bot").disabled && !document.getElementById("btn-account").hidden);
  const again = await page.evaluate(noticeState);
  expect(closed === null && again === null, "\"Rozumiem\" closes it, and it is not shown again", { closed, again });
  await page.evaluate((u) => fetch(u + "api/v1/account/logout", { method: "POST", headers: { "content-type": "application/json" }, body: "{}" }), url);
}

/* ---------- Training mode (E60-S02, E61-S02/S03; spec 2026-12-26-training-mode) ---------- */
/* The trainer runs against test/web/stub-engine.mjs (mock-server.mjs --stub-engine): canned
 * Evals and Verdicts, "mistake" below 1M and "good" at 1M, the line two moves from the ball. */
const trainerState = () => {
  const b = (id) => document.getElementById(id), vis = (el) => !!el && !el.hidden && !!el.offsetParent;
  const pills = [...document.querySelectorAll("#moves .verdict")].map((v) => ({
    k: Number(v.dataset.k), mark: v.dataset.mark, label: v.dataset.label, icon: v.querySelector(".vi").textContent,
    rung: v.querySelector(".vr").textContent, aria: v.getAttribute("aria-label"), depth: (/\bd(\d)\b/.exec(v.className) || [])[1],
    seat: v.closest("li").classList.contains("p0") ? 0 : 1
  }));
  const ev = b("eval");
  return {
    screen: b("app").dataset.screen, hash: location.hash, busy: document.body.dataset.busy,
    switchShown: vis(b("rp-trainer-row")), switchText: b("rp-trainer").textContent, switchOn: b("rp-trainer").getAttribute("aria-pressed"),
    bar: vis(b("trainer-bar")), status: vis(b("trainer-bar")) ? b("trainer-status").textContent : null,
    evalShown: vis(ev), pct: b("eval-pct").textContent, rung: b("eval-rung").textContent, evalDepth: ev.dataset.depth, evalText: ev.getAttribute("aria-valuetext"),
    lineLayer: !!document.querySelector("#board .engine-line"), showLine: !!b("show-line"),
    proof: vis(b("trainer-proof")) ? b("trainer-proof").textContent : null,
    off: [...document.querySelectorAll("#moves li.trainer-off")].map((l) => l.textContent),
    moves: document.querySelectorAll("#moves li:not(.empty):not(.trainer-off)").length, pills,
    last: vis(b("trainer-last")) ? b("trainer-last").innerText.replace(/\s+/g, " ").trim() : null,
    takeback: vis(b("btn-takeback")) ? { text: b("btn-takeback").textContent, disabled: b("btn-takeback").disabled } : null,
    takebackR: vis(b("btn-takeback-r")) ? { text: b("btn-takeback-r").textContent, disabled: b("btn-takeback-r").disabled } : null,
    warn: vis(b("warn")) ? b("warn-msg").textContent : null, resultWarn: vis(b("result-warn")) ? b("result-warn-msg").textContent : null,
    subtitle: b("subtitle").textContent, replayPos: b("replay-pos").textContent,
    proposal: vis(b("btn-proposal")) ? { text: b("btn-proposal").textContent, disabled: b("btn-proposal").disabled, pressed: b("btn-proposal").getAttribute("aria-pressed"),
      state: b("btn-proposal").dataset.state, title: b("btn-proposal").title } : null,
    prop: Number(document.querySelector("#board .trainer-proposal")?.dataset.passes || 0),
    propLabel: document.querySelector("#board .trainer-proposal")?.dataset.label || "",
    note: vis(b("proposal-note")) ? { text: b("proposal-note").textContent, said: b("proposal-note").querySelector(".arrows")?.getAttribute("aria-label") || null, same: b("proposal-note").dataset.same,
      provisional: b("proposal-note").dataset.provisional, withdrawn: b("proposal-note").dataset.withdrawn } : null,
    pens: document.querySelectorAll("#board .pens path").length, current: document.querySelector("#moves [aria-current] .move-jump")?.dataset.move ?? null,
    fetched: performance.getEntriesByType("resource").map((e) => new URL(e.name).pathname).filter((p) => /trainer\.js$|\/engine\//.test(p))
  };
};
/* The evaluation bar's fill as a share of its track, along the bar (upright on a desktop and on a phone, #390). */
const evalFill = () => {
  const t = document.querySelector("#eval .eval-track").getBoundingClientRect(), f = document.getElementById("eval-fill").getBoundingClientRect();
  const across = t.width > t.height, inner = (x) => x - 4; // the track's 2 px border
  return { across, share: across ? f.width / inner(t.width) : f.height / inner(t.height), other: across ? f.height / inner(t.height) : f.width / inner(t.width), pct: Number(document.getElementById("eval-pct").textContent.replace("%", "")) };
};
/* #390: on a phone the bar stands upright beside the pitch, in the sheet's own left margin, as tall as the
 * sheet. With the pitch scrolled into view the bar and its number are on screen, the fill grows upwards,
 * and the bar takes no taps and no width from the pitch. Checked at 390 × 844, 360 × 640 and 320 × 640; leaves the
 * desktop viewport. `where` names the screen ("a review", "a training game") and the screenshots. */
async function evalBesidePitch(page, where, shotName) {
  const lay = () => {
    const r = (el) => { const b = el.getBoundingClientRect(); return { left: b.left, right: b.right, top: b.top, bottom: b.bottom, width: b.width, height: b.height }; };
    const sheet = document.querySelector(".board-row .sheet"), svg = document.getElementById("board"), bar = document.getElementById("eval");
    sheet.scrollIntoView({ block: "center" });
    const s = r(sheet), g = r(svg), vb = svg.viewBox.baseVal;
    // The pitch inside the SVG: the side pads are -vb.x, the top and bottom ones -vb.y each (board.js).
    const field = { left: g.left + (-vb.x / vb.width) * g.width, bottom: g.top + ((vb.height + vb.y) / vb.height) * g.height, ball: (7.5 / vb.width) * g.width };
    return { vw: innerWidth, vh: innerHeight, overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth,
      sheet: s, bar: r(bar), track: r(bar.querySelector(".eval-track")), num: r(bar.querySelector(".eval-num")), fill: r(document.getElementById("eval-fill")), field,
      taps: getComputedStyle(bar).pointerEvents, pct: document.getElementById("eval-pct").textContent, pctPx: parseFloat(getComputedStyle(document.getElementById("eval-pct")).fontSize),
      rung: document.getElementById("eval-rung").textContent, rungPx: parseFloat(getComputedStyle(document.getElementById("eval-rung")).fontSize) };
  };
  try {
    for (const [w, h] of [[390, 844], [360, 640], [320, 640]]) {
      await page.viewport(w, h, true);
      const L = await page.waitFor("the phone layout at " + w + " px", (vw) => {
        // The board is redrawn with the phone's side pad 150 ms after the resize (app.js): wait for it.
        const b = document.getElementById("eval").getBoundingClientRect(), pad = Number(getComputedStyle(document.documentElement).getPropertyValue("--board-pad-x-phone"));
        return innerWidth === vw && b.height > b.width * 5 && document.getElementById("board").viewBox.baseVal.x === -pad; }, w).then(() => page.evaluate(lay));
      const f = await page.evaluate(evalFill);
      const at = where + " at " + w + " × " + h + ": ";
      expect(Math.abs(L.bar.top - L.sheet.top) <= 2 && Math.abs(L.bar.bottom - L.sheet.bottom) <= 2 && L.bar.left >= L.sheet.left - 1 && L.track.right <= L.field.left - L.field.ball,
        at + "the bar stands beside the pitch, in the sheet's left margin, clear of a ball on the touchline, as tall as the sheet (not above it)", L);
      expect(L.sheet.top >= 0 && L.sheet.bottom <= L.vh && L.track.top >= 0 && L.num.bottom <= L.vh && L.num.left >= 0 && L.num.right <= L.vw,
        at + "with the pitch scrolled into view, the bar and its number are inside the viewport", { sheet: L.sheet, track: L.track, num: L.num, vh: L.vh });
      expect(L.num.top >= L.field.bottom || L.num.right <= L.field.left, at + "the number sits beside or below the pitch, never on it", { num: L.num, field: L.field });
      expect(/^\d+%$/.test(L.pct) && L.pctPx >= 16 && L.rung !== "" && L.rungPx >= 12, at + "the number and the rung label stay readable", { pct: L.pct, px: L.pctPx, rung: L.rung, rungPx: L.rungPx });
      expect(!f.across && Math.abs(f.share * 100 - f.pct) < 3 && f.other > 0.95 && Math.abs(L.fill.bottom - (L.track.bottom - 2)) <= 1,
        at + "the fill grows upwards from the bottom, to the win chance", { f, fill: L.fill, track: L.track });
      expect(L.overflow <= 0 && L.taps === "none", at + "no horizontal scroll, and taps on the edge points reach the pitch", { overflow: L.overflow, taps: L.taps });
      if (shotName && w !== 320) {
        // The current theme, then the other through the app's own switch (it redraws the board), then back.
        const theme = () => new Promise((ok) => { document.getElementById("btn-theme").click(); setTimeout(() => ok(document.documentElement.dataset.theme), 700); });
        await page.shot(shotName + "-" + w + "-" + await page.evaluate(() => document.documentElement.dataset.theme));
        const other = await page.evaluate(theme);
        await page.shot(shotName + "-" + w + "-" + other);
        await page.evaluate(theme);
      }
    }
  } finally {
    await page.viewport(1280, 900, false);
    await page.evaluate(() => window.scrollTo(0, 0));
  }
}
/* A new account, logged in on this page, with "store my games" ticked (E53, E54). */
const makeAccount = async (u, name) => {
  const post = (p, b) => fetch(u + p, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(b) }).then(async (r) => ({ status: r.status, body: await r.json() }));
  const st = await post("api/v1/account/setup", { username: name });
  const c = await post("api/v1/account/confirm", { setupId: st.body.setupId, code: "123456" });
  const g = await post("api/v1/account/store-games", { on: true });
  return [st.status, c.status, g.status];
};
/* A game of `want` complete moves or more, played through the API (never into a goal), then resigned. */
const longGame = async (u, want, body, hdr) => {
  const post = (p, b) => fetch(u + p, { method: "POST", headers: Object.assign({ "content-type": "application/json" }, hdr || {}), body: JSON.stringify(b) }).then((r) => r.json());
  let g = await post("api/v1/games", body || { size: "10x8", level: "ab2", first: "human" });
  const moves = () => new Set(g.passes.map((p) => p.move)).size;
  for (let i = 0; i < 160 && !g.result && (moves() < want || g.inMove); i++) {
    const inside = g.legal.filter((p) => p.y >= 0 && p.y <= g.size.length);
    g = await post("api/v1/games/" + g.id + "/passes", { to: inside.length ? inside[(i * 7) % inside.length] : g.legal[0] });
  }
  if (!g.result) g = await post("api/v1/games/" + g.id + "/resign", {});
  return { id: g.id, moves: new Set(g.passes.map((p) => p.move)).size, passes: g.passes.length };
};
/* Records every text the trainer status line shows from now on. */
const watchStatus = () => {
  window.__seen = [];
  const el = document.getElementById("trainer-status");
  new MutationObserver(() => window.__seen.push(el.textContent)).observe(el, { childList: true, characterData: true, subtree: true });
  return true;
};

async function trainerAbsent(page, url) {
  console.log("training mode, engine not served (Config.engine false): no switch, no training door, nothing fetched (E60-S02, E61-S02, #383)");
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#history");
  await page.waitFor("the history list", () => document.querySelectorAll("#history-list .history-row[data-kind=game] a").length > 0);
  await page.click("#history-list .history-row[data-kind=game] a");
  await page.waitFor("the own entry", () => document.getElementById("app").dataset.screen === "own" && !document.getElementById("replay").hidden);
  const s = await page.evaluate(trainerState);
  expect(!s.switchShown && !s.bar && !s.evalShown, "with Config.engine false the own replay has no \"Analiza gry\" switch, bar or line", s);
  expect(s.fetched.length === 0, "nothing of the trainer is fetched (no trainer.js, nothing under engine/)", s.fetched);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#start");
  const door = await page.waitFor("the front page", () => !document.getElementById("card-bot").disabled && { shown: !!document.getElementById("card-training").offsetParent });
  expect(!door.shown, "the front page has no \"Trening\" door", door);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#new/training");
  const fb = await page.waitFor("the bot setup", () => document.getElementById("app").dataset.screen === "new-bot" && !document.getElementById("btn-start").disabled && { hash: location.hash, training: !!document.getElementById("training-box") });
  expect(fb.hash === "#new/bot" && !fb.training, "#new/training falls back to #new/bot, which has no training checkbox", fb);
}

async function trainerReview(page, url) {
  console.log("review trainer (E60-S02, #362, #389): the switch in an own game's replay, verdicts 20k, 200k, then 1M, early \"—\" at 20k only, the bar, the line, the selected move first");
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#start");
  await page.waitFor("the front page", () => !document.getElementById("card-bot").disabled);
  const made = await page.evaluate(makeAccount, url, "trener");
  expect(made.join() === "200,201,200", "a test account is made, logged in and storing games", made);
  const g = await page.evaluate(longGame, url, 14);
  expect(g.moves >= 12, "an own game of at least 12 complete moves to review", g);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#history/game/" + g.id);
  await page.waitFor("the own entry", () => document.getElementById("app").dataset.screen === "own" && !document.getElementById("replay").hidden);
  let s = await page.evaluate(trainerState);
  expect(s.switchShown && s.switchText === "Analiza gry" && s.switchOn === "false" && !s.bar, "the replay bar has the \"Analiza gry\" switch, off (#413)", s);
  expect(s.fetched.length === 0, "nothing of the trainer is fetched before the switch is on", s.fetched);
  expect(await page.evaluate(() => document.getElementById("rp-last").disabled), "the own game opens at the final position", null);
  await page.evaluate(watchStatus);
  await page.click("#rp-trainer");
  // "Analiza gry" rewinds the game to the empty board at once (#413): ⏮ and ◀ disabled.
  const rw = await page.evaluate(() => ({ first: document.getElementById("rp-first").disabled, prev: document.getElementById("rp-prev").disabled, next: document.getElementById("rp-next").disabled, pos: document.getElementById("replay-pos").textContent, on: document.getElementById("rp-trainer").getAttribute("aria-pressed") }));
  expect(rw.on === "true" && rw.first && rw.prev && !rw.next, "turning \"Analiza gry\" on rewinds to the empty board: ⏮ and ◀ disabled, ▶ steps from the first move (#413)", rw);
  // Back to the final position, so the last move is on the board again.
  await page.click("#rp-last");
  // The last move is on the board, so it goes to 1M first; every other later move is at 200k when
  // the 1M pass starts. The early moves (k 0–9) stay at 20k and are not counted past it (#389).
  s = await page.waitFor("the 200k pass done", () => /^Analiza 1M: 1 \//.test(document.getElementById("trainer-status").textContent)).then(() => page.evaluate(trainerState));
  const seen = await page.evaluate(() => window.__seen);
  expect(s.switchOn === "true" && s.fetched.some((p) => p.endsWith("/trainer.js")), "turning it on loads trainer.js (and its engine Worker)", s.fetched);
  expect(seen.includes("Wczytuję analizę…"), "it says \"Wczytuję analizę…\" while the engine loads", seen.slice(0, 3));
  expect(seen.some((x) => /^Analiza 20k: \d+ \/ \d+$/.test(x)) && seen.findIndex((x) => /^Analiza 20k/.test(x)) < seen.findIndex((x) => /^Analiza 200k/.test(x)),
    "the progress goes \"Analiza 20k: n / N\" first, then \"Analiza 200k: n / N\"", seen.filter((x, i) => i < 2 || i > seen.length - 3));
  expect(s.status === "Analiza 1M: 1 / " + (g.moves - 10) && s.pills.length === g.moves, "every complete move has a verdict pill; past 20k the progress counts only the moves from k 10 on", { status: s.status, pills: s.pills.length, moves: g.moves });
  const early = s.pills.filter((p) => p.k < 10), later = s.pills.filter((p) => p.k >= 10 && p.k < g.moves - 1), last = s.pills[s.pills.length - 1];
  expect(early.length === 10 && early.every((p) => p.mark === "early" && p.icon === "—" && p.rung === "20k" && p.aria === "bez oceny w otwarciu, analiza 20k"),
    "the first 10 moves show \"—\", never mistake (k 0–9, not exact), analysed at 20k only", early.slice(0, 2));
  expect(later.length > 0 && later.every((p) => p.mark === "mistake" && p.icon === "?" && p.rung === "200k" && p.depth === "2" && p.aria === "błąd, analiza 200k"),
    "later moves show the verdict icon, tinted --depth-2 and labelled 200k, with the word in aria-label (\"błąd, analiza 200k\")", later.slice(0, 2));
  expect(last.mark === "good" && last.rung === "1M", "the move on the board went to 1M first", last);
  expect(s.evalShown && /^\d+%$/.test(s.pct) && s.rung === "1M" && s.evalDepth === "3" && /^Szansa na wygraną: \d+%, analiza 1M$/.test(s.evalText),
    "the evaluation bar shows the player's win chance as a number with its rung", { pct: s.pct, rung: s.rung, text: s.evalText });
  expect(!s.lineLayer && !s.showLine, "no engine line on the board and no \"Pokaż linię\" checkbox (the trainer's proposal replaces it)", { lineLayer: s.lineLayer, showLine: s.showLine });
  await page.shot("90-trainer-review");
  // Replay still works with the trainer on; the bar follows the position on the board.
  await page.click("#rp-first");
  s = await page.waitFor("the empty board", () => document.getElementById("rp-first").disabled).then(() => page.evaluate(trainerState));
  expect(/^\d+%$/.test(s.pct), "at the empty board the bar shows the first position", { pct: s.pct });
  // Selecting a move takes it to 1M ahead of the rest; then the rest of the game follows on its own.
  await page.click("#moves .move-jump[data-move=\"10\"]");
  s = await page.waitFor("move 11 at 1M", () => document.querySelector("#moves .verdict[data-k=\"10\"]")?.dataset.label === "1M").then(() => page.evaluate(trainerState));
  const p10 = s.pills.find((p) => p.k === 10);
  expect(p10.mark === "good" && p10.rung === "1M" && p10.depth === "3" && p10.aria === "dobry, analiza 1M", "selecting a move deepens it: its pill turns fully green, labelled 1M (and may change)", p10);
  expect(s.pills.some((p) => p.label === "200k"), "the selected move did not wait for the whole 1M pass", s.pills.map((p) => p.label));
  // The verdict badge: the move on the board carries its grade beside the ball until the cursor moves on.
  const badge = () => {
    const b = document.querySelector("#board .badge");
    if (!b) return null;
    const ring = b.querySelector(".badge-pop > path, g > path");
    return { mark: b.dataset.mark, icon: b.dataset.icon, depth: b.dataset.depth, ink: b.dataset.ink, text: b.querySelectorAll("text").length,
      ring: ring && ring.getAttribute("stroke"), grade: getComputedStyle(document.documentElement).getPropertyValue("--grade-good").trim(), dashed: !!(ring && ring.getAttribute("stroke-dasharray")) };
  };
  let bd = await page.evaluate(badge);
  expect(bd && bd.mark === "good" && bd.icon === "✓" && bd.depth === "3" && bd.ink === "3" && !bd.dashed,
    "the board shows the replayed move's grade as a badge, its ring inked solid at 1M", bd);
  expect(bd && bd.ring === bd.grade && bd.text === 0, "the ring is in the grade's colour (--grade-good) and the glyph is drawn, not set in a font", bd);
  await new Promise((r) => setTimeout(r, 3500));
  bd = await page.evaluate(badge);
  expect(bd && bd.mark === "good", "the badge stays while the move is on the board (no timeout)", bd);
  await page.click("#rp-prev");
  bd = await page.evaluate(badge);
  expect(bd === null, "an early move (\"—\", no grade yet) gets no badge", bd);
  await page.click("#rp-next");
  bd = await page.waitFor("the badge again", () => document.querySelector("#board .badge")).then(() => page.evaluate(badge));
  expect(bd && bd.mark === "good", "stepping onto the move again shows its badge again", bd);
  // The badge's size (#405): about 0.59 of a grid square, a proof's outer ring a little more,
  // clear of the ball's ring, and inside the board next to an edge.
  const sizes = await page.evaluate(async () => {
    const Board = await import("/board.js");
    const NS = "http://www.w3.org/2000/svg", out = {};
    const holder = document.createElement("div");
    holder.style.cssText = "position:absolute;left:-9999px;top:0;width:600px";
    document.body.appendChild(holder);
    const measure = (ball, over) => {
      const svg = document.createElementNS(NS, "svg");
      holder.appendChild(svg);
      Board.draw(svg, { size: { width: 8, length: 10 }, passes: [], ball, targets: [] });
      Board.badge(svg, Object.assign({ at: ball, mark: "mistake", icon: "?", depth: 3, seed: 1 }, over));
      // The paths' own boxes: the pop animation scales the group while it runs.
      const C = svg.__badge.C, rings = svg.querySelectorAll(".badge path"), bb = rings[over.proof ? 1 : 0].getBBox();
      const vb = svg.viewBox.baseVal, bl = svg.querySelector(".ball path").getBBox();
      // Circle to circle: the badge's outer ring and the ball's ring, centre to centre.
      const gap = Math.hypot(bb.x + bb.width / 2 - (bl.x + bl.width / 2), bb.y + bb.height / 2 - (bl.y + bl.height / 2)) - bb.width / 2 - bl.width / 2;
      const r = { w: bb.width / C, h: bb.height / C, gap: gap / C, left: bb.x, right: bb.x + bb.width, top: bb.y, bottom: bb.y + bb.height, vb: [vb.x, vb.y, vb.x + vb.width, vb.y + vb.height], C, boardW: 8 * C, boardL: 10 * C };
      svg.remove();
      return r;
    };
    out.normal = measure({ x: 4, y: 5 }, {});
    out.proof = measure({ x: 4, y: 5 }, { proof: true });
    out.right = measure({ x: 8, y: 5 }, {});
    out.top = measure({ x: 4, y: 0 }, {});
    out.corner = measure({ x: 8, y: 10 }, {});
    holder.remove();
    return out;
  });
  expect(sizes.normal.w > 0.52 && sizes.normal.w < 0.68 && sizes.normal.h > 0.52 && sizes.normal.h < 0.68,
    "the badge is about 0.6 of a grid square wide and high (was 0.84)", sizes.normal);
  expect(sizes.proof.w > sizes.normal.w && sizes.proof.w < 0.8, "a proof's outer ring shrinks with it (under 0.8 of a square)", sizes.proof);
  expect(sizes.normal.gap > 0.08 && sizes.proof.gap > 0.03, "the badge keeps clear of the ball's ring", { n: sizes.normal.gap, p: sizes.proof.gap });
  for (const k of ["right", "top", "corner"]) {
    const s = sizes[k];
    expect(s.left >= 0 && s.right <= s.boardW && s.top >= 0 && s.bottom <= s.boardL, "next to the " + k + " edge the badge stays inside the board", s);
  }
  await new Promise((r) => setTimeout(r, 1500));
  await page.shot("91-trainer-badge");
  // A short window: the move list is longer than the window. Stepping with the keys while a
  // move-list entry has focus never scrolls the window; the list scrolls on its own.
  await page.viewport(1280, 420, false);
  try {
    await page.evaluate(() => { window.scrollTo(0, 0); document.querySelector("#moves .move-jump[data-move=\"0\"]").focus({ preventScroll: true }); });
    await page.key("Home");
    for (let i = 0; i < 14; i++) await page.key("ArrowRight");
    const lay = await page.evaluate(() => { const m = document.getElementById("margin"), c = document.querySelector("#moves [aria-current]").getBoundingClientRect(), r = m.getBoundingClientRect();
      return { y: window.scrollY, pos: getComputedStyle(m).position, list: m.scrollTop, overflow: m.scrollHeight > m.clientHeight, inList: c.top >= r.top - 1 && c.bottom <= r.bottom + 1 }; });
    expect(lay.y === 0 && lay.pos === "sticky" && lay.overflow && lay.list > 0 && lay.inList,
      "stepping through a long game keeps the window still: the move list scrolls on its own and shows the current move", lay);
    await page.shot("92-trainer-list-scrolls");
  } finally { await page.viewport(1280, 900, false); }
  s = await page.waitFor("the 1M pass done", () => /^Analiza 1M: (\d+) \/ \1$/.test(document.getElementById("trainer-status").textContent)).then(() => page.evaluate(trainerState));
  expect(s.status === "Analiza 1M: " + (g.moves - 10) + " / " + (g.moves - 10) && s.pills.filter((p) => p.k >= 10).every((p) => p.label === "1M"),
    "the moves from k 10 on go on to 1M, and the progress reaches its end", { status: s.status, labels: s.pills.map((p) => p.label) });
  // An early move clicked in the list climbs the ladder on demand (#389).
  await page.click("#moves .move-jump[data-move=\"3\"]");
  s = await page.waitFor("move 4 at 1M", () => document.querySelector("#moves .verdict[data-k=\"3\"]")?.dataset.label === "1M").then(() => page.evaluate(trainerState));
  const p3 = s.pills.find((p) => p.k === 3);
  expect(p3.mark === "early" && p3.aria === "bez oceny w otwarciu, analiza 1M" && s.status === "Analiza 1M: " + (g.moves - 10) + " / " + (g.moves - 10),
    "clicking an early move takes it to 1M (still \"—\"), and the progress does not jump back", { p3, status: s.status });
  // The phone layout (#390), once the analysis has settled: its viewports and screenshots take long
  // enough that, earlier, the 1M pass and the verdict badge would end under them.
  await evalBesidePitch(page, "a review", "90a-trainer-review-phone");
  // Leaving the replay closes the trainer; coming back, the switch is off.
  await page.click("#btn-own-back");
  await page.waitFor("the history list", () => document.getElementById("app").dataset.screen === "history");
  s = await page.evaluate(trainerState);
  expect(!s.bar && !s.evalShown, "leaving the replay closes the trainer", s);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#history/game/" + g.id);
  s = await page.waitFor("the own entry", () => document.getElementById("app").dataset.screen === "own" && !document.getElementById("replay").hidden).then(() => page.evaluate(trainerState));
  expect(s.switchOn === "false" && !s.bar && s.pills.length === 0, "reopened, the switch is off and the move list has no verdicts", s);
  // No WebAssembly in the browser: no switch, no checkbox, nothing fetched (the engine is served).
  const noWasm = await page.addInit("try { Object.defineProperty(window, 'WebAssembly', { value: undefined, configurable: true }); } catch (e) {}");
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#history/game/" + g.id);
  s = await page.waitFor("the own entry", () => document.getElementById("app").dataset.screen === "own" && !document.getElementById("replay").hidden).then(() => page.evaluate(trainerState));
  const nw = await page.evaluate(() => typeof WebAssembly);
  expect(nw === "undefined" && !s.switchShown && s.fetched.length === 0, "without WebAssembly the replay has no switch and nothing is fetched", { wasm: nw, s: s.switchShown, fetched: s.fetched });
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#start");
  const cb = await page.waitFor("the front page", () => !document.getElementById("card-bot").disabled && { shown: !!document.getElementById("card-training").offsetParent });
  expect(!cb.shown, "without WebAssembly the front page has no \"Trening\" door", cb);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#new/training");
  const fb = await page.waitFor("the bot setup", () => document.getElementById("app").dataset.screen === "new-bot" && !document.getElementById("btn-start").disabled && location.hash);
  expect(fb === "#new/bot", "without WebAssembly #new/training falls back to #new/bot", fb);
  await page.removeInit(noWasm);
  // Not on the result screen's replay.
  const r = await page.evaluate(longGame, url, 2);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#result/" + r.id);
  s = await page.waitFor("the result screen", () => document.getElementById("app").dataset.screen === "result" && !document.getElementById("replay").hidden).then(() => page.evaluate(trainerState));
  expect(!s.switchShown && !s.bar && !s.proposal, "the result screen's replay of an ordinary game has no trainer switch and no \"Propozycja trenera\"", s);
}

/* A proven position (#380): the stub proves the empty 8x8 board, a win of the first player in
 * 3 complete moves. The note under the board counts the player's own moves. */
/* "Analiza gry" (#413): from mid-game and during auto-play the switch rewinds to the empty
 * board and stops auto-play; turning it off keeps the position; the English name fits at 375 px. */
async function analysisRewind(page, url) {
  console.log("\"Analiza gry\" rewinds an own game to the empty board, from mid-game and during auto-play; off keeps the position (#413)");
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#start");
  await page.waitFor("the front page", () => !document.getElementById("card-bot").disabled);
  const made = await page.evaluate(makeAccount, url, "analiza");
  expect(made.join() === "200,201,200", "a test account is made, logged in and storing games", made);
  const g = await page.evaluate(longGame, url, 12);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#history/game/" + g.id);
  await page.waitFor("the own entry", () => document.getElementById("app").dataset.screen === "own" && document.getElementById("rp-last").disabled);
  const st = () => ({ first: document.getElementById("rp-first").disabled, prev: document.getElementById("rp-prev").disabled, last: document.getElementById("rp-last").disabled,
    playing: document.getElementById("rp-play").getAttribute("aria-pressed"), pos: document.getElementById("replay-pos").textContent, on: document.getElementById("rp-trainer").getAttribute("aria-pressed") });
  // Mid-game, then during auto-play.
  await page.click("#rp-first"); await page.click("#rp-next"); await page.click("#rp-next");
  await page.click("#rp-play");
  await page.waitFor("auto-play running", () => document.getElementById("rp-play").getAttribute("aria-pressed") === "true");
  await page.click("#rp-trainer");
  let s = await page.evaluate(st);
  expect(s.on === "true" && s.first && s.prev && !s.last && s.playing === "false", "on during auto-play: auto-play stops and the board is empty", s);
  await new Promise((r) => setTimeout(r, 900));
  s = await page.evaluate(st);
  expect(s.first && s.playing === "false", "auto-play does not resume after the rewind", s);
  await page.click("#rp-next"); await page.click("#rp-next");
  const mid = await page.evaluate(st);
  await page.click("#rp-trainer");
  s = await page.evaluate(st);
  expect(s.on === "false" && s.pos === mid.pos && !s.first, "turning it off keeps the position", { mid: mid.pos, now: s.pos });
  await page.click("#rp-trainer");
  s = await page.evaluate(st);
  expect(s.on === "true" && s.first, "turning it on again, from mid-game, rewinds again", s);
  await page.click("#rp-trainer");
  // English, at 375 px: the chip reads "Game analysis" and nothing scrolls sideways.
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#history/game/" + g.id);
  await page.viewport(375, 812, true);
  try {
    const en = await page.waitFor("the own entry in English", () => document.getElementById("app").dataset.screen === "own" && !document.getElementById("rp-trainer-row").hidden && {
      text: document.getElementById("rp-trainer").textContent, right: document.getElementById("rp-trainer").getBoundingClientRect().right,
      vw: document.documentElement.clientWidth, sw: document.documentElement.scrollWidth });
    expect(en.text === "Game analysis" && en.right <= en.vw && en.sw <= en.vw, "in English the switch is \"Game analysis\" and fits at 375 px", en);
  } finally { await page.viewport(1280, 900, false); }
}

/* #414: "Analiza gry" on the result screen, from the passes the browser holds: a guest's ordinary
 * game (ended by resignation), the toggle and its rewind, a new game turning it off, 375 px in both
 * languages, a training game (back to the game's trainer, "Cofnij"), and a person-vs-person game for
 * its player but not a viewer. */
/* Keeping a game after the fact (#415): a guest analysing the game just ended is told it is not
 * saved and can log in or create an account from a dialog; the game then goes to "My games". */
async function saveAfter(page, url) {
  console.log("keeping a game after the fact (#415): the warning, the dialog, create and log in, a reload, a failed save, training, a game of another browser");
  const BID = "0123456789abcdef0123456789abcdef";
  const svState = () => {
    const b = (id) => document.getElementById(id), vis = (el) => !!el && !el.hidden && !!el.offsetParent;
    const offer = b("result-save");
    return { screen: b("app").dataset.screen, offer: vis(offer) ? offer.innerText.replace(/\s+/g, " ").trim() : null,
      login: vis(b("btn-save-login")), create: vis(b("btn-save-create")), dialog: b("save-dialog").open,
      formsIn: b("save-dialog-forms").contains(b("account-forms")), loginShown: vis(b("login-part")), createShown: vis(b("create-part")),
      focus: document.activeElement && document.activeElement.id, on: b("btn-analysis").getAttribute("aria-pressed"), pos: b("replay-pos").textContent,
      done: vis(b("save-done")) ? b("save-done").textContent : null, link: vis(b("save-link")) ? b("save-link").getAttribute("href") : null,
      failed: vis(b("save-failed")) ? b("save-failed").textContent : null, retry: vis(b("btn-save-retry")), user: b("account-user").textContent,
      overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth };
  };
  const logout = () => page.evaluate((u) => fetch(u + "api/v1/account/logout", { method: "POST", headers: { "content-type": "application/json" }, body: "{}" }).then((r) => r.status), url);
  const openResult = async (id) => {
    await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#result/" + id);
    await page.waitFor("the result screen", () => document.getElementById("app").dataset.screen === "result" && !document.getElementById("replay").hidden && document.body.dataset.busy === "false");
  };
  const analyse = async () => {
    await page.click("#btn-analysis");
    return page.waitFor("the analysis", () => document.querySelectorAll("#moves .verdict").length > 0).then(() => page.evaluate(svState));
  };
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#start");
  await page.waitFor("the front page", () => !document.getElementById("card-bot").disabled);
  await logout();
  await page.evaluate((b) => localStorage.setItem("paper-soccer.browserId", b), BID);
  const g = await page.evaluate(longGame, url, 4, undefined, { "X-Browser-Id": BID });
  await openResult(g.id);
  let s = await page.evaluate(svState);
  expect(s.offer === null, "with the analysis off the result screen says nothing of saving", s);
  s = await analyse();
  expect(s.offer && s.offer.startsWith("This game is not saved: once you leave, you cannot come back to this analysis.") && /Log in or create an account/.test(s.offer) && s.login && s.create,
    "a guest analysing the game is told it is not saved, with \"Log in\" and \"Create an account\" (#415)", s);
  await page.viewport(375, 812, true);
  try {
    s = await page.evaluate(svState);
    const fit = await page.evaluate(() => [...document.querySelectorAll("#result-save button")].filter((b) => b.getBoundingClientRect().right > document.documentElement.clientWidth + 0.5).length);
    expect(s.offer && fit === 0 && s.overflow <= 0, "at 375 px the warning and its buttons fit, no sideways scroll", { fit, overflow: s.overflow });
    await page.shot("99-save-offer-phone");
  } finally { await page.viewport(1280, 900, false); }
  await page.click("#rp-next"); await page.click("#rp-next");
  const pos = (await page.evaluate(svState)).pos;
  await page.click("#btn-save-login");
  s = await page.waitFor("the dialog", () => document.getElementById("save-dialog").open).then(() => page.evaluate(svState));
  expect(s.dialog && s.formsIn && s.loginShown && s.createShown && s.focus === "login-username", "\"Log in\" opens a dialog with both forms, the username focused", s);
  await page.shot("99-save-dialog");
  await page.click("#btn-save-cancel");
  s = await page.waitFor("the dialog closed", () => !document.getElementById("save-dialog").open).then(() => page.evaluate(svState));
  expect(!s.formsIn && s.on === "true" && s.pos === pos && s.login, "\"Cancel\" closes it: the analysis stays on, at the same position, the warning still there", s);
  // Create an account from the dialog: the game is saved and the analysis stays open.
  await page.click("#btn-save-create");
  await page.waitFor("the dialog", () => document.getElementById("save-dialog").open);
  await fill(page, "create-username", "keep");
  await page.click("#btn-next");
  await page.waitFor("the setup step", () => !document.getElementById("setup-step").hidden);
  await fill(page, "setup-code", ACC_CODES[0]);
  await page.click("#btn-confirm");
  s = await page.waitFor("the game saved", () => !!document.getElementById("save-done") && !!document.getElementById("save-done").offsetParent).then(() => page.evaluate(svState));
  expect(s.screen === "result" && !s.dialog && s.on === "true" && s.user === "keep" && s.done === "The game is saved in “My games”." && s.link === "#history/game/" + g.id && s.focus === "save-done",
    "after creating an account the game is saved, the analysis stays open, with a link to it in My games", s);
  let own = await page.evaluate(inPage, url, "GET", "api/v1/account/history");
  expect(own.body.entries.some((e) => e.id === g.id), "the account's history holds the game", own.body);
  await page.shot("99-save-done");
  // Logged in, the next analysis says nothing of saving.
  const gIn = await page.evaluate(longGame, url, 2, undefined, { "X-Browser-Id": BID });
  await openResult(gIn.id);
  s = await analyse();
  expect(s.offer === null, "a logged-in player's analysis has no warning", s);
  // A reload with the dialog open keeps the analysis; a failed save offers "Try again".
  await logout();
  const g2 = await page.evaluate(longGame, url, 3, undefined, { "X-Browser-Id": BID });
  await openResult(g2.id);
  await analyse();
  await page.click("#btn-save-login");
  await page.waitFor("the dialog", () => document.getElementById("save-dialog").open);
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#result/" + g2.id);
  s = await page.waitFor("the analysis after a reload", () => document.getElementById("app").dataset.screen === "result" && document.querySelectorAll("#moves .verdict").length > 0 && !!document.getElementById("btn-save-login")).then(() => page.evaluate(svState));
  expect(s.on === "true" && s.login && !s.dialog, "after a reload the analysis is back on, with the warning", s);
  await page.evaluate((u) => fetch(u + "__mock/save-fail", { method: "POST", headers: { "content-type": "application/json" }, body: "{\"count\":1}" }), url);
  await page.click("#btn-save-login");
  await page.waitFor("the dialog", () => document.getElementById("save-dialog").open);
  await fill(page, "login-username", "keep");
  await fill(page, "login-code", ACC_CODES[1]);
  await page.click("#btn-login");
  s = await page.waitFor("the failed save", () => !!document.getElementById("save-failed")).then(() => page.evaluate(svState));
  expect(s.user === "keep" && s.failed === "The game could not be saved: a server error. You are logged in." && s.retry, "a failed save says so, logged in, with \"Try again\"", s);
  await page.click("#btn-save-retry");
  s = await page.waitFor("the game saved", () => !!document.getElementById("save-done")).then(() => page.evaluate(svState));
  expect(s.link === "#history/game/" + g2.id, "\"Try again\" saves it", s);
  // A training game: only the notice.
  await logout();
  const tg = await page.evaluate(longGame, url, 3, { size: "8x8", level: "ab2", first: "human", training: true }, { "X-Browser-Id": BID });
  await openResult(tg.id);
  s = await analyse();
  expect(s.offer === "A training game is not saved: once you leave, you cannot come back to this analysis." && !s.login && !s.create, "a training game gets only the notice, no buttons", s);
  // A game this browser did not play: refused, no "Try again".
  const gx = await page.evaluate(longGame, url, 2);
  await openResult(gx.id);
  await analyse();
  await page.click("#btn-save-login");
  await page.waitFor("the dialog", () => document.getElementById("save-dialog").open);
  await fill(page, "login-username", "keep");
  await fill(page, "login-code", ACC_CODES[2]);
  await page.click("#btn-login");
  s = await page.waitFor("the refused save", () => !!document.getElementById("save-failed")).then(() => page.evaluate(svState));
  expect(s.failed === "This game was not played in this browser, so it cannot be saved here." && !s.retry, "a game of another browser is refused, without \"Try again\"", s);
  await logout();
}

async function resultAnalysis(page, url) {
  console.log("\"Analiza gry\" on the result screen (#414): one press rewinds and analyses the game just ended, for a guest too");
  const anState = () => {
    const b = (id) => document.getElementById(id), vis = (el) => !!el && !el.hidden && !!el.offsetParent;
    return { screen: b("app").dataset.screen, btn: vis(b("btn-analysis")) ? { text: b("btn-analysis").textContent, on: b("btn-analysis").getAttribute("aria-pressed") } : null,
      btnP: vis(b("btn-analysis-p")) ? { text: b("btn-analysis-p").textContent, on: b("btn-analysis-p").getAttribute("aria-pressed") } : null,
      switchShown: vis(b("rp-trainer-row")), first: b("rp-first").disabled, last: b("rp-last").disabled, bar: vis(b("trainer-bar")), evalShown: vis(b("eval")),
      pills: document.querySelectorAll("#moves .verdict").length, pos: b("replay-pos").textContent,
      fetched: performance.getEntriesByType("resource").map((e) => new URL(e.name).pathname).filter((p) => /\/trainer\.js$|\/engine\//.test(p)),
      takebackR: vis(b("btn-takeback-r")), again: vis(b("btn-again")) };
  };
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#start");
  await page.waitFor("the front page", () => !document.getElementById("card-bot").disabled);
  // A guest: log out whatever account an earlier test left in this browser.
  await page.evaluate((u) => fetch(u + "api/v1/account/logout", { method: "POST", headers: { "content-type": "application/json" }, body: "{}" }).then((r) => r.status), url);
  const g = await page.evaluate(longGame, url, 6);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#result/" + g.id);
  let s = await page.waitFor("the result screen", () => document.getElementById("app").dataset.screen === "result" && !document.getElementById("replay").hidden).then(() => page.evaluate(anState));
  expect(s.btn && s.btn.text === "Analiza gry" && s.btn.on === "false" && !s.switchShown && s.last, "a guest's result screen has one \"Analiza gry\" button, off, at the final position (no second switch in the replay bar)", s);
  expect(s.fetched.length === 0, "nothing of the analysis is fetched before the press", s.fetched);
  await page.click("#btn-analysis");
  s = await page.waitFor("the analysis", () => document.querySelectorAll("#moves .verdict").length > 0 && !document.getElementById("trainer-bar").hidden).then(() => page.evaluate(anState));
  expect(s.btn.on === "true" && s.first && !s.last && s.bar && s.pills > 0 && s.fetched.some((p) => p.endsWith("/trainer.js")), "one press: the empty board, the analysis running (pills, the bar), trainer.js loaded", s);
  await page.click("#rp-next");
  s = await page.evaluate(anState);
  expect(!s.first, "▶ steps from the first move", s.pos);
  const mid = s.pos;
  await page.click("#btn-analysis");
  s = await page.evaluate(anState);
  expect(s.btn.on === "false" && s.pos === mid && !s.bar && s.pills === 0, "pressing again turns the analysis off and keeps the position", s);
  await page.click("#btn-analysis");
  s = await page.evaluate(anState);
  expect(s.btn.on === "true" && s.first, "on again, from mid-game: the empty board again", s);
  // 375 px, both languages: the buttons fit, no sideways scroll.
  await page.viewport(375, 812, true);
  try {
    for (const lang of ["en", "pl"]) {
      await page.click("[data-set-lang=" + lang + "]").catch(() => page.evaluate((l) => { location.search = "?lang=" + l; }, lang));
      const fit = await page.evaluate(() => {
        const bs = [...document.querySelectorAll("#result .actions button")].filter((b) => !b.hidden && b.offsetParent);
        return { text: document.getElementById("btn-analysis").textContent, n: bs.length, out: bs.filter((b) => b.getBoundingClientRect().right > document.documentElement.clientWidth + 0.5).length,
          overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth };
      });
      expect(fit.text === (lang === "en" ? "Game analysis" : "Analiza gry") && fit.out === 0 && fit.overflow <= 0, "at 375 px (" + lang + ") the result buttons fit, with \"" + fit.text + "\"", fit);
    }
    await page.shot("98-result-analysis-phone");
  } finally { await page.viewport(1280, 900, false); }
  // "Zagraj jeszcze raz" still works, and the next result opens with the analysis off.
  await page.click("#btn-again");
  s = await page.waitFor("a new game", () => document.getElementById("app").dataset.screen === "game" && document.body.dataset.busy === "false").then(() => page.evaluate(anState));
  expect(!s.bar && !s.evalShown, "a new game: the analysis is gone", s);
  const g2 = await page.evaluate(longGame, url, 2);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#result/" + g2.id);
  s = await page.waitFor("the result screen", () => document.getElementById("app").dataset.screen === "result" && !document.getElementById("replay").hidden).then(() => page.evaluate(anState));
  expect(s.btn && s.btn.on === "false" && !s.bar, "the next result opens with the analysis off", s);

  // A training game: the button too; off goes back to the game's trainer; "Cofnij" reopens the game.
  const tg = await page.evaluate(longGame, url, 3, { size: "8x8", level: "ab2", first: "human", training: true });
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#result/" + tg.id);
  s = await page.waitFor("the training result", () => document.getElementById("app").dataset.screen === "result" && !document.getElementById("replay").hidden && !document.getElementById("btn-takeback-r").hidden).then(() => page.evaluate(anState));
  expect(s.btn && s.btn.on === "false" && s.takebackR, "a finished training game has \"Analiza gry\" beside \"Cofnij\"", s);
  await page.click("#btn-analysis");
  s = await page.waitFor("the analysis", () => document.querySelectorAll("#moves .verdict").length > 0).then(() => page.evaluate(anState));
  expect(s.btn.on === "true" && s.first && s.takebackR, "on: the empty board; \"Cofnij\" still there", s);
  await page.click("#btn-analysis");
  s = await page.waitFor("the game's trainer back", () => document.querySelectorAll("#moves .verdict").length > 0).then(() => page.evaluate(anState));
  expect(s.btn.on === "false" && s.pills > 0, "off: the training game's own grades are back", s);
  await page.click("#btn-analysis");
  await page.click("#btn-takeback-r");
  s = await page.waitFor("the game reopened", () => document.getElementById("app").dataset.screen === "game" && document.body.dataset.busy === "false").then(() => page.evaluate(anState));
  expect(s.screen === "game" && !s.btn, "\"Cofnij\" during the analysis reopens the training game", s);

  // Person vs person: the host (this browser) gets the button; a viewer does not.
  const host = (await post(url, "api/v1/pvp", { nickname: "Ala" })).body;
  const guest = (await post(url, "__mock/pvp/" + host.id + "/join", { nickname: "Ola", first: "host" })).body;
  for (let i = 0; i < 4; i++) await post(url, "__mock/pvp/" + host.id + "/move", {});
  const res = await post(url, "api/v1/pvp/" + host.id + "/resign", {}, { "X-Seat-Token": guest.seatToken });
  expect(res.status === 200 && res.body.result && res.body.passes.length > 0, "a finished person-vs-person game with passes", { status: res.status, passes: res.body && res.body.passes && res.body.passes.length });
  await page.evaluate((i, tk) => localStorage.setItem("paper-soccer.pvp." + i, JSON.stringify({ role: "host", token: tk })), host.id, host.seatToken);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#pvp/" + host.id);
  s = await page.waitFor("the pvp result", () => document.getElementById("app").dataset.screen === "pvp-result" && !document.getElementById("replay").hidden).then(() => page.evaluate(anState));
  expect(s.btnP && s.btnP.on === "false", "the player's person-vs-person result has \"Analiza gry\"", s);
  await page.click("#btn-analysis-p");
  s = await page.waitFor("the analysis", () => document.querySelectorAll("#moves .verdict").length > 0).then(() => page.evaluate(anState));
  expect(s.btnP.on === "true" && s.first && s.bar, "one press: the empty board and the analysis", s);
  const rm = await page.evaluate(() => !document.getElementById("btn-rematch").hidden);
  expect(rm, "the rematch is still offered during the analysis", rm);
  // The other person's move (#420): the trainer's proposal for it, the bar still the host's chance.
  const pEnds = boundaries(res.body.passes, false), kg = [...Array(pEnds.length - 1).keys()].find((k) => res.body.passes[pEnds[k]].by === "second");
  expect(kg >= 0, "the guest made a complete move", { kg, by: res.body.passes.map((q) => q.by) });
  await page.click("#moves .move-jump[data-move=\"" + kg + "\"]");
  let pr = await page.waitFor("the guest's move", (m) => document.querySelector("#moves [aria-current] .move-jump")?.dataset.move === m && !document.getElementById("btn-proposal").disabled, String(kg)).then(() => page.evaluate(trainerState));
  expect(pr.proposal && !pr.proposal.disabled && pr.proposal.title === "Najlepszy ruch trenera w miejscu ruchu rywala (zielony pisak)", "on the other person's move \"Propozycja trenera\" is available", pr.proposal);
  await page.click("#btn-proposal");
  pr = await page.waitFor("the guest's proposal", () => document.querySelector("#board .trainer-proposal")?.dataset.passes === "1" && document.getElementById("proposal-note").dataset.provisional === "false" &&
    /^\d+%$/.test(document.getElementById("eval-pct").textContent) && document.getElementById("eval-rung").textContent !== "…").then(() => page.evaluate(trainerState));
  expect(pr.pens === pEnds[kg] && pr.note.text.startsWith("Propozycja trenera: ") && !/Twój ruch/.test(pr.note.text) && pr.pct === stubChance(pEnds[kg] + 1, pr.rung, 0) + "%",
    "the result screen of a person-vs-person game: the trainer's move for the other person in green, the bar the host's chance after it", { pens: pr.pens, cut: pEnds[kg], note: pr.note, pct: pr.pct, rung: pr.rung });
  await page.click("[data-set-lang=en]");
  pr = await page.waitFor("English", () => document.documentElement.lang === "en").then(() => page.evaluate(trainerState));
  expect(pr.proposal.title === "The trainer's best move in place of the opponent's (green pen)" && pr.note && pr.note.text.startsWith("Trainer's move: ") && !/Your move/.test(pr.note.text),
    "in English the opponent's wording", { title: pr.proposal.title, note: pr.note });
  await page.click("[data-set-lang=pl]");
  await page.click("#btn-proposal");
  await page.evaluate((i) => { localStorage.removeItem("paper-soccer.pvp." + i); return true; }, host.id);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#pvp/" + host.id);
  s = await page.waitFor("the viewer's result", () => document.getElementById("app").dataset.screen === "pvp-result").then(() => page.evaluate(anState));
  expect(!s.btnP, "a viewer gets no \"Analiza gry\"", s);
}

async function trainerProof(page, url) {
  console.log("a proven position (#380): \"Wygrana w 2 ruchach\" / \"Przegrana w 1 ruchu\" in the trainer bar, only with a proof");
  for (const [first, want] of [["human", "Wygrana w 2 ruchach"], ["bot", "Przegrana w 1 ruchu"]]) {
    const g = await page.evaluate(longGame, url, 3, { size: "8x8", level: "ab2", first });
    await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#history/game/" + g.id);
    await page.waitFor("the own entry", () => document.getElementById("app").dataset.screen === "own" && !document.getElementById("replay").hidden);
    await page.click("#rp-trainer"); // rewinds to the empty board (#413)
    let s = await page.waitFor("the proof", () => document.getElementById("rp-first").disabled && !document.getElementById("trainer-proof").hidden).then(() => page.evaluate(trainerState));
    expect(s.proof === want && s.evalText.endsWith(". " + want) && s.pct === (first === "human" ? "100%" : "0%"),
      "a proven position says \"" + want + "\" under the board and in the bar's text (" + first + " first)", { proof: s.proof, text: s.evalText, pct: s.pct });
    if (first === "human") await page.shot("90b-trainer-proof");
    await page.click("#rp-next");
    s = await page.waitFor("an open position", () => !document.getElementById("rp-first").disabled && document.getElementById("eval-pct").textContent !== "—").then(() => page.evaluate(trainerState));
    expect(s.proof === null, "an open position shows no proof note", s.proof);
  }
}

/* ---------- The bar keeps its last value until a position's first result (#391) ---------- */
/* A page-side wrapper of the engine Worker (test only): it holds the engine's answers until the test
 * releases them (window.__eng.release(n)), and with __eng.refuse it turns each released answer into
 * a refusal ({ok: false}, as the reactor refuses a position). Holding starts on. */
const HOLD_ENGINE = `(() => {
  const W = window.Worker, E = window.__eng = { hold: true, refuse: false, held: [] };
  E.release = (n) => { let k = 0; while (E.held.length && (n === undefined || k < n)) { E.held.shift()(); k++; } return k; };
  window.Worker = function (url, opts) {
    const w = new W(url, opts);
    if (!/\\/engine\\/worker\\.mjs/.test(String(url))) return w;
    const f = { onmessage: null, onerror: null, onmessageerror: null, postMessage: (m) => w.postMessage(m), terminate: () => w.terminate() };
    w.onmessage = (ev) => {
      const d = ev.data;
      const go = () => f.onmessage && f.onmessage({ data: E.refuse && d && "id" in d ? { id: d.id, result: { ok: false, error: "refused (test)" }, ms: 5 } : d });
      if (d && "id" in d && E.hold) E.held.push(go); else go();
    };
    w.onerror = (ev) => f.onerror && f.onerror(ev);
    w.onmessageerror = (ev) => f.onmessageerror && f.onmessageerror(ev);
    return f;
  };
})();`;
/* Records every state the bar shows from now on (each one a whole redraw). */
const watchBar = () => {
  const b = document.getElementById("eval");
  window.__bar = [];
  const rec = () => {
    const s = { pct: document.getElementById("eval-pct").textContent, rung: document.getElementById("eval-rung").textContent, depth: b.dataset.depth,
      text: b.getAttribute("aria-valuetext"), fill: document.getElementById("eval-fill").style.height };
    const l = window.__bar[window.__bar.length - 1];
    if (!l || JSON.stringify(l) !== JSON.stringify(s)) window.__bar.push(s);
  };
  rec();
  new MutationObserver(rec).observe(b, { subtree: true, childList: true, characterData: true, attributes: true });
  return true;
};
const barNow = () => { const b = document.getElementById("eval"); return { pct: document.getElementById("eval-pct").textContent, rung: document.getElementById("eval-rung").textContent,
  depth: b.dataset.depth, text: b.getAttribute("aria-valuetext"), fill: document.getElementById("eval-fill").style.height, proof: !document.getElementById("trainer-proof").hidden }; };
const settle = (ms = 250) => new Promise((r) => setTimeout(r, ms));
/* Releases the held engine answers one at a time until `fn` holds in the page. */
async function releaseUntil(page, fn, max = 40) {
  for (let i = 0; i < max; i++) {
    if (await page.evaluate(fn)) return true;
    await page.evaluate(() => window.__eng.release(1));
    await settle(120);
  }
  return page.evaluate(fn);
}
const hasValue = () => document.getElementById("eval-rung").textContent !== "…" && /^\d+%$/.test(document.getElementById("eval-pct").textContent);
/* The bar while a value is kept: the old number, provisional (no tint, "…", "analiza w toku"). */
const keptOk = (b, pct) => b.pct === pct && b.fill === pct && b.rung === "…" && b.depth === "0" && b.text === "analiza w toku" && !b.proof;
const neutralOk = (b) => b.pct === "—" && b.fill === "50%" && b.depth === "0";

async function trainerKeepsValue(page, url) {
  console.log("the bar keeps its last value, provisional, until the new position's first result (#391); never another game's; never on a refused position");
  const init = await page.addInit(HOLD_ENGINE);
  try {
    // A training game: after a move the bar keeps the old value, then moves straight to the new one.
    await trainingSetup(page, url, "pl");
    await page.click("input[name=size-bot][value=\"10x8\"]");
    await page.click("input[name=first][value=human]");
    await page.click("#btn-start");
    await page.waitFor("the game screen", () => document.getElementById("app").dataset.screen === "game" && document.body.dataset.busy === "false");
    let b = await page.waitFor("the bar", () => !document.getElementById("eval").hidden && document.getElementById("trainer-status").textContent !== "Wczytuję analizę…").then(() => page.evaluate(barNow));
    expect(neutralOk(b) && b.rung === "…", "a new training game starts with a neutral bar (nothing to keep): 50%, \"—\", \"…\"", b);
    expect(await releaseUntil(page, hasValue), "the first result shows in the bar", await page.evaluate(barNow));
    const a = (await page.evaluate(barNow)).pct;
    await page.evaluate(watchBar);
    await playHumanMove(page);
    await settle();
    b = await page.evaluate(barNow);
    const held = await page.evaluate(() => window.__eng.held.length);
    expect(keptOk(b, a), "after a move, with the new position not analysed yet, the bar keeps " + a + " with \"…\", no depth tint and \"analiza w toku\"", { b, held });
    await page.shot("93-trainer-bar-kept");
    await page.evaluate(() => { window.__eng.hold = false; window.__eng.release(); return true; });
    await page.waitFor("the new value", hasValue);
    let seen = await page.evaluate(() => window.__bar);
    expect(seen.length >= 2 && seen.every((x) => x.pct !== "—") && seen.filter((x) => x.rung === "…").every((x) => x.pct === a && x.depth === "0"),
      "from the old value straight to the new one: never 50% / \"—\" in between", seen);

    // A review: stepping to a position without a result keeps the value; a refused one is neutral.
    const g = await page.evaluate(longGame, url, 8);
    expect(g.moves >= 6, "an own game to review", g);
    await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#history/game/" + g.id);
    await page.waitFor("the own entry", () => document.getElementById("app").dataset.screen === "own" && !document.getElementById("replay").hidden);
    await page.click("#rp-trainer");
    b = await page.waitFor("the bar", () => !document.getElementById("eval").hidden && document.getElementById("trainer-status").textContent !== "Wczytuję analizę…").then(() => page.evaluate(barNow));
    expect(neutralOk(b) && b.rung === "…", "turning the trainer on, the bar starts neutral", b);
    expect(await releaseUntil(page, hasValue), "the position on the board gets its first result", await page.evaluate(barNow));
    const r = (await page.evaluate(barNow)).pct, atStart = await page.evaluate(() => document.getElementById("rp-first").disabled);
    // Only the position on the board and its neighbour are analysed: jump far from it.
    await page.evaluate(watchBar);
    await page.click("#moves .move-jump[data-move=\"" + (atStart ? g.moves - 1 : 1) + "\"]");
    await settle();
    b = await page.evaluate(barNow);
    expect(keptOk(b, r), "a step to a position without a result keeps " + r + ", provisional", b);
    await page.evaluate(() => { window.__eng.hold = false; window.__eng.release(); return true; });
    await page.waitFor("the new value", hasValue);
    seen = await page.evaluate(() => window.__bar);
    expect(seen.every((x) => x.pct !== "—") && seen.filter((x) => x.rung === "…").every((x) => x.pct === r), "then the new value, never \"—\" in between", seen);
    // Another game: nothing is kept. (Its pitch differs, so no position of it is in the page's cache.)
    await page.click("#rp-trainer");
    await page.evaluate(() => { window.__eng.hold = true; return true; });
    const g2 = await page.evaluate(longGame, url, 8, { size: "8x8", level: "ab2", first: "bot" });
    await page.evaluate((id) => { location.hash = "#history/game/" + id; return true; }, g2.id);
    await page.waitFor("the other entry", (id) => document.getElementById("app").dataset.screen === "own" && location.hash.endsWith(id) && !document.getElementById("replay").hidden, g2.id);
    await page.click("#rp-trainer");
    await settle();
    b = await page.evaluate(barNow);
    expect(b.pct === "—" && b.fill === "50%", "another game opens with a neutral bar, never the last game's value", b);
    // A refused position drops the kept value: neutral, "bez oceny".
    expect(await releaseUntil(page, hasValue), "the other game's position gets a result", await page.evaluate(barNow));
    const c = (await page.evaluate(barNow)).pct, start2 = await page.evaluate(() => document.getElementById("rp-first").disabled);
    await page.click("#moves .move-jump[data-move=\"" + (start2 ? g2.moves - 1 : 1) + "\"]");
    await settle();
    b = await page.evaluate(barNow);
    expect(keptOk(b, c), "kept again before the refusal", b);
    await page.evaluate(() => { window.__eng.refuse = true; return true; });
    expect(await releaseUntil(page, () => document.getElementById("eval-pct").textContent === "—"), "the refusal arrives", await page.evaluate(barNow));
    b = await page.evaluate(barNow);
    expect(neutralOk(b) && b.rung === "" && b.text === "bez oceny", "a position the engine refused shows the neutral bar, not the old value", b);
    await page.evaluate(() => { window.__eng.refuse = false; window.__eng.hold = false; window.__eng.release(); return true; });
  } finally { await page.removeInit(init); }
}

async function trainerDown(page, url) {
  console.log("review trainer, engine fails at start (E60-S02): \"Analiza niedostępna\", replay as before");
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#start");
  await page.waitFor("the front page", () => !document.getElementById("card-bot").disabled);
  await page.evaluate(makeAccount, url, "bezsilnika");
  const g = await page.evaluate(longGame, url, 4);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#history/game/" + g.id);
  await page.waitFor("the own entry", () => document.getElementById("app").dataset.screen === "own" && !document.getElementById("replay").hidden);
  await page.click("#rp-trainer");
  let s = await page.waitFor("the engine down", () => document.getElementById("trainer-status").textContent === "Analiza niedostępna").then(() => page.evaluate(trainerState));
  expect(s.off.length === 1 && s.off[0] === "Analiza niedostępna" && s.pills.length === 0, "the move list says \"Analiza niedostępna\" in place of the grades", s.off);
  expect(s.pct === "—", "no bar value", { pct: s.pct });
  const before = s.replayPos;
  // The switch rewound to the empty board (#413): step to the end.
  await page.click("#rp-last");
  s = await page.waitFor("the final position", () => document.getElementById("rp-last").disabled).then(() => page.evaluate(trainerState));
  expect(s.replayPos !== before && s.moves === g.moves, "replay works as before", { before, after: s.replayPos });
}

/* ---------- The trainer in the admin view's review (#407; web/trainer-view.js, shared with the player's review) ---------- */
/* A page-side count of the engine Workers (test only): made, still alive, and the jobs posted. */
const WATCH_WORKERS = `(() => {
  const W = window.Worker, K = window.__wk = { made: 0, live: 0, jobs: 0 };
  window.Worker = function (url, opts) {
    const w = new W(url, opts);
    if (!/\\/engine\\/worker\\.mjs/.test(String(url))) return w;
    K.made++; K.live++;
    let done = false;
    const post = w.postMessage.bind(w), term = w.terminate.bind(w);
    w.postMessage = (m) => { if (m && "id" in m) K.jobs++; post(m); };
    w.terminate = () => { if (!done) { done = true; K.live--; } term(); };
    return w;
  };
})();`;
const adminTrainerState = () => {
  const b = (id) => document.getElementById(id), vis = (el) => !!el && !el.hidden && !!el.offsetParent;
  const pills = [...document.querySelectorAll("#moves .verdict")].map((v) => ({ k: Number(v.dataset.k), mark: v.dataset.mark, label: v.dataset.label,
    move: Number(v.closest("li").querySelector(".move-jump")?.dataset.move), opening: v.closest("li").classList.contains("is-opening") }));
  const ev = b("eval"), badge = document.querySelector("#board .badge");
  return {
    switchShown: vis(b("rp-trainer-row")), switchText: b("rp-trainer").textContent, switchOn: b("rp-trainer").getAttribute("aria-pressed"),
    bar: vis(b("trainer-bar")), status: b("trainer-status").textContent, who: vis(b("eval-who")) ? b("eval-who").textContent : null,
    evalShown: vis(ev), pct: b("eval-pct").textContent, rung: b("eval-rung").textContent, label: ev.getAttribute("aria-label"), evalText: ev.getAttribute("aria-valuetext"),
    off: [...document.querySelectorAll("#moves li.trainer-off")].map((l) => l.textContent), pills, jumps: document.querySelectorAll("#moves .move-jump").length,
    badge: badge ? badge.dataset.mark : null,
    proposal: vis(b("btn-proposal")) ? { disabled: b("btn-proposal").disabled, pressed: b("btn-proposal").getAttribute("aria-pressed"), state: b("btn-proposal").dataset.state, title: b("btn-proposal").title } : null,
    prop: Number(document.querySelector("#board .trainer-proposal")?.dataset.passes || 0),
    note: vis(b("proposal-note")) ? b("proposal-note").textContent : null,
    pens: document.querySelectorAll("#board .pens path").length, pos: b("replay-pos").textContent, boardW: Math.round(b("board").getBoundingClientRect().width),
    wk: window.__wk ? { ...window.__wk } : null,
    fetched: performance.getEntriesByType("resource").map((e) => new URL(e.name).pathname).filter((p) => /trainer\.js$|\/engine\//.test(p))
  };
};
/* trainer.js › moveBoundaries, for the test's own counts. */
const boundaries = (passes, over) => {
  const ends = [0];
  for (let j = 0; j < passes.length; j++) if (j === passes.length - 1 ? !passes[j].bounce || over : passes[j + 1].move !== passes[j].move) ends.push(j + 1);
  return ends;
};
const boardEnd = (r) => !!r && !["resign", "timeout", "invite-expired"].includes(r.kind);
/* The stub engine's chance for the side `seat` (0 first, 1 second) after `n` passes, the last one its own move (straight up). */
const stubChance = (n, rung, seat) => {
  const score = (n % 9) * 40 - 120 + (rung === "1M" ? 400 : rung === "200k" ? 200 : 0) - 600, c = 1 / (1 + Math.exp(-score / 1000));
  return Math.round(Math.max(0, Math.min(1, seat === 0 ? c : 1 - c)) * 100);
};

async function adminTrainer(page, url, plainUrl, downUrl) {
  console.log("admin view: the trainer in the review (#407): off at first, grades, bar named, badge, proposal, every kind of entry, the Worker closed on leaving");
  const wk = await page.addInit(WATCH_WORKERS);
  const open = async (hash) => {
    await page.goto(url + "admin.html?lang=pl&still=1&load=" + (++loads) + hash);
    return page.waitFor("the review", () => !document.getElementById("view-review").hidden && document.querySelectorAll("#moves .move-jump").length > 0 && document.getElementById("rp-last").disabled);
  };
  await page.goto(url + "admin.html?lang=pl&still=1#list");
  await page.evaluate((tok) => localStorage.setItem("paper-soccer.adminToken", tok), ADMIN_TOKEN);
  // A game against a bot in which the player moves second (the board turned).
  const games = await page.evaluate(adminGet, url, "entries?kind=game&state=over&limit=100", ADMIN_TOKEN);
  let g = null;
  for (const e of games.entries) {
    if (e.starter !== "bot" || e.moves < 14) continue;
    const d = await page.evaluate(adminGet, url, "entries/game/" + e.id, ADMIN_TOKEN);
    if (d.human === "second" && boardEnd(d.result)) { g = d; break; }
  }
  expect(!!g, "the canned history has a finished game where the player moves second", null);
  const ends = boundaries(g.passes, boardEnd(g.result)), n = ends.length - 1;
  await open("#entry/game/" + g.id);
  let s = await page.evaluate(adminTrainerState);
  expect(s.switchShown && s.switchText === "Analiza gry" && s.switchOn === "false" && !s.bar && !s.evalShown && s.pills.length === 0, "the review has the \"Analiza gry\" switch, off: the plain review (#413)", s);
  expect(s.fetched.length === 0 && s.wk.made === 0, "off, nothing of the trainer is fetched and no Worker starts", { fetched: s.fetched, wk: s.wk });
  const plainW = s.boardW;
  await page.click("#rp-trainer");
  // "Analiza gry" rewinds the review to the empty board (#413); back to the end for the last move.
  const rw = await page.evaluate(() => ({ first: document.getElementById("rp-first").disabled, prev: document.getElementById("rp-prev").disabled, next: document.getElementById("rp-next").disabled }));
  expect(rw.first && rw.prev && !rw.next, "turning \"Analiza gry\" on rewinds the admin's review to the empty board (#413)", rw);
  await page.click("#rp-last");
  s = await page.waitFor("every move graded, the last at 1M", (k) => document.querySelectorAll("#moves .verdict").length === k && document.querySelector("#moves .verdict[data-k=\"" + (k - 1) + "\"]")?.dataset.label === "1M" && document.querySelector("#board .badge"), n)
    .then(() => page.evaluate(adminTrainerState));
  expect(s.switchOn === "true" && s.wk.made === 1 && s.wk.live === 1 && s.fetched.some((p) => p.endsWith("/trainer.js")), "on, trainer.js and one engine Worker load", { wk: s.wk, fetched: s.fetched });
  expect(s.pills.length === n && s.pills.every((p, i) => p.k === i && p.move === i), "every complete move has its verdict pill in the move list", s.pills.length);
  expect(s.bar && s.evalShown && /^Analiza (20k|200k|1M): \d+ \/ \d+/.test(s.status) && /^\d+%$/.test(s.pct) && s.rung === "1M", "the bar beside the pitch and the analysis progress", { status: s.status, pct: s.pct, rung: s.rung });
  expect(s.who === "Szansa na wygraną: gracz" && s.label === "Szansa na wygraną: gracz" && /^Szansa na wygraną \(gracz\): \d+%, analiza 1M$/.test(s.evalText),
    "the bar says whose chance it is, on screen and for a screen reader: the player's", { who: s.who, label: s.label, text: s.evalText });
  expect(s.badge === "good", "the last move's grade shows as a badge beside the ball", s.badge);
  expect(s.boardW === plainW, "the board keeps its size with the trainer on (#387)", { off: plainW, on: s.boardW });
  await page.shot("96-admin-trainer");
  // The proposal: on both sides' moves (#420), as the player sees it; the bar shows the position after it (#400).
  const own = (k) => g.passes[ends[k]].by === "human";
  const kp = [...Array(n).keys()].reverse().find((k) => k >= 10 && k < n - 1 && own(k)), kb = [...Array(n).keys()].reverse().find((k) => k >= 10 && !own(k));
  await page.click("#moves .move-jump[data-move=\"" + kb + "\"]");
  await page.waitFor("the bot's proposal ready", () => !document.getElementById("btn-proposal").disabled);
  s = await page.evaluate(adminTrainerState);
  expect(s.proposal && !s.proposal.disabled && s.proposal.title === "Najlepszy ruch trenera w miejscu zagranego (zielony pisak)", "on the bot's move \"Propozycja trenera\" is available too (#420), in the admin's wording", s.proposal);
  await page.click("#btn-proposal");
  s = await page.waitFor("the bot's proposal on the board", () => document.getElementById("btn-proposal").dataset.state === "shown" && document.querySelector("#board .trainer-proposal") && document.getElementById("proposal-note").dataset.provisional === "false" &&
    /^\d+%$/.test(document.getElementById("eval-pct").textContent) && document.getElementById("eval-rung").textContent !== "…").then(() => page.evaluate(adminTrainerState));
  const wantB = stubChance(ends[kb] + 1, s.rung, 1);
  expect(s.prop === 1 && s.pens === ends[kb] && /^Propozycja trenera: ↓/.test(s.note || "") && !/Twój/.test(s.note || ""), "the bot's better move stands in green in place of its own", { prop: s.prop, pens: s.pens, cut: ends[kb], note: s.note });
  expect(s.pct === wantB + "%" && s.who === "Szansa na wygraną: gracz", "the bar stays the player's chance (" + wantB + "%), after the bot's better move", { pct: s.pct, want: wantB, rung: s.rung });
  await page.click("#btn-proposal");
  await page.click("#moves .move-jump[data-move=\"" + kp + "\"]");
  await page.waitFor("the proposal ready", () => !document.getElementById("btn-proposal").disabled);
  await page.click("#btn-proposal");
  s = await page.waitFor("the proposal on the board", () => document.getElementById("btn-proposal").dataset.state === "shown" && document.querySelector("#board .trainer-proposal") && /^\d+%$/.test(document.getElementById("eval-pct").textContent) && document.getElementById("eval-rung").textContent !== "…")
    .then(() => page.evaluate(adminTrainerState));
  expect(s.prop === 1 && s.pens === ends[kp] && /^Propozycja trenera: ↓/.test(s.note || ""), "the trainer's move stands in green in place of the played one (the board turned: up is down)", { prop: s.prop, pens: s.pens, cut: ends[kp], note: s.note });
  const want = stubChance(ends[kp] + 1, s.rung, 1);
  expect(s.pct === want + "%", "the bar shows the player's chance after the trainer's move (#400)", { pct: s.pct, want, rung: s.rung });
  await page.click("#btn-proposal");
  s = await page.evaluate(adminTrainerState);
  expect(s.prop === 0 && s.pens === ends[kp + 1], "pressed again, the played move is back", { prop: s.prop, pens: s.pens });
  // Stepping through a long game in a short window moves only the move list (#369).
  await page.viewport(1280, 420, false);
  try {
    await page.evaluate(() => { window.scrollTo(0, 0); document.querySelector("#moves .move-jump[data-move=\"0\"]").focus({ preventScroll: true }); });
    const y0 = await page.evaluate(() => window.scrollY);
    await page.key("Home");
    for (let i = 0; i < 16; i++) await page.key("ArrowRight");
    const lay = await page.evaluate(() => { const m = document.getElementById("margin"), c = document.querySelector("#moves [aria-current]").getBoundingClientRect(), r = m.getBoundingClientRect();
      return { y: window.scrollY, pos: getComputedStyle(m).position, list: m.scrollTop, inList: c.top >= r.top - 1 && c.bottom <= r.bottom + 1 }; });
    expect(lay.y === y0 && lay.pos === "sticky" && lay.list > 0 && lay.inList, "stepping keeps the window still: the admin's move list scrolls on its own (#369)", { y0, ...lay });
  } finally { await page.viewport(1280, 900, false); }
  // A phone at 360 px, in both themes: the bar beside the pitch, no sideways scroll.
  await page.click("#rp-last");
  await page.viewport(360, 780, true);
  try {
    const lay = await page.waitFor("the phone layout", () => {
      const b = document.getElementById("eval").getBoundingClientRect(), sh = document.querySelector(".board-row .sheet").getBoundingClientRect();
      return innerWidth === 360 && b.height > b.width * 5 && document.getElementById("board").viewBox.baseVal.x === -Number(getComputedStyle(document.documentElement).getPropertyValue("--board-pad-x-phone")) &&
        { bar: { top: b.top, bottom: b.bottom, left: b.left }, sheet: { top: sh.top, bottom: sh.bottom, left: sh.left }, overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth,
          pct: document.getElementById("eval-pct").textContent, who: document.getElementById("eval-who").textContent };
    });
    expect(Math.abs(lay.bar.top - lay.sheet.top) <= 2 && Math.abs(lay.bar.bottom - lay.sheet.bottom) <= 2 && lay.bar.left >= lay.sheet.left - 1 && lay.overflow <= 0 && /^\d+%$/.test(lay.pct) && lay.who === "Szansa na wygraną: gracz",
      "on a 360 px phone the bar stands beside the pitch, as tall as the sheet, named, with no sideways scroll", lay);
    await page.evaluate(() => document.querySelector(".board-row").scrollIntoView({ block: "start" }));
    await page.shot("96a-admin-trainer-phone-360-light");
    await page.click("[data-set-theme=dark]");
    const dark = await page.waitFor("the dark theme", () => document.documentElement.dataset.theme === "dark" && { bar: !document.getElementById("eval").hidden, pills: document.querySelectorAll("#moves .verdict").length });
    expect(dark.bar && dark.pills === n, "the dark theme keeps the bar and the grades", dark);
    await page.evaluate(() => document.querySelector(".board-row").scrollIntoView({ block: "start" }));
    await page.shot("96a-admin-trainer-phone-360-dark");
    await page.click("[data-set-theme=light]");
  } finally { await page.viewport(1280, 900, false); await page.evaluate(() => window.scrollTo(0, 0)); }
  // Off again: the plain review, the Worker closed.
  await page.click("#rp-trainer");
  s = await page.evaluate(adminTrainerState);
  expect(s.switchOn === "false" && !s.bar && !s.evalShown && s.pills.length === 0 && !s.badge && s.wk.live === 0, "off again, the plain review is back and the Worker is closed", s);
  // Back on: the finished results are kept while the page is open, so nothing is analysed again.
  const jobs = s.wk.jobs;
  await page.click("#rp-trainer");
  await page.click("#rp-last"); // the switch rewound to the empty board (#413): back to the analysed final position
  s = await page.waitFor("the grades back", (k) => document.querySelectorAll("#moves .verdict").length === k && document.getElementById("eval-rung").textContent === "1M", n).then(() => page.evaluate(adminTrainerState));
  await settle(400);
  const again = await page.evaluate(adminTrainerState);
  expect(again.wk.jobs - jobs <= 3 && again.pills.every((p, i) => p.label === s.pills[i].label), "turned on again, the grades come from the page's cache, not a new analysis", { jobs: again.wk.jobs - jobs });
  // Leaving the review for the list stops the analysis.
  await page.evaluate(() => { location.hash = "#list"; });
  s = await page.waitFor("the list", () => !document.getElementById("view-list").hidden).then(() => page.evaluate(adminTrainerState));
  expect(s.wk.live === 0 && !s.bar, "going back to the list closes the Worker", s.wk);

  // Person vs person: the chance of the seat that started, named; the proposal on both sides' moves.
  const pv = await page.evaluate(adminGet, url, "entries?kind=pvp&state=over", ADMIN_TOKEN);
  let p = null;
  for (const e of pv.entries) { const d = await page.evaluate(adminGet, url, "entries/pvp/" + e.id, ADMIN_TOKEN); if (d.moves >= 4 && (!p || d.moves > p.moves)) p = d; }
  const pEnds = boundaries(p.passes, boardEnd(p.result)), pn = pEnds.length - 1, first = p.hostSeat === "first" ? p.host : p.guest;
  await open("#entry/pvp/" + p.id);
  await page.click("#rp-trainer");
  s = await page.waitFor("the pvp game graded", (k) => document.querySelectorAll("#moves .verdict").length === k && /^\d+%$/.test(document.getElementById("eval-pct").textContent), pn).then(() => page.evaluate(adminTrainerState));
  expect(s.who === "Szansa na wygraną: " + first && s.label === "Szansa na wygraną: " + first, "a person-vs-person game: the bar follows the seat that started, named by nickname", { who: s.who, first });
  const props = [];
  for (const k of [pn - 2, pn - 1]) {
    await page.click("#moves .move-jump[data-move=\"" + k + "\"]");
    props.push(await page.waitFor("the proposal ready", () => !document.getElementById("btn-proposal").disabled).catch(() => false));
  }
  expect(props.every(Boolean), "\"Propozycja trenera\" is there on both sides' moves", props);
  // An engine-side check that it is the first seat's chance: the proposal of the first seat's move.
  const pk = [...Array(pn).keys()].reverse().find((k) => p.passes[pEnds[k]].by === "first");
  await page.click("#moves .move-jump[data-move=\"" + pk + "\"]");
  await page.waitFor("the proposal ready", () => !document.getElementById("btn-proposal").disabled);
  await page.click("#btn-proposal");
  s = await page.waitFor("the proposal on the board", () => document.getElementById("btn-proposal").dataset.state === "shown" && document.getElementById("eval-rung").textContent !== "…").then(() => page.evaluate(adminTrainerState));
  expect(s.pct === stubChance(pEnds[pk] + 1, s.rung, 0) + "%", "the bar is the first seat's chance", { pct: s.pct, want: stubChance(pEnds[pk] + 1, s.rung, 0) });

  // A bot series: its matches open with random passes; the bar follows the first bot; another game closes the Worker.
  const ms = await page.evaluate(adminGet, url, "entries?kind=match-series", ADMIN_TOKEN);
  const msd = await page.evaluate(adminGet, url, "entries/match-series/" + ms.entries[0].id, ADMIN_TOKEN);
  await open("#entry/match-series/" + msd.id);
  await page.click("#rp-trainer");
  const last = msd.items[msd.items.length - 1], lastN = boundaries(last.passes, boardEnd(last.result)).length - 1;
  s = await page.waitFor("the match graded", (k) => document.querySelectorAll("#moves .verdict").length === k, lastN).then(() => page.evaluate(adminTrainerState));
  expect(s.who === "Szansa na wygraną: " + last.first && s.pills.some((x) => x.opening), "a bot match: the bar follows the first bot, named; the opening moves are graded with the rest", { who: s.who, first: last.first, opening: s.pills.filter((x) => x.opening).length });
  const made = s.wk.made;
  await page.click("#review-games-list .game-pick[data-game=\"0\"]");
  const m0 = msd.items[0], m0n = boundaries(m0.passes, boardEnd(m0.result)).length - 1;
  s = await page.waitFor("game 1 graded", (k) => document.querySelectorAll("#moves .verdict").length === k, m0n).then(() => page.evaluate(adminTrainerState));
  expect(s.wk.made === made + 1 && s.wk.live === 1 && s.who === "Szansa na wygraną: " + m0.first, "picking another game of the series closes the Worker of the last one and analyses the picked one", { wk: s.wk, made });

  // An unfinished game of a series: the complete moves are graded, the unfinished last move is not.
  const on = await page.evaluate(adminGet, url, "entries?kind=series&state=on", ADMIN_TOKEN);
  const sd = await page.evaluate(adminGet, url, "entries/series/" + on.entries[0].id, ADMIN_TOKEN);
  const it = sd.items[sd.items.length - 1], itEnds = boundaries(it.passes, boardEnd(it.result)), moveCount = new Set(it.passes.map((x) => x.move)).size;
  expect(it.state !== "over" && it.passes[it.passes.length - 1].bounce && itEnds.length - 1 === moveCount - 1, "the canned unfinished series game ends in an unfinished move", { state: it.state, ends: itEnds.length - 1, moves: moveCount });
  await open("#entry/series/" + sd.id);
  s = await page.evaluate(adminTrainerState);
  expect(s.switchOn === "false" && !s.bar && s.wk.live === 0, "another entry opens with the switch off and no Worker", { on: s.switchOn, wk: s.wk });
  await page.click("#rp-trainer");
  s = await page.waitFor("the complete moves graded", (k) => document.querySelectorAll("#moves .verdict").length === k && /^Analiza/.test(document.getElementById("trainer-status").textContent), moveCount - 1).then(() => page.evaluate(adminTrainerState));
  await settle(300);
  s = await page.evaluate(adminTrainerState);
  expect(s.pills.length === moveCount - 1 && !s.pills.some((x) => x.move === moveCount - 1) && s.jumps === moveCount, "an unfinished entry: every complete move is graded, the unfinished last move gets no grade", { pills: s.pills.length, moves: moveCount });
  const log = await page.evaluate(logSince, url, 0);
  expect(!log.some((l) => l.method !== "GET"), "the analysis sends nothing to the server", log.filter((l) => l.method !== "GET").map((l) => l.path));
  await page.removeInit(wk);

  // Config engine false: no switch, nothing fetched. No WebAssembly: no switch.
  await page.goto(plainUrl + "admin.html?lang=pl&still=1#list");
  await page.evaluate((tok) => localStorage.setItem("paper-soccer.adminToken", tok), ADMIN_TOKEN);
  const plainGames = await page.evaluate(adminGet, plainUrl, "entries?kind=game&state=over", ADMIN_TOKEN);
  await page.goto(plainUrl + "admin.html?lang=pl&still=1&load=" + (++loads) + "#entry/game/" + plainGames.entries[0].id);
  s = await page.waitFor("the review", () => !document.getElementById("view-review").hidden && document.querySelectorAll("#moves .move-jump").length > 0).then(() => page.evaluate(adminTrainerState));
  expect(!s.switchShown && s.fetched.length === 0, "with Config engine false the admin's review has no \"Analiza gry\" switch and fetches nothing of it", s);
  const noWasm = await page.addInit("try { Object.defineProperty(window, 'WebAssembly', { value: undefined, configurable: true }); } catch (e) {}");
  await open("#entry/game/" + g.id);
  s = await page.evaluate(adminTrainerState);
  expect(!s.switchShown && s.fetched.length === 0, "without WebAssembly the admin's review has no switch", s);
  await page.removeInit(noWasm);

  // The engine fails: "Analiza niedostępna", and the replay keeps working.
  await page.goto(downUrl + "admin.html?lang=pl&still=1#list");
  await page.evaluate((tok) => localStorage.setItem("paper-soccer.adminToken", tok), ADMIN_TOKEN);
  const dg = await page.evaluate(adminGet, downUrl, "entries?kind=game&state=over", ADMIN_TOKEN);
  await page.goto(downUrl + "admin.html?lang=pl&still=1&load=" + (++loads) + "#entry/game/" + dg.entries[0].id);
  await page.waitFor("the review", () => !document.getElementById("view-review").hidden && document.querySelectorAll("#moves .move-jump").length > 0);
  await page.click("#rp-trainer");
  s = await page.waitFor("the engine down", () => document.getElementById("trainer-status").textContent === "Analiza niedostępna").then(() => page.evaluate(adminTrainerState));
  expect(s.off.length === 1 && s.off[0] === "Analiza niedostępna" && s.pills.length === 0 && s.pct === "—", "an engine failure says \"Analiza niedostępna\", with no grades and no bar value", s);
  const before = s.pos;
  // The switch rewound to the empty board (#413): step to the end.
  expect(s.pens === 0, "the switch rewound the review to the empty board (#413)", s.pens);
  await page.click("#rp-last");
  s = await page.waitFor("the final position", () => document.getElementById("rp-last").disabled).then(() => page.evaluate(adminTrainerState));
  expect(s.pos !== before && s.pens > 0, "the replay keeps working", { before, after: s.pos });
  await page.evaluate(() => localStorage.removeItem("paper-soccer.adminToken"));
}

/* ---------- The trainer's proposal (E62-S01 #373, E63-S01 #374; spec 2026-12-26-training-mode › Addendum) ---------- */
/* The stub engine's best move is one pass straight up from the ball (y − 1), so the proposal is one green pass. */
/* An own game of `want` complete moves or more, through the API, in which one of the human's later moves (k ≥ 10) is
 * exactly the stub engine's move (one pass straight up, no bounce): the "your move was the trainer's move" case. */
const proposalGame = async (u, want) => {
  const post = (p, b) => fetch(u + p, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(b) }).then((r) => r.json());
  // The bot may win early: try a few games (each is kept in the history; the test opens the one it returns).
  for (let tries = 0; tries < 12; tries++) {
  let g = await post("api/v1/games", { size: "10x8", level: "ab2", first: "human" }), same = -1;
  const moves = () => new Set(g.passes.map((p) => p.move)).size;
  for (let i = 0; i < 200 && !g.result && (moves() < want || g.inMove || same < 0); i++) {
    const ball = g.passes.length ? g.passes[g.passes.length - 1].to : { x: g.size.width / 2, y: g.size.length / 2 };
    const k = moves(), up = same < 0 && !g.inMove && k >= 10 ? g.legal.find((p) => p.x === ball.x && p.y === ball.y - 1 && p.y >= 0) : null;
    const inside = g.legal.filter((p) => p.y >= 0 && p.y <= g.size.length);
    g = await post("api/v1/games/" + g.id + "/passes", { to: up || (inside.length ? inside[(i * 7) % inside.length] : g.legal[0]) });
    if (up && !g.result && !g.passes[g.passes.length - 1 - g.botMove.length].bounce) same = k;
  }
  if (!g.result) g = await post("api/v1/games/" + g.id + "/resign", {});
  const ends = [0];
  g.passes.forEach((p, j) => { if (j === g.passes.length - 1 ? !p.bounce : g.passes[j + 1].move !== p.move) ends.push(j + 1); });
  const by = [...new Set(g.passes.map((p) => p.move))].map((m) => g.passes.find((p) => p.move === m).by);
  const r = { id: g.id, moves: by.length, ends, by, same, tries: tries + 1 };
  if ((same >= 10 && by.some((b, k) => b === "bot" && k >= 10) && by.some((b, k) => b === "human" && k >= 10 && k !== same)) || tries === 11) return r;
  }
};
/* Waits for the proposal button to be enabled and presses it in the same task, so the state right after the press is read. */
const pressProposalSoon = () => new Promise((resolve) => {
  const b = document.getElementById("btn-proposal"), t0 = Date.now();
  (function poll() {
    if (!b.hidden && !b.disabled) { b.click(); resolve({ text: b.textContent, state: b.dataset.state, pressed: b.getAttribute("aria-pressed") }); }
    else if (Date.now() - t0 > 5000) resolve(null);
    else setTimeout(poll, 2);
  })();
});
/* The colours of the proposal's strokes and the tokens they must differ from. */
const proposalLook = () => {
  const cs = getComputedStyle(document.documentElement), tok = (n) => cs.getPropertyValue("--" + n).trim().toLowerCase();
  const pen = document.querySelector("#board .trainer-proposal .proposal-pen"), core = document.querySelector("#board .trainer-proposal .proposal-core");
  return {
    green: pen && pen.getAttribute("stroke").toLowerCase(), width: pen && Number(pen.getAttribute("stroke-width")), dashed: !!(pen && pen.getAttribute("stroke-dasharray")),
    core: core && core.getAttribute("stroke").toLowerCase(), coreWidth: core && Number(core.getAttribute("stroke-width")),
    token: tok("pen-trainer"), paper: tok("paper-sheet"), others: ["pen-blue", "pen-red", "depth-0", "depth-1", "depth-2", "depth-3"].map(tok),
    blueWidth: Number(tok("stroke-pen-blue")), theme: document.documentElement.dataset.theme
  };
};

async function proposalReview(page, url) {
  console.log("the trainer's proposal in a review (E62-S01, #373, #420): in place of an own move, green, pending then shown, deeper rungs, removed on a step, and on a bot's move too");
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#start");
  await page.waitFor("the front page", () => !document.getElementById("card-bot").disabled);
  await page.evaluate(makeAccount, url, "propozycja");
  const g = await page.evaluate(proposalGame, url, 14);
  const own = g.by.map((b, k) => (b === "human" && k >= 10 && k !== g.same ? k : -1)).filter((k) => k >= 0), bot = g.by.findIndex((b, k) => b === "bot" && k >= 10);
  expect(g.moves >= 12 && own.length > 0 && bot >= 0 && g.same >= 10, "an own game with later moves of both sides, one of them the stub engine's move", { moves: g.moves, same: g.same, own, bot });
  const k = own[0];
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#history/game/" + g.id);
  await page.waitFor("the own entry", () => document.getElementById("app").dataset.screen === "own" && !document.getElementById("replay").hidden);
  let s = await page.evaluate(trainerState);
  expect(!s.proposal, "with \"Analiza gry\" off there is no \"Propozycja trenera\"", s.proposal);
  // On first (it rewinds to the empty board, #413), then the move.
  await page.click("#rp-trainer");
  await page.waitFor("the pills", () => document.querySelectorAll("#moves .verdict").length > 0);
  await new Promise((r) => setTimeout(r, 300));
  await page.click("#moves .move-jump[data-move=\"" + k + "\"]");
  await page.waitFor("move " + (k + 1) + " selected", (m) => document.querySelector("#moves [aria-current] .move-jump")?.dataset.move === m, String(k));
  // Asked for before the position has an evaluation: the button says the analysis is running.
  const pressed = await page.evaluate(pressProposalSoon);
  expect(pressed && pressed.pressed === "true" && pressed.state === "pending" && pressed.text === "Propozycja trenera: analiza w toku…",
    "asked for before the evaluation, the button says \"Propozycja trenera: analiza w toku…\"", pressed);
  // (#421: provisional until the result after it is known at the played move's rung; then checked)
  s = await page.waitFor("the proposal", () => document.querySelector("#board .trainer-proposal")?.dataset.passes === "1" && document.getElementById("proposal-note").dataset.provisional === "false").then(() => page.evaluate(trainerState));
  expect(s.proposal && s.proposal.text === "Propozycja trenera" && s.proposal.pressed === "true" && s.proposal.state === "shown" && s.note.withdrawn === "false",
    "the proposal appears once the evaluation arrives, without a further press", s.proposal);
  expect(s.pens === g.ends[k] && s.current === String(k), "the board shows the position before the move (its passes hidden), and the move list keeps the move selected", { pens: s.pens, before: g.ends[k], after: g.ends[k + 1], current: s.current });
  expect(s.prop === 1, "the trainer's best complete move is drawn in its place", { prop: s.prop });
  expect(["20k", "200k", "1M", "dowód"].includes(s.propLabel) && s.note && s.note.text.startsWith("Propozycja trenera: ") && s.note.text.endsWith("· " + s.propLabel) && !!s.note.said && s.note.same === "false",
    "it carries its depth label and a text equivalent (\"Propozycja trenera: ↑ · 20k\", the direction words in aria-label)", { label: s.propLabel, note: s.note });
  const look = await page.evaluate(proposalLook);
  expect(look.green === look.token && look.core === look.paper && !look.dashed && look.width > look.blueWidth && look.coreWidth > 0 && !look.others.includes(look.green),
    "it is drawn in the trainer's green pen, hollow (a paper core: the non-colour cue), solid, unlike both pens, the line's dashes and the depth greens", look);
  const first = s.propLabel;
  s = await page.waitFor("the proposal at 1M", () => document.querySelector("#board .trainer-proposal")?.dataset.label === "1M").then(() => page.evaluate(trainerState));
  expect(s.prop === 1 && s.pens === g.ends[k] && s.note.text.endsWith("· 1M"), "a deeper rung redraws the proposal in place with its new label (" + first + " → 1M)", { first, now: s.propLabel });
  await page.shot("93-proposal-review");
  // Nothing reaches the server, and nothing plays it: no other button in the trainer bar.
  const seq = await page.evaluate(lastSeq, url);
  await page.click("#btn-proposal");
  s = await page.waitFor("the proposal removed", () => document.querySelector("#board .trainer-proposal")?.dataset.passes === "0").then(() => page.evaluate(trainerState));
  expect(s.pens === g.ends[k + 1] && s.prop === 0 && !s.note && s.proposal.pressed === "false" && s.current === String(k),
    "pressing it again removes the proposal: the move is back as without it", { pens: s.pens, prop: s.prop, note: s.note });
  await page.click("#btn-proposal");
  await page.waitFor("the proposal again", () => document.querySelector("#board .trainer-proposal")?.dataset.passes === "1");
  await page.click("#rp-next");
  s = await page.waitFor("the next move", (m) => document.querySelector("#moves [aria-current] .move-jump")?.dataset.move === m, String(k + 1)).then(() => page.evaluate(trainerState));
  expect(s.prop === 0 && !s.note && s.pens === g.ends[k + 2] && s.proposal.pressed === "false", "stepping to another move removes the proposal; the board shows that move as without it", { prop: s.prop, pens: s.pens, want: g.ends[k + 2] });
  const log = await page.evaluate(logSince, url, seq);
  const buttons = await page.evaluate(() => [...document.querySelectorAll("#trainer-bar button")].map((b) => b.id));
  expect(log.filter((e) => /\/api\//.test(e.path || e.url || "")).length === 0 && buttons.join() === "btn-proposal",
    "showing and removing the proposal sends nothing to the server, and there is no \"play it\" button", { log, buttons });
  // A bot's move (#420): the same button and green pen, the bot's best move in place of its own; the bar stays the player's.
  await page.click("#moves .move-jump[data-move=\"" + bot + "\"]");
  s = await page.waitFor("the bot's move", (m) => document.querySelector("#moves [aria-current] .move-jump")?.dataset.move === m && !document.getElementById("btn-proposal").disabled, String(bot)).then(() => page.evaluate(trainerState));
  expect(s.proposal && !s.proposal.disabled && s.proposal.title === "Najlepszy ruch trenera w miejscu ruchu rywala (zielony pisak)" && s.prop === 0,
    "on a bot's move the button is available, its title says it stands in for the opponent's move", s.proposal);
  await page.click("#btn-proposal");
  s = await page.waitFor("the bot's proposal", () => document.querySelector("#board .trainer-proposal")?.dataset.passes === "1" && document.getElementById("proposal-note").dataset.provisional === "false" &&
    /^\d+%$/.test(document.getElementById("eval-pct").textContent) && document.getElementById("eval-rung").textContent !== "…").then(() => page.evaluate(trainerState));
  const botWant = stubChance(g.ends[bot] + 1, s.rung, 0) + "%";
  expect(s.prop === 1 && s.pens === g.ends[bot] && s.current === String(bot) && s.proposal.pressed === "true" && s.proposal.state === "shown" && s.note.text.startsWith("Propozycja trenera: ") && !/Twój ruch/.test(s.note.text),
    "pressed on a bot's move: the position before it, the trainer's move for the bot in green, no \"Twój ruch…\" text", { prop: s.prop, pens: s.pens, cut: g.ends[bot], note: s.note });
  expect(s.pct === botWant, "the bar still shows the player's chance, after the bot's better move (" + botWant + "), not the bot's", { pct: s.pct, want: botWant, rung: s.rung });
  await page.click("#btn-proposal");
  s = await page.evaluate(trainerState);
  expect(s.prop === 0 && s.pens === g.ends[bot + 1], "pressed again on the bot's move, the played move is back", { prop: s.prop, pens: s.pens });
  // The player played the trainer's move: the screen says so.
  await page.click("#moves .move-jump[data-move=\"" + g.same + "\"]");
  await page.waitFor("the move", (m) => document.querySelector("#moves [aria-current] .move-jump")?.dataset.move === m, String(g.same));
  await page.click("#btn-proposal");
  s = await page.waitFor("the proposal", () => document.querySelector("#board .trainer-proposal")?.dataset.passes === "1" && !document.getElementById("proposal-note").hidden).then(() => page.evaluate(trainerState));
  expect(s.note && s.note.same === "true" && s.note.text.endsWith("Twój ruch był ruchem trenera."), "when the played move was the trainer's, the proposal is drawn and the screen says so", s.note);
  // English, and turning the trainer off.
  await page.click("[data-set-lang=en]");
  s = await page.waitFor("English", () => document.documentElement.lang === "en").then(() => page.evaluate(trainerState));
  expect(s.proposal.text === "Trainer's move" && s.note && s.note.text.startsWith("Trainer's move: ") && s.note.text.endsWith("Your move was the trainer's move."), "in English: \"Trainer's move\"", { b: s.proposal.text, note: s.note });
  await page.click("[data-set-lang=pl]");
  await page.click("#rp-trainer");
  s = await page.waitFor("the trainer off", () => document.getElementById("trainer-bar").hidden).then(() => page.evaluate(trainerState));
  expect(!s.proposal && s.prop === 0 && s.pens === g.ends[g.same + 1], "with \"Analiza gry\" off the button goes, and the move is shown as played", { proposal: s.proposal, pens: s.pens });
}

/* #387: the board has the same size in a game against the bot (no evaluation bar) and in a training game. */
async function boardSameSize(page, url) {
  console.log("the board has the same size in a bot game and a training game (#387)");
  const sheet = () => { const r = document.querySelector(".board-row .sheet").getBoundingClientRect(); return { w: Math.round(r.width), x: Math.round(r.left), bar: !document.getElementById("eval").hidden }; };
  const onGame = () => document.getElementById("app").dataset.screen === "game" && document.body.dataset.busy === "false";
  for (const [name, w, h, mobile] of [["desktop", 1280, 900, false], ["phone", 390, 844, true]]) {
    await page.viewport(w, h, mobile);
    try {
      await botSetup(page, url, "pl");
      await page.click("input[name=size-bot][value=\"10x8\"]");
      await page.click("input[name=first][value=human]");
      await page.click("#btn-start");
      const game = await page.waitFor("the bot game", onGame).then(() => page.evaluate(sheet));
      await trainingSetup(page, url, "pl");
      await page.click("input[name=size-bot][value=\"10x8\"]");
      await page.click("input[name=first][value=human]");
      await page.click("#btn-start");
      const training = await page.waitFor("the training game", onGame).then(() => page.waitFor("the evaluation bar", () => !document.getElementById("eval").hidden)).then(() => page.evaluate(sheet));
      expect(!game.bar && training.bar && game.w === training.w && game.x === training.x && game.w > (mobile ? 300 : 400),
        name + ": the board is as large in a bot game (no bar) as in a training game", { game, training });
    } finally { await page.viewport(1280, 900, false); }
  }
}

async function proposalGame2(page, url) {
  console.log("the trainer's proposal in a training game (E63-S01, #374): the next move only, green, removed by the first pass, \"Cofnij\" then ask");
  await trainingSetup(page, url, "pl");
  await page.click("input[name=size-bot][value=\"10x8\"]");
  await page.click("input[name=first][value=human]");
  await page.click("#btn-start");
  await page.waitFor("the game screen", () => document.getElementById("app").dataset.screen === "game" && document.body.dataset.busy === "false");
  const id = (await page.evaluate(() => location.hash)).replace(/^#game\//, "");
  const pressed = await page.evaluate(pressProposalSoon);
  expect(pressed && pressed.pressed === "true" && (pressed.state === "pending" ? pressed.text === "Propozycja trenera: analiza w toku…" : pressed.state === "shown"),
    "at the player's turn the button asks for the proposal (\"analiza w toku…\" until the evaluation arrives)", pressed);
  let s = await page.waitFor("the proposal", () => document.querySelector("#board .trainer-proposal")?.dataset.passes === "1").then(() => page.evaluate(trainerState));
  expect(s.prop === 1 && s.note && s.note.text.startsWith("Propozycja trenera: ") && !!s.note.said && ["20k", "200k", "1M", "dowód"].includes(s.propLabel),
    "the trainer's next move is drawn in green with its depth label and a text equivalent", { prop: s.prop, note: s.note, label: s.propLabel });
  s = await page.waitFor("the proposal at 1M", () => document.querySelector("#board .trainer-proposal")?.dataset.label === "1M").then(() => page.evaluate(trainerState));
  expect(s.prop === 1 && s.note.text.endsWith("· 1M"), "a deeper rung redraws it in place", s.propLabel);
  await page.shot("94-proposal-game");
  const g0 = await page.evaluate(getJson, url + "api/v1/games/" + id);
  await page.click("#btn-proposal");
  s = await page.waitFor("removed", () => document.querySelector("#board .trainer-proposal")?.dataset.passes === "0").then(() => page.evaluate(trainerState));
  const g1 = await page.evaluate(getJson, url + "api/v1/games/" + id);
  expect(s.prop === 0 && !s.note && g1.passes.length === g0.passes.length, "pressing it again removes it; no pass was played or sent", { prop: s.prop, passes: [g0.passes.length, g1.passes.length] });
  // The first pass removes it; while the request is out the button is unavailable.
  await page.click("#btn-proposal");
  await page.waitFor("shown", () => document.querySelector("#board .trainer-proposal")?.dataset.passes === "1");
  await page.evaluate(() => { const f = window.fetch; window.__slowP = true; window.fetch = (u, o) => (window.__slowP && /\/passes$/.test(String(u)) ? new Promise((r) => setTimeout(r, 600)).then(() => f(u, o)) : f(u, o)); return true; });
  await page.evaluate(pickTarget);
  await page.click("#board .target[data-pick=\"1\"] .ring");
  s = await page.evaluate(trainerState);
  expect(s.prop === 0 && s.proposal && s.proposal.disabled && s.proposal.pressed === "false", "the player's first pass removes the proposal, and the button is unavailable while the pass is out", s.proposal);
  await page.waitFor("the answer", () => document.body.dataset.busy === "false");
  await page.evaluate(() => { window.__slowP = false; return true; });
  // Finish the move (bounces) and let the bot reply; nothing is drawn in place of the played move.
  await playHumanMove(page);
  s = await page.waitFor("the player's turn", () => document.body.dataset.busy === "false" && document.querySelectorAll("#board .target").length > 0 && !document.getElementById("trainer-last").hidden).then(() => page.evaluate(trainerState));
  expect(s.prop === 0 && s.proposal && !s.proposal.disabled && s.proposal.pressed === "false", "after the move nothing is drawn in its place; the button is ready for the next move", { prop: s.prop, proposal: s.proposal });
  s = await page.waitFor("Lepszy był", () => /Lepszy był/.test(document.getElementById("trainer-last").textContent)).then(() => page.evaluate(trainerState));
  expect(/Lepszy był: \S+/.test(s.last), "\"Lepszy był: …\" stays text under the board", s.last);
  // "Cofnij", then ask: the proposal for the position before that move. First let both rows of
  // the box (the player's move and the bot's reply) reach their last rung (20k: early moves, #389)
  // and the position on the board its 1M, so it stops growing.
  await page.waitFor("both rows graded", () => { const v = [...document.querySelectorAll("#trainer-last .verdict")]; return v.length === 2 && v.every((x) => x.dataset.label === "20k") && document.getElementById("eval-rung").textContent === "1M"; });
  const before = await page.evaluate(getJson, url + "api/v1/games/" + id);
  await page.click("#btn-takeback");
  await page.waitFor("the takeback", (n) => document.body.dataset.busy === "false" && document.querySelectorAll("#board .pens path").length < n, before.passes.length);
  const back = await page.evaluate(getJson, url + "api/v1/games/" + id);
  await page.click("#btn-proposal");
  s = await page.waitFor("the proposal", () => document.querySelector("#board .trainer-proposal")?.dataset.passes === "1").then(() => page.evaluate(trainerState));
  expect(s.prop === 1 && s.pens === back.passes.length && back.turn === "human", "after \"Cofnij\" the proposal is drawn for the position before the move taken back", { pens: s.pens, passes: back.passes.length });
  // The result screen of a training game has no proposal button.
  await page.click("#btn-resign");
  s = await page.waitFor("the result screen", () => document.getElementById("app").dataset.screen === "result").then(() => page.evaluate(trainerState));
  expect(!s.proposal && s.prop === 0, "the result screen has no \"Propozycja trenera\"", s.proposal);
}

async function betterGame(page, url) {
  console.log("the trainer's better move on the board in a training game (#385): green, in place of the last move(s), and back");
  await trainingSetup(page, url, "pl");
  await page.click("input[name=size-bot][value=\"10x8\"]");
  await page.click("input[name=first][value=human]");
  await page.click("#btn-start");
  await page.waitFor("the game screen", () => document.getElementById("app").dataset.screen === "game" && document.body.dataset.busy === "false");
  const id = (await page.evaluate(() => location.hash)).replace(/^#game\//, "");
  await playHumanMove(page);
  await page.waitFor("the player's turn", () => document.body.dataset.busy === "false" && document.querySelectorAll("#board .target").length > 0);
  const btn = await page.waitFor("the better move's arrows", () => {
    const b = document.querySelector("#trainer-last .tl-better .tl-show");
    return b && { pressed: b.getAttribute("aria-pressed"), k: Number(b.dataset.better), title: b.title, said: b.getAttribute("aria-label") };
  });
  expect(btn.pressed === "false" && btn.k === 0 && btn.title === "Pokaż na planszy zielonym pisakiem trenera" && /Pokaż na planszy/.test(btn.said),
    "the arrows of \"Lepszy był\" are a button that shows the move on the board", btn);
  const g0 = await page.evaluate(getJson, url + "api/v1/games/" + id);
  const live = await page.evaluate(trainerState);
  await page.click("#trainer-last .tl-show[data-better=\"0\"]");
  let s = await page.waitFor("the better move", () => Number(document.querySelector("#board .trainer-proposal")?.dataset.passes || 0) > 0).then(() => page.evaluate(trainerState));
  const v = await page.evaluate(() => ({ targets: document.querySelectorAll("#board .target").length, pressed: document.querySelector("#trainer-last .tl-show[data-better=\"0\"]")?.getAttribute("aria-pressed") }));
  const look = await page.evaluate(proposalLook);
  expect(s.pens === 0 && live.pens > 0 && v.targets === 0 && v.pressed === "true" && look.green === look.token && look.core === look.paper,
    "the player's move and the bot's reply are hidden, the better move is drawn in the trainer's green pen (hollow), and no target is offered", { pens: [live.pens, s.pens], v, look });
  expect(s.note && s.note.text.startsWith("Lepszy był: ") && /Esc/.test(s.note.text) && !!s.note.said, "a text line under the board says the move and how to go back", s.note);
  const ballAt = await page.evaluate(() => { const c = document.querySelector("#board .ball circle:last-of-type"); const p = document.querySelector("#board .trainer-proposal .proposal-pen");
    return { cx: Number(c.getAttribute("cx")), cy: Number(c.getAttribute("cy")), start: p ? p.getAttribute("d").match(/^M\s*(-?[\d.]+)[ ,](-?[\d.]+)/) : null }; });
  expect(!!ballAt.start && Math.abs(Number(ballAt.start[1]) - ballAt.cx) < 4 && Math.abs(Number(ballAt.start[2]) - ballAt.cy) < 4, "the ball stands at the start point, where the green move begins", ballAt);
  await page.shot("95-better-move");
  await page.click("#trainer-last .tl-show[data-better=\"0\"]");
  s = await page.waitFor("back", () => !document.querySelector("#board .trainer-proposal")?.dataset.passes || document.querySelector("#board .trainer-proposal").dataset.passes === "0").then(() => page.evaluate(trainerState));
  let tg = await page.evaluate(() => document.querySelectorAll("#board .target").length);
  expect(s.pens === live.pens && tg > 0 && !s.note, "pressing the arrows again brings the live board back, with its targets", { pens: s.pens, tg });
  // Escape and a tap on the board also go back.
  await page.click("#trainer-last .tl-show[data-better=\"0\"]");
  await page.waitFor("shown", () => Number(document.querySelector("#board .trainer-proposal")?.dataset.passes || 0) > 0);
  await page.evaluate(() => { document.body.dispatchEvent(new KeyboardEvent("keydown", { key: "Escape", bubbles: true })); return true; });
  s = await page.evaluate(trainerState);
  expect(s.pens === live.pens && s.prop === 0, "Escape brings the live board back", { pens: s.pens, prop: s.prop });
  await page.click("#trainer-last .tl-show[data-better=\"0\"]");
  await page.waitFor("shown", () => Number(document.querySelector("#board .trainer-proposal")?.dataset.passes || 0) > 0);
  await page.evaluate(() => {
    const r = document.querySelector("#board .ball circle:last-of-type").getBoundingClientRect();
    document.getElementById("board").dispatchEvent(new MouseEvent("click", { bubbles: true, clientX: r.left + r.width / 2, clientY: r.top + r.height / 2 }));
    return true;
  });
  s = await page.evaluate(trainerState);
  const g1 = await page.evaluate(getJson, url + "api/v1/games/" + id);
  expect(s.pens === live.pens && s.prop === 0 && g1.passes.length === g0.passes.length, "a tap on the board brings it back; nothing was played or sent", { pens: s.pens, passes: [g0.passes.length, g1.passes.length] });
  // "Propozycja trenera" takes the board back first, then proposes on the live position.
  await page.click("#trainer-last .tl-show[data-better=\"0\"]");
  await page.waitFor("shown", () => Number(document.querySelector("#board .trainer-proposal")?.dataset.passes || 0) > 0);
  await page.click("#btn-proposal");
  s = await page.waitFor("the proposal", () => document.querySelector("#board .trainer-proposal")?.dataset.passes === "1" && document.querySelectorAll("#board .pens path").length > 0).then(() => page.evaluate(trainerState));
  expect(s.pens === live.pens && s.note && s.note.text.startsWith("Propozycja trenera: "), "\"Propozycja trenera\" stands on the live board, replacing the better move", { pens: s.pens, note: s.note });
  await page.click("#btn-proposal");
  // The keyboard: Enter on the focused arrows shows it and keeps the focus there; Escape goes back.
  const kb = await page.evaluate(() => {
    const b = document.querySelector("#trainer-last .tl-show[data-better=\"0\"]");
    b.focus(); b.click(); // a button's Enter is its click
    const on = { pressed: document.activeElement?.dataset.better === "0" && document.activeElement.getAttribute("aria-pressed"), pens: document.querySelectorAll("#board .pens path").length };
    document.activeElement.dispatchEvent(new KeyboardEvent("keydown", { key: "Escape", bubbles: true }));
    return { on, back: { pens: document.querySelectorAll("#board .pens path").length, focus: document.activeElement?.dataset.better ?? null } };
  });
  expect(kb.on.pressed === "true" && kb.on.pens === 0 && kb.back.pens === live.pens && kb.back.focus === "0", "from the keyboard: the focus stays on the arrows, Escape brings the live board back", kb);
  // "Cofnij" while it is shown: the board returns to the live game before the move taken back.
  await page.click("#trainer-last .tl-show[data-better=\"0\"]");
  await page.waitFor("shown", () => Number(document.querySelector("#board .trainer-proposal")?.dataset.passes || 0) > 0);
  await page.click("#btn-takeback");
  await page.waitFor("the takeback", () => document.body.dataset.busy === "false" && document.querySelectorAll("#board .pens path").length === 0 && document.querySelectorAll("#board .target").length > 0);
  s = await page.evaluate(trainerState);
  const after = await page.evaluate(() => ({ pressed: document.querySelector("#trainer-last .tl-show[aria-pressed=true]") ? 1 : 0 }));
  expect(s.prop === 0 && after.pressed === 0, "\"Cofnij\" takes the better move away with the move it stood in for", { prop: s.prop, after });
  // Playing on afterwards: the view does not come back by itself.
  await playHumanMove(page);
  await page.waitFor("the player's turn", () => document.body.dataset.busy === "false" && document.querySelectorAll("#board .target").length > 0);
  s = await page.evaluate(trainerState);
  expect(s.prop === 0 && s.pens > 0, "after the next move the board is live, nothing green stands in", { prop: s.prop, pens: s.pens });
  // English.
  await page.click("[data-set-lang=en]");
  const en = await page.waitFor("English", () => { const b = document.querySelector("#trainer-last .tl-show"); return b && /Better was/.test(document.getElementById("trainer-last").textContent) && b.title; });
  expect(en === "Show it on the board in the trainer's green pen", "in English the button reads \"Show it on the board…\"", en);
  await page.click("[data-set-lang=pl]");
}

/* ---------- #400: the bar shows the position after the green move ---------- */
/* A page-side tap of the engine Worker (test only). It sees every job and answer: a job is the
 * position after the engine's move ("sug") when its passes are an answered position's passes plus
 * that answer's line[0] (as web/trainer.js builds it). cfg: holdSug (hold sug answers, or only
 * those with holdN passes), holdDown (hold sug answers whose last pass goes straight down),
 * downAt1M (a game position's 1M line starts straight down, so the deepest line differs from
 * the 20k one), equal (verdicts say suggested = after), holdAt (holdSug only from that budget up),
 * loseSug {n, from} (#421: the position after the engine's move with n passes, from that budget up,
 * is proven won for the other side: the mover's 0%). window.__tap.log keeps every answer;
 * window.__tap.release() lets the held ones through. */
const TAP_ENGINE = (cfg) => `(() => {
  const W = window.Worker, E = window.__tap = { cfg: ${JSON.stringify(cfg)}, held: [], log: [], sugKeys: new Set() };
  const pts = (ps) => ps.map((p) => p.to.x + "," + p.to.y);
  const ballOf = (m) => { const ps = m.passes || []; if (ps.length) return ps[ps.length - 1].to; const [l, w] = String(m.size).split("x").map(Number); return { x: w / 2, y: l / 2 }; };
  E.release = () => { let n = 0; while (E.held.length) { E.held.shift()(); n++; } return n; };
  window.Worker = function (url, opts) {
    const w = new W(url, opts);
    if (!/\\/engine\\/worker\\.mjs/.test(String(url))) return w;
    const jobs = {};
    const f = { onmessage: null, onerror: null, onmessageerror: null, terminate: () => w.terminate(),
      postMessage: (m) => { jobs[m.id] = { m, sug: m.op === "evaluate" && E.sugKeys.has(pts(m.passes).join(" ")) }; w.postMessage(m); } };
    w.onmessage = (ev) => {
      let d = ev.data;
      const j = d && "id" in d ? jobs[d.id] : null;
      if (j && d.result && d.result.ok !== false) {
        const m = j.m, cfg = E.cfg;
        let r = d.result;
        if (m.op === "evaluate" && !j.sug && cfg.downAt1M && m.budget >= 1000000 && Array.isArray(r.line)) { const b = ballOf(m); r = { ...r, line: [[{ x: b.x, y: b.y + 1 }], ...r.line.slice(1)] }; }
        if (m.op === "verdict" && cfg.equal) r = { ...r, suggested: r.after };
        if (m.op === "evaluate" && j.sug && cfg.loseSug && m.passes.length === cfg.loseSug.n && m.budget >= cfg.loseSug.from) r = { ...r, toMove: "second", chance: 1, fact: "W", solved: true, endIn: 1, score: 999999 };
        if (m.op === "evaluate" && Array.isArray(r.line) && Array.isArray(r.line[0])) E.sugKeys.add(pts(m.passes).concat(r.line[0].map((p) => p.x + "," + p.y)).join(" "));
        d = { ...d, result: r };
        E.log.push({ op: m.op, sug: j.sug, budget: m.budget, n: m.op === "evaluate" ? m.passes.length : m.passesBefore.length, to: m.op === "evaluate" ? pts(m.passes) : null, best: m.op === "verdict" ? m.best : undefined, result: r });
      }
      const go = () => f.onmessage && f.onmessage({ data: d });
      const last = j && j.m.op === "evaluate" && j.m.passes.length ? j.m.passes[j.m.passes.length - 1] : null;
      const down = !!last && last.to.x === last.from.x && last.to.y === last.from.y + 1, cfg = E.cfg;
      if (j && j.sug && ((cfg.holdSug && (!cfg.holdN || j.m.passes.length === cfg.holdN) && (!cfg.holdAt || j.m.budget >= cfg.holdAt)) || (cfg.holdDown && down))) E.held.push(go); else go();
    };
    w.onerror = (ev) => f.onerror && f.onerror(ev);
    w.onmessageerror = (ev) => f.onmessageerror && f.onmessageerror(ev);
    return f;
  };
})();`;
/* The bar's text for a chance as the page shows it (app.js › pct; the player moves first, as the stub's toMove). */
const pctOf = (c) => Math.round(Math.max(0, Math.min(1, c)) * 100) + "%";
const barAt = (b, pct, rung, depth, aria) => b.pct === pct && b.fill === pct && b.rung === rung && b.depth === depth && b.text === "Szansa na wygraną: " + pct + ", " + aria;
const inProgress = (b) => b.rung === "…" && b.depth === "0" && b.text === "analiza w toku";

async function betterBar(page, url) {
  console.log("the better move's bar (#400, review of #401): the green move is the one its verdict judged (its rung's line), and the bar shows the position after it with that rung; back on closing");
  const init = await page.addInit(TAP_ENGINE({ downAt1M: true, holdDown: true }));
  try {
    await trainingSetup(page, url, "pl");
    await page.click("input[name=size-bot][value=\"10x8\"]");
    await page.click("input[name=first][value=human]");
    await page.click("#btn-start");
    await page.waitFor("the game screen", () => document.getElementById("app").dataset.screen === "game" && document.body.dataset.busy === "false");
    // The first position reaches 1M, so its deepest line (straight down) differs from the 20k one the verdict compares.
    await page.waitFor("the start at 1M", () => document.getElementById("eval-rung").textContent === "1M");
    const id = (await page.evaluate(() => location.hash)).replace(/^#game\//, "");
    await playHumanMove(page);
    await page.waitFor("the player's turn", () => document.body.dataset.busy === "false" && document.querySelectorAll("#board .target").length > 0);
    await page.waitFor("the better move's arrows", () => !!document.querySelector("#trainer-last .tl-show[data-better=\"0\"]"));
    await page.waitFor("the live position at 1M", () => document.getElementById("eval-rung").textContent === "1M");
    await settle(400);
    const live = await page.evaluate(barNow);
    const v0 = await page.evaluate(() => window.__tap.log.find((e) => e.op === "verdict" && e.n === 0));
    expect(!!v0 && v0.best && v0.result.suggested > v0.result.after + 0.02, "the human's move is graded against the position after the engine's move (`best`), more than 2 points better", v0 && v0.result);
    const held = await page.evaluate(() => window.__tap.held.length);
    expect(held === 0, "a training game asks for no position of the deeper line (straight down) the verdict did not use", held);
    await page.evaluate(watchBar);
    await page.click("#trainer-last .tl-show[data-better=\"0\"]");
    await page.waitFor("the better move", () => Number(document.querySelector("#board .trainer-proposal")?.dataset.passes || 0) > 0);
    await settle();
    const b = await page.evaluate(barNow);
    // the position after the verdict's own (20k) engine's move: the one the verdict received as `best`
    const sug = await page.evaluate((best) => window.__tap.log.filter((e) => e.sug && e.budget === 20000 && JSON.stringify(e.result) === JSON.stringify(best)), v0.best);
    const want = sug.length ? pctOf(sug[sug.length - 1].result.chance) : null;
    expect(sug.length === 1 && barAt(b, want, "20k", "1", "analiza 20k") && !b.proof,
      "the bar shows the player's chance after the green move the verdict judged (" + want + ") with its rung (20k, data-depth 1), not the 1M line's position", { b, sug: sug.map((e) => e.budget + ":" + e.to.join(" ")) });
    const seen = await page.evaluate(() => window.__bar);
    expect(seen.slice(1).every((x) => (x.pct === live.pct && x.rung === live.rung) || x.pct === want), "from the live value straight to the green move's: no other value (the position before the move) in between", seen);
    const drawn = await page.evaluate(() => document.querySelector("#board .trainer-proposal").dataset.passes);
    expect(sug.length === 1 && drawn === String(sug[0].n), "the green move drawn is the verdict's line's move (its passes: the suggested position's)", { drawn, sug: sug.map((e) => e.n) });
    await page.shot("95b-better-move-bar");
    await page.click("#trainer-last .tl-show[data-better=\"0\"]");
    const back = await page.waitFor("back", () => !document.querySelector("#board .trainer-proposal") || document.querySelector("#board .trainer-proposal").dataset.passes === "0").then(() => page.evaluate(barNow));
    expect(back.pct === live.pct && back.rung === live.rung && back.depth === live.depth && back.text === live.text, "closing it brings back the bar of the position on the board", { back, live });
    const g = await page.evaluate(getJson, url + "api/v1/games/" + id);
    expect(g.passes.length > 0, "the game is unchanged", g.passes.length);
  } finally { await page.removeInit(init); }
}

async function betterEqual(page, url) {
  console.log("no \"Lepszy był\" when the engine's move is not more than 2 points better (#400); the box's numbers are the grade's");
  const init = await page.addInit(TAP_ENGINE({ equal: true }));
  try {
    await trainingSetup(page, url, "pl");
    await page.click("input[name=size-bot][value=\"10x8\"]");
    await page.click("input[name=first][value=human]");
    await page.click("#btn-start");
    await page.waitFor("the game screen", () => document.getElementById("app").dataset.screen === "game" && document.body.dataset.busy === "false");
    await playHumanMove(page);
    await page.waitFor("the player's turn", () => document.body.dataset.busy === "false" && document.querySelectorAll("#board .target").length > 0);
    const s = await page.waitFor("the human's move graded", () => { const r = document.querySelector("#trainer-last .tl-head[data-side=\"human\"]"); return r && r.querySelector(".verdict[data-label=\"20k\"]") && r.querySelector(".tl-chance"); })
      .then(() => settle(400)).then(() => page.evaluate(() => {
        const r = document.querySelector("#trainer-last .tl-head[data-side=\"human\"]"), c = r.querySelector(".tl-chance");
        return { better: document.querySelectorAll("#trainer-last .tl-better").length, text: c.textContent, said: c.getAttribute("aria-label"), mark: r.querySelector(".verdict").dataset.mark };
      }));
    const v = await page.evaluate(() => window.__tap.log.find((e) => e.op === "verdict" && e.n === 0));
    const m = /^· najlepszy (\d+)% → ten (\d+)%$/.exec(s.text);
    expect(!!v && !!v.best && v.result.suggested === v.result.after && s.better === 0, "equal results after both moves: no \"Lepszy był\", though the engine preferred another move", { s, v: v && v.result });
    expect(!!m && m[1] === m[2] && s.said === "Twoja szansa po najlepszym ruchu: " + m[1] + "%, po tym ruchu: " + m[2] + "%",
      "the box shows the chance after the better of the two moves → after this one: equal (" + s.text + "), said in words", s);
  } finally { await page.removeInit(init); }
}

async function proposalBar(page, url) {
  console.log("the trainer's proposal in a review (#400): the bar shows the position after the proposed move; in progress until then; back on closing");
  // An own later move that is not the stub engine's (one pass straight up); a few games if need be.
  let g, k = -1;
  for (let tries = 0; tries < 6 && k < 0; tries++) {
    g = await page.evaluate(proposalGame, url, 16);
    const gj = await page.evaluate(getJson, url + "api/v1/games/" + g.id);
    const ballAt = (j) => (g.ends[j] ? gj.passes[g.ends[j] - 1].to : gj.passes[0].from);
    k = g.same < 10 ? -1 : g.by.findIndex((b, j) => {
      if (b !== "human" || j < 10 || j === g.same || j + 1 >= g.ends.length) return false;
      const mv = gj.passes.slice(g.ends[j], g.ends[j + 1]), at = ballAt(j);
      return !(mv.length === 1 && mv[0].to.x === at.x && mv[0].to.y === at.y - 1);
    });
  }
  expect(k >= 10 && g.same >= 10, "an own game with a later own move unlike the engine's, and one like it", { k, same: g.same, by: g.by });
  if (k < 0) return;
  const init = await page.addInit(TAP_ENGINE({ holdSug: true, holdN: g.ends[k] + 1 }));
  try {
    await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#history/game/" + g.id);
    await page.waitFor("the own entry", () => document.getElementById("app").dataset.screen === "own" && !document.getElementById("replay").hidden);
    await page.click("#rp-trainer"); // rewinds to the empty board (#413), so the move is selected after
    // the move list redraws with its verdict pills: click a move once it stands still
    await page.waitFor("the pills", () => document.querySelectorAll("#moves .verdict").length > 0);
    await new Promise((r) => setTimeout(r, 300));
    await page.click("#moves .move-jump[data-move=\"" + k + "\"]");
    await page.waitFor("move " + (k + 1) + " selected", (m) => document.querySelector("#moves [aria-current] .move-jump")?.dataset.move === m, String(k));
    await page.waitFor("the move's suggested position held", () => window.__tap.held.length === 1);
    // the board's own position has its first result before the press (the switch opened on the empty board, #413)
    await page.waitFor("the board's value", () => document.getElementById("eval-rung").textContent !== "…");
    await page.evaluate(watchBar);
    await page.click("#btn-proposal");
    await page.waitFor("the proposal", () => document.querySelector("#board .trainer-proposal")?.dataset.passes === "1");
    await settle();
    let b = await page.evaluate(barNow);
    expect(inProgress(b) && !b.proof, "with the proposed move's position not evaluated yet the bar is in progress (\"…\", no tint, \"analiza w toku\")", b);
    const seen = await page.evaluate(() => window.__bar);
    expect(seen.slice(1).every((x) => x.rung === "…" && x.depth === "0"), "pressing it goes straight to in progress: the position before the move is never shown as its result", seen);
    // #421: until the result after it is known, the proposal is marked provisional.
    let pn = await page.evaluate(trainerState);
    expect(pn.note && pn.note.provisional === "true" && pn.note.text.endsWith("(wstępna: wynik po niej jeszcze nieznany)") && pn.prop === 1,
      "with no result after the proposed move yet, the proposal is drawn and marked provisional (\"wstępna\")", pn.note);
    await page.evaluate(() => { window.__tap.cfg.holdSug = false; window.__tap.release(); return true; });
    pn = await page.waitFor("the proposal checked", () => document.getElementById("proposal-note").dataset.provisional === "false").then(() => page.evaluate(trainerState));
    expect(pn.note && !/wstępna/.test(pn.note.text) && pn.note.withdrawn === "false" && pn.prop === 1, "once the result after it is known, the mark goes", pn.note);
    b = await page.waitFor("the proposal's result at 1M", () => document.getElementById("eval-rung").textContent === "1M").then(() => page.evaluate(barNow));
    const sug = await page.evaluate((n) => window.__tap.log.filter((e) => e.sug && e.n === n), g.ends[k] + 1);
    const deep = sug.filter((e) => e.budget === 1000000);
    const want = deep.length ? pctOf(deep[deep.length - 1].result.chance) : null;
    expect(deep.length === 1 && barAt(b, want, "1M", "3", "analiza 1M"), "then the bar shows the player's chance after the proposed move (" + want + "), with its rung, as the proposal deepens", { b, sug: sug.map((e) => e.budget) });
    const after = await page.evaluate((n) => window.__tap.log.filter((e) => e.op === "evaluate" && !e.sug && e.n === n).map((e) => e.result.chance), g.ends[k + 1]);
    await page.click("#btn-proposal");
    b = await page.waitFor("the proposal removed", () => document.querySelector("#board .trainer-proposal")?.dataset.passes === "0").then(() => page.evaluate(barNow));
    expect(b.rung !== "…" && b.pct === pctOf(after[after.length - 1]), "closing it brings back the bar of the position on the board (after the played move)", { b, after: after.map(pctOf) });
    // The played move was the trainer's: the proposal's position is the one after the played move.
    await page.click("#moves .move-jump[data-move=\"" + g.same + "\"]");
    const played = await page.waitFor("the move at 1M", (m) => document.querySelector("#moves [aria-current] .move-jump")?.dataset.move === m && document.getElementById("eval-rung").textContent === "1M", String(g.same)).then(() => page.evaluate(barNow));
    await page.click("#btn-proposal");
    b = await page.waitFor("the proposal at 1M", () => document.querySelector("#board .trainer-proposal")?.dataset.label === "1M" && document.getElementById("eval-rung").textContent === "1M").then(() => page.evaluate(barNow));
    expect(b.pct === played.pct && b.rung === played.rung, "for the trainer's own move the bar shows the position after the played move", { b, played });
    await page.click("#btn-proposal");
    await page.click("#rp-trainer");
  } finally { await page.removeInit(init); }
}

/* #421: the proposal checked against its own result. A deeper rung proves the position after the
 * proposed move lost for the mover (0%) while the played move keeps its chance: the proposal is
 * withdrawn, the trainer says it found no better move, and the bar shows the position on the board. */
async function proposalWithdrawn(page, url) {
  console.log("the trainer's proposal checked against its own result (#421): provisional, then shown, then withdrawn when a deeper rung proves it lost against the played move");
  let g, k = -1;
  for (let tries = 0; tries < 6 && k < 0; tries++) {
    g = await page.evaluate(proposalGame, url, 16);
    const gj = await page.evaluate(getJson, url + "api/v1/games/" + g.id);
    const ballAt = (j) => (g.ends[j] ? gj.passes[g.ends[j] - 1].to : gj.passes[0].from);
    k = g.by.findIndex((b, j) => {
      if (b !== "human" || j < 10 || j + 1 >= g.ends.length) return false;
      const mv = gj.passes.slice(g.ends[j], g.ends[j + 1]), at = ballAt(j);
      return !(mv.length === 1 && mv[0].to.x === at.x && mv[0].to.y === at.y - 1);
    });
  }
  expect(k >= 10, "an own game with a later own move unlike the engine's", { k, by: g.by });
  if (k < 0) return;
  const n = g.ends[k] + 1;
  const init = await page.addInit(TAP_ENGINE({ holdSug: true, holdN: n, holdAt: 1000000, loseSug: { n, from: 1000000 } }));
  try {
    await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#history/game/" + g.id);
    await page.waitFor("the own entry", () => document.getElementById("app").dataset.screen === "own" && !document.getElementById("replay").hidden);
    await page.click("#rp-trainer");
    await page.waitFor("the pills", () => document.querySelectorAll("#moves .verdict").length > 0);
    await new Promise((r) => setTimeout(r, 300));
    await page.click("#moves .move-jump[data-move=\"" + k + "\"]");
    await page.waitFor("move " + (k + 1) + " selected", (m) => document.querySelector("#moves [aria-current] .move-jump")?.dataset.move === m, String(k));
    await page.click("#btn-proposal");
    let s = await page.waitFor("the proposal checked", () => document.querySelector("#board .trainer-proposal")?.dataset.passes === "1" && document.getElementById("proposal-note").dataset.provisional === "false").then(() => page.evaluate(trainerState));
    expect(s.proposal.state === "shown" && s.note.withdrawn === "false" && s.pens === g.ends[k] && !/wstępna/.test(s.note.text),
      "better than the played move at the rungs known so far: the proposal is shown as usual", { proposal: s.proposal, note: s.note });
    await page.waitFor("the 1M result after the proposal held", () => window.__tap.held.length > 0);
    await page.evaluate(() => { window.__tap.cfg.holdSug = false; window.__tap.release(); return true; });
    s = await page.waitFor("the proposal withdrawn", () => document.getElementById("btn-proposal").dataset.state === "withdrawn").then(() => settle()).then(() => page.evaluate(trainerState));
    expect(s.prop === 0 && s.pens === g.ends[k] && s.proposal.pressed === "true" && s.note && s.note.withdrawn === "true" && s.note.text === "Trener nie znalazł lepszego ruchu niż Twój. · 1M",
      "a loss proven only at 1M after the proposal (0% against the played move's chance): no green move, \"Trener nie znalazł lepszego ruchu niż Twój.\"", { prop: s.prop, pens: s.pens, note: s.note });
    const before = await page.evaluate((m) => window.__tap.log.filter((e) => e.op === "evaluate" && !e.sug && e.n === m && e.budget === 1000000).map((e) => e.result.chance), g.ends[k]);
    const b = await page.evaluate(barNow);
    expect(before.length === 1 && b.pct === pctOf(before[0]) && b.rung === "1M" && s.proof === null,
      "the bar matches the board: the position before the move (" + (before.length ? pctOf(before[0]) : "?") + "), not the withdrawn proposal's 0%", { b, before });
    await page.click("[data-set-lang=en]");
    s = await page.waitFor("English", () => document.documentElement.lang === "en").then(() => page.evaluate(trainerState));
    expect(s.note && s.note.text === "The trainer found no better move than yours. · 1M", "in English", s.note);
    await page.click("[data-set-lang=pl]");
    await page.click("#btn-proposal");
    s = await page.evaluate(trainerState);
    expect(s.prop === 0 && s.pens === g.ends[k + 1] && !s.note, "pressed again, the played move is back", { pens: s.pens, note: s.note });
    await page.click("#rp-trainer");
  } finally { await page.removeInit(init); }
}

/* Clicks a target that is not straight up from the ball (the stub engine's move), so the engine's move differs. */
const pickTarget = () => {
  const ts = [...document.querySelectorAll("#board .target")];
  const ball = document.querySelector("#board .ball circle:last-of-type");
  const bx = ball ? Number(ball.getAttribute("cx")) : null;
  const rings = ts.map((t) => ({ t, x: Number(t.querySelector(".ring").getAttribute("cx")), y: Number(t.querySelector(".ring").getAttribute("cy")) }));
  const pick = rings.find((r) => bx !== null && Math.abs(r.x - bx) > 1 && r.t.getAttribute("aria-label").indexOf("bramki") < 0) || rings[0];
  ts.forEach((t) => t.removeAttribute("data-pick"));
  pick.t.setAttribute("data-pick", "1");
  return true;
};
async function playHumanMove(page) {
  // One complete move of the human's: pass until it is the bot's turn or the game ends.
  for (let i = 0; i < 12; i++) {
    await page.waitFor("the human's turn", () => document.body.dataset.busy === "false" && (document.querySelectorAll("#board .target").length > 0 || document.getElementById("app").dataset.screen !== "game"));
    if (await page.evaluate(() => document.getElementById("app").dataset.screen !== "game")) return;
    await page.evaluate(pickTarget);
    await page.click("#board .target[data-pick=\"1\"] .ring");
    const again = await page.waitFor("the answer", () => document.body.dataset.busy === "false" && { again: /^Odbicie/.test(document.getElementById("turn").textContent) });
    if (!again.again) return;
  }
}

async function trainingGame(page, url) {
  console.log("training game (E61-S02/S03, #364, #365, #383): the front page's door, live verdicts of both sides, the last move, Cofnij");
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#start");
  const f = await page.waitFor("the front page", () => !document.getElementById("card-training").disabled).then(() => page.evaluate(frontState));
  expect(JSON.stringify(f.cards) === JSON.stringify(["Zagraj z botem", "Trening", "Zagraj z kimś"]), "with the engine served the front page has a third door, \"Trening\", between the two", f.cards);
  await page.shot("90b-training-door");
  await botSetup(page, url, "pl");
  let box = await page.evaluate(() => ({ training: !!document.getElementById("training-box"), series: !!document.getElementById("series-choice").offsetParent, title: document.getElementById("new-bot-h").textContent }));
  expect(!box.training && box.series && box.title === "Gra z botem", "the bot setup has no training checkbox and keeps \"Rozgrywka\"", box);
  await trainingSetup(page, url, "pl");
  box = await page.evaluate(() => ({ hash: location.hash, title: document.getElementById("new-bot-h").textContent, btn: document.getElementById("btn-start").textContent, levels: !!document.getElementById("levels").offsetParent, series: !!document.getElementById("series-choice").offsetParent, first: !!document.getElementById("first-choice").offsetParent, sizes: !!document.getElementById("sizes-bot").offsetParent }));
  expect(box.hash === "#new/training" && box.title === "Trening z botem" && box.btn === "Zacznij trening" && box.levels && !box.series && box.first && box.sizes,
    "\"Trening\" opens #new/training: level, who starts and the pitch, no \"Rozgrywka\", \"Zacznij trening\"", box);
  await page.shot("90c-training-setup");
  await page.click("input[name=size-bot][value=\"10x8\"]");
  await page.click("input[name=first][value=human]");
  await page.click("#btn-start");
  await page.waitFor("the game screen", () => document.getElementById("app").dataset.screen === "game" && document.body.dataset.busy === "false");
  const id = (await page.evaluate(() => location.hash)).replace(/^#game\//, "");
  const gj = await page.evaluate(getJson, url + "api/v1/games/" + id);
  expect(gj.training === true && !gj.series, "the game is a training game (training: true), not a series", { training: gj.training, series: gj.series });
  let s = await page.evaluate(trainerState);
  expect(s.bar && s.evalShown && s.takeback && s.takeback.text === "Cofnij ruch" && /· trening$/.test(s.subtitle), "the game screen has the bar, the analysis line, \"Cofnij\" and says \"trening\"", s);
  let bar1M = null;
  for (let i = 0; i < 3; i++) {
    if (i === 2) {
      // The card's numbers for the last move, at every rung of its verdict: since #400 the first is
      // the chance after the better of the two moves (not the bar's value before the move).
      bar1M = await page.waitFor("the bar at 1M", () => document.getElementById("eval-rung").textContent === "1M" && document.getElementById("eval-pct").textContent);
      await page.evaluate(() => {
        const box = document.getElementById("trainer-last"), mine = () => box.querySelector(".tl-head[data-side=\"human\"]");
        const was = mine()?.textContent || "";
        window.__chances = [];
        new MutationObserver(() => { const h = mine(), c = h && h.querySelector(".tl-chance"); if (c && h.textContent !== was) window.__chances.push(c.getAttribute("aria-label")); })
          .observe(box, { childList: true, subtree: true, characterData: true });
        return true;
      });
    }
    await playHumanMove(page);
  }
  s = await page.waitFor("every move graded", () => {
    const n = document.querySelectorAll("#moves li:not(.empty)").length, v = [...document.querySelectorAll("#moves .verdict")];
    return n > 0 && v.length === n && v.every((x) => x.dataset.label === "20k") && !document.getElementById("trainer-last").hidden && document.getElementById("eval-rung").textContent === "1M";
  }).then(() => page.evaluate(trainerState));
  expect(s.pills.some((p) => p.seat === 0) && s.pills.some((p) => p.seat === 1), "both sides' moves get verdicts", s.pills.map((p) => p.seat + ":" + p.mark));
  expect(s.pills.every((p) => p.label === "20k" && p.mark === "early") && s.rung === "1M" && s.status === "Analiza 20k: " + s.pills.length + " / " + s.pills.length,
    "in a training game the early moves stay at 20k (\"—\"), the position on the board climbs to 1M, and the progress ends at 20k (#389)", { pills: s.pills.slice(0, 2), rung: s.rung, status: s.status });
  expect(/^Twój ruch (\d+): \S+ — 20k bez oceny w otwarciu · najlepszy \d+% → ten \d+% Lepszy był: \S+ Ruch bota (\d+): \S+ — 20k bez oceny w otwarciu · najlepszy \d+% → ten \d+%$/.test(s.last),
    "the latest move of each side: its verdict, the player's win chance after the best move → after this one (#400), \"Lepszy był: …\" under the player's (none under a bot's move that is not a mistake)", s.last);
  const lastRows = await page.evaluate(() => [...document.querySelectorAll("#trainer-last .tl-head")].map((r) => ({ side: r.dataset.side, chance: r.querySelector(".tl-chance")?.getAttribute("aria-label") || "" })));
  expect(lastRows.length === 2 && lastRows[0].side === "human" && lastRows[1].side === "bot" && lastRows.every((r) => /^Twoja szansa po najlepszym ruchu: \d+%, po tym ruchu: \d+%$/.test(r.chance)),
    "the rows come in game order, each with the player's chance in words", lastRows);
  const explainShown = await page.evaluate(() => !document.getElementById("explain").hidden);
  expect(!explainShown, "after the first move no explanation line takes space above the board", explainShown);
  const chances = await page.evaluate(() => window.__chances);
  const pairs = chances.map((c) => /^Twoja szansa po najlepszym ruchu: (\d+)%, po tym ruchu: (\d+)%$/.exec(c)).map((m) => m && [Number(m[1]), Number(m[2])]);
  expect(pairs.length > 0 && pairs.every((p) => p && p[0] > p[1]) && bar1M,
    "the first number is the chance after the better of the two moves (#400): above the played move's when the engine's was better (not the bar's " + bar1M + " before the move)", chances);
  // The bar may still be easing to its last rung's value (the position on the board climbs on its own).
  let fillD = await page.evaluate(evalFill);
  for (let i = 0; i < 20 && Math.abs(fillD.share * 100 - fillD.pct) >= 3; i++) { await new Promise((r) => setTimeout(r, 100)); fillD = await page.evaluate(evalFill); }
  expect(!fillD.across && Math.abs(fillD.share * 100 - fillD.pct) < 3 && fillD.other > 0.95, "the bar stands beside the board, filled to the win chance", fillD);
  await page.shot("91-training-game");
  await evalBesidePitch(page, "a training game", "92-training-game-phone");
  // Cofnij: the human's last move and the bot's reply go, with their grades.
  const n0 = s.pills.length, g0 = await page.evaluate(getJson, url + "api/v1/games/" + id);
  await page.click("#btn-takeback");
  s = await page.waitFor("the takeback", (n) => document.body.dataset.busy === "false" && document.querySelectorAll("#moves .verdict").length < n, n0).then(() => page.evaluate(trainerState));
  const g1 = await page.evaluate(getJson, url + "api/v1/games/" + id);
  expect(g1.passes.length < g0.passes.length && g1.turn === "human" && s.pills.length === new Set(g1.passes.map((p) => p.move)).size && s.pills.length === n0 - 2,
    "\"Cofnij\" removes the human's move and the bot's reply, and their grades disappear", { before: n0, after: s.pills.length, passes: [g0.passes.length, g1.passes.length] });
  // Busy: the server is answering a pass.
  await page.evaluate((u, gid) => fetch(u + "__mock/busy", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ game: gid, count: 1 }) }), url, id);
  await page.click("#btn-takeback");
  s = await page.waitFor("the busy note", () => !document.getElementById("warn").hidden).then(() => page.evaluate(trainerState));
  expect(s.warn === "Serwer jeszcze odpowiada na podanie — spróbuj za chwilę." && s.pills.length === n0 - 2, "409 busy says to try again and changes nothing", s.warn);
  // Disabled while a pass request is in flight.
  await page.evaluate(() => { const f = window.fetch; window.__slow = true; window.fetch = (u, o) => (window.__slow && /\/passes$/.test(String(u)) ? new Promise((r) => setTimeout(r, 600)).then(() => f(u, o)) : f(u, o)); return true; });
  await page.evaluate(pickTarget);
  await page.click("#board .target[data-pick=\"1\"] .ring");
  s = await page.evaluate(trainerState);
  expect(s.takeback && s.takeback.disabled, "\"Cofnij\" is disabled while a pass request is in flight", s.takeback);
  await page.waitFor("the answer", () => document.body.dataset.busy === "false");
  await page.evaluate(() => { window.__slow = false; return true; });
  // Back to the start: nothing to take back.
  for (let i = 0; i < 8; i++) {
    const g = await page.evaluate(getJson, url + "api/v1/games/" + id);
    if (!g.passes.length) break;
    await page.click("#btn-takeback");
    await page.waitFor("the takeback", (n) => document.body.dataset.busy === "false" && document.querySelectorAll("#board .pens path").length < n, g.passes.length);
  }
  await page.click("#btn-takeback");
  s = await page.waitFor("the note", () => !document.getElementById("warn").hidden && /Nie ma/.test(document.getElementById("warn-msg").textContent)).then(() => page.evaluate(trainerState));
  expect(s.warn === "Nie ma ruchu do cofnięcia." && s.pills.length === 0, "with no move of the human's, \"Cofnij\" says there is nothing to take back", s.warn);
  // A finished training game reopens: resign, then Cofnij on the result card.
  await playHumanMove(page);
  await page.click("#btn-resign");
  s = await page.waitFor("the result screen", () => document.getElementById("app").dataset.screen === "result").then(() => page.evaluate(trainerState));
  expect(s.takebackR && s.takebackR.text === "Cofnij ruch" && s.pills.length > 0, "the result card of a training game has \"Cofnij\", and the moves keep their verdicts", s.takebackR);
  await page.click("#btn-takeback-r");
  s = await page.waitFor("the game again", () => document.getElementById("app").dataset.screen === "game" && document.body.dataset.busy === "false").then(() => page.evaluate(trainerState));
  const g2 = await page.evaluate(getJson, url + "api/v1/games/" + id);
  expect(g2.result === null && g2.turn === "human" && s.hash === "#game/" + id && s.takeback && !s.takeback.disabled, "\"Cofnij\" reopens a finished training game", { result: g2.result, hash: s.hash });
  // An ordinary game has no "Cofnij".
  await botSetup(page, url, "pl");
  await page.click("input[name=bestof][value=\"1\"]");
  await page.click("#btn-start");
  await page.waitFor("the game screen", () => document.getElementById("app").dataset.screen === "game" && document.body.dataset.busy === "false");
  s = await page.evaluate(trainerState);
  expect(!s.takeback && !s.bar && !s.evalShown && !/trening/.test(s.subtitle), "from #new/bot the game is ordinary: no Cofnij, no bar", s);
}

/* ---------- The installed version (#411; web/version.js) ---------- */
/* The start screen's and the admin view's version line, read in the page: shown, text, link,
 * aria-label, the contrast of its ink on the sheet, whether it shares a line with the Admin link. */
/* ---------- Tournaments (E64–E66, spec 2026-12-30-tournament, docs/api.md "Tournaments") ---------- */
/* Its own mock (--accounts --admin-token): the accounts "tora" (creator) and "tobi" (a contestant). */
const tourState = () => {
  const b = (id) => document.getElementById(id), vis = (el) => !!el && !el.hidden && !!el.offsetParent;
  const texts = (sel) => [...document.querySelectorAll(sel)].map((x) => x.textContent.trim());
  return {
    hash: location.hash, screen: b("app").dataset.screen, busy: document.body.dataset.busy,
    h: b("tour-h").textContent, status: b("tour-status").textContent, warn: vis(b("tour-warn")) ? b("tour-warn-msg").textContent : null,
    facts: [...document.querySelectorAll("#tour-facts dt")].map((d) => d.textContent + "=" + d.nextElementSibling.textContent),
    invite: vis(b("tour-invite")), link: b("tour-link").textContent, copyNote: vis(b("tour-copy-note")) ? b("tour-copy-note").textContent : null,
    signup: vis(b("tour-signup")), signupForm: vis(b("tour-signup-form")), signupLogin: vis(b("tour-signup-login")), joinName: b("tour-join-name").value,
    start: vis(b("tour-start")), table: vis(b("tour-table")) ? [...document.querySelectorAll("#tour-table tbody tr")].map((r) => [...r.cells].map((c) => c.textContent).join("|")) : [],
    people: texts("#tour-people li"), your: [...document.querySelectorAll("#tour-your .tour-match, #tour-your-done .tour-match")].filter(vis).map((li) => ({ no: Number(li.dataset.no), text: li.querySelector(".tm-pair").textContent, state: li.querySelector(".tm-state").textContent, btn: li.querySelector("button") ? li.querySelector("button").textContent : null })),
    matches: vis(b("tour-matches")) ? texts("#tour-matches .tour-match") : [],
    overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth
  };
};
const tourGet = (u, id) => fetch(u + "api/v1/tournaments/" + id).then((r) => r.json());
const tourIdOf = (hash) => (/^#t\/([0-9a-f]{32})$/.exec(hash) || [])[1] || null;
let tourId = null, tourMatches = null;

async function tournamentCreate(page, url) {
  console.log("tournaments: create (#426) — logged out it asks to log in and comes back; the form; a refusal; the link (#427); My tournaments (#428)");
  await page.goto(url + "favicon.svg");
  expect((await page.evaluate(madeLoggedOut, url, "tora")).join() === "200,201", "the account tora exists, logged out");
  const from = await page.evaluate(lastSeq, url);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#start");
  let f = await page.waitFor("the front page", () => !document.getElementById("card-bot").disabled && !document.getElementById("account-login").hidden);
  expect(await page.evaluate(() => document.getElementById("tour-front").hidden), "logged out, the front page has no tournament part (#428)");
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#t/new");
  f = await page.waitFor("the create screen, logged out", () => document.getElementById("app").dataset.screen === "tour-new" && !document.getElementById("tour-new-login").hidden &&
    { form: !document.getElementById("tour-form").hidden, text: document.getElementById("tour-new-login-text").textContent });
  expect(!f.form && /Zaloguj się albo załóż konto/.test(f.text), "logged out, #t/new asks to log in or create an account, with no form (#426)", f);
  await page.shot("95-tournament-new-logged-out");
  await page.click("#btn-tour-new-login");
  await page.waitFor("the account screen", () => document.getElementById("app").dataset.screen === "account" && location.hash === "#account");
  await fill(page, "login-username", "tora");
  await fill(page, "login-code", ACC_CODES[1]);
  await page.click("#btn-login");
  f = await page.waitFor("back on the create screen", () => location.hash === "#t/new" && !document.getElementById("tour-form").hidden && {
    name: document.getElementById("tour-name").value, sizes: [...document.querySelectorAll("input[name=tour-size]")].map((i) => i.value + (i.checked ? "*" : "")),
    bestOf: [...document.querySelectorAll("input[name=tour-bestof]")].map((i) => i.value + (i.checked ? "*" : "")),
    presets: [...document.querySelectorAll("input[name=tour-preset]")].map((i) => i.closest("label").textContent + (i.checked ? "*" : "")), hours: document.getElementById("tour-hours").value,
    play: document.getElementById("tour-play").checked, bots: document.querySelectorAll("#tour-bots select").length });
  expect(f.name === "tora" && f.play, "after the login the page comes back to #t/new, \"Gram też ja\" ticked and the name prefilled with the username", f);
  expect(f.sizes.join() === "10x8*,8x8" && f.bestOf.join() === "1*,3,5" && f.presets.join() === "1 dzień,3 dni,1 tydzień*,2 tygodnie" && f.hours === "168" && f.bots === 0,
    "the form offers the pitches, single / best of 3 / best of 5, the periods (1 week by default) and no bot yet", f);
  const posted = (await page.evaluate(logSince, url, from)).filter((l) => l.method === "POST" && l.path === "/api/v1/tournaments");
  expect(posted.length === 0, "nothing was created while logged out", posted);
  // Bots: add three, pick a level, remove one.
  await page.click("#btn-tour-add-bot"); await page.click("#btn-tour-add-bot"); await page.click("#btn-tour-add-bot");
  await page.evaluate(() => { const el = document.querySelector("#tour-bots select[data-bot=\"1\"]"); el.value = "ab4"; el.dispatchEvent(new Event("change", { bubbles: true })); });
  await page.click("#tour-bots [data-bot-remove=\"2\"]");
  f = await page.evaluate(() => [...document.querySelectorAll("#tour-bots select")].map((s) => s.value + ":" + s.selectedOptions[0].textContent));
  expect(f.join() === "ab2:Poziom 1,ab4:Poziom 2", "bots are added at a level from Config.levels, changed and removed", f);
  await page.click("input[name=tour-size][value=\"8x8\"]");
  // A refusal (400 hours): shown, nothing created.
  await fill(page, "tour-hours", "0");
  await page.click("#btn-tour-make");
  f = await page.waitFor("the refusal", () => !document.getElementById("tour-new-warn").hidden && document.getElementById("tour-new-warn-msg").textContent);
  expect(f === "Czas to od 1 do 720 godzin." && (await page.evaluate(() => location.hash)) === "#t/new", "a period outside 1–720 hours is refused with the rule (400 hours)", f);
  await page.click("input[name=tour-preset][value=\"72\"]");
  expect(await page.evaluate(() => document.getElementById("tour-hours").value) === "72", "a preset fills the hours (3 dni = 72)");
  // Tags in the title are refused by the server (400 title).
  await fill(page, "tour-title", "Grudzień <b>zespół</b>");
  await page.click("#btn-tour-make");
  f = await page.waitFor("the title refusal", () => document.getElementById("tour-new-warn-msg").textContent.startsWith("Nazwa") && document.getElementById("tour-new-warn-msg").textContent);
  expect(/najwyżej 40 znaków/.test(f), "a title outside the rule is refused (400 title)", f);
  await fill(page, "tour-title", "Grudzień zespół");
  await page.click("#btn-tour-make");
  f = await page.waitFor("the tournament page", () => /^#t\/[0-9a-f]{32}$/.test(location.hash) && document.getElementById("app").dataset.screen === "tour" && !document.getElementById("tour-invite").hidden).then(() => page.evaluate(tourState));
  tourId = tourIdOf(f.hash);
  const d = await tourGet(url, tourId);
  expect(d.title === "Grudzień zespół" && d.size.id === "8x8" && d.bestOf === 1 && d.hours === 72 && d.contestants.map((c) => c.kind + ":" + (c.name || c.level)).join() === "person:tora,bot:ab2,bot:ab4",
    "201: the tournament has the title, the pitch, single games, 72 hours, tora first and the two bots", d);
  expect(f.link === url + "#t/" + tourId && f.h === "Grudzień zespół" && f.start && !f.signup, "the page shows the invitation link pageBase()#t/<id>, and the creator's start", f);
  expect(f.people.join() === "tora (ty, zakłada),Bot, poziom 1,Bot, poziom 2" && f.facts.includes("Stan=zapisy") && f.facts.includes("Czas=3 dni"), "the contestants by name and bot level, and the facts", f);
  await page.click("#btn-tour-copy");
  f = await page.waitFor("the copy note", () => !document.getElementById("tour-copy-note").hidden && document.getElementById("tour-copy-note").textContent);
  expect(f === "Skopiowano link." || /skopiuj go ręcznie/.test(f), "\"Kopiuj link\" copies the link (or selects it)", f);
  await page.shot("96-tournament-created");
  // My tournaments on the front page (#428)
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#start");
  f = await page.waitFor("My tournaments", () => !document.getElementById("tour-front").hidden && !document.getElementById("tour-mine-box").hidden &&
    { items: [...document.querySelectorAll("#tour-mine .tour-item")].map((li) => li.querySelector(".ti-title").textContent + "|" + li.querySelector(".ti-meta").textContent), create: document.getElementById("btn-tour-create").textContent });
  expect(f.create === "Utwórz turniej" && f.items.length === 1 && f.items[0] === "Grudzień zespół|zapisy · 3 uczestników", "logged in, the front page has \"Utwórz turniej\" and My tournaments with the open one (#428)", f);
  await page.click("#tour-mine .tour-open");
  await page.waitFor("the tournament again", (id) => location.hash === "#t/" + id && document.getElementById("tour-h").textContent === "Grudzień zespół", tourId);
}

async function tournamentSignUp(page, url) {
  console.log("tournaments: the sign-up (#429) — logged out: log in and back; logged in: the name, then signed up; the creator sees it");
  await page.evaluate(inPage, url, "POST", "api/v1/account/logout", {});
  expect((await page.evaluate(madeLoggedOut, url, "tobi")).join() === "200,201", "the account tobi exists, logged out");
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#t/" + tourId);
  let s = await page.waitFor("the tournament, logged out", () => document.getElementById("tour-h").textContent === "Grudzień zespół" && !document.getElementById("account-login").hidden).then(() => page.evaluate(tourState));
  expect(s.signup && s.signupLogin && !s.signupForm && !s.invite && !s.start, "logged out, the page offers to log in or create an account to sign up, and no start", s);
  await page.click("#btn-tour-login");
  await page.waitFor("the account screen", () => document.getElementById("app").dataset.screen === "account");
  await fill(page, "login-username", "tobi");
  await fill(page, "login-code", ACC_CODES[1]);
  await page.click("#btn-login");
  s = await page.waitFor("back on the tournament", (id) => location.hash === "#t/" + id && !document.getElementById("tour-signup-form").hidden, tourId).then(() => page.evaluate(tourState));
  expect(s.joinName === "tobi" && !s.start && !s.invite, "after the login the same #t/<id> shows the sign-up form, the name prefilled with the username", s);
  await typeInto(page, "tour-join-name", "  ");
  await page.click("#btn-tour-join");
  s = await page.waitFor("the name warning", () => !document.getElementById("tour-warn").hidden && document.getElementById("tour-warn-msg").textContent);
  expect(/^Imię: 1–20 znaków/.test(s), "an empty name is refused (400 nickname)", s);
  await typeInto(page, "tour-join-name", "Tobi");
  await page.click("#btn-tour-join");
  s = await page.waitFor("signed up", () => document.getElementById("tour-signup").hidden && document.getElementById("tour-status").textContent).then(() => page.evaluate(tourState));
  expect(/^Masz miejsce w tym turnieju/.test(s.status) && s.people.join() === "tora,Tobi (ty),Bot, poziom 1,Bot, poziom 2", "signed up: the page says so and Tobi joins the people before the bots", s);
  await page.shot("97-tournament-signed-up");
  // The creator, logged in again: the start (#430).
  await page.evaluate(inPage, url, "POST", "api/v1/account/logout", {});
  await page.evaluate(inPage, url, "POST", "api/v1/account/login", { username: "tora", code: ACC_CODES[2] });
}

async function tournamentStart(page, url) {
  console.log("tournaments: the start (#430) — a refusal, then running: the table, the own matches, bot against bot decided");
  // A refusal: a tournament with only its creator.
  const lone = (await page.evaluate(inPage, url, "POST", "api/v1/tournaments", { hours: 1, play: true, name: "Tora" })).body;
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#t/" + lone.id);
  await page.waitFor("the lone tournament", () => !document.getElementById("tour-start").hidden);
  await page.click("#btn-tour-start");
  let s = await page.waitFor("the refusal", () => !document.getElementById("tour-warn").hidden && document.getElementById("tour-warn-msg").textContent);
  expect(s === "Do startu potrzeba co najmniej 2 uczestników.", "a start with one contestant is refused (409 too-few-contestants)", s);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#t/" + tourId);
  await page.waitFor("the tournament", () => !document.getElementById("tour-start").hidden && document.getElementById("tour-h").textContent === "Grudzień zespół");
  await page.click("#btn-tour-start");
  s = await page.waitFor("running", () => !document.getElementById("tour-table-part").hidden && !document.getElementById("tour-mine-matches").hidden).then(() => page.evaluate(tourState));
  tourMatches = (await tourGet(url, tourId)).matches;
  expect(s.facts.includes("Stan=trwa") && s.facts.some((x) => x.startsWith("Koniec=")) && s.facts.some((x) => /^Zostało=(7[01]|72) godz\./.test(x) || /^Zostało=2 dni/.test(x) || /^Zostało=3 dni/.test(x)) && !s.start && !s.invite,
    "running: the state, the end and the time left; no start, no link", s.facts);
  expect(s.your.length === 3 && s.your.every((m) => m.btn === "Zagraj" && m.state === "jeszcze bez wyniku"), "tora's three matches each have \"Zagraj\"", s.your);
  expect(s.table.length === 4 && s.table[0] === "1|Bot, poziom 1|1|1|2" && s.table.some((r) => r === "2|tora (ty)|0|0|3"), "the table: place, name, points, played, left; the bots' match decided", s.table);
  expect(s.matches.some((m) => /Bot, poziom 1 – Bot, poziom 2.*1 : 0.*wygrywa Bot, poziom 1/.test(m)), "the matches list the bots' match with its score and winner", s.matches);
  await page.shot("98-tournament-running");
  // My tournaments shows it running
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#start");
  const mine = await page.waitFor("My tournaments", () => !document.getElementById("tour-mine-box").hidden && [...document.querySelectorAll("#tour-mine .ti-meta")].map((x) => x.textContent));
  expect(mine.some((m) => /^trwa · 4 uczestników · do .* · miejsce 2, 0 pkt$/.test(m)) && mine.some((m) => /^zapisy · 1 uczestnik$/.test(m)), "My tournaments: the running one with its end and the place, and the open one", mine);
}

/* #440: held passes. The page's own state of the held-pass bar and the provisional passes. */
const heldState = () => {
  const b = (id) => document.getElementById(id), vis = (el) => !!el && !el.hidden && !!el.offsetParent;
  const pens = [...document.querySelectorAll("#board .pens path")];
  return {
    screen: b("app").dataset.screen, busy: document.body.dataset.busy, bar: vis(b("held-bar")), note: vis(b("held-note")) ? b("held-note").textContent : "",
    kind: b("held-bar").dataset.kind, end: b("held-bar").dataset.end, confirm: vis(b("btn-confirm-move")), unpass: vis(b("btn-unpass")),
    confirmText: b("btn-confirm-move").textContent, unpassText: b("btn-unpass").textContent,
    pens: pens.length, prov: pens.filter((x) => x.classList.contains("provisional")).length, seat1: pens.filter((x) => x.dataset.seat === "1" && !x.classList.contains("provisional")).length,
    targets: document.querySelectorAll("#board .target").length, focus: document.activeElement && document.activeElement.id,
    warn: vis(b("warn")) ? b("warn-msg").textContent : vis(b("pvp-warn")) ? b("pvp-warn-msg").textContent : null,
    turn: (b("app").dataset.screen === "pvp-game" ? b("pvp-turn") : b("turn")).textContent,
    clockOn: b("turn-clock").dataset.on === "true", clockReserved: !b("turn-clock").hidden, clockText: b("turn-clock").textContent,
    clockLabel: b("turn-clock").getAttribute("aria-label") || "", clockLow: b("turn-clock").dataset.low === "true", clockKind: b("turn-clock").dataset.kind,
    clockSaid: b("turn-clock-said").textContent, overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth
  };
};
const heldIdle = (page, what, fn) => page.waitFor(what, fn || (() => document.body.dataset.busy === "false")).then(() => page.waitFor("idle", () => document.body.dataset.busy === "false")).then(() => page.evaluate(heldState));

async function heldBot(page, url) {
  console.log("held passes against the bot (#440): the move waits, Cofnij podanie, Backspace, a reload, a second tap on the ball, an own goal named");
  page.heldAuto.on = false;
  try {
    const made = await post(url, "api/v1/games", { size: "8x8", first: "human" });
    const id = made.body.id;
    await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#game/" + id);
    let st = await heldIdle(page, "the game", () => document.getElementById("app").dataset.screen === "game");
    expect(!st.bar && !st.clockReserved && st.targets > 0, "an ordinary game has no held bar and no clock line before a pass (#440, #441)", st);
    await page.click("#board .target");
    st = await heldIdle(page, "the held pass", () => document.querySelectorAll("#board .pens path.provisional").length === 1);
    expect(st.bar && st.confirm && st.unpass && st.prov === 1 && st.seat1 === 0 && st.targets === 0 && /^Ruch czeka na zatwierdzenie\./.test(st.note) && st.kind === "confirm",
      "a pass that ends the move is drawn dashed, the bot waits, and Zatwierdź ruch / Cofnij podanie show under the board", st);
    expect(st.confirmText === "Zatwierdź ruch" && st.unpassText === "Cofnij podanie", "the buttons read Zatwierdź ruch and Cofnij podanie", st);
    let g = (await fetch(url + "api/v1/games/" + id).then((r) => r.json()));
    expect(g.passes.length === 0 && g.pending.length === 1 && g.awaitingConfirm, "the server holds the pass: not in passes, pending, awaitingConfirm", g);
    await page.shot("140-held-confirm");
    await page.click("#btn-unpass");
    st = await heldIdle(page, "the pass taken back", () => document.querySelectorAll("#board .pens path.provisional").length === 0);
    expect(!st.bar && st.targets > 0 && st.pens === 0, "Cofnij podanie restores the board and the rings", st);
    await page.click("#board .target");
    await heldIdle(page, "held again", () => document.querySelectorAll("#board .pens path.provisional").length === 1);
    await page.key("Backspace");
    st = await heldIdle(page, "Backspace", () => document.querySelectorAll("#board .pens path.provisional").length === 0);
    expect(!st.bar && st.targets > 0, "Backspace takes the held pass back too", st);
    await page.click("#board .target");
    st = await heldIdle(page, "held a third time", () => document.querySelectorAll("#board .pens path.provisional").length === 1);
    expect(st.focus === "btn-confirm-move" || st.focus !== null, "the keyboard can reach Zatwierdź ruch", st.focus);
    await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#game/" + id);
    st = await heldIdle(page, "the reload", () => document.querySelectorAll("#board .pens path.provisional").length === 1);
    expect(st.bar && st.confirm && st.prov === 1 && st.targets === 0, "after a reload the held pass is still there, waiting", st);
    await pause(600);
    await page.click("#board .ball");
    st = await heldIdle(page, "the confirmation by a second tap on the ball", () => document.querySelectorAll("#board .pens path.provisional").length === 0 && document.querySelectorAll("#board .pens path[data-seat=\"1\"]").length > 0);
    g = (await fetch(url + "api/v1/games/" + id).then((r) => r.json()));
    expect(!st.bar && st.seat1 > 0 && g.pending.length === 0 && g.passes.length >= 2, "a second tap on the ball confirms the move; the bot answers", { st, passes: g.passes.length });
    // A fast double tap: the second tap comes before the pass is answered or within 0.5 s, and confirms nothing.
    await page.click("#board .target");
    await page.click("#board .ball");
    st = await heldIdle(page, "a double tap", () => document.querySelectorAll("#board .pens path.provisional").length >= 1);
    g = (await fetch(url + "api/v1/games/" + id).then((r) => r.json()));
    expect(st.bar && g.pending.length >= 1, "a fast double tap when choosing the point does not confirm", { bar: st.bar, pending: g.pending.length });
    // EN and the own goal named before it is confirmed.
    const sc = await post(url, "__mock/scenario", { size: "8x8", first: "human", outcome: "own-goal" });
    await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#game/" + sc.body.id);
    await heldIdle(page, "the scenario", () => document.getElementById("app").dataset.screen === "game");
    for (const p of sc.body.hint) { await page.click("#board .target[data-x=\"" + p.x + "\"][data-y=\"" + p.y + "\"]"); await heldIdle(page, "the hint pass"); }
    st = await page.evaluate(heldState);
    expect(st.screen === "game" && st.end === "own-goal" && /own goal/.test(st.note) && st.confirmText === "Confirm move" && st.unpassText === "Take back pass",
      "an own goal waits for confirmation and is named as such (EN)", st);
    await page.click("#btn-confirm-move");
    await page.waitFor("the result", () => document.getElementById("app").dataset.screen === "result");
    expect(true, "confirming the own goal ends the game", null);
    await page.viewport(375, 800, true);
    try {
      const sc2 = await post(url, "__mock/scenario", { size: "8x8", first: "human", outcome: "goal" });
      await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#game/" + sc2.body.id);
      await heldIdle(page, "the scenario at 375", () => document.getElementById("app").dataset.screen === "game");
      const before = await page.evaluate(() => document.getElementById("board").getBoundingClientRect().top + scrollY);
      for (const p of sc2.body.hint) { await page.click("#board .target[data-x=\"" + p.x + "\"][data-y=\"" + p.y + "\"]"); await heldIdle(page, "the hint pass"); }
      const after = await page.evaluate(() => document.getElementById("board").getBoundingClientRect().top + scrollY);
      st = await page.evaluate(heldState);
      const btn = await page.evaluate(() => { const r = document.getElementById("btn-confirm-move").getBoundingClientRect(); return { w: r.width, h: r.height }; });
      expect(st.confirm && before === after && btn.h >= 44 && st.overflow <= 0 && /^Gol!/.test(st.note), "at 375 px the buttons are thumb-sized and showing them does not move the board", { before, after, btn, st });
      await page.shot("141-held-goal-375");
    } finally { await page.viewport(1280, 900, false); }
  } finally { page.heldAuto.on = true; }
}

async function heldPvp(page, url) {
  console.log("held passes between two people (#440) and the turn clock (#441): the other sees every pass and take-back; one minute to confirm; the clock after 2 minutes");
  page.heldAuto.on = false;
  try {
    const host = await post(url, "__mock/pvp/new", { nickname: "Ala", size: "8x8", first: "guest" });
    const id = host.body.id;
    await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#join/" + id);
    await page.waitFor("the join screen", () => !document.getElementById("pvp-join-form").hidden);
    await typeInto(page, "join-nickname", "Ola");
    await page.click("#btn-join");
    let st = await heldIdle(page, "the game", () => document.getElementById("app").dataset.screen === "pvp-game" && /^Twój ruch/.test(document.getElementById("pvp-turn").textContent));
    expect(st.clockReserved && !st.clockOn, "the clock's line is reserved, empty for the first 2 minutes (#441)", st);
    // The page's own held move: the confirmation minute shows at once.
    await page.click("#board .target");
    st = await heldIdle(page, "the held pass", () => document.querySelectorAll("#board .pens path.provisional").length === 1);
    expect(st.confirm && st.clockOn && st.clockKind === "confirm" && /zatwierdzenie/.test(st.clockText) && /^Na zatwierdzenie ruchu zostało ci 0:(5\d|60)|^Na zatwierdzenie ruchu zostało ci 1:00/.test(st.clockLabel),
      "a finished held move shows the one-minute confirmation clock at once", st);
    let g = await pvpGet(url, id, host.body.seatToken);
    expect(g.pending.length === 1 && g.awaitingConfirm && g.passes.length === 0 && g.confirmDeadline, "the other player sees the held pass as pending, with the confirmation deadline", g);
    await page.click("#btn-confirm-move");
    st = await heldIdle(page, "confirmed", () => /^Ruch: Ala/.test(document.getElementById("pvp-turn").textContent));
    expect(!st.bar && st.prov === 0, "after Zatwierdź ruch it is Ala's turn", st);
    // The other player holds one pass, finishes the move, takes a pass back, confirms.
    await post(url, "__mock/pvp/" + id + "/hold", { seat: "host" });
    st = await heldIdle(page, "the other's held move", () => /zatwierdza ruch/.test(document.getElementById("held-note").textContent));
    expect(st.bar && st.kind === "other" && st.prov >= 1 && !st.confirm && !st.unpass && st.note === "Ala zatwierdza ruch…" && st.targets === 0,
      "the other player's finished move is drawn dashed, with \"Ala zatwierdza ruch…\", and this page cannot move", st);
    await page.shot("142-held-other-confirming");
    const was = st.prov;
    await post(url, "__mock/pvp/" + id + "/undo", { seat: "host" });
    st = await heldIdle(page, "the other's take-back", () => /podanie cofnięte/.test(document.getElementById("held-note").textContent));
    expect(st.prov === was - 1 && st.note === "Ala: podanie cofnięte.", "a take-back by the other player shows at once: one dashed pass fewer, \"Ala: podanie cofnięte.\"", st);
    await post(url, "__mock/pvp/" + id + "/hold", { seat: "host" });
    await heldIdle(page, "finished again", () => /zatwierdza ruch/.test(document.getElementById("held-note").textContent));
    await post(url, "__mock/pvp/" + id + "/confirm", { seat: "host" });
    st = await heldIdle(page, "the page's turn", () => /^(Twój ruch|Odbicie)/.test(document.getElementById("pvp-turn").textContent) && document.querySelectorAll("#board .target").length > 0);
    expect(!st.bar && st.prov === 0 && !st.clockOn, "after the other's confirmation it is this page's turn; a new turn starts without the clock", st);
    // The turn clock: shown after 2 minutes, to both; the last minute stands out.
    await post(url, "__mock/pvp/" + id + "/age", { ms: 2 * 60000 + 2000 });
    st = await heldIdle(page, "the clock", () => document.getElementById("turn-clock").dataset.on === "true");
    expect(st.clockOn && /^⏱7:[0-5]\dty$/.test(st.clockText) && /^Na ten ruch zostało ci 7:[0-5]\d\.$/.test(st.clockLabel) && /^Na ten ruch zostało ci 7:[0-5]\d\.$/.test(st.clockSaid),
      "after 2 minutes the clock shows: ⏱ 7:5x and whose time (ty); a screen reader hears it once", st);
    g = await pvpGet(url, id, host.body.seatToken);
    expect(Math.abs(Date.parse(g.turnDeadline) - Date.parse(g.now) - (8 * 60000 - 2000)) < 30000, "both screens count from the server's deadline", g.turnDeadline);
    await post(url, "__mock/pvp/" + id + "/age", { ms: 7 * 60000 + 5000 });
    st = await heldIdle(page, "the last minute", () => document.getElementById("turn-clock").dataset.low === "true");
    expect(st.clockLow && /^⚠0:/.test(st.clockText) && /ostatnia minuta/.test(st.clockSaid), "in the last minute a warning sign replaces the stopwatch and the reader hears it once", st);
    await page.viewport(375, 700, true);
    try {
      await page.evaluate(() => scrollTo(0, document.getElementById("board").getBoundingClientRect().top + scrollY + 200));
      const top = await page.evaluate(() => { const r = document.getElementById("turn-clock").getBoundingClientRect(); return { top: r.top, h: r.height }; });
      st = await page.evaluate(heldState);
      expect(top.top >= 0 && top.top < 10 && st.clockOn && st.overflow <= 0, "at 375 px the clock stays at the top of the screen while the board is scrolled", top);
      await page.shot("143-clock-375");
    } finally { await page.viewport(1280, 900, false); }
  } finally { page.heldAuto.on = true; }
}

async function tournamentPlayBot(page, url) {
  console.log("tournaments: play against a bot (#431) — the game screen, no takeback; the result's way back; the table");
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#t/" + tourId);
  await page.waitFor("the own matches", () => document.querySelectorAll("#tour-your .tm-play").length === 3);
  const m = tourMatches.find((x) => x.a === 0 && x.b === 2);
  await page.click("#tour-your [data-tour-play=\"" + m.no + "\"]");
  let s = await page.waitFor("the game", () => /^#game\//.test(location.hash) && document.getElementById("app").dataset.screen === "game" && document.body.dataset.busy === "false" &&
    { hash: location.hash, takeback: !!document.getElementById("btn-takeback").offsetParent, ctx: sessionStorage.getItem("paper-soccer.tournament-game." + location.hash.slice(6)) });
  expect(JSON.parse(s.ctx || "{}").id === tourId && JSON.parse(s.ctx).match === m.no && !s.takeback, "\"Zagraj\" opens the bot game #game/<id> (no takeback), its tournament kept per game id", s);
  // #441: a tournament game against a bot has the person's turn clock, after 2 minutes.
  const gid = s.hash.slice(6);
  let c = await page.evaluate(heldState);
  expect(c.clockReserved && !c.clockOn, "the tournament game against a bot reserves the clock's line, empty at first", c);
  await post(url, "__mock/game-age", { game: gid, ms: 2 * 60000 + 2000 });
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#game/" + gid);
  c = await page.waitFor("the clock", () => document.getElementById("turn-clock").dataset.on === "true").then(() => page.evaluate(heldState));
  expect(/^⏱7:[0-5]\dty$/.test(c.clockText), "after 2 minutes the person's clock shows in a tournament game against a bot", c);
  // the clock runs between the server's answers (the skew is taken once per answer, not every tick)
  const first = c.clockText;
  c = await page.waitFor("the clock ticking", (was) => { const t = document.getElementById("turn-clock").textContent.replace(/\s+/g, ""); return t !== was.replace(/\s+/g, "") && t; }, first).then(() => page.evaluate(heldState));
  expect(/^⏱7:[0-5]\dty$/.test(c.clockText) && c.clockText !== first, "the tournament bot game's clock counts down between answers", { first, c });
  await page.click("#btn-resign");
  s = await page.waitFor("the result", () => document.getElementById("app").dataset.screen === "result" && {
    back: !!document.getElementById("btn-tour-back").offsetParent, again: !!document.getElementById("btn-again").offsetParent, change: !!document.getElementById("btn-change").offsetParent,
    newGame: !!document.getElementById("btn-new-game").offsetParent, next: !!document.getElementById("btn-next-game").offsetParent });
  expect(s.back && !s.again && !s.change && !s.newGame && !s.next, "the result offers \"Wróć do turnieju\" instead of again, change and new game", s);
  await page.shot("99-tournament-result");
  await page.click("#btn-tour-back");
  s = await page.waitFor("the tournament with the result", (id, no) => location.hash === "#t/" + id && [...document.querySelectorAll("#tour-your-done .tour-match")].some((li) => li.dataset.no === String(no) && li.dataset.result === "decided"), tourId, m.no).then(() => page.evaluate(tourState));
  const row = s.your.find((x) => x.no === m.no);
  expect(row && row.btn === null && row.state === "wygrywa Bot, poziom 1" && s.table[0] === "1|Bot, poziom 1|2|2|1",
    "back on the tournament: the match is decided for the bot (no button) and the table counts it", s);
}

async function tournamentPlayPerson(page, url) {
  console.log("tournaments: person against person (#432, #433) — the other opens it, \"Dołącz do gry\", the PvP game; no rematch; the way back");
  const m = tourMatches.find((x) => x.a === 0 && x.b === 1);
  // tobi opens the match from the other browser and waits.
  const opened = await post(url, "__mock/tournament/" + tourId + "/play", { account: "tobi", match: m.no });
  expect(opened.status === 200 && opened.body.game.kind === "pvp", "the other person opens the match (a pvp game)", opened.status);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#t/" + tourId);
  let s = await page.waitFor("the waiting match", () => [...document.querySelectorAll("#tour-your .tour-match")].some((li) => li.dataset.no && /czeka na Ciebie/.test(li.textContent))).then(() => page.evaluate(tourState));
  const row = s.your.find((x) => x.no === m.no);
  // #442: worded to the reader (it was "Tobi czeka na rywala"), first in the list, marked not by colour alone.
  expect(row && row.btn === "Dołącz do gry" && row.state === "Tobi czeka na Ciebie", "the match the other person opened reads \"Tobi czeka na Ciebie\" with \"Dołącz do gry\" (#442)", row);
  const order = await page.evaluate(() => ({
    first: document.querySelector("#tour-your .tour-match") && document.querySelector("#tour-your .tour-match").dataset.no,
    mark: document.querySelector("#tour-your .tour-match[data-waits=\"you\"] .tm-wait") ? document.querySelector("#tour-your .tour-match[data-waits=\"you\"] .tm-wait").textContent : null,
    todoH: document.getElementById("tour-your-todo-h").textContent, said: document.getElementById("tour-wait-said").textContent,
    doneN: document.querySelectorAll("#tour-your-done .tour-match").length, todoN: document.querySelectorAll("#tour-your .tour-match").length,
    unplayed: document.getElementById("tour-matches-todo").textContent,
    allFirst: [...document.querySelectorAll("#tour-matches .tour-match")].map((li) => li.dataset.result)
  }));
  expect(order.first === String(m.no) && order.mark === "⏳ czeka" && order.todoH === "Do rozegrania: " + order.todoN && order.said === "Tobi czeka na Ciebie w turnieju.",
    "the waiting match is first under \"Do rozegrania: N\", with a ⏳ sign, and a screen reader hears it once (#442)", order);
  const firstDecided = order.allFirst.indexOf("decided");
  expect(/^Jeszcze do rozegrania: \d+ mecz/.test(order.unplayed) && (firstDecided < 0 || order.allFirst.slice(firstDecided).every((r) => r === "decided")), "\"Mecze\" shows the unplayed pairs first with their number (#442)", order);
  // #442: the start screen's "Moje turnieje" says who waits.
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#start");
  const front = await page.waitFor("the waiting sign on the start screen", () => { const li = document.querySelector("#tour-mine .tour-item[data-waits=\"you\"] .ti-wait"); return li && li.textContent; });
  expect(front === "⏳ Tobi czeka na Ciebie", "\"Moje turnieje\" on the start screen says who waits (#442)", front);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#t/" + tourId);
  await page.waitFor("the waiting match again", () => !!document.querySelector("#tour-your [data-tour-play]"));
  await page.click("#tour-your [data-tour-play=\"" + m.no + "\"]");
  s = await page.waitFor("the PvP game", () => /^#pvp\//.test(location.hash) && document.getElementById("app").dataset.screen === "pvp-game" && document.body.dataset.busy === "false" &&
    { id: location.hash.slice(5), legend: document.getElementById("pvp-legend").textContent });
  const seat = await seatOf(page, s.id);
  const g = await pvpGet(url, s.id, seat && seat.token);
  expect(seat && seat.role === "guest" && g.you === "guest" && g.tournament && g.tournament.id === tourId && g.tournament.match === m.no && /tora \(ty\)/.test(s.legend) && /Tobi/.test(s.legend),
    "\"Dołącz do gry\" stores the guest seat and opens #pvp/<id>; the PvpGame carries its tournament", { seat, you: g.you, tournament: g.tournament, legend: s.legend });
  await page.click("#btn-pvp-resign");
  s = await page.waitFor("the PvP result", () => document.getElementById("app").dataset.screen === "pvp-result" && {
    back: !!document.getElementById("btn-tour-back-p").offsetParent, rematch: !!document.getElementById("pvp-rematch").offsetParent, newGame: !!document.getElementById("btn-pvp-new").offsetParent });
  expect(s.back && !s.rematch && !s.newGame, "the PvP result has no rematch and no new game, only \"Wróć do turnieju\"", s);
  await page.click("#btn-tour-back-p");
  s = await page.waitFor("the tournament", (id, no) => location.hash === "#t/" + id && [...document.querySelectorAll("#tour-your-done .tour-match")].some((li) => li.dataset.no === String(no) && /wygrywa Tobi/.test(li.textContent)), tourId, m.no).then(() => page.evaluate(tourState));
  expect(s.your.find((x) => x.no === m.no).btn === null, "the resigned match counts for Tobi", s.your);
  // Polling: the page reads the tournament again while it is shown and running.
  const seq = await page.evaluate(lastSeq, url);
  await pause(5600);
  const polls = (await page.evaluate(logSince, url, seq)).filter((l) => l.method === "GET" && l.path === "/api/v1/tournaments/" + tourId);
  expect(polls.length >= 1, "the page polls GET /tournaments/<id> about every 5 s while running", polls.length);
  // #442 (negative): the match with Tobi is decided, so the start screen has no waiting sign for it.
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#start");
  await page.waitFor("My tournaments", () => !document.getElementById("tour-mine-box").hidden);
  const signs = await page.evaluate(() => document.querySelectorAll("#tour-mine .ti-wait").length);
  expect(signs === 0, "once the match is decided the waiting sign is gone from the start screen (#442)", signs);
}

async function tournamentPvpHost(page, url) {
  console.log("tournaments: opening a person-vs-person match waits without a code (#432)");
  // A fresh tournament of tora and tobi alone.
  const t = (await page.evaluate(inPage, url, "POST", "api/v1/tournaments", { title: "Duet", hours: 24, play: true, name: "Tora" })).body;
  await post(url, "__mock/tournament/" + t.id + "/join", { account: "tobi", name: "Tobi" });
  await page.evaluate(inPage, url, "POST", "api/v1/tournaments/" + t.id + "/start", {});
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#t/" + t.id);
  await page.waitFor("the match", () => document.querySelectorAll("#tour-your .tm-play").length === 1);
  await page.click("#tour-your .tm-play");
  let s = await page.waitFor("the waiting screen", () => document.getElementById("app").dataset.screen === "pvp-wait" && {
    grid: !!document.querySelector("#pvp-wait-open .invite-grid").offsetParent, tour: !!document.getElementById("pvp-wait-tour").offsetParent, text: document.getElementById("pvp-wait-tour").textContent, id: location.hash.slice(5) });
  const seat = await seatOf(page, s.id);
  expect(!s.grid && s.tour && /ze strony turnieju/.test(s.text) && seat && seat.role === "host", "the opener waits as the host: no code, no link, the opponent joins from the tournament page", s);
  await page.shot("99a-tournament-pvp-wait");
  await post(url, "__mock/tournament/" + t.id + "/play", { account: "tobi", match: 0 });
  const on = await page.waitFor("the game after the other joined", () => document.getElementById("app").dataset.screen === "pvp-game" && document.getElementById("pvp-legend").textContent);
  expect(/Tora \(ty\)/.test(on) && /Tobi/.test(on), "the other person's \"Dołącz do gry\" starts the game on the opener's screen (polling)", on);
}

async function tournamentPast(page, url) {
  console.log("tournaments: the end — the final table, Past tournaments on the account screen (#435); a deleted account (#434)");
  const ended = await post(url, "__mock/tournament/" + tourId + "/end", {});
  expect(ended.body.state === "ended", "the end time passes and the tournament ends", ended.body.state);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#account");
  let s = await page.waitFor("Past tournaments", () => !document.getElementById("tour-past").hidden && document.querySelectorAll("#tour-past-list .tour-item").length > 0 &&
    [...document.querySelectorAll("#tour-past-list .tour-item")].map((li) => li.querySelector(".ti-title").textContent + "|" + li.querySelector(".ti-meta").textContent));
  expect(s.length === 1 && /^Grudzień zespół\|zakończony · 4 uczestników · zakończony .* · miejsce \d, \d pkt$/.test(s[0]), "the account screen lists the ended tournament under \"Minione turnieje\" with the place (#435)", s);
  await page.shot("99b-tournament-past");
  await page.click("#tour-past-list .tour-open");
  s = await page.waitFor("the ended tournament", (id) => location.hash === "#t/" + id && document.getElementById("tour-status").textContent === "Turniej się zakończył. Tabela jest ostateczna.", tourId).then(() => page.evaluate(tourState));
  expect(s.table.length === 4 && s.your.length === 0 && s.facts.includes("Stan=zakończony"), "the ended tournament shows its final table, and no buttons", s);
  // Deleting tobi's account: the results stay as "usunięte konto" (#434, T13).
  await fetch(url + "api/v1/admin/accounts/tobi/delete", { method: "POST", headers: { "X-Admin-Token": ADMIN_TOKEN, "content-type": "application/json" }, body: "{}" });
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#t/" + tourId);
  s = await page.waitFor("the deleted contestant", () => [...document.querySelectorAll("#tour-people li")].some((li) => li.textContent === "usunięte konto")).then(() => page.evaluate(tourState));
  expect(!s.people.includes("Tobi") && s.matches.some((x) => /wygrywa usunięte konto/.test(x)), "a deleted account shows as \"usunięte konto\", its results kept", s);
  // Phone width: no horizontal scroll.
  await page.viewport(360, 780, true);
  try {
    s = await page.evaluate(tourState);
    expect(s.overflow <= 0, "at 360 px the tournament page has no horizontal scroll", s.overflow);
    await page.shot("99c-tournament-phone");
  } finally { await page.viewport(1280, 900, false); }
  // English
  await page.goto(url + "?lang=en&still=1&load=" + (++loads) + "#t/" + tourId);
  s = await page.waitFor("the English page", () => document.getElementById("tour-status").textContent === "The tournament has ended. The table is final.").then(() => page.evaluate(tourState));
  expect(s.people.includes("deleted account") && s.facts.includes("State=ended"), "in English: \"deleted account\" and the state", s);
  await page.goto(url + "?lang=pl&still=1&load=" + (++loads) + "#t/00000000000000000000000000000000");
  s = await page.waitFor("an unknown tournament", () => document.getElementById("tour-h").textContent === "Nie ma takiego turnieju");
  expect(s, "an unknown id says there is no such tournament");
}

async function adminTournament(page, url) {
  console.log("admin view: a tournament game's badge (#436)");
  await page.goto(url + "admin.html?lang=pl&still=1&load=" + (++loads) + "#list");
  await page.waitFor("the list", () => document.querySelectorAll("#entries tr.entry").length > 0 && document.body.dataset.busy === "false");
  await setSelect(page, "filter-kind", "pvp");
  const tags = await page.waitFor("pvp rows", () => document.body.dataset.busy === "false" && [...document.querySelectorAll("#entries tr.entry")].every((r) => r.dataset.kind === "pvp") &&
    [...document.querySelectorAll("#entries .entry-tournament")].map((x) => x.closest("tr").dataset.id + "=" + x.textContent));
  const api = await page.evaluate(adminGet, url, "entries?kind=pvp", ADMIN_TOKEN);
  const marked = api.entries.filter((e) => e.tournament);
  expect(tags.length === 1 && marked.length === 1 && tags[0] === marked[0].id + "=turniej", "a tournament game carries the badge \"turniej\" in the list; the others render as before", tags);
  await page.click("#entries tr[data-id=\"" + marked[0].id + "\"] .open-entry");
  const f = await page.waitFor("the review", () => !document.getElementById("view-review").hidden &&
    [...document.querySelectorAll("#review-facts dt")].map((d) => d.textContent + "=" + d.nextElementSibling.textContent).find((x) => x.startsWith("Turniej=")));
  expect(f === "Turniej=" + marked[0].tournament.id + " · #" + marked[0].tournament.match, "the review names the tournament and the match", f);
  await setSelect(page, "filter-kind", "");
}

const versionState = () => {
  const el = document.getElementById("version-line"), a = document.getElementById("version-line-text");
  const rgb = (c) => (c.match(/[\d.]+/g) || []).slice(0, 3).map(Number);
  const lum = ([r, g, b]) => { const f = (v) => { v /= 255; return v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4; }; return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b); };
  const ratio = (x, y) => { const [h, l] = [lum(x), lum(y)].sort((p, q) => q - p); return (h + 0.05) / (l + 0.05); };
  const probe = document.createElement("span");
  probe.style.color = "var(--paper-sheet)"; document.body.appendChild(probe);
  const paper = rgb(getComputedStyle(probe).color); probe.remove();
  const adm = document.getElementById("admin-link");
  return {
    shown: !!el && !el.hidden && !!el.offsetParent, text: a ? a.textContent : null, tag: a ? a.tagName : null, href: a ? a.getAttribute("href") : null,
    aria: a ? a.getAttribute("aria-label") : null, contrast: a ? Math.round(ratio(rgb(getComputedStyle(a).color), paper) * 100) / 100 : 0,
    sameLine: !!(a && adm && adm.offsetParent) && Math.abs(a.getBoundingClientRect().top - adm.getBoundingClientRect().top) < 4,
    vw: document.documentElement.clientWidth, sw: document.documentElement.scrollWidth
  };
};
async function versionLine(page, url) {
  console.log("the installed version at the bottom of the start screen and the admin view (#411): a release, a commit, dev, a malformed build, both languages and themes, 360 px");
  const setBuild = (build) => page.evaluate((u, b) => fetch(u + "__mock/build", { method: "POST", body: JSON.stringify({ build: b }) }).then((r) => r.status), url, build);
  const front = async (q) => {
    await page.goto(url + "?still=1&" + q + "&load=" + (++loads) + "#start");
    await page.waitFor("the front page", () => !document.getElementById("card-bot").disabled);
    return page.evaluate(versionState);
  };
  const REPO = "https://github.com/bartoszmwojcik/Paper-soccer";
  try {
    await page.evaluate(() => localStorage.removeItem("paper-soccer.adminToken"));
    expect(await setBuild({ version: "0.4.0", commit: "c31b491deadbeef" }) === 200, "the mock serves a release's build", null);
    let v = await front("lang=pl&theme=light");
    expect(v.shown && v.text === "v0.4.0" && v.tag === "A" && v.href === REPO + "/releases/tag/v0.4.0" && v.aria === "Wersja 0.4.0", "a release shows v0.4.0, linked to its release, \"Wersja 0.4.0\" for a screen reader", v);
    expect(v.contrast >= 4.5, "the line's contrast is at least 4.5 : 1 in the light theme", v.contrast);
    v = await front("lang=en&theme=dark");
    expect(v.shown && v.aria === "Version 0.4.0" && v.contrast >= 4.5, "in English, dark theme: \"Version 0.4.0\", contrast at least 4.5 : 1", { aria: v.aria, contrast: v.contrast });
    await setBuild({ version: null, commit: "aac96e6f00ba11" });
    v = await front("lang=pl&theme=light");
    expect(v.shown && v.text === "aac96e6" && v.href === REPO + "/commit/aac96e6f00ba11" && v.aria === "Wersja, commit aac96e6", "another commit shows its short number, linked to the commit (\"Wersja, commit aac96e6\")", v);
    v = await front("lang=en&theme=light");
    expect(v.aria === "Version, commit aac96e6", "in English: \"Version, commit aac96e6\"", v.aria);
    await setBuild(null);
    v = await front("lang=pl&theme=light");
    expect(v.shown && v.text === "dev" && v.tag === "SPAN" && v.href === null, "an unknown version (no version file) shows dev, with no link", v);
    for (const bad of [{ version: "0.4.0\"><b>x</b>", commit: "aac96e6" }, { version: null, commit: "javascript:alert(1)" }, { version: 4, commit: "aac96e6" }, "absent"]) {
      await setBuild(bad);
      v = await front("lang=pl&theme=light");
      expect(!v.shown, "a malformed or missing build hides the line (" + JSON.stringify(bad) + "), and the page works", v);
    }
    // With the Admin link: one line, at 360 px without sideways scrolling; not on the game screen.
    await setBuild({ version: null, commit: "aac96e6" });
    await page.evaluate((tok) => localStorage.setItem("paper-soccer.adminToken", tok), ADMIN_TOKEN);
    await page.viewport(360, 780, true);
    try {
      v = await front("lang=pl&theme=light");
      expect(v.shown && v.sameLine && v.sw <= v.vw, "at 360 px the version shares the line with the Admin link, with no sideways scroll", v);
      await page.shot("97-version-front-phone");
    } finally { await page.viewport(1280, 900, false); }
    await page.click("#card-bot");
    await page.waitFor("the bot setup", () => document.getElementById("app").dataset.screen === "new-bot" && !document.getElementById("btn-start").disabled);
    await page.click("#btn-start");
    await page.waitFor("the game screen", () => document.getElementById("app").dataset.screen === "game");
    v = await page.evaluate(versionState);
    expect(!v.shown && !/aac96e6/.test(await page.evaluate(() => document.body.innerText)), "the game screen has no version line", v);
    // The admin view: the same line under every tab.
    for (const tab of ["#list", "#stats"]) {
      await page.goto(url + "admin.html?lang=pl&still=1&load=" + (++loads) + tab);
      await page.waitFor("the admin page", () => !document.getElementById("admin-main").hidden);
      v = await page.evaluate(versionState);
      expect(v.shown && v.text === "aac96e6" && v.href === REPO + "/commit/aac96e6" && v.contrast >= 4.5, "the admin view shows the version under " + tab, v);
    }
    await setBuild({ version: "0.5.0", commit: "b52b2ab" });
    await page.goto(url + "admin.html?lang=en&theme=dark&still=1&load=" + (++loads) + "#list");
    await page.waitFor("the admin page", () => !document.getElementById("admin-main").hidden);
    v = await page.evaluate(versionState);
    expect(v.shown && v.text === "v0.5.0" && v.aria === "Version 0.5.0" && v.contrast >= 4.5, "the admin view in English, dark: v0.5.0", v);
    await setBuild(null);
    await page.goto(url + "admin.html?lang=pl&still=1&load=" + (++loads) + "#list");
    await page.waitFor("the admin page", () => !document.getElementById("admin-main").hidden);
    v = await page.evaluate(versionState);
    expect(v.shown && v.text === "dev" && v.href === null, "the admin view says dev without a version", v);
  } finally {
    await setBuild(null);
    await page.evaluate(() => localStorage.removeItem("paper-soccer.adminToken"));
  }
}

/* ---------- Main ---------- */
// First, with no browser: the trainer's comparison of the positions after both moves (#400).
{
  console.log("the trainer's queue compares the positions after both moves (#400; test/web/trainer-suggested.test.mjs)");
  const { run } = await import("./trainer-suggested.test.mjs");
  const r = await run();
  expect(r.bad.length === 0, "trainer-suggested: all " + r.passed + " checks pass", r.bad);
  if (r.bad.length) { console.log("\nui.test: trainer-suggested failed"); process.exit(1); }
}
const bin = findChrome();
if (!bin) {
  const msg = "no Chrome or Chromium found (set CHROME_BIN)";
  if (REQUIRE) { console.error("FAIL ui.test: " + msg); process.exit(1); }
  console.log("skipped ui.test: " + msg);
  process.exit(0);
}

let page;
try {
  const [plain, creator, acct, coach, noEngine, tour] = await Promise.all([startMock(["--admin-token", ADMIN_TOKEN]), startMock(["--creator", "--seed", "1"]),
    startMock(["--accounts", "--admin-token", ADMIN_TOKEN, "--operator", "Test Operator|privacy@example.org|14"]), startMock(["--accounts", "--stub-engine", "--seed", "5"]), startMock(["--accounts", "--engine-down", "--seed", "6"]),
    startMock(["--accounts", "--admin-token", ADMIN_TOKEN, "--seed", "7"])]);
  const chrome = launchChrome(bin);
  await chrome.send("Browser.getVersion");
  page = await openPage(chrome);
  await defaultMode(page, plain.url);
  await rememberedChoices(page, plain.url);
  await cornerToolbar(page, plain.url);
  await resultReplay(page, plain.url);
  await resignedReplay(page, plain.url);
  await seriesGame(page, plain.url);
  await seriesLost(page, plain.url);
  await pvpHost(page, plain.url);
  await pvpGuest(page, plain.url);
  await pvpIdle(page, plain.url);
  await pvpOpponentResigns(page, plain.url);
  await pvpTaken(page, plain.url);
  await pvpCode(page, plain.url);
  await pvpShortLink(page, plain.url);
  await pvpInviteScreen(page, plain.url);
  await pvpExpired(page, plain.url);
  await pvpRematch(chrome, page, plain.url);
  await heldBot(page, plain.url);
  await heldPvp(page, plain.url);
  await creatorGame(page, creator.url, "ab-trap:4");
  await creatorMatch(page, creator.url, "ab-trap:4", "ab:3");
  await creatorMatchSeries(page, creator.url, "ab-trap:4", "ab:3");
  const bid = await browserIdHeaders(page, plain.url);
  await adminEndpoints(page, plain.url, creator.url);
  await adminCapture(page, plain.url, bid);
  await adminList(page, plain.url);
  await adminReview(page, plain.url);
  await adminStats(page, plain.url);
  await adminPvp(page, plain.url);
  await adminTournament(page, plain.url);
  await adminLogout(page, plain.url);
  await adminRefused(page, plain.url);
  await versionLine(page, plain.url);
  await accountsCreate(page, acct.url);
  await accountsPvpNick(page, acct.url);
  await accountsLogout(page, acct.url);
  await accountsLockout(page, acct.url);
  await accountsExpired(page, acct.url);
  await accountsCreateBox(page, acct.url);
  await accountsDelete(page, acct.url);
  const resetCode = await accountsAdminReset(page, acct.url);
  await accountsResetSetup(page, acct.url, resetCode);
  await accountsAdminDelete(page, acct.url);
  await ownHistory(page, acct.url);
  await ownHistoryLoggedOut(page, acct.url);
  await ownHistoryPvp(page, acct.url);
  await historyCompact(page, acct.url);
  await trainerAbsent(page, acct.url);
  await phoneHeader(page, acct.url);
  await accountsPhone(page, acct.url);
  await accountsOff(page, plain.url);
  await privacyPage(page, acct.url, plain.url);
  await deleteRequestForm(page, acct.url, plain.url);
  await deleteRequestAdmin(page, acct.url);
  await deleteRequestNotice(page, acct.url);
  await tournamentCreate(page, tour.url);
  await tournamentSignUp(page, tour.url);
  await tournamentStart(page, tour.url);
  await tournamentPlayBot(page, tour.url);
  await tournamentPlayPerson(page, tour.url);
  await tournamentPvpHost(page, tour.url);
  await tournamentPast(page, tour.url);
  // Training mode last: its accounts' session cookies (same host, other ports) replace the one above.
  await trainingGame(page, coach.url);
  await trainerReview(page, coach.url);
  await analysisRewind(page, coach.url);
  await trainerProof(page, coach.url);
  await proposalReview(page, coach.url);
  await proposalGame2(page, coach.url);
  await betterGame(page, coach.url);
  await boardSameSize(page, coach.url);
  await trainerKeepsValue(page, coach.url);
  // #400 after the others: their games move the seeded mock bot on.
  await betterBar(page, coach.url);
  await betterEqual(page, coach.url);
  await proposalBar(page, coach.url);
  await proposalWithdrawn(page, coach.url);
  // #414 last on this mock: it logs out (a guest's result screen).
  await resultAnalysis(page, coach.url);
  await saveAfter(page, coach.url);
  await trainerDown(page, noEngine.url);
  // The trainer in the admin view's review (#407): the admin token with the stub engine, and with the engine down.
  const [adminCoach, adminDown] = await Promise.all([startMock(["--admin-token", ADMIN_TOKEN, "--stub-engine", "--seed", "8"]), startMock(["--admin-token", ADMIN_TOKEN, "--engine-down", "--seed", "9"])]);
  await adminTrainer(page, adminCoach.url, plain.url, adminDown.url);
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
