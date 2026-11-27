# Engines and bot: how the rules are read

These are the implementer's readings and defaults, for the points the product brief leaves open. Each can be changed by the owner. Rule ids refer to `.ai/specs/product-brief.md`.

## Modules

| Module | Role |
|---|---|
| `PaperSoccer.Board` | sizes (R05), points, directions, geometry and the goal mouth (R12), endings, errors |
| `PaperSoccer.Readable` | the reference engine (D04): a `Set` of drawn segments, one function per rule |
| `PaperSoccer.Bitboard` | the fast engine (D10): 128-bit boards, four segment planes plus touched points |
| `PaperSoccer.Engine` | one record type over both engines, used by the tests |
| `PaperSoccer.Bot` | complete-move generation, alpha-beta and MCTS levels (R11) |
| `PaperSoccer.Api`, `PaperSoccer.Server` | the web API (`docs/api.md`) and the static file server |

Both engines are pure (no IO). Only the empty-board geometry is shared (`Board.geometryReason`, `onSide`). Each engine tracks used segments, occupied points, turns and endings itself, and the agreement suite compares exactly these (R10).

## Readings of the rules

- **Coordinates.** `x` runs across, `0..width`. `y` runs goal to goal, `0..length`. The first player attacks the top goal (`y = −1`).
- **Goal mouth (R12, D13).** The middle point of each goal line is not occupied, and passes may run along the goal line between the posts. The two posts stay occupied side points. This follows the agent's reading in D13.
- **Entering a goal.** A pass enters a goal only from a point of that goal line, at a post or the middle. That includes the straight pass from a post into the goal.
- **Stuck (R07).** A player can only be stuck in the middle of a move: after a move ends on a free point, the next player always has a pass. The engines check after every pass, so a bounce that leaves the mover with no pass ends the game at once.
- **Who moves first (Q04).** Default: the human moves first. The start screen can let the bot move first; then the human plays the second seat and attacks the bottom goal.

## Bot (R11)

- **Search engine.** The bot searches with the bitboard engine. The server's position is kept by the readable engine, and every bot pass is checked again by it.
- **Depth (Q03).** Depth counts complete moves, not passes. A complete move is all the passes of one turn.
- **Levels**, weakest first:

  | id | algorithm | notes |
  |---|---|---|
  | `ab2` | alpha-beta, depth 2 | the R11 weakest level |
  | `ab4` | alpha-beta, depth 4 | |
  | `mcts` | Monte Carlo tree search, 3000 iterations | UCT with heuristic playouts |

- **Bounds.** There is no time limit yet (Q03), so each search is bounded by counts instead:
  - move generation expands at most 1500 intermediate positions per turn, after merging pass orders that reach the same position;
  - alpha-beta looks at the 12 best moves per node by static score, and always keeps a winning move;
  - MCTS keeps the 10 best moves per node.
- **Determinism.** The same position and seed give the same answer.
- **Measured strength**, on 10×8 in seeded 20-game series with colours alternating and four random opening passes (`test/BotSpec.hs`):
  - `ab4` beat `ab2` in 16 of 20 games;
  - `mcts` beat `ab4` in 11 of 20 games. This margin is slim.
  - The stronger level of each pair must win more than half its games, or the test fails.
- **Time per move**, on the developer machine on 10×8: well under a second for every level. MCTS takes about 0.1–0.4 s per move, and a full MCTS-vs-`ab4` game takes 3–10 s. This answers A02 only roughly; time each level against the Q03 limit once it is set.
