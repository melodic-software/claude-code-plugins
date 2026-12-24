#!/usr/bin/env node

import fs from "node:fs";
import process from "node:process";

const ABSENT = 4;
const MALFORMED = 5;

const [file, keyPath, mode] = process.argv.slice(2);
if (!file || !keyPath || (mode !== "get" && mode !== "list")) {
  process.exit(MALFORMED);
}

let raw;
try {
  raw = fs.readFileSync(file === "-" ? 0 : file, "utf8");
} catch {
  process.exit(ABSENT);
}

if (raw.trim() === "") {
  process.exit(ABSENT);
}

let cur;
try {
  cur = JSON.parse(raw);
} catch {
  process.exit(MALFORMED);
}

if (cur === null || typeof cur !== "object" || Array.isArray(cur)) {
  process.exit(ABSENT);
}

for (const seg of keyPath.split(".")) {
  if (cur === null || typeof cur !== "object" || Array.isArray(cur) || !Object.hasOwn(cur, seg)) {
    process.exit(ABSENT);
  }
  cur = cur[seg];
}

if (mode === "get") {
  if (typeof cur === "string" && cur.length > 0) {
    process.stdout.write(`${cur}\n`);
    process.exit(0);
  }
  if (typeof cur === "number" || typeof cur === "boolean") {
    process.stdout.write(`${String(cur)}\n`);
    process.exit(0);
  }
  process.exit(ABSENT);
}

if (!Array.isArray(cur)) {
  process.exit(ABSENT);
}

const out = [];
for (const item of cur) {
  if (typeof item !== "string" && typeof item !== "number" && typeof item !== "boolean") {
    process.exit(MALFORMED);
  }
  const s = String(item);
  if (s.length > 0) {
    out.push(s);
  }
}

if (out.length > 0) {
  process.stdout.write(`${out.join("\n")}\n`);
}
