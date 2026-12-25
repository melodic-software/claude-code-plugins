// test-scope: scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";

import { tempDir } from "../lib/github-test-helpers.mjs";

const SCRIPT = new URL("./check-plan.sh", import.meta.url).pathname;
const RELEASE = "2.1.300";
const BASE = "a".repeat(40);

function check(planText) {
  const dir = tempDir("uac-check-plan-");
  if (planText !== undefined) writeFileSync(join(dir, "plan.json"), planText);
  const OUT = join(dir, "out");
  const r = spawnSync("bash", [SCRIPT], {
    env: { PATH: process.env.PATH, IN: dir, OUT, RELEASE, BASE_SHA: BASE },
    encoding: "utf8",
  });
  return { status: r.status, log: r.stdout + r.stderr, dir, OUT };
}

const plan = (over = {}) =>
  JSON.stringify({
    schema: "changelog-ci-plan/1",
    status: "planned",
    range: `${RELEASE}..${RELEASE}`,
    base_sha: BASE,
    handoffs: [
      { key: `changelog:${RELEASE}..${RELEASE}:adopt:plugins/x/a.sh`, title: "adopt x", body: "b" },
    ],
    ...over,
  });

test("a valid plan leaves the plan and the text publish posts", () => {
  const { status, log, dir, OUT } = check(plan());
  assert.equal(status, 0, log);
  assert.match(log, /1 handoffs/);
  assert.equal(readFileSync(join(OUT, "plan.json"), "utf8"), plan());
  assert.match(readFileSync(join(dir, "publish.txt"), "utf8"), /adopt x/);
});

test("each broken input fails the step with its own error and writes no output", async (t) => {
  const cases = {
    "no plan": [undefined, "::error::the apply-changelog job left no ci-plan.json"],
    "a plan that is not JSON": ["{", "::error::ci-plan.json: not valid JSON"],
    "a plan that names a branch": [
      plan({ branches: [{ plugin: "x", branch: "SECRET-NAME" }] }),
      "::error::ci-plan.json: branches is not empty; this lane opens no pull request",
    ],
  };
  for (const [name, [text, error]] of Object.entries(cases)) {
    await t.test(name, () => {
      const { status, log, OUT } = check(text);
      assert.equal(status, 1, log);
      assert.ok(log.includes(error), log);
      assert.equal(log.includes("SECRET-NAME"), false);
      assert.equal(existsSync(OUT), false);
    });
  }
});
