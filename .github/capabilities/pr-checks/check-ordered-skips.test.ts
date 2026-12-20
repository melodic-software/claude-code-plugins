// test-scope: .github/capabilities/pr-checks/check-ordered-skips.ts
import assert from "node:assert/strict";
import { test } from "node:test";

import { evaluateOrderedSkips, scopeRowForLane } from "./check-ordered-skips.ts";

test("scopeRowForLane maps only sanctioned skippable lanes", () => {
  assert.equal(scopeRowForLane("pr-audit-workflows"), "workflows");
  assert.equal(scopeRowForLane("verify-test-scope"), "selection");
  assert.equal(scopeRowForLane("check-hook-budget-windows"), "hook_budget_windows");
  assert.equal(scopeRowForLane("test-bash"), "bash");
  assert.equal(scopeRowForLane("test-python"), "python");
  assert.equal(scopeRowForLane("test-node"), "node");
  assert.equal(scopeRowForLane("lint-shell"), "shell");
  assert.equal(scopeRowForLane("check-tests"), "check_tests");
  assert.equal(scopeRowForLane("lint-repo"), null);
  assert.equal(scopeRowForLane("check-plugins"), null);
});

test("evaluateOrderedSkips converts sanctioned false-row skips to success and keeps others", () => {
  const payload = JSON.stringify({
    "select-tests": {
      result: "success",
      outputs: {
        run_bash: "false",
        run_python: "true",
        run_workflows: "false",
        run_selection: "false",
        run_shell: "false",
        run_check_tests: "false",
      },
    },
    "lint-repo": { result: "skipped", outputs: {} },
    "pr-audit-workflows": { result: "skipped", outputs: {} },
    "lint-shell": { result: "skipped", outputs: {} },
    "test-bash": { result: "skipped", outputs: {} },
    "test-python": { result: "skipped", outputs: {} },
    "verify-test-scope": { result: "skipped", outputs: {} },
    "check-tests": { result: "skipped", outputs: {} },
  });

  const out = evaluateOrderedSkips(payload);
  assert.equal(out.results, "success skipped success success success skipped success success");
});

test("evaluateOrderedSkips keeps skips when select-tests failed and throws on unreadable JSON", () => {
  const failedSelect = JSON.stringify({
    "select-tests": { result: "failure", outputs: { run_bash: "false" } },
    "test-bash": { result: "skipped", outputs: {} },
  });
  assert.equal(evaluateOrderedSkips(failedSelect).results, "failure skipped");
  assert.throws(() => evaluateOrderedSkips("not json"), /no lane results could be read/);
  assert.throws(() => evaluateOrderedSkips("{}"), /no lane results could be read/);
});
