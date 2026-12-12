#!/usr/bin/env node

import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const FLOOR = /^>=\s*(\d+(?:\.\d+){0,2})$/;

const parts = (v) => {
  const p = v.split(".").map(Number);
  return [p[0] ?? 0, p[1] ?? 0, p[2] ?? 0];
};

export function checkNodeFloor(range, version) {
  const m = FLOOR.exec(typeof range === "string" ? range.trim() : "");
  if (!m) {
    return {
      ok: false,
      message: `ai-briefing setup cannot read a single ">=N" floor from engines.node (${JSON.stringify(range)})`,
    };
  }
  const floor = m[1];
  const have = parts(version);
  const need = parts(floor);
  for (let i = 0; i < 3; i += 1) {
    if (have[i] !== need[i]) {
      if (have[i] > need[i]) break;
      return {
        ok: false,
        message: `ai-briefing setup requires Node.js >=${floor} (found ${version})`,
      };
    }
  }
  return { ok: true, floor };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const manifest = process.argv[2];
  let range;
  try {
    range = JSON.parse(readFileSync(manifest, "utf8")).engines?.node;
  } catch (err) {
    console.error(`ai-briefing setup cannot read ${manifest}: ${err.message}`);
    process.exit(1);
  }
  const result = checkNodeFloor(range, process.versions.node);
  if (!result.ok) {
    console.error(result.message);
    process.exit(1);
  }
}
