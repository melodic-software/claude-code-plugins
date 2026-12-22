import { execFileSync } from "node:child_process";
import { existsSync, statSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

const REPO_RE = /^[A-Za-z0-9._-]+\/[A-Za-z0-9._-]+$/u;
const SHA40_RE = /^[0-9a-f]{40}$/u;
const POSITIVE_INT_RE = /^[1-9][0-9]*$/u;

function defaultReadComments(repo, prNumber) {
  const raw = execFileSync(
    "gh",
    [
      "api",
      `repos/${repo}/issues/${prNumber}/comments?per_page=100`,
      "--paginate",
      "--slurp",
    ],
    { encoding: "utf8", maxBuffer: 32 * 1024 * 1024 },
  );
  const pages = JSON.parse(raw);
  if (!Array.isArray(pages) || !pages.every(Array.isArray)) {
    throw new Error("comments response was not an array of pages");
  }
  return pages.flat();
}

export function parseCheckedPrs(raw) {
  const parts = String(raw ?? "")
    .split(",")
    .map((part) => part.trim())
    .filter(Boolean);
  if (parts.length === 0 || !parts.every((part) => POSITIVE_INT_RE.test(part))) {
    throw new Error(
      `CHECKED_PRS '${String(raw ?? "")}' is empty or invalid; refusing merge group while the lanes kill switch is on.`,
    );
  }
  return parts.map(Number);
}

function validateKillSwitchEnv(env) {
  const repo = String(env.GITHUB_REPOSITORY ?? "");
  const baseSha = String(env.BASE_SHA ?? "");
  const baseConfig = String(env.BASE_CONFIG ?? "");
  const lanesAppId = String(env.LANES_APP_ID ?? "");
  if (!REPO_RE.test(repo)) {
    throw new Error(`invalid GITHUB_REPOSITORY '${repo}'; refusing merge group.`);
  }
  if (!SHA40_RE.test(baseSha)) {
    throw new Error(`the base commit '${baseSha}' is not a commit SHA.`);
  }
  if (!POSITIVE_INT_RE.test(lanesAppId)) {
    throw new Error(
      `LANES_APP_ID '${lanesAppId}' is not a positive integer; refusing merge group.`,
    );
  }
  return { repo, baseSha, baseConfig, lanesAppId };
}

async function loadMergeHoldsModule(baseConfig, baseSha) {
  const mergeHoldsPath = path.join(
    baseConfig,
    ".github",
    "scripts",
    "pr-merge",
    "merge-holds.mjs",
  );
  if (!baseConfig || !existsSync(mergeHoldsPath) || statSync(mergeHoldsPath).size === 0) {
    throw new Error(`cannot read merge-holds.mjs at ${baseSha}; re-run this run.`);
  }
  const mod = await import(pathToFileURL(mergeHoldsPath).href);
  if (typeof mod.fromRest !== "function" || typeof mod.switchHold !== "function") {
    throw new Error(
      `merge-holds.mjs at ${baseSha} does not export fromRest and switchHold; refusing merge group.`,
    );
  }
  return mod;
}

function readPrCommentsFailClosed(readComments, repo, pr) {
  try {
    const comments = readComments(repo, pr);
    if (!Array.isArray(comments)) {
      throw new Error("comments must be an array");
    }
    return comments;
  } catch {
    throw new Error(
      `#${pr}: the lanes kill switch is on and PR comments could not be read; refusing merge group.`,
    );
  }
}

function evaluatePrPinHold({ mod, pr, comments, lanesAppId, enabled, repoEnabled }) {
  let reason;
  try {
    reason = mod.switchHold(
      { number: pr, user: { type: "User" } },
      {
        appId: lanesAppId,
        enabled,
        repoEnabled,
        items: comments.map(mod.fromRest),
      },
    );
  } catch {
    throw new Error(
      `#${pr}: merge-holds.mjs switchHold could not evaluate kill switch; refusing merge group.`,
    );
  }
  if (reason) {
    throw new Error(reason);
  }
}

export async function checkKillSwitchPins(env = process.env, deps = {}) {
  const readComments = deps.readComments ?? defaultReadComments;
  const enabled = String(env.AUTOMATION_LANES_ENABLED ?? "");
  const repoEnabled = String(env.AUTOMATION_LANES_REPO_ENABLED ?? "");
  if (enabled === "true" && repoEnabled === "true") {
    return { checked: [], skipped: true };
  }
  const { repo, baseSha, baseConfig, lanesAppId } = validateKillSwitchEnv(env);
  const prs = parseCheckedPrs(env.CHECKED_PRS);
  const mod = await loadMergeHoldsModule(baseConfig, baseSha);

  for (const pr of prs) {
    const comments = readPrCommentsFailClosed(readComments, repo, pr);
    evaluatePrPinHold({ mod, pr, comments, lanesAppId, enabled, repoEnabled });
  }
  return { checked: prs, skipped: false };
}

async function main() {
  try {
    await checkKillSwitchPins(process.env);
  } catch (error) {
    const msg = error instanceof Error ? error.message : String(error);
    process.stdout.write(`::error::${msg.replaceAll("%", "%25")}\n`);
    process.exitCode = 1;
  }
}

if (
  process.argv[1] &&
  import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href
) {
  await main();
}
