import { writeFileSync } from "node:fs";
import { join } from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { appendSummary, runScript, setOutputs } from "../../scripts/lib/step-runtime.mjs";

export interface PlanTestLanesOptions {
  readonly diffBase?: string | undefined;
  readonly runnerTemp: string;
  readonly githubOutput?: string | undefined;
  readonly githubStepSummary?: string | undefined;
  readonly plannerScript?: string | undefined;
  readonly cwd?: string | undefined;
  readonly log?: (line: string) => void;
}

export interface PlanTestLanesResult {
  readonly ok: boolean;
  readonly unmapped: string;
  readonly planPath: string;
}

export function extractUnmapped(planText: string): string {
  for (const line of planText.split(/\r?\n/u)) {
    if (line.startsWith("unmapped=")) {
      return line.slice("unmapped=".length).trim() || "0";
    }
  }
  return "0";
}

function parsePlanOutputs(planText: string): Record<string, string> {
  const entries: Record<string, string> = {};
  for (const line of planText.split(/\r?\n/u)) {
    const idx = line.indexOf("=");
    if (idx > 0) {
      entries[line.slice(0, idx)] = line.slice(idx + 1);
    }
  }
  return entries;
}

export function planTestLanes(options: PlanTestLanesOptions): PlanTestLanesResult {
  const {
    diffBase = "",
    runnerTemp,
    githubOutput,
    githubStepSummary,
    plannerScript = "scripts/plan-test-lanes.sh",
    cwd = process.cwd(),
    log = console.log,
  } = options;
  const planPath = join(runnerTemp, "plan.txt");
  const args = diffBase ? ["--base", diffBase] : [];

  const res = runScript(plannerScript, args, {
    cwd,
    maxBuffer: 16 * 1024 * 1024,
    stdio: ["ignore", "pipe", "inherit"],
  });

  if (res.status !== 0) {
    log("::error::scripts/plan-test-lanes.sh failed; no test lane can run without its plan.");
    return { ok: false, unmapped: "0", planPath };
  }

  writeFileSync(planPath, res.stdout);
  setOutputs(parsePlanOutputs(res.stdout), githubOutput);

  const unmapped = extractUnmapped(res.stdout);
  if (unmapped !== "0") {
    log(
      `::warning::${unmapped} changed file(s) map to no suite; the plan runs the whole corpus of each one's language.`,
    );
    appendSummary(`affected-tests fallback: ${unmapped} unmapped file(s)\n`, githubStepSummary);
  }

  return { ok: true, unmapped, planPath };
}

export function main(): number {
  const runnerTemp = process.env.RUNNER_TEMP ?? "";
  if (!runnerTemp) {
    console.error("::error::RUNNER_TEMP is required");
    return 1;
  }
  const result = planTestLanes({
    diffBase: process.env.DIFF_BASE,
    runnerTemp,
    githubOutput: process.env.GITHUB_OUTPUT,
    githubStepSummary: process.env.GITHUB_STEP_SUMMARY,
  });
  return result.ok ? 0 : 1;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exit(main());
}
