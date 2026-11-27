/* rules.js — a tiny replay of the house rules, just enough to keep the
 * prototype's hard-coded game honest. It is NOT the engine: the real rules
 * engine will be Haskell (AGENTS.md). Loaded as a classic script in the page
 * (window.PaperSoccerRules) and with require() by check-game.js.
 *
 * Coordinates: x = 0..8 across the 8-square width, y = 0..10 along the
 * 10-square length (R05), y = 0 is the top goal line. Goal points sit outside
 * the field: (3..5, -1) on top and (3..5, 11) at the bottom. The ball starts at
 * the centre (4, 5) (R01).
 */
(function (root) {
  "use strict";

  var W = 8, L = 10, GOAL_LO = 3, GOAL_HI = 5;
  var START = [4, 5];

  function key(p) { return p[0] + "," + p[1]; }
  function segKey(a, b) {
    var ka = key(a), kb = key(b);
    return ka < kb ? ka + "|" + kb : kb + "|" + ka;
  }
  function isGoalPoint(p) {
    return (p[1] === -1 || p[1] === L + 1) && p[0] >= GOAL_LO && p[0] <= GOAL_HI;
  }
  function onField(p) { return p[0] >= 0 && p[0] <= W && p[1] >= 0 && p[1] <= L; }
  function onBorder(p) {
    return onField(p) && (p[0] === 0 || p[0] === W || p[1] === 0 || p[1] === L);
  }
  // R02: a segment along a board side counts as used. The goal-mouth part of
  // the goal line is treated the same way here; that edge case is open (Q07)
  // and the prototype's game never touches it.
  function isSideSegment(a, b) {
    if (a[0] === b[0] && (a[0] === 0 || a[0] === W)) return true;
    if (a[1] === b[1] && (a[1] === 0 || a[1] === L)) return true;
    return false;
  }
  function isNeighbour(a, b) {
    var dx = Math.abs(a[0] - b[0]), dy = Math.abs(a[1] - b[1]);
    return dx <= 1 && dy <= 1 && dx + dy > 0;
  }

  function newState() {
    return { ball: START.slice(), used: {}, touched: {} };
  }
  // R03: a point is occupied when a used segment touches it or it lies on a side.
  function isOccupied(state, p) { return onBorder(p) || !!state.touched[key(p)]; }

  function legalPass(state, to) {
    var from = state.ball;
    if (!isNeighbour(from, to)) return "not a neighbouring point";
    if (!onField(to) && !isGoalPoint(to)) return "off the board";
    if (isGoalPoint(to) && (from[1] !== 0 && from[1] !== L || from[0] < GOAL_LO || from[0] > GOAL_HI)) return "not from the goal mouth";
    if (isSideSegment(from, to)) return "along a board side";
    if (state.used[segKey(from, to)]) return "segment already used";
    return null;
  }
  function legalPasses(state) {
    var out = [];
    for (var dx = -1; dx <= 1; dx++) for (var dy = -1; dy <= 1; dy++) {
      var to = [state.ball[0] + dx, state.ball[1] + dy];
      if ((dx || dy) && legalPass(state, to) === null) out.push(to);
    }
    return out;
  }
  // Applies one pass; returns true when the same player must pass again (R03).
  function applyPass(state, to) {
    var bounce = isOccupied(state, to);
    state.used[segKey(state.ball, to)] = true;
    state.touched[key(state.ball)] = true;
    state.touched[key(to)] = true;
    state.ball = to.slice();
    return bounce;
  }

  /* Replays moves (each a list of points the ball visits, starting after the
   * ball's current point) and returns a list of passes with their player and
   * kind, or throws on the first broken rule. */
  function replay(moves) {
    var state = newState(), passes = [];
    moves.forEach(function (move, m) {
      var player = m % 2; // 0 = first player (blue), 1 = second (red)
      if (!move.length) throw new Error("move " + (m + 1) + " is empty");
      move.forEach(function (to, i) {
        var why = legalPass(state, to);
        if (why) throw new Error("move " + (m + 1) + " pass " + (i + 1) + " to " + key(to) + ": " + why);
        var from = state.ball.slice();
        var side = onBorder(to);
        var bounce = applyPass(state, to);
        var last = i === move.length - 1;
        if (bounce && last && !isGoalPoint(to)) throw new Error("move " + (m + 1) + " ends on an occupied point " + key(to) + "; the player must pass again");
        if (!bounce && !last) throw new Error("move " + (m + 1) + " continues after landing on a free point " + key(to));
        passes.push({ move: m, player: player, from: from, to: to.slice(), bounce: bounce, side: side });
      });
    });
    return { state: state, passes: passes, nextPlayer: moves.length % 2 };
  }

  var api = {
    W: W, L: L, GOAL_LO: GOAL_LO, GOAL_HI: GOAL_HI, START: START,
    key: key, onBorder: onBorder, isGoalPoint: isGoalPoint,
    newState: newState, legalPass: legalPass, legalPasses: legalPasses,
    applyPass: applyPass, isOccupied: isOccupied, replay: replay
  };
  if (typeof module !== "undefined" && module.exports) module.exports = api;
  else root.PaperSoccerRules = api;
})(this);
