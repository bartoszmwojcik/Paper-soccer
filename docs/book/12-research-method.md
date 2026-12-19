# Chapter 12. Lessons on research method

**Prerequisites:** chapters [0](00-preface-and-the-game.md), [3](03-measuring-strength.md), [9](09-where-does-the-bot-lose.md) and [11](11-openings-and-limits.md) (the research-method path of the [README](README.md#reading-paths)); chapters [6](06-self-play.md), [7](07-representations.md), [8](08-diagnosing-a-model.md) and [10](10-speed-is-strength.md) are helpful, not required. From your courses: probability (the normal distribution).
**Reading time:** about 1 hour (plus 1 hour for the exercises).

## Learning objectives

After this chapter you can:

- state a research question as a hypothesis, a measure and a decision rule that maps every possible result to an action, including "no verdict";
- check from a repository's history whether a decision rule was committed before the results, and say what such a check does and does not prove;
- report a negative or "not proven" result with what it still rules out, and explain why reporting only the successes overstates them (the winner's curse);
- list what an experiment must record to be repeated exactly (the code's commit, the seeds, the node budgets, the checksums of its inputs and outputs) and repeat one of the project's runs from that record;
- explain why a fixed reference (a slow correct engine, a control panel, a baseline model) catches errors that a chain of relative comparisons hides;
- describe the project's paths not taken, why each was not taken, and what evidence would reopen it;
- describe the project's division of work between an owner who decides and agents who build, run and write, and name the kinds of error that this way of working lets through.

## Summary

The earlier chapters each taught a technique and showed one of the project's studies that used it. This chapter steps back and looks at the studies together, as a method. The project asked narrow questions; wrote down, before the first game, which result would lead to which decision; committed that rule to its repository so the order could be checked later; and then accepted whatever the rule said, which was most often "no gain" or "not proven". We first make that discipline precise: a decision rule is a function fixed before the data, and the repository's history is the evidence that it was. We then collect the project's verdicts into one table and read what the negative ones bought. Three habits complete the method: honesty about the project's small scale, a record from which every run can be repeated, and fixed references against which errors become visible. The chapter ends with the roads the project chose not to take (AlphaZero-style search with a policy network, temporal-difference learning, learning from the raw board) and with the way the work was organised, an owner and a team of AI agents, including an error that survived from a research note into the record until this book found it.

## 12.1 Questions, hypotheses and decision rules

### 12.1.1 Intuition: the bet written on the slip

At a racecourse you write your bet on a slip before the race and hand it in. Nobody accepts a bet after the horses have crossed the line, and nobody lets you write "the grey one, or the one that wins, whichever comes first". The slip makes three things explicit: what you think will happen, how it will be judged (the official result, not your impression), and what you get in each case.

A good experiment has the same three parts. The **question** names one thing you want to know. The **measure** says exactly what number will be read and how it will be computed. The **rule** says, for every number the measure could produce, what you will do next. Written in that order and before the data exist, the three parts make the result *mean* something: it can surprise you, and it can say no.

### 12.1.2 The mathematics: a rule is a function fixed before the data

Let an experiment produce data $X$, from which the measure computes a statistic $T(X)$: for the project, usually an Elo difference $\hat D$ and its 95% interval $(L, U)$, or a difference of log-loss with its interval. Let $\mathcal{A}$ be the set of actions open to us afterwards: release a bot, build an opening book, start a follow-up run, stop.

**Definition.** A **decision rule** is a function $d$ from the possible values of the statistic to the actions, $d: T \mapsto a \in \mathcal{A}$, written down before $X$ is observed. Equivalently, it is a partition of the space of possible results into regions, one per action. A **hypothesis** is the statement whose truth the regions are meant to track: "a deeper search in level 5's first ten moves wins at the server's budget".

Three properties make a rule usable.

1. **It is total.** Every possible result falls in some region. The project's rules usually begin with a region for *invalid* data: "If either fails, the run gives **no verdict**." A rule without that region forces a verdict out of a broken run.
2. **It is unambiguous.** Two readers applying it to the same result reach the same action. Wording like "first by point estimate" is ambiguous when two bots are level within the noise, and section 12.2.3 shows what happened when a rule was.
3. **It is fixed before the data.** This is what makes its error rates true. [Chapter 3](03-measuring-strength.md#372-the-mathematics-error-rates-and-multiple-comparisons) showed that a rule "act if $L > 0$" acts on a true effect of zero with probability about 0.025, and that this guarantee holds *for one test chosen in advance*.

**Several tests.** The project tested the deep opening (the deeper search in level 5's first ten moves, [chapter 11](11-openings-and-limits.md#111-ceilings-measure-the-best-case-first)) four times (rows 16–19 of the table in section 12.3.3), each time with a rule whose "go" region was "the lower end $L$ of the 95% interval is above 0" (the confirmation runs added a "not settled" region inside $L \le 0$, which does not change the chance of a false "go"). If there were no effect at all and the tests were independent, the chance that at least one of $m$ tests passes by luck is $1 - (1 - 0.025)^m$, chapter 3's formula with $\alpha = 0.025$ (one side of the interval).

**Worked example (`worked.py` example 12.1).**

- One test: $1 - 0.975 =$ 0.0250.
- Three tests (the three runs on games that differ): $1 - 0.975^3 = 1 - 0.926859 =$ 0.0731.
- Four tests (with the first match): $1 - 0.975^4 = 1 - 0.903688 =$ 0.0963.

The tests were not independent (the third run pooled its games with the second's), but the dependence moves the numbers one way. Whatever the dependence, the chance of at least one false pass is at most $m\alpha$, here $4 \times 0.025 = $ 0.100, because the probability of a union is at most the sum of the probabilities. And these tests are *positively* dependent (shared games, the same idea); for such tests, roughly normal statistics with positive correlations, the chance is at most the independent value (Slepian's inequality). So 0.0731 and 0.0963 are close to upper bounds. The lesson is in their size: a fourth look at the same idea nearly quadruples the chance of a false "go". The project's last opening note said so in its own rule (the note's names: S01b, S01c and S01d are the confirmation run, its follow-up and the last run itself): "This is the third test of the opening idea (S01b, S01c, S01d), each with its own 95% rule. Rule 1 releases nothing by itself: it only starts a timed match with its own committed release rule." A pass would not have released anything; it would have bought a fresh, independent test.

**Forks in the analysis.** The danger is not only in running several experiments. One experiment can be analysed in several ways, and if the way is chosen after the results are seen, the same inflation happens silently. The confirmation run of chapter 11 is the clearest case: its interval over seeds was +5 … +79, which excludes zero, and its interval over clusters of starts was −2 … +86, which does not ([section 11.3.3](11-openings-and-limits.md#1133-case-study-the-confirmation-run)). Both are defensible statistics. An analyst free to choose after seeing them would have reported a success. The rule had named the clustered interval before the first game, so the verdict was "not settled", and the run that followed was designed to settle it.

> [!TIP]
> **Key idea.** A decision rule turns an experiment from a source of impressions into a test with known error rates. It has to be total (including "no verdict"), unambiguous, and fixed before the data; the number of tests and the choice of statistic belong to the rule too.

### 12.1.3 Case study: the anatomy of a research note

**The question.** How did the project write its experiments down, so that each could be judged by its own rule?

**The method.** We read the research notes under `.ai/specs/research/` at the book pin. Each study is a directory with a `README.md` and its data. The repository has no template file for a research note (the `templates/` directory holds only a template for interview notes, used in the product's early design), yet from the offline comparison of 2026-12-11 on, most notes that test a decision rule follow much the same order of sections (some lack a section or put it elsewhere; the release note, for one, has a "Release rule" and no Known limits):

| Section | What it holds | Written |
|---|---|---|
| Question (or Why) | What is asked, and which earlier result made it worth asking | before |
| Data, Models, Method | The games or positions, the seeds, the bots, the budgets, the exact commands | before |
| Decision rule | The statistic, the validity checks, and the action for each region | before |
| Known limits | What the design cannot show, said in advance | usually before |
| Reproducing | The commands that rebuild every number from committed files | varies |
| Results | The numbers, the verdict "by the committed rule", and "reported only" extras | after |

The first line of the sections written in advance says so. In the note on move-distance features: "The sections up to **Decision rule** were committed before any result was seen. **Results** was added after the runs." The opening notes add the commit that proves it: "The sections up to **Decision rule** were committed and pushed (1f1e3fe) before any game of the match was played." (1f1e3fe is the short form of a commit's name, explained in section 12.2.2.)

**The result.** Here is the decision rule of the last opening run, the one that ended the opening programme, as it stands in the note (its numbering kept; "S01b", "S01c" are the confirmation run and its follow-up, "S02" and "S03" the book and its release match):

```text
Committed before any game. E = the deep opening's Elo against plain level 5. (L, U) = its
95% interval from the bootstrap over clusters, as printed by `bot-tune elo` (whole Elo).
A printed L of +0, 0 or −0 counts as L ≤ 0. This run is analysed alone. It is not pooled
with S01b or S01c, which measured another budget.

Validity first. The games count as differing if both of these hold, as in S01b:
- (a) at least 25 clusters among the counted seeds;
- (b) the largest (seat, winner, length) class holds at most 5% of the games (20 of 400).

If either fails, the run gives no verdict. [...]

1. The release route goes ahead if L > 0. [...]
2. No opening clock if L ≤ 0. The opening program stops at "not proven". [...]
```

(Shortened where marked `[...]`; the full rule is at `.ai/specs/research/2026-12-16-opening-clock4/README.md`, lines 66–87 at the pin.)

Read it against section 12.1.2.

1. **The statistic is named exactly**, down to how a printed "−0" is read. Nothing is left for the analyst to choose: which interval (over clusters, not seeds), which tool, which rounding, and that this run is *not* pooled with the earlier ones.
2. **The validity checks come first** and have their own region: if the games do not differ enough (the danger of [section 11.2](11-openings-and-limits.md#112-games-that-do-not-vary)), the rule gives no verdict at all.
3. **The two action regions cover the rest**: $L > 0$ and $L \le 0$. Even the awkward case is covered: "If U < 0 (the deep opening measurably loses), this rule applies too."
4. **Everything else is "reported only".** The note lists in advance what it will report without letting it change the verdict: "The seed-level interval, the classes counted once, the splits by seat and length, D2, the calibration and the diagnostic are reported, but they do not change the verdict." (D2 is the note's count of distinct positions in the opening, not one of the owner's decisions.)

**What it means.** The note is a contract with its future reader. When the result came in, +30 with an interval over clusters of −5 … +66, the verdict was mechanical: "rule 2, no opening clock. L = −5 ≤ 0." The note then added, under "read alongside the rule (none of this changes the verdict)", that "a real gain of about +20 to +30 Elo is plausible". That sentence is allowed because it is labelled: the reader sees both the rule's verdict and the author's impression, and knows which is which.

> [!WARNING]
> **Pitfall: the rule that leaves a choice.** "We will compare the two bots and see" is not a rule. Neither is a rule that names a 95% interval but not *which* one (over games, seeds or clusters), nor one that says what happens if the result is good but not what happens if it is bad. Each gap is a fork that will be taken after the results are known.

## 12.2 Pre-registration: committing the rule before the results

### 12.2.1 Intuition: the sealed envelope

A magician who predicts the headline of tomorrow's paper seals the prediction in an envelope and hands it to a notary before the paper is printed. The trick convinces only if the audience trusts two things: that the envelope was sealed *before* the paper came out, and that its contents were not changed since. **Pre-registration** is the scientist's envelope: the plan of analysis is deposited somewhere public and tamper-evident before the data are collected. Medicine requires it for clinical trials; psychology adopted it after many published findings failed to repeat.

The project had no notary, but it had something as good: a version-control system, git, whose history is a chain of fingerprints. A rule committed and pushed to a shared server before the first game is an envelope with a postmark.

### 12.2.2 The mathematics: what a commit proves

**A fingerprint of a file.** A **cryptographic hash function** $h$ maps any sequence of bytes to a fixed-length value, its *digest*. SHA-256, the one the project uses for files, gives 256 bits, written as 64 hexadecimal digits. Two properties matter here:

- **It is deterministic**: the same bytes always give the same digest, on any machine.
- **It is hard to invert or collide**: no one knows how to find a second input with a *given* digest faster than by trying inputs one by one, about $2^{256}$ of them; even finding *any* two inputs with the same digest takes about $2^{128}$ tries (the birthday bound, by the pair count of [section 1.6.2](01-games-as-search.md#162-the-mathematics-zobrist-hashing-and-what-the-table-stores): $N$ random digests of $B$ bits form $N(N-1)/2 \approx N^2/2$ pairs, each equal with probability $2^{-B}$, so the expected number of equal pairs is about $N^2/2^{B+1}$; it stays far below 1, and a repeat unlikely, until $N$ nears $2^{B/2}$, here $2^{128}$). Changing a single byte of a file changes the digest completely.

So a digest written down before an event fixes the file's contents at that time: anyone can later recompute $h$ of the file and compare.

**Worked example (`worked.py` example 12.2).** The last opening run fixed its 200 starting positions before any game: the file `starts.csv` "involves no search, so it was computed before the rule was committed", and the note records its digest, abbreviated as deda3040…2f338397. Hashing the committed file today gives

deda30403e86aba024397f1a7884268efd505a982ebe33bb36bf70332f338397

that is 256 bits, 64 hexadecimal digits, whose first and last eight digits are the note's. The file the games were played from is the file in the repository, byte for byte. (Exercise 12.11 regenerates the file from its seeds and hashes it again.)

**A chain of fingerprints.** git names each **commit** (a saved version of the whole repository) by a hash of its content, in this repository SHA-1, 160 bits written as 40 hexadecimal digits and usually abbreviated to the first seven (1f1e3fe is 1f1e3fe51986…). The hash covers the hashes of all its files, the hash of its *parent* commit, the author, a date, and the message. Because a commit contains its parent's hash, and that parent its own parent's, the history is a chain. Changing anything in an old commit changes its hash, and therefore the hash of every commit after it. Three consequences follow.

1. **Order is proved.** If commit $B$ has commit $A$ among its ancestors, $A$ existed before $B$: $B$'s hash depends on $A$'s, and nobody can compute a hash that depends on a value not yet known.
2. **Content is proved.** A commit's hash fixes every file in it. The rule in $A$ is the rule that was there when $A$ was made. (SHA-1 is older than SHA-256 and collisions have been constructed for it on purpose, at great cost; git detects the known attack. For a project's own notes the assurance is ample, and newer git can use SHA-256.)
3. **Wall-clock time is *not* proved by the hash.** The date inside a commit is whatever the author's computer said, and it can be set by hand. What can fix time is the push: the shared server records when it received the commit. For the project, "committed and pushed before any game" *claims* that a server outside the author's control held the rule before the match began; the server's records are not in the repository, so a reader of the repository checks the order of commits, not the push time.

**What pre-registration does not prove.** It proves that *this* rule preceded *these* results. It does not prove that no other experiment was run and dropped, nor that the data were collected as described. Those need other evidence: every study gets a note whether it succeeds or fails (section 12.3), and the data and logs are committed beside the note (section 12.5).

### 12.2.3 Case study: auditing the last opening run

**The question.** The last opening note says its rule was "committed and pushed (1f1e3fe) before any game of the match was played", that a second commit made review fixes "also before any game", and that "the rule is not amended during the run". Is that true?

**The method.** The project merges each study into its main line of history as a single *squashed* commit, which keeps the final content but drops the intermediate commits. At the book pin the main line therefore holds the note only in its final form. The intermediate commits survive on the study's branch, `feat/issue-278-opening-clock4`, whose rule commit the note names by hash (a commit can be found on any branch with `git branch -a --contains 1f1e3fe`). Listing that branch's commits that touched the note gives (dates in Central European Time):

```text
6f4f1ea 2026-12-16 22:37:51 research(opening): review fixes to the results — ...
3612fe5 2026-12-16 22:35:52 research(opening): results — +30 Elo, clusters -5 … +66, rule 2: ...
4c174bd 2026-12-16 18:27:06 research(opening): review fixes before any game — ...
1f1e3fe 2026-12-16 18:20:58 research(opening): the opening clock at the server's budget — method and decision rule, before any game
```

The results section says the run "started at 17:27Z, after 4c174bd". The time 17:27Z is in Coordinated Universal Time, 18:27 in Central European Time: the job's log puts the start of the match in the same minute as the last commit before the games. Then we compare the note as it stood at 4c174bd with the note at the book pin, and ask which parts changed.

**The result.** The comparison has exactly one changed region, under the heading **Results**: the line "To be added after the run." was replaced by 65 lines of results. Everything above it, the method, the decision rule and the known limits, is identical at 4c174bd and at the pin. Between 1f1e3fe and 4c174bd, the review changed the method (a diagnostic on 30 seeds instead of 60, a flag that stops a laptop's job from moving to another machine, the start file's digest, an expectation written down before the run), stated how a printed "−0" is read, added the sentence on the third test quoted in section 12.1.2, and added two known limits; the note's first lines list these changes, except the digest. Rules 1 and 2 and the validity checks are the same in both.

**What it means.** The note's claim is consistent with everything the repository can show (the order of the commits and the unchanged rule; the push time rests on the note and the job's log), and it could be checked because it was *made checkable*: the hash in the note leads to the branch, and the branch's history shows the order. Two weaker cases are worth knowing.

- **An amendment while the games ran.** The first opening note (the ceiling match) says: "The review amended rule 2 and the cost [the cost estimate of the runs] while the match ran and before any of its results was read [...]; rule 1, the go, is unchanged." That is honest and disclosed, but weaker: the claim "before any of its results was read" rests on the author's word, not on the history, because the games were already being played. The confirmation run's note is more precise: "the only results seen by then were the progress lines of the first games in the job log".
- **Squash merges hide the order.** Anyone who reads only the main line sees the rule and the results arrive in one commit. The evidence lives on the branches, and a branch deleted after its merge would take it away. Recording the rule's commit hash in the note was what kept it findable.

> [!WARNING]
> **Pitfall: a rule read two ways.** The success bar for the learned network, decided by the owner on 2026-12-05 (decision D23, written into the specification as its requirement R17; we call it *the success bar*), said a variant passes when, "both by node count and on the 1 s clock, (1) it is first by Elo point estimate and no bot is significantly above it, and (2) its difference to G3 has a 95% interval that excludes zero" (G3 is the project's name for the first linear learned evaluation, then level 5). In the final tournament both network variants were about 105–115 Elo above the first linear learned evaluation, with intervals excluding zero, but they were level with each other: one was first by 2 Elo by node count, the other by 11 on the clock. Decision D38 recorded the problem plainly: "So R17's condition (1), 'first by point estimate', held for neither variant in both measurements when read strictly. Read as D28 assumes, it held for both." (D28, an earlier decision, said which variant ships if *both* pass, so it assumed that both could.) The agent offered the owner the two readings; the owner chose, "in this case and after feedback from players", to make the network trained from zero the new level 5, and recorded the choice as a decision of its own. Nothing was hidden, and the choice was reasonable. But the rule itself did not decide: a person did, after seeing the results. A rule meant to compare one candidate with the field did not say what happens when two candidates tie.

## 12.3 Negative results as results

### 12.3.1 Intuition: the blank on the map

Old maps left unexplored land blank. A blank invites the next expedition to go and look. A map that marks a valley "searched in 1850: no gold" saves every later expedition the trip, and is as valuable as the mark of a mine, although no one celebrates it. Most of the project's studies came back with "no gold": no gain, not proven, slightly worse. Each of them is a marked valley.

A negative result has a second value, which is subtler: if only the successes were written down, the successes themselves would look better than they are. Imagine every expedition that found a few nuggets reporting, and every one that found nothing staying silent. The map would suggest gold everywhere.

### 12.3.2 The mathematics: what a negative verdict rules out, and the winner's curse

**A "not proven" interval still rules things out.** [Chapter 11](11-openings-and-limits.md#1152-the-mathematics-four-outcomes-and-an-equivalence-margin) distinguished the four outcomes of an interval against zero and a margin. When the verdict is "not proven" ($L \le 0 < U$), the lower end says the effect may be zero, but the upper end $U$ still says how large it can plausibly be. Translated into a score with [chapter 3's](03-measuring-strength.md#322-the-mathematics-the-expected-score) expected-score formula $E(D) = 1/(1 + 10^{-D/400})$, an upper end is a ceiling on the share of games the idea could win against the bot without it.

**Worked example (`worked.py` example 12.3).** The three opening runs on games that differ ended with upper ends +86 (two random moves), +44 (pooled with three random moves) and +66 (at the server's budget). As scores:

- $E(86) = 1/(1 + 10^{-0.215}) = 1/(1 + 0.6095) =$ a score of at most 62.1%;
- $E(44) = 1/(1 + 10^{-0.11}) = 1/(1 + 0.7762) =$ a score of at most 56.3%;
- $E(66) = 1/(1 + 10^{-0.165}) = 1/(1 + 0.6839) =$ a score of at most 59.4%.

So the pooled run says the deep opening at that budget wins, plausibly, no more than about 56 games in 100 against plain level 5. The rule, not this bound, decided against the book; but the bound says how much the decision plausibly cost at most (with 95% confidence, not certainty), since a book could only reproduce the deep opening.

**The winner's curse.** Suppose an idea has a true effect $\Delta$ and is tested by a match whose estimate $\hat D$ is approximately normal with mean $\Delta$ and standard error $\sigma$. A result is "reported" only when its interval excludes zero from above, that is when $\hat D > b$ with $b = 1.96\,\sigma$. (Here $\Delta$ is a true effect, not the log-loss margin of section 12.3.3.) Among the reported results, the average estimate is not $\Delta$ but

$$
E[\hat D \mid \hat D > b] = \Delta + \sigma\,\frac{\varphi(a)}{1 - \Phi(a)}, \qquad a = \frac{b - \Delta}{\sigma},
$$

where $\varphi(z) = e^{-z^2/2}/\sqrt{2\pi}$ and $\Phi$ are the standard normal density and distribution function. The derivation: write $\hat D = \Delta + \sigma Z$ with $Z$ standard normal; the event $\hat D > b$ is $Z > a$; and given $Z > a$, $Z$ has density $\varphi(z)/(1 - \Phi(a))$ on $z > a$, so $E[Z \mid Z > a] = \int_a^\infty z\,\varphi(z)\,dz \,/\, (1 - \Phi(a))$. Since $\varphi'(z) = -z\,\varphi(z)$, the integral is $[-\varphi(z)]_a^\infty = \varphi(a)$. The ratio $\varphi(a)/(1 - \Phi(a))$ is positive, so the passing estimates are always too high on average.

**Worked example (`worked.py` example 12.4).** A true gain of +20 Elo, a 400-game match at about an even score. By [chapter 3's delta method](03-measuring-strength.md#362-the-mathematics-from-score-noise-to-elo-noise) the standard error is $\sigma = \frac{400}{\ln 10} \cdot \frac{1}{p(1-p)} \cdot \sqrt{p(1-p)/n}$ at $p = 0.5$, $n = 400$: $\sigma = 173.72 \times 4 \times 0.025 =$ 17.37 Elo.

1. The bar: $b = 1.96 \times 17.37 =$ 34.05 Elo.
2. $a = (34.05 - 20)/17.37 =$ 0.809.
3. The probability of passing is $1 - \Phi(0.809) =$ 0.209, about one match in five, as [chapter 11](11-openings-and-limits.md#1142-the-mathematics-power-detectable-effects-and-sample-size) found.
4. The two values the formula needs: $\varphi(0.809), 1 - \Phi(0.809) =$ 0.2877, 0.2093 (that is, $\varphi(0.809) = e^{-0.327}/2.5066 = 0.2877$, and the tail as in step 3).
5. The mean estimate among the passes: $20 + 17.37 \times 0.2877/0.2093 =$ +43.9 Elo.

A world that reports only passing matches would believe this idea is worth about +44, more than twice its true +20. Reporting the four matches in five that failed, with their estimates, is what lets a reader average over all of them and recover the truth.

### 12.3.3 Case study: the project's verdicts side by side

**The question.** Taken together, what did the project's committed rules say, and what did the negative verdicts buy?

**The method.** We collected every study in chapters 3 and 6–11 whose decision rule was committed before its games, fits or playouts, and wrote each as a row: the question, the rule in brief (the full rule is in the linked section), the result the rule reads, and the verdict as the note states it. The intervals are 95% intervals. In the offline rows $\Delta$ (or $\delta$ in the notes) is the margin of 0.00283 of log-loss, a third of the gap between the linear model and the network ([section 7.3.3](07-representations.md#733-case-study-the-offline-comparison-of-2026-12-11)); a negative difference of log-loss means the new model predicts better.

**The result.**

| # | Study (date) | Question | Rule, in brief | Result | Verdict |
|---|---|---|---|---|---|
| 1 | [The stricter gate](06-self-play.md#643-case-study-a-stricter-gate) (2026-12-11) | Does a stricter gate keep weaker champions out? | Default if the new run's best champion scores at least +359 in its control match and none falls back | +364 (+303 to +436), then +355 | **adopted**, "met narrowly" |
| 2 | [The node matrix](07-representations.md#733-case-study-the-offline-comparison-of-2026-12-11) (2026-12-11) | Can a raw picture of the board replace the 15 features? | Holds if the upper end of the difference of log-loss is at most $\Delta$ | +0.00864 (+0.00504 to +0.01228); +0.00713 (+0.00347 to +0.01073) | **does not hold**; "the idea [...] stops here" |
| 3 | [Are early positions decided?](08-diagnosing-a-model.md#813-case-study-are-early-positions-decided) (2026-12-12) | Do early positions have values, or are they coin flips? | Decided if the lower end of the early spread of true values is at least 0.10 | 0.158 (0.117 to 0.188) | **decided**; without seven forced positions, inconclusive ([section 9.1.3](09-where-does-the-bot-lose.md#913-case-study-the-chain-of-assumptions-behind-the-early-game-programme)) |
| 4 | [Six move features](07-representations.md#753-case-study-six-features-in-place-of-fifteen-2026-12-12) (2026-12-12) | Can six move-distance features replace or add to the 15? | Replace: upper end at most $\Delta$; add: whole interval below 0; the fitted bot better, level or worse | replace: +0.00071 (−0.00173 to +0.00304); add: −0.00419 (−0.00538 to −0.00304); fitted bot −95 (−140 to −51) | **"a promise, through one door of the three"** (adding); replacing "not supported" |
| 5 | [Relative distance](07-representations.md#763-case-study-the-owners-correction-tested-2026-12-13) (2026-12-13) | Is $\mu/N_{\text{free}}$ a better relative distance? | As row 4, and the network decides between the two readings | network level (+0.00032, −0.00063 to +0.00129); bots −66 and −78 | **"Neither, where it matters"** |
| 6 | [Step 0](08-diagnosing-a-model.md#833-case-study-step-0-is-the-teacher-sharper-early) (2026-12-13) | Is a deep search a sharper teacher than the network early in the game? | Passes if its correlation with the playouts and its distance from 50% both beat the network's (0.4622, 0.0200) | 0.649 and 0.0465 at 200 000 nodes | **pass**, but hollow: seven forced wins carried it |
| 7 | [Move ranking](08-diagnosing-a-model.md#843-case-study-the-move-ranking-study) (2026-12-13) | Does the network order early moves as the playouts do? | No gap if its rank agreement reaches 0.75 of the noise ceiling | ceiling 0.238; the network at 0.18 of it, its search at 0.40 | **ranking gap in both** |
| 8 | [More of the same games](08-diagnosing-a-model.md#853-case-study-more-of-the-same-games-and-other-bots-positions) (2026-12-13) | Does more self-play data help? | Better and worth matches if the interval is below 0 and the gain at least $\Delta$ | −0.00101 (−0.00182 to −0.00022) | **better, small**; early: no change |
| 9 | [Other bots' positions](08-diagnosing-a-model.md#853-case-study-more-of-the-same-games-and-other-bots-positions) (2026-12-13) | Do other bots' games add to that? | No effect if the interval contains 0 | +0.00004 (−0.00036 to +0.00045) | **no effect** |
| 10 | [Extra targets](08-diagnosing-a-model.md#863-case-study-future-goal-access-as-extra-targets) (2026-12-13) | Does predicting future goal access improve the value? | Hurt if the lower end is above 0 | +0.00079 (+0.00047 to +0.00109) | **hurt** |
| 11 | [The retreat bot as a control](09-where-does-the-bot-lose.md#963-case-study-the-retreat-bot-as-a-control-and-the-choice-of-the-next-step) (2026-12-13) | Does a bot of another style find a blind spot? | In line with its placement if it scores 3 to 18 of 60 | 8 of 60 | **in line** (a reference for later champions) |
| 12 | [The first doubling measurement](09-where-does-the-bot-lose.md#923-case-study-measurement-1-more-nodes-and-nothing-else) (2026-12-14) | Is twice the search worth at least +35 at 75 000 nodes? | Three rules; the first: pays at 2× if the gain is at least 35 and its lower end above 0 | 2×: +22 (−16 to +61); 4×: +167 (+132 to +208) | **pays only at 4×**, at the wrong operating point |
| 13 | [The second doubling measurement](09-where-does-the-bot-lose.md#933-case-study-the-clock-probe-and-measurement-1b) (2026-12-14) | The same, at 250 000 nodes, the budget a clock probe found then (later corrected to about 500 000, [section 9.3.3](09-where-does-the-bot-lose.md#933-case-study-the-clock-probe-and-measurement-1b)) | The same rules (also "pays only at 4×" and "saturates") | 2×: +119 (+83 to +162) | **pays at 2×** |
| 14 | [Where losses begin](09-where-does-the-bot-lose.md#953-case-study-measurement-2b-where-level-5s-losses-begin) (2026-12-14/15) | When do level 5's lost games fall behind? | Early if the first clearly-behind point is at move 20 or before | cause point at move 10 | **early** |
| 15 | [The faster level 5](03-measuring-strength.md#373-case-study-the-release-rule-of-the-faster-level-5) (2026-12-16) | Is the faster build a safe replacement? | Speed-up at least 1.1 with identical checksums; release unless the whole interval is below 0 | 2.05×; +60 (+28 to +98) | **released** |
| 16 | [The opening's ceiling](11-openings-and-limits.md#1113-case-study-the-openings-ceiling) (2026-12-15) | Does a deeper search in the first ten moves win from the empty board? | Build the book if the lower end is above 0 | +63 (+37 to +92) | **"build the book"**; the games were few distinct lines, and the book was not built |
| 17 | [The confirmation run](11-openings-and-limits.md#1133-case-study-the-confirmation-run) (2026-12-16) | Does the gain hold in games that differ? | Validity checks; go if the clustered lower end is above 0; "not settled" if not but the estimate is at least +35 (then a named follow-up) | +44 (−2 to +86) | **not settled** |
| 18 | [Three random moves](11-openings-and-limits.md#1143-case-study-the-follow-up-with-three-random-moves) (2026-12-16) | The same, with more clusters, pooled | As row 17 | +17 (−10 to +44) | **no book, no opening clock** |
| 19 | [Four seconds](11-openings-and-limits.md#1153-case-study-four-seconds-at-the-servers-budget) (2026-12-16) | Does it win at the server's budget? | Go if the clustered lower end is above 0 | +30 (−5 to +66) | **"not proven"**; the programme stops |

**Reading the table.**

1. **Most verdicts were not "yes".** Of the 19 rows, only two changed what the server runs or how the project trains: the stricter gate (row 1) and the faster level 5 (row 15). Three more passed their rules and were then found weaker than they looked: the decided early positions (row 3), the hollow step 0 (row 6), and the ceiling match whose games barely varied (row 16). Rows 11–14 were measurements of the bot rather than tests of an improvement, and they set the next direction.
2. **Every negative verdict closed a door, and said which.** Rows 2, 5, 7, 9 and 10 ended lines of work on the network's inputs, data and targets; the record says the next step would need a new experiment with a new rule, not a re-reading of the old one. Rows 17–19 closed the opening programme in three steps, each designed from the last one's verdict.
3. **The negatives pointed somewhere.** Together, rows 2–10 showed that neither richer inputs (rows 2, 4, 5) nor more data or extra targets (rows 8–10) gave the network a gain worth a match, and rows 3, 6 and 7 placed its weakness in the early game (chapter 8's conclusion); rows 12–14 showed that more search did help; the project therefore put speed first (row 15), measuring the opening's ceiling in parallel (row 16; the brief allowed both at once), and the runs that settled the opening (rows 17–19) used the faster build. Without the negatives on record, the path from row 2 to row 15 would be invisible.
4. **Two corrections came from outside the rule.** Row 12's rule worked, but at the wrong operating point; row 16's rule worked, but on games that barely differed. In both cases the project noticed because it looked at *how the data were made*, not only at the statistic, and ran a new experiment instead of reinterpreting the old one: the same rule at the right operating point (row 13), and a new rule on games that differ (row 17).

**What it means.** The table is what "negative results as results" looks like in practice: each row has a hypothesis, a rule fixed in advance, data and a verdict, and most of the verdicts are "no", "not proven" or "yes, but smaller than hoped". The project's knowledge is the whole table, not the two rows that shipped.

## 12.4 Small-scale honesty

### 12.4.1 Intuition: a survey of one village

A survey of one village, done carefully, tells you a great deal about that village and something about villages like it. It does not tell you about the country. The honest report says which village, how many people, and what was asked, and stops its claims there. The project is one village: one game, one board size, a handful of bots, matches of hundreds of games, a 4-core development machine, a laptop and about a day of rented computing. Its findings are real findings about that village.

### 12.4.2 The mathematics: the population a result is about

An estimate is always an estimate *of something under some conditions*. Write a match's result as an estimate of the expected score

$$
\mu(C) = E[\,Y \mid C\,],
$$

where $Y$ is the score of one game and $C$ lists the conditions the games were drawn from: the two bots, their node budgets or clock, the way games start, the board, the machine (for timed games). The interval of [chapter 3](03-measuring-strength.md#35-confidence-intervals-and-the-bootstrap) is an interval for $\mu(C)$ with *this* $C$. Nothing in the statistics licenses a claim about $\mu(C')$ for other conditions $C'$; that needs an argument, or another experiment. [Chapter 9](09-where-does-the-bot-lose.md#93-the-operating-point) called the conditions that matter in use the *operating point*, and showed a measurement made at the wrong one.

Two other limits come from the chapters on measurement and need only a reminder here:

- **Resolution.** 400 games resolve about ±35 Elo ([section 3.6](03-measuring-strength.md#36-sample-size-and-the-resolution-of-a-match)); a true +20 is found about one time in five, and 80% power needs about 2 369 games ([section 11.4](11-openings-and-limits.md#114-statistical-power)).
- **The effective number of games.** Games that share a start are not independent, and the ceiling match's 400 games were "about 8 effective games by Kish's count" ([section 11.2](11-openings-and-limits.md#112-games-that-do-not-vary)).

Honesty about scale is these three things said in words next to every result: which $C$, how many effective games, and what effect size the experiment could have seen.

### 12.4.3 Case study: how the notes bound their own claims

**The question.** Where do the project's notes say what their results do not show?

**The method.** Most notes have a **Known limits** section, written before the results. We read the one of the last opening run.

**The result.** It lists, among others:

- "Measured against level 5 itself. Humans and other bots reach other positions, so the gain may differ there." (The opponent is part of $C$.)
- "Node budgets, not the clock. The transfer rests on the server's rate (519k nodes/s on an idle prodesk1)." (The machine and its load are part of $C$; prodesk1 is the project's 4-core development machine.)
- "Random first moves are not the server's openings. A human's first moves are not uniform [...]" (The way games start is part of $C$.)
- "400 games resolve about ±35 Elo. A real gain below about +35 may land under rule 2." (The resolution, said before the result.)

The same habit shows in the units the project chose. The learned network's success bar had to hold "both by node count and on the 1 s clock", two different $C$. The release of the faster level 5 played its match on the clock, with the server's runtime settings ([section 3.7.3](03-measuring-strength.md#373-case-study-the-release-rule-of-the-faster-level-5)), because the clock is what players meet. And the whole training budget was 30 rented hours, of which the project used 23.556, about eleven dollars ([section 6.7](06-self-play.md#67-the-compute-budget-of-training)): a scale at which a "no gain" means "no gain that this budget could find", not "no gain possible".

**What it means.** The book follows the same rule: it says "the project found" rather than "machine learning shows". When chapter 7 reports that the raw node matrix lost to the 15 designed features, the claim is about some 11 000 games of this game with this network; with a hundred times the data a richer input might win, and the note itself said that such a test "is a different experiment. It would need its own decision rule written before its results."

## 12.5 Reproducibility: seeds, node budgets, pins and checksums

### 12.5.1 Intuition: a recipe that works in any kitchen

"A pinch of salt, bake until golden" works for the cook who wrote it. A recipe that works in any kitchen gives grams, degrees and minutes, names the brand of flour where it matters, and says what the dough should look like after each step so you can check. A reproducible experiment is such a recipe: it fixes everything that can change the result, and gives checkpoints along the way.

### 12.5.2 The mathematics: a result as a function of its inputs

Think of a run as a function,

$$
\text{result} = f(\text{code}, \text{data}, \text{seeds}, \text{budget}, \text{environment}).
$$

It is reproducible when every argument is fixed and recorded, and when $f$ really is a function: the same arguments give the same result. Each of the project's devices fixes one argument.

| Argument | How it is fixed | Taught in |
|---|---|---|
| code | a commit hash (the book's pin; the binary built "from origin/main 9ddff75", with its SHA-256) | section 12.2.2 |
| data | committed files and their SHA-256 digests | section 12.2.2 |
| seeds | written in the note; ranges checked against every earlier use | [section 0.3.4](00-preface-and-the-game.md#034-determinism-and-seeds) |
| budget | node budgets instead of clocks, so the machine's speed drops out | [section 1.7](01-games-as-search.md#17-node-budgets-clocks-and-nodes-per-second) |
| environment | floating-point operations kept in a fixed order | [section 5.9](05-neural-networks.md#59-floating-point-determinism) |

Two checks close the loop. An **identity checksum** ([section 10.4](10-speed-is-strength.md#104-optimisation-that-keeps-behaviour)) is a fingerprint of a program's *outputs* on a fixed workload; it shows that a faster build still computes the same function. A file digest is a fingerprint of a run's *inputs or outputs*; it shows that the files a later reader has are the files the run used.

**Seeds are a shared resource.** A seed gives the same random choices every time, which is what makes a run repeatable, and also what makes two runs that use the same seeds *not independent*. The project's notes therefore keep a list of the ranges used. The last opening run's reads: "Seeds already used: 7001–7200, 9001–9400: S01, S01b and earlier notes. 9401–9600: E48-S08 (#276). 9601–9800: S01c (#277). [...]" (In the note's shorthand, S01 to S01c are the earlier opening runs, E48-S08 the release match of the faster level 5, and #276, #277 their issue numbers.) Its own range, 10001–10200, was chosen because "no note, run plan or script on any branch of the repository uses 10001–10200 as game seeds (checked with `git grep` over all remote branches)". And a seed is only as random as the generator that uses it: [section 11.2.2](11-openings-and-limits.md#1122-the-mathematics-distinct-games-and-the-effective-number) showed that the project's four seeded opening passes take only 60 values, whatever the seed. Section 12.8 tells what that cost.

### 12.5.3 Case study: the record of one run

**The question.** Could a reader repeat the last opening run, or at least check it, from what the repository holds?

**The method.** We list what the note records, and then repeat the parts that are cheap.

**The result.** The note records:

- **the code**: "The binary is `bot-tune` built from origin/main 9ddff75 on prodesk1 (sha256 `19a2f5e3…2271e2c8`)" (`origin/main` is the shared server's copy of the main line; 9ddff75 a commit on it);
- **the players and budgets**: `search-learned-mlp:500000+open:10:2000000` (the deep opening: 2 000 000 nodes for its first ten moves, then 500 000) against `search-learned-mlp:500000`, each budget jittered within ±15% per move from a seed ([section 9.4](09-where-does-the-bot-lose.md#94-replaying-from-positions-jittered-budgets-as-controlled-variation));
- **the starts**: three random complete moves from the empty board, seeds 10001–10200, and the start file, computed before the rule and its digest recorded before any game;
- **the machine and time**: "one `offload` job on hp-g6, 3 cores, `--no-fallback`", 4.1 hours (hp-g6 is a laptop in the owner's household; `offload` is the project's tool for sending a job to a free computer);
- **the outputs**: every output file committed beside the note, and every output CSV with its digest: "`oc.csv` `fa85047f…e849fbb7`, `bench-500k.csv` `df9c3890…d78f6067`, …" (abbreviations as the note writes them; the full digests are recomputed in seconds with `sha256sum`).

Two parts can be repeated in seconds on a laptop, once `bot-tune` is built ([Appendix E](appendix-e-running-the-code.md)).

> [!NOTE]
> **Run it yourself.** Regenerate the start file and recompute the verdict's interval (each command takes under a second):
>
> ```bash
> cabal run -v0 bot-tune -- starts /tmp/starts.csv --random 3 --first 10001 --seeds 200
> sha256sum /tmp/starts.csv
> D=.ai/specs/research/2026-12-16-opening-clock4
> cabal run -v0 bot-tune -- elo $D/oc.csv --anchor search-learned-mlp:500000 --boot 1000 --clusters $D/starts.csv
> ```
>
> The first prints "200 seeds (10001 to 10200), 3 random complete moves from the empty board: 154 distinct starts, 131 clusters (a start and its mirror image), largest cluster 6 seeds", and the digest is example 12.2's. The `elo` command prints the note's tables, including "+30 | -5 … +66" over clusters: the bootstrap is seeded, so its interval is the same on every machine.

The 400 games themselves took 3.5 hours on three cores and are not something to repeat on a laptop. They do not need to be: the games are in `oc.csv`, and a reader who doubts them can replay any single game, because at a fixed node budget the moves are a function of the position, the budget and the seeds ("A rerun gives the same games").

**What it means.** The record makes the run *checkable* at three levels of cost: recompute the verdict from the games (seconds), regenerate the inputs (seconds), replay the games (hours). Not every result in the project reaches the third level:

- **Timed matches cannot be replayed.** The release match of the faster level 5 was played on the clock ([section 3.7.3](03-measuring-strength.md#373-case-study-the-release-rule-of-the-faster-level-5)). Its games are committed, so its interval can be recomputed, but playing them again would give different games.
- **A record can stay off the main line.** Chapter 9 says that the per-point intervals and the raw replays of the study of where level 5's losses begin "are not in the repository". At the book pin, on the main line, they are not. But they exist on the study's branch, `research/where-it08-loses`: commit 70f5d13 of 2026-12-15 holds the two raw files of replays and the intervals of every point (at move 10, 0.179 to 0.306), and an earlier commit on it, 7798f87, holds a design amendment committed before the run that explains its departures from the plan. Neither reached the main line. A record is only as available as the line of history it is on.
- **Most self-play training data are not committed.** The loop's games were played mostly on a rented machine ([chapter 6](06-self-play.md#63-self-play-and-the-generation-loop)), and the repository deliberately leaves out "the learning loop's raw data and scratch"; "models and logs are committed" (the comment in its `.gitignore`), with the gate and control results and the ledger of rented hours. A reader can check the models and their matches, not refit them from the same rows.

## 12.6 Keeping a reference

### 12.6.1 Intuition: the tuning fork

An orchestra tunes to one note from one instrument before the concert, not by each player matching the neighbour. If each tuned to the one beside them, small errors would add up along the row, and the last violin could be far off without anyone noticing, since everyone agrees with their neighbour. A fixed reference, a tuning fork, does not drift, and every instrument is compared with *it*.

### 12.6.2 The mathematics: a chain drifts, a fixed point does not

Suppose a sequence of models $M_0, M_1, \dots, M_k$ in which each is compared only with the one before, by a match whose Elo estimate $\hat D_i$ of $D_i = R(M_i) - R(M_{i-1})$ has standard error $\sigma_i$. The chain's estimate of the total change is the sum,

$$
\hat R(M_k) - \hat R(M_0) = \sum_{i=1}^{k} \hat D_i, \qquad \mathrm{Var}\Big(\sum_i \hat D_i\Big) = \sum_{i=1}^{k} \sigma_i^2
$$

if the matches are independent (variances of independent terms add). The error grows like $\sqrt{k}$. Worse, the sum is right on average only if strength is *transitive*, that is, if beating $M_{i-1}$ by $D_i$ means the same against every opponent; [chapter 6](06-self-play.md#65-non-transitivity-beating-the-latest-champion-is-not-beating-all) showed that in self-play it is not. A chain can then be biased, not only noisy. A comparison of each model with a fixed panel has one match's error, whatever $k$, and measures every model on the same scale.

**Worked example (`worked.py` example 12.5).** After the champion of iteration 8 of the network's run, two gates promoted new champions, each with 57 of 100 games against the champion before.

1. One gate, 57 of 100 games: $400 \log_{10}(0.57/0.43)$, so 57/100 is +49.0 Elo.
2. Each gate's standard error is $\sigma_i = \frac{400}{\ln 10}\cdot\frac{1}{0.57 \cdot 0.43}\sqrt{0.57 \cdot 0.43/100} = 708.7 \times 0.0495 = 35.1$ Elo. The chain of two adds the estimates and the variances, $\sqrt{2} \times 35.1 = 49.6$: the chain's estimate is +97.9 Elo, SE 49.6, 95% half-width 97.3 (the sum is +97.9 rather than 98.0 because the unrounded values are added), an interval of about +0.6 to +195.2.
3. The fixed panel of five bots, 300 games per champion, put the champion of iteration 8 (the one before the two gates) at +412 (+359 to +467) and the champion of iteration 16 (the last one promoted) at +298 (+257 to +350): −114 Elo.

The chain said "about +98, give or take 97"; the reference said "−114". The chain's interval lies wholly above 0, the panel's two intervals do not even overlap, and the two answers have opposite signs. Two effects push a chain up. The first is selection: only a candidate with a high gate score is promoted, so the promoted gates' estimates are biased upwards (the winner's curse of [section 12.3.2](#1232-the-mathematics-what-a-negative-verdict-rules-out-and-the-winners-curse); Exercise 12.9 measures it), and selection alone could make a chain of no real progress read +98. But selection cannot produce the panel's −114, a measured decline against fixed opponents by champions that each beat their predecessor: that is what non-transitivity looks like in numbers. The project noticed only because it had the panel ([section 6.5.3](06-self-play.md#653-case-study-the-fall-of-the-networks-run) tells the story).

### 12.6.3 Case study: four references the project kept

**The question.** What did the project keep fixed, so that changes could be measured against it?

**The method and the result.** Four references recur through the book.

1. **A slow, obviously correct engine.** Decision D04, on the first day: "Readable Haskell engine is the reference; bitboard engine must match it move for move." The fast engine is tested against the readable one after every pass of random games ([section 0.2.3](00-preface-and-the-game.md#023-two-engines-for-one-set-of-rules)). The decision names its cost: "two implementations to keep in sync when rules change".
2. **The old code and its outputs.** The speed programme kept the replaced functions for property tests and a file of reference results on 300 fixed positions; every rewrite had to reproduce them exactly, fingerprinted by a checksum ([section 10.4.3](10-speed-is-strength.md#1043-case-study-five-rewrites-each-checked-for-identity)).
3. **A fixed panel of opponents.** Control matches against five bots measured every champion of the self-play loop on one scale, on seeds no model was trained or gated on ([section 6.4](06-self-play.md#64-the-acceptance-gate-and-the-champion)). The panel caught the fall of example 12.5; the chapter also notes its limit: "A panel catches only the weaknesses its members exploit."
4. **Baseline models and calibration points.** Offline comparisons always fitted the simple model beside the new one (the linear model on the 15 features), and chapter 7's comparison first calibrated its offline measure on a known difference in play before trusting it on an unknown one ([section 7.3.3](07-representations.md#733-case-study-the-offline-comparison-of-2026-12-11)).

**What it means.** A reference turns "it seems better" into "it differs from X by this much". It costs something, a second engine to maintain or a panel to play, and the project paid it each time. There is a fifth reference that every study has, and section 12.8 shows it at work: **the code itself**. A note's description of what the code does is a claim; the code is the reference it must agree with.

## 12.7 The paths not taken

### 12.7.1 Intuition: the roads at the fork

A hiker with one day cannot walk every trail. She looks at the map, estimates which trails could reach the summit and what each would cost, picks one, and remembers the others. If her trail ends at a cliff, the others are still there; the map says what she learned about them on the way. Research works the same way. A small project must leave most promising ideas untried, and a good record says which ones, why, and what would make them worth trying.

### 12.7.2 The mathematics: choosing which idea to try

A rough rule for choosing the next experiment compares an idea's expected gain with its cost:

$$
\text{try idea } i \text{ if } \; p_i\,G_i > c_i,
$$

where $p_i$ is the chance it works, $G_i$ the gain if it does (in Elo, say), and $c_i$ its cost (in hours, or in the gain of the best alternative use of those hours). None of the three is known in advance, but each can be bounded, and the project bounded them in three ways.

- **Bound the gain by a ceiling.** An opening book can at most reproduce the deep search it stores, so $G_{\text{book}} \le G_{\text{deep opening}}$, and the deep opening can be measured without building the book ([section 11.1](11-openings-and-limits.md#111-ceilings-measure-the-best-case-first)).
- **Price the gain against a known rate.** Twice the nodes was worth about +119 Elo at level 5's budget ([section 10.1](10-speed-is-strength.md#101-what-speed-is-worth)), so a speed-up of $q$ is worth about $119 \log_2 q$. The speed brief set that beside the training ideas: twice the nodes was worth "more than any training lever tried so far", none of which had shown more than +35. It chose speed first.
- **Estimate the cost before spending.** The training loop measured its speeds before renting a machine ([section 6.7](06-self-play.md#67-the-compute-budget-of-training)).

Applied to the speed programme: a 2.051 times faster search was expected to be worth $119 \log_2 2.051 \approx$ +123 Elo ([chapter 10](10-speed-is-strength.md#1063-case-study-the-release-of-the-faster-level-5) computes it), against training ideas measured at less than +35; the inequality favoured speed by a wide margin. (Here $\log_2 2.051 = 1.036$, and $119 \times 1.036 = 123$.) The release match then measured +60, half the prediction: the rule of thumb was a good guide to the *order* of the options, not to the size of the gain ([section 10.6](10-speed-is-strength.md#106-from-the-benchmark-to-the-games-the-release) discusses the gap).

### 12.7.3 Case study: what the project did not do, and why

**The question.** Which large paths did the project leave untaken, and what did it record about each?

**The method.** We read the specification of the learned evaluation (2026-12-01), the product brief's list of things out of scope, the backlog, and the notes' "not run" statements.

**The result.** The specification's first decision fixed the route: "**Path A**: a learned evaluation inside the existing search. AlphaZero-style policy/value networks with MCTS (path B) are out of scope." The book calls path B **AlphaZero-style search**: one network that outputs both move probabilities (a *policy*) and a value, guiding a Monte Carlo tree search, trained on the search's own move choices ([section 6.9](06-self-play.md#69-alphazero-style-search-with-policy-and-value-networks-theory-not-used-in-this-project) teaches it as theory). The product brief recorded it as an item not in scope, with the condition for revisiting it: "Path B in E34 [the learned-evaluation epic]: policy/value networks with MCTS, or a network on the raw board alone", to be reconsidered "if the MLP stage fails R17". Whether the network stage failed R17 depends on how R17 is read: read strictly, condition (1) held for neither variant (section 12.2.3). The owner's decision D38 accepted the network as level 5, and no one invoked the condition; it was never formally tested.

The table lists the paths not taken, large and small.

| Path | Why not taken | What the project learned on the way | What would reopen it |
|---|---|---|---|
| AlphaZero-style search with a policy and value network | Out of scope from the start; "the raw board (about 400 edges) needs a convolutional network and much more data" | Path A gave the strongest bot; a policy over complete moves is awkward when a position has from 8 to more than 100 000 of them ([section 6.9.3](06-self-play.md#693-in-this-project-path-b-and-why-it-was-not-taken)) | The recorded condition: the network stage failing its bar |
| A policy network alone (a model that proposes moves) | The project learns only values; its search tries every move | The move-ranking study found that neither the network nor its deep search orders early moves as the playouts do ([section 8.4](08-diagnosing-a-model.md#84-move-ranking-as-a-diagnostic)) | Not recorded; the nearest step, a ranking target trained on the search's chosen moves, was planned and not started |
| Temporal-difference learning | Never run, and not argued in the specification; [chapter 6](06-self-play.md#683-in-this-project-why-final-results-and-what-td-would-have-changed) reads the reasons from the design: Monte Carlo targets are facts about real games, and a batch fit is ordinary supervised learning | Early labels are very noisy ([section 8.1](08-diagnosing-a-model.md#81-label-noise-and-the-noise-ceiling)), which is what TD's lower variance addresses | Not recorded; the book's reading: if label noise is again found to be the limit |
| Learning from the raw board | Part of path B | The node matrix, a raw-ish input, lost the network's whole gain offline and cost 3.4 to 5.8 times as much per leaf ([section 7.3](07-representations.md#73-the-node-matrix)) | "A test with more regularisation, or far more games, is a different experiment" |
| Search-score labels in bulk | The cheap first test passed only through seven forced wins ([section 8.3.3](08-diagnosing-a-model.md#833-case-study-step-0-is-the-teacher-sharper-early)) | The deep search is sharper than the network early only where it proves a win | Not run at the pin |
| The opening book and its release match | The deep opening, the book's ceiling, ended "not proven" | The deep opening's gain at 1 000 000 against 250 000 nodes is at most about +44 (the pooled upper end), so a book's is too | "Another point is run only if the owner asks" |
| Speed-ups that change play; parallel search | Parked after the speed programme ([section 10.6.3](10-speed-is-strength.md#1063-case-study-the-release-of-the-faster-level-5)) | Behaviour-preserving speed gave +60 | Not recorded |

**What it means.** A path not taken is not a path proved wrong. Whether AlphaZero-style search would have gone further than path A is unknown: nobody measured it. What the record does show is that each path was set aside *for a stated reason*, often with a condition for coming back, and that several of the small experiments the project did run bear on the large paths it did not (the node matrix on raw input, the move-ranking study on a policy, the noise ceiling on TD). For a student, these are also the natural next projects: each row is a question with a known starting point.

## 12.8 The human–agent workflow as a method

### 12.8.1 Intuition: the principal investigator and the lab

A research laboratory has a principal investigator who chooses the questions, reads the results and decides what comes next, and a team who build the apparatus, run the experiments and write the reports. The investigator cannot redo every measurement; the team cannot decide what the lab is for. The arrangement works when the reports are honest and checkable, and fails in a typical way: an error in a report that nobody re-derives travels upwards into decisions.

The project was run like this, with one difference: the team were AI coding agents. The owner decided what to build and accepted or rejected results; the agents wrote most of the code, ran the experiments and wrote the notes ([section 0.4](00-preface-and-the-game.md#04-the-project-in-one-page)), and reviews, often by another agent, checked a note's method before its games and its results before its merge (section 12.2.3).

### 12.8.2 The mathematics: errors that survive review

Suppose an error enters a report, and the report then passes $k$ checks (a review, a second agent's reading, the owner's reading), each of which catches the error with probability $p$. If the checks are independent, the error survives all of them with probability

$$
P(\text{survive}) = (1 - p)^k,
$$

which falls quickly with $k$: with $p = 0.5$ (for illustration), two checks let through $0.5^2 = 0.25$ of such errors and four checks $0.0625$. But the checks are rarely independent. If a share $s$ of errors lies in a *common blind spot*, one that no checker of this kind looks at (for instance, a claim that every reviewer takes on trust because it sounds like a property of the code), those errors survive every check, and

$$
P(\text{survive}) = s + (1 - s)(1 - p)^k \;\ge\; s .
$$

No number of similar reviews pushes survival below $s$. What lowers $s$ is a check of a *different kind*: recomputing a number instead of reading it, reading the code instead of the note's description of the code, or a reader who lacks the author's context (the cold read of this book's reviews).

What did an error in the blind spot cost? The release of the faster level 5 is the measured case.

**Worked example (`worked.py` example 12.6).** The release match's 188 counted seeds fell into 57 groups that share an opening, 188/57 = 3.30 seeds per opening, so its seeds were not the independent units its bootstrap assumed. (The 200 seeds give 60 distinct openings; the 12 seeds whose games were dropped leave 57 groups among the 188 counted.) Its interval over seeds was +28 … +98; over the groups, +13 … +109 ([section 3.5.3](03-measuring-strength.md#353-case-study-the-interval-of-the-faster-level-5)). The widths are 70 and 96 Elo, a ratio of 1.37: the true uncertainty was about a third larger than reported. Here the verdict did not depend on it: the release rule's guard stopped the release only if the whole interval lay below zero, and neither does. But a rule that required the lower end above zero could have flipped on a smaller gain. (This example measures what an error in the blind spot cost; it does not estimate $s$, which the record cannot give.)

### 12.8.3 Case study: the cycle, and the error that survived into a note

**The question.** How did a piece of work travel from an idea to a result, and where could errors slip through?

**The method.** We trace the path in the repository's own files.

1. **A brief.** An idea is written up as a short *brief* in `.ai/specs/briefs/`: the problem, the direction the owner agreed, the questions answered and those still open, and what is out of scope. The opening brief of 2026-12-15 is typical; its principle, "measure the book's value before building it", is chapter 11's ceiling.
2. **A sceptical review.** A brief can get a review that questions every branch of the plan and records how each finding was resolved; this book's own brief was reviewed so (`2026-12-17-ml-textbook-review.md`), and every resolution is marked in the brief.
3. **Decisions.** Choices that only the owner can make are recorded as numbered decisions, `.ai/specs/research/decisions/D01` to `D38`, each with the same fields: date and owner; "context and the options weighed"; "decision and why"; "consequences, and what would make us revisit it"; and a status. A later decision can supersede an earlier one by name (D38 supersedes D24).
4. **A backlog.** The brief becomes epics and stories in `.ai/specs/backlog.md`. The research stories are phrased as what the owner will learn and how: "The owner reads whether `it08` ranks early children near the noise ceiling, with the rule committed before the results." (`it08` is the project's name for the released network.)
5. **A note, a rule, a run, a review.** An agent writes the note up to its decision rule, commits and pushes it, has it reviewed, runs the experiment (often on another machine through `offload`), and adds the results. A review checks the results before the merge.
6. **The owner reads and decides.** The verdict follows the rule; what comes next is the owner's choice, recorded as a new brief, story or decision.

**The result: an error that survived.** The note of the release match of the faster level 5 says, of its starting positions: "The seeded passes give 200 different openings, as in every earlier clock series." The note was merged with that sentence, and the release's guard was read from its interval. The claim is false. The four opening passes of a seed are chosen by the seed modulo the number of legal passes, so seeds 56 apart usually share their opening; the 200 seeds of the match give only 60 distinct openings ([section 3.5.3](03-measuring-strength.md#353-case-study-the-interval-of-the-faster-level-5); [section 11.2.2](11-openings-and-limits.md#1122-the-mathematics-distinct-games-and-the-effective-number) derives the exact period, 168). The same 60 openings were behind both doubling measurements of [chapter 9](09-where-does-the-bot-lose.md#933-case-study-the-clock-probe-and-measurement-1b), so the second measurement's new seeds replayed the first one's openings. The note had even checked that its seeds were unused, "no research note or committed CSV uses any seed in that range", and that check was right; what nobody checked was what the seeds produce.

The error was found while this book was being written (by the agent drafting chapter 3, under the same review process as every chapter), when it compared the note's claim with the code that chooses the passes, and the committed results showed it: the dropped seeds of the match came in runs 56 apart.

Other kinds of error the record shows:

- **A misread quantity, corrected by a later note.** The follow-up with three random moves read the server's budget as about 250 000 nodes per move, by comparing a budget with a count of the nodes "of the iteration played"; the last opening note measured the like-for-like quantity and corrected it to about 500 000 ([section 11.5.3](11-openings-and-limits.md#1153-case-study-four-seconds-at-the-servers-budget)). The book uses the corrected value.
- **A rule passed by its letter.** The step-0 test of search-score labels passed its rule, but the pass came from seven positions that were forced wins ("All seven are forced wins", says the note): the test measured what its author intended only outside those positions ([section 8.3.3](08-diagnosing-a-model.md#833-case-study-step-0-is-the-teacher-sharper-early)). The note said so, and the bulk labelling the pass would have allowed was not run by the book pin.
- **A rule that did not decide** (D38, section 12.2.3).

**What it means.** The workflow's strength is that everything is written down, so every error above could be found later from the record, and was. Its typical weakness is the fluent, confident report: an agent's note reads as well when a claim is checked as when it is assumed, and a reviewer of the same kind tends to accept the same assumptions (the blind spot $s$ of section 12.8.2). The cures the project used, and this book continued, are checks of a different kind: compare the claim with the code; recompute every number from the committed data (the book's `worked.py` and its accuracy review); and give the text to a reader without the author's context (the cold read). The owner's role is the one no agent can fill: to decide what the project is for, which rule is worth committing to, and what happens when the rule does not decide.

## Key takeaways

- A decision rule is a function from results to actions, fixed before the data. It must be total (including "no verdict"), unambiguous, and name its statistic exactly; every further test or choice of statistic inflates the false-positive rate (three tests at 2.5% each: about 0.0731).
- Pre-registration is checkable in version control: a commit's hash fixes its content and its parents, so a rule in an ancestor of the results commit came first. Record the rule's commit hash in the note; squash merges hide the order.
- Report negative results with what they rule out: "not proven" with an upper end of +44 still bounds the score at 56.3%. Reporting only passes overstates effects: a true +20 that passes a 400-game test averages +43.9.
- State the conditions a result is about (opponents, budgets, starts, machine), the effective number of games, and the smallest effect the design could see.
- A run is reproducible when its code, data, seeds and budgets are fixed and recorded, and checkable when its inputs and outputs carry digests. Seeds are a shared resource, and only as random as the generator that uses them.
- Keep fixed references: a slow correct engine, the old code's outputs, a control panel, a baseline model, and the code itself. Two gates said +97.9 Elo; the panel said −114.
- A path not taken is not a path refuted. Record why it was set aside and what would reopen it; bound an idea's gain by its ceiling before building it.
- An owner who decides and agents who build and write is a productive division of work whose typical failure is a confident claim nobody re-derives. Checks of a different kind (the code, a recomputation, a cold reader) catch what more reviews of the same kind miss.

## Exercises

### Check yourself

**Exercise 12.1.** What is the difference between a decision rule's *validity checks* and its *action regions*? Give one of each from the last opening run.

<details><summary>Answer</summary>

Validity checks decide whether the data can support any verdict at all; if they fail, the rule gives "no verdict" and no action region is applied. The last opening run's checks were (a) at least 25 clusters among the counted seeds and (b) the largest (seat, winner, length) class at most 5% of the games. The action regions map a valid result to an action: $L > 0$ starts the release route, $L \le 0$ ends the programme at "not proven".

</details>

**Exercise 12.2.** A commit's date says 18:20. Does that prove the rule was written before a match that started at 18:27?

<details><summary>Answer</summary>

No. The date inside a commit is set by the author's computer and can be changed by hand. What proves the order is the chain of hashes (the results commit has the rule commit as an ancestor) and the push: the shared server received the rule before the match. Even then, what is proved is that the rule existed before the *results commit*; that the match had not started is the author's statement, supported by the job's own start time in the log.

</details>

**Exercise 12.3.** Why is the confirmation run's interval over seeds (+5 … +79) not a reason to call it a success, although it excludes zero?

<details><summary>Answer</summary>

Because the rule, committed before the games, named the interval over clusters of starts, which was −2 … +86 and does not exclude zero. Games from the same start are not independent, so the interval over seeds is too narrow; and choosing whichever interval looks better after seeing both is a fork in the analysis that raises the false-positive rate.

</details>

**Exercise 12.4.** What is the winner's curse, in one sentence, and why does publishing negative results help against it?

<details><summary>Answer</summary>

When only results that pass a significance bar are reported, the reported estimates are on average larger than the true effect, because passing selects the lucky draws; if the failing results are reported too, a reader can average over all of them, which is unbiased.

</details>

**Exercise 12.5.** Why did the self-play loop need control matches against a fixed panel, when every champion had already won its gate?

<details><summary>Answer</summary>

A gate compares a candidate only with the previous champion. A chain of such comparisons adds up the errors of every match and, because strength in self-play is not transitive, can be biased as well: two gates each won 57 of 100, yet the fixed panel showed the last champion 114 Elo below the one before them. The panel measures every model on one scale.

</details>

**Exercise 12.6.** Name two different ways the project could have caught the "200 different openings" error before the note was merged.

<details><summary>Answer</summary>

Any check of a different kind from reading the note: (1) read the code that chooses the opening passes (the seed modulo the number of legal passes) and ask what it implies; (2) count the distinct openings among the 200 seeds with a short script, as chapters 3, 9 and 11 later did; (3) look at the committed results, where the dropped seeds came in runs 56 apart.

</details>

### Pen and paper

**Exercise 12.7.** The opening programme tested one idea four times, each with a rule "go ahead if $L > 0$" on a 95% interval. (a) Assuming independent tests and no true effect, compute the probability that at least one passes. (b) What one-sided level $\alpha'$ per test would keep that probability at 0.025 for four tests? (Solve $1 - (1 - \alpha')^4 = 0.025$.) (c) Why did the project not need such a correction?

**Exercise 12.8.** Redo worked example 12.4 for a 1 600-game match. (a) Compute $\sigma$, the bar $b$, $a$ and the probability of passing for a true +20 Elo. (b) Compute the mean estimate among the passes. (c) Compare the overstatement with the 400-game case and explain the difference in one sentence. (A normal table is in [Appendix A](appendix-a-mathematics.md); $\varphi(a) = e^{-a^2/2}/\sqrt{2\pi}$.)

**Exercise 12.9.** A chain of gates. (a) The network's run promoted four champions on its way to the released network: at iterations 0, 1, 6 and 8, with gate scores of 70, 59, 61 and 61 out of 100 (the first against the all-zero start). Compute each gate's Elo estimate and the chain's total, with its standard error under independence. (b) The fixed panel put the champion of iteration 1 at +332 and the champion of iteration 8 at +412. Compare the chain from iteration 1 to 8 (two gates: 61 and 61) with the panel's difference. (c) Compare part (b) with worked example 12.5. Both chains come from *promoted* candidates only, that is, from gate matches selected for a high score. Use section 12.3.2 to say which way that selection biases a chain, and whether part (b) agrees.

**Exercise 12.10.** Write a decision rule, in the style of section 12.1.3, for this experiment: "Does adding the move-distance features to the network's inputs make level 5 stronger at its server budget?" Your rule must have validity checks, a named statistic, at least two action regions that cover every valid result, and a list of what is reported only. Then name one fork in the analysis your rule closes, and one condition of the result (in the sense of section 12.4.2) that it does not cover.

### With the code

**Exercise 12.11.** (Needs the build of [Appendix E](appendix-e-running-the-code.md): `cabal build exe:bot-tune`.) Regenerate the start file of the last opening run and check it against the note's digest:

```bash
cabal run -v0 bot-tune -- starts /tmp/starts.csv --random 3 --first 10001 --seeds 200
sha256sum /tmp/starts.csv .ai/specs/research/2026-12-16-opening-clock4/starts.csv
grep -n "deda3040" .ai/specs/research/2026-12-16-opening-clock4/README.md
```

Then change `--first 10001` to `--first 10002` and hash again. What does each result tell you?

**Exercise 12.12.** Audit the pre-registration of the last opening run from git. The study's branch must be in your clone (`git branch -a | grep issue-278`; a clone of the project's repository fetches it, otherwise `git fetch origin feat/issue-278-opening-clock4`). Run, from the repository root (84a9a61 is the book pin, the commit the book describes; see the [README](README.md)):

```bash
N=.ai/specs/research/2026-12-16-opening-clock4/README.md
git log --format='%h %ad %s' --date=iso origin/feat/issue-278-opening-clock4 -- $N
git diff 4c174bd 84a9a61 -- $N | grep '^@@'
git diff --numstat 4c174bd 84a9a61 -- $N
git diff --numstat 1f1e3fe 4c174bd -- $N
git diff 1f1e3fe 4c174bd -- $N
```

A line starting `@@ -a,b +c,d @@` marks a changed region: $b$ lines from line $a$ of the old file become $d$ lines from line $c$ of the new one, including up to three unchanged lines of context on each side; `--numstat` counts the added and removed lines. The last command prints the changes themselves, lines starting with `-` removed and `+` added. Which part of the note changed after the last commit before the games? Which parts changed between the rule's first commit and that commit, and does the note disclose them?

**Exercise 12.13.** (Needs the build of Appendix E.) Write a short Python script (standard library only) that applies the last opening run's committed rule mechanically. Inputs: (1) the output of the `elo` command of the box in section 12.5.3, which prints two Markdown tables, first the interval over seeds and then the interval over clusters, each with a row for the deep opening (the bot whose name contains `+open:`) whose interval reads like `-5 … +66`; (2) the start file `starts.csv`, whose `cluster` column names each seed's cluster (every seed of this run was counted, so its distinct values are the clusters among the counted seeds); (3) the committed `classes.out`, whose line `largest class: 14 games, 3.5% (…)` gives the largest (seat, winner, length) class. Run `bot-tune elo` once and look at its output before writing the parser. The script prints "no verdict", "rule 1" or "rule 2". Run it on the committed files of `.ai/specs/research/2026-12-16-opening-clock4/`. Then feed it the interval over seeds instead and report whether the verdict changes.

## Sources

| Claim | Source |
|---|---|
| The research notes' sections; "The sections up to **Decision rule** were committed before any result was seen" | `.ai/specs/research/2026-12-12-move-distance-features/README.md:11`, `.ai/specs/research/2026-12-12-move-distance-features/README.md:89-127` |
| The only template is for interview notes | `.ai/specs/research/templates/interview-note.md:1-9` |
| The last opening run: header, "committed and pushed (1f1e3fe)", the review's changes, "the rule is not amended" | `.ai/specs/research/2026-12-16-opening-clock4/README.md:5` |
| Its decision rule, validity checks, "no verdict", rules 1 and 2, "If U < 0", the third test, reported only | `.ai/specs/research/2026-12-16-opening-clock4/README.md:66-87` |
| Its result +30, −5 … +66, the verdict "rule 2", "read alongside the rule", "+20 to +30 Elo is plausible", "another point is run only if the owner asks" | `.ai/specs/research/2026-12-16-opening-clock4/README.md:128-160` |
| Its run: 17:27Z after 4c174bd, 4.1 h, 3.5 h for the match, hp-g6, 3 cores, `--no-fallback`; output digests | `.ai/specs/research/2026-12-16-opening-clock4/README.md:130-135` |
| Its binary and its SHA-256; one `offload` job | `.ai/specs/research/2026-12-16-opening-clock4/README.md:64` |
| Its players, budgets, jitter, starts, "A rerun gives the same games", seeds used and the check of 10001–10200 | `.ai/specs/research/2026-12-16-opening-clock4/README.md:16-32` |
| Its start file computed before the rule, 154 starts, 131 clusters, its digest | `.ai/specs/research/2026-12-16-opening-clock4/README.md:53`, `.ai/specs/research/2026-12-16-opening-clock4/README.md:133` |
| Its known limits (level 5 itself, node budgets, random first moves, ±35) | `.ai/specs/research/2026-12-16-opening-clock4/README.md:89-102` |
| The correction of the server's budget from about 250 000 to about 500 000 | `.ai/specs/research/2026-12-16-opening-clock4/README.md:42-47` |
| The commits 1f1e3fe, 4c174bd, 3612fe5, 6f4f1ea, their times; one changed region after 4c174bd, 65 lines added | derived: `git log` and `git diff --numstat` on branch `feat/issue-278-opening-clock4` (exercise 12.12) |
| The start file regenerated, digest deda3040…2f338397, 256 bits; 153 starts and 130 clusters from seed 10002 | derived: `worked.py` example 12.2 and `bot-tune starts` (exercise 12.11) |
| The recomputed interval +30, −5 … +66, and −2 … +65 over seeds | derived: `bot-tune elo` on the committed `oc.csv` (section 12.5.3 box; exercise 12.13) |
| The ceiling note's amendment "while the match ran" | `.ai/specs/research/2026-12-15-opening-ceiling/README.md:5` |
| The confirmation note: "the only results seen by then were the progress lines" | `.ai/specs/research/2026-12-16-opening-confirmation/README.md:5` |
| The confirmation run: +44, −2 … +86 over clusters, +5 … +79 over seeds, not settled | `.ai/specs/research/2026-12-16-opening-confirmation/README.md:45-63`, `.ai/specs/research/2026-12-16-opening-confirmation/README.md:97-130` |
| Four tests at 2.5%: 0.0250, 0.0731, 0.0963; the union bound 0.100 | derived: `worked.py` example 12.1; $4 \times 0.025$ |
| Upper ends +86, +44, +66 as scores 62.1%, 56.3%, 59.4% | derived: `worked.py` example 12.3 |
| Winner's curse: 17.37, 34.05, 0.809, 0.209, +43.9 | derived: `worked.py` example 12.4 |
| D23 of 2026-12-05; D28 (which variant if both pass) | `.ai/specs/research/decisions/D23-mlp-success-bar.md:1-2`, `.ai/specs/research/decisions/D28-both-pass-higher-clock-elo.md:1-4` |
| R17 (D23): "first by Elo point estimate [...] excludes zero", by node count and on the 1 s clock | `.ai/specs/2026-12-01-learned-eval-bot.md:205` |
| D38: 105–115 Elo above G3, level by 2 and 11, "held for neither [...] held for both", "in this case and after feedback from players" | `.ai/specs/research/decisions/D38-mlp-replaces-level-5.md:1-19` |
| Verdict table, row 1 (the stricter gate) | `.ai/specs/2026-12-01-learned-eval-bot.md:400-404`, `.ai/specs/research/2026-12-learned-eval/README.md:644-711` |
| Rows 2–3 (the node matrix; are early positions decided?); "is a different experiment" | `.ai/specs/research/2026-12-11-node-matrix-offline-comparison/README.md:54-64`, `.ai/specs/research/2026-12-11-node-matrix-offline-comparison/README.md:98-218`, `.ai/specs/research/2026-12-11-node-matrix-offline-comparison/README.md:268-314` |
| Row 3's qualification without the forced positions | `.ai/specs/research/2026-12-14-where-it08-loses/README.md:13` |
| Row 4 (six move features) | `.ai/specs/research/2026-12-12-move-distance-features/README.md:89-106`, `.ai/specs/research/2026-12-12-move-distance-features/README.md:140-261` |
| Row 5 (relative distance) | `.ai/specs/research/2026-12-13-relative-distance-m-over-n/README.md:76-98`, `.ai/specs/research/2026-12-13-relative-distance-m-over-n/README.md:151-229` |
| Row 6 (step 0) and its seven forced wins | `.ai/specs/research/2026-12-13-search-score-step0/README.md:26-36`, `.ai/specs/research/2026-12-13-search-score-step0/README.md:45-80` |
| Row 7 (move ranking) | `.ai/specs/research/2026-12-13-move-ranking/README.md:29-38`, `.ai/specs/research/2026-12-13-move-ranking/README.md:48-90` |
| Rows 8–9 (more data; other bots' positions) | `.ai/specs/research/2026-12-13-a-more/README.md:42-54`, `.ai/specs/research/2026-12-13-a-more/README.md:83-91`, `.ai/specs/research/2026-12-13-a-more/README.md:119-266` |
| Row 10 (extra targets) | `.ai/specs/research/2026-12-13-extra-targets/README.md:42-55`, `.ai/specs/research/2026-12-13-extra-targets/README.md:74-174` |
| Row 11 (the retreat bot as a control) | `.ai/specs/research/2026-12-13-ab-retreat-probe/README.md:29-37`, `.ai/specs/research/2026-12-13-ab-retreat-probe/README.md:47-74` |
| Rows 12–14 (measurements 1, 1b, 2b) | `.ai/specs/research/2026-12-14-where-it08-loses/README.md:43-57`, `.ai/specs/research/2026-12-14-where-it08-loses/README.md:80-133`, `.ai/specs/briefs/2026-12-15-opening-book.md:5` |
| Row 15 (the faster level 5): bar, guard, 2.05×, +60, +28 … +98 | `.ai/specs/research/2026-12-16-faster-l5-release/README.md:14-23`, `.ai/specs/research/2026-12-16-faster-l5-release/README.md:86-95`, `.ai/specs/research/2026-12-16-faster-l5-release/README.md:117-123` |
| Rows 16–19 (the opening programme) | `.ai/specs/research/2026-12-15-opening-ceiling/README.md:42-99`, `.ai/specs/research/2026-12-16-opening-confirmation/README.md:45-63`, `.ai/specs/research/2026-12-16-opening-confirmation/README.md:97-130`, `.ai/specs/research/2026-12-16-opening-clock4/README.md:66-87`, `.ai/specs/research/2026-12-16-opening-clock4/README.md:128-160`, `.ai/specs/research/2026-12-16-opening-random3/README.md:42-60`, `.ai/specs/research/2026-12-16-opening-random3/README.md:93-107` |
| The ceiling match's games were few distinct lines; the book was not built | derived: chapter 11, sections 11.2.3 and 11.5.3 |
| The release note: "200 different openings"; its seeds checked unused; the server's runtime setting | `.ai/specs/research/2026-12-16-faster-l5-release/README.md:50-52` |
| 60 distinct openings, 188 seeds in 57 groups, +13 … +109, the period 168; the same 60 in measurements 1 and 1b | derived: chapter 3, section 3.5.3; chapter 11, section 11.2.2; chapter 9, section 9.3.3 |
| 3.30 seeds per opening; widths 70 and 96; ratio 1.37 | derived: `worked.py` example 12.6 |
| Two gates of 57/100 (iterations 10 and 16); +412 and +298 on the panel; four promotions (70, 59, 61, 61); +332 | `learn/runs/mlp-a/gates.csv:2-18`, `learn/runs/mlp-a/control.csv:2-4` |
| +49.0, +97.9, SE 49.6, half-width 97.3, −114 | derived: `worked.py` example 12.5 |
| "A panel catches only the weaknesses its members exploit" | derived: chapter 6, section 6.5.3 |
| D04: the readable engine is the reference; "two implementations to keep in sync" | `.ai/specs/research/decisions/D04-two-engines.md:1-6` |
| The decision record's fields (D01 as example); D38 supersedes D24 (38 decisions: the files D01–D38 of the directory) | `.ai/specs/research/decisions/D01-target-audience.md:1-6`, `.ai/specs/research/decisions/D38-mlp-replaces-level-5.md:18` |
| Path A and path B; Q2 "the raw board (about 400 edges) needs a convolutional network" | `.ai/specs/2026-12-01-learned-eval-bot.md:13`, `.ai/specs/2026-12-01-learned-eval-bot.md:31`, `.ai/specs/2026-12-01-learned-eval-bot.md:160` |
| Path B out of scope, revisit "if the MLP stage fails R17" | `.ai/specs/product-brief.md:355` |
| The node matrix cost 3.4 to 5.8 times as much per leaf | `.ai/specs/research/2026-12-11-node-matrix-offline-comparison/README.md:155-172` |
| From 8 to more than 100 000 complete moves | derived: chapter 0, section 0.3.2 |
| The ranking-target work not started; the bulk labelling not run; the later speed phase parked | `.ai/specs/research/2026-12-13-move-ranking/README.md:29-38`, `.ai/specs/research/2026-12-13-search-score-step0/README.md:80`, `.ai/specs/backlog.md:107`, `.ai/specs/backlog.md:129` |
| +119 per doubling; "more than any training lever tried so far"; nothing above +35 | `.ai/specs/briefs/2026-12-15-faster-search.md:5`, `.ai/specs/briefs/2026-12-15-faster-search.md:51` |
| 2.051 times faster, expected +123, measured +60 | derived: chapter 10, section 10.6.3 |
| 400 games resolve about ±35; 2 369 games for 80% power at +20; about 8 effective games | derived: chapter 3, section 3.6; chapter 11, sections 11.2 and 11.4 |
| 30 rented hours budgeted, 23.556 used, about eleven dollars | `.ai/specs/2026-12-01-learned-eval-bot.md:11-36`, `learn/runpod-hours.csv` |
| About 11 000 games in the node-matrix comparison | derived: chapter 7, key takeaways |
| The loop's raw data are not committed; "models and logs are committed" | derived: the comment on lines 12–16 of the repository's `.gitignore` at the pin |
| The opening brief: "measure the book's value before building it"; release rule committed before the match | `.ai/specs/briefs/2026-12-15-opening-book.md:22`, `.ai/specs/briefs/2026-12-15-opening-book.md:36` |
| A research story's wording: "with the rule committed before the results" | `.ai/specs/backlog.md:100` |
| The textbook's brief was reviewed; reviews of the last opening note before its games and of its results | `.ai/specs/research/2026-12-16-opening-clock4/README.md:5`, `.ai/specs/briefs/2026-12-17-ml-textbook.md:8` |
| The study of where losses begin: raw replays, per-point intervals (0.179 to 0.306 at move 10), a design amendment, on an unmerged branch | derived: `git show 70f5d13` and `git show 7798f87` (branch `research/where-it08-loses`; not an ancestor of the pin) |
| The roles of the owner and the agents | `.ai/specs/research/decisions/D01-target-audience.md:2`, `.ai/specs/research/decisions/D38-mlp-replaces-level-5.md:7-9` |
