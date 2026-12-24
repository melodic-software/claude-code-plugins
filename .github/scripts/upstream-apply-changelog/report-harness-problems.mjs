import { appendFileSync, readFileSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

import { repoPath } from "../lib/github-repo-root.mjs";

const { hitFingerprint, scanLeak, WARN_ONLY } = await import(
  pathToFileURL(repoPath("lib/publish-gate.mjs")).href
);

const escapeMarkdown = (text) =>
  text.replace(/[&<>`*_[\]|\\]/g, (ch) =>
    ch === "&" ? "&amp;" : ch === "<" ? "&lt;" : ch === ">" ? "&gt;" : `\\${ch}`,
  );

const blockingLabel = (scan) => scan.block ?? (scan.warn ? WARN_ONLY : null);

const HEADING = "### Harness problems reported by upstream-apply-changelog";

function blockedResult(buf, what, sourcePath) {
  const hit = blockingLabel(scanLeak(buf));
  if (!hit) return null;
  return {
    blocked: true,
    summary: `${HEADING}\n\nSkipped rendering harness problems because the credential scanner blocked the ${what}:\n${hitFingerprint(buf, hit, sourcePath)}\n`,
  };
}

export function renderHarnessProblems(
  rawBytes,
  { sourcePath = "scan-only/harness-problems.json" } = {},
) {
  const rawBuf = Buffer.isBuffer(rawBytes) ? rawBytes : Buffer.from(String(rawBytes), "utf8");
  const rawBlocked = blockedResult(rawBuf, "payload", sourcePath);
  if (rawBlocked) return rawBlocked;
  let parsed;
  try {
    parsed = JSON.parse(rawBuf.toString("utf8"));
  } catch {
    return { blocked: false, summary: "" };
  }
  const list = Array.isArray(parsed?.harnessProblems)
    ? parsed.harnessProblems
        .filter((item) => typeof item === "string" && item.trim() !== "")
        .slice(0, 10)
    : [];
  if (list.length === 0) return { blocked: false, summary: "" };
  const rendered = `${HEADING}\n\n${list.map((p) => `- ${escapeMarkdown(p)}`).join("\n")}\n\n`;
  return (
    blockedResult(Buffer.from(rendered, "utf8"), "rendered summary", sourcePath) ?? {
      blocked: false,
      summary: rendered,
    }
  );
}

export function main(env = process.env) {
  const file = env.PROBLEMS_FILE;
  const summaryPath = env.GITHUB_STEP_SUMMARY;
  if (!file || !summaryPath) return 0;
  const { blocked, summary } = renderHarnessProblems(readFileSync(file));
  if (summary) appendFileSync(summaryPath, summary, "utf8");
  return blocked ? 1 : 0;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  process.exitCode = main(process.env);
}
