import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

export interface PostCompareRecordEnv {
  readonly VERDICT?: string | undefined;
  readonly GITHUB_RUN_ATTEMPT?: string | undefined;
  readonly GITHUB_REPOSITORY?: string | undefined;
  readonly PR?: string | undefined;
  readonly BODY?: string | undefined;
  readonly RUNNER_TEMP?: string | undefined;
  readonly BASE_DIR?: string | undefined;
}

export interface PostCommandResult {
  readonly status: number;
  readonly stdout: string;
  readonly stderr: string;
}

export interface PostCompareRecordResult {
  readonly exitCode: number;
  readonly stdout: string;
  readonly stderr: string;
}

function defaultPostComment(
  repository: string,
  pr: string,
  recordPath: string,
  baseDir: string,
): PostCommandResult {
  const apiBudgetPath = path.join(baseDir, ".github/actions/log-api-budget/api-budget.bash");
  const endpoint = `repos/${repository}/issues/${pr}/comments`;
  const proc = spawnSync(
    "bash",
    [
      "-c",
      '. "$1" && api_budget_wrap_gh github-token && gh api "$2" -F "body=@$3" --jq .html_url',
      "bash",
      apiBudgetPath,
      endpoint,
      recordPath,
    ],
    { encoding: "utf8" },
  );
  return {
    status: proc.status ?? 1,
    stdout: proc.stdout ?? "",
    stderr: proc.stderr ?? "",
  };
}

export function runPostCompareRecord(
  env: PostCompareRecordEnv = process.env,
  postComment: (
    repository: string,
    pr: string,
    recordPath: string,
    baseDir: string,
  ) => PostCommandResult = defaultPostComment,
): PostCompareRecordResult {
  const verdict = env.VERDICT ?? "";
  if (verdict !== "PASS") {
    return {
      exitCode: 1,
      stdout: `::error::compare-record requires VERDICT=PASS, got ${verdict || "empty"}\n`,
      stderr: "",
    };
  }
  if ((env.GITHUB_RUN_ATTEMPT ?? "") !== "1") {
    return {
      exitCode: 1,
      stdout:
        "::error::rerun-refused: a re-run of failed jobs re-samples an arm, so it posts no record; dispatch again\n",
      stderr: "",
    };
  }
  const runnerTemp = env.RUNNER_TEMP ?? "";
  if (!runnerTemp) {
    return {
      exitCode: 1,
      stdout: "::error::RUNNER_TEMP is required to stage the compare record body\n",
      stderr: "",
    };
  }
  const recordPath = path.join(runnerTemp, "record.md");
  fs.mkdirSync(runnerTemp, { recursive: true });
  fs.writeFileSync(recordPath, env.BODY ?? "", "utf8");
  const repository = env.GITHUB_REPOSITORY ?? "";
  const pr = env.PR ?? "";
  const baseDir = env.BASE_DIR || ".base";
  const posted = postComment(repository, pr, recordPath, baseDir);
  return {
    exitCode: posted.status,
    stdout: posted.stdout,
    stderr: posted.stderr,
  };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const result = runPostCompareRecord();
  if (result.stdout) {
    process.stdout.write(result.stdout);
  }
  if (result.stderr) {
    process.stderr.write(result.stderr);
  }
  process.exitCode = result.exitCode;
}
