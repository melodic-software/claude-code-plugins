#!/usr/bin/env node
import process from "node:process";
import { pathToFileURL } from "node:url";
import { evaluateToolCall, markerDir, readLiveMarkers } from "../scripts/sweep-audit-guard.mjs";

function readStdin(stream) {
  return new Promise((resolve) => {
    let raw = "";
    stream.setEncoding("utf8");
    stream.on("data", (chunk) => {
      raw += chunk;
    });
    stream.on("end", () => resolve(raw));
    stream.on("error", () => resolve(""));
  });
}

async function main() {
  if (process.env.CLAUDE_PLUGIN_OPTION_SWEEP_ALL_WRITE_GUARD_ENABLED === "false") return;
  const markers = readLiveMarkers(markerDir(process.env));
  if (markers.length === 0) return;

  const raw = await readStdin(process.stdin);
  let payload = null;
  try {
    payload = JSON.parse(raw);
  } catch {
    payload = null;
  }
  const reason = evaluateToolCall(payload, markers);
  if (reason) {
    process.stdout.write(
      `${JSON.stringify({
        hookSpecificOutput: {
          hookEventName: "PreToolUse",
          permissionDecision: "deny",
          permissionDecisionReason: reason,
        },
      })}\n`,
    );
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((err) => {
    process.stderr.write(`sweep-all-write-guard: ${err?.message ?? err}\n`);
    process.exit(2);
  });
}
