import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { runScript } from "../../scripts/lib/step-runtime.mjs";

function run(cmd: string, args: readonly string[]): void {
  execFileSync(cmd, [...args], { stdio: "inherit" });
}

export function installToolchains(): void {
  run("npm", ["ci"]);
  run("npm", ["ci", "--prefix", "scripts/ci-deps"]);
  run("npm", [
    "ci",
    "--prefix",
    "plugins/testing/evals/ui-defects/harness",
    "--omit=peer",
    "--ignore-scripts",
  ]);
  run("python", [
    "-m",
    "pip",
    "install",
    "--user",
    "--only-binary=:all:",
    "--require-hashes",
    "--requirement",
    ".github/requirements-ci.txt",
    "--requirement",
    "plugins/animation/requirements.txt",
  ]);
  run("node", [
    "node_modules/playwright/cli.js",
    "install",
    "--only-shell",
    "chromium",
  ]);
}

export function runRedReplay(
  runId: string,
  runnerTemp: string,
  runner: (script: string, args: readonly string[]) => number = (
    script,
    args,
  ) => runScript(script, [...args], { stdio: "inherit" }).status,
): number {
  const outDir = path.join(runnerTemp, "red-replay");
  const rc = runner("scripts/selection-audit.sh", [
    "red-replay",
    "--run-id",
    runId,
    "--out",
    outDir,
  ]);
  const reportFile = path.join(outDir, "report.md");
  if (fs.existsSync(reportFile)) {
    fs.copyFileSync(
      reportFile,
      path.join(outDir, `selection-red-replay-${runId}.md`),
    );
  }
  return rc;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const cmd = process.argv[2] ?? "";
  if (cmd === "install-toolchains") {
    installToolchains();
  } else if (cmd === "red-replay") {
    process.exitCode = runRedReplay(process.env.RUN_ID || "", process.env.RUNNER_TEMP || "/tmp");
  } else {
    throw new Error(`Unknown selection-audit subcommand '${cmd}'`);
  }
}
