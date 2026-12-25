#!/usr/bin/env node
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { delimiter, join } from "node:path";
import { after, test } from "node:test";
import { fileURLToPath } from "node:url";

const CLI = fileURLToPath(new URL("publish-promotion-evidence.mjs", import.meta.url));
const ARGS =
  "--repo o/r --since 2026-08-01T00:00:00Z --through 2026-10-05T00:00:00Z --lane-login lane --gate-check g --pin-hold true".split(
    " ",
  );
const bin = mkdtempSync(join(tmpdir(), "publish-promotion-evidence-cli-"));
after(() => rmSync(bin, { recursive: true, force: true }));

function runWith(runsBody) {
  writeFileSync(
    join(bin, "gh"),
    `#!/bin/sh\ncase "$*" in\n*/runs*) echo '${runsBody}' ;;\n*) echo '{"default_branch":"main"}' ;;\nesac\n`,
    { mode: 0o755 },
  );
  return spawnSync(process.execPath, [CLI, ...ARGS], {
    encoding: "utf8",
    env: { ...process.env, PATH: `${bin}${delimiter}${process.env.PATH}` },
  });
}

test("the CLI exits 1 on a refusal and 2 on a failed read", {
  skip: process.platform === "win32",
}, () => {
  const refused = runWith('{"total_count":1,"workflow_runs":[{}]}');
  assert.match(
    refused.stderr,
    /^publish-promotion-evidence: refusing to publish: .* has no run_number/,
  );
  assert.equal(refused.status, 1);
  const unread = runWith("{}");
  assert.match(unread.stderr, /no total_count or workflow_runs/);
  assert.equal(unread.status, 2);
});
