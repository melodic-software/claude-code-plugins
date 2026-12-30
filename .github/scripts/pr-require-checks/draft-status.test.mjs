// test-scope: .github/workflows/pr-require-checks.yml scripts/ci-deps/package.json
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { ciDepsRequire, repoUrl } from "../lib/github-test-helpers.mjs";

const { parse } = ciDepsRequire()("yaml");
const workflow = parse(readFileSync(repoUrl(".github/workflows/pr-require-checks.yml"), "utf8"));
const jobs = Object.entries(workflow.jobs);

test("a draft starts no job", () => {
  const waitsForTests = "needs.select-tests.result == 'success'";
  const skipsDrafts = "github.event.pull_request.draft != true";
  const queueOnly = "github.event_name == 'merge_group'";
  for (const [name, { if: condition }] of jobs) {
    const terms = condition.replace(/^\$\{\{ | \}\}$/gu, "").split(" && ");
    assert.ok(
      [waitsForTests, skipsDrafts, queueOnly].some((term) => terms.includes(term)),
      `${name} would run on a draft: ${condition}`,
    );
  }
  for (const name of ["select-tests", "ci-status"]) {
    assert.ok(workflow.jobs[name].if.includes(skipsDrafts), name);
  }
});

test("CI Status fails when its run is cancelled, because GitHub takes a skipped check for a pass", () => {
  const status = workflow.jobs["ci-status"];
  const aggregate = status.steps.find(({ id }) => id === "report");
  assert.match(status.if, /^\$\{\{ always\(\) && /u);
  assert.match(aggregate.if, /^\$\{\{ always\(\) \}\}$/u);
});

test("CI Status keeps its name when it is skipped", () => {
  assert.equal(workflow.jobs["ci-status"].name, "CI Status");
});

test("marking a draft ready starts a new run", () => {
  assert.ok(workflow.on.pull_request.types.includes("ready_for_review"));
});
