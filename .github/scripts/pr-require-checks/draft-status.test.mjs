// test-scope: .github/workflows/pr-require-checks.yml scripts/ci-deps/package.json
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { test } from "node:test";

import { ciDepsRequire, repoUrl, tempDir } from "../lib/github-test-helpers.mjs";

const { parse } = ciDepsRequire()("yaml");
const workflow = parse(readFileSync(repoUrl(".github/workflows/pr-require-checks.yml"), "utf8"));
const steps = workflow.jobs["ci-status"].steps;
const stepNamed = (name) => steps.find((step) => step.name === name);

test("CI Status refuses a draft pull request", () => {
  const inputs = stepNamed("Aggregate lane results").with;
  assert.equal(inputs.draft, "refuse");
  assert.equal(inputs["fail-on-draft"], undefined);
  assert.doesNotMatch(inputs["options-json"], /"(?:fail-on-)?draft"/u);
});

test("marking a draft ready starts a new run", () => {
  assert.ok(workflow.on.pull_request.types.includes("ready_for_review"));
});

test("the draft failure names the fix and what is not a fix", () => {
  const summary = path.join(tempDir("draft-status-"), "summary.md");
  const note = stepNamed("Note a draft");
  assert.equal(note.if, "github.event.pull_request.draft == true");
  const output = execFileSync("bash", ["-euo", "pipefail", "-c", note.run], {
    encoding: "utf8",
    env: { ...process.env, ...note.env, GITHUB_STEP_SUMMARY: summary },
  });
  assert.match(output, /^::error::CI Status: .*draft/u);
  assert.match(output, /Fix: .*mark the pull request ready for review/u);
  assert.match(output, /Not a fix: rerunning this check/u);
  assert.equal(`::error::${readFileSync(summary, "utf8")}`, output);
});
