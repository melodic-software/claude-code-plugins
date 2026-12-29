// test-scope: .github/actions/report-refused-trigger/action.yml .github/workflows/file-demotion-issues.yml .github/workflows/upstream-apply-changelog.yml .github/workflows/on-claude-code-release.yml .github/scripts/lib/github-test-helpers.mjs scripts/ci-deps/package.json scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { chmodSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import process from "node:process";
import { test } from "node:test";

import { ciDepsRequire } from "../lib/github-test-helpers.mjs";

const { parse } = ciDepsRequire()("yaml");
const load = (file) => parse(readFileSync(new URL(`../../${file}`, import.meta.url), "utf8"));
const jobsOf = (file) => load(`workflows/${file}`).jobs;
const reporter = load("actions/report-refused-trigger/action.yml").runs;
const callers = {
  "on-claude-code-release": jobsOf("on-claude-code-release.yml"),
  "file-demotion-issues": jobsOf("file-demotion-issues.yml"),
  "upstream-apply-changelog": jobsOf("upstream-apply-changelog.yml"),
};
const ACTION = "melodic-software/ci-workflows/.github/actions/report-failure-issue@main";
const byAction = ({ steps }) => steps.find((step) => step.uses === ACTION);
const reportStep = (jobs) =>
  jobs["report-refused-trigger"].steps.find(
    (step) => step.uses === "$/.github/actions/report-refused-trigger",
  );
const lookupStep = reporter.steps.find((step) => step.id === "open");

const evaluate = (
  expr,
  { verify = {}, attempt = "1", run = {}, inputs = {}, number = "", vars = {}, event = "" },
) =>
  new Function(
    "verify",
    "attempt",
    "run",
    "inputs",
    "number",
    "vars",
    "event",
    `return (${String(expr)
      .replace(/^\$\{\{\s*|\s*\}\}$/g, "")
      .replace(/needs\.verify-trigger\.outputs\.([a-z-]+)/g, 'verify["$1"]')
      .replace(/github\.event\.workflow_run\./g, "run.")
      .replace(/github\.event_name/g, "event")
      .replace(/github\.run_attempt/g, "attempt")
      .replace(/inputs\.([a-z-]+)/g, 'inputs["$1"]')
      .replace(/steps\.open\.outputs\.number/g, "number")
      .replace(/([!=])=/g, "$1==")});`,
  )(verify, attempt, run, inputs, number, vars, event);

const REFUSED = { reason: "untrusted-rerunner", "trigger-trusted": "false" };
const TRUSTED = { reason: "ok", "trigger-trusted": "true" };
const LANES_OFF = { reason: "automation-lanes-disabled", "trigger-trusted": "true" };
const SKIPPED = { reason: "", "trigger-trusted": "" };

for (const [name, jobs] of Object.entries(callers)) {
  test(`${name} reports a refused first attempt, and no re-run, disabled lane or accepted run`, () => {
    const caller = jobs["report-refused-trigger"];
    const { refused, workflow } = reportStep(jobs).with;
    const reports = (verify, attempt) =>
      evaluate(caller.if, { verify, attempt }) && evaluate(refused, { verify });
    assert.equal(workflow, name);
    assert.deepEqual([caller.needs].flat(), ["verify-trigger"]);
    assert.deepEqual(caller.permissions, { issues: "write" });
    assert.equal(reports(REFUSED), true);
    assert.equal(reports(REFUSED, "2"), false);
    assert.equal(reports(LANES_OFF), false);
    assert.equal(reports(TRUSTED), false);
    assert.equal(reports(SKIPPED), false);
  });
}

test("WORKFLOWS_DISABLED stops the report of a scheduled release check, not of a manual one", () => {
  const { if: condition } = callers["on-claude-code-release"]["report-refused-trigger"];
  const reports = (event) =>
    evaluate(condition, { verify: REFUSED, event, vars: { WORKFLOWS_DISABLED: "true" } });
  assert.equal(reports("schedule"), false);
  assert.equal(reports("workflow_dispatch"), true);
});

test("an accepted run closes its own account's issue and turns no run red", () => {
  const key = "refused-trigger:${{ inputs.workflow }}:${{ github.triggering_actor }}";
  assert.equal(lookupStep.env.ISSUE_KEY, key);
  assert.equal(byAction(reporter).with.key, key);
  const alarm = byAction(callers["file-demotion-issues"]["file-demotion-issue"]);
  assert.deepEqual(alarm.with, {
    key: key.replace("${{ inputs.workflow }}", "file-demotion-issues"),
    failed: "false",
    labels: byAction(reporter).with.labels,
  });
  assert.equal(alarm["continue-on-error"], true);
  const changelog = callers["upstream-apply-changelog"]["report-refused-trigger"];
  assert.equal(evaluate(changelog.if, { verify: TRUSTED }), true);
  const refused = String(
    evaluate(reportStep(callers["upstream-apply-changelog"]).with.refused, { verify: TRUSTED }),
  );
  const inputs = { refused, "missed-run": "" };
  assert.equal(evaluate(lookupStep.if, { inputs }), false);
  assert.equal(evaluate(byAction(reporter).with.failed, { inputs }), "false");
  assert.equal(evaluate(byAction(reporter)["continue-on-error"], { inputs }), true);
});

test("an open issue gets a comment only for a run on main that did not pass", () => {
  const missedRun = reportStep(callers["file-demotion-issues"]).with["missed-run"];
  const run = (conclusion) => ({ conclusion, html_url: "https://github.com/o/r/actions/runs/7" });
  assert.equal(
    evaluate(missedRun, { run: run("failure") }),
    "https://github.com/o/r/actions/runs/7",
  );
  assert.equal(evaluate(missedRun, { run: run("success") }), "");
  assert.equal(evaluate(missedRun, { run: {} }), "");
  assert.equal(evaluate(lookupStep.if, { inputs: { refused: "true", "missed-run": "" } }), true);
  assert.equal(
    evaluate(lookupStep.if, { inputs: { refused: "true", "missed-run": run("failure").html_url } }),
    false,
  );
  assert.equal(evaluate(byAction(reporter).if, { number: "" }), true);
  assert.equal(evaluate(byAction(reporter).if, { number: "7" }), false);
  assert.equal(
    evaluate(byAction(reporter)["continue-on-error"], { inputs: { refused: "true" } }),
    false,
  );
});

test("the lookup matches this account's marker, and a failed read reports", (t) => {
  const dir = mkdtempSync(path.join(tmpdir(), "refused-trigger-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  writeFileSync(
    path.join(dir, "gh"),
    '#!/usr/bin/env bash\n[[ -n "$OPEN" ]] || exit 1\njq -r "${@: -1}" <<<"$OPEN"\n',
  );
  chmodSync(path.join(dir, "gh"), 0o755);
  writeFileSync(path.join(dir, "api-budget.bash"), "api_budget_wrap_gh() { :; }\n");
  const key = (account) => `refused-trigger:file-demotion-issues:${account}`;
  const lookup = (issues) => {
    const output = path.join(dir, "output");
    writeFileSync(output, "");
    const result = spawnSync("bash", ["-e", "-c", lookupStep.run], {
      encoding: "utf8",
      env: {
        PATH: `${dir}${path.delimiter}${process.env.PATH}`,
        GITHUB_OUTPUT: output,
        MARKED: lookupStep.env.MARKED,
        API_BUDGET_SCRIPT: path.join(dir, "api-budget.bash"),
        ISSUE_KEY: key("github-merge-queue[bot]"),
        OPEN: issues ? JSON.stringify(issues) : "",
      },
    });
    assert.equal(result.status, 0, result.stderr);
    return readFileSync(output, "utf8");
  };
  const issue = (number, account) => ({
    number,
    body: `text\n\n<!-- report-failure-issue: ${key(account)} -->`,
  });
  assert.equal(lookup([{ number: 3, body: null }, issue(4, "octocat")]), "number=\n");
  assert.equal(
    lookup([
      issue(4, "octocat"),
      issue(5, "github-merge-queue[bot]"),
      issue(6, "github-merge-queue[bot]"),
    ]),
    "number=5\n",
  );
  assert.equal(lookup(null), "number=\n");
});
