#!/usr/bin/env node
// GENERATED from lib/check-convention-facts.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";

const QUANTIFIER = /\b(every|all|always|never|each)\b(?=\W+\w)/i;
const NOT_YET = /^##\s+Not yet\s*#*\s*$/i;
const SECTION_END = /^#{1,2}\s/;
const FENCE = /^\s*(`{3,}|~{3,})/;
const FENCE_CLOSE = /^\s*(`{3,}|~{3,})\s*$/;
const LIST_ITEM = /^\s*(?:[-*+]|\d+[.)])\s+/;

function sentences(text) {
  return text.split(/(?<=[.!?])\s+/).filter((s) => s.trim());
}

function frontmatterOffset(lines) {
  if (lines[0]?.trim() !== "---") return 0;
  const end = lines.findIndex((l, i) => i > 0 && l.trim() === "---");
  return end > 0 ? end + 1 : 0;
}

function advanceFenceOrComment(line, state) {
  if (state.fence) {
    const close = FENCE_CLOSE.exec(line);
    if (close && close[1][0] === state.fence[0] && close[1].length >= state.fence.length)
      state.fence = null;
    return true;
  }
  if (state.inComment) {
    if (line.includes("-->")) state.inComment = false;
    return true;
  }
  const open = FENCE.exec(line);
  if (open) {
    state.fence = open[1];
    state.ruleOpen = false;
    return true;
  }
  return false;
}

function firstUniversalClaimInLine(prose, state) {
  if (!prose.trim() || LIST_ITEM.test(prose)) state.ruleOpen = false;
  let hit = null;
  for (const sentence of sentences(prose.replace(LIST_ITEM, ""))) {
    const rule = state.ruleOpen || /^\W*New\b/.test(sentence);
    state.ruleOpen = rule && !/[.!?]\s*$/.test(sentence);
    if (!rule && !hit) hit = QUANTIFIER.exec(sentence);
  }
  return hit;
}

export function findClaims(text) {
  const lines = text.split(/\r?\n/);
  const claims = [];
  const state = { fence: null, inComment: false, notYet: false, ruleOpen: false };
  for (let i = frontmatterOffset(lines); i < lines.length; i++) {
    const line = lines[i];
    if (advanceFenceOrComment(line, state)) continue;
    let prose = line.replace(/`[^`]*`/g, "``").replace(/<!--.*?-->/g, "");
    if (prose.includes("<!--")) {
      prose = prose.slice(0, prose.indexOf("<!--"));
      state.inComment = true;
    }
    if (SECTION_END.test(line)) state.notYet = NOT_YET.test(line.trim());
    if (state.notYet || /^\s*#/.test(line)) {
      state.ruleOpen = false;
      continue;
    }
    const hit = firstUniversalClaimInLine(prose, state);
    if (hit) claims.push({ line: i + 1, word: hit[1].toLowerCase(), text: line.trim() });
  }
  return claims;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const files = process.argv.slice(2);
  if (!files.length || files.some((f) => f.startsWith("-"))) {
    console.error("usage: check-convention-facts.mjs <file>...");
    process.exit(2);
  }
  const texts = [];
  for (const file of files) {
    try {
      texts.push([file, readFileSync(file, "utf8")]);
    } catch (err) {
      console.error(`check-convention-facts: cannot read ${file}: ${err.code ?? err.message}`);
      process.exit(2);
    }
  }
  for (const [file, text] of texts) {
    for (const { line, word, text: found } of findClaims(text)) {
      console.log(`${file}:${line}: universal claim "${word}": ${found}`);
    }
  }
}
