// test-scope: .github/capabilities/plugin-release/run-release-plugins.ts .github/scripts/lib/step-runtime.mjs
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";

import { runReleasePlugins } from "./run-release-plugins.ts";

test("runReleasePlugins captures released count, skipped plugins, warnings, and step summary", () => {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), "release-plugins-test-"));
  const ghOut = path.join(temp, "github-output.txt");
  const summaryPath = path.join(temp, "summary.md");
  const outChunks: string[] = [];
  const errChunks: string[] = [];

  const rc = runReleasePlugins(
    { RUNNER_TEMP: temp, GITHUB_OUTPUT: ghOut, GITHUB_STEP_SUMMARY: summaryPath },
    () => ({
      status: 0,
      stdout: "alpha: 1.0.0 -> 1.0.1 (patch) from 1 fragment(s): .changes/alpha/fix.md\n",
      stderr: "release-plugins.sh: skipped gamma: invalid bump\n",
    }),
    {
      writeStdout: (chunk) => outChunks.push(chunk),
      writeStderr: (chunk) => errChunks.push(chunk),
    },
  );

  assert.equal(rc, 0);
  const outputs = fs.readFileSync(ghOut, "utf8");
  assert.match(outputs, /^released=1$/mu);
  assert.match(outputs, /^skipped=gamma$/mu);
  assert.match(outChunks.join(""), /::warning::Skipped gamma:/u);
  assert.match(errChunks.join(""), /skipped gamma/u);
  const summary = fs.readFileSync(summaryPath, "utf8");
  assert.match(summary, /Plugins released:\*\* 1/u);
  assert.match(summary, /\| `alpha` \| 1\.0\.0 \| 1\.0\.1 \| patch \|/u);
  assert.match(summary, /Skipped \(validation failed\):\*\* `gamma`/u);
});

test("runReleasePlugins emits notice when nothing released and nothing skipped, writes summary, and propagates failure exit code", () => {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), "release-plugins-empty-"));
  const ghOut = path.join(temp, "github-output.txt");
  const emptySummary = path.join(temp, "empty-summary.md");
  const failSummary = path.join(temp, "fail-summary.md");
  const outChunks: string[] = [];

  const okRc = runReleasePlugins(
    { RUNNER_TEMP: temp, GITHUB_OUTPUT: ghOut, GITHUB_STEP_SUMMARY: emptySummary },
    () => ({ status: 0, stdout: "", stderr: "" }),
    { writeStdout: (c) => outChunks.push(c), writeStderr: () => {} },
  );
  assert.equal(okRc, 0);
  assert.match(
    outChunks.join(""),
    /::notice::No fragment on main asks for a release/u,
  );
  assert.match(
    fs.readFileSync(emptySummary, "utf8"),
    /No actionable fragments pending on `main`/u,
  );

  const failRc = runReleasePlugins(
    { RUNNER_TEMP: temp, GITHUB_OUTPUT: ghOut, GITHUB_STEP_SUMMARY: failSummary },
    () => ({ status: 2, stdout: "", stderr: "boom\n" }),
    { writeStdout: () => {}, writeStderr: () => {} },
  );
  assert.equal(failRc, 2);
  assert.match(fs.readFileSync(failSummary, "utf8"), /exited 2/u);
});
