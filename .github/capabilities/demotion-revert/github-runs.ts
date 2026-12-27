import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import process from "node:process";

import { type GhRunner, runGhCommand } from "./issue-publisher.ts";
import type {
  CompareCommit,
  GreenRunCandidate,
  MergeQueueEventNode,
  MergeQueueRateLimit,
} from "./range-attribution.ts";

const SUBPROCESS_MAX_BUFFER = 32 * 1024 * 1024;
const BASELINE_RUNS_JQ =
  "{ workflow_runs: [(.workflow_runs // [])[] | { id, run_attempt, conclusion, head_branch, head_sha, created_at }] }";
const GREEN_RUNS_JQ =
  "{ workflow_runs: [(.workflow_runs // [])[] | { event, head_branch, head_sha, created_at }] }";
const COMPARE_PAGE_JQ =
  '{ total_commits, commits: [(.commits // [])[] | { sha, parents: [(.parents // [])[0] | select(. != null) | { sha }], author: (if .author then { login: .author.login } else null end), commit: { message: ((.commit.message // "") | split("\\n")[0]) } }] }';

export interface SuiteJudgeResult {
  readonly exitCode: number;
  readonly rawOutput: string;
  readonly quarantineIssues: readonly number[];
  readonly demoting: readonly string[];
  readonly error: string;
}

export interface NewerGreenResult {
  readonly id: string;
  readonly sha: string;
}

export interface MergeQueueGraphQLResult {
  readonly rateLimit: MergeQueueRateLimit | null;
  readonly nodes: readonly (MergeQueueEventNode | null)[] | null;
}

export interface BaselineRunInfo {
  readonly id: string;
  readonly attempt: string;
  readonly conclusion: string;
}

export function readConfirmWaitMinutes(baseDir = ".base"): number | null {
  try {
    const doc = JSON.parse(
      readFileSync(path.join(baseDir, ".github/automation-lanes.json"), "utf8"),
    ) as { redMain?: { "confirm-wait-minutes"?: unknown } };
    const value = doc.redMain?.["confirm-wait-minutes"];
    if (typeof value === "number" && Number.isInteger(value) && value >= 1) {
      return value;
    }
    if (typeof value === "string" && /^[1-9][0-9]*$/u.test(value)) {
      return Number(value);
    }
  } catch {
    return null;
  }
  return null;
}

export function fetchCancelledJobCount(
  repo: string,
  runId: string,
  attempt: number,
  env: NodeJS.ProcessEnv,
  runGh: GhRunner = runGhCommand,
): number | null {
  const res = runGh(
    ["api", `repos/${repo}/actions/runs/${runId}/attempts/${attempt}/jobs?per_page=1`],
    { env },
  );
  if (res.status !== 0) return null;
  try {
    const data = JSON.parse(res.stdout) as { total_count?: unknown; jobs?: unknown[] };
    if (typeof data.total_count === "number") return data.total_count;
    if (Array.isArray(data.jobs)) return data.jobs.length;
  } catch {
    return null;
  }
  return null;
}

export interface FetchNewerGreenOptions {
  readonly repo: string;
  readonly workflowId: string;
  readonly runId: string;
  readonly runCreated: string;
  readonly runSha: string;
  readonly env: NodeJS.ProcessEnv;
}

export function fetchNewerGreen(options: FetchNewerGreenOptions): NewerGreenResult | null {
  const res = spawnSync(
    "bash",
    [
      "-c",
      '. .base/.github/scripts/post-merge-demotion-alert/newer-green.bash && newer_green_of "$1" "$2" "$3" "$4" "$5"',
      "newer-green",
      options.repo,
      options.workflowId,
      options.runId,
      options.runCreated,
      options.runSha,
    ],
    { encoding: "utf8", env: options.env, maxBuffer: SUBPROCESS_MAX_BUFFER },
  );
  if (res.stderr) process.stderr.write(res.stderr);
  if (res.status !== 0) return null;
  const line = (res.stdout ?? "").trim();
  if (!line) return null;
  const [id = "", sha = ""] = line.split("\t");
  return id && sha ? { id, sha } : null;
}

export function readFailingChecks(
  runId: string,
  attempt: string | number,
  baseline: boolean,
  env: NodeJS.ProcessEnv,
): readonly string[] {
  const args = [
    ".base/.github/scripts/post-merge-demotion-alert/failing-checks.mjs",
    runId,
    String(attempt),
  ];
  if (baseline) args.push("--baseline");
  const res = spawnSync(process.execPath, args, {
    encoding: "utf8",
    env,
    maxBuffer: SUBPROCESS_MAX_BUFFER,
  });
  if (res.stderr) process.stderr.write(res.stderr);
  if (res.status !== 0) {
    throw new Error(`failing-checks.mjs exited ${res.status}`);
  }
  return (res.stdout ?? "").split("\n").filter((line) => line.length > 0);
}

export interface FetchBaselineRunOptions {
  readonly repo: string;
  readonly workflowId: string;
  readonly runEvent: string;
  readonly runCreated: string;
  readonly runSha: string;
  readonly env: NodeJS.ProcessEnv;
  readonly runGh?: GhRunner | undefined;
}

interface RawWorkflowRun {
  readonly id?: number;
  readonly run_attempt?: number;
  readonly conclusion?: string;
  readonly head_branch?: string;
  readonly head_sha?: string;
  readonly created_at?: string;
}

function pickLatestBaselineRun(
  runs: readonly RawWorkflowRun[],
  runSha: string,
  runCreated: string,
): BaselineRunInfo | null {
  let best: { id: number; run_attempt: number; conclusion: string; created_at: string } | null =
    null;
  for (const run of runs) {
    const createdAt = run.created_at ?? "";
    if (run.head_branch !== "main" || run.head_sha === runSha) continue;
    if (!createdAt || createdAt >= runCreated) continue;
    if (best === null || createdAt > best.created_at) {
      best = {
        id: Number(run.id ?? 0),
        run_attempt: Number(run.run_attempt ?? 1),
        conclusion: String(run.conclusion ?? ""),
        created_at: createdAt,
      };
    }
  }
  return best === null
    ? null
    : { id: String(best.id), attempt: String(best.run_attempt), conclusion: best.conclusion };
}

export function fetchBaselineRun(options: FetchBaselineRunOptions): BaselineRunInfo | null {
  const runner = options.runGh ?? runGhCommand;
  const res = runner(
    [
      "api",
      `repos/${options.repo}/actions/workflows/${options.workflowId}/runs?event=${options.runEvent}&branch=main&status=completed&created=%3C${options.runCreated}&per_page=20`,
      "--jq",
      BASELINE_RUNS_JQ,
    ],
    { env: options.env },
  );
  if (res.status !== 0) {
    throw new Error(`could not read baseline runs (exit ${res.status})`);
  }
  const data = JSON.parse(res.stdout) as { workflow_runs?: RawWorkflowRun[] };
  return pickLatestBaselineRun(data.workflow_runs ?? [], options.runSha, options.runCreated);
}

export function runSuiteJudge(options: {
  readonly repo: string;
  readonly runId: string;
  readonly attempt: number;
  readonly nowChecks: readonly string[];
  readonly keptChecks: readonly string[];
  readonly env: NodeJS.ProcessEnv;
}): SuiteJudgeResult {
  const dir = mkdtempSync(path.join(tmpdir(), "demotion-judge-"));
  try {
    const nowFile = path.join(dir, "now.txt");
    const keptFile = path.join(dir, "kept.txt");
    writeFileSync(
      nowFile,
      options.nowChecks.length > 0 ? `${options.nowChecks.join("\n")}\n` : "",
      "utf8",
    );
    writeFileSync(
      keptFile,
      options.keptChecks.length > 0 ? `${options.keptChecks.join("\n")}\n` : "",
      "utf8",
    );
    const res = spawnSync(
      "python3",
      [
        ".base/plugins/source-control/skills/babysit-prs/scripts/babysit_postmerge.py",
        "--repo",
        options.repo,
        "--judge-run",
        options.runId,
        "--attempt",
        String(options.attempt),
        "--checks-file",
        nowFile,
        "--baseline-checks-file",
        keptFile,
        "--file-quarantine",
      ],
      { encoding: "utf8", env: options.env, maxBuffer: SUBPROCESS_MAX_BUFFER },
    );
    if (res.stderr) process.stderr.write(res.stderr);
    const rawOutput = (res.stdout ?? "").replace(/\n$/u, "");
    let quarantineIssues: number[] = [];
    let demoting: string[] = [];
    let error = "";
    try {
      const parsed = JSON.parse(rawOutput) as {
        quarantine?: { issues?: unknown[] };
        demoting?: unknown[];
        error?: unknown;
      };
      quarantineIssues = (parsed.quarantine?.issues ?? []).filter(
        (n): n is number => typeof n === "number",
      );
      demoting = (parsed.demoting ?? []).filter((s): s is string => typeof s === "string");
      error = typeof parsed.error === "string" ? parsed.error : "";
    } catch {
      error = "";
    }
    return {
      exitCode: res.status ?? 1,
      rawOutput,
      quarantineIssues,
      demoting,
      error,
    };
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

export function fetchGreenRuns(
  repo: string,
  workflowId: string,
  runCreated: string,
  env: NodeJS.ProcessEnv,
  runGh: GhRunner = runGhCommand,
): readonly GreenRunCandidate[] | null {
  const res = runGh(
    [
      "api",
      `repos/${repo}/actions/workflows/${workflowId}/runs?branch=main&status=success&created=%3C${runCreated}&per_page=100`,
      "--jq",
      GREEN_RUNS_JQ,
    ],
    { env },
  );
  if (res.status !== 0) return null;
  try {
    const data = JSON.parse(res.stdout) as { workflow_runs?: GreenRunCandidate[] };
    return Array.isArray(data.workflow_runs) ? data.workflow_runs : [];
  } catch {
    return null;
  }
}

export interface FetchComparePageOptions {
  readonly repo: string;
  readonly base: string;
  readonly headSha: string;
  readonly page: number;
  readonly env: NodeJS.ProcessEnv;
  readonly runGh?: GhRunner | undefined;
}

export function fetchComparePage(
  options: FetchComparePageOptions,
): { readonly totalCommits: number; readonly commits: readonly CompareCommit[] } | null {
  const runner = options.runGh ?? runGhCommand;
  const res = runner(
    [
      "api",
      `repos/${options.repo}/compare/${options.base}...${options.headSha}?per_page=100&page=${options.page}`,
      "--jq",
      COMPARE_PAGE_JQ,
    ],
    { env: options.env },
  );
  if (res.status !== 0) return null;
  try {
    const data = JSON.parse(res.stdout) as {
      total_commits?: unknown;
      commits?: {
        sha?: string;
        parents?: { sha?: string }[];
        author?: { login?: string } | null;
        commit?: { message?: string };
      }[];
    };
    if (typeof data.total_commits !== "number" || !Number.isInteger(data.total_commits)) {
      return null;
    }
    const commits: CompareCommit[] = (data.commits ?? []).map((item) => ({
      sha: item.sha ?? "",
      parentSha: item.parents?.[0]?.sha ?? "none",
      author: item.author?.login ?? "unknown",
      subject:
        (item.commit?.message ?? "").split("\n")[0]?.replaceAll("\r", "").replaceAll("\t", " ") ??
        "",
    }));
    return { totalCommits: data.total_commits, commits };
  } catch {
    return null;
  }
}

export function queryMergeQueueEnqueuers(
  repo: string,
  prNumbers: readonly number[],
  env: NodeJS.ProcessEnv,
  runGh: GhRunner = runGhCommand,
): MergeQueueGraphQLResult {
  const [owner = "", name = ""] = repo.split("/");
  const fields = prNumbers
    .map(
      (n) =>
        ` p${n}: pullRequest(number: ${n}) { timelineItems(itemTypes: [ADDED_TO_MERGE_QUEUE_EVENT], last: 1) { nodes { ... on AddedToMergeQueueEvent { actor { __typename login } enqueuer { __typename login } } } } }`,
    )
    .join("");
  const query = `query($owner: String!, $name: String!) { rateLimit { cost remaining } repository(owner: $owner, name: $name) {${fields} } }`;

  const res = runGh(
    ["api", "graphql", "-f", `query=${query}`, "-f", `owner=${owner}`, "-f", `name=${name}`],
    { env },
  );
  if (res.status !== 0) {
    return { rateLimit: null, nodes: null };
  }
  try {
    const parsed = JSON.parse(res.stdout) as {
      data?: {
        rateLimit?: MergeQueueRateLimit;
        repository?: Record<string, { timelineItems?: { nodes?: MergeQueueEventNode[] } }>;
      };
    };
    const rateLimit = parsed.data?.rateLimit ?? null;
    const repoData = parsed.data?.repository;
    if (!rateLimit || !repoData || typeof repoData !== "object") {
      return { rateLimit: null, nodes: null };
    }
    const nodes: (MergeQueueEventNode | null)[] = Object.values(repoData).map((entry) => {
      const list = entry?.timelineItems?.nodes;
      return Array.isArray(list) && list.length > 0 ? (list[list.length - 1] ?? null) : null;
    });
    return { rateLimit, nodes };
  } catch {
    return { rateLimit: null, nodes: null };
  }
}
