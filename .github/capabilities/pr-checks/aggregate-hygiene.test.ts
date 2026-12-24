// test-scope: .github/capabilities/pr-checks/aggregate-hygiene.ts
import assert from "node:assert/strict";
import { chmodSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";

import { aggregateHygiene, buildCheckResults } from "./aggregate-hygiene.ts";

function withTempDir(fn: (dir: string) => void): void {
  const dir = mkdtempSync(join(tmpdir(), "aggregate-hygiene-test-"));
  try {
    fn(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("buildCheckResults maps HYGIENE_OUTCOME_* keys to kebab-case CHECK_RESULTS lines", () => {
  const out = buildCheckResults({
    HYGIENE_OUTCOME_SKILL_LEAF_NAMES: "success",
    HYGIENE_OUTCOME_EVALS_SCHEMA: "failure",
    UNRELATED_ENV: "ignored",
  });
  assert.equal(out, "skill-leaf-names=success\nevals-schema=failure\n");
});

test("aggregateHygiene forwards CHECK_RESULTS to aggregator script and propagates exit status", () => {
  withTempDir((dir) => {
    const captureFile = join(dir, "captured");
    const agg = join(dir, "agg.sh");
    writeFileSync(
      agg,
      `#!/usr/bin/env bash\nprintf '%s' "$CHECK_RESULTS" >"${captureFile}"\nexit 0\n`,
    );
    chmodSync(agg, 0o755);

    const rc = aggregateHygiene({
      env: {
        PATH: process.env.PATH,
        HYGIENE_OUTCOME_SKILLS_HYGIENE: "success",
        HYGIENE_OUTCOME_PORTABILITY_LINT: "skipped",
      },
      aggregatorScript: agg,
    });
    assert.equal(rc, 0);
    assert.equal(
      readFileSync(captureFile, "utf8"),
      "skills-hygiene=success\nportability-lint=skipped\n",
    );
  });
});
