import fs from "node:fs";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { runScript } from "../../scripts/lib/step-runtime.mjs";
import { writeGithubOutputs } from "../plugin-eval-leg/shared.ts";

export interface BuildCompareArmsEnv {
  readonly GITHUB_OUTPUT?: string | undefined;
  readonly BASE_DIR?: string | undefined;
}

export interface BuildCompareArmsResult {
  readonly exitCode: number;
  readonly notice?: string;
  readonly cannotStart?: string;
}

interface RefusalMapping {
  readonly status: number;
  readonly outputLine: string;
  readonly cannotStart: string;
  readonly notice: string;
}

const REFUSAL_MAPPINGS: readonly RefusalMapping[] = [
  {
    status: 3,
    outputLine: "refused=true",
    cannotStart: "compare-refused",
    notice:
      "::notice::cannot-start=compare-refused: compare mode refuses this pull request, so no arm runs",
  },
  {
    status: 4,
    outputLine: "refused=tool-not-granted",
    cannotStart: "compare-tool-not-granted",
    notice:
      "::notice::cannot-start=compare-tool-not-granted: every deterministic case in the plugin needs a tool compare mode does not grant, so no arm runs",
  },
  {
    status: 5,
    outputLine: "refused=selection-not-granted",
    cannotStart: "compare-selection-not-granted",
    notice:
      "::notice::cannot-start=compare-selection-not-granted: every selected case needs a tool compare mode does not grant, so no arm runs; the cases run in a default-branch suite after merge",
  },
];

function readOutputLines(outputPath: string | undefined): readonly string[] {
  if (!outputPath) return [];
  try {
    return fs.readFileSync(outputPath, "utf8").split(/\r?\n/u);
  } catch {
    return [];
  }
}

export function classifyCompareArmsOutcome(
  status: number,
  outputLines: readonly string[],
): BuildCompareArmsResult {
  const matched = REFUSAL_MAPPINGS.find(
    (entry) => entry.status === status && outputLines.includes(entry.outputLine),
  );
  if (matched) {
    return {
      exitCode: 0,
      notice: matched.notice,
      cannotStart: matched.cannotStart,
    };
  }
  return { exitCode: status };
}

export function runBuildCompareArms(
  env: BuildCompareArmsEnv = process.env,
  execCompareArms: (scriptPath: string) => number = (scriptPath) =>
    runScript(scriptPath, [], { stdio: "inherit" }).status,
): BuildCompareArmsResult {
  const baseDir = env.BASE_DIR || ".base";
  const scriptPath = path.join(baseDir, ".github/scripts/plugin-eval/compare-arms.sh");
  const status = execCompareArms(scriptPath);
  const outcome = classifyCompareArmsOutcome(status, readOutputLines(env.GITHUB_OUTPUT));
  if (outcome.cannotStart && env.GITHUB_OUTPUT) {
    writeGithubOutputs({ "cannot-start": outcome.cannotStart }, env.GITHUB_OUTPUT);
  }
  return outcome;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const result = runBuildCompareArms();
  if (result.notice) {
    process.stdout.write(`${result.notice}\n`);
  }
  process.exitCode = result.exitCode;
}
