#!/usr/bin/env node
// The hook input carries agent_id only inside a subagent:
// https://code.claude.com/docs/en/hooks#common-input-fields.

import { existsSync, readFileSync, realpathSync } from "node:fs";
import { basename, dirname, isAbsolute, join, resolve } from "node:path";
import { pathToFileURL } from "node:url";

export const MARKER = ".fetch-boards-out";

function realish(p) {
  let tail = "";
  let cur = p;
  for (;;) {
    try {
      return join(realpathSync(cur), tail);
    } catch {
      const up = dirname(cur);
      if (up === cur) return p;
      tail = join(basename(cur), tail);
      cur = up;
    }
  }
}

function markedOutDir(file) {
  for (let dir = dirname(file); ; dir = dirname(dir)) {
    if (existsSync(join(dir, MARKER))) return dir;
    if (dirname(dir) === dir) return null;
  }
}

function allowedManifest(out, file) {
  if (dirname(file) !== out) return false;
  try {
    const name = JSON.parse(readFileSync(join(out, MARKER), "utf8"))?.manifest;
    return typeof name === "string" && name !== "" && name === basename(file);
  } catch {
    return false;
  }
}

export function decide(payload) {
  if (payload?.agent_id || payload?.tool_name !== "Read") return null;
  const raw = payload.tool_input?.file_path;
  if (typeof raw !== "string" || raw === "") return null;
  const base = typeof payload.cwd === "string" && payload.cwd ? payload.cwd : process.cwd();
  const file = realish(isAbsolute(raw) ? resolve(raw) : resolve(base, raw));
  const out = markedOutDir(file);
  if (!out || allowedManifest(out, file)) return null;
  return `route read denied: ${file} is under the fetch-boards --out directory ${out}; page files, .parsed.json sidecars and records files there are read only by a multi-agent:board-reader subagent`;
}

function main() {
  let raw = "";
  process.stdin.on("data", (d) => {
    raw += d;
  });
  process.stdin.on("end", () => {
    let payload;
    try {
      payload = JSON.parse(raw);
    } catch {
      return;
    }
    const reason = decide(payload);
    if (reason) {
      process.stdout.write(
        JSON.stringify({
          hookSpecificOutput: {
            hookEventName: "PreToolUse",
            permissionDecision: "deny",
            permissionDecisionReason: reason,
          },
        }),
      );
    }
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) main();
