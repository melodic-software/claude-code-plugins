import { appendFileSync, readFileSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

import { repoPath } from "../lib/github-repo-root.mjs";

const { hitFingerprint, scanLeak, WARN_ONLY } = await import(
  pathToFileURL(repoPath("lib/publish-gate.mjs")).href
);

const HEADING = "### Harness problems reported by `measure-skill-edit`";

const stripControlChars = (value) => {
  let out = "";
  for (let i = 0; i < value.length; i += 1) {
    const code = value.charCodeAt(i);
    out += code <= 0x1f || code === 0x7f ? " " : value[i];
  }
  return out;
};

const escapeMarkdown = (text) =>
  text.replace(/[&<>`*_[\]|\\]/gu, (ch) =>
    ch === "&" ? "&amp;" : ch === "<" ? "&lt;" : ch === ">" ? "&gt;" : `\\${ch}`,
  );

const blockingLabel = (scan) => scan.block ?? (scan.warn ? WARN_ONLY : null);

export function renderHarnessProblems(
  rawBytes,
  { sourcePath = "proposal/proposal.json" } = {},
) {
  const rawBuf = Buffer.isBuffer(rawBytes)
    ? rawBytes
    : Buffer.from(String(rawBytes), "utf8");
  const rawHit = blockingLabel(scanLeak(rawBuf));
  if (rawHit) {
    return {
      blocked: true,
      summary: `${HEADING}\n\nSkipped rendering harness problems because the credential scanner blocked the payload:\n${hitFingerprint(rawBuf, rawHit, sourcePath)}\n`,
    };
  }
  let parsed;
  try {
    parsed = JSON.parse(rawBuf.toString("utf8"));
  } catch {
    return { blocked: false, summary: "" };
  }
  const list = Array.isArray(parsed?.harnessProblems)
    ? parsed.harnessProblems
        .filter((item) => typeof item === "string")
        .map((item) =>
          stripControlChars(item).replace(/\s+/gu, " ").trim().slice(0, 300),
        )
        .filter((item) => item !== "")
        .slice(0, 10)
    : [];
  if (list.length === 0) return { blocked: false, summary: "" };
  const rendered = `${HEADING}\n\n${list.map((p) => `- ${escapeMarkdown(p)}`).join("\n")}\n\n`;
  const renderedBuf = Buffer.from(rendered, "utf8");
  const renderedHit = blockingLabel(scanLeak(renderedBuf));
  if (renderedHit) {
    return {
      blocked: true,
      summary: `${HEADING}\n\nSkipped rendering harness problems because the credential scanner blocked the rendered summary:\n${hitFingerprint(renderedBuf, renderedHit, sourcePath)}\n`,
    };
  }
  return { blocked: false, summary: rendered };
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
