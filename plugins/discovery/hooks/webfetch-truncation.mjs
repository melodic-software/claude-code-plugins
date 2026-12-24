#!/usr/bin/env node

import { pathToFileURL } from "node:url";

import { isHookEnabled } from "../lib/hook-enabled.mjs";
import { readStdinBounded } from "../lib/hook-stdin-bounded.mjs";

export const MAX_STDIN_BYTES = 2 * 1024 * 1024;
const IDLE_MS = 2000;

const MARKER_LINE = /^\[(?:Content truncated\b[^\]\n]*|[^\]\n]*\bcontinues\b[^\]\n]*)\]$/;

export const MAX_URL_CHARS = 200;

export function pageName(raw) {
  let u;
  try {
    u = new URL(String(raw));
  } catch {
    return "this page";
  }
  if (u.protocol !== "https:" && u.protocol !== "http:") return "this page";
  const name = u.origin + u.pathname;
  return name.length > MAX_URL_CHARS ? name.slice(0, MAX_URL_CHARS) + "..." : name;
}

export function decide(payload) {
  if (payload?.tool_name !== "WebFetch") return null;
  const response = payload.tool_response;
  const result = typeof response === "string" ? response : response?.result;
  if (typeof result !== "string") return null;
  const last = result.trimEnd().split("\n").pop().trim();
  if (!MARKER_LINE.test(last)) return null;
  const url = pageName(payload.tool_input?.url);
  return `discovery: the WebFetch result for ${url} ends in a truncation placeholder, so it covers only part of the page. /discovery:read-docs reads the whole page, or the sections asked for, from the docs cache.`;
}

async function main() {
  if (!isHookEnabled("discovery", "webfetch_truncation_enabled", true)) return;
  const stdin = await readStdinBounded({
    timeoutKind: "idle",
    timeoutMs: IDLE_MS,
    maxBytes: MAX_STDIN_BYTES,
  });
  if (stdin.status !== "complete" || !stdin.text) return;
  let payload;
  try {
    payload = JSON.parse(stdin.text);
  } catch {
    return;
  }
  const context = decide(payload);
  if (context) {
    process.stdout.write(
      JSON.stringify({
        hookSpecificOutput: { hookEventName: "PostToolUse", additionalContext: context },
      }),
    );
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch(() => {});
}
