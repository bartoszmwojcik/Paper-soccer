#!/usr/bin/env node
// Tests of check-book.mjs: a small valid book passes, and each rule the
// checker enforces fails on a fixture that breaks only that rule.
//
//   node .github/scripts/check-book.test.mjs
//
// Each fixture is the valid book with one edit, written to a temporary
// directory. The excerpts point at real lines of the repository at the book
// pin, so the test needs the git history (CI checks out with fetch-depth 0).
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const checker = join(here, "check-book.mjs");
const PIN = "84a9a61de218ad75102a6cde36436ae627f3ac10";

const readme = `# Test book

Book pin: \`${PIN}\`

- [Chapter 1](01-test.md)
`;

const chapter = `# Chapter 1. A test chapter

**Prerequisites:** none.
**Reading time:** 5 minutes.

## Learning objectives

- Read a test.

## Summary

A short summary, see [the case](#12-case-study-the-board).

## 1.1 Intuition

Figure 1.1 shows nothing much; Figure 1.2 shows two nodes.

![A board](figures/board.png)

*Figure 1.1.* A board.

\`\`\`mermaid
graph LR; a-->b
\`\`\`

*Figure 1.2.* Two nodes.

## 1.2 Case study: the board

Excerpt: \`src/PaperSoccer/Board.hs@${PIN.slice(0, 7)}:91-93\`

\`\`\`haskell
other :: Player -> Player
other First = Second
other Second = First
\`\`\`

A sketch (illustration):

\`\`\`haskell
f x = x
\`\`\`

## Key takeaways

- Tests help.

## Exercises

### Check yourself

**Exercise 1.1.** One?

<details><summary>Answer</summary>Yes.</details>

**Exercise 1.2.** Two?

<details><summary>Answer</summary>Yes.</details>

**Exercise 1.3.** Three?

<details><summary>Answer</summary>Yes.</details>

**Exercise 1.4.** Four?

<details><summary>Answer</summary>Yes.</details>

### Pen and paper

**Exercise 1.5.** Five.

**Exercise 1.6.** Six.

**Exercise 1.7.** Seven.

### With the code

**Exercise 1.8.** Eight.

**Exercise 1.9.** Nine.

## Sources

| Claim | Source |
|---|---|
| The other player | \`src/PaperSoccer/Board.hs:91-93\` |
| A sum | derived: 1 + 1 |
`;

const solutions = `# Solutions to chapter 1

${[5, 6, 7, 8, 9].map((k) => `## Exercise 1.${k}\n\nDone.\n`).join("\n")}`;

function book(edit = (f) => f) {
  const files = edit({
    "README.md": readme,
    "01-test.md": chapter,
    "solutions/01-test.md": solutions,
    "figures/board.png": "png",
  });
  const dir = mkdtempSync(join(tmpdir(), "check-book-"));
  for (const [name, text] of Object.entries(files)) {
    if (text === undefined) continue;
    mkdirSync(dirname(join(dir, name)), { recursive: true });
    writeFileSync(join(dir, name), text);
  }
  return dir;
}

function run(dir) {
  const r = spawnSync(process.execPath, [checker, "--root", dir, "--words", "0:100000:0"], { encoding: "utf8", cwd: here });
  rmSync(dir, { recursive: true, force: true });
  return { code: r.status, out: (r.stdout || "") + (r.stderr || "") };
}

const ch = (fn) => (f) => ({ ...f, "01-test.md": fn(f["01-test.md"]) });
const cases = [
  ["a missing section", ch((t) => t.replace("## Key takeaways\n\n- Tests help.\n\n", "")), /expected "## Key takeaways"/],
  ["sections out of order", ch((t) => t.replace("## Learning objectives", "## Summary0").replace("## Summary\n", "## Learning objectives\n").replace("## Summary0", "## Summary")), /section 1 must be "## Learning objectives"/],
  ["an excerpt over 40 lines", ch((t) => t.replace("f x = x", Array.from({ length: 41 }, (_, i) => `f${i} = ${i}`).join("\n"))), /code block of 41 lines/],
  ["a pin other than the book pin", ch((t) => t.replace(`Board.hs@${PIN.slice(0, 7)}`, "Board.hs@2d43c16")), /not the book pin/],
  ["an excerpt that differs from the file", ch((t) => t.replace("other Second = First", "other Second = Second")), /excerpt differs/],
  ["an excerpt beyond the file", ch((t) => t.replace(":91-93`", ":91-99999`")), /outside src\/PaperSoccer\/Board.hs/],
  ["a code block with no pin", ch((t) => t.replace("A sketch (illustration):", "A sketch:")), /without an excerpt pin line/],
  ["a broken link", ch((t) => t.replace("figures/board.png", "figures/missing.png")), /broken link/],
  ["a broken anchor", ch((t) => t.replace("#12-case-study-the-board", "#nowhere")), /missing anchor/],
  ["an exercise without a solution", (f) => ({ ...f, "solutions/01-test.md": f["solutions/01-test.md"].replace("## Exercise 1.7\n", "") }), /exercise 1.7 has no/],
  ["a check-yourself without an answer", ch((t) => t.replace("**Exercise 1.2.** Two?\n\n<details><summary>Answer</summary>Yes.</details>", "**Exercise 1.2.** Two?")), /1.2 has no <details>/],
  ["an empty exercise level", ch((t) => t.replace("**Exercise 1.8.** Eight.", "").replace("**Exercise 1.9.** Nine.", "")), /"With the code" has no exercises/],
  ["exercise levels out of order", ch((t) => t.replace("### Pen and paper", "### With the code").replace(/### With the code\n\n\*\*Exercise 1\.8/, "### Pen and paper\n\n**Exercise 1.8")), /in that order/],
  ["a figure without a caption", ch((t) => t.replace("*Figure 1.1.* A board.", "A board.")), /figure without a caption/],
  ["a figure never mentioned", ch((t) => t.replace("Figure 1.1 shows nothing much; Figure 1.2 shows two nodes.", "Nothing much.")), /Figure 1.1 is never mentioned/],
  ["a math macro GitHub refuses", ch((t) => t.replace("nothing much", "$\\operatorname{median}_i x_i$")), /\\operatorname is not allowed/],
  ["an escape GitHub's Markdown eats inside maths", ch((t) => t.replace("nothing much", "$a\\,b$")), /mangled by GitHub/],
  ["inline svg", ch((t) => t.replace("nothing much", "<svg></svg>")), /inline <svg>/],
  ["no sources table", ch((t) => t.replace(/\| Claim[\s\S]*$/, "None.\n")), /Sources has no table/],
  ["a source missing at the pin", ch((t) => t.replace("`src/PaperSoccer/Board.hs:91-93`", "`src/PaperSoccer/Nope.hs`")), /does not exist at the book pin/],
  ["a chapter not in the README", (f) => ({ ...f, "README.md": f["README.md"].replace("- [Chapter 1](01-test.md)\n", "") }), /does not link the chapter/],
  ["no book pin", (f) => ({ ...f, "README.md": f["README.md"].replace(/Book pin.*\n/, "") }), /no book pin/],
  ["a wrong title", ch((t) => t.replace("# Chapter 1. A test", "# A test")), /first line must be/],
  ["too few words", ch((t) => t), /words; the chapter must have/, ["--words", "8000:14000:4000"]],
];

let failed = 0;
const ok = run(book());
if (ok.code !== 0) { failed++; console.error(`FAIL the valid book does not pass:\n${ok.out}`); }
else console.log("ok   the valid book passes");
const short = run(book(ch((t) => t.replace(/### With the code\n\n\*\*Exercise 1\.8\.\*\* Eight\.\n\n\*\*Exercise 1\.9\.\*\* Nine\.\n\n/, ""))));
if (short.code !== 0) { failed++; console.error(`FAIL a book with a level left out does not pass:\n${short.out}`); }
else console.log("ok   a level left out passes");

for (const [name, edit, want, extra] of cases) {
  const dir = book(edit);
  let r;
  if (extra) {
    const s = spawnSync(process.execPath, [checker, "--root", dir, ...extra], { encoding: "utf8", cwd: here });
    rmSync(dir, { recursive: true, force: true });
    r = { code: s.status, out: (s.stdout || "") + (s.stderr || "") };
  } else r = run(dir);
  if (r.code === 0 || !want.test(r.out)) { failed++; console.error(`FAIL ${name}: exit ${r.code}\n${r.out}`); }
  else console.log(`ok   fails on ${name}`);
}

if (failed) { console.error(`\ncheck-book tests: ${failed} failed`); process.exit(1); }
console.log(`\ncheck-book tests: all ${cases.length + 2} passed`);
