#!/usr/bin/env node
import { existsSync as _existsSync } from "node:fs";
import { dirname as _dirname, join as _join } from "node:path";
import { fileURLToPath as _fileURLToPath, pathToFileURL as _pathToFileURL } from "node:url";

function _findPluginRoot(fromUrl) {
  let dir = _dirname(_fileURLToPath(fromUrl));
  while (!_existsSync(_join(dir, ".claude-plugin", "plugin.json"))) {
    const parent = _dirname(dir);
    if (parent === dir) throw new Error(`Could not locate plugin root from ${fromUrl}`);
    dir = parent;
  }
  return dir;
}
const _PLUGIN_ROOT = _findPluginRoot(import.meta.url);
const _pluginPath = (rel) => _join(_PLUGIN_ROOT, rel);
const _pluginUrl = (rel) => _pathToFileURL(_pluginPath(rel));
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync, statSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";

const { RateLimited, runGh } = await import(_pluginUrl("lib/gh-run.mjs").href);

export const CALL_BUDGET = 200;
export const SLICE_DAYS = 7;
export const SEARCH_CAP = 1000;
export const SPLIT_THRESHOLD = 950;
export const MIN_SLICE_SECONDS = 60;
export const TIMELINE_BUDGET_RATIO = 0.7;

const REVERT_SUBJECT = /^Revert "|^revert(\([^)]*\))?!?: /;

export class BudgetExhausted extends Error {}
export class UsageError extends Error {}

export { RateLimited };

const day = (epoch) => new Date(epoch * 1000).toISOString().slice(0, 10);
const iso = (epoch) => new Date(epoch * 1000).toISOString().replace(".000Z", "Z");
const round2 = (n) => (n === null ? null : Math.round(n * 100) / 100);
const ratio = (part, whole) => (whole === 0 ? null : Math.round((part / whole) * 10000) / 10000);
const pct = (r) => (r === null ? "n/a" : `${Math.round(r * 1000) / 10}%`);

export function periodOf(epoch, bucket) {
  if (bucket === "week") {
    const monday = 345600 + Math.floor((epoch - 345600) / 604800) * 604800;
    return new Date(monday * 1000).toISOString().slice(0, 10);
  }
  return new Date(epoch * 1000).toISOString().slice(0, 7);
}

export function percentile(values, p) {
  if (!values.length) return null;
  const sorted = [...values].sort((a, b) => a - b);
  if (sorted.length === 1) return sorted[0];
  const idx = p * (sorted.length - 1);
  const lo = Math.floor(idx);
  const hi = Math.ceil(idx);
  if (lo === hi) return sorted[lo];
  return sorted[lo] + (sorted[hi] - sorted[lo]) * (idx - lo);
}

export function resolveReadyAt(pr) {
  if (pr.readyAt !== undefined) return pr.readyAt;
  if (!pr.timelineItems) return null;
  if (Object.is(pr.timelineItems.pageInfo?.hasPreviousPage, true)) return null;
  const nodes = pr.timelineItems.nodes ?? [];
  const mergedMs = Date.parse(pr.mergedAt);
  const events = nodes
    .filter((e) => e?.createdAt && Date.parse(e.createdAt) <= mergedMs)
    .sort((a, b) => Date.parse(a.createdAt) - Date.parse(b.createdAt));
  if (events.length === 0) return pr.createdAt ?? null;
  const lastReady = events.filter((e) => e.__typename === "ReadyForReviewEvent").at(-1);
  return lastReady ? lastReady.createdAt : null;
}

export function normalizePr(raw) {
  const createdMs = Date.parse(raw.createdAt);
  const mergedMs = Date.parse(raw.mergedAt);
  if (!Number.isFinite(createdMs) || !Number.isFinite(mergedMs)) return null;
  const readyAt = resolveReadyAt(raw);
  const readyMs = readyAt ? Date.parse(readyAt) : NaN;
  return {
    number: raw.number ?? null,
    createdAt: raw.createdAt,
    mergedAt: raw.mergedAt,
    mergedEpoch: Math.floor(mergedMs / 1000),
    readyAt: Number.isFinite(readyMs) ? readyAt : null,
    openToMergedHours: Math.max(0, (mergedMs - createdMs) / 3600000),
    readyToMergeHours: Number.isFinite(readyMs) ? Math.max(0, (mergedMs - readyMs) / 3600000) : null,
    isRevert: typeof raw.isRevert === "boolean" ? raw.isRevert : REVERT_SUBJECT.test(String(raw.title ?? "")),
  };
}

function summarize(items) {
  const openHours = items.map((p) => p.openToMergedHours);
  const readyHours = items.map((p) => p.readyToMergeHours).filter((v) => v !== null);
  const revertPrs = items.filter((p) => p.isRevert).length;
  return {
    merged_prs: items.length,
    open_to_merged_hours_median: round2(percentile(openHours, 0.5)),
    open_to_merged_hours_p90: round2(percentile(openHours, 0.9)),
    ready_to_merge_prs: readyHours.length,
    ready_to_merge_hours_median: round2(percentile(readyHours, 0.5)),
    ready_to_merge_hours_p90: round2(percentile(readyHours, 0.9)),
    revert_prs: revertPrs,
    revert_pr_rate: ratio(revertPrs, items.length),
  };
}

export function compute({ since, until, bucket = "week", prs = [], truncated = [], gaps = [] }) {
  const inWindow = [];
  for (const raw of prs) {
    const p = normalizePr(raw);
    if (!p) continue;
    if (p.mergedEpoch < since || p.mergedEpoch >= until) continue;
    inWindow.push(p);
  }
  const byPeriod = new Map();
  for (const p of inWindow) {
    const key = periodOf(p.mergedEpoch, bucket);
    if (!byPeriod.has(key)) byPeriod.set(key, []);
    byPeriod.get(key).push(p);
  }
  const periods = [];
  const seenPeriods = new Set();
  for (let ts = since; ts < until; ts += 86400) {
    const key = periodOf(ts, bucket);
    if (!seenPeriods.has(key)) {
      seenPeriods.add(key);
      periods.push(key);
    }
  }
  const lastKey = periodOf(until - 1, bucket);
  if (!seenPeriods.has(lastKey)) periods.push(lastKey);

  const days = (until - since) / 86400;
  const baseTotals = summarize(inWindow);
  const totals = {
    ...baseTotals,
    merged_prs_per_week: round2((inWindow.length * 7) / days),
    ready_to_merge_coverage: ratio(baseTotals.ready_to_merge_prs, inWindow.length),
  };
  const trend = periods.map((period) => ({ period, ...summarize(byPeriod.get(period) ?? []) }));
  return {
    since: day(since),
    until: day(until - 1),
    bucket,
    truncated: [...truncated],
    gaps: [...gaps],
    totals,
    trend,
  };
}

export function buildHandoffEnvelope({ result, repo, elapsedMs, statusOverride = null }) {
  const gaps = [...(result?.gaps ?? [])];
  for (const t of result?.truncated ?? []) {
    if (!gaps.some((g) => g.code === "search-cap-truncated" && g.detail === t)) {
      gaps.push({ code: "search-cap-truncated", surface: "github search api", detail: t });
    }
  }
  const candidates = [];
  if (result && statusOverride !== "gap") {
    const active = result.trend.filter((row) => row.merged_prs > 0);
    const hasPartial = gaps.length > 0;
    const confidence = hasPartial ? "medium-low" : "medium-high";
    if (active.length >= 2 && result.totals.merged_prs >= 4) {
      const half = Math.floor(active.length / 2);
      const early = active.slice(0, half);
      const recent = active.slice(active.length - half);
      const earlyMed = round2(percentile(early.map((r) => r.open_to_merged_hours_median).filter((v) => v !== null), 0.5));
      const recentMed = round2(percentile(recent.map((r) => r.open_to_merged_hours_median).filter((v) => v !== null), 0.5));
      const earlyP90 = round2(percentile(early.map((r) => r.open_to_merged_hours_p90).filter((v) => v !== null), 0.5));
      const recentP90 = round2(percentile(recent.map((r) => r.open_to_merged_hours_p90).filter((v) => v !== null), 0.5));
      const counterText = `counter-metrics: ${result.totals.revert_prs}/${result.totals.merged_prs} revert PRs (${pct(result.totals.revert_pr_rate)})`;

      if (earlyMed !== null && recentMed !== null && recentMed - earlyMed >= 1 && (earlyMed === 0 ? recentMed >= 2 : recentMed >= earlyMed * 1.25)) {
        candidates.push({
          id: "pr-cycle-time:open-to-merged-median",
          dimension: "pr-cycle-time",
          summary: `Median PR open-to-merged cycle time rose from ${earlyMed}h to ${recentMed}h across ${result.bucket} periods`,
          locations: [{ path: "." }],
          evidence: `Median PR open-to-merged hours rose from ${earlyMed}h (early half) to ${recentMed}h (recent half) over ${result.totals.merged_prs} merged PRs (window p90 ${result.totals.open_to_merged_hours_p90}h); ${counterText}`,
          rung: 2,
          confidence,
          metrics: {
            early_median_hours: earlyMed,
            recent_median_hours: recentMed,
            window_median_hours: result.totals.open_to_merged_hours_median,
            window_p90_hours: result.totals.open_to_merged_hours_p90,
            merged_prs: result.totals.merged_prs,
            revert_prs: result.totals.revert_prs,
            revert_pr_rate: result.totals.revert_pr_rate,
          },
          size_hint: "M",
          human_gated: true,
        });
      }

      if (earlyP90 !== null && recentP90 !== null && recentP90 - earlyP90 >= 2 && (earlyP90 === 0 ? recentP90 >= 4 : recentP90 >= earlyP90 * 1.25)) {
        candidates.push({
          id: "pr-cycle-time:open-to-merged-p90",
          dimension: "pr-cycle-time",
          summary: `p90 PR open-to-merged cycle time rose from ${earlyP90}h to ${recentP90}h across ${result.bucket} periods`,
          locations: [{ path: "." }],
          evidence: `p90 PR open-to-merged hours rose from ${earlyP90}h (early half) to ${recentP90}h (recent half) over ${result.totals.merged_prs} merged PRs (window median ${result.totals.open_to_merged_hours_median}h); ${counterText}`,
          rung: 2,
          confidence,
          metrics: {
            early_p90_hours: earlyP90,
            recent_p90_hours: recentP90,
            window_p90_hours: result.totals.open_to_merged_hours_p90,
            window_median_hours: result.totals.open_to_merged_hours_median,
            merged_prs: result.totals.merged_prs,
            revert_prs: result.totals.revert_prs,
            revert_pr_rate: result.totals.revert_pr_rate,
          },
          size_hint: "M",
          human_gated: true,
        });
      }
    }

    const readyActive = result.trend.filter((row) => row.ready_to_merge_prs > 0);
    if (readyActive.length >= 2 && result.totals.ready_to_merge_prs >= 4) {
      const half = Math.floor(readyActive.length / 2);
      const earlyReady = readyActive.slice(0, half);
      const recentReady = readyActive.slice(readyActive.length - half);
      const earlyRP90 = round2(percentile(earlyReady.map((r) => r.ready_to_merge_hours_p90).filter((v) => v !== null), 0.5));
      const recentRP90 = round2(percentile(recentReady.map((r) => r.ready_to_merge_hours_p90).filter((v) => v !== null), 0.5));
      if (earlyRP90 !== null && recentRP90 !== null && recentRP90 - earlyRP90 >= 2 && (earlyRP90 === 0 ? recentRP90 >= 4 : recentRP90 >= earlyRP90 * 1.25)) {
        candidates.push({
          id: "pr-cycle-time:ready-to-merge-p90",
          dimension: "pr-cycle-time",
          summary: `p90 PR ready-to-merge cycle time rose from ${earlyRP90}h to ${recentRP90}h across ${result.bucket} periods`,
          locations: [{ path: "." }],
          evidence: `p90 PR ready-to-merge hours rose from ${earlyRP90}h (early half) to ${recentRP90}h (recent half) over ${result.totals.ready_to_merge_prs} timeline-covered PRs (open-to-merged median ${result.totals.open_to_merged_hours_median}h, p90 ${result.totals.open_to_merged_hours_p90}h); counter-metrics: ${result.totals.revert_prs}/${result.totals.merged_prs} revert PRs (${pct(result.totals.revert_pr_rate)})`,
          rung: 2,
          confidence,
          metrics: {
            early_ready_to_merge_p90_hours: earlyRP90,
            recent_ready_to_merge_p90_hours: recentRP90,
            window_ready_to_merge_p90_hours: result.totals.ready_to_merge_hours_p90,
            window_ready_to_merge_median_hours: result.totals.ready_to_merge_hours_median,
            ready_to_merge_prs: result.totals.ready_to_merge_prs,
            merged_prs: result.totals.merged_prs,
            revert_prs: result.totals.revert_prs,
            revert_pr_rate: result.totals.revert_pr_rate,
          },
          size_hint: "M",
          human_gated: true,
        });
      }
    }
  }

  const status = statusOverride ?? (gaps.length === 0 ? "ok" : "partial");
  return {
    schema_version: "candidate-handoff/v1",
    producer: {
      plugin: "work-items",
      skill: "measure-delivery",
      script: "skills/measure-delivery/scripts/pr-cycle-time.mjs",
    },
    repo,
    status,
    elapsed_ms: Math.max(0, Math.round(elapsedMs)),
    candidates: status === "gap" ? [] : candidates,
    gaps,
  };
}

const fmtHours = (v) => (v === null ? "n/a" : String(v));

export function renderMarkdown(result) {
  const out = [`Window ${result.since} to ${result.until} (${result.bucket}).`];
  for (const t of result.truncated ?? []) out.push(`PARTIAL: ${t}`);
  for (const g of result.gaps ?? []) out.push(`PARTIAL (${g.code}): ${g.detail}`);
  out.push("");
  out.push("| period | merged_prs | open_to_merged_median_h | open_to_merged_p90_h | ready_to_merge_median_h | ready_to_merge_p90_h | revert_prs | revert_pr_rate |");
  out.push("| --- | --- | --- | --- | --- | --- | --- | --- |");
  const rowLine = (label, r) =>
    `| ${label} | ${r.merged_prs} | ${fmtHours(r.open_to_merged_hours_median)} | ${fmtHours(r.open_to_merged_hours_p90)} | ${fmtHours(r.ready_to_merge_hours_median)} | ${fmtHours(r.ready_to_merge_hours_p90)} | ${r.revert_prs} | ${pct(r.revert_pr_rate)} |`;
  for (const row of result.trend) out.push(rowLine(row.period, row));
  out.push(rowLine("Window", result.totals));
  return `${out.join("\n")}\n`;
}

const SEARCH_WITH_TIMELINE = `query($q: String!, $after: String) {
  search(type: ISSUE, query: $q, first: 25, after: $after) {
    issueCount pageInfo { hasNextPage endCursor }
    nodes { ... on PullRequest {
      number title createdAt mergedAt
      timelineItems(itemTypes: [READY_FOR_REVIEW_EVENT, CONVERT_TO_DRAFT_EVENT], last: 10) {
        pageInfo { hasPreviousPage }
        nodes { __typename ... on ReadyForReviewEvent { createdAt } ... on ConvertToDraftEvent { createdAt } }
      }
    } }
  }
}`;

const SEARCH_LIGHT = `query($q: String!, $after: String) {
  search(type: ISSUE, query: $q, first: 50, after: $after) {
    issueCount pageInfo { hasNextPage endCursor }
    nodes { ... on PullRequest { number title createdAt mergedAt } }
  }
}`;

export function searchMergedSlices({
  since,
  until,
  buildQuery,
  fetchPage,
  sliceSeconds = SLICE_DAYS * 86400,
  splitThreshold = SPLIT_THRESHOLD,
  searchCap = SEARCH_CAP,
  minSliceSeconds = MIN_SLICE_SECONDS,
  onNode,
  onTruncated,
}) {
  const stack = [];
  for (let from = since; from < until; from += sliceSeconds) {
    stack.push([from, Math.min(from + sliceSeconds, until)]);
  }
  stack.reverse();
  const seenPrs = new Set();
  while (stack.length) {
    const [from, to] = stack.pop();
    const q = buildQuery(iso(from), iso(to - 1));
    const first = fetchPage(q, null);
    if (first.issueCount >= splitThreshold) {
      const span = to - from;
      if (span > minSliceSeconds) {
        const mid = Math.floor((from + to) / 2);
        if (mid > from && mid < to) {
          stack.push([mid, to], [from, mid]);
          continue;
        }
      }
      if (first.issueCount >= searchCap) {
        onTruncated(`${q}: ${first.issueCount} pull requests, of which a search reads ${searchCap}`);
      }
    }
    let page = first;
    for (;;) {
      for (const node of page.nodes ?? []) {
        if (node?.number !== undefined) {
          if (seenPrs.has(node.number)) continue;
          seenPrs.add(node.number);
        }
        onNode(node);
      }
      if (!page.pageInfo?.hasNextPage) break;
      page = fetchPage(q, page.pageInfo.endCursor);
    }
  }
}

export function createBudgetedGh({ budget = CALL_BUDGET, ghRunner = runGh, cwd } = {}) {
  let calls = 0;
  const ghCall = (args, { raw = false } = {}) => {
    if (calls >= budget) throw new BudgetExhausted(`the call budget of ${budget} is spent`);
    calls += 1;
    const text = ghRunner(args, { cwd, maxBuffer: 1 << 28, tag: "pr-cycle-time" });
    return raw ? text : JSON.parse(text);
  };
  return { ghCall, getCalls: () => calls, budget };
}

export function fetchSnapshot({
  repo,
  since,
  until,
  budget = CALL_BUDGET,
  ghRunner = runGh,
  cwd,
  sliceSeconds = SLICE_DAYS * 86400,
  splitThreshold = SPLIT_THRESHOLD,
  searchCap = SEARCH_CAP,
  minSliceSeconds = MIN_SLICE_SECONDS,
  unattended = false,
} = {}) {
  const { ghCall, getCalls } = createBudgetedGh({ budget, ghRunner, cwd });
  const prs = [];
  const truncated = [];
  const gaps = [];
  const timelineCutoff = Math.floor(budget * TIMELINE_BUDGET_RATIO);
  let timelineSkipped = false;

  try {
    searchMergedSlices({
      since,
      until,
      sliceSeconds,
      splitThreshold,
      searchCap,
      minSliceSeconds,
      buildQuery: (fromIso, toIso) => `repo:${repo} is:pr is:merged merged:${fromIso}..${toIso}`,
      fetchPage: (q, after) => {
        const useTimeline = getCalls() < timelineCutoff;
        if (!useTimeline && !timelineSkipped) {
          timelineSkipped = true;
          gaps.push({
            code: "ready-to-merge-budget-skipped",
            surface: "pull request timeline",
            detail: `skipped ready-for-review timeline reads after ${getCalls()} of ${budget} calls so open-to-merged cycle time could finish within budget`,
          });
        }
        const query = useTimeline ? SEARCH_WITH_TIMELINE : SEARCH_LIGHT;
        return ghCall(["api", "graphql", "-f", `query=${query}`, "-f", `q=${q}`, ...(after ? ["-f", `after=${after}`] : [])]).data.search;
      },
      onNode: (node) => {
        if (!node?.createdAt || !node?.mergedAt) return;
        prs.push({
          number: node.number,
          createdAt: node.createdAt,
          mergedAt: node.mergedAt,
          readyAt: resolveReadyAt(node),
          isRevert: REVERT_SUBJECT.test(String(node.title ?? "")),
        });
      },
      onTruncated: (msg) => truncated.push(msg),
    });
  } catch (error) {
    if (error instanceof BudgetExhausted || (unattended && error instanceof RateLimited)) {
      gaps.push({
        code: error instanceof RateLimited ? "rate-limited" : "call-budget-exhausted",
        surface: "github api",
        detail: `${error.message} (after ${getCalls()} gh calls)`,
      });
    } else {
      throw error;
    }
  }

  return { schema: 1, repo, since, until, calls: getCalls(), truncated, gaps, prs };
}

export function repoIdentity(dir) {
  const abs = resolve(dir);
  try {
    const raw = execFileSync("git", ["-C", dir, "remote", "get-url", "origin"], { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] }).trim();
    if (raw) {
      const cleaned = raw.replace(/\.git$/, "");
      const https = /^https?:\/\/[^/]+\/(.+)$/.exec(cleaned);
      if (https) return https[1];
      const sshUrl = /^ssh:\/\/[^/]+\/(.+)$/.exec(cleaned);
      if (sshUrl) return sshUrl[1];
      const scp = /^[^@]+@[^:]+:(.+)$/.exec(cleaned);
      if (scp) return scp[1];
      return cleaned;
    }
  } catch {
    return abs;
  }
  return abs;
}

function usage() {
  return [
    "Weekly or monthly median and p90 PR open-to-merged (and ready-to-merge) cycle time from GitHub.",
    "",
    "Usage: pr-cycle-time.mjs [fetch --out FILE] [--repo <dir>] [--since <YYYY-MM-DD>] [--until <YYYY-MM-DD>] [--bucket week|month] [--format json|md] [--snapshot <file>] [--json|--handoff-json] [--unattended]",
    "  --repo          repository directory (default: current directory)",
    "  --since         first UTC day of the window (default: 84 days ending with --until)",
    "  --until         last UTC day of the window, inclusive (default: now)",
    "  --bucket        trend period: week (ISO weeks, Monday start) or month",
    "  --format        json or md (default: json)",
    "  --snapshot      read a saved snapshot JSON file offline (zero gh calls)",
    "  --json          print a candidate-handoff/v1 envelope to stdout (alias: --handoff-json)",
    "  --unattended    strictly read-only with no prompts; missing forge access or rate limits become gaps[]",
    "",
    "Exit 0 report/envelope written; 2 usage; 3 rate limited (without --unattended/--json); 1 error.",
    "",
  ].join("\n");
}

export function parseArgs(argv, now = Date.now()) {
  const opts = { action: "run", dir: ".", format: "json", formatSet: false, bucket: "week", handoff: false, unattended: false, help: false };
  const rest = [...argv];
  if (rest[0] === "fetch") opts.action = rest.shift();
  const seen = new Set();
  const valueFlags = { "--repo": "dir", "--since": "since", "--until": "until", "--bucket": "bucket", "--format": "format", "--snapshot": "snapshot", "--out": "out" };
  while (rest.length) {
    const flag = rest.shift();
    if (flag === "-h" || flag === "--help") {
      opts.help = true;
      return opts;
    }
    if (flag === "--json" || flag === "--handoff-json") {
      if (seen.has("--json")) throw new UsageError(`${flag} given twice`);
      seen.add("--json");
      opts.handoff = true;
      continue;
    }
    if (flag === "--unattended") {
      if (seen.has("--unattended")) throw new UsageError("--unattended given twice");
      seen.add("--unattended");
      opts.unattended = true;
      continue;
    }
    if (!valueFlags[flag]) throw new UsageError(`unknown argument: ${flag}`);
    if (seen.has(flag)) throw new UsageError(`${flag} given twice`);
    const value = rest.shift();
    if (value === undefined) throw new UsageError(`${flag} requires a value`);
    seen.add(flag);
    opts[valueFlags[flag]] = value;
    if (flag === "--format") opts.formatSet = true;
  }
  if (!["json", "md"].includes(opts.format)) throw new UsageError("--format must be json or md");
  if (!["week", "month"].includes(opts.bucket)) throw new UsageError("--bucket must be week or month");
  if (opts.handoff && opts.formatSet && opts.format !== "json") throw new UsageError("--json/--handoff-json cannot be combined with --format md");
  if (opts.action === "fetch" && !opts.out) throw new UsageError("fetch needs --out FILE");
  if (opts.action === "fetch" && opts.handoff) throw new UsageError("fetch cannot be combined with --json/--handoff-json");
  if (!existsSync(opts.dir) || !statSync(opts.dir).isDirectory()) throw new UsageError(`--repo is not a directory: ${opts.dir}`);
  const epoch = (d, flag) => {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(d)) throw new UsageError(`${flag} must be a YYYY-MM-DD date`);
    const ms = Date.parse(`${d}T00:00:00Z`);
    if (!Number.isFinite(ms)) throw new UsageError(`${flag} is not a valid date`);
    return ms / 1000;
  };
  opts.sinceSet = seen.has("--since");
  opts.untilSet = seen.has("--until");
  opts.until = opts.until ? epoch(opts.until, "--until") + 86400 : Math.floor(now / 1000);
  opts.since = opts.since ? epoch(opts.since, "--since") : Math.floor((opts.until - 84 * 86400) / 86400) * 86400;
  if (!(opts.since < opts.until)) throw new UsageError("--since must come before --until");
  return opts;
}

export function main(argv, { now = Date.now(), ghRunner = runGh, budget = CALL_BUDGET, stdout = process.stdout, stderr = process.stderr } = {}) {
  const startMs = Date.now();
  let opts;
  try {
    opts = parseArgs(argv, now);
  } catch (error) {
    stderr.write(`pr-cycle-time: ${error.message}\n`);
    return 2;
  }
  if (opts.help) {
    stdout.write(usage());
    return 0;
  }

  const failOpen = opts.handoff || opts.unattended;
  const fallbackRepo = repoIdentity(opts.dir);

  try {
    let snapshot;
    if (opts.snapshot) {
      snapshot = JSON.parse(readFileSync(opts.snapshot, "utf8"));
      const since = opts.sinceSet ? opts.since : (snapshot.since ?? opts.since);
      const until = opts.untilSet ? opts.until : (snapshot.until ?? opts.until);
      snapshot = { ...snapshot, since, until };
    } else {
      const repoInfo = JSON.parse(ghRunner(["repo", "view", "--json", "nameWithOwner"], { cwd: opts.dir, maxBuffer: 1 << 20, tag: "pr-cycle-time" }));
      const repoName = repoInfo?.nameWithOwner;
      if (!repoName) throw new Error("gh repo view returned no nameWithOwner");
      snapshot = fetchSnapshot({
        repo: repoName,
        since: opts.since,
        until: opts.until,
        budget,
        ghRunner,
        cwd: opts.dir,
        unattended: failOpen,
      });
      stderr.write(`pr-cycle-time: ${snapshot.calls} gh calls\n`);
    }

    if (opts.action === "fetch") {
      writeFileSync(opts.out, JSON.stringify(snapshot, null, 2));
      return 0;
    }

    const result = {
      repo: snapshot.repo ?? fallbackRepo,
      ...compute({
        since: snapshot.since,
        until: snapshot.until,
        bucket: opts.bucket,
        prs: snapshot.prs ?? [],
        truncated: snapshot.truncated ?? [],
        gaps: snapshot.gaps ?? [],
      }),
    };

    if (opts.handoff) {
      const hasOnlyFatalGap = result.totals.merged_prs === 0 && result.gaps.some((g) => g.code === "rate-limited" || g.code === "forge-unavailable" || g.code === "call-budget-exhausted");
      const envelope = buildHandoffEnvelope({
        result,
        repo: result.repo,
        elapsedMs: Date.now() - startMs,
        statusOverride: hasOnlyFatalGap ? "gap" : null,
      });
      stdout.write(`${JSON.stringify(envelope, null, 2)}\n`);
      return 0;
    }

    stdout.write(opts.format === "md" ? renderMarkdown(result) : `${JSON.stringify(result, null, 2)}\n`);
    return 0;
  } catch (error) {
    const isRateLimit = error instanceof RateLimited;
    const isBudget = error instanceof BudgetExhausted;
    if (failOpen && opts.action !== "fetch") {
      const code = isRateLimit ? "rate-limited" : isBudget ? "call-budget-exhausted" : "forge-unavailable";
      const surface = isRateLimit || isBudget ? "github api" : "github cli";
      const gap = { code, surface, detail: error.message };
      if (opts.handoff) {
        const envelope = buildHandoffEnvelope({
          result: { gaps: [gap], truncated: [], trend: [], totals: { merged_prs: 0 } },
          repo: fallbackRepo,
          elapsedMs: Date.now() - startMs,
          statusOverride: "gap",
        });
        stdout.write(`${JSON.stringify(envelope, null, 2)}\n`);
      } else if (opts.format === "md") {
        stdout.write(`Window ${day(opts.since)} to ${day(opts.until - 1)} (${opts.bucket}).\nPARTIAL (${code}): ${error.message}\n`);
      } else {
        stdout.write(
          `${JSON.stringify(
            {
              repo: fallbackRepo,
              since: day(opts.since),
              until: day(opts.until - 1),
              bucket: opts.bucket,
              truncated: [],
              gaps: [gap],
              totals: null,
              trend: [],
            },
            null,
            2,
          )}\n`,
        );
      }
      return 0;
    }
    stderr.write(`pr-cycle-time: ${isRateLimit ? "rate limited, stopped: " : ""}${error.message}\n`);
    return isRateLimit ? 3 : 1;
  }
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  process.exitCode = main(process.argv.slice(2));
}
