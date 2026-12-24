import fs from "node:fs";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { runScript } from "../../scripts/lib/step-runtime.mjs";
import { driftDirectory } from "./run-drift-report.ts";

export interface DriftFileEnv {
  readonly RUNNER_TEMP?: string | undefined;
}

export function fileCombinedDriftIssues(
  env: DriftFileEnv = process.env,
  runCommand: (reportPath: string) => number = (reportPath) =>
    runScript("scripts/upstream-drift-issues.sh", [reportPath], {
      stdio: "inherit",
    }).status,
): number {
  const driftDir = driftDirectory(env);
  const records = fs.readFileSync(path.join(driftDir, "records.txt"), "utf8");
  const vendored = fs.readFileSync(path.join(driftDir, "vendored.txt"), "utf8");
  const reportPath = path.join(driftDir, "report.txt");
  fs.writeFileSync(reportPath, `${records}${vendored}`, "utf8");
  return runCommand(reportPath);
}

export function checkUnreachableUpstreams(
  env: DriftFileEnv = process.env,
): { readonly ok: boolean; readonly message?: string } {
  const recordsPath = path.join(driftDirectory(env), "records.txt");
  const content = fs.readFileSync(recordsPath, "utf8");
  const unreachableLines = content
    .split(/\r?\n/u)
    .filter((line) => line.includes(" status=unreachable "));
  if (unreachableLines.length === 0) {
    return { ok: true };
  }
  return {
    ok: false,
    message: `${unreachableLines.join("\n")}\n::error title=Upstream unreachable::An upstream refused the token and an anonymous git read failed; the page above was not checked. The Report Upstream Drift job's log names git's error.`,
  };
}

export function checkBrokenContracts(
  env: DriftFileEnv = process.env,
): { readonly ok: boolean; readonly message?: string } {
  const brokenPath = path.join(driftDirectory(env), "broken-contract.txt");
  if (!fs.existsSync(brokenPath)) {
    return {
      ok: false,
      message:
        "::error title=Broken-contract list missing::The report artifact holds no broken-contract.txt.",
    };
  }
  const content = fs.readFileSync(brokenPath, "utf8").trim();
  if (content.length > 0) {
    const joined = content.split(/\r?\n/u).join(" ");
    return {
      ok: false,
      message: `::error title=Drift check broke its contract::These check scripts exited outside 0/1/2; their rows were filed as untracked: ${joined}`,
    };
  }
  return { ok: true };
}

function reportCheck(result: { readonly ok: boolean; readonly message?: string }): void {
  if (!result.ok) {
    process.stdout.write(`${result.message}\n`);
    process.exitCode = 1;
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const mode = process.argv[2];
  if (mode === "file") {
    process.exitCode = fileCombinedDriftIssues();
  } else if (mode === "check-unreachable") {
    reportCheck(checkUnreachableUpstreams());
  } else if (mode === "check-contracts") {
    reportCheck(checkBrokenContracts());
  } else {
    throw new Error(`Unknown drift-file mode '${mode ?? ""}'`);
  }
}
