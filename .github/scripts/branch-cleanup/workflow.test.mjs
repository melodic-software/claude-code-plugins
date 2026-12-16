import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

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
