// test-scope: .github/capabilities/pr-checks/check-ordered-skips.ts
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import process from "node:process";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import {
  evaluateOrderedSkips,
  isEventSanctionedSkip,
  scopeRowForLane,
} from "./check-ordered-skips.ts";

const SCRIPT_PATH = fileURLToPath(new URL("./check-ordered-skips.ts", import.meta.url));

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

test("isEventSanctionedSkip allows only mark-lanes on merge_group", () => {
  assert.equal(isEventSanctionedSkip("mark-lanes", "merge_group"), true);
  assert.equal(isEventSanctionedSkip("mark-lanes", "pull_request"), false);
  assert.equal(isEventSanctionedSkip("mark-lanes", "workflow_dispatch"), false);
  assert.equal(isEventSanctionedSkip("mark-lanes", "schedule"), false);
  assert.equal(isEventSanctionedSkip("mark-lanes", ""), false);
  assert.equal(isEventSanctionedSkip("lint-repo", "merge_group"), false);
  assert.equal(isEventSanctionedSkip("check-plugins", "merge_group"), false);
  assert.equal(isEventSanctionedSkip("verify-test-scope", "merge_group"), false);
});

test("evaluateOrderedSkips maps mark-lanes skipped to success strictly on merge_group", () => {
  const payload = JSON.stringify({
    "mark-lanes": { result: "skipped", outputs: {} },
    "select-tests": {
      result: "success",
      outputs: { run_selection: "false" },
    },
    "lint-repo": { result: "skipped", outputs: {} },
    "verify-test-scope": { result: "skipped", outputs: {} },
  });

  const mgOut = evaluateOrderedSkips(payload, { eventName: "merge_group" });
  assert.equal(mgOut.results, "success success skipped success");
  assert.deepEqual(mgOut.lines, [
    "mark-lanes: skipped",
    "select-tests: success",
    "lint-repo: skipped",
    "verify-test-scope: skipped",
  ]);

  const prOut = evaluateOrderedSkips(payload, { eventName: "pull_request" });
  assert.equal(prOut.results, "skipped success skipped success");

  const defaultOut = evaluateOrderedSkips(payload);
  assert.equal(defaultOut.results, "skipped success skipped success");
});

test("evaluateOrderedSkips preserves mark-lanes failure and cancelled on merge_group", () => {
  for (const status of ["failure", "cancelled"] as const) {
    const payload = JSON.stringify({
      "mark-lanes": { result: status, outputs: {} },
      "select-tests": { result: "success", outputs: {} },
    });
    const out = evaluateOrderedSkips(payload, { eventName: "merge_group" });
    assert.equal(out.results, `${status} success`);
  }
});

test("evaluateOrderedSkips maps mark-lanes skip on merge_group even if select-tests failed while keeping select-scoped skips", () => {
  const payload = JSON.stringify({
    "mark-lanes": { result: "skipped", outputs: {} },
    "select-tests": { result: "failure", outputs: { run_bash: "false" } },
    "test-bash": { result: "skipped", outputs: {} },
  });
  const out = evaluateOrderedSkips(payload, { eventName: "merge_group" });
  assert.equal(out.results, "success failure skipped");
});

test("CLI reads GITHUB_EVENT_NAME to sanction mark-lanes skip only on merge_group", (t) => {
  const dir = mkdtempSync(join(tmpdir(), "check-ordered-skips-"));
  t.after(() => {
    rmSync(dir, { recursive: true, force: true });
  });

  const payload = JSON.stringify({
    "mark-lanes": { result: "skipped", outputs: {} },
    "select-tests": { result: "success", outputs: {} },
  });

  const runCli = (eventName: string, name: string) => {
    const outPath = join(dir, `${name}.out`);
    const res = spawnSync(process.execPath, [SCRIPT_PATH], {
      encoding: "utf8",
      env: {
        ...process.env,
        LANES: payload,
        GITHUB_EVENT_NAME: eventName,
        GITHUB_OUTPUT: outPath,
      },
    });
    assert.equal(res.status, 0, res.stderr || res.stdout);
    return readFileSync(outPath, "utf8").trim();
  };

  assert.equal(runCli("merge_group", "mg"), "results=success success");
  assert.equal(runCli("pull_request", "pr"), "results=skipped success");
});
