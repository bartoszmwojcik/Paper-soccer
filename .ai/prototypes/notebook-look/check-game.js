#!/usr/bin/env node
/* check-game.js — replays the prototype's hard-coded game against the house
 * rules (R02, R03, R05) and checks that it shows what the brief asks for.
 * Run: node .ai/prototypes/notebook-look/check-game.js
 * Exit code 0 = every check passed.
 */
"use strict";
var assert = require("assert");
var R = require("./rules.js");
var game = require("./game.js");

var checks = [];
function check(name, fn) {
  try { fn(); checks.push("ok   " + name); }
  catch (e) { checks.push("FAIL " + name + ": " + e.message); process.exitCode = 1; }
}

var result;
check("the game replays under R02/R03 without a broken rule", function () {
  result = R.replay(game.moves);
});

check("the rule replay rejects an illegal game (self-test)", function () {
  assert.throws(function () { R.replay([[[4, 4]], [[4, 5]]]); }, /already used/);
  assert.throws(function () { R.replay([[[4, 4], [4, 3]]]); }, /free point/);
  assert.throws(function () { R.replay([[[5, 5]], [[5, 4]], [[4, 5]]]); }, /occupied point/);
  var st = R.newState(); st.ball = [2, 0];
  assert.ok(R.legalPass(st, [3, -1]), "a pass into the goal from outside the goal mouth must be illegal");
});

if (result) {
  var passes = result.passes;
  check("about 30 passes (28 to 36)", function () {
    assert.ok(passes.length >= 28 && passes.length <= 36, "got " + passes.length);
  });
  check("at least one bounce off an earlier line", function () {
    assert.ok(passes.some(function (p) { return p.bounce && !p.side; }));
  });
  check("at least one bounce off a board side", function () {
    assert.ok(passes.some(function (p) { return p.side && p.to[1] > 1 && p.to[1] < R.L - 1; }));
  });
  check("at least one bounce near a corner", function () {
    assert.ok(passes.some(function (p) {
      return p.side && (p.to[0] <= 1 || p.to[0] >= R.W - 1) && (p.to[1] <= 1 || p.to[1] >= R.L - 1);
    }));
  });
  check("both pens play", function () {
    assert.ok(passes.some(function (p) { return p.player === 0; }));
    assert.ok(passes.some(function (p) { return p.player === 1; }));
  });
  check("the game is still running: no goal, and the next player can pass", function () {
    assert.ok(!passes.some(function (p) { return R.isGoalPoint(p.to); }));
    assert.ok(R.legalPasses(result.state).length > 0);
  });
  check("the goal-mouth edge case (Q07) is never touched", function () {
    assert.ok(!passes.some(function (p) {
      return (p.to[1] === 0 || p.to[1] === R.L) && p.to[0] >= R.GOAL_LO && p.to[0] <= R.GOAL_HI;
    }));
  });
}

console.log(checks.join("\n"));
