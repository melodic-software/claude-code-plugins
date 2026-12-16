import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { fetchAtPin } from "../lib/ci-workflows-at-pin.mjs";
import { workflowText } from "../lib/workflow-text.mjs";

const text = readFileSync(new URL("../../workflows/maintenance-delete-stale-branches.yml", import.meta.url), "utf8");

test("maintenance-delete-stale-branches delegates to ci-workflows reusable with least-privilege permissions", () => {
  assert.match(text, /\npermissions: \{\}\n/);
  assert.match(text, /uses: melodic-software\/ci-workflows\/\.github\/workflows\/maintenance-delete-stale-branches\.yml@main/);
  assert.match(text, /github\.ref == 'refs\/heads\/main'/);
  assert.match(text, /vars\.AUTOMATION_LANES_ENABLED == 'true'/);
  assert.match(text, /vars\.AUTOMATION_LANES_REPO_ENABLED == 'true'/);
  assert.match(text, /runner: ubuntu-24\.04/);
  assert.match(text, /dry-run:\n {8}description: .+\n {8}type: boolean\n {8}default: true\n/);
  assert.match(text, /dry-run: \$\{\{ github\.event_name == 'workflow_dispatch' && inputs\.dry-run \|\| false \}\}/);
});

test("upstream ci-workflows reusable splits read-only plan from contents:write delete and preserves safety rules", async () => {
  const [reusableText, rulesText, cleanupText] = await Promise.all([
    fetchAtPin("main", ".github/workflows/maintenance-delete-stale-branches.yml"),
    fetchAtPin("main", ".github/actions/delete-stale-branches/rules.mjs"),
    fetchAtPin("main", ".github/actions/delete-stale-branches/cleanup.mjs"),
  ]);
  const reusable = workflowText(reusableText);
  const planJob = reusable.job("select-stale-branches");
  const deleteJob = reusable.job("delete-stale-branches");

  assert.match(planJob, /contents: read/);
  assert.doesNotMatch(planJob, /contents: write/);
  assert.match(deleteJob, /needs: \[select-stale-branches\]/);
  assert.match(deleteJob, /contents: write/);
  assert.match(rulesText, /"release\/"/);
  assert.match(rulesText, /"dependabot\/"/);
  assert.match(rulesText, /"gh-readonly-queue\/"/);
  assert.match(cleanupText, /function readList\b/);
  assert.match(cleanupText, /beforeOid/);
});
