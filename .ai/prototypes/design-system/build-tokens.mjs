#!/usr/bin/env node
// build-tokens.mjs — turns tokens.json into tokens.css.
//   node build-tokens.mjs           write tokens.css
//   node build-tokens.mjs --check   exit 1 when tokens.css is out of date
// Shared and light values go to :root; themed values also go to
// [data-theme="light"] and [data-theme="dark"] ("night"), on any element. Never edit tokens.css by hand.
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const src = JSON.parse(readFileSync(join(here, "tokens.json"), "utf8"));

const NAME = /^[a-z][a-z0-9-]*$/;
const UNSAFE = /[;{}\\<>]|url\s*\(|image-set\s*\(|@import/i;

function value(name, v) {
  if (typeof v !== "string" || !v.trim() || UNSAFE.test(v)) throw new Error(`token ${name}: unsafe or empty value`);
  return v;
}

const base = [], light = [], dark = [];
for (const [name, t] of Object.entries(src.tokens)) {
  if (!NAME.test(name)) throw new Error(`bad token name: ${name}`);
  const hasValue = "value" in t, hasThemes = "light" in t || "dark" in t;
  if (hasValue === hasThemes) throw new Error(`token ${name}: give either value, or light and dark`);
  if (hasValue) base.push(`  --${name}: ${value(name, t.value)};`);
  else {
    if (!("light" in t && "dark" in t)) throw new Error(`token ${name}: needs both light and dark`);
    base.push(`  --${name}: ${value(name, t.light)};`);
    light.push(`  --${name}: ${value(name, t.light)};`);
    dark.push(`  --${name}: ${value(name, t.dark)};`);
  }
}

const css = `/* tokens.css — GENERATED from tokens.json by build-tokens.mjs. Do not edit. */
/* ${src.name} ${src.version} — ${src.status} */
:root {
${base.join("\n")}
}

/* Themes also apply to any element, so the guide can show both side by side. */
[data-theme="light"] {
${light.join("\n")}
}

[data-theme="dark"] {
${dark.join("\n")}
}
`;

const out = join(here, "tokens.css");
if (process.argv.includes("--check")) {
  let current = "";
  try { current = readFileSync(out, "utf8"); } catch { /* missing */ }
  if (current !== css) { console.error("tokens.css is out of date: run node build-tokens.mjs"); process.exit(1); }
  console.log("tokens.css is up to date");
} else {
  writeFileSync(out, css);
  console.log(`wrote tokens.css (${base.length} tokens, ${dark.length} night overrides)`);
}
