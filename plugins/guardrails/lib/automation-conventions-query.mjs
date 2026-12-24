#!/usr/bin/env node
// GENERATED from lib/automation-conventions-query.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.

import fs from "node:fs";
import process from "node:process";

const ABSENT = 4;
const MALFORMED = 5;
const UNUSABLE = 6;
const MISPLACED = 7;
const BYTE_ORDER_MARK = /^\uFEFF/;
const CONTROL_CHARACTER = /\p{Cc}/u;

const [file, keyPath, mode] = process.argv.slice(2);
if (!file || !keyPath || !["get", "list", "line", "lines"].includes(mode)) {
  process.exit(MALFORMED);
}
const strict = mode === "line" || mode === "lines";
const wantsList = mode === "list" || mode === "lines";

function isObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function isNumberOrBoolean(value) {
  return typeof value === "number" || typeof value === "boolean";
}

function isOneLine(value) {
  return isNumberOrBoolean(value) || (typeof value === "string" && !CONTROL_CHARACTER.test(value));
}

let raw;
try {
  raw = fs.readFileSync(file === "-" ? 0 : file, "utf8").replace(BYTE_ORDER_MARK, "");
} catch {
  process.exit(ABSENT);
}

if (raw.trim() === "") {
  process.exit(strict ? MALFORMED : ABSENT);
}

let cur;
try {
  cur = JSON.parse(raw);
} catch {
  process.exit(MALFORMED);
}

if (!isObject(cur)) {
  process.exit(strict ? MALFORMED : ABSENT);
}

for (const seg of keyPath.split(".")) {
  if (strict && cur !== null && !isObject(cur)) {
    process.exit(MISPLACED);
  }
  if (!isObject(cur) || !Object.hasOwn(cur, seg)) {
    process.exit(ABSENT);
  }
  cur = cur[seg];
}

if (strict && cur !== null) {
  const usable = wantsList
    ? Array.isArray(cur) && cur.every(isOneLine)
    : isOneLine(cur) && cur !== "";
  if (!usable) {
    process.exit(UNUSABLE);
  }
}

if (!wantsList) {
  if (!isNumberOrBoolean(cur) && (typeof cur !== "string" || cur === "")) {
    process.exit(ABSENT);
  }
  process.stdout.write(`${String(cur)}\n`);
  process.exit(0);
}

if (!Array.isArray(cur)) {
  process.exit(ABSENT);
}

if (!cur.every((item) => typeof item === "string" || isNumberOrBoolean(item))) {
  process.exit(MALFORMED);
}

const out = cur.map(String).filter((item) => item !== "");
if (out.length > 0) {
  process.stdout.write(`${out.join("\n")}\n`);
}
