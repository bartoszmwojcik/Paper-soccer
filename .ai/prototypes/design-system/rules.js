/* rules.js — a small JS model of the house rules for the design prototype. It
 * is NOT the engine (the engine is Haskell, AGENTS.md); it only keeps the
 * screens honest. Generalised from ../notebook-look/rules.js to both board
 * sizes (R05).
 *
 * Coordinates: x = 0..W across, y = 0..L along (goal to goal). y = 0 is the top
 * goal line. Goal points lie outside the field: (W/2-1 .. W/2+1, -1) on top and
 * the same x at y = L+1 at the bottom. The first player (blue) attacks the top
 * goal. The ball starts at the centre (R01).
 *
 * Open question Q07 (goal mouth) is not decided: here the goal line counts as a
 * side, so passes run into the goal only from the goal mouth points.
 */
(function (root) {
  "use strict";

  function create(opts) {
    var W = (opts && opts.W) || 8, L = (opts && opts.L) || 10;
    var GOAL_LO = W / 2 - 1, GOAL_HI = W / 2 + 1;
    var START = [W / 2, L / 2];

    function key(p) { return p[0] + "," + p[1]; }
    function segKey(a, b) { var ka = key(a), kb = key(b); return ka < kb ? ka + "|" + kb : kb + "|" + ka; }
    // "top" | "bottom" | null
    function goalOf(p) {
      if (p[0] < GOAL_LO || p[0] > GOAL_HI) return null;
      if (p[1] === -1) return "top";
      if (p[1] === L + 1) return "bottom";
      return null;
    }
    function onField(p) { return p[0] >= 0 && p[0] <= W && p[1] >= 0 && p[1] <= L; }
    function onBorder(p) { return onField(p) && (p[0] === 0 || p[0] === W || p[1] === 0 || p[1] === L); }
    function isSideSegment(a, b) {
      if (a[0] === b[0] && (a[0] === 0 || a[0] === W)) return true;
      if (a[1] === b[1] && (a[1] === 0 || a[1] === L)) return true;
      return false;
    }
    function isNeighbour(a, b) {
      var dx = Math.abs(a[0] - b[0]), dy = Math.abs(a[1] - b[1]);
      return dx <= 1 && dy <= 1 && dx + dy > 0;
    }
    function newState() { return { ball: START.slice(), used: {}, touched: {} }; }
    // R03: occupied = touched by a used segment, or on a side.
    function isOccupied(state, p) { return onBorder(p) || !!state.touched[key(p)]; }

    // Returns null when legal, otherwise a reason code (used for warnings).
    function legalPass(state, to) {
      var from = state.ball;
      if (!isNeighbour(from, to)) return "not-neighbour";
      if (!onField(to) && !goalOf(to)) return "off-board";
      if (goalOf(to) && ((from[1] !== 0 && from[1] !== L) || from[0] < GOAL_LO || from[0] > GOAL_HI)) return "not-goal-mouth";
      if (isSideSegment(from, to)) return "side";
      if (state.used[segKey(from, to)]) return "used";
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

    /* Replays complete moves (lists of points visited) and returns the passes
     * with player and bounce flags; throws on the first broken rule. */
    function replay(moves) {
      var state = newState(), passes = [];
      moves.forEach(function (move, m) {
        var player = m % 2;
        if (!move.length) throw new Error("move " + (m + 1) + " is empty");
        move.forEach(function (to, i) {
          var why = legalPass(state, to);
          if (why) throw new Error("move " + (m + 1) + " pass " + (i + 1) + " to " + key(to) + ": " + why);
          var from = state.ball.slice();
          var bounce = applyPass(state, to);
          var last = i === move.length - 1;
          if (bounce && last && !goalOf(to)) throw new Error("move " + (m + 1) + " ends on an occupied point " + key(to));
          if (!bounce && !last) throw new Error("move " + (m + 1) + " continues after a free point " + key(to));
          passes.push({ move: m, player: player, from: from, to: to.slice(), bounce: bounce && !goalOf(to) });
        });
      });
      return { state: state, passes: passes, nextPlayer: moves.length % 2 };
    }

    return {
      W: W, L: L, GOAL_LO: GOAL_LO, GOAL_HI: GOAL_HI, START: START,
      key: key, onBorder: onBorder, goalOf: goalOf, newState: newState,
      legalPass: legalPass, legalPasses: legalPasses, applyPass: applyPass,
      isOccupied: isOccupied, replay: replay
    };
  }

  var api = { create: create };
  if (typeof module !== "undefined" && module.exports) module.exports = api;
  else root.PSRules = api;
})(this);
