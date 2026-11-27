#!/usr/bin/env node
// Light documentation check, used by the `docs` CI job and runnable locally:
//
//   node .github/scripts/check-docs.mjs            # every tracked Markdown file
//   node .github/scripts/check-docs.mjs a.md b.md  # only these files
//
// It fails when a relative link or image in a Markdown file points to a file
// that does not exist, or when a file still holds a merge-conflict marker.
// External links (http, https, mailto) and in-page anchors are not fetched.
// No dependencies: plain Node 18+.
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import { dirname, join, normalize } from "node:path";

const root = execFileSync("git", ["rev-parse", "--show-toplevel"], { encoding: "utf8" }).trim();
// Installed third-party skill copies are not ours to fix.
const skip = [/^\.claude\/skills\//, /^\.agents\/skills\//];

function trackedMarkdown() {
  return execFileSync("git", ["ls-files", "-z", "--", "*.md"], { cwd: root, encoding: "utf8" })
    .split("\0")
    .filter(Boolean);
}

const files = (process.argv.length > 2 ? process.argv.slice(2) : trackedMarkdown())
  .filter((f) => f.endsWith(".md") && !skip.some((re) => re.test(f)) && existsSync(join(root, f)));

const linkRe = /!?\[[^\]]*\]\(\s*<?([^)\s>]+)>?(?:\s+"[^"]*")?\s*\)/g;
const problems = [];

for (const file of files) {
  const text = readFileSync(join(root, file), "utf8");
  // Ignore fenced code blocks: they show syntax, not links.
  const lines = text.split("\n");
  let inFence = false;
  lines.forEach((line, i) => {
    if (/^\s*(```|~~~)/.test(line)) { inFence = !inFence; return; }
    if (inFence) return;
    if (/^(<{7}|>{7})( |$)/.test(line)) problems.push(`${file}:${i + 1}: merge-conflict marker`);
    for (const m of line.replace(/`[^`]*`/g, "").matchAll(linkRe)) {
      const target = m[1];
      if (/^(https?:|mailto:|#|data:)/i.test(target)) continue;
      const path = decodeURIComponent(target.split("#")[0].split("?")[0]);
      if (!path) continue;
      const abs = path.startsWith("/") ? join(root, path) : normalize(join(root, dirname(file), path));
      if (!existsSync(abs)) problems.push(`${file}:${i + 1}: broken link -> ${target}`);
    }
  });
}

if (problems.length) {
  console.error(problems.join("\n"));
  console.error(`\ncheck-docs: ${problems.length} problem(s) in ${files.length} file(s)`);
  process.exit(1);
}
console.log(`check-docs: ${files.length} Markdown file(s) OK`);
