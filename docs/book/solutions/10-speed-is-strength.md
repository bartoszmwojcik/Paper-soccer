# Solutions to chapter 10

Solutions to the pen-and-paper and code exercises of [chapter 10](../10-speed-is-strength.md). The check-yourself answers are in the chapter, under each question. The code outputs below were produced at the book pin on the project's 4-core development machine; your node rates and times will differ, your result lines and checksums must not.

## Exercise 10.6

**(a)** Split the time $\mathcal{T}$ into the part that changes, $\omega\mathcal{T}$, and the rest, $(1 - \omega)\mathcal{T}$. Making the part $\mu$ times faster divides its time by $\mu$ and leaves the rest alone:

$$
\mathcal{T}' = (1 - \omega)\mathcal{T} + \frac{\omega\mathcal{T}}{\mu}.
$$

The speed-up is the ratio of the times; $\mathcal{T}$ cancels:

$$
q = \frac{\mathcal{T}}{\mathcal{T}'} = \frac{\mathcal{T}}{\mathcal{T}\left((1 - \omega) + \omega/\mu\right)} = \frac{1}{(1 - \omega) + \omega/\mu}.
$$

**(b)** Removing a part entirely is the limit $\mu \to \infty$, $q \to 1/(1 - \omega)$. The whole leaf evaluation: $1/(1 - 0.41) = 1/0.59 = 1.69$. The whole move generation: $1/(1 - 0.37) = 1/0.63 = 1.59$. Neither alone could have given the 2.05 the programme reached; it took work on both, plus the table.

**(c)** Solve $1.156 = 1/((1 - 0.13) + 0.13/\mu)$: $(1 - 0.13) + 0.13/\mu = 1/1.156 = 0.8651$, so $0.13/\mu = 0.8651 - 0.87 = -0.0049$. That would need $\mu < 0$: impossible. With the profile's share, no speed-up of the generator's own work, however large, can give 1.156; the bound is $1/0.87 = 1.149$. The resolution is in [section 10.4.3](../10-speed-is-strength.md#1043-case-study-five-rewrites-each-checked-for-identity): the share was measured before steps 1–3, which made everything else faster. If they left the generator's own work alone, its share before step 4 was $0.13 \cdot 1.158 \cdot 1.020 \cdot 1.175 = 0.180$. Then $0.82 + 0.18/\mu = 0.8651$, $0.18/\mu = 0.045$, $\mu \approx 4.0$: the generator's own work would have become about four times faster, which is possible. The lesson: an Amdahl calculation needs the share *at the time of the change*, not a share measured before other changes (and even then the profile's shares are approximate, as the table step showed).

## Exercise 10.7

**(a)** With $q = q_1 q_2 \cdots q_5$, the gain is $\Delta_2 \log_2 q = \Delta_2 \log_2 (q_1 q_2 \cdots q_5) = \Delta_2 (\log_2 q_1 + \cdots + \log_2 q_5) = \sum_i \Delta_2 \log_2 q_i$, because the logarithm of a product is the sum of the logarithms. Computing step by step and adding gives the same number as computing once for the product.

**(b)** With $\Delta_2 = 119$:

| step | $q_i$ | $\log_2 q_i$ | $119 \log_2 q_i$ |
|---|---|---|---|
| legal mask | 1.158 | 0.2116 | 25.2 |
| forward pass | 1.020 | 0.0286 | 3.4 |
| features | 1.175 | 0.2327 | 27.7 |
| generator | 1.156 | 0.2091 | 24.9 |
| table | 1.282 | 0.3584 | 42.6 |
| **sum** | | 1.0404 | **123.8** |

The sum, about +124 Elo, equals $119 \cdot 1.040 = 123.8$ for the product 2.056, and is close to the +123.3 for the release benchmark's 2.051 (the small difference is the difference between 2.056 and 2.051).

**(c)** If the model held, the first doubling measurement's +22 for 2× would mean $\Delta_2 = 22$, and its +167 for 4× (two doublings) would mean $\Delta_2 = 167/2 = 83.5$. One model cannot give both: the gain from 75 000 nodes was small for the first doubling and large for the second. The model is at best a local description; its slope depends on where you measure it, and the gain comes in steps rather than smoothly.

## Exercise 10.8

**(a)** +119 (+83 … +162): $\mathrm{SE} \approx (162 - 83)/2/1.96 = 79/3.92 = 20.2$. +121 (+81 … +162): $\mathrm{SE} \approx (162 - 81)/2/1.96 = 81/3.92 = 20.7$.

**(b)** The formula $\mathrm{SE}(X - Y) = \sqrt{\mathrm{SE}(X)^2 + \mathrm{SE}(Y)^2}$ needs independent estimates. These two are not: both are ratings against the *same* anchor bot (250 000 nodes, deterministic at its budget), on the *same* seeds (188 counted in each pair), so the same openings. Each seed is played with colours swapped, so an opening's favour to one *seat* cancels within the seed; but an opening in which extra search happens to help a lot (or little) helps both bigger budgets alike against the same anchor, and the bootstrap resamples the same seeds for both. Their errors are therefore positively correlated, and

$$
\operatorname{Var}(X - Y) = \operatorname{Var}(X) + \operatorname{Var}(Y) - 2\operatorname{Cov}(X, Y)
$$

is then *smaller* than the independent formula's $20.2^2 + 20.7^2$, that is, smaller than a standard error of about 28.9. The right tool is the one of [section 3.5.3](../03-measuring-strength.md#353-case-study-the-interval-of-the-faster-level-5): in each bootstrap resample of the seeds, compute both ratings and their difference, and take percentiles of the differences. (Even so, "+2" compares two bots that never played each other; a direct match of 1M against 500k would answer the question best.)

## Exercise 10.9

**(a)** We compute the unit both ways. The old computation adds, to the running sum $-0$, the four one-hot products in order. $w_0 \cdot 0 = 0.5 \cdot 0 = +0$, and $(-0) + (+0) = +0$. Then $w_1 \cdot 0 = +0$: $(+0) + (+0) = +0$; likewise $w_2 \cdot 0$: $+0$. Finally $w_3 \cdot 1 = -0$: $(+0) + (-0) = +0$. The old result is $+0$.

The shortcut "sum plus $w_s$" would give $(-0) + (-0) = -0$. The two differ in the sign of the zero. They compare equal, but they are different bit patterns, and later operations can tell them apart (for example $1/(+0) = +\infty$ and $1/(-0) = -\infty$; and, as the code's comment on `relu` notes, `max 0 v` for zeros of opposite sign depends on the argument order). A checksum over scores computed from them could differ.

**(b)** Line 3 of the excerpt, the guard `ws /= 0`. Since $-0 = 0$ as numbers, `ws /= 0` is false for $w_s = -0$, and line 4 computes the unit the old way, `old i`. The shortcut is used only when $w_s$ is not a zero, which is exactly when the argument of [section 10.4.3](../10-speed-is-strength.md#1043-case-study-five-rewrites-each-checked-for-identity) shows it exact.

## Exercise 10.10

1. Medians: before 218 650, after 436 050; the ratio of medians is $436\,050 / 218\,650 = 1.994$.
2. Worst pairing: $435\,973 / 218\,869 = 1.992$; best: $436\,355 / 218\,561 = 1.996$. This matches the note's "1.992 … 1.996×".
3. Spreads: before $(218\,869 - 218\,561)/218\,650 = 0.14\%$; after $(436\,355 - 435\,973)/436\,050 = 0.09\%$.
4. Paired by run: $435\,973 / 218\,561 = 1.9947$, $436\,050 / 218\,869 = 1.9923$, $436\,355 / 218\,650 = 1.9957$; their median is 1.9947, about 1.995.

The two summaries agree to a tenth of a percent here, because the noise is tiny. In general the ratio of medians lets each build discard its own worst run, whatever round it fell in; pairing assumes that the runs of one round shared conditions, which interleaving makes likely but does not guarantee. Above all, the release rule *fixed* the ratio of medians before the runs, which is what matters ([section 3.7](../03-measuring-strength.md#37-decision-rules-committed-before-the-results)): choosing the summary after seeing both would be a small case of peeking.

## Exercise 10.11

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

Three positions ended early, spending fewer nodes than the budget: p002, p008 and p019. Their result lines in the reference give the reason:

```text
p002,E E NE W NE W NW,999997,2,20404
p008,N W SE E SW N SE W SW N,-999996,3,33243
p019,NW W NW,-999995,4,147460
```

Their scores are mate scores ([chapter 1](../01-games-as-search.md#12-minimax-and-negamax)): p002 is a proven win (999 997 is a win at ply 3), p008 and p019 proven losses. Once a proven result is found, the deepening stops (`isMate`), so `spentNodes` counts the iteration's own nodes. Note also the spread of rates: positions late in the game (k = 43–53) run at over a million nodes per second, while the early ones with deep searches (p004, p011, k = 1) run at about 200 000–270 000.

The checksum printed, `a099023dab56f56b`, is the checksum of these 20 lines only, so it is not the reference's `b91caeb2cb8e9026` of all 300; that is why the exercise compares lines with `diff`.

At level 4's search:

```bash
$B bench /tmp/corpus20.csv --with search-access:250000 \
    --out /tmp/bench20a.csv +RTS -N -A64m -RTS
diff <(grep -E '^p0([01][0-9]|20),' /tmp/bench20a.csv) \
     <(grep -E '^p0([01][0-9]|20),' bench/ref-search-access-250000.csv) && echo identical
```

ends with

```console
positions 20, nodes spent 4482020, total time 9.5 s
nodes/s: median per position 535407, total 470290
checksum b31b38d4974a56c5
wrote /tmp/bench20a.csv
identical
```

The goal-access search is slower per node than level 5 on these positions (470 290 against 523 133 nodes per second in total), and its results, too, are identical to its reference.

## Exercise 10.12

A solution (illustration):

```python
import sys

def fnv1a64(data):
    h = 0xcbf29ce484222325
    for b in data:
        h = ((h ^ b) * 0x100000001b3) % 2**64
    return h

for path in sys.argv[1:]:
    lines = open(path, encoding="ascii").read().splitlines()
    rows = [l for l in lines if l and not l.startswith(("#", "id,", "checksum,"))]
    stated = [l.split(",")[1] for l in lines if l.startswith("checksum,")][0]
    got = "%016x" % fnv1a64("".join(r + "\n" for r in rows).encode("ascii"))
    print(path, len(rows), "rows", got, "stated", stated, "OK" if got == stated else "DIFFERENT")
```

Saved as `/tmp/fnv.py`, `python3 /tmp/fnv.py bench/ref-*.csv` prints:

```console
bench/ref-search-access-250000.csv 300 rows ae3b6f51132c9d18 stated ae3b6f51132c9d18 OK
bench/ref-search-learned-g3-250000.csv 300 rows 669223ac8b4225ea stated 669223ac8b4225ea OK
bench/ref-search-learned-mlp-250000.csv 300 rows b91caeb2cb8e9026 stated b91caeb2cb8e9026 OK
```

Changing the node count of p001 from 73461 to 73462 in a copy (and keeping the old checksum line):

```bash
sed 's/^p001,NE W N,-81,4,73461$/p001,NE W N,-81,4,73462/' bench/ref-search-learned-mlp-250000.csv > /tmp/changed.csv
python3 /tmp/fnv.py /tmp/changed.csv
```

```console
/tmp/changed.csv 300 rows 7b92ca7ec6f95ba5 stated b91caeb2cb8e9026 DIFFERENT
```

A change of one node in one position gives an entirely different checksum, with no visible relation to the old one. That is what makes a 16-digit checksum a useful fingerprint: any difference anywhere shows.

## Exercise 10.13

With the same `/tmp/corpus20.csv` and the built binary (`B=$(cabal list-bin bot-tune)`), three runs:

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

The pattern of [section 10.5.3](../10-speed-is-strength.md#1053-case-study-the-runtime-sweep) reappears on 20 positions. In the plain `-N` setting the nursery is collected 4 315 times, every collection in parallel (`par`), and the collector takes about 9% of the elapsed time. `-A64m` cuts the collections to 66 (a factor of about 65) and the collector's time to almost nothing, and is the fastest setting (518 393 nodes per second in total against 456 112, about 14% faster); it also uses the most memory (274 MiB). `-N1` keeps the number of collections but runs them on one thread (`0 par`), and lands in between. The checksum is the same in all three: the runtime settings change only the speed. (A run of 20 positions is short and noisy; the note's 300-position runs, three of each, are the measurement.)

## Exercise 10.14

A solution (illustration):

```python
import sys
from collections import defaultdict

lines = open(sys.argv[1]).read().splitlines()
start = next(i for i, l in enumerate(lines) if l.strip().startswith("COST CENTRE") and "no." in l)
individual = defaultdict(float)
inherited = {}
for l in lines[start + 1:]:
    f = l.split()
    if len(f) < 9:
        continue
    name, module = f[0], f[1]
    entries, ind_time, inh_time = int(f[-5]), float(f[-4]), float(f[-2])
    individual[module] += ind_time
    if name in ("leafValue", "soEval", "genS", "store", "orderMoves") and entries > 0:
        inherited.setdefault(name, []).append((entries, inh_time))
for module, t in sorted(individual.items(), key=lambda kv: -kv[1])[:6]:
    print(f"{module:28s} {t:5.1f}%")
for name, xs in inherited.items():
    print(name, max(xs))
```

Each line of the tree ends with `entries %time %alloc %time %alloc` (individual, then inherited), so the script reads the last five fields from the right; the source location in the middle may contain spaces in other profiles, but not in this one. `python3 prof.py .ai/specs/research/2026-12-15-search-profile/level5-250k.prof` prints:

```console
PaperSoccer.Bitboard          44.0%
PaperSoccer.Search            25.2%
PaperSoccer.Learned           21.0%
PaperSoccer.Board              4.0%
PaperSoccer.Eval               2.9%
PaperSoccer.Features           0.7%
leafValue (2422214, 47.0)
soEval (2203254, 41.3)
genS (908996, 36.7)
store (689504, 7.5)
orderMoves (630094, 5.5)
```

By module, the bitboard engine's own code is the largest (44%): it serves both the move generator and the features. The inherited times reproduce the chapter's groups: the leaf (`leafValue`, 47.0%) is the evaluation (`soEval`, 41.3%) plus the pre-check (about 5%); move generation (`genS`) 36.7%, the table store 7.5%, ordering 5.5%. The entries say how often each ran: 2.4 million leaves, 2.2 million evaluations, 0.9 million generations, 0.7 million stores. The leaves that never reached the evaluation were settled by the threat check (a scoring move, or no move that avoids losing at once) or cut off when the budget ran out. The two views answer different questions: by module, *whose* code is dear; by inherited time, *which work* is dear.
