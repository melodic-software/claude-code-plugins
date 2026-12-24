import { writeFileSync } from "node:fs";
import { join } from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { runScript } from "../../scripts/lib/step-runtime.mjs";
import { hasPrimaryBundleManifests } from "../../scripts/plugin-bundles.ts";

export interface RunBashPartitionOptions {
  readonly partition: string;
  readonly planJson: string;
  readonly hybridSkipPyJson?: string | undefined;
  readonly runnerTemp: string;
  readonly runnerScript?: string | undefined;
  readonly assemblerScript?: string | undefined;
  readonly useAssembledPlugins?: string | undefined;
  readonly jobs?: number | undefined;
  readonly cwd?: string | undefined;
  readonly log?: (line: string) => void;
}

export function shouldUseAssembledPlugins(cwd: string, modeEnv?: string): boolean {
  const mode = (modeEnv ?? "auto").trim();
  if (mode === "1" || mode === "true" || mode === "yes") {
    return true;
  }
  if (mode === "0" || mode === "false" || mode === "no") {
    return false;
  }
  if (mode === "auto" || mode === "") {
    return hasPrimaryBundleManifests(cwd);
  }
  throw new Error(`invalid USE_ASSEMBLED_PLUGINS value: ${mode} (use 1, 0, or auto)`);
}

function nonEmptyStrings(value: unknown): string[] {
  return Array.isArray(value)
    ? value.filter((item): item is string => typeof item === "string" && item.length > 0)
    : [];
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
  return nonEmptyStrings((parsed as Record<string, unknown>)[partition]);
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
  return nonEmptyStrings(parsed).join(":");
}

export function runBashPartition(options: RunBashPartitionOptions): number {
  const {
    partition,
    planJson,
    hybridSkipPyJson,
    runnerTemp,
    runnerScript = "scripts/run-plugin-tests.sh",
    assemblerScript = "scripts/ensure-assembled-plugins.sh",
    useAssembledPlugins = process.env.USE_ASSEMBLED_PLUGINS,
    jobs = 3,
    cwd = process.cwd(),
    log = (line: string) => {
      process.stdout.write(`${line}\n`);
    },
  } = options;

  const suites = extractPartitionSuites(planJson, partition);
  if (suites.length === 0) {
    log(
      `::error::the plan gives partition ${partition} no suites; a partition exists only to run some.`,
    );
    return 1;
  }

  const suitesFile = join(runnerTemp, "partition-suites.txt");
  writeFileSync(suitesFile, `${suites.join("\n")}\n`);

  let assembledActive: boolean;
  try {
    assembledActive = shouldUseAssembledPlugins(cwd, useAssembledPlugins);
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    log(`::error::${message}`);
    return 2;
  }
  const childEnv: NodeJS.ProcessEnv = { ...process.env };
  const skipSuites = parseHybridSkipSuites(hybridSkipPyJson);
  if (skipSuites) {
    childEnv.CI_SKIP_PYTHON_UNIT_SUITES = skipSuites;
  }
  childEnv.USE_ASSEMBLED_PLUGINS = assembledActive ? "1" : "0";
  if (assembledActive) {
    const hasPluginSuite = suites.some((suite) => suite.startsWith("plugins/"));
    if (hasPluginSuite) {
      const assembleRes = runScript(assemblerScript, ["--from-suites", suitesFile], {
        cwd,
        env: childEnv,
        stdio: "inherit",
      });
      if (assembleRes.status !== 0) {
        return assembleRes.status;
      }
    }
  }

  const res = runScript(runnerScript, ["--jobs", String(jobs), "--suites-from", suitesFile], {
    cwd,
    env: childEnv,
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
