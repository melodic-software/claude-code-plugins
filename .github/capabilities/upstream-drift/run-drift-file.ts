import fs from "node:fs";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { runScript } from "../../scripts/lib/step-runtime.mjs";
import { driftDirectory } from "./run-drift-report.ts";

export interface DriftFileEnv {
  readonly RUNNER_TEMP?: string | undefined;
}

export function fileDriftIssues(
  env: DriftFileEnv = process.env,
  runCommand: (reportPath: string) => number = (reportPath) =>
    runScript("scripts/upstream-drift-issues.sh", [reportPath], {
      stdio: "inherit",
    }).status,
): number {
  return runCommand(path.join(driftDirectory(env), "vendored.txt"));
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
    process.exitCode = fileDriftIssues();
  } else if (mode === "check-contracts") {
    reportCheck(checkBrokenContracts());
  } else {
    throw new Error(`Unknown drift-file mode '${mode ?? ""}'`);
  }
}
