import { spawnSync } from "node:child_process";
import path from "node:path";
import process from "node:process";

import {
  isMainModule,
  parseKeyValueLines,
  setOutputs,
} from "../../scripts/lib/step-runtime.mjs";
import {
  type EvalLegVerdict,
  VERDICT_FILE_NAME,
  writeJsonFile,
} from "./shared.ts";

export interface JudgeLegEnv {
  readonly MODE?: string | undefined;
  readonly OUT?: string | undefined;
  readonly SUITES?: string | undefined;
  readonly LEG?: string | undefined;
  readonly FALLBACK_READY?: string | undefined;
  readonly LEG_RESULT?: string | undefined;
  readonly PROBE_HANDOFF?: string | undefined;
  readonly PROBE_REASON?: string | undefined;
  readonly PROBE_CLASS?: string | undefined;
  readonly RUNNER_TEMP?: string | undefined;
  readonly GITHUB_OUTPUT?: string | undefined;
  readonly BASE_DIR?: string | undefined;
}

export interface ClassifierRunResult {
  readonly status: number;
  readonly stdout: string;
}

export interface JudgeLegRunResult {
  readonly exitCode: number;
  readonly stdout: string;
  readonly verdict?: EvalLegVerdict;
}

export function buildResultsList(
  mode: string | undefined,
  outDir: string | undefined,
  suites: string | undefined,
): string {
  const out = outDir ?? "";
  if (mode === "pass") {
    return path.join(out, "results.json");
  }
  const lines: string[] = [];
  for (const rawLine of (suites ?? "").split(/\r?\n/u)) {
    const dir = rawLine.split("\t")[0] ?? "";
    if (!dir) continue;
    lines.push(path.join(out, path.basename(dir), "results.json"));
  }
  return lines.length > 0 ? `${lines.join("\n")}\n` : "";
}

function parseVerdictText(text: string, suites: string): EvalLegVerdict {
  const fields = parseKeyValueLines(text);
  return {
    handoff: fields.handoff === "true",
    handoffReason: fields["handoff-reason"] ?? "",
    laneClass: fields["lane-class"] ?? "",
    outcome: fields.outcome ?? "failure",
    suites,
  };
}

export function runJudgeLeg(
  env: JudgeLegEnv = process.env,
  runClassifier: (
    scriptPath: string,
    results: string,
  ) => ClassifierRunResult = (scriptPath, results) => {
    const proc = spawnSync(process.execPath, [scriptPath], {
      env: { ...process.env, ...env, RESULTS: results },
      encoding: "utf8",
    });
    return { status: proc.status ?? 1, stdout: proc.stdout ?? "" };
  },
): JudgeLegRunResult {
  const baseDir = env.BASE_DIR || ".base";
  const scriptPath = path.join(
    baseDir,
    ".github/scripts/plugin-eval/eval-handoff.mjs",
  );
  const results = buildResultsList(env.MODE, env.OUT, env.SUITES);
  const classified = runClassifier(scriptPath, results);
  if (classified.status !== 0) {
    const message =
      "::error::the handoff classifier failed, so this leg cannot tell its credential's stop from a case failure and stops\n";
    return { exitCode: 1, stdout: message };
  }

  let verdictText = classified.stdout.replace(/\n+$/u, "");
  if (env.PROBE_HANDOFF === "true") {
    verdictText = [
      "handoff=true",
      `handoff-reason=${env.PROBE_REASON ?? ""}`,
      `lane-class=${env.PROBE_CLASS ?? ""}`,
      "outcome=failure",
    ].join("\n");
  }

  const verdict = parseVerdictText(verdictText, env.SUITES ?? "");
  if (env.RUNNER_TEMP) {
    writeJsonFile(path.join(env.RUNNER_TEMP, VERDICT_FILE_NAME), verdict);
  }
  const outputBlock = `${verdictText}\n`;
  if (env.GITHUB_OUTPUT) {
    const entries = {
      ...parseKeyValueLines(verdictText),
      "leg-result": env.LEG_RESULT ?? "",
    };
    setOutputs(entries, env.GITHUB_OUTPUT);
  }
  return { exitCode: 0, stdout: outputBlock, verdict };
}

if (isMainModule(import.meta.url)) {
  const result = runJudgeLeg();
  if (result.stdout) {
    process.stdout.write(result.stdout);
  }
  process.exitCode = result.exitCode;
}
