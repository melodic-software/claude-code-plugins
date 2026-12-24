// test-scope: .github/scripts/lib/step-runtime.mjs scripts/upstream-drift-vendored-report.sh
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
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

const PINNED_CLEAN_ROW =
  "page repo=owner/example pin=0123456789ab head=0123456789ab status=clean path=docs/upstreams/example.md\n";
const PINNED_DRIFT_ROW =
  "page repo=owner/example pin=0123456789ab head=fedcba987654 status=drift path=docs/upstreams/example.md\n";
const PINNED_UNREACHABLE_ROW =
  "page repo=owner/example pin=0123456789ab head=unknown status=unreachable path=docs/upstreams/example.md\n";

test("runPinnedDriftReport treats exit 0 and 1 as success and fails on exit >= 2", () => {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), "drift-test-"));
  const summary = path.join(temp, "summary.md");
  const rc1 = runPinnedDriftReport(
    { RUNNER_TEMP: temp, GITHUB_STEP_SUMMARY: summary },
    () => ({ status: 1, stdout: PINNED_DRIFT_ROW }),
  );
  assert.equal(rc1, 0);
  assert.match(fs.readFileSync(summary, "utf8"), /exit code 1/u);

  const rc2 = runPinnedDriftReport(
    { RUNNER_TEMP: temp, GITHUB_STEP_SUMMARY: summary },
    () => ({ status: 2, stdout: "" }),
  );
  assert.equal(rc2, 2);
});

test("runVendoredDriftReport forwards producer stdout annotations and writes summary", () => {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), "drift-vendored-"));
  const summary = path.join(temp, "summary.md");
  const forwarded: string[] = [];
  const warningLine =
    "::warning title=Drift unverifiable::skill-a could not be checked (prerequisite, network or usage failure, exit 2).\n";
  const rc = runVendoredDriftReport(
    { RUNNER_TEMP: temp, GITHUB_STEP_SUMMARY: summary },
    (_script, args) => {
      fs.writeFileSync(
        args[1] ?? "",
        "page repo=skill-a pin=unknown head=unknown status=untracked path=scripts/check.sh\n",
        "utf8",
      );
      fs.writeFileSync(args[3] ?? "", "", "utf8");
      return { status: 0, stdout: warningLine };
    },
    (chunk) => forwarded.push(chunk),
  );
  assert.equal(rc, 0);
  assert.equal(forwarded.join(""), warningLine);
  assert.match(
    fs.readFileSync(summary, "utf8"),
    /page repo=skill-a pin=unknown head=unknown status=untracked/u,
  );
});

test("fileCombinedDriftIssues and guards match real upstream-drift-vendored-report.sh producer output", () => {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), "drift-file-"));
  const dir = path.join(temp, "drift");
  fs.mkdirSync(dir, { recursive: true });
  const okScript = path.join(temp, "ok-check.sh");
  const brokenScript = path.join(temp, "broken-check.sh");
  fs.writeFileSync(okScript, "#!/usr/bin/env bash\nexit 0\n", { mode: 0o755 });
  fs.writeFileSync(brokenScript, "#!/usr/bin/env bash\nexit 42\n", {
    mode: 0o755,
  });

  const repoRoot = path.resolve(import.meta.dirname, "../../..");
  const vendoredScript = path.join(
    repoRoot,
    "scripts/upstream-drift-vendored-report.sh",
  );
  const cleanTable = path.join(temp, "clean-table.txt");
  fs.writeFileSync(cleanTable, `owner/vendored-ok|${okScript}|\n`, "utf8");
  const vendoredPath = path.join(dir, "vendored.txt");
  const brokenPath = path.join(dir, "broken-contract.txt");
  const cleanRun = spawnSync(
    "bash",
    [
      vendoredScript,
      "--output",
      vendoredPath,
      "--broken-contract",
      brokenPath,
      "--table",
      cleanTable,
    ],
    { encoding: "utf8" },
  );
  assert.equal(cleanRun.status, 0, cleanRun.stderr);

  fs.writeFileSync(path.join(dir, "records.txt"), PINNED_CLEAN_ROW, "utf8");

  let capturedPath = "";
  const rc = fileCombinedDriftIssues({ RUNNER_TEMP: temp }, (reportPath) => {
    capturedPath = reportPath;
    return 0;
  });
  assert.equal(rc, 0);
  assert.equal(
    fs.readFileSync(capturedPath, "utf8"),
    `${PINNED_CLEAN_ROW}${fs.readFileSync(vendoredPath, "utf8")}`,
  );
  assert.equal(checkUnreachableUpstreams({ RUNNER_TEMP: temp }).ok, true);
  assert.equal(checkBrokenContracts({ RUNNER_TEMP: temp }).ok, true);

  const brokenTable = path.join(temp, "broken-table.txt");
  fs.writeFileSync(brokenTable, `owner/vendored-bad|${brokenScript}|\n`, "utf8");
  const brokenRun = spawnSync(
    "bash",
    [
      vendoredScript,
      "--output",
      vendoredPath,
      "--broken-contract",
      brokenPath,
      "--table",
      brokenTable,
    ],
    { encoding: "utf8" },
  );
  assert.equal(brokenRun.status, 0, brokenRun.stderr);
  assert.equal(checkBrokenContracts({ RUNNER_TEMP: temp }).ok, false);

  fs.writeFileSync(
    path.join(dir, "records.txt"),
    PINNED_UNREACHABLE_ROW,
    "utf8",
  );
  assert.equal(checkUnreachableUpstreams({ RUNNER_TEMP: temp }).ok, false);
});

test("the check modes print the finding and exit 1, and exit 0 silently when clean", (t) => {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), "drift-cli-"));
  t.after(() => fs.rmSync(temp, { recursive: true, force: true }));
  const dir = path.join(temp, "drift");
  fs.mkdirSync(dir);
  const runMode = (mode: string) => {
    const { status, stdout } = spawnSync(
      process.execPath,
      [path.join(import.meta.dirname, "run-drift-file.ts"), mode],
      { encoding: "utf8", env: { ...process.env, RUNNER_TEMP: temp } },
    );
    return { status, stdout };
  };
  const write = (records: string, broken: string) => {
    fs.writeFileSync(path.join(dir, "records.txt"), records, "utf8");
    fs.writeFileSync(path.join(dir, "broken-contract.txt"), broken, "utf8");
  };

  write(PINNED_CLEAN_ROW, "");
  assert.deepEqual(runMode("check-unreachable"), { status: 0, stdout: "" });
  assert.deepEqual(runMode("check-contracts"), { status: 0, stdout: "" });

  write(PINNED_UNREACHABLE_ROW, "scripts/bad.sh\n");
  for (const [mode, check] of [
    ["check-unreachable", checkUnreachableUpstreams],
    ["check-contracts", checkBrokenContracts],
  ] as const) {
    assert.deepEqual(runMode(mode), {
      status: 1,
      stdout: `${check({ RUNNER_TEMP: temp }).message}\n`,
    });
  }
});

test("an unknown or missing mode fails the step", () => {
  for (const script of ["run-drift-file.ts", "run-drift-report.ts"]) {
    for (const args of [["other"], []]) {
      const file = path.join(import.meta.dirname, script);
      const { status, stderr } = spawnSync(process.execPath, [file, ...args], { encoding: "utf8" });
      assert.equal(status, 1);
      assert.match(stderr, /Unknown drift-(file|report) mode/u);
    }
  }
});
