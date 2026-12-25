import { closeSync, fstatSync, openSync, readFileSync, readSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

import { isHookEnabled } from "../lib/hook-enabled.mjs";

const CHUNK = 64 * 1024;
export const MAX_TAIL_BYTES = 8 * 1024 * 1024;

const STATE = String.raw`\b(?:clean|pushed|unpushed|merged|unmerged)\b`;
const CLAIMS = [
  new RegExp(
    String.raw`\b(?:every|all|none of|no)\s+(?:(?!(?:this|that|current)\b)[\w-]+\s+){0,3}worktrees?\b[^.\n]{0,60}` +
      STATE,
    "gi",
  ),
  new RegExp(String.raw`\bworktrees\b[^.\n]{0,20}\ball\b[^.\n]{0,40}` + STATE, "gi"),
];
const NEGATED = /\bnot\b|n't\b|\bcannot\b/i;
const AUDIT_RUN =
  /(?:^|[\s;&|(])(?:[^\s;&|()"']*[\\/])?(?:python(?:3(?:\.\d+)?)?|py(?:\s+-3)?)(?:\.exe)?\s+(?:-\S+\s+)*(?:"[^"\n]*worktree-audit\.py"|'[^'\n]*worktree-audit\.py'|[^\s"';&|]*worktree-audit\.py)([^;&|\n]*)/gm;
const FENCE = /^ {0,3}(```|~~~)[^\n]*\n[\s\S]*?(?:^ {0,3}\1[^\n]*$|(?![\s\S]))/gm;

const script = join(dirname(fileURLToPath(import.meta.url)), "..", "scripts", "worktree-audit.py");

export const reason = () =>
  "source-control: this reply claims something about a whole set of worktrees (every, all, none, no ... " +
  "clean, pushed, merged), but this turn ran no worktree-audit. A loop over some paths, one root, or a " +
  "compare against @{u} or origin/main gets the set wrong. Run " +
  `\`python3 "${script}"\` (python on Windows; every configured root, no --root; detached HEADs skipped), then report only the rows it lists, ` +
  "or narrow the claim to the worktrees you actually checked.";

export function claims(message) {
  if (typeof message !== "string") return false;
  const text = message.replace(FENCE, "");
  for (const pattern of CLAIMS) {
    for (const match of text.matchAll(pattern)) {
      const clause = text
        .slice(0, match.index)
        .split(/[.,;:\n]/)
        .pop();
      if (!NEGATED.test(clause)) return true;
    }
  }
  return false;
}

export function ranAudit(command) {
  for (const match of command.matchAll(AUDIT_RUN)) {
    if (!/(?:^|\s)--root\b/.test(match[1])) return true;
  }
  return false;
}

function isPrompt(entry) {
  if (entry?.type !== "user" || entry.isMeta || entry.isSidechain || entry.isCompactSummary)
    return false;
  const content = entry.message?.content;
  if (typeof content === "string") return true;
  return Array.isArray(content) && !content.some((block) => block?.type === "tool_result");
}

function commandsOf(entry) {
  if (entry?.type !== "assistant" || entry.isSidechain) return [];
  const content = entry.message?.content;
  if (!Array.isArray(content)) return [];
  return content
    .filter((block) => block?.type === "tool_use" && typeof block.input?.command === "string")
    .map((block) => block.input.command);
}

export function turnCommands(transcriptPath) {
  const fd = openSync(transcriptPath, "r");
  try {
    let end = fstatSync(fd).size;
    const floor = Math.max(0, end - MAX_TAIL_BYTES);
    let carry = Buffer.alloc(0);
    const commands = [];
    while (end > floor) {
      const start = Math.max(floor, end - CHUNK);
      const chunk = Buffer.alloc(end - start);
      readSync(fd, chunk, 0, chunk.length, start);
      end = start;
      let data = Buffer.concat([chunk, carry]);
      carry = Buffer.alloc(0);
      if (end > floor) {
        const cut = data.indexOf(0x0a);
        if (cut < 0) {
          carry = data;
          continue;
        }
        carry = data.subarray(0, cut);
        data = data.subarray(cut + 1);
      }
      const lines = data.toString("utf8").split("\n");
      for (let i = lines.length - 1; i >= 0; i--) {
        if (!lines[i].trim()) continue;
        let entry;
        try {
          entry = JSON.parse(lines[i]);
        } catch {
          continue;
        }
        if (isPrompt(entry)) return commands;
        commands.push(...commandsOf(entry));
      }
    }
    return commands;
  } finally {
    closeSync(fd);
  }
}

export function decide(payload, readCommands = turnCommands) {
  if (payload?.hook_event_name !== "Stop" || payload.stop_hook_active) return null;
  if (!claims(payload.last_assistant_message)) return null;
  if (typeof payload.transcript_path !== "string" || !payload.transcript_path) return null;
  let commands;
  try {
    commands = readCommands(payload.transcript_path);
  } catch {
    return null;
  }
  if (commands.some(ranAudit)) return null;
  return { decision: "block", reason: reason() };
}

function main() {
  if (!isHookEnabled("source-control", "worktree_claim_gate_enabled", true)) return;
  let payload;
  try {
    payload = JSON.parse(readFileSync(0, "utf8"));
  } catch {
    return;
  }
  const out = decide(payload);
  if (out) process.stdout.write(`${JSON.stringify(out)}\n`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) main();
