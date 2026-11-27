#!/usr/bin/env node
// check-ds.mjs — source checks of the notebook design system.
// Run: node .ai/prototypes/design-system/check-ds.mjs   (exit 0 = all passed)
import assert from "node:assert";
import { readFileSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const require = createRequire(import.meta.url);
const Rules = require("./rules.js");
const { Game } = require("./game.js");
const STR = require("./strings.js");
const sample = require("../notebook-look/game.js");
const tokens = JSON.parse(readFileSync(join(here, "tokens.json"), "utf8")).tokens;
const read = (f) => readFileSync(join(here, f), "utf8");

const results = [];
function check(name, fn) {
  try { fn(); results.push("ok   " + name); }
  catch (e) { results.push("FAIL " + name + ": " + e.message); process.exitCode = 1; }
}

// ---- Tokens ----
check("tokens.css is generated from tokens.json and up to date", () => {
  execFileSync(process.execPath, [join(here, "build-tokens.mjs"), "--check"], { stdio: "pipe" });
});

check("pens differ by width: blue thick, red thin, ratio ≥ 2.5", () => {
  const b = parseFloat(tokens["stroke-pen-blue"].value), r = parseFloat(tokens["stroke-pen-red"].value);
  assert.ok(b / r >= 2.5, `blue ${b} / red ${r} = ${(b / r).toFixed(2)}`);
  const ub = parseFloat(tokens["underline-pen-blue"].value), ur = parseFloat(tokens["underline-pen-red"].value);
  assert.ok(ub > ur, "text underline must follow the same thick/thin rule");
});

check("no double pen line is left anywhere (retired 2026-11-27)", () => {
  for (const f of ["ds.css", "board.js", "app.js", "strings.js", "index.html", "app.html"]) {
    const src = read(f);
    assert.ok(!/underline double|text-decoration-style:\s*double/i.test(src), f + " uses a double underline");
    assert.ok(!/podwójn|double line/i.test(src.replace(/Don't<\/strong>: draw a double line \(retired[^)]*\)/, "")), f + " mentions a double line");
  }
});

function rgb(v) {
  let m = /^#([0-9a-f]{6})$/i.exec(v);
  if (m) return [0, 2, 4].map((i) => parseInt(m[1].slice(i, i + 2), 16));
  m = /^rgba?\(([^)]+)\)$/i.exec(v);
  return m[1].split(",").slice(0, 3).map(Number);
}
function lum(c) {
  const v = c.map((x) => { x /= 255; return x <= 0.03928 ? x / 12.92 : ((x + 0.055) / 1.055) ** 2.4; });
  return 0.2126 * v[0] + 0.7152 * v[1] + 0.0722 * v[2];
}
const contrast = (a, b) => { const x = lum(rgb(a)), y = lum(rgb(b)); return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05); };

for (const theme of ["light", "dark"]) {
  check(`contrast on the paper, ${theme === "dark" ? "night" : "light"} theme`, () => {
    const paper = tokens.paper[theme];
    const need = { ink: 4.5, "ink-soft": 4.5, "pen-blue": 3, "pen-red": 3, "warn-ink": 3 };
    for (const [k, min] of Object.entries(need)) {
      const c = contrast(tokens[k][theme], paper);
      assert.ok(c >= min, `${k} ${c.toFixed(2)} < ${min}`);
    }
    assert.ok(contrast(tokens["sticky-ink"].value, tokens.sticky[theme]) >= 4.5, "text on the sticky note");
    assert.ok(contrast(tokens["margin-line"][theme], paper) < contrast(tokens["pen-red"][theme], paper), "margin line must be paler than the red pen");
  });
}

// ---- Rules model ----
check("the notebook-look sample game replays on the 10×8 board", () => {
  const R = Rules.create({ W: 8, L: 10 });
  const r = R.replay(sample.moves);
  assert.strictEqual(r.passes.length, 35);
  assert.strictEqual(r.nextPlayer, 0);
});

check("rules reject illegal play and place goals on both sizes (R02, R03, R05)", () => {
  const R = Rules.create({ W: 8, L: 10 });
  assert.throws(() => R.replay([[[4, 4]], [[4, 5]]]), /used/);
  assert.throws(() => R.replay([[[4, 4], [4, 3]]]), /free point/);
  const st = R.newState(); st.ball = [2, 0];
  assert.ok(R.legalPass(st, [3, -1]), "into the goal from outside the goal mouth");
  const R8 = Rules.create({ W: 8, L: 8 });
  assert.deepStrictEqual(R8.START, [4, 4]);
  assert.strictEqual(R8.goalOf([4, -1]), "top");
  assert.strictEqual(R8.goalOf([5, 9]), "bottom");
  assert.strictEqual(R8.goalOf([6, 9]), null);
});

// ---- Game model behind the screens ----
for (const L of [10, 8]) {
  check(`every result state is reachable on 8×${L}`, () => {
    for (const kind of ["goal", "bot-goal", "own-goal", "stuck", "bot-stuck"]) {
      const g = Game.findOutcome(kind, 8, L, 400, 30);
      assert.ok(g && g.result, kind + " not found");
      const r = g.result;
      if (kind === "goal") assert.ok(r.kind === "goal" && r.winner === 0);
      if (kind === "bot-goal") assert.ok(r.kind === "goal" && r.winner === 1);
      if (kind === "own-goal") assert.ok(r.kind === "own-goal" && r.winner === 1);
      if (kind === "stuck") assert.ok(r.kind === "stuck" && r.player === 0 && g.targets().length === 0);
      if (kind === "bot-stuck") assert.ok(r.kind === "stuck" && r.player === 1);
      const copy = Game.fromPasses(g);
      assert.deepStrictEqual(copy.result, g.result, "copy must end the same way");
    }
  });
}

check("a bounce keeps the turn; undo returns to the start of the human move", () => {
  const g = Game.fromMoves({ W: 8, L: 10, human: 0, seed: 1 }, sample.moves);
  assert.strictEqual(g.player, 0);
  const before = g.passes.length;
  const to = g.targets()[0];
  const res = g.pass(to);
  assert.ok(res.ok);
  if (res.bounce) assert.strictEqual(g.player, 0, "bounce must keep the turn (R03)");
  assert.ok(g.undo());
  assert.strictEqual(g.passes.length <= before, true);
  assert.strictEqual(g.player, 0);
  g.resign();
  assert.strictEqual(g.result.kind, "resign");
  assert.strictEqual(g.result.winner, 1);
});

// ---- Strings ----
check("Polish and English have the same keys", () => {
  const walk = (o, p = "") => Object.keys(o).flatMap((k) => (o[k] && typeof o[k] === "object" && !Array.isArray(o[k]) ? walk(o[k], p + k + ".") : [p + k])).sort();
  assert.deepStrictEqual(walk(STR.pl), walk(STR.en));
});

check("Polish addresses the player without gender-marked past tense", () => {
  const texts = JSON.stringify(STR.pl) + [STR.pl.youPlayed(2, 1), STR.pl.lastMove("Bot", 2, 1)].join(" ");
  const gendered = /\p{L}+(łeś|łaś|łem|łam)(?!\p{L})/gu;
  assert.ok("Zagrałeś ruch".match(gendered), "self-test: the pattern must catch a gendered verb");
  const hits = texts.match(gendered);
  assert.ok(!hits, "found: " + (hits || []).join(", "));
});

console.log(results.join("\n"));
