import { spawnSync } from "node:child_process";

import { type GhRunner, runGhCommand } from "./issue-publisher.ts";
import { SHA40_PATTERN } from "./run-gate.ts";

const SUBJECT_PR_STRICT = /\(#([1-9][0-9]*)\)$/u;
const PREVIOUS_PUSH_RUNS_JQ =
  "{ workflow_runs: [(.workflow_runs // [])[] | { head_branch, head_sha, created_at }] }";
const SUBPROCESS_MAX_BUFFER = 32 * 1024 * 1024;

export interface PushRangeResult {
  readonly pushed: readonly string[];
  readonly inCheckout: boolean;
  readonly wholePush: boolean;
}

export function readSubjectPr(
  sha: string,
  repo: string,
  env: NodeJS.ProcessEnv,
  runGh: GhRunner = runGhCommand,
): number | "unread" | null {
  let subject = "";
  const gitRes = spawnSync("git", ["-C", ".base", "log", "-1", "--format=%s", sha, "--"], {
    encoding: "utf8",
    env,
  });
  if (gitRes.status === 0) {
    subject = (gitRes.stdout ?? "").replace(/\r?\n$/u, "");
  } else {
    const apiRes = runGh(["api", `repos/${repo}/commits/${sha}`], { env });
    if (apiRes.status !== 0) {
      return "unread";
    }
    try {
      const data = JSON.parse(apiRes.stdout) as { commit?: { message?: string } };
      subject = (data.commit?.message ?? "").split("\n")[0] ?? "";
    } catch {
      return "unread";
    }
  }
  const match = SUBJECT_PR_STRICT.exec(subject);
  return match?.[1] ? Number(match[1]) : null;
}

export function readCommitMessage(sha: string, env: NodeJS.ProcessEnv): string {
  const res = spawnSync("git", ["-C", ".base", "log", "-1", "--format=%B", sha], {
    encoding: "utf8",
    env,
  });
  return res.status === 0 ? (res.stdout ?? "") : "";
}

function fetchPreviousPushSha(
  options: {
    readonly repo: string;
    readonly workflowId: string;
    readonly runCreated: string;
    readonly runSha: string;
    readonly env: NodeJS.ProcessEnv;
  },
  runner: GhRunner,
): string {
  const prevRes = runner(
    [
      "api",
      `repos/${options.repo}/actions/workflows/${options.workflowId}/runs?event=push&branch=main&created=%3C${options.runCreated}&per_page=20`,
      "--jq",
      PREVIOUS_PUSH_RUNS_JQ,
    ],
    { env: options.env },
  );
  if (prevRes.status !== 0) return "";
  try {
    const data = JSON.parse(prevRes.stdout) as {
      workflow_runs?: { head_branch?: string; head_sha?: string; created_at?: string }[];
    };
    let bestCreated = "";
    let bestSha = "";
    for (const run of data.workflow_runs ?? []) {
      const createdAt = run.created_at ?? "";
      if (run.head_branch !== "main" || run.head_sha === options.runSha) continue;
      if (!createdAt || createdAt >= options.runCreated) continue;
      if (!bestCreated || createdAt > bestCreated) {
        bestCreated = createdAt;
        bestSha = run.head_sha ?? "";
      }
    }
    return bestSha;
  } catch {
    return "";
  }
}

function revListFirstParent(revRange: string, maxCount: number, env: NodeJS.ProcessEnv): string[] {
  const res = spawnSync(
    "git",
    ["-C", ".base", "rev-list", "--first-parent", `--max-count=${maxCount}`, revRange],
    { encoding: "utf8", env },
  );
  return (res.stdout ?? "").split("\n").filter(Boolean);
}

export function resolvePushRange(options: {
  readonly repo: string;
  readonly workflowId: string;
  readonly runCreated: string;
  readonly runSha: string;
  readonly env: NodeJS.ProcessEnv;
  readonly write: (line: string) => void;
  readonly runGh?: GhRunner | undefined;
}): PushRangeResult {
  const runner = options.runGh ?? runGhCommand;
  const prev = fetchPreviousPushSha(options, runner);
  const hasCommit =
    spawnSync("git", ["-C", ".base", "cat-file", "-e", `${options.runSha}^{commit}`], {
      env: options.env,
    }).status === 0;

  if (!hasCommit) {
    options.write(
      `::warning::${options.runSha.slice(0, 12)} is not in the checkout: reading its own message only`,
    );
    return { pushed: [options.runSha], inCheckout: false, wholePush: false };
  }

  const prevIsAncestor =
    SHA40_PATTERN.test(prev) &&
    spawnSync("git", ["-C", ".base", "merge-base", "--is-ancestor", prev, options.runSha], {
      env: options.env,
    }).status === 0;

  let pushed: string[];
  let wholePush = false;
  if (prevIsAncestor) {
    pushed = revListFirstParent(`${prev}..${options.runSha}`, 21, options.env);
    if (pushed.length > 20) {
      options.write(
        `::warning::more than 20 commits since the previous canary push run at ${prev.slice(0, 12)}: reading the newest 20`,
      );
      pushed = pushed.slice(0, 20);
    } else if (pushed.length > 0) {
      wholePush = true;
    }
  } else {
    options.write(
      `::warning::the previous canary push run's head could not be read or is not on ${options.runSha.slice(0, 12)}'s history: reading the newest 20 commits`,
    );
    pushed = revListFirstParent(options.runSha, 20, options.env);
  }

  return pushed.length === 0
    ? { pushed: [options.runSha], inCheckout: false, wholePush: false }
    : { pushed, inCheckout: true, wholePush };
}

export function runLiftTool(
  subcommand: string,
  commits: readonly string[],
  env: NodeJS.ProcessEnv,
  removedBySink?: string | undefined,
): string {
  const tool = ".base/plugins/source-control/skills/babysit-prs/scripts/babysit_lift.py";
  const childEnv = removedBySink === undefined ? env : { ...env, REMOVED_BY_SINK: removedBySink };
  const res = spawnSync("python3", [tool, subcommand, "--repo-dir", ".base", ...commits], {
    encoding: "utf8",
    env: childEnv,
    maxBuffer: SUBPROCESS_MAX_BUFFER,
  });
  if (res.stderr) process.stderr.write(res.stderr);
  return res.status === 0 ? (res.stdout ?? "").replace(/\n$/u, "") : "";
}
