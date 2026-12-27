import { spawnSync } from "node:child_process";
import process from "node:process";

import {
  buildFallbackFieldValuesPayload,
  buildIssueFieldValuesPayload,
  ISSUE_FIELDS_API_VERSION,
  type OrgIssueFieldValues,
} from "../../scripts/lib/org-issue-fields.ts";
import { isMainModule } from "../../scripts/lib/step-runtime.mjs";
import { POSITIVE_INT_PATTERN } from "./run-gate.ts";

const GH_MAX_BUFFER = 32 * 1024 * 1024;

export interface GhRunOptions {
  readonly env?: NodeJS.ProcessEnv | undefined;
  readonly input?: string | undefined;
}

export interface GhRunResult {
  readonly status: number;
  readonly stdout: string;
  readonly stderr: string;
}

export type GhRunner = (args: readonly string[], options?: GhRunOptions) => GhRunResult;

export interface CreateIssueOptions {
  readonly repo: string;
  readonly type: string;
  readonly title: string;
  readonly body: string;
  readonly labels?: readonly string[] | undefined;
  readonly env?: NodeJS.ProcessEnv | undefined;
  readonly runGh?: GhRunner | undefined;
}

export interface CreateIssueResult {
  readonly ok: boolean;
  readonly number: string;
  readonly returnedType: string;
}

export interface SetIssueFieldsOptions {
  readonly repo: string;
  readonly issueNumber: string;
  readonly fields: OrgIssueFieldValues;
  readonly env?: NodeJS.ProcessEnv | undefined;
  readonly runGh?: GhRunner | undefined;
}

export function runWrappedBash(
  script: string,
  args: readonly string[],
  options: GhRunOptions = {},
): GhRunResult {
  const env = options.env ?? process.env;
  const budgetScript = env.API_BUDGET_SCRIPT ?? "";
  const budgetToken = env.API_BUDGET_TOKEN ?? "";
  const runnerTemp = env.RUNNER_TEMP ?? "";

  const res =
    runnerTemp && budgetScript && budgetToken
      ? spawnSync(
          "bash",
          [
            "-c",
            `. "$1" 2>/dev/null && api_budget_wrap_gh "$2"; shift 2; ${script}`,
            "gh",
            budgetScript,
            budgetToken,
            ...args,
          ],
          { encoding: "utf8", env, input: options.input, maxBuffer: GH_MAX_BUFFER },
        )
      : spawnSync("bash", ["-c", script, "gh", ...args], {
          encoding: "utf8",
          env,
          input: options.input,
          maxBuffer: GH_MAX_BUFFER,
        });

  const stderr = res.stderr ?? "";
  if (stderr) {
    process.stderr.write(stderr);
  }
  if (res.error) {
    process.stderr.write(`::error::bash subprocess error: ${res.error.message}\n`);
  }
  return {
    status: res.error ? 1 : (res.status ?? 1),
    stdout: res.stdout ?? "",
    stderr,
  };
}

export function runGhCommand(args: readonly string[], options: GhRunOptions = {}): GhRunResult {
  const env = options.env ?? process.env;
  const budgetScript = env.API_BUDGET_SCRIPT ?? "";
  const budgetToken = env.API_BUDGET_TOKEN ?? "";
  const runnerTemp = env.RUNNER_TEMP ?? "";

  if (runnerTemp && budgetScript && budgetToken) {
    return runWrappedBash('gh "$@"', args, options);
  }

  const res = spawnSync("gh", [...args], {
    encoding: "utf8",
    env,
    input: options.input,
    maxBuffer: GH_MAX_BUFFER,
  });

  const stderr = res.stderr ?? "";
  if (stderr) {
    process.stderr.write(stderr);
  }
  if (res.error) {
    process.stderr.write(`::error::gh subprocess error: ${res.error.message}\n`);
  }
  return {
    status: res.error ? 1 : (res.status ?? 1),
    stdout: res.stdout ?? "",
    stderr,
  };
}

export function createIssue(options: CreateIssueOptions): CreateIssueResult {
  const runner = options.runGh ?? runGhCommand;
  const args: string[] = [
    "api",
    "-X",
    "POST",
    `repos/${options.repo}/issues`,
    "-f",
    `type=${options.type}`,
  ];
  for (const label of options.labels ?? []) {
    args.push("-f", `labels[]=${label}`);
  }
  args.push(
    "-f",
    `title=${options.title}`,
    "-f",
    `body=${options.body}`,
    "--jq",
    '"\\(.number) \\(.type.name // "")"',
  );

  const res = runner(args, { env: options.env });
  if (res.status !== 0) {
    return { ok: false, number: "", returnedType: "" };
  }
  const trimmed = res.stdout.trim();
  const spaceIdx = trimmed.indexOf(" ");
  const number = spaceIdx === -1 ? trimmed : trimmed.slice(0, spaceIdx);
  const returnedType = spaceIdx === -1 ? "" : trimmed.slice(spaceIdx + 1).trim();
  return {
    ok: POSITIVE_INT_PATTERN.test(number),
    number,
    returnedType,
  };
}

function postFieldPayload(
  repo: string,
  issueNumber: string,
  payload: string,
  env: NodeJS.ProcessEnv | undefined,
  runner: GhRunner,
): boolean {
  const res = runner(
    [
      "api",
      "-X",
      "POST",
      `repos/${repo}/issues/${issueNumber}/issue-field-values`,
      "-H",
      `X-GitHub-Api-Version: ${ISSUE_FIELDS_API_VERSION}`,
      "--input",
      "-",
    ],
    { env, input: payload },
  );
  return res.status === 0;
}

export function setIssueFields(options: SetIssueFieldsOptions): boolean {
  const runner = options.runGh ?? runGhCommand;
  const primary = JSON.stringify(buildIssueFieldValuesPayload(options.fields));
  if (postFieldPayload(options.repo, options.issueNumber, primary, options.env, runner)) {
    return true;
  }
  const fallbackObj = buildFallbackFieldValuesPayload(options.fields);
  if (fallbackObj === null) {
    return false;
  }
  return postFieldPayload(
    options.repo,
    options.issueNumber,
    JSON.stringify(fallbackObj),
    options.env,
    runner,
  );
}

function parseIssueFlagArgs(args: readonly string[]): {
  readonly title: string;
  readonly body: string;
  readonly labels: readonly string[];
} {
  let title = "";
  let body = "";
  const labels: string[] = [];
  for (let i = 1; i < args.length; i += 1) {
    if (args[i] !== "-f" || i + 1 >= args.length) continue;
    const kv = args[i + 1] ?? "";
    i += 1;
    if (kv.startsWith("title=")) title = kv.slice("title=".length);
    else if (kv.startsWith("body=")) body = kv.slice("body=".length);
    else if (kv.startsWith("labels[]=")) labels.push(kv.slice("labels[]=".length));
  }
  return { title, body, labels };
}

function runFileIssueCli(args: readonly string[], env: NodeJS.ProcessEnv): number {
  const repo = env.GITHUB_REPOSITORY ?? "";
  const type = args[0] ?? "";
  const { title, body, labels } = parseIssueFlagArgs(args);

  const created = createIssue({ repo, type, title, body, labels, env });
  if (!created.ok) {
    return 1;
  }
  if (created.returnedType !== type) {
    process.stderr.write(`::warning::#${created.number} came back without Issue Type ${type}\n`);
  }
  process.stdout.write(`${created.number}\n`);
  return 0;
}

function runSetFieldsCli(args: readonly string[], env: NodeJS.ProcessEnv): number {
  const repo = env.GITHUB_REPOSITORY ?? "";
  const [issueNumber = "", workStatus, priority, size, risk, uncertainty] = args;
  const ok = setIssueFields({
    repo,
    issueNumber,
    fields: { workStatus, priority, size, risk, uncertainty },
    env,
  });
  return ok ? 0 : 1;
}

if (isMainModule(import.meta.url)) {
  const [cmd = "", ...rest] = process.argv.slice(2);
  if (cmd === "file-issue") {
    process.exitCode = runFileIssueCli(rest, process.env);
  } else if (cmd === "set-fields") {
    process.exitCode = runSetFieldsCli(rest, process.env);
  } else {
    throw new Error(`Unknown issue-publisher subcommand '${cmd}'`);
  }
}
