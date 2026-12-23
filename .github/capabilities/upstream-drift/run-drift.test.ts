// test-scope: .github/scripts/lib/step-runtime.mjs scripts/upstream-drift-vendored-report.sh scripts/upstream-drift-issues.sh
// test-scope: plugins/user-interface/scripts/check-good-css-drift.sh plugins/user-interface/skills/write-css/vendor/check-css.mjs
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";

import { checkBrokenContracts, fileDriftIssues } from "./run-drift-file.ts";
import { runVendoredDriftReport } from "./run-drift-report.ts";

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

test("fileDriftIssues and guards match real upstream-drift-vendored-report.sh producer output", () => {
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

  let capturedPath = "";
  const rc = fileDriftIssues({ RUNNER_TEMP: temp }, (reportPath) => {
    capturedPath = reportPath;
    return 0;
  });
  assert.equal(rc, 0);
  assert.equal(capturedPath, vendoredPath);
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
});

test("a changed copy is reported as drift and reaches the issue filer", (t) => {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), "drift-changed-"));
  t.after(() => fs.rmSync(temp, { recursive: true, force: true }));
  const repoRoot = path.resolve(import.meta.dirname, "../../..");
  const plugin = path.join(temp, "plugin");
  const vendor = "skills/write-css/vendor";
  const check = "scripts/check-good-css-drift.sh";
  fs.mkdirSync(path.join(plugin, "scripts"), { recursive: true });
  fs.cpSync(path.join(repoRoot, "plugins/user-interface", vendor), path.join(plugin, vendor), { recursive: true });
  fs.copyFileSync(path.join(repoRoot, "plugins/user-interface", check), path.join(plugin, check));
  const table = path.join(temp, "table.txt");
  fs.writeFileSync(table, `vojtaholik/good-css|${path.join(plugin, check)}|--check\n`, "utf8");
  const bin = path.join(temp, "bin");
  fs.mkdirSync(bin);
  fs.writeFileSync(path.join(bin, "gh"), "#!/bin/sh\necho '[]'\n", { mode: 0o755 });

  const plan = () => {
    const env = { RUNNER_TEMP: temp };
    assert.equal(
      runVendoredDriftReport(env, (script, args) => {
        const run = spawnSync("bash", [path.join(repoRoot, script), ...args, "--table", table], { encoding: "utf8" });
        return { status: run.status ?? 2, stdout: run.stdout };
      }),
      0,
    );
    let actions = "";
    fileDriftIssues(env, (report) => {
      const run = spawnSync("bash", [path.join(repoRoot, "scripts/upstream-drift-issues.sh"), "--dry-run", report], {
        encoding: "utf8",
        env: { ...process.env, RUNNER_TEMP: "", PATH: `${bin}${path.delimiter}${process.env["PATH"] ?? ""}` },
      });
      actions = run.stdout;
      return run.status ?? 2;
    });
    return actions;
  };

  assert.equal(plan(), "action=none repo=vojtaholik/good-css\n");
  fs.appendFileSync(path.join(plugin, vendor, "check-css.mjs"), "\n// changed\n");
  assert.equal(plan(), "action=create repo=vojtaholik/good-css\n");
});

test("the check-contracts mode prints the finding and exits 1, and exits 0 silently when clean", (t) => {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), "drift-cli-"));
  t.after(() => fs.rmSync(temp, { recursive: true, force: true }));
  const broken = path.join(temp, "drift", "broken-contract.txt");
  fs.mkdirSync(path.dirname(broken));
  const runMode = () => {
    const { status, stdout } = spawnSync(
      process.execPath,
      [path.join(import.meta.dirname, "run-drift-file.ts"), "check-contracts"],
      { encoding: "utf8", env: { ...process.env, RUNNER_TEMP: temp } },
    );
    return { status, stdout };
  };

  fs.writeFileSync(broken, "", "utf8");
  assert.deepEqual(runMode(), { status: 0, stdout: "" });
  fs.writeFileSync(broken, "scripts/bad.sh\n", "utf8");
  assert.deepEqual(runMode(), {
    status: 1,
    stdout: `${checkBrokenContracts({ RUNNER_TEMP: temp }).message}\n`,
  });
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
