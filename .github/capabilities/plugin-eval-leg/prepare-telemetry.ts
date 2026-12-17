import path from "node:path";
import process from "node:process";

import {
  type EvalLegOptions,
  type EvalLegVerdict,
  OPTIONS_FILE_NAME,
  VERDICT_FILE_NAME,
  readJsonFile,
  writeGithubOutputs,
} from "./shared.ts";

export interface PrepareTelemetryEnv {
  readonly MODE?: string | undefined;
  readonly LEG?: string | undefined;
  readonly LANE?: string | undefined;
  readonly ARTIFACT_TAG?: string | undefined;
  readonly JOB_STATUS?: string | undefined;
  readonly EVAL_OUTCOME?: string | undefined;
  readonly FALLBACK_REASON?: string | undefined;
  readonly RUNNER_TEMP?: string | undefined;
  readonly GITHUB_OUTPUT?: string | undefined;
}

export interface PreparedTelemetry {
  readonly outcome: string;
  readonly judgeOutcome: string;
  readonly failureClass: string;
  readonly handoff: string;
  readonly handoffReason: string;
  readonly fallbackReason: string;
  readonly credential: string;
  readonly writeCreditMarker: boolean;
  readonly jobId: string;
  readonly pass: string;
  readonly model: string;
  readonly suites: string;
  readonly outDir: string;
  readonly artifactTag: string;
}

export function resolveTelemetryFields(params: {
  readonly env: PrepareTelemetryEnv;
  readonly options: EvalLegOptions | null;
  readonly verdict: EvalLegVerdict | null;
}): PreparedTelemetry {
  const { env, options, verdict } = params;
  const mode = env.MODE || options?.mode || "";
  const leg = env.LEG || options?.leg || "";
  const runnerTemp = env.RUNNER_TEMP || "/tmp";
  const judgeOutcome = verdict?.outcome ?? "";
  const outcome =
    judgeOutcome ||
    (env.JOB_STATUS === "failure" ? "failure" : "") ||
    (env.EVAL_OUTCOME ?? "") ||
    "failure";
  const defaultJobId = leg === "subscription" ? "run-eval-subscription" : "run-eval";
  const pass = options?.pass ?? "";
  const artifactTag = env.ARTIFACT_TAG || pass || mode;
  const handoffReason = verdict?.handoffReason ?? "";
  const writeCreditMarker =
    leg === "key" &&
    (options?.creditMarker ?? "") === "key-credit-stop-EVALS_CLAUDE_API_KEY" &&
    handoffReason === "credit-stop";

  return {
    outcome,
    judgeOutcome,
    failureClass: verdict?.laneClass ?? "",
    handoff: verdict ? (verdict.handoff ? "true" : "false") : "",
    handoffReason,
    fallbackReason: leg === "subscription" ? (env.FALLBACK_REASON ?? "") : "",
    credential:
      leg === "key"
        ? "EVALS_CLAUDE_API_KEY"
        : "EVALS_CLAUDE_CODE_OAUTH_TOKEN",
    writeCreditMarker,
    jobId: options?.jobId || defaultJobId,
    pass,
    model: options?.model ?? "",
    suites: verdict?.suites ?? "",
    outDir:
      mode === "pass"
        ? path.join(runnerTemp, "pass")
        : path.join(runnerTemp, "eval-results"),
    artifactTag,
  };
}

export function runPrepareTelemetry(
  env: PrepareTelemetryEnv = process.env,
): PreparedTelemetry {
  const options = env.RUNNER_TEMP
    ? readJsonFile<EvalLegOptions>(path.join(env.RUNNER_TEMP, OPTIONS_FILE_NAME))
    : null;
  const verdict = env.RUNNER_TEMP
    ? readJsonFile<EvalLegVerdict>(path.join(env.RUNNER_TEMP, VERDICT_FILE_NAME))
    : null;
  const meta = resolveTelemetryFields({ env, options, verdict });
  writeGithubOutputs(
    {
      outcome: meta.outcome,
      "judge-outcome": meta.judgeOutcome,
      "failure-class": meta.failureClass,
      handoff: meta.handoff,
      "handoff-reason": meta.handoffReason,
      "fallback-reason": meta.fallbackReason,
      credential: meta.credential,
      "write-credit-marker": meta.writeCreditMarker ? "true" : "false",
      "job-id": meta.jobId,
      pass: meta.pass,
      model: meta.model,
      suites: meta.suites,
      "out-dir": meta.outDir,
      "artifact-tag": meta.artifactTag,
    },
    env.GITHUB_OUTPUT,
  );
  return meta;
}

if (process.argv[1]?.endsWith("prepare-telemetry.ts")) {
  runPrepareTelemetry();
}
