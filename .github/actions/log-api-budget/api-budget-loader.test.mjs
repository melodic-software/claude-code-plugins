// test-scope: scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

import { apiBudgetLibrary, lockedCommit } from "../../scripts/lib/api-budget-library.mjs";

const LOADER = fileURLToPath(new URL("api-budget.bash", import.meta.url));
const CALLER = '. "$1" && declare -F api_budget_wrap_gh';

const load = (script) => {
  const dir = mkdtempSync(join(tmpdir(), "api-budget-loader-"));
  try {
    const summary = join(dir, "summary");
    const { status, stdout, stderr } = spawnSync("bash", ["-c", CALLER, "bash", LOADER], {
      encoding: "utf8",
      env: {
        PATH: process.env.PATH,
        RUNNER_TEMP: dir,
        GITHUB_STEP_SUMMARY: summary,
        ...(script && { API_BUDGET_SCRIPT: script }),
      },
    });
    return { status, stdout, stderr, summary: status === 0 ? "" : readFileSync(summary, "utf8") };
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
};

test("the loader sources the library that API_BUDGET_SCRIPT names", async () => {
  const { status, stdout, stderr } = load(await apiBudgetLibrary());
  assert.deepEqual([status, stdout, stderr], [0, "api_budget_wrap_gh\n", ""]);
});

for (const [name, script] of [
  ["unset", ""],
  ["not a file", "/nonexistent/api-budget.bash"],
]) {
  test(`with API_BUDGET_SCRIPT ${name}, the loader fails and says in the step summary that the guard is off`, () => {
    const { status, stdout, stderr, summary } = load(script);
    assert.equal(status, 1);
    assert.equal(stdout, "");
    assert.equal(stderr, summary);
    for (const part of [
      LOADER,
      "the API rate guard is off",
      `'${script}'`,
      "Fix: run melodic-software/ci-workflows/.github/actions/setup-api-budget@main",
      "Not a fix:",
    ]) {
      assert.ok(summary.includes(part), `the summary lacks "${part}": ${summary}`);
    }
  });
}

test("a lock file without a ci-workflows commit fails with the fix and what is not one", () => {
  const locked = (commit) =>
    `dependencies:\n    'melodic-software/ci-workflows@main':\n        ref: 'main'\n        commit: '${commit}'\n`;
  assert.equal(lockedCommit(locked(`sha1-${"a".repeat(40)}`)), "a".repeat(40));
  for (const lock of ["", locked("sha1-abc")]) {
    assert.throws(
      () => lockedCommit(lock),
      /^Error: \.github\/workflows\/actions\.lock names no commit .* Fix: run `git checkout origin\/main -- \.github\/workflows\/actions\.lock`, then `gh actions-lock --no-narrow --no-interactive`.* Not a fix: /,
    );
  }
});
