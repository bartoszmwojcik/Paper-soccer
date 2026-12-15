# Execution plan: the MLP forward pass without lists or array copies (#256, E48-S04)

Source doc: .ai/specs/briefs/2026-12-15-faster-search.md (phase 2, item 2)
Issue: #256 (epic #252)
Depends on: E48-S01 (#253, PR #262: `bot-tune bench`, the corpus, the references); stacked on PR #264 (E48-S03) and PR #263 (E48-S02)
Claim-Run: e48s04-d9752911-2257928

## Goal

A class-1 speedup of the learned evaluation's network output
(`Learned.netOutput`, 19% of level 5's time in the profile). Today every
leaf builds the input through a list (`map`, `replicate`, `<>`), copies it
with `//` to set the seal state's one-hot entry, and allocates a vector per
hidden layer. The new pass reads the features once into an unboxed vector,
adds the seal state's weight column to each hidden unit instead of
multiplying the one-hot entries, and fuses the last hidden layer with the
output layer, so the it08 net (19-64-1) allocates no hidden vector. Every
sum keeps its order, so the output is bit-identical and the search result
(move, score, depth, nodes) is unchanged on every benchmark position at all
three reference levels.

## Why the column is exact

A hidden unit's sum is `b + w_0 x_0 + ... + w_14 x_14`, then the four
one-hot terms in order: three `w_k * 0` and one `w_s * 1 = w_s`. For finite
weights `w_k * 0` is a signed zero, and adding a signed zero to a non-zero
sum leaves it unchanged. So when `w_s` is not zero, the original sum equals
`acc + w_s` exactly (with `acc` the feature sum; if `acc` is a zero, the
zeros before `w_s` are absorbed by it; a cancellation to zero gives `+0`,
which the later zeros keep). When `w_s` is zero, only the sign of a zero can
differ; the pass then computes that unit the old way. The weights are finite
(`decodeModel` checks it; the generated modules are written from such files).

## Scope

- `src/PaperSoccer/Learned.hs`: `netOutput` as above; the old pass kept as
  `netOutputReference`, exported for the property test only.
- `test/LearnedSpec.hs` (or a new spec): the new output against the old,
  bit for bit, on random nets (including zero and negative-zero seal
  weights, one and two hidden layers) and random inputs, and on the
  shipped MLP models along random positions.

## Non-goals

No other speedup (the features, the generator, the table are later
stories). No change to the model, its file format, the exported weights or
the generated modules; the linear part of `modelLogit` is untouched. No
clock, cap or runtime-setting change; no deploy; no pod hours.

## Risks

- A summation order changed by accident: guarded by the bit-equality
  property against the old pass and by the identity checksum.
- Timing noise on prodesk1: before and after interleaved, 3 runs each, the
  machine checked idle before every run.

## Implementation Plan

### Phase 1: the forward pass

1.1 `netOutput` without lists, `//` or a hidden vector for one hidden layer; the old pass kept as the test reference
1.2 Property test: the new pass against the old, bit for bit

### Phase 2: evidence

2.1 Identity: `bot-tune bench --check` at `search-learned-mlp:250000`, `search-access:250000`, `search-learned-g3:250000`
2.2 Speed: before and after, 3 runs each, interleaved, `+RTS -N` and `+RTS -N -A64m`

## Progress

PR: #265

- [x] 1.1 `netOutput` without lists, `//` or a hidden vector for one hidden layer; the old pass kept as the test reference — a51f34e, review fix 7771d6e (one and two hidden layers matched directly, so the fused loop is not boxed)
- [x] 1.2 Property test: the new pass against the old, bit for bit — a51f34e (`test/NetOutputSpec.hs`)
- [x] 2.1 Identity: all three reference levels byte-identical (mlp `b91caeb2cb8e9026` in all 12 timed runs, access `ae3b6f51132c9d18`, g3 `669223ac8b4225ea`)
- [x] 2.2 Speed, total nodes/s, median of 3: `-N` 250 319 → 254 638 (+1.7%), `-N -A64m` 292 834 → 298 601 (+2.0%); spread ≤ 0.68%. Much less than the profile's 19% share: the profile distorts small functions (brief, Known limits), and the pass's arithmetic (about 1 000 multiply-adds per leaf) stays; only the list, the copy and the vectors went
