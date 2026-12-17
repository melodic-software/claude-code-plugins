import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";

import {
  checkBrokenContracts,
  checkUnreachableUpstreams,
  fileCombinedDriftIssues,
} from "./run-drift-file.ts";
import {
  runPinnedDriftReport,
  runVendoredDriftReport,
} from "./run-drift-report.ts";

test("runPinnedDriftReport treats exit 0 and 1 as success and fails on exit >= 2", () => {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), "drift-test-"));
  const summary = path.join(temp, "summary.md");
  const rc1 = runPinnedDriftReport(
    { RUNNER_TEMP: temp, GITHUB_STEP_SUMMARY: summary },
    () => ({ status: 1, stdout: "pkg status=drifted\n" }),
  );
  assert.equal(rc1, 0);
  assert.match(fs.readFileSync(summary, "utf8"), /exit code 1/u);

  const rc2 = runPinnedDriftReport(
    { RUNNER_TEMP: temp, GITHUB_STEP_SUMMARY: summary },
    () => ({ status: 2, stdout: "boom\n" }),
  );
  assert.equal(rc2, 2);
});

test("runVendoredDriftReport fails on exit >= 2 and writes summary on exit 0/1", () => {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), "drift-vendored-"));
  const summary = path.join(temp, "summary.md");
  const rc = runVendoredDriftReport(
    { RUNNER_TEMP: temp, GITHUB_STEP_SUMMARY: summary },
    (_script, args) => {
      fs.writeFileSync(args[1] ?? "", "skill-a ok\n", "utf8");
      fs.writeFileSync(args[3] ?? "", "", "utf8");
      return { status: 0, stdout: "" };
    },
  );
  assert.equal(rc, 0);
  assert.match(fs.readFileSync(summary, "utf8"), /skill-a ok/u);
});

test("fileCombinedDriftIssues concatenates reports and contract/unreachable guards fail closed", () => {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), "drift-file-"));
  const dir = path.join(temp, "drift");
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(path.join(dir, "records.txt"), "a status=ok\n", "utf8");
  fs.writeFileSync(path.join(dir, "vendored.txt"), "b status=ok\n", "utf8");

  let capturedPath = "";
  const rc = fileCombinedDriftIssues({ RUNNER_TEMP: temp }, (reportPath) => {
    capturedPath = reportPath;
    return 0;
  });
  assert.equal(rc, 0);
  assert.equal(
    fs.readFileSync(capturedPath, "utf8"),
    "a status=ok\nb status=ok\n",
  );
  assert.equal(checkUnreachableUpstreams({ RUNNER_TEMP: temp }).ok, true);
  assert.equal(checkBrokenContracts({ RUNNER_TEMP: temp }).ok, false);

  fs.writeFileSync(path.join(dir, "broken-contract.txt"), "", "utf8");
  assert.equal(checkBrokenContracts({ RUNNER_TEMP: temp }).ok, true);

  fs.writeFileSync(path.join(dir, "broken-contract.txt"), "script-x\n", "utf8");
  assert.equal(checkBrokenContracts({ RUNNER_TEMP: temp }).ok, false);

  fs.writeFileSync(
    path.join(dir, "records.txt"),
    "repo status=unreachable err=403\n",
    "utf8",
  );
  assert.equal(checkUnreachableUpstreams({ RUNNER_TEMP: temp }).ok, false);
});
