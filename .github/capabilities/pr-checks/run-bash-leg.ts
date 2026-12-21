import { writeFileSync } from "node:fs";
import { join } from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { runScript } from "../../scripts/lib/step-runtime.mjs";

export interface RunBashLegOptions {
  readonly leg: string;
  readonly planJson: string;
  readonly runnerTemp: string;
  readonly runnerScript?: string | undefined;
  readonly jobs?: number | undefined;
  readonly cwd?: string | undefined;
  readonly log?: (line: string) => void;
}

export function extractLegSuites(planJson: string, leg: string): readonly string[] {
  let parsed: unknown;
  try {
    parsed = JSON.parse(planJson || "{}");
  } catch {
    return [];
  }
  if (parsed === null || typeof parsed !== "object" || Array.isArray(parsed)) {
    return [];
  }
  const list = (parsed as Record<string, unknown>)[leg];
  if (!Array.isArray(list)) {
    return [];
  }
  return list.filter((item): item is string => typeof item === "string" && item.length > 0);
}

export function runBashLeg(options: RunBashLegOptions): number {
  const {
    leg,
    planJson,
    runnerTemp,
    runnerScript = "scripts/run-plugin-tests.sh",
    jobs = 3,
    cwd = process.cwd(),
    log = console.log,
  } = options;

  const suites = extractLegSuites(planJson, leg);
  if (suites.length === 0) {
    log(`::error::the plan gives leg ${leg} no suites; a leg exists only to run some.`);
    return 1;
  }

  const suitesFile = join(runnerTemp, "leg-suites.txt");
  writeFileSync(suitesFile, `${suites.join("\n")}\n`);

  const res = runScript(runnerScript, ["--jobs", String(jobs), "--suites-from", suitesFile], {
    cwd,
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
  return runBashLeg({
    leg: process.env.LEG ?? "",
    planJson: process.env.PLAN ?? "",
    runnerTemp,
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exit(main());
}
