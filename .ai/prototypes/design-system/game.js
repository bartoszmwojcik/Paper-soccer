/* game.js — a local game model for the connected screens: turns, bounces,
 * goals, own goals, stuck players, undo and a SIMULATED bot.
 *
 * The bot is a simulation (seeded random choice with a pull towards its goal).
 * It is not the R11 alpha-beta/MCTS bot and has no levels; the level picked on
 * the start screen is only shown in labels.
 *
 * Players: 0 = first to move = blue pen, attacks the top goal.
 *          1 = second         = red pen,  attacks the bottom goal.
 */
(function (root) {
  "use strict";
  var Rules = root.PSRules || (typeof require === "function" ? require("./rules.js") : null);

  function rng(seed) { // mulberry32
    var a = seed >>> 0;
    return function () {
      a = (a + 0x6d2b79f5) >>> 0;
      var t = a;
      t = Math.imul(t ^ (t >>> 15), t | 1);
      t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  }

  function attacks(player) { return player === 0 ? "top" : "bottom"; }

  /* opts: { W, L, human: 0|1, level, seed } */
  function Game(opts) {
    this.opts = opts;
    this.R = Rules.create({ W: opts.W, L: opts.L });
    this.human = opts.human === 1 ? 1 : 0;
    this.random = rng(opts.seed || 1);
    this.reset();
  }

  Game.prototype.reset = function () {
    this.state = this.R.newState();
    this.passes = [];   // {move, player, from, to, bounce}
    this.move = 0;      // index of the move in progress
    this.player = 0;    // whose turn
    this.result = null; // {kind, player, winner, rule}
    this.checkStuck();
  };

  Game.prototype.isHumanTurn = function () { return !this.result && this.player === this.human; };
  Game.prototype.targets = function () { return this.result ? [] : this.R.legalPasses(this.state); };
  Game.prototype.passesOfMove = function (m) { return this.passes.filter(function (p) { return p.move === m; }); };
  Game.prototype.lastCompletedMove = function () {
    return this.passesOfMove(this.move).length ? this.move : this.move - 1;
  };

  // Plays one pass for the player on turn. Returns {ok, reason, bounce}.
  Game.prototype.pass = function (to) {
    if (this.result) return { ok: false, reason: "over" };
    var why = this.R.legalPass(this.state, to);
    if (why) return { ok: false, reason: why };
    var from = this.state.ball.slice();
    var goal = this.R.goalOf(to);
    var bounce = this.R.applyPass(this.state, to) && !goal;
    this.passes.push({ move: this.move, player: this.player, from: from, to: to.slice(), bounce: bounce });
    if (goal) { // R04 + R06: the game ends at once.
      var own = goal !== attacks(this.player);
      this.result = { kind: own ? "own-goal" : "goal", player: this.player,
        winner: own ? 1 - this.player : this.player, rule: own ? "R04" : "R04" };
      return { ok: true, bounce: false };
    }
    if (!bounce) { this.move += 1; this.player = 1 - this.player; }
    this.checkStuck();
    return { ok: true, bounce: bounce };
  };

  // R07: the player on turn with no legal pass is stuck and loses at once.
  Game.prototype.checkStuck = function () {
    if (!this.result && this.R.legalPasses(this.state).length === 0) {
      this.result = { kind: "stuck", player: this.player, winner: 1 - this.player, rule: "R07" };
    }
  };

  Game.prototype.resign = function () {
    if (!this.result) this.result = { kind: "resign", player: this.human, winner: 1 - this.human, rule: null };
  };

  // The simulated bot's next pass: score into its goal, avoid its own goal,
  // otherwise a seeded random choice pulled towards the goal it attacks.
  Game.prototype.botPass = function () {
    var R = this.R, me = this.player, rand = this.random, opts = this.targets();
    if (!opts.length) return null;
    var goalY = attacks(me) === "top" ? -1 : R.L + 1;
    var best = null, bestScore = -Infinity;
    opts.forEach(function (to) {
      var g = R.goalOf(to), s;
      if (g) s = g === attacks(me) ? 1000 : -1000;
      else s = -Math.abs(to[1] - goalY) * 0.6 - Math.abs(to[0] - R.W / 2) * 0.15 + rand() * 3;
      if (s > bestScore) { bestScore = s; best = to; }
    });
    return best;
  };

  // Undo: back to the start of the human's latest move (bot replies after it go too).
  Game.prototype.undo = function () {
    var human = this.human, idx = -1;
    for (var i = this.passes.length - 1; i >= 0; i--) {
      if (this.passes[i].player === human && (i === 0 || this.passes[i - 1].move !== this.passes[i].move)) { idx = i; break; }
    }
    if (idx < 0) return false;
    var keep = this.passes.slice(0, idx);
    this.reset();
    for (var k = 0; k < keep.length; k++) this.pass(keep[k].to);
    return true;
  };

  // Builds a game from complete moves (lists of points), e.g. a sample game.
  Game.fromMoves = function (opts, moves) {
    var g = new Game(opts);
    moves.forEach(function (mv) { mv.forEach(function (to) { g.pass(to); }); });
    return g;
  };

  // An independent copy of a game, replayed pass by pass.
  Game.fromPasses = function (src) {
    var g = new Game(src.opts);
    src.passes.forEach(function (p) { g.pass(p.to); });
    if (src.result && src.result.kind === "resign") g.resign();
    return g;
  };

  /* Finds a short, deterministic game that ends in the given outcome, seen from
   * the human as the first player: "goal" (human scores), "bot-goal",
   * "own-goal" (human), "stuck" (human), "bot-stuck". Both sides use the bot
   * policy; over a fixed seed range, the game whose length is closest to
   * `target` passes wins, so the review shows a believable, played board. */
  Game.findOutcome = function (kind, W, L, tries, target) {
    target = target || 30;
    var best = null;
    for (var seed = 1; seed <= (tries || 400); seed++) {
      var g = new Game({ W: W, L: L, human: 0, seed: seed });
      var lean = rng(seed * 7919);
      var guard = 0;
      while (!g.result && guard++ < 600) {
        var t = g.targets(), to;
        // A little more chaos than the bot so stuck and own-goal endings occur.
        to = lean() < 0.45 ? t[Math.floor(lean() * t.length)] : g.botPass();
        g.pass(to);
      }
      var r = g.result;
      if (!r) continue;
      var k = r.kind === "goal" ? (r.player === 0 ? "goal" : "bot-goal")
        : r.kind === "own-goal" ? (r.player === 0 ? "own-goal" : "bot-own-goal")
        : r.kind === "stuck" ? (r.player === 0 ? "stuck" : "bot-stuck") : r.kind;
      if (k === kind && (!best || Math.abs(g.passes.length - target) < Math.abs(best.passes.length - target))) best = g;
    }
    return best;
  };

  var api = { Game: Game, rng: rng, attacks: attacks };
  if (typeof module !== "undefined" && module.exports) module.exports = api;
  else root.PSGame = api;
})(this);
