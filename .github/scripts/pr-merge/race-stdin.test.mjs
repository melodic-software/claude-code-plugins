// test-scope: scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";

import { tempDir } from "../lib/github-test-helpers.mjs";
import { runWithLateNonBlockingStdin } from "./race-stdin.fixture.mjs";

test("a child that closes its stdin before the late write still gives its result", async () => {
  const dir = tempDir("race-stdin-");
  const script = join(dir, "closes-stdin.mjs");
  writeFileSync(
    script,
    'import { closeSync } from "node:fs";\ncloseSync(0);\nsetTimeout(() => console.log("done"), 1500);\n',
  );
  const run = await runWithLateNonBlockingStdin(script, [], dir);
  assert.deepEqual([run.status, run.stdout], [0, "done\n"], run.stderr);
});
