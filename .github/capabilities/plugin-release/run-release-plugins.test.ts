import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";

import { runReleasePlugins } from "./run-release-plugins.ts";

test("runReleasePlugins captures released count, skipped plugins, and warnings", () => {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), "release-plugins-test-"));
  const ghOut = path.join(temp, "github-output.txt");
  const outChunks: string[] = [];
  const errChunks: string[] = [];

  const rc = runReleasePlugins(
    { RUNNER_TEMP: temp, GITHUB_OUTPUT: ghOut },
    () => ({
      status: 0,
      stdout: "alpha: 1.0.0 -> 1.0.1\n",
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
});

test("runReleasePlugins emits notice when nothing released and nothing skipped, and propagates failure exit code", () => {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), "release-plugins-empty-"));
  const ghOut = path.join(temp, "github-output.txt");
  const outChunks: string[] = [];

  const okRc = runReleasePlugins(
    { RUNNER_TEMP: temp, GITHUB_OUTPUT: ghOut },
    () => ({ status: 0, stdout: "", stderr: "" }),
    { writeStdout: (c) => outChunks.push(c), writeStderr: () => {} },
  );
  assert.equal(okRc, 0);
  assert.match(
    outChunks.join(""),
    /::notice::No fragment on main asks for a release/u,
  );

  const failRc = runReleasePlugins(
    { RUNNER_TEMP: temp, GITHUB_OUTPUT: ghOut },
    () => ({ status: 2, stdout: "", stderr: "boom\n" }),
    { writeStdout: () => {}, writeStderr: () => {} },
  );
  assert.equal(failRc, 2);
});
