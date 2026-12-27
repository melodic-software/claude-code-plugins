// test-scope: .github/capabilities/plugin-eval/new-model-issues.ts .github/scripts/plugin-eval/new-model-cases.txt .github/scripts/plugin-eval/deterministic-suite.mjs .github/capabilities/merge-queue/blocker-issue-publisher.ts .github/workflows/on-claude-code-release.yml .github/workflows/_upstream-apply-changelog-native.yml .github/scripts/lib/workflow-text.mjs .github/scripts/lib/github-client.mjs .github/scripts/lib/org-issue-fields.ts .github/scripts/lib/package.json .github/scripts/lib/github-repo-root.mjs .github/scripts/lib/github-request-core.mjs .github/scripts/lib/retry-core.mjs .github/scripts/lib/step-runtime.mjs .github/scripts/lib/github-test-helpers.mjs lib/test-tmp.mjs .github/actions/log-api-budget/rate-guard.mjs plugins/evals/skills/plugin-eval/scripts/model_id.py plugins/evals/skills/validate/scripts/validate-cases.py plugins/*/evals/*/case.yaml plugins/*/evals/*/graders/*.md plugins/evals/scripts/case_covers.py plugins/evals/scripts/case_skills.py lib/yaml-subset.mjs docs/review/evals.md scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { test } from "node:test";

import { repoPath } from "../../scripts/lib/github-repo-root.mjs";
import { tempDir } from "../../scripts/lib/github-test-helpers.mjs";
import { workflowText } from "../../scripts/lib/workflow-text.mjs";
import { runValidator } from "../../scripts/plugin-eval/deterministic-suite.mjs";
import {
  CASES_FILE,
  fileNewModelIssues,
  newModelIssue,
  parseNewModelCases,
  readFamilyModels,
} from "./new-model-issues.ts";

const LIST = parseNewModelCases(readFileSync(CASES_FILE, "utf8"));
const REPO = "o/r";
const RUN_URL = "https://github.com/o/r/actions/runs/1";
const NEW = "claude-sonnet-9-1";
const BOT = "github-actions[bot]";

const FORBIDDING = `
def forbids(options):
    return (options.get("type") == "tool_used" and options.get("max") == 0) or (
        options.get("type") == "regex" and options.get("match") == "not_contains")
def read(case_dir):
    data = module.parse_yaml(module.read_text(os.path.join(case_dir, "case.yaml")))
    graders = module.collect_graders(case_dir, case_dir, data, [])
    return {"name": data.get("name"), "forbidding": [g[0] for g in graders if isinstance(g[1], dict) and forbids(g[1])]}
print(json.dumps([read(case_dir) for case_dir in json.load(sys.stdin)]))
`;

test("every listed case exists and has a deterministic check that something did not happen", () => {
  const listed = [...LIST.cases].flatMap(([plugin, names]) =>
    names.map((name) => ({ name, dir: repoPath(`plugins/${plugin}/evals/${name}`) })),
  );
  assert.ok(listed.length > 0);
  assert.equal(new Set(listed.map(({ dir }) => dir)).size, listed.length, "a case is listed twice");
  assert.deepEqual(
    listed.filter(({ dir }) => !existsSync(path.join(dir, "case.yaml"))).map(({ dir }) => dir),
    [],
    "listed, but not in the tree",
  );
  const read = runValidator(
    FORBIDDING,
    listed.map(({ dir }) => dir),
  ) as { name: string; forbidding: string[] }[];
  assert.deepEqual(
    read.map(({ name }) => name),
    listed.map(({ name }) => name),
    "the case.yaml name is what a dispatch selects",
  );
  assert.deepEqual(
    read.filter(({ forbidding }) => forbidding.length === 0).map(({ name }) => name),
    [],
  );
});

test("a line that is neither a comment nor a plugin and a case is refused", () => {
  const { measured, cases } = parseNewModelCases(
    "# note\n# measured claude-opus-9-0 2026-12-23\na one\na two\n\nb three\n",
  );
  assert.deepEqual(measured, ["claude-opus-9-0"]);
  assert.deepEqual(
    [...cases],
    [
      ["a", ["one", "two"]],
      ["b", ["three"]],
    ],
  );
  assert.throws(() => parseNewModelCases("a one two\n"), /not a "plugin case" line/);
  assert.throws(() => parseNewModelCases('a one";id\n'), /not a "plugin case" line/);
});

interface Call {
  readonly method: string;
  readonly path: string;
  readonly body: unknown;
}

async function file(models: readonly string[], issues: readonly object[] = []) {
  const calls: Call[] = [];
  const github = async (method: string, apiPath: string, body?: unknown): Promise<unknown> => {
    calls.push({ method, path: apiPath, body });
    return method === "GET" ? issues : { number: 8 };
  };
  const said = await fileNewModelIssues({
    models,
    list: LIST,
    repository: REPO,
    runUrl: RUN_URL,
    github,
  });
  return { said, calls, filed: calls.filter(({ method }) => method !== "GET") };
}

test("the models measured before this workflow watched open no issue and cost no API call", async () => {
  assert.deepEqual(LIST.measured, ["claude-sonnet-5-6", "claude-opus-5-6"]);
  assert.deepEqual((await file(LIST.measured)).calls, []);
});

test("each new model gets one issue, and the only write is that issue", async () => {
  const { filed } = await file([NEW, "claude-opus-5-6"]);
  assert.deepEqual(filed, [
    {
      method: "POST",
      path: "/repos/o/r/issues",
      body: newModelIssue(NEW, LIST.cases, REPO, RUN_URL),
    },
  ]);
  assert.equal((await file([NEW, "claude-opus-9-1"])).filed.length, 2);
});

test("a model that has an issue, open or closed, gets no second one", async () => {
  const { body } = newModelIssue(NEW, LIST.cases, REPO, RUN_URL);
  for (const state of ["open", "closed"]) {
    const { said, filed } = await file([NEW], [{ number: 7, state, body, user: { login: BOT } }]);
    assert.deepEqual([said, filed], [[`${NEW}: #7 is already filed`], []], state);
  }
  const other = newModelIssue(`${NEW}-20270101`, LIST.cases, REPO, RUN_URL).body;
  const strangers = [
    { number: 5, state: "open", body, user: { login: "someone" } },
    { number: 6, state: "open", body: other, user: { login: BOT } },
  ];
  assert.equal(
    (await file([NEW], strangers)).filed.length,
    1,
    "another account's copy and another model's issue do not count",
  );
});

test("a value that is no full sonnet or opus ID stops the run before any call", async () => {
  for (const models of [[], ["sonnet"], [NEW, "claude-haiku-9-1"], [`${NEW}\n`], [`${NEW}";id`]]) {
    await assert.rejects(
      file(models),
      /not a full sonnet or opus model ID/,
      JSON.stringify(models),
    );
  }
});

test("the issue links the rule and gives one dispatch per plugin", () => {
  const { title, body } = newModelIssue(
    NEW,
    new Map([
      ["a", ["one", "two"]],
      ["b", ["three"]],
    ]),
    REPO,
    RUN_URL,
  );
  assert.ok(title.includes(NEW));
  assert.ok(
    body.includes("https://github.com/o/r/blob/main/docs/review/evals.md#where-and-on-what"),
  );
  assert.match(
    readFileSync(repoPath("docs/review/evals.md"), "utf8"),
    /^## Where and on what$[\s\S]*^- \*\*New model:\*\* .*new-model-cases\.txt/m,
  );
  const sent = `gh workflow run pr-run-plugin-evals.yml -R o/r --ref main -f mode=suite -f runs=5 -f max-cost-usd=12 -f model=${NEW}`;
  assert.deepEqual(
    body.split("\n").filter((line) => line.startsWith("gh ")),
    [
      `${sent} -f target=plugins/a -f cases="one two"`,
      `${sent} -f target=plugins/b -f cases="three"`,
    ],
  );
});

test("the model IDs come from the CLI in the given folder, and a family it does not name fails the read", () => {
  const dir = tempDir("new-model-issues-");
  const cli = (models: Record<string, string>) =>
    writeFileSync(
      path.join(dir, "claude"),
      `#!/usr/bin/env python3
import json, sys
print(json.dumps({"type": "system", "subtype": "init", "model": ${JSON.stringify(models)}[sys.argv[-1]]}))
`,
      { mode: 0o755 },
    );
  const env = { ...process.env, CLAUDE_BIN_DIR: dir };
  cli({ sonnet: NEW, opus: "claude-opus-9-1" });
  assert.equal(readFamilyModels(env), `${NEW} claude-opus-9-1`);
  cli({ sonnet: NEW, opus: NEW });
  assert.throws(() => readFamilyModels(env), /model_id\.py/);
  assert.throws(
    () => readFamilyModels({ ...env, CLAUDE_BIN_DIR: "" }),
    /CLAUDE_BIN_DIR is required/,
  );
});

const workflow = (name: string) => readFileSync(repoPath(`.github/workflows/${name}`), "utf8");

test("the job that runs the release's CLI cannot write, and the job that writes runs none of it", () => {
  const release = workflowText(workflow("on-claude-code-release.yml"));
  const native = workflowText(workflow("_upstream-apply-changelog-native.yml"));
  assert.match(release.job("check-release-surfaces"), /^ {4}permissions: \{ contents: read \}$/m);
  const read = native.stepNamed(
    "read-release-models",
    "Read which models sonnet and opus mean",
  ).text;
  assert.match(
    read,
    /^ {8}run: node \.base\/\.github\/capabilities\/plugin-eval\/new-model-issues\.ts read$/m,
  );
  const job = release.job("file-new-model-issues");
  assert.match(job, /^ {4}permissions: \{ contents: read, issues: write \}$/m);
  assert.match(
    job,
    /^ {4}if: \$\{\{ !cancelled\(\) && needs\.check-release-surfaces\.outputs\.models != '' && github\.run_attempt == '1' \}\}$/m,
  );
  assert.doesNotMatch(
    job,
    /npm|install-release-cli|claude-cli|new-model-issues\.ts read|secrets\./,
  );
  assert.equal(
    release.stepNamed("file-new-model-issues", "Open an issue for each new model").if,
    "steps.kill.outputs.proceed == 'true'",
  );
});

test("neither workflow can dispatch an eval", () => {
  for (const name of ["on-claude-code-release.yml", "_upstream-apply-changelog-native.yml"]) {
    assert.doesNotMatch(workflow(name), /actions: write|workflow run|dispatches/, name);
  }
});
