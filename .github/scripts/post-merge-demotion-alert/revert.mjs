import { execFileSync } from "node:child_process";
import { appendFileSync, readFileSync } from "node:fs";
import process from "node:process";
import { setTimeout as delay } from "node:timers/promises";
import { pathToFileURL } from "node:url";

import { rateLimitLatch } from "../../actions/log-api-budget/rate-guard.mjs";
import { createGitHubApi } from "../lib/github-git-api.mjs";
import { budgetedClient } from "../lib/github-rest.mjs";
import {
  extractRevertCulprit,
  renderCulpritNotification,
  renderReinstateIssue,
  renderRevertCommitMessage,
  renderRevertFailureEscalation,
  renderRevertPrBody,
} from "./red-main.mjs";

const SHA = /^[0-9a-f]{40}$/;
const ALLOWED_MODES = new Set(["000000", "100644", "100755", "120000"]);
const MAX_BLOB = 64 * 1024 * 1024;

export const ENABLE_AUTO_MERGE_MUTATION = `
  mutation($pullRequestId: ID!, $expectedHeadOid: GitObjectID!) {
    enablePullRequestAutoMerge(input: { pullRequestId: $pullRequestId, mergeMethod: SQUASH, expectedHeadOid: $expectedHeadOid }) {
      pullRequest {
        id
        autoMergeRequest {
          enabledAt
        }
      }
    }
  }
`.trim();

export const ENQUEUE_PULL_REQUEST_MUTATION = `
  mutation($pullRequestId: ID!, $expectedHeadOid: GitObjectID!) {
    enqueuePullRequest(input: { pullRequestId: $pullRequestId, expectedHeadOid: $expectedHeadOid }) {
      mergeQueueEntry {
        id
        position
      }
    }
  }
`.trim();

const gitText = (repo, args) =>
  execFileSync("git", ["-C", repo, ...args], {
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
    maxBuffer: MAX_BLOB,
  });

function parseRawDiffZ(raw) {
  if (!raw) return [];
  const parts = raw.split("\0");
  const changes = [];
  for (let i = 0; i + 1 < parts.length; i += 2) {
    const meta = parts[i];
    const filePath = parts[i + 1];
    if (!meta || !filePath) continue;
    const [srcMode, dstMode, , dstSha] = meta.slice(1).split(" ");
    if (!ALLOWED_MODES.has(srcMode) || !ALLOWED_MODES.has(dstMode)) {
      throw new Error(`revert touches unsupported git mode (${srcMode} -> ${dstMode}) at ${filePath}`);
    }
    changes.push({ path: filePath, srcMode, dstMode, dstSha });
  }
  return changes;
}

export function computeRevertTree(basePath, culpritSha) {
  if (!SHA.test(culpritSha ?? "")) {
    throw new Error("culpritSha must be a 40-hex commit SHA");
  }
  const baseSha = gitText(basePath, ["rev-parse", "HEAD"]).trim();
  const baseTree = gitText(basePath, ["rev-parse", "HEAD^{tree}"]).trim();
  let mergeOut;
  try {
    mergeOut = gitText(basePath, ["merge-tree", "--write-tree", `--merge-base=${culpritSha}`, "HEAD", `${culpritSha}^`]);
  } catch (error) {
    if (error.status === 1) {
      return { ok: false, reason: "the revert conflicts with main's tip" };
    }
    throw error;
  }
  const revertTree = mergeOut.split("\n")[0].trim();
  if (!SHA.test(revertTree)) {
    throw new Error("git merge-tree did not return a tree SHA");
  }
  const raw = gitText(basePath, ["diff-tree", "-r", "--no-renames", "--raw", "--no-abbrev", "-z", "HEAD", revertTree]);
  const changes = parseRawDiffZ(raw).map(({ path, srcMode, dstMode, dstSha }) => {
    if (dstMode === "000000") return { path, mode: srcMode, content: null };
    const content = execFileSync("git", ["-C", basePath, "cat-file", "blob", dstSha], { maxBuffer: MAX_BLOB });
    return { path, mode: dstMode, content };
  });
  return { ok: true, baseSha, baseTree, revertTree, changes };
}

export async function commitRevertTree(changes, { message, baseSha, baseTree, revertTree, gitApi }) {
  if (!changes.length) {
    throw new Error("revert produced no tree changes against main's tip");
  }
  const entries = [];
  for (const { path, mode, content } of changes) {
    entries.push({
      path,
      mode,
      type: "blob",
      sha: content === null ? null : await gitApi.createBlob(Buffer.from(content).toString("base64")),
    });
  }
  const createdTree = await gitApi.createTree(baseTree, entries);
  if (createdTree !== revertTree) {
    throw new Error(`built revert tree ${createdTree} does not match expected ${revertTree}`);
  }
  return gitApi.createCommit(message, createdTree, [baseSha]);
}

export async function pushRevertBranch({ branch, culpritSha, basePath, message, gitApi }) {
  const computed = computeRevertTree(basePath, culpritSha);
  if (!computed.ok) {
    throw new Error(computed.reason);
  }
  let existingSha = null;
  try {
    existingSha = await gitApi.readBranch(branch);
  } catch (error) {
    if (error?.status !== 404) throw error;
  }
  if (existingSha) {
    const existingCommit = await gitApi.getCommit(existingSha);
    if (existingCommit?.tree?.sha === computed.revertTree) {
      return { status: "reused", branch, headSha: existingSha, baseSha: computed.baseSha, revertTree: computed.revertTree };
    }
    throw new Error(`branch ${branch} already exists with a different tree; refusing to force-push`);
  }
  const headSha = await commitRevertTree(computed.changes, {
    message,
    baseSha: computed.baseSha,
    baseTree: computed.baseTree,
    revertTree: computed.revertTree,
    gitApi,
  });
  await gitApi.createRef(`refs/heads/${branch}`, headSha);
  return { status: "pushed", branch, headSha, baseSha: computed.baseSha, revertTree: computed.revertTree };
}

export async function findExistingRevertPr(call, repo, { culpritSha, branch }) {
  const owner = String(repo).split("/")[0];
  const byBranch = (await call("GET", `/repos/${repo}/pulls?state=all&head=${encodeURIComponent(`${owner}:${branch}`)}&per_page=20`)) ?? [];
  const branchMatch = byBranch.find((pr) => pr?.head?.ref === branch || extractRevertCulprit(pr?.body) === culpritSha);
  if (branchMatch) return branchMatch;
  const byLabel = (await call("GET", `/repos/${repo}/issues?state=all&labels=auto-revert&sort=created&direction=desc&per_page=100`)) ?? [];
  return byLabel.find((i) => i.pull_request && extractRevertCulprit(i.body) === culpritSha) ?? null;
}

async function notifyCulpritPr({ call, repo, culpritSha, culpritNumber, revertPrUrl, runUrl }) {
  if (!culpritNumber) return;
  const marker = `<!-- red-main-revert-notice culprit=${culpritSha} -->`;
  const comments = (await call("GET", `/repos/${repo}/issues/${culpritNumber}/comments?per_page=100`)) ?? [];
  if (comments.some((c) => String(c?.body ?? "").includes(marker))) return;
  await call("POST", `/repos/${repo}/issues/${culpritNumber}/comments`, {
    body: renderCulpritNotification({ culprit: { sha: culpritSha, number: culpritNumber }, revertPrUrl, runUrl }),
  });
}

async function ensureReinstateIssue({ call, repo, culpritSha, culpritNumber, revertPrUrl, runUrl, reinstateTitle }) {
  if (!reinstateTitle) return;
  const marker = `<!-- red-main-reinstate culprit=${culpritSha} -->`;
  const issues = (await call("GET", `/repos/${repo}/issues?state=all&per_page=100`)) ?? [];
  if (issues.some((i) => !i.pull_request && String(i?.body ?? "").includes(marker))) return;
  const payload = renderReinstateIssue({ culprit: { sha: culpritSha, number: culpritNumber }, revertPrUrl, runUrl });
  await call("POST", `/repos/${repo}/issues`, { title: reinstateTitle || payload.title, body: payload.body });
}

export async function openRevertPr({
  call,
  repo,
  branch,
  culpritSha,
  culpritNumber = null,
  title,
  body,
  runUrl,
  reinstateTitle = "",
  labels = ["auto-revert"],
}) {
  const existing = await findExistingRevertPr(call, repo, { culpritSha, branch });
  if (existing) {
    return {
      status: "existing",
      prNumber: existing.number,
      prUrl: existing.html_url,
      state: existing.state,
      nodeId: existing.node_id ?? null,
      headSha: existing.head?.sha ?? null,
    };
  }
  const pr = await call("POST", `/repos/${repo}/pulls`, { title, body, head: branch, base: "main", draft: false });
  if (labels.length > 0) {
    await call("POST", `/repos/${repo}/issues/${pr.number}/labels`, { labels });
  }
  await notifyCulpritPr({ call, repo, culpritSha, culpritNumber, revertPrUrl: pr.html_url, runUrl });
  await ensureReinstateIssue({ call, repo, culpritSha, culpritNumber, revertPrUrl: pr.html_url, runUrl, reinstateTitle });
  return {
    status: "opened",
    prNumber: pr.number,
    prUrl: pr.html_url,
    nodeId: pr.node_id ?? null,
    headSha: pr.head?.sha ?? null,
  };
}

export async function armAutoMerge(graphql, { pullRequestId, expectedHeadOid }) {
  const id = typeof pullRequestId === "string" ? pullRequestId.trim() : "";
  if (!id) throw new Error("pullRequestId must be a non-empty string");
  if (!SHA.test(expectedHeadOid ?? "")) throw new Error("expectedHeadOid must be a 40-hex commit SHA");
  const data = await graphql(ENABLE_AUTO_MERGE_MUTATION, { pullRequestId: id, expectedHeadOid });
  const enabledAt = data?.enablePullRequestAutoMerge?.pullRequest?.autoMergeRequest?.enabledAt ?? null;
  return { status: "armed", enabledAt };
}

export async function escalateRevertFailure({ call, repo, logNumber, culprit, revert, run, stage, error }) {
  if (!logNumber) return { escalated: false };
  const body = renderRevertFailureEscalation({ culprit, revert, run, stage, error });
  await call("POST", `/repos/${repo}/issues/${logNumber}/comments`, { body });
  return { escalated: true, logNumber, body };
}

function emitOutput(env, pairs) {
  if (!env.GITHUB_OUTPUT) return;
  const text = Object.entries(pairs)
    .filter(([, value]) => value !== undefined && value !== null)
    .map(([key, value]) => `${key}=${String(value).replace(/[\r\n]+/g, " ")}\n`)
    .join("");
  if (text) appendFileSync(env.GITHUB_OUTPUT, text);
}

const splitChecks = (raw) =>
  String(raw ?? "")
    .split(",")
    .map((item) => item.trim())
    .filter(Boolean);

async function runPush(env) {
  const gitApi = createGitHubApi({
    token: env.GH_TOKEN || env.GITHUB_TOKEN,
    repository: env.REPOSITORY || env.GITHUB_REPOSITORY,
    apiUrl: env.GITHUB_API_URL || "https://api.github.com",
    fetch: rateLimitLatch.guard(globalThis.fetch),
  });
  const subject = String(env.REVERT_TITLE ?? "").replace(/^revert:\s*/i, "");
  const message = env.REVERT_MESSAGE_FILE
    ? readFileSync(env.REVERT_MESSAGE_FILE, "utf8")
    : env.REVERT_MESSAGE ||
      renderRevertCommitMessage({
        culprit: { sha: env.CULPRIT_SHA, message: subject },
        runUrl: env.RUN_URL || "",
        checks: splitChecks(env.FAILING_CHECKS),
      });
  const result = await pushRevertBranch({
    branch: env.REVERT_BRANCH,
    culpritSha: env.CULPRIT_SHA,
    basePath: env.BASE_PATH || ".base",
    message,
    gitApi,
  });
  emitOutput(env, { "push-status": result.status, "head-sha": result.headSha, branch: result.branch });
  console.log(`red-main revert push: ${result.status} ${result.branch} at ${result.headSha}`);
}

async function runPublish(env) {
  const call = budgetedClient(
    { ...env, GITHUB_TOKEN: env.GH_TOKEN || env.GITHUB_TOKEN },
    { budget: Number(env.CALL_BUDGET ?? 50), pace: () => delay(300) },
  );
  const culpritNumber = Number(env.CULPRIT_NUMBER) || null;
  const body = env.REVERT_BODY_FILE
    ? readFileSync(env.REVERT_BODY_FILE, "utf8")
    : env.REVERT_BODY ||
      renderRevertPrBody({
        culprit: { sha: env.CULPRIT_SHA, number: culpritNumber },
        run: { id: env.RUN_ID || "", attempt: Number(env.RUN_ATTEMPT) || 2, url: env.RUN_URL || "" },
        verdict: { reason: env.VERDICT_REASON || "confirmed red", checks: splitChecks(env.FAILING_CHECKS) },
        record: Number(env.RECORD_NUMBER) || null,
        log: Number(env.LOG_NUMBER) || null,
      });
  const result = await openRevertPr({
    call,
    repo: env.REPOSITORY || env.GITHUB_REPOSITORY,
    branch: env.REVERT_BRANCH,
    culpritSha: env.CULPRIT_SHA,
    culpritNumber,
    title: env.REVERT_TITLE,
    body,
    runUrl: env.RUN_URL,
    reinstateTitle: env.REINSTATE_TITLE || "",
  });
  emitOutput(env, { "pr-status": result.status, "pr-number": result.prNumber, "pr-url": result.prUrl });
  console.log(`red-main revert publish: ${result.status} #${result.prNumber} (${result.prUrl})`);
}

async function runEscalate(env) {
  const call = budgetedClient(env, { budget: Number(env.CALL_BUDGET ?? 20), pace: () => delay(300) });
  await escalateRevertFailure({
    call,
    repo: env.REPOSITORY || env.GITHUB_REPOSITORY,
    logNumber: Number(env.LOG_NUMBER) || null,
    culprit: { sha: env.CULPRIT_SHA, number: Number(env.CULPRIT_NUMBER) || null },
    revert: { branch: env.REVERT_BRANCH || "" },
    run: { id: env.RUN_ID || "", attempt: env.RUN_ATTEMPT || "2", url: env.RUN_URL || "" },
    stage: env.STAGE || "revert",
    error: env.ERROR_MESSAGE || "rollback failed",
  });
  console.log(`red-main revert escalated on #${env.LOG_NUMBER}`);
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  const commands = { push: runPush, publish: runPublish, escalate: runEscalate };
  const fn = commands[process.argv[2]];
  if (!fn) {
    console.error("usage: revert.mjs push|publish|escalate");
    process.exit(2);
  }
  Promise.resolve()
    .then(() => fn(process.env))
    .catch((error) => {
      const msg = String(error?.message ?? error).replace(/[\r\n]+/g, " ");
      console.log(`::error::${msg}`);
      process.exitCode = 1;
    });
}
