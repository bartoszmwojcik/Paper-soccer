# Solutions to chapter 12

Solutions to the pen-and-paper and code exercises of [chapter 12](../12-research-method.md). The check-yourself answers are in the chapter, under each question. The code outputs below were produced at the book pin (84a9a61); once `bot-tune` was built, each command ran in under a second.

## Exercise 12.1

**(a)** Four independent tests at level $\alpha'$ give at least one false "go" with probability $1 - (1 - \alpha')^4$. Setting this to 0.025: $(1 - \alpha')^4 = 0.975$, so $1 - \alpha' = 0.975^{1/4} = 0.993691$ and $\alpha' = 0.00631$, about 0.63% per test. The lower end of the interval must then lie $z$ standard errors above zero with $\Phi(z) = 1 - 0.00631 = 0.99369$. The table of Appendix A has $\Phi(2.4) = 0.9918$ and $\Phi(2.5) = 0.9938$; interpolating, $z \approx 2.4 + 0.1 \times (0.99369 - 0.9918)/(0.9938 - 0.9918) = 2.4 + 0.1 \times 0.945$, so about 2.49 standard errors instead of 1.96. (This is the Šidák correction; the simpler Bonferroni correction, $0.025/4 = 0.00625$, is almost the same.)

**(b)** No correction was needed for the decision that matters. A "go" in any of the four runs released nothing: the last run's rule 1 "only starts a timed match with its own committed release rule", and the confirmation run's rule 3 ("not settled") only named a follow-up run. The decision to *release* would have been taken by a fresh match, on new seeds, with its own rule fixed in advance, so its false-positive rate is that one match's 2.5%, however many screening runs came before it. The four screening runs only decided whether to spend more games. What a correction would have cost is power: each screening run would have needed its lower end 2.49 rather than 1.96 standard errors above zero. For a true +20 Elo in a 400-game match ($\sigma = 17.37$, worked example 12.4) the chance of passing falls from $\Phi(20/17.37 - 1.96) = \Phi(-0.809) = 0.209$ to $\Phi(1.151 - 2.49) = \Phi(-1.34) \approx 0.09$: the screening would have missed a small real gain more often, to guard a rate the release match already guarded.

**(c)** Any error that all four runs share. All four played level 5 against itself at node budgets, from the project's own starts, on the same kind of machine (the conditions $C$ of section 12.4.2). A bias common to all of them, such as the few distinct lines from the empty board that inflated row 16, moves every test the same way; four tests then agree because they share the flaw, not because the effect is real. Lowering $\alpha$ divides the noise, not the bias. The cure is a test of another kind: games that differ (rows 17–19), or the clock instead of node budgets.

## Exercise 12.2

**(a)** At $p = 0.5$, $n = 1600$: $\sigma = \frac{400}{\ln 10}\cdot\frac{1}{0.25}\cdot\sqrt{0.25/1600} = 694.87 \times 0.0125 = 8.69$ Elo. The bar is $b = 1.96 \times 8.69 = 17.02$ Elo. Then $a = (17.02 - 20)/8.69 = -0.343$. The probability of passing is $1 - \Phi(-0.343) = \Phi(0.343) = 0.634$.

**(b)** $\varphi(-0.343) = e^{-0.0587}/\sqrt{2\pi} = 0.3762$. The mean estimate among the passes is $20 + 8.69 \times 0.3762/0.634 = 20 + 5.15 = 25.2$ Elo.

**(c)** At 400 games the passes averaged +43.9, 2.2 times the truth; at 1 600 games they average +25.2, 1.26 times the truth. A larger match has a bar below the true effect, so most matches pass and passing selects little: the winner's curse shrinks as the power grows.

## Exercise 12.3

**(a)** A gate score of $k$ of 100 is $400 \log_{10}\frac{k/100}{1 - k/100}$ Elo, with standard error by the delta method ([section 3.6.2](../03-measuring-strength.md#362-the-mathematics-from-score-noise-to-elo-noise)) $\frac{400}{\ln 10}\cdot\frac{1}{p(1-p)}\sqrt{p(1-p)/100}$ at $p = k/100$. For 61 of 100: $400 \log_{10}(0.61/0.39) = 400 \times 0.1943 = +77.7$ Elo, and the standard error is $\frac{173.72}{0.2379} \times 0.04877 = 35.6$ Elo.

The chain from iteration 1 to 8 adds the two gates (iterations 6 and 8 in `gates.csv`): $77.7 + 77.7 = +155.4$ Elo, and adds their variances, $\sqrt{2} \times 35.6 = 50.4$, a 95% half-width of 98.7. The panel puts the two champions at +332 and +412: a difference of +80. The chain reads about twice as much; the panel's value lies inside the chain's interval, 75 Elo below its centre.

**(b)** At an even score a 100-game match has $\sigma = \frac{400}{\ln 10}\cdot\frac{1}{0.25}\sqrt{0.25/100} = 694.87 \times 0.05 = 34.74$ Elo. The gate's bar in Elo is $b = 400\log_{10}(0.55/0.45) = 34.86$ (section 6.4.2). For an equal candidate $\Delta = 0$, so $a = (34.86 - 0)/34.74 = 1.003$, which we read as $a = 1.00$: $1 - \Phi(1.0) = 1 - 0.8413 = 0.1587$ and $\varphi(1.0) = e^{-0.5}/\sqrt{2\pi} = 0.6065/2.5066 = 0.2420$. Among the candidates that pass, the mean gate estimate is

$$
0 + 34.74 \times \frac{0.2420}{0.1587} = 34.74 \times 1.525 = 53.0,
$$

about +53 Elo. A chain of two such promotions reads about +106 Elo with no real progress at all, more than the +98 that worked example 12.5's chain read. (The normal model passes an equal candidate with probability 0.159; the exact binomial value of section 6.4.2 is 0.1841, because the gate passes at exactly 55. The approximation is good enough for the size of the bias.)

**(c)** For a candidate truly +40 better: $a = (34.86 - 40)/34.74 = -0.148$, read as $-0.15$. Then $1 - \Phi(-0.15) = \Phi(0.15) \approx 0.5596$ (halfway between the table's 0.5398 and 0.5793) and $\varphi(0.15) = e^{-0.01125}/2.5066 = 0.3945$. The mean among passes is

$$
40 + 34.74 \times \frac{0.3945}{0.5596} = 40 + 24.5 = 64.5,
$$

so about +64.5 Elo per promotion, and a chain of two reads about +129 when the truth is +80, exactly the panel's difference. Of the 75 Elo by which the chain exceeds the panel, selection explains about $129 - 80 = 49$; the remaining $155.4 - 129 = 26$ is about half of the chain's standard error of 50.4, ordinary noise. So the chain and the panel in (a) agree once the selection is allowed for, and the champions really did improve.

Worked example 12.5 is different in kind. There the chain read +97.9 and the panel −114: the panel's champions *declined* against fixed opponents. Selection only inflates the estimates of promoted candidates; it can make a small gain look large, or no gain look like a gain, but it cannot make a measured fall against fixed opponents appear. That needs strength that is not transitive ([section 6.5](../06-self-play.md#65-non-transitivity-beating-the-latest-champion-is-not-beating-all)): each champion beat the one before and still lost ground against the panel.

## Exercise 12.4

One possible rule (any rule with the same properties is a correct answer).

- **Question.** Does a network trained from zero by self-play on the 15 features plus the six move-distance features (21 inputs) play better than the released network at level 5's server budget?
- **Validity checks.** (a) At least 25 clusters of starts among the counted seeds; (b) the largest (seat, winner, length) class holds at most 5% of the games; (c) all games finish within the move cut-off. If any fails: no verdict, and the note says which.
- **Statistic.** The new network's Elo against the released network, both inside the search at 500 000 nodes per move with ±15% jitter, 400 games from three random moves on seeds not used before (listed against every earlier range), with the 95% interval from the bootstrap over clusters of starts, as printed by `bot-tune elo`.
- **Actions.** (1) If $`L > 0`$: a timed release match with its own committed rule. (2) If $L \le 0$ and $U \ge 0$: not proven; no release; the record states $U$ as the bound. (3) If $`U < 0`$: the new network is worse; the move features do not go into the network.
- **Reported only.** The interval over seeds, the split by seat and by game length, the offline log-loss of the new network, the cost per leaf.

**A fork it closes:** the choice between the intervals over seeds and over clusters (section 12.1.2), and pooling with any earlier run. **A condition it does not cover:** the clock. The verdict is about 500 000 nodes per move; on the server a network with more features may cost more per leaf ([section 7.7](../07-representations.md#77-the-cost-of-a-feature-against-the-speed-of-the-search)) and so search fewer nodes in a second; the release match on the clock must test that.

## Exercise 12.5

```console
$ git log --format='%h %ad %s' --date=iso origin/feat/issue-274-opening-confirmation -- $N
33c6fe3 2026-12-16 13:37:42 +0100 research(opening): the next step at the server's new node rate; follow-up seeds 9601-9800 (9401+ taken by E48-S08) (E50-S01b, #274)
8fd64e1 2026-12-16 13:37:21 +0100 research(opening): results — +44 Elo, clusters -2 … +86, rule 3 (not settled); the games now differ (811 of 1 199 positions distinct) (E50-S01b, #274)
af81b35 2026-12-16 07:54:10 +0100 research(opening): review fixes — rule 3's follow-up adds starts (3 random moves), clarifications; starts refuses 0 seeds (E50-S01b, #274)
fd2d5f0 2026-12-16 07:43:46 +0100 research(opening): the confirmation run's method and decision rule, before any game (E50-S01b, #274)
$ git diff --numstat fd2d5f0 af81b35 -- $N
6	5	.ai/specs/research/2026-12-16-opening-confirmation/README.md
$ git diff fd2d5f0 af81b35 -- $N
@@ -2,7 +2,7 @@
-The sections up to **Decision rule** are committed and pushed before any game of the match is played. **Results** is added after the run.
+The sections up to **Decision rule** were committed and pushed (fd2d5f0) before any game of the match was played. The review amended rule 3's follow-up and a few clarifications while the match ran, [...]; rules 1, 2 and the validity checks are unchanged. **Results** is added after the run.
@@ -40,7 +40,7 @@ So S01 showed that the deep opening wins this one matchup [...]
-**Compute.** [...] The estimate is 3–5 h in total.
+**Compute.** [...] The estimate is 4–6 h in total (the first games ran at about 40 s each with 3 at once: about 4.5 h for the match, 1 h for the diagnostic), within the 6–8 h the owner approved; offload's `--est 5h`.
@@ -51,13 +51,13 @@ Committed before any game. [...]
-If either fails, the run gives **no verdict**. The note says which check failed, and the owner decides the next step. Rules 1–3 are not applied.
+If either fails, the run gives **no verdict**. The note says which check failed, and the owner decides the next step. Rules 1–4 are not applied. Check (a) is nearly settled by D1 (29 clusters) and fails only if whole clusters drop out as degenerate; (b) is the real test of whether the games differ.
-3. **Not settled** if L ≤ 0 and E ≥ +35. The gain may be real but smaller than this run resolves. The note recommends 400 more games on seeds 9401–9600 with the same rule on all 800, at about the same cost, before S02. Nothing is built meanwhile.
+3. **Not settled** if L ≤ 0 and E ≥ +35. The gain may be real but smaller than this run resolves. More games from the same 2-move starts would not help much: 200 seeds already reach 54 of the 56 starts, and the clustered interval is limited by the 29 clusters, not by games per cluster. The note therefore recommends 400 more games with **3** random moves (`--random 3`, seeds 9401–9600, several hundred starts), analysed together with these 400 under the same rule, each start its own cluster [...], at about the same cost, before S02. Nothing is built meanwhile.
@@ -69,11 +69,12 @@ The seed-level interval, the classes-once estimate, D2 and the diagnostic are re
+- The 2-move starts are nearly all observed (54 of 56), so the 56 starts are close to the whole population of such openings. [...]
-Job directory `claude-admin@prodesk1:~/e50/s01b/job`, holding `bot-tune` built from this PR and `oc.sh` from this directory:
+Job directory `claude-admin@prodesk1:~/e50/s01b/job`, holding `bot-tune` built from this PR and `oc.sh` and `classes.py` from this directory:
$ git diff af81b35 84a9a61 -- $N | grep '^@@'
@@ -91,3 +91,50 @@ python3 classes.py oc.csv
```

(The full diff is shortened: unchanged context lines are left out and long lines cut at "[...]".)

**(a)** Five lines were replaced and one added, in five places. Two are outside the rule: the opening paragraph (now naming fd2d5f0 and disclosing the amendment) and the compute estimate (3–5 h became 4–6 h, from the speed of "the first games", so the match was already running). One is a new known limit (the 56 two-move starts are nearly the whole population), and one a line of the reproduction recipe. Inside the decision rule, two things changed:

- **Rule 3's follow-up.** "400 more games on seeds 9401–9600 with the same rule on all 800" became 400 games with *three* random moves, analysed together with these under the same rule, with the reason: the 29 clusters, not the games, limit the interval.
- **The validity paragraph.** "Rules 1–3 are not applied" became "Rules 1–4": as first committed, the rule did not say whether rule 4 ($`U < 0`$) applies to invalid games, a small gap in its totality (section 12.1.2). A sentence on how near check (a) is to settled was added.

The validity checks themselves (25 clusters, 5%), the statistic ($E$, $L$ and $U$ over clusters) and the boundaries of rules 1–4 ($`L > 0`$; $E$ against +35; $`U < 0`$) did not change. After af81b35 the note changed in one region only, the **Results** section (47 lines added after line 93).

**(b)** Rule 3, "not settled" ($L = -2 \le 0$, $E = +44 \ge +35$), decided the run, and that is the rule whose text was amended. That makes the amendment more serious than an amendment to a rule that did not fire, but less serious than it first looks: it changed what the region *recommends next*, not where the regions' boundaries lie, so it could not have steered the verdict. It did choose the design of the next experiment (three random moves) while games of this one were running; if the progress lines hinted at the result, that hint could have shaped the follow-up, and only the author's word says it did not matter.

**(c)** The history proves the order and the content: fd2d5f0 is an ancestor of af81b35, and both are ancestors of 8fd64e1 (the results), so the rule as first written existed before the results commit, and the diff shows exactly what the amendment changed. Note that this chain exists only on the study's branch: the main line holds the note as one squashed commit, 9ddff75 (13:52), so `git merge-base --is-ancestor fd2d5f0 84a9a61` fails, and anyone who reads only the main line sees rule and results arrive together (section 12.2.3).

What rests on the author's word:

- that fd2d5f0 was pushed before the job started (the push time is on the server, not in the repository);
- that no Elo or class count had been computed at 07:54. The history even suggests the job was already running then: the **Results** section says the job took 5.9 hours, and the results were committed at 13:37, so the job started at about 07:43 at the latest, within minutes of fd2d5f0. The new compute estimate in af81b35 quotes the speed of "the first games", which confirms it. The note discloses this ("while the match ran"); the history cannot show what was *read*.

The last opening run (section 12.2.3) was stronger: both its commits came before the first game (the job started at 18:27, the minute of 4c174bd), so its claim "before any game" needs only the order of commits and the job's start time. Here an amendment falls inside the run, and the claim "before any result was read" is a statement about a person's attention, which no hash can prove.

**(d)** For example: make the job refuse to start unless the rule file's hash matches a pushed commit, and write that hash and the job's start time into the first line of the committed log; any later edit to the rule then starts a new pre-registration with its own commit, made *before* the job that uses it. Or simply forbid amendments while a run plays: a review that finds a problem stops the job, the rule is amended and pushed, and the games are played again.

## Exercise 12.6

A script (standard library only; run from the repository root, with the `elo` output on its standard input):

```text
import csv, re, sys

R = ".ai/specs/research/2026-12-16-opening-confirmation"
which = sys.argv[1] if len(sys.argv) > 1 else "clusters"
out = sys.stdin.read()                       # the output of bot-tune elo

# The deep opening's rows: the first in the table over seeds, the second over clusters.
rows = [l for l in out.splitlines() if l.startswith("|") and "+open:" in l and "…" in l]
row = rows[1] if which == "clusters" else rows[0]
cells = [c.strip().strip("*") for c in row.strip("|").split("|")]
E = int([c for c in cells if re.fullmatch(r"[+-]?\d+", c)][-1])
L, U = (int(x) for x in re.search(r"([+-]?\d+) … ([+-]?\d+)", row).groups())

with open(f"{R}/starts.csv", newline="") as f:
    clusters = len({r["cluster"] for r in csv.DictReader(f)})
with open(f"{R}/classes.out") as f:
    share = float(re.search(r"largest class: \d+ games, ([\d.]+)%", f.read()).group(1))

print(f"interval over {which}: E = {E}, L = {L}, U = {U}; clusters {clusters}; largest class {share}%")
if clusters < 25 or share > 5.0:
    print("no verdict")
elif L > 0:
    print("rule 1: the opening route goes ahead")
elif U < 0 or E < 35:
    print("rule 2: no book and no opening clock")
else:
    print("rule 3: not settled")
```

The `elo` command prints, among other lines,

```text
| 1 | `search-learned-mlp:250000+open:10:1000000` | +44 | +5 … +79 | 225/400 (56%) |
[...]
| `search-learned-mlp:250000+open:10:1000000` | +44 | -2 … +86 |
```

and the script gives:

```console
$ cabal run -v0 bot-tune -- elo --anchor search-learned-mlp:250000 --boot 1000 --clusters $R/starts.csv $R/oc.csv > /tmp/elo.txt
$ python3 rule.py < /tmp/elo.txt
interval over clusters: E = 44, L = -2, U = 86; clusters 29; largest class 3.8%
rule 3: not settled
$ python3 rule.py seeds < /tmp/elo.txt
interval over seeds: E = 44, L = 5, U = 79; clusters 29; largest class 3.8%
rule 1: the opening route goes ahead
```

Over clusters the script reaches the note's verdict, rule 3, "not settled", from the committed files alone. Over seeds the verdict flips to rule 1, "the opening route goes ahead": the same games, the same rule, two defensible intervals, two different actions. That is the fork in the analysis of section 12.1.2 made concrete, and the reason the rule had to name its interval before the first game. (On the last opening run the two intervals gave the same verdict, because with 131 clusters for 200 seeds most clusters hold one or two seeds; with 29 clusters for 200 seeds they do not.)

Choices the rule's wording left to the script:

- **Which table and which row.** The rule says "L", not "the lower end of the bootstrap over clusters as printed by `bot-tune elo`", and the tool prints two intervals for the same bot.
- **How a printed value is read.** Is $E$ the rounded printed +44 or an unrounded estimate? How would a printed "−0" or "+0" count against "L > 0"? The confirmation rule does not say; the last run's rule added "A printed L of +0, 0 or −0 counts as L ≤ 0" after its review (section 12.2.3).
- **"Clusters among the counted seeds".** The script counts the clusters of the whole start file; strictly it should count only seeds that survive the degenerate-seed filter. Here nothing was dropped ("dropped degenerate seeds: none"), so the two agree, but the script would be wrong on a run that dropped seeds. The `elo` header "29 clusters" counts after the filter and would be the safer source.
- **The order of rules 2 and 4.** Rule 4 says rule 2 applies if $`U < 0`$; since $E \le U$, $`U < 0`$ implies $`E < 35`$, so the order does not matter here, but the script had to decide it.
- **The validity check (b)'s source.** The script trusts the committed `classes.out` rather than recounting the classes from `oc.csv`.
