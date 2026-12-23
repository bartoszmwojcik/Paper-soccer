# The build of level 5's opening book

E50-S02, issue #268 (epic #266). This is the record that acceptance criterion 4 asks for: the budget, the coverage per own move, the build time per host, and the book file's sha256. The code is on PR #302 (`PaperSoccer.Book`, the `bot-tune book-*` commands, the server's `--book`). The driver is `build.sh`, in this directory.

## The book

| | |
|---|---|
| file | `level5.book` (format 1, text, FNV-1a checksum line), 459 069 bytes |
| sha256 | `14b63feb7be66fe6da8b1ad30a3589e0ee91e1af9ae7a63ea5d591ce738ac0a5` |
| entries | 22 770 |
| search | `search-learned-mlp` (it08) at **8 000 000 nodes** per entry, a fresh table each, by node count only |
| board | 10x8 |
| binary | `bot-tune` sha256 `14535e91…6c43ded` (`14535e9171623ec5ce81a8db204e6be91a91aaf68917bb638582aa7376c43ded`), built on prodesk1 from the E50 branch at 44e2cc0 |
| people's games | `humans.txt` sha256 `58341ebc…f41c9167`, 7 games, kept on prodesk1 and the job hosts only |

The file is not in the repository. It lives at `claude-admin@prodesk1:~/e50/s02/level5.book`, and with the S03 deploy at `~/ps/level5.book`. The sha256 above identifies it, and `build.sh` rebuilds it: the build is deterministic and gives the same entries on any host.

## How it was built

Layer J is level 5's own move J from the empty board: plies 2J−2 (first seat) and 2J−1 (second seat).

- **Frontier** (`book-frontier`): the positions where level 5 is to move.
  - Every position of plies 0–2.
  - From ply 3 on, the replies to level 5's book moves of `ab2`, `ab4`, `ab-retreat4`, `search-access` and `search-learned-mlp:500000`, each under ±15% node jitter with 3 jitter seeds (31001–31003), plus the replies people played.
  - From layer 3 on it is sharded over line ranges of layer J−1 and joined by `book-frontier-merge`. On a test layer, the joined frontier was byte-identical to one unsharded run, with and without a cut.
- **Entries** (`book-entries`): the 8M-node move of every frontier position, sharded through `tune/shard.sh` (S04) over hp-g6, prodesk2, prodesk3 and prodesk4. prodesk1 was left to the game server.
- **Pack** (`book-pack`): every entries file so far, into `book-LJ.book`.

**The cut.** A line was followed only while its weight stayed at least P. The weight is its chance of being reached from its start when every opponent reply is drawn uniformly from the build's bot replies. People's replies are always followed.
- **P = 0.003** for own moves 1–6, the cut proposed by the pilot on PR #302. The issue's note says: cut coverage when the full build would take more than ~24 h. The uncut book would be about 31.8M positions.
- **P = 0.01 from own move 7**, changed during the build (2026-12-23, 1fa70f8, stated on #268). Layers 4–6 came out at 3 849, 8 011 and 8 905 positions. At 0.003, layers 7–10 would have taken about 28 h more.
- At 0.01 the late layers collapse: most lines' weights at move 6 lie between 0.003 and 0.01. The book therefore covers level 5's first 6 own moves broadly, and moves 7–9 only on its most likely lines. Move 10 has no position at this cut.

## Coverage per own move

| own move | plies | positions | cut | frontier lines before the cut | built (UTC) |
|---|---|---|---|---|---|
| 1 | 0, 1 | 9 | – | 9 (exhaustive) | 12-22 14:38–14:40 |
| 2 | 2, 3 | 282 | – | 56 exhaustive + 226 replies | 14:40–15:26 |
| 3 | 4, 5 | 1 142 | 0.003 | 1 142 | 15:26–16:53 |
| 4 | 6, 7 | 3 849 | 0.003 | 4 699 | 16:53–20:45 |
| 5 | 8, 9 | 8 011 | 0.003 | 17 049 | 20:45–02:02 |
| 6 | 10, 11 | 8 905 | 0.003 | 36 877 | 02:02–08:33 |
| 7 | 12, 13 | 493 | 0.01 | 42 218 | 08:33–10:42 |
| 8 | 14, 15 | 70 | 0.01 | 2 392 | 10:42–10:55 |
| 9 | 16, 17 | 9 | 0.01 | 352 | 10:55–10:59 |
| 10 | 18, 19 | 0 | 0.01 | 44 | – |
| **all** | | **22 770** | | | 20.3 h wall |

The share of positions that hit the book in level 5's own games is measured in S05's book match (`coverage.out` in `.ai/specs/research/2026-12-22-level-elo-table/`). These are games from the empty board after 2 random moves, against level 5 under jitter.

In people's games, from the bot's side, the book covers own moves 1 and 2 in all 7 games, move 3 in 1 of 7, and nothing after (`book-coverage level5.book --humans humans.txt`). None of those games was against level 5. The bots there (ab4, ab-retreat4) did not play the book's moves, so their positions leave the book's tree at once.

## Build time per host

Wall time of every shard run, summed over all steps. Each shard runs on 3 cores (`-N3`). The refusals of a busy host take no time and are left out.

| host | shard runs | shard-hours | core-hours |
|---|---|---|---|
| hp-g6 (7 cores, 2 shards at once, about half a prodesk core's speed per thread) | 122 | 35.1 | 105 |
| prodesk2 | 79 | 13.9 | 42 |
| prodesk3 | 86 | 15.1 | 45 |
| prodesk4 | 92 | 15.9 | 48 |
| **all** | 379 | 80.0 | 240 |

- Layer 6's entries ran under the first driver and were kept by the second (`shard-done.json` markers, below). Their times come from the shards' offload logs, because the resumed manifest lists only the kept shards.
- The whole build took **20.3 h** of wall clock, 2026-12-22 14:38Z to 2026-12-23 10:59Z.
- No pod was used, and `learn/runpod-hours.csv` gains no rows.

## Changes during the build

All were committed and pushed when made, and none changes an entry:

- **Entries shards: 100 positions from layer 4** (fc59b9a, was 300). Each layer waits for its slowest shard, and on hp-g6 a 300-position shard took about twice as long as on a prodesk.
- **Two fixes in `tune/shard-run.py`** (b31291b, also on PR #301):
  - Slots are sized by each host's core count, not its free cores at the start of a step. Before the fix, prodesk2 was busy when layer 4's entries started and got no slot for that whole step.
  - A finished shard leaves `shard-done.json`, with its outputs' sha256, and is kept when its step is resumed. Before the fix, a resume played every shard again.
- **The cut 0.01 from layer 7** (1fa70f8), above.
- The driver was switched twice while running (`switch.sh`, `switch2.sh` on prodesk1). Each time the old driver stopped only between steps, or let its running step's shards finish.
- The run ended with an error on the empty layer 10 (`shard.sh` refuses an empty range). `level5.book` is `book-L09.book`, copied by hand. The driver now has nothing left to build.

## Verification (acceptance 1)

`bot-tune book-verify level5.book L0*.pos --count 60 --draw 31001 +RTS -N3 -RTS`: **60 of 60 sampled entries equal the search's move at 8 000 000 nodes** (2 249 s).

It was sent to prodesk2 but ran on prodesk1, on 3 cores for 38 min next to the live server. The build directory, with every shard's copy, had grown to 10.5 GB, over offload's 2 GB shipping limit. offload then runs a job locally even with `--no-fallback`. A smaller `--dir` avoids that next time.

The pilot on PR #302 already showed that entries searched on one host are re-searched equal on another (12 of 12), and that a re-run shard is byte-identical.

## Files

On prodesk1, under `claude-admin:~/e50/s02/`: `level5.book`, every layer's `LJ.pos` and `LJ.entries.csv`, every step's `manifest.json` and shard logs, and `build.log`. They are not committed: about 2 MB of position lists and entries, and the people's replies are derived from the server's records. This note's numbers come from those files.
