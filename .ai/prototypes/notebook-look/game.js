/* game.js — the hard-coded, partly played game the prototype draws.
 *
 * 22 moves and 35 passes on the 10×8 board. Each move is the list of points
 * the ball visits. The blue pen (first player) moves on odd turns, the red
 * pen (second player) on even turns. There are bounces off earlier lines, off
 * the left side, and near the top-left corner. Blue is to move next, with the
 * ball at (1, 4). check-game.js replays this list against rules.js.
 */
(function (root) {
  "use strict";
  var game = {
    moves: [
      [[5, 4]],
      [[4, 3]],
      [[3, 3]],
      [[2, 2]],
      [[3, 1]],
      [[2, 1]],
      [[1, 1]],
      [[0, 1], [1, 0], [1, 1], [0, 2], [1, 2]],
      [[1, 3]],
      [[0, 4], [1, 5]],
      [[2, 5]],
      [[2, 4]],
      [[1, 5], [0, 5], [1, 6]],
      [[0, 7], [1, 8]],
      [[0, 9], [1, 9]],
      [[2, 9]],
      [[1, 8], [2, 8]],
      [[2, 9], [3, 8]],
      [[3, 9]],
      [[2, 8], [2, 7]],
      [[3, 6]],
      [[2, 5], [1, 4]]
    ]
  };
  if (typeof module !== "undefined" && module.exports) module.exports = game;
  else root.PaperSoccerGame = game;
})(this);
