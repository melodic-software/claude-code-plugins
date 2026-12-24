import fs from "node:fs";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { appendSummary, runScript } from "../../scripts/lib/step-runtime.mjs";

export interface DriftReportEnv {
  readonly RUNNER_TEMP?: string | undefined;
  readonly GITHUB_STEP_SUMMARY?: string | undefined;
}

export function driftDirectory(env: DriftReportEnv): string {
  return path.join(env.RUNNER_TEMP || "/tmp", "drift");
}

function runShellScript(scriptPath: string, args: readonly string[]): {
  readonly status: number;
  readonly stdout: string;
} {
  return runScript(scriptPath, [...args], {
    stdio: ["ignore", "pipe", "inherit"],
    fallbackStatus: 2,
  });
}

export function runPinnedDriftReport(
  env: DriftReportEnv = process.env,
  runner: typeof runShellScript = runShellScript,
): number {
  const driftDir = driftDirectory(env);
  fs.mkdirSync(driftDir, { recursive: true });
  const recordsFile = path.join(driftDir, "records.txt");
  const { status, stdout } = runner("scripts/check-upstream-drift.sh", [
    "--report",
  ]);
  fs.writeFileSync(recordsFile, stdout, "utf8");
  appendSummary(
    [
      "### Pinned upstream drift report",
      "",
      `check-upstream-drift.sh exit code ${String(status)} (0 clean, 1 drift, 2 error).`,
      "",
      "```text",
      stdout.trimEnd(),
      "```",
      "",
    ].join("\n"),
    env.GITHUB_STEP_SUMMARY,
  );
  return status >= 2 ? status : 0;
}

export function runVendoredDriftReport(
  env: DriftReportEnv = process.env,
  runner: typeof runShellScript = runShellScript,
  writeStdout: (chunk: string) => void = (chunk) => {
    process.stdout.write(chunk);
  },
): number {
  const driftDir = driftDirectory(env);
  fs.mkdirSync(driftDir, { recursive: true });
  const vendoredFile = path.join(driftDir, "vendored.txt");
  const brokenFile = path.join(driftDir, "broken-contract.txt");
  const { status, stdout } = runner("scripts/upstream-drift-vendored-report.sh", [
    "--output",
    vendoredFile,
    "--broken-contract",
    brokenFile,
  ]);
  if (stdout) {
    writeStdout(stdout);
  }
  if (status >= 2) {
    return status;
  }
  const content = fs.existsSync(vendoredFile)
    ? fs.readFileSync(vendoredFile, "utf8")
    : "";
  appendSummary(
    [
      "### Vendored skill drift report",
      "",
      "```text",
      content.trimEnd(),
      "```",
      "",
    ].join("\n"),
    env.GITHUB_STEP_SUMMARY,
  );
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const mode = process.argv[2];
  if (mode === "pinned") {
    process.exitCode = runPinnedDriftReport();
  } else if (mode === "vendored") {
    process.exitCode = runVendoredDriftReport();
  } else {
    throw new Error(`Unknown drift-report mode '${mode ?? ""}'`);
  }
}
