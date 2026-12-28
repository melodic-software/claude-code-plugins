import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { cpSync, existsSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { readOutputs } from "../../actions/check-kill-switch/fixtures/read-outputs.mjs";
import { repoUrl, tempDir } from "./github-test-helpers.mjs";
import { budgetFile, pipelineFile } from "./pipeline-libraries.mjs";

const actionScript = fileURLToPath(budgetFile("api-budget.bash"));
const home = actionScript.slice(0, -".github/actions/setup-api-budget/api-budget.bash".length);
const guard = ".github/actions/log-api-budget/rate-guard.mjs";
const kill = ".github/actions/check-kill-switch/check-kill-switch.mjs";
const policy = ".github/scripts/pr-pipeline/dependabot-policy.mjs";

function sparseBase(prepare = "process.exitCode = 1;") {
  const workspace = tempDir("pipeline-base-");
  const base = join(workspace, ".base");
  for (const name of [
    "shared-files.json",
    ".github/scripts/lib/pipeline-libraries.mjs",
    guard,
    policy,
    kill,
    ".github/actions/check-kill-switch/budget-policy.mjs",
    ".github/actions/check-kill-switch/projection.mjs",
    ".github/actions/check-kill-switch/stop-record.mjs",
  ]) {
    cpSync(repoUrl(name), join(base, name));
  }
  writeFileSync(join(workspace, "shared-files.json"), "untrusted pin");
  writeFileSync(join(workspace, "shared-files.mjs"), 'throw Error("untrusted checkout");');
  writeFileSync(join(base, "shared-files.mjs"), `console.error("preparing base");\n${prepare}`);
  const output = join(workspace, "outputs");
  const run = (script, env = {}) =>
    spawnSync(process.execPath, [join(base, script)], {
      cwd: workspace,
      encoding: "utf8",
      env: { PATH: process.env.PATH, GITHUB_OUTPUT: output, ...env },
    });
  return { run, base, output };
}

const copyHome = `import { cpSync } from "node:fs";
import { readFileSync } from "node:fs";
const { homes } = JSON.parse(readFileSync("shared-files.json", "utf8"));
const { paths, to } = homes.find(({ to }) => to === ".shared-files/ci-workflows");
for (const path of paths) cpSync(${JSON.stringify(home)} + path, to + "/" + path);`;

test("a matching setup-api-budget checkout needs no fetch and exposes only listed files", () => {
  const { run, base } = sparseBase();
  const result = run(guard, { API_BUDGET_SCRIPT: actionScript });
  assert.equal(result.status, 0, result.stderr);
  assert.equal(result.stderr, "");
  assert.equal(existsSync(join(base, ".shared-files")), false);
  assert.throws(() => pipelineFile("../outside.mjs"), /Unpinned/);
});

test("a sparse checkout prepares once at the base pin and rejects changed bytes", () => {
  const { run, base } = sparseBase(copyHome);
  const first = run(guard);
  assert.equal(first.status, 0, first.stderr);
  assert.equal(first.stderr, "preparing base\n");
  writeFileSync(join(base, "shared-files.mjs"), 'throw Error("fetch failed");');
  const second = run(guard);
  assert.equal(second.status, 0, second.stderr);
  const script = join(
    base,
    ".shared-files/ci-workflows/.github/actions/setup-api-budget/api-budget.bash",
  );
  writeFileSync(script, "changed");
  const result = run(guard, { API_BUDGET_SCRIPT: script });
  assert.equal(result.status, 1);
  assert.match(result.stderr, /Could not prepare ci-workflows/);
});

test("a fetch that fails once is tried again", () => {
  const { run } = sparseBase(
    `import { existsSync, writeFileSync } from "node:fs";
if (!existsSync("tried")) {
  writeFileSync("tried", "");
  process.exit(1);
}
${copyHome.replace('import { readFileSync } from "node:fs";', 'const { readFileSync } = await import("node:fs");')}`,
  );
  const result = run(guard);
  assert.equal(result.status, 0, result.stderr);
  assert.equal(result.stderr, "preparing base\npreparing base\n");
});

test("a failed fetch stops the merge policy even if it wrote matching bytes", () => {
  const { run } = sparseBase(`${copyHome}\nprocess.exitCode = 1;`);
  const result = run(policy);
  assert.equal(result.status, 1);
  assert.match(result.stderr, /preparing base/);
  assert.match(result.stderr, /Could not prepare ci-workflows/);
  assert.doesNotMatch(result.stderr, /untrusted/);
});

test("a failed base fetch cannot open a budget gate or override the kill switch", () => {
  const { run, output } = sparseBase();
  const env = { RUN_ATTEMPT: "1", KILL_SWITCH_VALUE: "true", REPO_KILL_SWITCH_VALUE: "true" };
  for (const gate of ["BUDGET_CHECK", "DEFER_CHECK"]) {
    const result = run(kill, { ...env, [gate]: "true" });
    assert.equal(result.status, 1, result.stdout);
    assert.match(result.stdout, /Could not prepare ci-workflows/);
    assert.match(result.stderr, /preparing base/);
    assert.equal(existsSync(output), false);
  }
  const off = run(kill, { ...env, BUDGET_CHECK: "true", KILL_SWITCH_VALUE: "false" });
  assert.equal(off.status, 0, off.stderr);
  assert.equal(off.stderr, "");
  assert.equal(readOutputs(readFileSync(output, "utf8")).proceed, "false");
});
