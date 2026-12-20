import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import process from "node:process";

export interface DriftReportEnv {
  readonly RUNNER_TEMP?: string | undefined;
  readonly GITHUB_STEP_SUMMARY?: string | undefined;
}

function appendSummary(summaryPath: string | undefined, markdown: string): void {
  if (!summaryPath) return;
  fs.appendFileSync(summaryPath, markdown, "utf8");
}

function runShellScript(scriptPath: string, args: readonly string[]): {
  readonly status: number;
  readonly stdout: string;
} {
  const result = spawnSync("bash", [scriptPath, ...args], {
    encoding: "utf8",
    stdio: ["ignore", "pipe", "inherit"],
    maxBuffer: 32 * 1024 * 1024,
  });
  return {
    status: result.status ?? 2,
    stdout: result.stdout ?? "",
  };
}

export function runPinnedDriftReport(
  env: DriftReportEnv = process.env,
  runner: typeof runShellScript = runShellScript,
): number {
  const driftDir = path.join(env.RUNNER_TEMP || "/tmp", "drift");
  fs.mkdirSync(driftDir, { recursive: true });
  const recordsFile = path.join(driftDir, "records.txt");
  const { status, stdout } = runner("scripts/check-upstream-drift.sh", [
    "--report",
  ]);
  fs.writeFileSync(recordsFile, stdout, "utf8");
  appendSummary(
    env.GITHUB_STEP_SUMMARY,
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
  const driftDir = path.join(env.RUNNER_TEMP || "/tmp", "drift");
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
    env.GITHUB_STEP_SUMMARY,
    [
      "### Vendored skill drift report",
      "",
      "```text",
      content.trimEnd(),
      "```",
      "",
    ].join("\n"),
  );
  return 0;
}

const mode = process.argv[2];
if (mode === "pinned") {
  process.exitCode = runPinnedDriftReport();
} else if (mode === "vendored") {
  process.exitCode = runVendoredDriftReport();
}
