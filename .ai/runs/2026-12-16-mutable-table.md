# Execution plan: the transposition table in ST with the same replacement rule (#259, E48-S07)

Source doc: .ai/specs/briefs/2026-12-15-faster-search.md (phase 2, table)
Issue: #259 (epic #252)
Depends on: E48-S01 (#253, PR #262: `bot-tune bench`, the corpus, the references); base main 7fea2dd (S01–S06, E50-S01)
Claim-Run: e48s07-1797397720-24131

## Goal

A class-1 speedup of the transposition table (`store`, `St` in
`src/PaperSoccer/Search.hs`; 7.5% of level 5's time in the profile). The
table was a persistent `IntMap Entry` of up to 2^20 keys, carried in the
search state and rebuilt along a path at every store. It becomes a mutable
open-addressing hash table in `ST` (`PaperSoccer.Search.Table`), with the
same rule: an entry already under the key stays when it is deeper,
otherwise the new one replaces it; a new key is added only while the table
holds fewer than 2^20 keys. Entries are never removed.

## Why the result is the same

- **Keys are exact.** The table stores the full 64-bit hash and probes
  until it finds that key or a free slot, so a lookup finds exactly what
  `IM.lookup` found: no two keys share a slot, nothing is overwritten by a
  different key, and nothing is evicted.
- **The rule is the same.** `T.store` reads the entry under the key: when
  it is there and deeper, it keeps it; when it is there and not deeper, it
  overwrites it; when it is absent and the table already holds 2^20 keys,
  nothing changes; otherwise the key is added. This is the old `keep` test
  word for word, with `IM.size` as the key count.
- **The state flow is the same.** The table is used linearly: each
  iteration of the deepening runs on the table the one before left, as the
  old `St` was passed on. An aborted iteration (out of nodes) ends the
  search in every caller, so the table it leaves is never read, as the old
  discarded state was not.
- **`iterations` stays a lazy list.** It runs in lazy `ST`
  (`Control.Monad.ST.Lazy`): each iteration runs when the list is forced
  that far, after the one before. The server's clock still reads one
  iteration at a time and stops when its time is up.

## Scope

- `src/PaperSoccer/Search/Table.hs` (new): the table, `Bound`, `Entry`.
- `src/PaperSoccer/Search.hs`: `St` carries the table, `M` runs over `ST`,
  `store` and the lookup in `negamax` use the table; `iterations` in lazy
  `ST`, `searchValue`, `minimaxValue` and `solve` in `runST`. The move
  generator, the ordering, the killers and the search itself keep their
  code.
- `test/SearchReference.hs`: the old search, verbatim, as the reference.
- `test/TableSpec.hs`: the table against the old rule on an `IntMap`
  (random stores, small capacities, and a full table at 2^20), and the
  search against the reference (every iteration, four evaluations, three
  budgets, random positions and positions along bot games; `searchValue`
  and `solve` on the bot positions).

## Non-goals

No other speedup: the killers stay an `IntMap`, the node count stays in the
pure state. No change to the replacement policy, the move order, the cap,
the clock or the runtime settings; no deploy; no pod hours.

## Risks

- A table that differs from the old one in some corner (a key of 0, a
  negative depth, a full table, a growth): guarded by the model property
  and the full-table test, and by the identity checksum at three levels.
- Memory: the table grows with the search (from 1 024 slots, doubled before
  it is half full, 32 bytes a slot), so a 250 000-node search allocates a
  few MB, not the 64 MB of a full table.
- Laziness: an iteration interrupted by the clock is abandoned with its
  thunk; lazy `ST` does not run it twice in parallel (`noDuplicate`).

## Decision after the quick measurement

An unprofiled check on the first 60 corpus positions (`-N`, 2 runs each,
interleaved, prodesk1 idle), same results file:

| build | total nodes/s |
|---|---|
| before (main 7fea2dd) | 307 999 / 310 816 |
| the table in `ST` (this change) | 422 337 / 423 059 (+36.6%) |

Far above the profile's 7.5% share, so the change went ahead as it was. On
the same 60 positions (`+RTS -s`) the mutator time fell from 43.3 s to
31.2 s and the GC time from 4.9 s to 4.4 s; the bytes allocated stayed the
same (62.5 GB), the maximum residency fell from 22.5 MB to 19.0 MB and the
peak RSS from 59 MB to 55 MB.

## Implementation Plan

### Phase 1: the table

1.1 `PaperSoccer.Search.Table`, and the search state over `ST`
1.2 Property tests: the table against the old rule, the search against the old search

### Phase 2: evidence

2.1 Identity: `bot-tune bench --check` at `search-learned-mlp:250000`, `search-access:250000`, `search-learned-g3:250000`
2.2 Speed: before and after, 3 runs each, interleaved, `+RTS -N` and `+RTS -N -A64m`

## Progress

PR: #273

> Convention: `- [ ]` pending, `- [x]` done. Append ` — <commit sha>` when a step lands. Do not rename step titles.

### Phase 1: the table

- [x] 1.1 `PaperSoccer.Search.Table`, and the search state over `ST` — a65ee10
- [x] 1.2 Property tests: the table against the old rule, the search against the old search — 7bbb53c, review fixes 9cfbdee (`test/TableSpec.hs`, `test/SearchReference.hs`)

### Phase 2: evidence

- [x] 2.1 Identity at the three reference levels — byte-identical: mlp `b91caeb2cb8e9026` in all 12 timed runs and on the final head, access `ae3b6f51132c9d18`, g3 `669223ac8b4225ea` on the final head
- [x] 2.2 Speed, before and after, both runtime settings — total nodes/s, median of 3: `-N` 346 578 → 434 599 (+25.4%), `-N -A64m` 404 266 → 518 292 (+28.2%)
