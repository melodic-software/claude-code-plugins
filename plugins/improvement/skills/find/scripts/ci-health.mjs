#!/usr/bin/env node
import { realpathSync } from "node:fs";
import { fileURLToPath } from "node:url";
import {
  buildEnvelope,
  classifyRepoFiles,
  CliError,
  cmp,
  formatEnvelopeText,
  lowerMedian,
  makeCandidate,
  makeGap,
  parseCommonArgs,
  readTextSafe,
  resolveGitRemoteInfo,
  resolveReadRoot,
  resolveRepoIdentity,
  runReadOnlyCmdAsync,
  walkRepoFiles,
} from "./stage1-lib.mjs";

const SCRIPT_REL = "skills/find/scripts/ci-health.mjs";
const DIMENSION = "ci-health";
const DEFAULT_WINDOW_DAYS = 28;
const DEFAULT_BUCKET_DAYS = 7;
const DEFAULT_MAX_FILES = 5000;
const MAX_PAGES_PER_WINDOW = 3;
const PAGE_SIZE = 100;
const MAX_CONCURRENT_REQUESTS = 12;
const FLOATING_ACTION_REFS = new Set([
  "main",
  "master",
  "head",
  "latest",
  "dev",
  "develop",
  "next",
  "nightly",
  "canary",
  "edge",
]);
const FLOATING_IMAGE_TAGS = new Set(["latest", "main", "master", "edge", "nightly", "dev", "canary"]);
const DOC_WORKFLOW_RE = /\b(docs?|markdown|links?|spell|lint-md|md-lint|pages|gh-pages)\b/i;

function usage() {
  return [
    "Usage: node ci-health.mjs [options]",
    "",
    "Read-only Stage 1 CI health probe emitting candidate-handoff/v1.",
    "",
    "Options:",
    "  --repo <path>          Target repository path (default: .)",
    "  --json                 Emit candidate-handoff/v1 JSON on stdout",
    "  --unattended           Run strictly non-interactively (missing prerequisites become gaps)",
    `  --window-days <n>      History span in UTC days (default: ${DEFAULT_WINDOW_DAYS})`,
    `  --bucket-days <n>      Days per bounded created date window (default: ${DEFAULT_BUCKET_DAYS})`,
    `  --max-files <n>        Maximum repository files to walk (default: ${DEFAULT_MAX_FILES})`,
    "  --now <iso>            Override current UTC clock for deterministic window bounds",
    "  --help, -h             Print this help",
  ].join("\n");
}

export function parseArgs(argv) {
  return parseCommonArgs(
    argv,
    {
      windowDays: DEFAULT_WINDOW_DAYS,
      bucketDays: DEFAULT_BUCKET_DAYS,
      maxFiles: DEFAULT_MAX_FILES,
      now: null,
    },
    (flag, nextValue, opts) => {
      if (flag === "--window-days") {
        const raw = nextValue();
        const num = Number(raw);
        if (!/^[1-9]\d*$/.test(raw) || num > 365) {
          throw new CliError(`--window-days ${JSON.stringify(raw)} must be an integer between 1 and 365`);
        }
        opts.windowDays = num;
        return true;
      }
      if (flag === "--bucket-days") {
        const raw = nextValue();
        const num = Number(raw);
        if (!/^[1-9]\d*$/.test(raw) || num > 90) {
          throw new CliError(`--bucket-days ${JSON.stringify(raw)} must be an integer between 1 and 90`);
        }
        opts.bucketDays = num;
        return true;
      }
      if (flag === "--max-files") {
        const raw = nextValue();
        const num = Number(raw);
        if (!/^[1-9]\d*$/.test(raw) || num > 50000) {
          throw new CliError(`--max-files ${JSON.stringify(raw)} must be an integer between 1 and 50000`);
        }
        opts.maxFiles = num;
        return true;
      }
      if (flag === "--now") {
        const raw = nextValue();
        const ms = Date.parse(raw);
        if (Number.isNaN(ms)) throw new CliError(`--now ${JSON.stringify(raw)} is not a valid ISO date`);
        opts.now = ms;
        return true;
      }
      return false;
    },
  );
}

function formatUtcDate(date) {
  return date.toISOString().slice(0, 10);
}

export function buildDateWindows(nowMs, windowDays = DEFAULT_WINDOW_DAYS, bucketDays = DEFAULT_BUCKET_DAYS) {
  const end = new Date(nowMs);
  end.setUTCHours(0, 0, 0, 0);
  const start = new Date(end.getTime() - (windowDays - 1) * 86400 * 1000);
  const windows = [];
  let cursor = new Date(start.getTime());
  while (cursor.getTime() <= end.getTime()) {
    const bucketEnd = new Date(
      Math.min(end.getTime(), cursor.getTime() + (bucketDays - 1) * 86400 * 1000),
    );
    const s = formatUtcDate(cursor);
    const e = formatUtcDate(bucketEnd);
    windows.push({ start: s, end: e, range: `${s}..${e}` });
    cursor = new Date(bucketEnd.getTime() + 86400 * 1000);
  }
  return windows;
}

function isFloatingImageRef(rawImage) {
  const cleaned = rawImage.trim().replace(/^["']|["']$/g, "");
  if (!cleaned || cleaned.startsWith("$") || cleaned.includes("${{")) return null;
  if (/@sha256:[0-9a-f]{64}$/i.test(cleaned)) return null;
  const withoutQuery = cleaned.split(/\s+/)[0];
  const lastSlash = withoutQuery.lastIndexOf("/");
  const lastColon = withoutQuery.lastIndexOf(":");
  if (lastColon <= lastSlash) {
    return { image: withoutQuery, reason: "untagged (implicit :latest)" };
  }
  const tag = withoutQuery.slice(lastColon + 1).toLowerCase();
  if (FLOATING_IMAGE_TAGS.has(tag)) {
    return { image: withoutQuery, reason: `floating :${tag} tag` };
  }
  return null;
}

export function analyzeWorkflowStatic(relPath, content, { repoHasDocs, repoHasLockfiles }) {
  const findings = {
    unpinned: [],
    docOnlyTrigger: null,
    cacheIssues: [],
  };
  const lines = content.split(/\r?\n/);

  let workflowName = "";
  for (const line of lines) {
    const m = /^name:\s*(.+)$/.exec(line);
    if (m) {
      workflowName = m[1].trim().replace(/^["']|["']$/g, "");
      break;
    }
  }

  for (let idx = 0; idx < lines.length; idx += 1) {
    const rawLine = lines[idx];
    const lineNo = idx + 1;
    const stripped = rawLine.replace(/#.*$/, "");

    const usesMatch = /^\s*-?\s*uses:\s*["']?([^\s"']+)["']?/.exec(stripped);
    if (usesMatch) {
      const target = usesMatch[1];
      if (target.startsWith("docker://")) {
        const imgCheck = isFloatingImageRef(target.slice("docker://".length));
        if (imgCheck) {
          findings.unpinned.push({ line: lineNo, ref: target, reason: imgCheck.reason });
        }
      } else if (!target.startsWith("./") && !target.startsWith("../")) {
        const atIdx = target.lastIndexOf("@");
        if (atIdx !== -1) {
          const ref = target.slice(atIdx + 1);
          if (FLOATING_ACTION_REFS.has(ref.toLowerCase())) {
            findings.unpinned.push({
              line: lineNo,
              ref: target,
              reason: `floating @${ref} branch/tag`,
            });
          }
        }
      }
    }

    const imageMatch = /^\s*-?\s*image:\s*["']?([^\s"']+)["']?/.exec(stripped);
    if (imageMatch) {
      const imgCheck = isFloatingImageRef(imageMatch[1]);
      if (imgCheck) {
        findings.unpinned.push({ line: lineNo, ref: imageMatch[1], reason: imgCheck.reason });
      }
    }
  }

  if (repoHasDocs && !DOC_WORKFLOW_RE.test(workflowName) && !DOC_WORKFLOW_RE.test(relPath)) {
    let onLine = -1;
    let onIndent = 0;
    const onEvents = new Map();
    for (let idx = 0; idx < lines.length; idx += 1) {
      const raw = lines[idx];
      const noComment = raw.replace(/#.*$/, "");
      if (!noComment.trim()) continue;
      const indent = noComment.length - noComment.trimStart().length;
      if (onLine === -1) {
        const m = /^(\s*)["']?on["']?:\s*(.*)$/.exec(noComment);
        if (m && indent === 0) {
          onLine = idx + 1;
          onIndent = indent;
          const inline = m[2].trim();
          if (inline) {
            const cleaned = inline.replace(/^\[|\]$/g, "");
            for (const part of cleaned.split(",")) {
              const ev = part.trim().replace(/^["']|["']$/g, "");
              if (ev === "push" || ev === "pull_request" || ev === "pull_request_target") {
                onEvents.set(ev, { line: onLine, hasPathFilter: false });
              }
            }
            break;
          }
        }
        continue;
      }
      if (indent <= onIndent) break;

      const listEv = /^\s*-\s*(push|pull_request|pull_request_target)\s*$/.exec(noComment);
      if (listEv) {
        onEvents.set(listEv[1], { line: idx + 1, hasPathFilter: false });
        continue;
      }
      const keyEv = /^(\s*)(push|pull_request|pull_request_target):\s*(.*)$/.exec(noComment);
      if (keyEv) {
        const evIndent = keyEv[1].length;
        const evName = keyEv[2];
        let hasPathFilter = false;
        for (let j = idx + 1; j < lines.length; j += 1) {
          const sub = lines[j].replace(/#.*$/, "");
          if (!sub.trim()) continue;
          const subIndent = sub.length - sub.trimStart().length;
          if (subIndent <= evIndent) break;
          if (/^\s*(paths|paths-ignore):/.test(sub)) {
            hasPathFilter = true;
            break;
          }
        }
        onEvents.set(evName, { line: idx + 1, hasPathFilter });
      }
    }

    const unfiltered = [...onEvents.entries()]
      .filter(([, meta]) => !meta.hasPathFilter)
      .map(([ev]) => ev)
      .sort(cmp);
    if (unfiltered.length > 0) {
      findings.docOnlyTrigger = {
        line: onLine,
        events: unfiltered,
      };
    }
  }

  let hasAnyCacheStep = false;
  let setupWithoutCache = null;
  for (let idx = 0; idx < lines.length; idx += 1) {
    const stripped = lines[idx].replace(/#.*$/, "");
    const usesMatch = /^(\s*)(?:-\s*)?uses:\s*["']?([^\s"']+)["']?/.exec(stripped);
    if (!usesMatch) continue;
    const stepIndent = usesMatch[1].length;
    const actionName = usesMatch[2].split("@")[0].toLowerCase();

    const blockLines = [];
    for (let j = idx + 1; j < lines.length; j += 1) {
      const sub = lines[j].replace(/#.*$/, "");
      if (!sub.trim()) continue;
      const subIndent = sub.length - sub.trimStart().length;
      if (subIndent < stepIndent || (subIndent === stepIndent && /^\s*-\s/.test(sub))) break;
      blockLines.push({ line: j + 1, text: sub });
    }

    if (actionName === "actions/cache" || actionName === "actions/cache/restore" || actionName === "actions/cache/save") {
      hasAnyCacheStep = true;
      let keyVal = null;
      let keyLine = idx + 1;
      let restoreFirst = null;
      for (let k = 0; k < blockLines.length; k += 1) {
        const b = blockLines[k];
        const km = /^\s*key:\s*(.+)$/.exec(b.text);
        if (km) {
          keyVal = km[1].trim().replace(/^["']|["']$/g, "");
          keyLine = b.line;
        }
        if (/^\s*restore-keys:\s*$/.test(b.text) && k + 1 < blockLines.length) {
          restoreFirst = blockLines[k + 1].text.trim().replace(/^["']|["']$/g, "");
        } else {
          const rm = /^\s*restore-keys:\s*(.+)$/.exec(b.text);
          if (rm && rm[1].trim() !== "|") {
            restoreFirst = rm[1].trim().replace(/^["']|["']$/g, "");
          }
        }
      }
      if (keyVal !== null && !keyVal.includes("hashFiles(") && !keyVal.includes("${{")) {
        findings.cacheIssues.push({
          line: keyLine,
          kind: "static-cache-key",
          detail: `actions/cache key ${JSON.stringify(keyVal)} is static (no hashFiles/expression; stale cache or high miss risk)`,
        });
      }
      if (keyVal !== null && restoreFirst !== null && restoreFirst === keyVal) {
        findings.cacheIssues.push({
          line: keyLine,
          kind: "redundant-restore-key",
          detail: `actions/cache restore-keys duplicates exact key ${JSON.stringify(keyVal)}`,
        });
      }
    }

    if (
      actionName === "actions/setup-node" ||
      actionName === "actions/setup-python" ||
      actionName === "actions/setup-go" ||
      actionName === "actions/setup-java"
    ) {
      const hasCacheProp = blockLines.some((b) => /^\s*cache:\s*\S+/.test(b.text));
      if (hasCacheProp) {
        hasAnyCacheStep = true;
      } else if (repoHasLockfiles && setupWithoutCache === null) {
        setupWithoutCache = {
          line: idx + 1,
          action: actionName,
        };
      }
    }
  }

  if (!hasAnyCacheStep && setupWithoutCache !== null) {
    findings.cacheIssues.push({
      line: setupWithoutCache.line,
      kind: "missing-dependency-cache",
      detail: `${setupWithoutCache.action} omits dependency cache even though lockfiles are present`,
    });
  }

  return findings;
}

export function analyzeContainerStatic(relPath, content) {
  const unpinned = [];
  const lines = content.split(/\r?\n/);
  const isCompose = /\.ya?ml$/i.test(relPath);

  if (isCompose) {
    for (let idx = 0; idx < lines.length; idx += 1) {
      const stripped = lines[idx].replace(/#.*$/, "");
      const m = /^\s*-?\s*image:\s*["']?([^\s"']+)["']?/.exec(stripped);
      if (!m) continue;
      const check = isFloatingImageRef(m[1]);
      if (check) unpinned.push({ line: idx + 1, ref: m[1], reason: check.reason });
    }
    return unpinned;
  }

  const stageAliases = new Set();
  for (let idx = 0; idx < lines.length; idx += 1) {
    const stripped = lines[idx].replace(/#.*$/, "").trim();
    const m = /^FROM\s+(?:--platform=\S+\s+)?(\S+)(?:\s+AS\s+(\S+))?/i.exec(stripped);
    if (!m) continue;
    const img = m[1];
    const alias = m[2];
    if (alias) stageAliases.add(alias.toLowerCase());
    if (img.toLowerCase() === "scratch" || stageAliases.has(img.toLowerCase())) continue;
    const check = isFloatingImageRef(img);
    if (check) unpinned.push({ line: idx + 1, ref: img, reason: check.reason });
  }
  return unpinned;
}

export function evaluateRunHistory(windowResults) {
  const candidates = [];
  const completedRuns = [];
  const windowMedians = [];

  for (const w of windowResults) {
    const durations = [];
    for (const r of w.runs) {
      if (r.status !== "completed") continue;
      completedRuns.push({ ...r, window: w.range });
      const startMs = Date.parse(r.run_started_at ?? "");
      const endMs = Date.parse(r.updated_at ?? "");
      if (Number.isFinite(startMs) && Number.isFinite(endMs) && endMs >= startMs) {
        durations.push(Math.round((endMs - startMs) / 1000));
      }
    }
    if (durations.length > 0) {
      windowMedians.push({
        window: w.range,
        count: durations.length,
        medianSec: lowerMedian(durations),
      });
    }
  }

  const totalCompleted = completedRuns.length;
  if (totalCompleted === 0) {
    return { totalCompleted: 0, candidates, summaryMetrics: null };
  }

  const fullRange =
    windowResults.length > 0
      ? `${windowResults[0].start}..${windowResults[windowResults.length - 1].end}`
      : "";

  const failures = completedRuns.filter((r) => r.conclusion === "failure" || r.conclusion === "timed_out");
  const failureRatio = failures.length / totalCompleted;

  const byPushWorkflowSha = new Map();
  let attemptRetries = 0;
  for (let i = 0; i < completedRuns.length; i += 1) {
    const r = completedRuns[i];
    if (Number(r.run_attempt) > 1) attemptRetries += 1;
    const ev = typeof r.event === "string" ? r.event.toLowerCase() : "";
    if (r.head_sha && ev === "push") {
      const wfKey = `${r.workflow_id ?? r.name ?? "workflow"}::${r.head_sha}::${r.head_branch ?? ""}`;
      let list = byPushWorkflowSha.get(wfKey);
      if (!list) {
        list = [];
        byPushWorkflowSha.set(wfKey, list);
      }
      list.push(i);
    }
  }
  const retriedIndices = new Set();
  for (let i = 0; i < completedRuns.length; i += 1) {
    if (Number(completedRuns[i].run_attempt) > 1) retriedIndices.add(i);
  }
  let unchangedShaReruns = 0;
  for (const indices of byPushWorkflowSha.values()) {
    if (indices.length > 1) {
      unchangedShaReruns += indices.length - 1;
      for (let k = 1; k < indices.length; k += 1) retriedIndices.add(indices[k]);
    }
  }
  const retriedTotal = retriedIndices.size;
  const retryRate = retriedTotal / totalCompleted;

  const perWorkflow = new Map();
  for (const r of completedRuns) {
    const name = r.name || String(r.workflow_id ?? "unknown");
    let stat = perWorkflow.get(name);
    if (!stat) {
      stat = { total: 0, failures: 0, retried: 0 };
      perWorkflow.set(name, stat);
    }
    stat.total += 1;
    if (r.conclusion === "failure" || r.conclusion === "timed_out") stat.failures += 1;
    if (Number(r.run_attempt) > 1) stat.retried += 1;
  }

  if (totalCompleted >= 3 && failureRatio >= 0.15) {
    const pct = Math.round(failureRatio * 100);
    candidates.push(
      makeCandidate({
        id: `${DIMENSION}:failure-ratio`,
        dimension: DIMENSION,
        summary: `CI failure ratio is ${pct}% (${failures.length}/${totalCompleted} completed runs) across ${fullRange}`,
        locations: [{ path: ".github/workflows" }],
        evidence: `ci: ${pct}% failure ratio (${failures.length}/${totalCompleted} completed runs) over ${windowResults.length} bounded created windows (${fullRange}) via gh - rung 2`,
        rung: 2,
        confidence: "medium-high",
        metrics: {
          window: fullRange,
          completed_runs: totalCompleted,
          failed_runs: failures.length,
          failure_ratio: Number(failureRatio.toFixed(4)),
          per_workflow: Object.fromEntries([...perWorkflow.entries()].sort((a, b) => cmp(a[0], b[0]))),
        },
        size_hint: "M",
        human_gated: false,
      }),
    );
  }

  if (totalCompleted >= 3 && (retriedTotal >= 2 || retryRate >= 0.1)) {
    const pct = Math.round(retryRate * 100);
    candidates.push(
      makeCandidate({
        id: `${DIMENSION}:retry-rate`,
        dimension: DIMENSION,
        summary: `CI unchanged-SHA retry rate is ${pct}% (${attemptRetries} run_attempt>1, ${unchangedShaReruns} same-SHA reruns out of ${totalCompleted})`,
        locations: [{ path: ".github/workflows" }],
        evidence: `ci: ${pct}% retry rate (${attemptRetries} run_attempt > 1, ${unchangedShaReruns} unchanged-SHA reruns across ${totalCompleted} completed runs, ${fullRange}) via gh - rung 2`,
        rung: 2,
        confidence: "medium-high",
        metrics: {
          window: fullRange,
          completed_runs: totalCompleted,
          run_attempt_gt_1: attemptRetries,
          unchanged_sha_reruns: unchangedShaReruns,
          retry_rate: Number(retryRate.toFixed(4)),
        },
        size_hint: "M",
        human_gated: false,
      }),
    );
  }

  if (windowMedians.length >= 2) {
    const first = windowMedians[0];
    const last = windowMedians[windowMedians.length - 1];
    const deltaSec = last.medianSec - first.medianSec;
    const ratio = first.medianSec > 0 ? last.medianSec / first.medianSec : last.medianSec > 0 ? Infinity : 1;
    if (deltaSec >= 30 && ratio >= 1.25) {
      candidates.push(
        makeCandidate({
          id: `${DIMENSION}:duration-trend`,
          dimension: DIMENSION,
          summary: `CI median run duration grew from ${first.medianSec}s to ${last.medianSec}s across ${windowMedians.length} windows`,
          locations: [{ path: ".github/workflows" }],
          evidence: `ci: median duration ${first.medianSec}s->${last.medianSec}s (updated_at - run_started_at) across ${windowMedians.length} bounded windows (${fullRange}) via gh - rung 2`,
          rung: 2,
          confidence: "medium-high",
          metrics: {
            window: fullRange,
            buckets: windowMedians,
            first_median_sec: first.medianSec,
            last_median_sec: last.medianSec,
            delta_sec: deltaSec,
          },
          size_hint: "M",
          human_gated: false,
        }),
      );
    }
  }

  if (windowMedians.length >= 1) {
    const last = windowMedians[windowMedians.length - 1];
    if (last.medianSec >= 600) {
      candidates.push(
        makeCandidate({
          id: `${DIMENSION}:slow-duration`,
          dimension: DIMENSION,
          summary: `CI median run duration is ${last.medianSec}s in ${last.window}`,
          locations: [{ path: ".github/workflows" }],
          evidence: `ci: median duration ${last.medianSec}s (>= 600s threshold, updated_at - run_started_at) in ${last.window} via gh - rung 2`,
          rung: 2,
          confidence: "medium-high",
          metrics: {
            window: last.window,
            buckets: windowMedians,
            last_median_sec: last.medianSec,
          },
          size_hint: "M",
          human_gated: false,
        }),
      );
    }
  }

  return {
    totalCompleted,
    candidates,
    summaryMetrics: {
      totalCompleted,
      failures: failures.length,
      attemptRetries,
      unchangedShaReruns,
      windowMedians,
    },
  };
}

async function fetchRunsPage(owner, repoName, w, page, runCmd) {
  const endpoint = `repos/${owner}/${repoName}/actions/runs?created=${w.range}&exclude_pull_requests=true&per_page=${PAGE_SIZE}&page=${page}`;
  const where = `window ${w.range} page ${page}`;
  let res = await runCmd("gh", ["api", endpoint]);
  if (res.status && !/\bHTTP 4\d\d\b/.test(res.stderr ?? "")) res = await runCmd("gh", ["api", endpoint]);
  if (res.error || res.status !== 0) {
    const detail = (res.stderr || res.error?.message || `exit ${res.status}`).trim().split(/\r?\n/)[0];
    return { gap: makeGap("forge-query-failed", "github-actions", `gh api failed for ${where}: ${detail}`) };
  }
  let payload;
  try {
    payload = JSON.parse(res.stdout);
  } catch (err) {
    return {
      gap: makeGap("forge-query-failed", "github-actions", `invalid JSON from gh api for ${where}: ${err.message}`),
    };
  }
  const batch = Array.isArray(payload.workflow_runs) ? payload.workflow_runs : [];
  return { batch, totalCount: Number.isFinite(payload.total_count) ? payload.total_count : batch.length };
}

async function queryGitHubRuns(owner, repoName, windows, runCmd) {
  const gaps = [];
  const windowResults = [];
  const requests = windows.flatMap((w, i) =>
    Array.from({ length: MAX_PAGES_PER_WINDOW }, (_, k) => ({ i, w, page: k + 1 })),
  );
  const fetched = windows.map(() => []);
  let next = 0;
  const worker = async () => {
    while (next < requests.length) {
      const { i, w, page } = requests[next++];
      fetched[i][page - 1] = await fetchRunsPage(owner, repoName, w, page, runCmd);
    }
  };
  await Promise.all(Array.from({ length: Math.min(MAX_CONCURRENT_REQUESTS, requests.length) }, worker));

  for (const [i, w] of windows.entries()) {
    const runs = [];
    let totalCount = 0;
    for (const page of fetched[i]) {
      if (page.gap) {
        gaps.push(page.gap);
        return { ok: false, windowResults, gaps };
      }
      totalCount = page.totalCount;
      runs.push(...page.batch);
      if (runs.length >= totalCount || page.batch.length < PAGE_SIZE) break;
    }
    if (runs.length < totalCount) {
      gaps.push(
        makeGap(
          "window-truncated",
          "github-actions",
          `window ${w.range} returned ${runs.length} of ${totalCount} runs within the ${MAX_PAGES_PER_WINDOW}-page cap`,
        ),
      );
    }
    windowResults.push({ ...w, runs, totalCount });
  }

  return { ok: true, windowResults, gaps };
}

export async function runCiHealth(opts, { runCmd = runReadOnlyCmdAsync } = {}) {
  const startedMs = Date.now();
  const root = resolveReadRoot(opts.repo);
  const remoteInfo = resolveGitRemoteInfo(root);
  const repoId = resolveRepoIdentity(root, remoteInfo);

  const candidates = [];
  const gaps = [];
  let ranAnyCheck = false;

  const maxFiles = opts.maxFiles ?? DEFAULT_MAX_FILES;
  const { files, truncated } = walkRepoFiles(root, { maxFiles });
  if (truncated) {
    gaps.push(
      makeGap(
        "file-limit-reached",
        "source tree",
        `stopped after ${maxFiles} files; pass --max-files to widen coverage`,
      ),
    );
  }
  const classified = classifyRepoFiles(files);
  const repoHasDocs = files.some((f) => /\.md$/i.test(f.name) || /^docs\//i.test(f.rel));
  const repoHasLockfiles = classified.lockfiles.length > 0;

  if (classified.workflows.length > 0 || classified.containers.length > 0) {
    ranAnyCheck = true;
  }

  for (const wf of classified.workflows) {
    const content = readTextSafe(wf.full);
    if (content === null) continue;
    const analysis = analyzeWorkflowStatic(wf.rel, content, { repoHasDocs, repoHasLockfiles });

    if (analysis.unpinned.length > 0) {
      candidates.push(
        makeCandidate({
          id: `${DIMENSION}:unpinned-tags:${wf.rel}`,
          dimension: DIMENSION,
          summary: `${wf.rel} has ${analysis.unpinned.length} floating/unpinned action or image reference(s)`,
          locations: analysis.unpinned.map((u) => ({ path: wf.rel, line: u.line })),
          evidence: `static workflow scan: ${analysis.unpinned.map((u) => `${u.ref} (${u.reason})`).join(", ")} - rung 3`,
          rung: 3,
          confidence: "medium-low",
          metrics: {
            unpinned_count: analysis.unpinned.length,
            refs: analysis.unpinned,
          },
          size_hint: "S",
          human_gated: false,
        }),
      );
    }

    if (analysis.docOnlyTrigger) {
      candidates.push(
        makeCandidate({
          id: `${DIMENSION}:doc-only-trigger:${wf.rel}`,
          dimension: DIMENSION,
          summary: `${wf.rel} triggers on ${analysis.docOnlyTrigger.events.join("/")} without path filters for doc-only changes`,
          locations: [{ path: wf.rel, line: analysis.docOnlyTrigger.line }],
          evidence: `static workflow scan: on.${analysis.docOnlyTrigger.events.join(",")} lacks paths/paths-ignore in a repository with markdown/docs files - rung 3`,
          rung: 3,
          confidence: "medium-low",
          metrics: {
            events: analysis.docOnlyTrigger.events,
          },
          size_hint: "S",
          human_gated: false,
        }),
      );
    }

    if (analysis.cacheIssues.length > 0) {
      candidates.push(
        makeCandidate({
          id: `${DIMENSION}:cache-config:${wf.rel}`,
          dimension: DIMENSION,
          summary: `${wf.rel} has ${analysis.cacheIssues.length} CI cache configuration signal(s)`,
          locations: analysis.cacheIssues.map((c) => ({ path: wf.rel, line: c.line })),
          evidence: `static workflow scan: ${analysis.cacheIssues.map((c) => c.detail).join("; ")} - rung 3`,
          rung: 3,
          confidence: "medium-low",
          metrics: {
            issues: analysis.cacheIssues,
          },
          size_hint: "S",
          human_gated: false,
        }),
      );
    }
  }

  for (const cf of classified.containers) {
    const content = readTextSafe(cf.full);
    if (content === null) continue;
    const unpinned = analyzeContainerStatic(cf.rel, content);
    if (unpinned.length > 0) {
      candidates.push(
        makeCandidate({
          id: `${DIMENSION}:unpinned-image:${cf.rel}`,
          dimension: DIMENSION,
          summary: `${cf.rel} references ${unpinned.length} floating or untagged container image(s)`,
          locations: unpinned.map((u) => ({ path: cf.rel, line: u.line })),
          evidence: `static container scan: ${unpinned.map((u) => `${u.ref} (${u.reason})`).join(", ")} - rung 3`,
          rung: 3,
          confidence: "medium-low",
          metrics: {
            unpinned_count: unpinned.length,
            refs: unpinned,
          },
          size_hint: "S",
          human_gated: false,
        }),
      );
    }
  }

  if (!remoteInfo.isGitRepo) {
    gaps.push(
      makeGap("not-a-repository", "git remote", "target is not a git repository; GitHub Actions run history skipped"),
    );
  } else if (!remoteInfo.parsed) {
    gaps.push(
      makeGap("remote-missing", "git remote", "no parseable git remote URL found; GitHub Actions run history skipped"),
    );
  } else if (!remoteInfo.isGitHub) {
    gaps.push(
      makeGap(
        "non-github-forge",
        "github-actions",
        `remote host ${remoteInfo.parsed.host} is not GitHub; GitHub Actions run history covers GitHub only`,
      ),
    );
  } else if (!remoteInfo.parsed.owner || !remoteInfo.parsed.repoName) {
    gaps.push(
      makeGap("remote-invalid", "git remote", "could not resolve owner/repo from remote URL"),
    );
  } else {
    const ghVer = await runCmd("gh", ["--version"]);
    if (ghVer.error || ghVer.status !== 0) {
      gaps.push(
        makeGap("tool-missing", "gh", "gh CLI not found on PATH; GitHub Actions run history unavailable"),
      );
    } else {
      const ghAuth = await runCmd("gh", ["auth", "status"]);
      if (ghAuth.error || ghAuth.status !== 0) {
        gaps.push(
          makeGap("auth-missing", "gh", "gh CLI is not authenticated; GitHub Actions run history unavailable"),
        );
      } else {
        const nowMs = opts.now ?? Date.now();
        const windows = buildDateWindows(nowMs, opts.windowDays, opts.bucketDays);
        const query = await queryGitHubRuns(remoteInfo.parsed.owner, remoteInfo.parsed.repoName, windows, runCmd);
        gaps.push(...query.gaps);
        if (query.ok) {
          ranAnyCheck = true;
          const evaluated = evaluateRunHistory(query.windowResults);
          if (evaluated.totalCompleted === 0) {
            gaps.push(
              makeGap(
                "no-ci-runs",
                "github-actions",
                `no completed GitHub Actions runs in ${windows[0].start}..${windows[windows.length - 1].end}`,
              ),
            );
          } else {
            candidates.push(...evaluated.candidates);
          }
        }
      }
    }
  }

  return buildEnvelope({
    script: SCRIPT_REL,
    repo: repoId,
    startedMs,
    candidates,
    gaps,
    ranAnyCheck,
  });
}

async function main(argv) {
  let opts;
  try {
    opts = parseArgs(argv);
    if (opts.help) {
      process.stdout.write(`${usage()}\n`);
      return 0;
    }
    const envelope = await runCiHealth(opts);
    process.stdout.write(opts.json ? `${JSON.stringify(envelope, null, 2)}\n` : formatEnvelopeText(envelope));
    return 0;
  } catch (err) {
    if (err instanceof CliError) {
      process.stderr.write(`error: ${err.message}\n`);
      return 2;
    }
    throw err;
  }
}

const isEntry = (() => {
  if (!process.argv[1]) return false;
  try {
    return realpathSync(process.argv[1]) === realpathSync(fileURLToPath(import.meta.url));
  } catch {
    return false;
  }
})();

if (isEntry) {
  process.exitCode = await main(process.argv.slice(2));
}
