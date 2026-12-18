# Solutions to chapter 12

Solutions to the pen-and-paper and code exercises of [chapter 12](../12-research-method.md). The check-yourself answers are in the chapter, under each question. The code outputs below were produced at the book pin on the project's development machine; once `bot-tune` was built, each command ran in under a second.

## Exercise 12.7

**(a)** With $\alpha = 0.025$ per test and four independent tests, the chance that at least one passes when there is no effect is $1 - 0.975^4 = 1 - 0.903688 = 0.0963$ (worked example 12.1).

**(b)** Solve $1 - (1 - \alpha')^4 = 0.025$: $(1 - \alpha')^4 = 0.975$, so $1 - \alpha' = 0.975^{1/4} = 0.993691$ and $\alpha' = 0.00631$. Each test would need a one-sided level of about 0.63%, which for a normal statistic means a lower end at about 2.49 standard errors instead of 1.96. (This is the Šidák correction; the simpler Bonferroni correction divides by the number of tests, $0.025/4 = 0.00625$, almost the same.)

**(c)** Because a pass would not have released anything. In every opening run a pass only opened the next step (a book, or a timed match), and the opening brief required any release to pass a timed match "committed before the match"; the last run's rule says so directly: "Rule 1 releases nothing by itself: it only starts a timed match with its own committed release rule." The false-positive rate that matters is that of the whole chain of decisions, and the chain ended in a fresh, independent test whose own rate was 2.5%. A correction would only have made each screening run less likely to find a real but small gain.

## Exercise 12.8

**(a)** At $p = 0.5$, $n = 1600$: $\sigma = \frac{400}{\ln 10}\cdot\frac{1}{0.25}\cdot\sqrt{0.25/1600} = 694.87 \times 0.0125 = 8.69$ Elo. The bar is $b = 1.96 \times 8.69 = 17.02$ Elo. Then $a = (17.02 - 20)/8.69 = -0.343$. The probability of passing is $1 - \Phi(-0.343) = \Phi(0.343) = 0.634$.

**(b)** $\varphi(-0.343) = e^{-0.0587}/\sqrt{2\pi} = 0.3762$. The mean estimate among the passes is $20 + 8.69 \times 0.3762/0.634 = 20 + 5.15 = 25.2$ Elo.

**(c)** At 400 games the passes averaged +43.9, 2.2 times the truth; at 1 600 games they average +25.2, 1.26 times the truth. A larger match has a bar below the true effect, so most matches pass and passing selects little: the winner's curse shrinks as the power grows.

## Exercise 12.9

Each gate's Elo is $400 \log_{10}\frac{k/100}{1 - k/100}$ and its standard error, by the delta method at $p = k/100$, $n = 100$, is $\frac{400}{\ln 10}\cdot\frac{1}{p(1-p)}\sqrt{p(1-p)/100}$.

**(a)**

| gate | score | Elo | SE |
|---|---|---|---|
| iteration 0 (against the all-zero start) | 70/100 | +147.2 | 37.9 |
| iteration 1 | 59/100 | +63.2 | 35.3 |
| iteration 6 | 61/100 | +77.7 | 35.6 |
| iteration 8 | 61/100 | +77.7 | 35.6 |

The chain's total is +365.8 Elo, with standard error $\sqrt{37.9^2 + 35.3^2 + 35.6^2 + 35.6^2} = 72.3$ under independence. (It cannot be compared with the panel's +412, because the panel's zero is the guard-only bot, not the all-zero start.)

**(b)** From iteration 1 to 8 the chain is $77.7 + 77.7 = +155.4$ Elo, SE $\sqrt{2} \times 35.6 = 50.4$, 95% half-width 98.7. The panel puts the two champions at +332 and +412: a difference of +80. The chain is higher than the panel by 75 Elo, within its interval but in the same direction as the overstatement of section 12.3.2.

**(c)** Promotion selects gate matches with high scores, so by section 12.3.2 the promoted gates' estimates are biased upwards, and a chain of them adds the biases: it overstates progress. Part (b) agrees: the chain gives +155.4 where the panel gives +80. Worked example 12.5 showed a chain pointing the *wrong way* (+97.9 against −114), which is what non-transitivity does. This one points the right way but too far. That is the winner's curse of section 12.3.2 at work inside the loop: a candidate is promoted *because* its gate score is high, so the gate scores of promoted candidates are biased upwards, and a chain of them adds the biases. Both lessons say the same: read progress from the fixed reference, not from the chain.

## Exercise 12.10

One possible rule (any rule with the same properties is a correct answer).

- **Question.** Does a network trained from zero by self-play on the 15 features plus the six move-distance features (21 inputs) play better than the released network at level 5's server budget?
- **Validity checks.** (a) At least 25 clusters of starts among the counted seeds; (b) the largest (seat, winner, length) class holds at most 5% of the games; (c) all games finish within the move cut-off. If any fails: no verdict, and the note says which.
- **Statistic.** The new network's Elo against the released network, both inside the search at 500 000 nodes per move with ±15% jitter, 400 games from three random moves on seeds not used before (listed against every earlier range), with the 95% interval from the bootstrap over clusters of starts, as printed by `bot-tune elo`.
- **Actions.** (1) If $L > 0$: a timed release match with its own committed rule. (2) If $L \le 0$ and $U \ge 0$: not proven; no release; the record states $U$ as the bound. (3) If $U < 0$: the new network is worse; the move features do not go into the network.
- **Reported only.** The interval over seeds, the split by seat and by game length, the offline log-loss of the new network, the cost per leaf.

**A fork it closes:** the choice between the intervals over seeds and over clusters (section 12.1.2), and pooling with any earlier run. **A condition it does not cover:** the clock. The verdict is about 500 000 nodes per move; on the server a network with more features may cost more per leaf ([section 7.7](../07-representations.md#77-the-cost-of-a-feature-against-the-speed-of-the-search)) and so search fewer nodes in a second; the release match on the clock must test that.

## Exercise 12.11

```console
$ cabal run -v0 bot-tune -- starts /tmp/starts.csv --random 3 --first 10001 --seeds 200
200 seeds (10001 to 10200), 3 random complete moves from the empty board: 154 distinct starts, 131 clusters (a start and its mirror image), largest cluster 6 seeds
wrote /tmp/starts.csv
$ sha256sum /tmp/starts.csv .ai/specs/research/2026-12-16-opening-clock4/starts.csv
deda30403e86aba024397f1a7884268efd505a982ebe33bb36bf70332f338397  /tmp/starts.csv
deda30403e86aba024397f1a7884268efd505a982ebe33bb36bf70332f338397  .ai/specs/research/2026-12-16-opening-clock4/starts.csv
$ grep -n "deda3040" .ai/specs/research/2026-12-16-opening-clock4/README.md
53:`starts.csv` comes from `bot-tune starts starts.csv --random 3 --first 10001 --seeds 200`. [...] sha256 `deda3040…2f338397` (`deda30403e86aba024397f1a7884268efd505a982ebe33bb36bf70332f338397`).
133:- `starts.csv` sha256 `deda3040…2f338397`, the same as pinned before the run;
```

(Line 53 is shortened here.)

The three digests agree: the code at the pin, given the seeds, produces byte for byte the file the note says was computed before the rule was committed, whose digest it recorded before any game, and the file committed beside the results. So the starts are a function of the seeds, as the note claims, and the committed file is the one the games used.

With `--first 10002` the tool reports 153 distinct starts and 130 clusters, and the digest is `25247e56e9ca468e6328fe4eb263b22d81d468387a2f7ee4b4cc0d7a3bd0346f`, entirely different. Shifting the seeds by one changes one seed out of 200 (10001 leaves, 10201 enters) and every line's seed number, and that is enough to change the whole digest: a digest says "this exact file", not "a similar file".

## Exercise 12.12

```console
$ git log --format='%h %ad %s' --date=iso origin/feat/issue-278-opening-clock4 -- $N
6f4f1ea 2026-12-16 22:37:51 +0100 research(opening): review fixes to the results — the point estimates, the calibration's caveats, matchRequest's index (E50-S01d, #278)
3612fe5 2026-12-16 22:35:52 +0100 research(opening): results — +30 Elo, clusters -5 … +66, rule 2: no opening clock, the opening program stops at "not proven"; a 500k budget plays like the server's 1 s (E50-S01d, #278)
4c174bd 2026-12-16 18:27:06 +0100 research(opening): review fixes before any game — diagnostic on 30 seeds, --no-fallback, L as printed, the node comparison's caveats (E50-S01d, #278)
1f1e3fe 2026-12-16 18:20:58 +0100 research(opening): the opening clock at the server's budget — method and decision rule, before any game (E50-S01d, #278)
$ git diff 4c174bd 84a9a61 -- $N | grep '^@@'
@@ -125,4 +125,68 @@ A smoke run of `oc.sh` on prodesk1, with the budgets divided by 100 and 2 seeds,
$ git diff --numstat 4c174bd 84a9a61 -- $N
65	1	.ai/specs/research/2026-12-16-opening-clock4/README.md
$ git diff --numstat 1f1e3fe 4c174bd -- $N
22	9	.ai/specs/research/2026-12-16-opening-clock4/README.md
$ git diff 1f1e3fe 4c174bd -- $N | grep '^@@'    # the hunk headers of the full diff
@@ -2,7 +2,7 @@
@@ -36,30 +36,36 @@ The coordinator's brief named 9601–9800; S01c had taken them, ...
@@ -76,6 +82,8 @@ With valid games:
@@ -85,6 +93,11 @@ The seed-level interval, the classes counted once, the splits ...
@@ -93,7 +106,7 @@ The seed-level interval, the classes counted once, the splits ...
@@ -105,7 +118,7 @@ offload --where hp-g6 --cpu 3 --mem 3G --est 6h --name e50s0 ...
```

(Long hunk headers shortened with "...". The full diff of the last command, about 60 lines, is summarised below.)

**After the last commit before the games**, one region changed: the hunk at line 125 holds three lines of context and then the only change, "To be added after the run." replaced by the results (`git diff --numstat 4c174bd 84a9a61 -- $N` gives 65 lines added, 1 removed). The method, the decision rule and the known limits are the same at 4c174bd and at the pin.

**Between the rule's first commit and 4c174bd** the review changed the opening paragraph (to name 1f1e3fe and list the review's changes), the method (the diagnostic on seeds 10001–10030 instead of 10001–10060, the calibration's caveats, the job's `--no-fallback` flag and the time estimate, the "Overheads cancel" bullet, the start file's SHA-256, and an expectation "written down before the run"), the known limits (two bullets on how node mode differs from clock mode), and inside the decision rule it added how $L$ is read ("as printed by `bot-tune elo` (whole Elo). A printed L of +0, 0 or −0 counts as L ≤ 0") and the sentence on the third test. Rules 1 and 2 and the validity checks did not change. The note's first paragraph discloses most of these, the caveats broadly, but not the added digest: "the diagnostic on 30 seeds instead of 60, the calibration's benches one after the other, `--no-fallback`, how L is read, and the caveats on the node comparison."

The match began at 17:27Z, that is 18:27 Central European Time, the minute of 4c174bd; the results commit, 3612fe5, has 4c174bd as an ancestor. The claim "committed and pushed before any game" is consistent with the history; that the server received 4c174bd before the job started is the author's statement, checked against the job's start time in the note.

## Exercise 12.13

A script (standard library only; run from the repository root):

```text
import csv, re, subprocess, sys

D = ".ai/specs/research/2026-12-16-opening-clock4"
which = sys.argv[1] if len(sys.argv) > 1 else "clusters"

out = subprocess.run(
    ["cabal", "run", "-v0", "bot-tune", "--", "elo", f"{D}/oc.csv",
     "--anchor", "search-learned-mlp:500000", "--boot", "1000", "--clusters", f"{D}/starts.csv"],
    capture_output=True, text=True, check=True).stdout

# The deep opening's rows: the first is the seed table, the second the cluster table.
rows = [l for l in out.splitlines() if l.startswith("| ") and "+open:" in l and "…" in l]
row = rows[1] if which == "clusters" else rows[0]
lo, hi = re.search(r"([+-]?\d+) … ([+-]?\d+)", row).groups()
L, U = int(lo), int(hi)

with open(f"{D}/starts.csv", newline="") as f:
    clusters = len({r["cluster"] for r in csv.DictReader(f)})
with open(f"{D}/classes.out") as f:
    share = float(re.search(r"largest class: \d+ games, ([\d.]+)%", f.read()).group(1))

print(f"interval over {which}: {L} … {U}; clusters {clusters}; largest class {share}%")
if clusters < 25 or share > 5.0:
    print("no verdict")
elif L > 0:
    print("rule 1: the release route goes ahead")
else:
    print("rule 2: no opening clock (not proven)" + ("; the deep opening measurably loses" if U < 0 else ""))
```

Output:

```console
$ python3 rule.py
interval over clusters: -5 … 66; clusters 131; largest class 3.5%
rule 2: no opening clock (not proven)
$ python3 rule.py seeds
interval over seeds: -2 … 65; clusters 131; largest class 3.5%
rule 2: no opening clock (not proven)
```

The script reaches the note's verdict, "rule 2, no opening clock", from the committed files alone. Over seeds the verdict does not change here, because the interval over seeds (−2 … +65) also reaches below zero: with 131 clusters for 200 seeds, most clusters hold one or two seeds, so the two intervals are close. In the confirmation run, with 29 clusters, they were not (+5 … +79 over seeds, −2 … +86 over clusters), and the choice of interval would have changed the verdict: that is why the rule names it. Writing a rule as code is a good test of its wording: every place where the script needs a choice the note did not make (which table, how "−0" is read) is a place where the rule was ambiguous.
