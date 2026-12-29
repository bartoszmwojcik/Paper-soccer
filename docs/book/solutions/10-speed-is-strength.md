# Solutions to chapter 10

Solutions to the pen-and-paper and code exercises of [chapter 10](../10-speed-is-strength.md). The check-yourself answers are in the chapter, under each question. The code outputs below were produced at the book pin on the project's 4-core development machine, and re-run there on 2026-12-19 where noted; your node rates and times will differ, your result lines and checksums must not.

## Exercise 10.2

**(a)** Removing the part entirely gives at most $`1/(1 - 0.13) = 1/0.87 =`$ **1.149**, below the measured 1.156. Solving $1/1.156 = 0.87 + 0.13/\mu$ would need $0.13/\mu = 0.8651 - 0.87 = -0.0049$, a negative $\mu$: impossible. With the share corrected for steps 1–3, 0.180, the rest of the time is 0.820 and

$$
\frac{1}{1.156} = 0.8651 = 0.820 + \frac{0.180}{\mu}, \qquad \frac{0.180}{\mu} = 0.0451, \qquad \mu = \frac{0.180}{0.0451} = 3.99:
$$

the generator's own work became about four times faster, which is possible.

**(b)** Measure times in units of the original time $\mathcal{T}$. Step 1 left $T_1 = 1/1.158 = 0.8636$. Step 2 divided that by 1.020, so it removed

$$
T_1 \left(1 - \frac{1}{1.020}\right) = 0.8636 \cdot 0.0196 = 0.0169
$$

of the original time. If all of it came from the forward pass, the forward pass keeps $0.193 - 0.0169 = 0.176$, and no later step touched it. The final build takes $1/2.056 = 0.4864$, so the forward pass's share is now

$$
\frac{0.176}{0.4864} = 0.362,
$$

almost double the profile's 19.3%. The same bookkeeping leaves the features at about 0.074 and the generator's own work at about 0.033 of the original time, so under this assumption the forward pass is now the largest single item the profile named.

**(c)** Making it free would give at most $`1/(1 - 0.362) =`$ **1.567**, worth by the rule of thumb $`119 \log_2 1.567 = 119 \cdot 0.648 =`$ **+77** Elo. The item that gave 2% has become the largest target, which is why a lower-precision network is the natural next speed-up, a behaviour-changing one (section 10.6.3). Two cautions: making a forward pass free is not possible, only cheaper; and at the budgets level 5 now plays, about 500 000 nodes, section 10.1.3 found the gain per doubling "spent", so 119 per doubling probably overstates the Elo.

**(d)** Under the assumption, the table's work would have been $0.075$ of the original time, but step 5 removed $T_4 (1 - 1/1.282) = 0.6233 \cdot 0.220 = 0.137$, more than there was: some of the table step's gain came from other parts (or the profile charged the table's cost elsewhere, section 10.4.3). Steps do not make other parts slower, so the only way the assumption can fail for the forward pass is that some other step *also* shortened it. Its remaining time is then at most 0.176, while the final total, 0.4864, is measured. So 0.362 is an *upper* estimate of the share, and 1.567 and +77 are upper estimates too. With the profiling build's distortion of small functions (section 10.3.2) on top, the right next step is a new profile of the final build before acting.

## Exercise 10.3

**(a)** The formula $\sqrt{\mathrm{SE}_1^2 + \mathrm{SE}_2^2}$ is the standard error of a difference of *independent* estimates. These two are not independent. Both are ratings against the *same* anchor bot (250 000 nodes, deterministic at its budget), on the *same* seeds (188 counted in each pair), so on the same openings, and the bootstrap resamples the same seeds for both. An opening in which extra search happens to help a lot (or little) helps both larger budgets alike against the same anchor. So the two estimates' errors move together: their covariance is positive. Writing $X - Y = X + (-Y)$ in the rule of [Appendix A.8](../appendix-a-mathematics.md#a8-random-variables-expectation-and-variance), with $\mathrm{Var}(-Y) = \mathrm{Var}(Y)$ and $\mathrm{Cov}(X, -Y) = -\mathrm{Cov}(X, Y)$,

$$
\mathrm{Var}(X - Y) = \mathrm{Var}(X) + \mathrm{Var}(Y) - 2\mathrm{Cov}(X, Y),
$$

which is *smaller* than the independent formula when the covariance is positive. The difference is known more precisely than the two ratings are.

**(b)** By section 10.6.2, $\mathrm{SE} \approx$ half the interval's width over 1.96: for +119 (+83 … +162), $`(162 - 83)/2/1.96 = 79/3.92 =`$ **20.2**; for +121 (+81 … +162), $`81/3.92 =`$ **20.7**. With correlation $r$ the covariance is $`r \cdot 20.2 \cdot 20.7 = 418.14\,r`$, and $`\mathrm{Var}(X - Y) = 20.2^2 + 20.7^2 - 2 \cdot 418.14\,r = 836.53 - 836.28\,r`$:

| correlation $r$ | $\mathrm{Var}(X - Y)$ | SE | 95% half-width | interval for +2 |
|---|---|---|---|---|
| 0 | 836.53 | 28.9 | ±56.7 | −54.7 … +58.7 |
| 0.5 | 418.39 | 20.5 | ±40.1 | −38.1 … +42.1 |
| 0.8 | 167.51 | 12.9 | ±25.4 | −23.4 … +27.4 |

**(c)** To rule out +35 the upper end must lie below it: $`2 + 1.96\,\mathrm{SE} < 35`$, so $`\mathrm{SE} < 33/1.96 = 16.84`$ and $`\mathrm{Var}(X - Y) < 283.48`$. That needs $`836.53 - 836.28\,r < 283.48`$, that is

$$
r > \frac{836.53 - 283.48}{836.28} = 0.66.
$$

At correlation 0.8 the data would rule out +35 (the upper end is +27.4); at 0.5 they would not. The verdict therefore rests on a number nobody measured. And the intervals themselves are probably too narrow, since the 188 seeds share only 60 openings (section 10.1.3), which would raise the threshold further. So "spent" is a hypothesis, which is how the note worded it ("looks spent"). Two ways to settle it without assuming a correlation: compute the difference inside each bootstrap resample of the seeds, as the paired interval of [section 3.5.3](../03-measuring-strength.md#353-case-study-the-interval-of-the-faster-level-5) does, and take percentiles of the differences; or, better, play the 1 000 000-node bot directly against the 500 000-node one, with a decision rule committed first ([section 3.7](../03-measuring-strength.md#37-decision-rules-committed-before-the-results)).

## Exercise 10.4

**(a)** We compute the unit both ways. The old computation adds, to the running sum $-0$, the four one-hot products in order. $w_0 \cdot 0 = 0.5 \cdot 0 = +0$, and $(-0) + (+0) = +0$. Then $w_1 \cdot 0 = +0$: $(+0) + (+0) = +0$; likewise $w_2 \cdot 0$: $+0$. Finally $w_3 \cdot 1 = -0$: $(+0) + (-0) = +0$. The old result is $+0$.

The shortcut "sum plus $w_s$" would give $(-0) + (-0) = -0$. The two differ in the sign of the zero. They compare equal, but they are different bit patterns, and later operations can tell them apart: as the code's comment on `relu` notes, `max 0 v` for zeros of opposite sign depends on the argument order. (An aside, beyond what the book teaches: floating-point division also tells them apart, $1/(+0) = +\infty$ and $1/(-0) = -\infty$.) A checksum over scores computed from them could differ.

**(b)** Line 3 of the excerpt, the guard `ws /= 0`. Since $-0 = 0$ as numbers, `ws /= 0` is false for $w_s = -0$, and line 4 computes the unit the old way, `old i`. The shortcut is used only when $w_s$ is not a zero, which is exactly when the argument of [section 10.4.3](../10-speed-is-strength.md#1043-case-study-five-rewrites-each-checked-for-identity) shows it exact.

## Exercise 10.5

After `cabal build exe:bot-tune`:

```bash
head -n 28 bench/corpus.csv > /tmp/corpus20.csv
B=$(cabal list-bin bot-tune)
$B bench /tmp/corpus20.csv --with search-learned-mlp:250000 \
    --out /tmp/bench20.csv +RTS -N -A64m -RTS
diff <(grep -E '^p0([01][0-9]|20),' /tmp/bench20.csv) \
     <(grep -E '^p0([01][0-9]|20),' bench/ref-search-learned-mlp-250000.csv) && echo identical
```

prints (on the development machine, about 9 seconds):

```console
/tmp/corpus20.csv: 20 positions at search-learned-mlp:250000, one at a time, on 4 capabilities
p001 k 22 depth  4 nodes    73461 spent   250000     553 ms   451897 nodes/s
p002 k 31 depth  2 nodes    20404 spent    20404      24 ms   865415 nodes/s
p003 k 22 depth  4 nodes    70858 spent   250000     338 ms   739473 nodes/s
p004 k  1 depth  7 nodes   188562 spent   250000     927 ms   269659 nodes/s
p005 k  7 depth  5 nodes   146090 spent   250000     512 ms   487852 nodes/s
p006 k 18 depth  5 nodes   101723 spent   250000     458 ms   546116 nodes/s
p007 k 27 depth  4 nodes   238680 spent   250000     390 ms   640647 nodes/s
p008 k 43 depth  3 nodes    33243 spent    33243      25 ms  1321030 nodes/s
p009 k 11 depth  5 nodes   114153 spent   250000     680 ms   367783 nodes/s
p010 k 23 depth  4 nodes   128249 spent   250000     349 ms   715526 nodes/s
p011 k  1 depth  7 nodes   107516 spent   250000    1201 ms   208147 nodes/s
p012 k 53 depth  3 nodes   237381 spent   250000     199 ms  1258129 nodes/s
p013 k  3 depth  7 nodes   121017 spent   250000     745 ms   335738 nodes/s
p014 k 18 depth  1 nodes    28030 spent   250000     259 ms   964811 nodes/s
p015 k 23 depth  5 nodes    54767 spent   250000     420 ms   595864 nodes/s
p016 k 29 depth  5 nodes   169793 spent   250000     327 ms   763969 nodes/s
p017 k 34 depth  4 nodes    30894 spent   250000     304 ms   821091 nodes/s
p018 k 35 depth  3 nodes   107452 spent   250000     257 ms   972548 nodes/s
p019 k 39 depth  4 nodes   147460 spent   147460     107 ms  1382308 nodes/s
p020 k  8 depth  2 nodes    46329 spent   250000     433 ms   576996 nodes/s
positions 20, nodes spent 4451107, total time 8.5 s
nodes/s: median per position 678087, total 523133
checksum a099023dab56f56b
wrote /tmp/bench20.csv
identical
```

**(a)** Three positions ended early, spending fewer nodes than the budget: p002, p008 and p019. Their result lines in the reference give the reason:

```text
p002,E E NE W NE W NW,999997,2,20404
p008,N W SE E SW N SE W SW N,-999996,3,33243
p019,NW W NW,-999995,4,147460
```

Their scores are mate scores ([chapter 1](../01-games-as-search.md#12-minimax-and-negamax)): p002 is a proven win (999 997 is a win at ply 3), p008 and p019 proven losses. Once a proven result is found, the deepening stops (`isMate`), so `spentNodes` counts the iteration's own nodes. Note also the spread of rates: positions late in the game (k = 43–53) run at over a million nodes per second, while the early ones with deep searches (p004, p011, k = 1) run at about 200 000–270 000.

The checksum printed, `a099023dab56f56b`, is the checksum of these 20 lines only, so it is not the reference's `b91caeb2cb8e9026` of all 300; that is why the exercise compares lines with `diff`.

**(b)** Add up the 20 lines. The nodes spent sum to $`4\,451\,107`$ and the printed times to $`8\,508`$ ms, so the total rate is $`4\,451\,107 / 8.508 = 523\,167`$ nodes per second, against the printed **523 133**: the printed milliseconds are rounded, and the tool divides by the unrounded time. The rates are exact enough to recover that time: $\sum_i u_i/\nu_i = 8.5086$ s, and

```math
\nu_{\text{total}} = \frac{\sum_i u_i}{\sum_i u_i / \nu_i} = \frac{4\,451\,107}{8.5086} = 523\,133,
```

the work-weighted harmonic mean of the per-position rates, as section 10.2.2 says it must be (the identity is algebra: the time of position $i$ is $u_i/\nu_i$). For the median, sort the 20 rates; the 10th and 11th are 640 647 (p007) and 715 526 (p010), so the median is $`(640\,647 + 715\,526)/2 = 678\,086.5`$, printed as **678 087**.

**(c)** *The prediction.* The total rate is pulled towards the slow positions, which take most of the time, so doubling the four slowest should move it a lot. The median looks only at the middle of the sorted rates, so changing values below the middle should move it little, unless one of them jumps past the middle.

*The computation.* The four lowest rates are p011 (208 147, 1 201 ms), p004 (269 659, 927 ms), p013 (335 738, 745 ms) and p009 (367 783, 680 ms). Doubling their rates halves their times, so the total time falls from 8.5086 s to 6.7323 s, and

| summary | before | after | change |
|---|---|---|---|
| total rate | 523 133 | 661 159 | +26.4% |
| median rate | 678 087 | 725 546 | +7.0% |
| arithmetic mean of the rates | 714 250 | 773 316 | +8.3% |

The total rate moves most, as predicted: the four positions held 3.55 s of the 8.51 s. The median moves at all only because p009, doubled to 735 566, jumps past the old middle; the new middle pair is 715 526 and 735 566. Had the four doubled rates stayed below 678 087, the median would not have moved.

*The clock.* On a clock every move gets the same time $t$, so position $i$ gets $\nu_i t$ nodes and the nodes per move follow the *arithmetic* mean of the rates (section 10.2.2), which is neither summary. Here it rises by 8.3%, far closer to the median's 7.0% than to the total's 26.4%: speeding up only the slowest positions shortens the benchmark a great deal and buys a clock player little. The total rate is the right yardstick for "how long does this workload take", and the release rule's choice of it was fixed in advance, but it is not "how many more nodes per move on the clock".

(Re-run on 2026-12-19 on the same machine: the 20 result lines are again identical to the reference and the checksum is again `a099023dab56f56b`; the rates differ a little, `median per position 668698, total 520928`, as section 10.2.3 says they will.)

## Exercise 10.6

With the same `/tmp/corpus20.csv` as in exercise 10.5 and the built binary (`B=$(cabal list-bin bot-tune)`), three runs.

**(a) The prediction.** By section 10.5.2 the nursery fills about $\mathcal{A}/\mathcal{N}$ times. The program allocates the same amount in every setting (the same search), and `-A64m` makes the area 16 times the default 4 MiB, so it should make about 16 times fewer collections than `-N`, and hold the most memory, since four capabilities each get 64 MiB. `-N1` has the default area, so about as many collections as `-N`. The checksum should not change: the runtime settings change the speed and nothing else.

**(b) The runs.**

```bash
for a in "-N" "-N -A64m" "-N1"; do
  echo "== $a"
  $B bench /tmp/corpus20.csv --with search-learned-mlp:250000 +RTS $a -s/tmp/gc.txt -RTS | tail -3
  grep -E 'Gen  0|GC      time|MUT     time|Productivity|total memory' /tmp/gc.txt
done
```

The development machine printed (abridged to the summary lines):

```console
== -N
positions 20, nodes spent 4451107, total time 9.8 s
nodes/s: median per position 539598, total 456112
checksum a099023dab56f56b
              32 MiB total memory in use (1 MiB lost due to fragmentation)
  Gen  0      4315 colls,  4315 par    1.025s   0.796s     0.0002s    0.0032s
  MUT     time    9.102s  (  8.911s elapsed)
  GC      time    1.158s  (  0.855s elapsed)
  Productivity  88.7% of total user, 91.2% of total elapsed
== -N -A64m
positions 20, nodes spent 4451107, total time 8.6 s
nodes/s: median per position 673664, total 518393
checksum a099023dab56f56b
             274 MiB total memory in use (2 MiB lost due to fragmentation)
  Gen  0        66 colls,    66 par    0.040s   0.019s     0.0003s    0.0013s
  MUT     time    8.589s  (  8.569s elapsed)
  GC      time    0.047s  (  0.024s elapsed)
  Productivity  99.4% of total user, 99.7% of total elapsed
== -N1
positions 20, nodes spent 4451107, total time 8.9 s
nodes/s: median per position 591821, total 502345
checksum a099023dab56f56b
              17 MiB total memory in use (0 MiB lost due to fragmentation)
  Gen  0      4317 colls,     0 par    0.623s   0.631s     0.0001s    0.0031s
  MUT     time    8.176s  (  8.152s elapsed)
  GC      time    0.708s  (  0.716s elapsed)
  Productivity  92.0% of total user, 91.9% of total elapsed
```

Against the predictions: the checksum is the same in all three, as predicted, and `-A64m` holds the most memory (274 MiB, against 32 and 17). The number of collections falls from 4 315 to 66, a factor of $`4\,315 / 66 = 65.4`$, four times more than the 16 the area grew by. `-A64m` is the fastest setting (518 393 nodes per second in total against 456 112, about 14% faster), and its collector time is almost nothing (0.024 s elapsed, productivity 99.7%). `-N1` makes 4 317 collections, about the same as `-N`, and lands in between.

**(c)** Time collecting is the number of collections times the cost of each. The number is set by how often the nursery fills, $\mathcal{A}/\mathcal{N}$: the same allocation and the same 4 MiB area give the same count with one capability or four, 4 315 against 4 317. The cost of each differs. In the `-N` setting every collection is parallel (`4315 par`): it stops and wakes all 4 capabilities to collect a nursery that one thread filled. Per collection that is $`0.855 / 4\,315 = 0.198`$ ms of elapsed time and $`1.158 / 4\,315 = 0.268`$ ms of processor time, against $`0.716 / 4\,317 = 0.166`$ ms and $`0.708 / 4\,317 = 0.164`$ ms for `-N1`, whose collections run on its one thread (`0 par`). The same number of collections, each dearer, is the whole difference in collection time: about 0.14 s of elapsed time on a 9 s run here; on the full corpus, the server's setting spent 11.1% of its time collecting (section 10.5.3).

The factor of 65 is not explained by section 10.5.2, whose model predicts 16, nor anywhere in the repository: the runtime sweep found the same excess on the full corpus (61.6 times fewer collections, worked example 10.9) and left it open. The honest answer is to say so rather than invent a mechanism; a further run with `-A16m` and `-A32m` would show whether the count falls in proportion to the area above some size, and would be the next experiment. (A run of 20 positions is short and noisy; the note's 300-position runs, three of each, are the measurement.)

(Re-run on 2026-12-19 on the same machine: 4 318, 66 and 4 317 collections, 33, 274 and 17 MiB in use, the same checksum `a099023dab56f56b` in all three, and productivity again 91.2%, 99.7% and 91.9% of the elapsed time.)

## Exercise 10.7

A solution (illustration):

```python
import sys

NAMES = ("leafValue", "soEval", "genS", "store", "orderMoves")
lines = open(sys.argv[1]).read().splitlines()
start = next(i for i, l in enumerate(lines)
             if l.strip().startswith("COST CENTRE") and "no." in l and "entries" in l)
best = {}
for l in lines[start + 1:]:
    f = l.split()
    if len(f) < 9 or f[0] not in NAMES:
        continue
    entries, inh_time = int(f[-5]), float(f[-2])
    if entries > best.get(f[0], (0, 0.0))[0]:
        best[f[0]] = (entries, inh_time)
for name in NAMES:
    entries, inh = best[name]
    print(f"{name:10s} inherited {inh:5.1f}%  entries {entries:8d}")
```

Each line of the tree ends with `entries %time %alloc %time %alloc` (individual, then inherited), so the script reads the fields from the right; the source location in the middle may contain spaces in other profiles, but not in this one. Saved as `prof.py`, `python3 prof.py .ai/specs/research/2026-12-15-search-profile/level5-250k.prof` prints, in a fraction of a second:

```console
leafValue  inherited  47.0%  entries  2422214
soEval     inherited  41.3%  entries  2203254
genS       inherited  36.7%  entries   908996
store      inherited   7.5%  entries   689504
orderMoves inherited   5.5%  entries   630094
```

**(a)** These are Figure 10.2's groups: the leaf evaluation (`soEval`) 41%, move generation (`genS`) 37%, the table store 7.5%, ordering 5.5%, and the pre-check as the difference between the whole leaf (`leafValue`, 47.0%) and the evaluation, $47.0 - 41.3 = 5.7$, the figure's "about 5%".

**(b)** A share of the 464.98 s divided by the calls:

- `soEval`: $`0.413 \cdot 464.98 / 2\,203\,254 = 87.2`$ µs per call in the profiled build; divided by 3.1, about **28** µs in the real build.
- `genS`: $`0.367 \cdot 464.98 / 908\,996 = 187.7`$ µs per call; divided by 3.1, about **61** µs.

(Worked example 10.5 found 40.1 µs for the forward pass alone, about half of `soEval`'s 87 µs; the features are most of the rest.)

**(c)** `leafValue` ran $`2\,422\,214 - 2\,203\,254 = 218\,960`$ more times than `soEval`, that is $`218\,960 / 2\,422\,214 =`$ **9.0%** of the leaves never reached the evaluation. Section 10.3.3 says what settled them: the quick pre-check and the threat check (a scoring move, or no move that avoids losing at once), or the budget running out at the leaf.

**(d)** `genS` costs about twice as much per call, but it is called less than half as often, and what matters for Amdahl's law is the share, per-call cost times calls: 36.7% against 41.3%, nearly equal. So (b) alone does not rank them. Three more things weaken it. A call is not a unit of work: one `genS` call generates all the moves of a node, one `soEval` call evaluates one leaf, so "per call" compares different things. Dividing by 3.1 assumes that profiling slows every function alike, and section 10.3.2 says the opposite: small, frequently called functions lose their inlining and look dearest. And the profile predates the rewrites: steps 3 and 4 of section 10.4.3 rewrote the features and the generator, so the shares *now* are what matter, and only a new profile and the unprofiled benchmark can give them (the pitfall of section 10.3.3). Exercise 10.2 does this estimate for the forward pass.
