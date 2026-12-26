// test-scope: .github/scripts/lib/step-runtime.mjs .github/scripts/lib/github-test-helpers.mjs .github/scripts/lib/github-repo-root.mjs lib/test-tmp.mjs scripts/upstream-drift-vendored-report.sh scripts/upstream-drift-issues.sh scripts/plugin-bundles/package.json
// test-scope: plugins/user-interface/scripts/check-good-css-drift.sh plugins/user-interface/skills/write-css/vendor/check-css.mjs
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { test } from "node:test";

import { tempDir } from "../../scripts/lib/github-test-helpers.mjs";
import {
  checkBrokenContracts,
  fileDriftIssues,
  formatDriftDigest,
  parseDriftOutputMode,
  parseVendoredReport,
} from "./run-drift-file.ts";
import { runVendoredDriftReport } from "./run-drift-report.ts";

test("runVendoredDriftReport forwards producer stdout annotations and writes summary", () => {
  const temp = tempDir("drift-vendored-");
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

test("runVendoredDriftReport fails its step when the producer exits 2", () => {
  const temp = tempDir("drift-vendored-fail-");
  const summary = path.join(temp, "summary.md");
  const env = { RUNNER_TEMP: temp, GITHUB_STEP_SUMMARY: summary };
  assert.equal(
    runVendoredDriftReport(env, () => ({ status: 2, stdout: "" })),
    2,
  );
  assert.equal(fs.existsSync(summary), false);
});

test("fileDriftIssues and guards match real upstream-drift-vendored-report.sh producer output", () => {
  const temp = tempDir("drift-file-");
  const dir = path.join(temp, "drift");
  fs.mkdirSync(dir, { recursive: true });
  const okScript = path.join(temp, "ok-check.sh");
  const brokenScript = path.join(temp, "broken-check.sh");
  fs.writeFileSync(okScript, "#!/usr/bin/env bash\nexit 0\n", { mode: 0o755 });
  fs.writeFileSync(brokenScript, "#!/usr/bin/env bash\nexit 42\n", {
    mode: 0o755,
  });

  const repoRoot = path.resolve(import.meta.dirname, "../../..");
  const vendoredScript = path.join(repoRoot, "scripts/upstream-drift-vendored-report.sh");
  const vendoredPath = path.join(dir, "vendored.txt");
  const brokenPath = path.join(dir, "broken-contract.txt");
  const runVendoredReport = (tableName: string, row: string) => {
    const table = path.join(temp, tableName);
    fs.writeFileSync(table, row, "utf8");
    const run = spawnSync(
      "bash",
      [vendoredScript, "--output", vendoredPath, "--broken-contract", brokenPath, "--table", table],
      { encoding: "utf8" },
    );
    assert.equal(run.status, 0, run.stderr);
  };
  runVendoredReport("clean-table.txt", `owner/vendored-ok|${okScript}|\n`);

  let capturedPath = "";
  const rc = fileDriftIssues({ RUNNER_TEMP: temp, DRIFT_OUTPUT_MODE: "issue" }, (reportPath) => {
    capturedPath = reportPath;
    return 0;
  });
  assert.equal(rc, 0);
  assert.equal(capturedPath, vendoredPath);
  assert.equal(checkBrokenContracts({ RUNNER_TEMP: temp }).ok, true);

  const summaryPath = path.join(temp, "digest-summary.md");
  let issueCalled = false;
  const stdoutChunks: string[] = [];
  const digestRc = fileDriftIssues(
    { RUNNER_TEMP: temp, GITHUB_STEP_SUMMARY: summaryPath },
    () => {
      issueCalled = true;
      return 0;
    },
    (chunk) => stdoutChunks.push(chunk),
  );
  assert.equal(digestRc, 0);
  assert.equal(issueCalled, false);
  const summaryText = fs.readFileSync(summaryPath, "utf8");
  assert.match(summaryText, /Upstream drift async digest/u);
  assert.match(summaryText, /owner\/vendored-ok/u);
  const parsedOut = JSON.parse(stdoutChunks.join(""));
  assert.equal(parsedOut.outputMode, "digest");
  assert.equal(parsedOut.counts.clean, 1);

  runVendoredReport("broken-table.txt", `owner/vendored-bad|${brokenScript}|\n`);
  assert.equal(checkBrokenContracts({ RUNNER_TEMP: temp }).ok, false);
});

test("parseDriftOutputMode defaults to digest and rejects invalid values", () => {
  assert.equal(parseDriftOutputMode(undefined), "digest");
  assert.equal(parseDriftOutputMode(""), "digest");
  assert.equal(parseDriftOutputMode("digest"), "digest");
  assert.equal(parseDriftOutputMode("issue"), "issue");
  assert.throws(() => parseDriftOutputMode("invalid"), /Invalid DRIFT_OUTPUT_MODE/u);
});

test("parseVendoredReport and formatDriftDigest summarize drift, untracked, and clean rows", () => {
  const rows = parseVendoredReport(
    [
      "page repo=upstash/context7 pin=unknown head=unknown status=drift path=plugins/context7/skills/lookup/scripts/update.sh",
      "page repo=playbooks/boris pin=unknown head=unknown status=clean path=plugins/playbooks/skills/boris/scripts/update.sh",
      "page repo=firecrawl/update pin=unknown head=unknown status=untracked path=plugins/firecrawl/skills/update/scripts/update with space.sh",
    ].join("\n"),
  );
  assert.equal(rows.length, 3);
  assert.equal(rows[2]?.path, "plugins/firecrawl/skills/update/scripts/update with space.sh");
  const { markdown, payload } = formatDriftDigest(rows);
  assert.deepEqual(payload.counts, { drift: 1, untracked: 1, clean: 1 });
  assert.match(markdown, /upstash\/context7/u);
  assert.match(markdown, /playbooks\/boris/u);
  assert.throws(() => parseVendoredReport(""), /contains no rows/u);
  assert.throws(
    () => parseVendoredReport("page repo=bad status=bogus path=x.sh\n"),
    /Malformed vendored drift report line 1/u,
  );
});

test("fileDriftIssues in digest mode fails closed on missing or malformed vendored.txt", () => {
  const temp = tempDir("drift-digest-fail-");
  const missingOut: string[] = [];
  assert.equal(
    fileDriftIssues({ RUNNER_TEMP: temp }, undefined, (chunk) => missingOut.push(chunk)),
    2,
  );
  assert.match(missingOut.join(""), /Vendored drift report missing/u);

  const driftDir = path.join(temp, "drift");
  fs.mkdirSync(driftDir, { recursive: true });
  fs.writeFileSync(path.join(driftDir, "vendored.txt"), "corrupt line\n", "utf8");
  const badOut: string[] = [];
  assert.equal(
    fileDriftIssues({ RUNNER_TEMP: temp }, undefined, (chunk) => badOut.push(chunk)),
    2,
  );
  assert.match(badOut.join(""), /Malformed vendored drift report/u);
});

test("a changed copy is reported as drift and reaches the issue filer", () => {
  const temp = tempDir("drift-changed-");
  const repoRoot = path.resolve(import.meta.dirname, "../../..");
  const plugin = path.join(temp, "plugin");
  const vendor = "skills/write-css/vendor";
  const check = "scripts/check-good-css-drift.sh";
  fs.mkdirSync(path.join(plugin, "scripts"), { recursive: true });
  fs.cpSync(path.join(repoRoot, "plugins/user-interface", vendor), path.join(plugin, vendor), {
    recursive: true,
  });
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
        const run = spawnSync("bash", [path.join(repoRoot, script), ...args, "--table", table], {
          encoding: "utf8",
        });
        return { status: run.status ?? 2, stdout: run.stdout };
      }),
      0,
    );
    let actions = "";
    fileDriftIssues({ ...env, DRIFT_OUTPUT_MODE: "issue" }, (report) => {
      const run = spawnSync(
        "bash",
        [path.join(repoRoot, "scripts/upstream-drift-issues.sh"), "--dry-run", report],
        {
          encoding: "utf8",
          env: {
            ...process.env,
            RUNNER_TEMP: "",
            PATH: `${bin}${path.delimiter}${process.env.PATH ?? ""}`,
          },
        },
      );
      actions = run.stdout;
      return run.status ?? 2;
    });
    return actions;
  };

  assert.equal(plan(), "action=none repo=vojtaholik/good-css\n");
  fs.appendFileSync(path.join(plugin, vendor, "check-css.mjs"), "\n// changed\n");
  assert.equal(plan(), "action=create repo=vojtaholik/good-css\n");
});

test("the check-contracts mode prints the finding and exits 1, and exits 0 silently when clean", () => {
  const temp = tempDir("drift-cli-");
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
