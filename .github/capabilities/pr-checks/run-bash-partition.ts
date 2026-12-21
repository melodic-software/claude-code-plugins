import { writeFileSync } from "node:fs";
import { join } from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { runScript } from "../../scripts/lib/step-runtime.mjs";

export interface RunBashPartitionOptions {
  readonly partition: string;
  readonly planJson: string;
  readonly hybridSkipPyJson?: string | undefined;
  readonly runnerTemp: string;
  readonly runnerScript?: string | undefined;
  readonly jobs?: number | undefined;
  readonly cwd?: string | undefined;
  readonly log?: (line: string) => void;
}

export function extractPartitionSuites(planJson: string, partition: string): readonly string[] {
  let parsed: unknown;
  try {
    parsed = JSON.parse(planJson || "{}");
  } catch {
    return [];
  }
  if (parsed === null || typeof parsed !== "object" || Array.isArray(parsed)) {
    return [];
  }
  const list = (parsed as Record<string, unknown>)[partition];
  if (!Array.isArray(list)) {
    return [];
  }
  return list.filter((item): item is string => typeof item === "string" && item.length > 0);
}

export function parseHybridSkipSuites(hybridSkipPyJson: string | undefined): string {
  if (!hybridSkipPyJson) {
    return "";
  }
  let parsed: unknown;
  try {
    parsed = JSON.parse(hybridSkipPyJson);
  } catch {
    return "";
  }
  if (!Array.isArray(parsed)) {
    return "";
  }
  return parsed
    .filter((item): item is string => typeof item === "string" && item.length > 0)
    .join(":");
}

export function runBashPartition(options: RunBashPartitionOptions): number {
  const {
    partition,
    planJson,
    hybridSkipPyJson,
    runnerTemp,
    runnerScript = "scripts/run-plugin-tests.sh",
    jobs = 3,
    cwd = process.cwd(),
    log = console.log,
  } = options;

  const suites = extractPartitionSuites(planJson, partition);
  if (suites.length === 0) {
    log(`::error::the plan gives partition ${partition} no suites; a partition exists only to run some.`);
    return 1;
  }

  const suitesFile = join(runnerTemp, "partition-suites.txt");
  writeFileSync(suitesFile, `${suites.join("\n")}\n`);

  const skipSuites = parseHybridSkipSuites(hybridSkipPyJson);
  const env = skipSuites
    ? { ...process.env, CI_SKIP_PYTHON_UNIT_SUITES: skipSuites }
    : process.env;

  const res = runScript(runnerScript, ["--jobs", String(jobs), "--suites-from", suitesFile], {
    cwd,
    env,
    stdio: "inherit",
  });
  return res.status;
}

export function main(): number {
  const runnerTemp = process.env.RUNNER_TEMP ?? "";
  if (!runnerTemp) {
    console.error("::error::RUNNER_TEMP is required");
    return 1;
  }
  return runBashPartition({
    partition: process.env.PARTITION ?? process.env.LEG ?? "",
    planJson: process.env.PLAN ?? "",
    hybridSkipPyJson: process.env.HYBRID_SKIP_PY,
    runnerTemp,
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exit(main());
}
