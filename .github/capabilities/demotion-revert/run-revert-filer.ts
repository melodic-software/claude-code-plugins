import { execFileSync, spawnSync } from "node:child_process";
import fs from "node:fs";
import process from "node:process";

export const BOT_LOGIN_PATTERN = /^[A-Za-z0-9]+(-[A-Za-z0-9]+)*\[bot\]$/u;
const SHA40_PATTERN = /^[0-9a-f]{40}$/u;
const WORK_STATUS_FIELD_ID = 48484079; // magic-id: allow GitHub org issue field ID for Work status
const PRIORITY_FIELD_ID = 49622037; // magic-id: allow GitHub org issue field ID for Priority

export interface RedMainReportInput {
  readonly name: string;
  readonly event: string;
  readonly conclusion: string;
  readonly branch: string;
  readonly repo: string;
  readonly repository: string;
  readonly recovered: string;
  readonly excused: string;
  readonly senderId: string;
  readonly appSenderId: string;
}

export function shouldReportRedMain(input: RedMainReportInput): boolean {
  return (
    input.name === "PR Require Checks" &&
    (input.event === "schedule" || input.event === "workflow_dispatch") &&
    input.conclusion === "failure" &&
    input.branch === "main" &&
    input.repo === input.repository &&
    input.recovered !== "true" &&
    input.excused !== "true" &&
    input.senderId !== input.appSenderId
  );
}

export function validateRevertHandoff(env: NodeJS.ProcessEnv): number {
  const runSha = env.RUN_SHA ?? "";
  const revertTitle = env.REVERT_TITLE ?? "";
  const revertBody = env.REVERT_BODY ?? "";
  const revertCommits = (env.REVERT_COMMITS ?? "")
    .trim()
    .split(/\s+/u)
    .filter(Boolean);

  if (!SHA40_PATTERN.test(runSha)) {
    process.stdout.write(
      `::error::head SHA '${runSha}' is not a full commit SHA\n`,
    );
    return 1;
  }
  for (const commit of revertCommits) {
    if (!SHA40_PATTERN.test(commit)) {
      process.stdout.write(
        `::error::revert commit '${commit}' is not a full commit SHA\n`,
      );
      return 1;
    }
  }
  const shortSha = runSha.slice(0, 12);
  const titleRe = new RegExp(
    `^Restore unattended merging after revert( of #[1-9][0-9]*(, #[1-9][0-9]*)*)? at ${shortSha}$`,
    "u",
  );
  const firstBodyLine = revertBody.split("\n")[0] ?? "";
  const expectedMarker = `<!-- babysit-merge-demotion sha=${runSha} signal=revert -->`;
  if (
    revertCommits.length === 0 ||
    !titleRe.test(revertTitle) ||
    firstBodyLine !== expectedMarker
  ) {
    process.stdout.write(
      `::error::the file-demotion-issue job handed over no well-formed revert record for ${shortSha}\n`,
    );
    return 1;
  }
  return 0;
}

function fetchListedRevertCommits(
  repo: string,
  filers: readonly string[],
  env: NodeJS.ProcessEnv,
): Set<string> {
  const listed = new Set<string>();
  const jqFilter =
    '.[] | select(.pull_request == null) | (.body // "") | sub("^\\\\s+"; "") | select(split("\\n")[0] | startswith("<!-- babysit-merge-demotion ") and contains(" signal=revert ")) | split("\\n")[] | capture("^- Revert commit: \\u0060(?<c>[0-9a-f]{40})\\u0060").c';
  for (const filer of filers) {
    const res = spawnSync(
      "gh",
      [
        "api",
        "--paginate",
        `repos/${repo}/issues?state=all&creator=${filer}&per_page=100`,
        "--jq",
        jqFilter,
      ],
      { encoding: "utf8", env },
    );
    if (res.status !== 0) {
      process.stdout.write(
        `::warning::could not read ${filer}'s records: filing without that re-check\n`,
      );
      continue;
    }
    for (const token of (res.stdout ?? "").split(/\s+/u).filter(Boolean)) {
      listed.add(token);
    }
  }
  return listed;
}

export function checkExistingRevertRecords(env: NodeJS.ProcessEnv): number {
  const runSha = env.RUN_SHA ?? "";
  const repo = env.GITHUB_REPOSITORY ?? "";
  const revertFiler = env.REVERT_FILER ?? "";
  const commits = (env.REVERT_COMMITS ?? "")
    .trim()
    .split(/\s+/u)
    .filter(Boolean);

  const filers = ["github-actions%5Bbot%5D"];
  if (BOT_LOGIN_PATTERN.test(revertFiler)) {
    filers.push(`${revertFiler.replace(/\[bot\]$/u, "")}%5Bbot%5D`);
  }

  const listed = fetchListedRevertCommits(repo, filers, env);
  const hasFresh = commits.some((c) => !listed.has(c));
  if (!hasFresh) {
    process.stdout.write(
      `every revert commit at ${runSha.slice(0, 12)} is already listed on a revert record: nothing to file\n`,
    );
    if (env.GITHUB_OUTPUT) {
      fs.appendFileSync(env.GITHUB_OUTPUT, "already-listed=true\n", "utf8");
    }
  }
  return 0;
}

export function fileRevertDemotionIssue(env: NodeJS.ProcessEnv): number {
  const runSha = env.RUN_SHA ?? "";
  const repo = env.GITHUB_REPOSITORY ?? "";
  const revertTitle = env.REVERT_TITLE ?? "";
  const revertBody = env.REVERT_BODY ?? "";

  const filedRes = spawnSync(
    "gh",
    [
      "api",
      "-X",
      "POST",
      `repos/${repo}/issues`,
      "-f",
      "type=Bug",
      "-f",
      "labels[]=recurring",
      "-f",
      `title=${revertTitle}`,
      "-f",
      `body=${revertBody}`,
      "--jq",
      '"\\(.number) \\(.type.name // "")"',
    ],
    { encoding: "utf8", env },
  );
  const filed = filedRes.status === 0 ? (filedRes.stdout ?? "").trim() : "";
  const spaceIdx = filed.indexOf(" ");
  const record = spaceIdx === -1 ? filed : filed.slice(0, spaceIdx);
  const issueType = spaceIdx === -1 ? "" : filed.slice(spaceIdx + 1).trim();

  if (!/^[1-9][0-9]*$/u.test(record)) {
    process.stdout.write("::error::the revert demotion issue was not filed\n");
    return 1;
  }
  if (issueType !== "Bug") {
    process.stdout.write(
      `::warning::revert record #${record} came back without Issue Type Bug\n`,
    );
  }

  const payload = JSON.stringify({
    issue_field_values: [
      { field_id: WORK_STATUS_FIELD_ID, value: "needs-triage" },
      { field_id: PRIORITY_FIELD_ID, value: "critical" },
    ],
  });
  try {
    execFileSync(
      "gh",
      [
        "api",
        "-X",
        "POST",
        `repos/${repo}/issues/${record}/issue-field-values`,
        "-H",
        "X-GitHub-Api-Version: 2026-03-10",
        "--input",
        "-",
      ],
      { input: payload, stdio: ["pipe", "ignore", "inherit"], env },
    );
  } catch {
    process.stdout.write(
      `::error::revert record #${record} was filed without Work status needs-triage\n`,
    );
    return 1;
  }

  process.stdout.write(
    `filed the revert demotion issue for ${runSha.slice(0, 12)}\n`,
  );
  return 0;
}

function writeRedMainReportOutput(env: NodeJS.ProcessEnv): number {
  const verdict = shouldReportRedMain({
    name: env.RUN_WORKFLOW ?? "",
    event: env.RUN_EVENT ?? "",
    conclusion: env.RUN_CONCLUSION ?? "",
    branch: env.RUN_BRANCH ?? "",
    repo: env.RUN_REPO ?? "",
    repository: env.GITHUB_REPOSITORY ?? "",
    recovered: env.RECOVERED ?? "",
    excused: env.EXCUSED ?? "",
    senderId: env.SENDER_ID ?? "",
    appSenderId: env.APP_SENDER_ID ?? "",
  });
  if (env.GITHUB_OUTPUT) {
    fs.appendFileSync(
      env.GITHUB_OUTPUT,
      `should-report-red-main=${verdict ? "true" : "false"}\n`,
      "utf8",
    );
  }
  return 0;
}

if (process.argv[1]?.endsWith("run-revert-filer.ts")) {
  const cmd = process.argv[2] ?? "";
  if (cmd === "validate") {
    process.exitCode = validateRevertHandoff(process.env);
  } else if (cmd === "check") {
    process.exitCode = checkExistingRevertRecords(process.env);
  } else if (cmd === "file") {
    process.exitCode = fileRevertDemotionIssue(process.env);
  } else if (cmd === "evaluate-report") {
    process.exitCode = writeRedMainReportOutput(process.env);
  } else {
    throw new Error(`Unknown run-revert-filer subcommand '${cmd}'`);
  }
}
