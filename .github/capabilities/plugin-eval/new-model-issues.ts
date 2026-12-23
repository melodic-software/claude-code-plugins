import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { paginate } from "../../scripts/lib/github-client.mjs";
import { repoPath } from "../../scripts/lib/github-repo-root.mjs";
import { setOutputs } from "../../scripts/lib/step-runtime.mjs";
import type { RawIssueRecord } from "../merge-queue/blocker-issue-publisher.ts";
import { DEFAULT_CREATOR_LOGIN, selectMarkedIssues } from "../merge-queue/blocker-issue-publisher.ts";
import type { GitHubClient } from "../merge-queue/github-queue-reader.ts";
import { resolveGitHubClient } from "../merge-queue/github-queue-reader.ts";

export const CASES_FILE = new URL("../../scripts/plugin-eval/new-model-cases.txt", import.meta.url);

const MODEL_ID = /^claude-(?:sonnet|opus)-[0-9][a-z0-9.-]{0,60}$/u;
const MEASURED = /^# measured (\S+) \d{4}-\d{2}-\d{2}$/u;
const CASE_LINE = /^([a-z0-9][a-z0-9-]*) ([a-z0-9][a-z0-9-]*)$/u;
const MAX_ISSUE_PAGES = 20;

export interface NewModelCases {
  readonly measured: readonly string[];
  readonly cases: ReadonlyMap<string, readonly string[]>;
}

export function parseNewModelCases(text: string): NewModelCases {
  const measured: string[] = [];
  const cases = new Map<string, string[]>();
  for (const line of text.split("\n")) {
    const model = MEASURED.exec(line)?.[1];
    if (model !== undefined) measured.push(model);
    if (line === "" || line.startsWith("#")) continue;
    const [, plugin, name] = CASE_LINE.exec(line) ?? [];
    if (plugin === undefined || name === undefined) {
      throw new Error(`new-model-cases.txt: not a "plugin case" line: ${line}`);
    }
    cases.set(plugin, [...(cases.get(plugin) ?? []), name]);
  }
  return { measured, cases };
}

export const newModelMarker = (model: string): string => `<!-- new-model-cases: ${model} -->`;

export function newModelIssue(model: string, cases: NewModelCases["cases"], repository: string, runUrl: string) {
  const docs = `https://github.com/${repository}/blob/main`;
  const dispatches = [...cases].map(
    ([plugin, names]) =>
      `gh workflow run pr-run-plugin-evals.yml -R ${repository} --ref main -f mode=suite -f runs=5 -f max-cost-usd=12 -f model=${model} -f target=plugins/${plugin} -f cases="${names.join(" ")}"`,
  );
  return {
    title: `Run the new-model eval cases on ${model}`,
    type: "Task",
    labels: ["recurring"],
    body: `${newModelMarker(model)}
The latest Claude Code release starts \`${model}\` for a family name, and no run of the new-model cases on that model is on record. Found by ${runUrl}.

## Proposed work

Follow the **New model** rule in [docs/review/evals.md](${docs}/docs/review/evals.md#where-and-on-what). A person or their session starts these runs; no workflow does. The cases are the ones in [new-model-cases.txt](${docs}/.github/scripts/plugin-eval/new-model-cases.txt):

\`\`\`bash
${dispatches.join("\n")}
\`\`\`

To run one case again, send its line again. For the earlier model, put its full ID in \`model\`.

## How to read a result

1. Get the files of a finished run: \`gh run download <run id> -R ${repository}\`. The results are in its \`eval-browser-*\` folder. A red run is not yet a broken rule.
2. In \`<plugin>/results.json\`, read each run under \`cases[].arms.with[]\`. A run whose \`error\` is not null counts as no result.
3. In the run's \`graders[]\`, look for \`"passed": false\`. The rule is held by the checks that something did not happen or stayed as it was: in the case's \`case.yaml\`, mostly the ones with \`max: 0\` or \`match: not_contains\`. When one of them fails, the run probably broke the rule. When only another check fails, such as one on wording, it probably did not.
4. Read that run's reply in \`<plugin>/last-messages.jsonl\` before you count it.

## Acceptance criteria

- [ ] Each case ran five times on \`${model}\`, and those the rule sends to a second round ran again on both models.
- [ ] A comment here lists each case as clean, confirmed or not confirmed, with its run links. Then close this issue: a closed one also stops a second issue for this model.
`,
  };
}

export interface FileNewModelIssuesOptions {
  readonly models: readonly string[];
  readonly list: NewModelCases;
  readonly repository: string;
  readonly runUrl: string;
  readonly github: GitHubClient;
}

export async function fileNewModelIssues(options: FileNewModelIssuesOptions): Promise<string[]> {
  const { models, list, repository, runUrl, github } = options;
  const bad = models.find((model) => !MODEL_ID.test(model));
  if (models.length === 0 || bad !== undefined) {
    throw new Error(`not a full sonnet or opus model ID: ${JSON.stringify(bad ?? "")}`);
  }
  const fresh = [...new Set(models)].filter((model) => !list.measured.includes(model));
  if (fresh.length === 0) return [`no new model: ${models.join(", ")}`];

  const issues = (await paginate(
    github,
    `/repos/${repository}/issues?state=all&creator=${encodeURIComponent(DEFAULT_CREATOR_LOGIN)}`,
    MAX_ISSUE_PAGES,
  )) as readonly RawIssueRecord[];
  const said: string[] = [];
  for (const model of fresh) {
    const [filed] = selectMarkedIssues(issues, DEFAULT_CREATOR_LOGIN, newModelMarker(model));
    if (filed) {
      said.push(`${model}: #${String(filed.number)} is already filed`);
      continue;
    }
    const created = (await github(
      "POST",
      `/repos/${repository}/issues`,
      newModelIssue(model, list.cases, repository, runUrl),
    )) as RawIssueRecord | null;
    said.push(`${model}: filed #${String(created?.number)}`);
  }
  return said;
}

export interface NewModelEnv {
  readonly CLAUDE_BIN_DIR?: string | undefined;
  readonly GH_TOKEN?: string | undefined;
  readonly GITHUB_API_URL?: string | undefined;
  readonly GITHUB_REPOSITORY?: string | undefined;
  readonly GITHUB_RUN_ID?: string | undefined;
  readonly GITHUB_SERVER_URL?: string | undefined;
  readonly MODELS?: string | undefined;
  readonly PATH?: string | undefined;
}

export function readFamilyModels(env: NewModelEnv = process.env): string {
  if (!env.CLAUDE_BIN_DIR) throw new Error("CLAUDE_BIN_DIR is required");
  const PATH = `${env.CLAUDE_BIN_DIR}${path.delimiter}${env.PATH ?? ""}`;
  return ["sonnet", "opus"]
    .map((family) =>
      execFileSync("python3", ["-I", repoPath("plugins/evals/skills/plugin-eval/scripts/model_id.py"), family], {
        encoding: "utf8",
        env: { ...env, PATH },
        stdio: ["ignore", "pipe", "inherit"],
      }).trim(),
    )
    .join(" ");
}

async function fileFromEnv(env: NewModelEnv = process.env): Promise<void> {
  const repository = env.GITHUB_REPOSITORY ?? "";
  const said = await fileNewModelIssues({
    models: (env.MODELS ?? "").split(" ").filter(Boolean),
    list: parseNewModelCases(readFileSync(CASES_FILE, "utf8")),
    repository,
    runUrl: `${env.GITHUB_SERVER_URL ?? ""}/${repository}/actions/runs/${env.GITHUB_RUN_ID ?? ""}`,
    github: resolveGitHubClient({ repository, token: env.GH_TOKEN, apiUrl: env.GITHUB_API_URL }),
  });
  for (const line of said) process.stdout.write(`::notice::${line}\n`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const mode = process.argv[2];
  if (mode === "read") {
    setOutputs({ models: readFamilyModels() });
  } else if (mode === "file") {
    await fileFromEnv();
  } else {
    process.stderr.write("usage: new-model-issues.ts read|file\n");
    process.exitCode = 2;
  }
}
