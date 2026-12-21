import { randomBytes } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { runScript } from "../../scripts/lib/step-runtime.mjs";

export interface RunOutsideNodePackagesOptions {
  readonly packagesEnv: string;
  readonly runnerTemp: string;
  readonly packagesListPath?: string | undefined;
  readonly runnerScript?: string | undefined;
  readonly cwd?: string | undefined;
  readonly tokenFactory?: () => string;
  readonly writeStdout?: (text: string) => void;
}

export function selectOutsidePackages(packagesEnv: string, listContent: string): readonly string[] {
  const allowed = new Set(
    listContent
      .split(/\r?\n/u)
      .map((line) => line.trim())
      .filter((line) => line.length > 0 && !line.startsWith("#")),
  );
  const selected: string[] = [];
  for (const pkg of packagesEnv.split(/\s+/u)) {
    if (pkg.length > 0 && allowed.has(pkg)) {
      selected.push(pkg);
    }
  }
  return selected;
}

export function runOutsideNodePackages(options: RunOutsideNodePackagesOptions): number {
  const {
    packagesEnv,
    runnerTemp,
    packagesListPath = "scripts/outside-node-packages.txt",
    runnerScript = "scripts/run-outside-node-suites.sh",
    cwd = process.cwd(),
    tokenFactory = () => randomBytes(16).toString("hex"),
    writeStdout = (text: string) => {
      process.stdout.write(text);
    },
  } = options;

  const listText = readFileSync(join(cwd, packagesListPath), "utf8");
  const matched = selectOutsidePackages(packagesEnv, listText);
  if (matched.length === 0) {
    writeStdout("The plan names none of these packages.\n");
    return 0;
  }

  const pathsFile = join(runnerTemp, "outside-node-paths.txt");
  writeFileSync(pathsFile, `${matched.join("\n")}\n`);

  const token = tokenFactory();
  writeStdout(`::stop-commands::${token}\n`);
  const res = runScript(runnerScript, ["--paths", pathsFile], {
    cwd,
    stdio: "inherit",
  });
  writeStdout(`::${token}::\n`);
  return res.status;
}

export function main(): number {
  const runnerTemp = process.env.RUNNER_TEMP ?? "";
  if (!runnerTemp) {
    console.error("::error::RUNNER_TEMP is required");
    return 1;
  }
  return runOutsideNodePackages({
    packagesEnv: process.env.PACKAGES ?? "",
    runnerTemp,
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exit(main());
}
