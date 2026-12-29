#!/usr/bin/env node
// The textbook's checker (E51), run by the `docs` CI job and runnable locally:
//
//   node .github/scripts/check-book.mjs                 # the book in docs/book
//   node .github/scripts/check-book.mjs --root DIR      # another book (the tests)
//   node .github/scripts/check-book.mjs --words 0:1e9:0 # word limits MIN:MAX:SHORT_MIN
//
// What it checks is the mechanical part of docs/book/STYLE.md:
//
// - README.md names the book pin (`Book pin: \`<40-hex sha>\``) and links every chapter.
// - Each chapter `NN-<slug>.md`:
//   - starts with `# Chapter N. <title>`, then `**Prerequisites:**` and `**Reading time:**` lines;
//   - has exactly these H2 sections, in order: Learning objectives, Summary,
//     `N.1 …`, `N.2 …` (at least one, numbered without gaps), Key takeaways,
//     Exercises, Sources;
//   - chapters 1–11 have at least one heading containing "Case study";
//   - 8 000–15 000 words outside code blocks and link targets (chapters 0 and 12:
//     from 4 000);
//   - Exercises has at least one exercise (`**Exercise N.k.**`, k from 1
//     without gaps), under H3s taken from Check yourself, Pen and paper, With
//     the code, in that order (a level with no exercise is left out, an H3 that
//     is present is not empty); each check-yourself exercise is followed by a <details>
//     answer; each other exercise has `## Exercise N.k` in solutions/NN-<slug>.md;
//   - every figure (an image line, or a ```mermaid block) is followed by a
//     caption `*Figure N.k.* …`, numbered without gaps, and the text mentions
//     "Figure N.k" outside its caption; no inline <svg>;
//   - Sources has a table; every backticked path in its second column exists at
//     the book pin (with `:L` or `:L-M`, those lines exist), or the cell starts
//     with "derived".
// - In every Markdown file of the book (chapters, appendices, solutions, README,
//   STYLE …):
//   - every ```haskell / ```python block is preceded by an excerpt pin line,
//     `Excerpt: \`path@sha:L-M\``, or by a line containing "(illustration)";
//     it is at most 40 lines; a pinned excerpt's sha is the book pin (a prefix of
//     at least 7 characters), the file and lines exist at the pin, and the block
//     equals those lines (common indentation removed);
//   - every relative link resolves, and every #anchor into a book file exists
//     (GitHub's heading slugs, or <a id="…">).
//
// No dependencies: plain Node 18+.
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync, readdirSync, statSync } from "node:fs";
import { basename, dirname, join, normalize, relative, resolve } from "node:path";

const args = process.argv.slice(2);
function opt(name, dflt) {
  const i = args.indexOf(name);
  return i >= 0 && i + 1 < args.length ? args[i + 1] : dflt;
}

const repo = execFileSync("git", ["rev-parse", "--show-toplevel"], { encoding: "utf8" }).trim();
const root = resolve(opt("--root", join(repo, "docs/book")));
const [MIN_WORDS, MAX_WORDS, SHORT_MIN] = opt("--words", "8000:15000:4000").split(":").map(Number);
const SHORT_CHAPTERS = new Set([0, 12]);
const MAX_EXCERPT = 40;
const LEVELS = ["Check yourself", "Pen and paper", "With the code"];

const problems = [];
const say = (file, line, msg) =>
  problems.push(`${file.startsWith(repo + "/") ? relative(repo, file) : file}${line ? ":" + line : ""}: ${msg}`);

if (!existsSync(join(root, "README.md"))) {
  console.error(`check-book: no README.md in ${root}`);
  process.exit(1);
}

// ---------------------------------------------------------------- the pin
const readme = readFileSync(join(root, "README.md"), "utf8");
const pinMatch = readme.match(/Book pin:(?:\*\*)?\s*`([0-9a-f]{40})`/);
const pin = pinMatch ? pinMatch[1] : null;
if (!pin) say(join(root, "README.md"), 0, "no book pin (`Book pin: \\`<40-hex sha>\\``)");

const blobCache = new Map();
function fileAtPin(path) {
  if (!pin) return null;
  if (blobCache.has(path)) return blobCache.get(path);
  let text = null;
  try {
    text = execFileSync("git", ["show", `${pin}:${path}`], {
      cwd: repo, encoding: "utf8", stdio: ["ignore", "pipe", "ignore"], maxBuffer: 1 << 28,
    });
  } catch {
    text = null;
  }
  blobCache.set(path, text);
  return text;
}
const linesOf = (text) => text.replace(/\n$/, "").split("\n");

// --------------------------------------------------------------- helpers
function walk(dir) {
  const out = [];
  for (const name of readdirSync(dir)) {
    const p = join(dir, name);
    if (statSync(p).isDirectory()) out.push(...walk(p));
    else if (name.endsWith(".md")) out.push(p);
  }
  return out;
}

// Lines with a flag for "inside a fenced block" and the fences themselves.
function scan(text) {
  const lines = text.split("\n");
  const blocks = []; // {start, end, info, body[]} (start = fence line index)
  let open = null;
  lines.forEach((line, i) => {
    const m = line.match(/^\s*(```+|~~~+)\s*(.*)$/);
    if (!m) { if (open) open.body.push(line); return; }
    if (!open) open = { start: i, fence: m[1], info: m[2].trim().split(/\s+/)[0] || "", body: [] };
    else if (m[1].startsWith(open.fence[0]) && m[1].length >= open.fence.length && m[2].trim() === "") {
      open.end = i; blocks.push(open); open = null;
    } else open.body.push(line);
  });
  const inFence = new Array(lines.length).fill(false);
  for (const b of blocks) for (let i = b.start; i <= b.end; i++) inFence[i] = true;
  if (open) for (let i = open.start; i < lines.length; i++) inFence[i] = true;
  return { lines, blocks, inFence, unclosed: open };
}

function headingText(raw) {
  return raw
    .replace(/!\[([^\]]*)\]\([^)]*\)/g, "$1")
    .replace(/\[([^\]]*)\]\([^)]*\)/g, "$1")
    .replace(/<[^>]+>/g, "")
    .replace(/[`*~]/g, "")
    .trim();
}
function slug(text) {
  return headingText(text)
    .toLowerCase()
    .replace(/[^\p{L}\p{N}\p{M} _-]/gu, "")
    .replace(/ /g, "-");
}
const anchorCache = new Map();
function anchorsOf(file) {
  if (anchorCache.has(file)) return anchorCache.get(file);
  const set = new Set();
  if (existsSync(file)) {
    const { lines, inFence } = scan(readFileSync(file, "utf8"));
    const seen = new Map();
    lines.forEach((line, i) => {
      if (inFence[i]) return;
      const h = line.match(/^#{1,6}\s+(.*?)\s*#*\s*$/);
      if (h) {
        const base = slug(h[1]);
        const n = seen.get(base) || 0;
        seen.set(base, n + 1);
        set.add(n ? `${base}-${n}` : base);
      }
      for (const a of line.matchAll(/<a\s+(?:id|name)="([^"]+)"/g)) set.add(a[1]);
    });
  }
  anchorCache.set(file, set);
  return set;
}

function dedent(lines) {
  const ind = Math.min(...lines.filter((l) => l.trim()).map((l) => l.match(/^ */)[0].length));
  return lines.map((l) => l.slice(Number.isFinite(ind) ? ind : 0).replace(/\s+$/, ""));
}

function countWords(lines, inFence) {
  let n = 0;
  lines.forEach((line, i) => {
    if (inFence[i]) return;
    const t = line.replace(/\]\([^)]*\)/g, "]").replace(/<[^>]+>/g, " ").replace(/[|#>*_`$\\-]+/g, " ");
    n += (t.match(/[\p{L}\p{N}]+(?:['’.,:/][\p{L}\p{N}]+)*/gu) || []).length;
  });
  return n;
}

// ------------------------------------------------- checks for every file
const linkRe = /!?\[[^\]]*\]\(\s*<?([^)\s>]+)>?(?:\s+"[^"]*")?\s*\)/g;
const pinLineRe = /^Excerpt: `([^`@]+)@([0-9a-f]{7,40}):(\d+)-(\d+)`/;

function checkCommon(file) {
  const text = readFileSync(file, "utf8");
  const { lines, blocks, inFence, unclosed } = scan(text);
  if (unclosed) say(file, unclosed.start + 1, "code block is never closed");
  if (/<svg[\s>]/i.test(text.replace(/```[\s\S]*?```/g, "").replace(/`[^`\n]*`/g, ""))) say(file, 0, "inline <svg> (GitHub strips it; use a file in figures/)");

  // GitHub runs Markdown before MathJax: inside plain $…$ and $$…$$ it eats backslash
  // escapes (\, \{ \}, and \\ unless it ends the line) and reads <x as HTML. $`…`$ and ```math blocks are safe.
  const mangled = (tex) => tex.match(/\\[,;:!{}|]|\\\\(?!\s*$)|<(?=[A-Za-z\/!])/);
  let inDisplay = false;
  lines.forEach((line, i) => {
    if (inFence[i]) return;
    // GitHub's math renderer refuses these and prints its error in the page instead.
    const bad = line.replace(/`[^`]*`/g, "").match(/\\(operatorname|newcommand|renewcommand|def|DeclareMathOperator)\b/);
    if (bad) say(file, i + 1, `math macro \\${bad[1]} is not allowed on GitHub (use \\mathrm{...})`);
    const plain = line.replace(/\$`[^`]*`\$/g, "").replace(/`[^`]*`/g, "");
    if (plain.trim() === "$$") { inDisplay = !inDisplay; return; }
    const spans = inDisplay ? [plain] : [...plain.matchAll(/\$\$(.+?)\$\$|(?<![\\$])\$(?![\s$])((?:\\.|[^$\\])+?)\$/g)].map((m) => m[1] ?? m[2]);
    for (const tex of spans) {
      const m = mangled(tex);
      if (m) { say(file, i + 1, `"${m[0]}" inside $…$ is mangled by GitHub's Markdown; write $\`…\`$ or a \`\`\`math block`); break; }
    }
    for (const m of line.replace(/`[^`]*`/g, "").matchAll(linkRe)) {
      const target = m[1];
      if (/^(https?:|mailto:|data:)/i.test(target)) continue;
      const [pathPart, anchor] = target.split("#");
      const path = decodeURIComponent(pathPart.split("?")[0]);
      const abs = path ? normalize(join(dirname(file), path)) : file;
      if (path && !existsSync(abs)) { say(file, i + 1, `broken link -> ${target}`); continue; }
      const inBook = abs === root || abs.startsWith(root + "/");
      if (anchor !== undefined && inBook && abs.endsWith(".md") && !anchorsOf(abs).has(decodeURIComponent(anchor)))
        say(file, i + 1, `missing anchor -> ${target}`);
    }
  });

  for (const b of blocks) {
    const lang = b.info.toLowerCase();
    if (!["haskell", "hs", "python", "py"].includes(lang)) continue;
    let j = b.start - 1;
    while (j >= 0 && !lines[j].trim()) j--;
    const prev = j >= 0 ? lines[j].trim() : "";
    const where = b.start + 1;
    if (b.body.length > MAX_EXCERPT) say(file, where, `code block of ${b.body.length} lines (at most ${MAX_EXCERPT})`);
    const pm = prev.match(pinLineRe);
    if (!pm) {
      if (!/\(illustration\)/.test(prev))
        say(file, where, "code block without an excerpt pin line (`Excerpt: \\`path@sha:L-M\\``) or an (illustration) line before it");
      continue;
    }
    const [, path, sha, a, z] = pm;
    const from = Number(a), to = Number(z);
    if (!pin || !pin.startsWith(sha)) { say(file, j + 1, `excerpt pinned to ${sha}, not the book pin`); continue; }
    const src = fileAtPin(path);
    if (src === null) { say(file, j + 1, `excerpt source ${path} does not exist at the book pin`); continue; }
    const srcLines = linesOf(src);
    if (from < 1 || to < from || to > srcLines.length) { say(file, j + 1, `excerpt lines ${from}-${to} outside ${path} (${srcLines.length} lines)`); continue; }
    if (to - from + 1 > MAX_EXCERPT) say(file, j + 1, `excerpt spans ${to - from + 1} lines (at most ${MAX_EXCERPT})`);
    const want = dedent(srcLines.slice(from - 1, to));
    const got = dedent(b.body);
    if (want.join("\n") !== got.join("\n")) {
      const k = want.findIndex((l, n) => l !== got[n]);
      say(file, where, `excerpt differs from ${path}:${from}-${to} at the pin (first at excerpt line ${k < 0 ? want.length + 1 : k + 1})`);
    }
  }
  return { lines, blocks, inFence };
}

// ---------------------------------------------------- chapter checks
const ORDER_HEAD = ["Learning objectives", "Summary"];
const ORDER_TAIL = ["Key takeaways", "Exercises", "Sources"];

function checkChapter(file, scanned) {
  const name = basename(file);
  const num = Number(name.slice(0, 2));
  const { lines, blocks, inFence } = scanned;
  const title = lines[0] || "";
  if (!new RegExp(`^# Chapter ${num}\\. \\S`).test(title)) say(file, 1, `first line must be "# Chapter ${num}. <title>"`);
  const firstH2 = lines.findIndex((l, i) => !inFence[i] && /^## /.test(l));
  const head = lines.slice(0, firstH2 < 0 ? lines.length : firstH2).join("\n");
  if (!/^\*\*Prerequisites:\*\*/m.test(head)) say(file, 0, "no **Prerequisites:** line before the first section");
  if (!/^\*\*Reading time:\*\*/m.test(head)) say(file, 0, "no **Reading time:** line before the first section");

  // H2 order.
  const h2 = [];
  lines.forEach((l, i) => { if (!inFence[i]) { const m = l.match(/^## (.*?)\s*$/); if (m) h2.push({ text: m[1], line: i }); } });
  const texts = h2.map((h) => h.text);
  let k = 0;
  const fail = (msg, at) => say(file, at === undefined ? 0 : at + 1, msg);
  for (const want of ORDER_HEAD) {
    if (texts[k] !== want) { fail(`section ${k + 1} must be "## ${want}" (found "${texts[k] ?? "nothing"}")`, h2[k]?.line); return; }
    k++;
  }
  let n = 1;
  while (k < texts.length && /^\d+\.\d+ /.test(texts[k])) {
    const want = `${num}.${n} `;
    if (!texts[k].startsWith(want)) fail(`numbered section must start "## ${want}…" (found "${texts[k]}")`, h2[k].line);
    k++; n++;
  }
  if (n === 1) fail(`no numbered section "## ${num}.1 …" after Summary`, h2[k]?.line);
  for (const want of ORDER_TAIL) {
    if (texts[k] !== want) { fail(`expected "## ${want}" here (found "${texts[k] ?? "nothing"}")`, h2[k]?.line); return; }
    k++;
  }
  if (k < texts.length) fail(`unexpected section after Sources: "${texts[k]}"`, h2[k].line);
  const sec = (t) => { const i = texts.indexOf(t); return [h2[i].line, i + 1 < h2.length ? h2[i + 1].line : lines.length]; };

  if (num >= 1 && num <= 11 && !lines.some((l, i) => !inFence[i] && /^#{2,4} .*Case study/.test(l)))
    say(file, 0, 'no heading containing "Case study"');

  // Words.
  const words = countWords(lines, inFence);
  const min = SHORT_CHAPTERS.has(num) ? SHORT_MIN : MIN_WORDS;
  if (words < min || words > MAX_WORDS) say(file, 0, `${words} words; the chapter must have ${min}–${MAX_WORDS}`);

  // Exercises.
  const [ex0, ex1] = sec("Exercises");
  const h3 = [];
  for (let i = ex0 + 1; i < ex1; i++) if (!inFence[i]) { const m = lines[i].match(/^### (.*?)\s*$/); if (m) h3.push({ text: m[1], line: i }); }
  const order = h3.map((h) => LEVELS.indexOf(h.text));
  if (!h3.length || order.some((o, i) => o < 0 || (i > 0 && o <= order[i - 1])))
    say(file, ex0 + 1, `Exercises must have one or more of the subsections ${LEVELS.map((t) => `"### ${t}"`).join(", ")}, in that order`);
  const solName = join(root, "solutions", name);
  const solAnchors = existsSync(solName) ? anchorsOf(solName) : null;
  let next = 1;
  h3.forEach((h, hi) => {
    const end = hi + 1 < h3.length ? h3[hi + 1].line : ex1;
    const items = [];
    for (let i = h.line + 1; i < end; i++) {
      if (inFence[i]) continue;
      const m = lines[i].match(/^(?:[-*] |\d+\. )?\*\*Exercise (\d+)\.(\d+)\.\*\*/);
      if (m) items.push({ ch: Number(m[1]), k: Number(m[2]), line: i });
    }
    if (!items.length) say(file, h.line + 1, `"${h.text}" has no exercises (leave the subsection out instead)`);
    items.forEach((it, ii) => {
      if (it.ch !== num || it.k !== next) say(file, it.line + 1, `exercise numbered ${it.ch}.${it.k}, expected ${num}.${next}`);
      next = it.k + 1;
      if (h.text === "Check yourself") {
        const stop = ii + 1 < items.length ? items[ii + 1].line : end;
        if (!lines.slice(it.line + 1, stop).some((l) => /<details>/.test(l)))
          say(file, it.line + 1, `check-yourself exercise ${it.ch}.${it.k} has no <details> answer`);
      } else if (!solAnchors) {
        say(file, it.line + 1, `no solutions file solutions/${name}`);
      } else if (!solAnchors.has(slug(`Exercise ${it.ch}.${it.k}`))) {
        say(file, it.line + 1, `exercise ${it.ch}.${it.k} has no "## Exercise ${it.ch}.${it.k}" in solutions/${name}`);
      }
    });
  });

  // Figures.
  const captionRe = /^\*Figure (\d+)\.(\d+)\.\*/;
  const figures = [];
  const nextText = (i) => { let j = i + 1; while (j < lines.length && !lines[j].trim()) j++; return j; };
  lines.forEach((l, i) => { if (!inFence[i] && /^\s*!\[[^\]]*\]\([^)]+\)\s*$/.test(l)) figures.push({ at: i, cap: nextText(i) }); });
  for (const b of blocks) if (b.info.toLowerCase() === "mermaid") figures.push({ at: b.start, cap: nextText(b.end) });
  figures.sort((a, b) => a.at - b.at);
  figures.forEach((f, fi) => {
    const m = (lines[f.cap] || "").match(captionRe);
    if (!m) { say(file, f.at + 1, "figure without a caption line `*Figure N.k.* …` after it"); return; }
    if (Number(m[1]) !== num || Number(m[2]) !== fi + 1) say(file, f.cap + 1, `caption numbered ${m[1]}.${m[2]}, expected ${num}.${fi + 1}`);
    const ref = new RegExp(`Figure ${m[1]}\\.${m[2]}(?!\\d)`);
    if (!lines.some((l, i) => i !== f.cap && !inFence[i] && ref.test(l))) say(file, f.cap + 1, `Figure ${m[1]}.${m[2]} is never mentioned in the text`);
  });

  // Sources.
  const [s0, s1] = sec("Sources");
  const rows = [];
  for (let i = s0 + 1; i < s1; i++) if (/^\s*\|/.test(lines[i]) && !inFence[i]) rows.push(i);
  if (rows.length < 3 || !/^\s*\|[\s:|-]+\|\s*$/.test(lines[rows[1]])) { say(file, s0 + 1, "Sources has no table (a header, a separator and at least one row)"); return; }
  for (const i of rows.slice(2)) {
    const cells = lines[i].replace(/^\s*\|/, "").replace(/\|\s*$/, "").split("|").map((c) => c.trim());
    const cell = cells[1] ?? "";
    if (/^derived/i.test(cell)) continue;
    const paths = [...cell.matchAll(/`([^`]+)`/g)].map((m) => m[1]).filter((p) => /^[\w.@-]+(\/[\w.@-]+)+(:\d+(-\d+)?)?$|^[\w-]+\.\w+(:\d+(-\d+)?)?$/.test(p));
    if (!paths.length) { say(file, i + 1, 'sources row without a backticked path at the pin (or a cell starting "derived")'); continue; }
    for (const p of paths) {
      const m = p.match(/^(.*?)(?::(\d+)(?:-(\d+))?)?$/);
      const src = fileAtPin(m[1]);
      if (src === null) { say(file, i + 1, `source ${m[1]} does not exist at the book pin`); continue; }
      if (m[2]) {
        const n = linesOf(src).length, a = Number(m[2]), z = Number(m[3] || m[2]);
        if (a < 1 || z < a || z > n) say(file, i + 1, `source lines ${a}-${z} outside ${m[1]} (${n} lines)`);
      }
    }
  }
}

// --------------------------------------------------------------- run
const files = walk(root).sort();
const chapterRe = /^\d\d-[a-z0-9-]+\.md$/;
const chapters = files.filter((f) => dirname(f) === root && chapterRe.test(basename(f)));
for (const f of files) {
  const scanned = checkCommon(f);
  if (chapters.includes(f)) checkChapter(f, scanned);
}
for (const f of chapters)
  if (!readme.includes(`](${basename(f)})`) && !readme.includes(`](./${basename(f)})`))
    say(join(root, "README.md"), 0, `does not link the chapter ${basename(f)}`);

if (problems.length) {
  console.error(problems.join("\n"));
  console.error(`\ncheck-book: ${problems.length} problem(s) in ${files.length} file(s), ${chapters.length} chapter(s)`);
  process.exit(1);
}
console.log(`check-book: ${files.length} file(s), ${chapters.length} chapter(s) OK (pin ${pin.slice(0, 12)})`);
