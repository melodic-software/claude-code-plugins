import fs from "node:fs";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import {
  type EvalLegOptions,
  type EvalLegVerdict,
  OPTIONS_FILE_NAME,
  VERDICT_FILE_NAME,
  readJsonFile,
  writeGithubOutputs,
} from "./shared.ts";

const VERDICT_FAILED_FILE_NAME = "eval-verdict-failed";

export interface PrepareTelemetryEnv {
  readonly MODE?: string | undefined;
  readonly LEG?: string | undefined;
  readonly LANE?: string | undefined;
  readonly ARTIFACT_TAG?: string | undefined;
  readonly JOB_STATUS?: string | undefined;
  readonly EVAL_OUTCOME?: string | undefined;
  readonly FALLBACK_REASON?: string | undefined;
  readonly CLAUDE_CODE_EFFORT_LEVEL?: string | undefined;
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
  readonly effort: string;
  readonly suites: string;
  readonly outDir: string;
  readonly artifactTag: string;
}

function readFailureReasonFile(filePath: string): string {
  try {
    return fs.readFileSync(filePath, "utf8").trim();
  } catch {
    return "";
  }
}

function resolveOutcome(
  env: PrepareTelemetryEnv,
  judgeOutcome: string,
  verdictFailed: boolean,
): string {
  if (verdictFailed || env.JOB_STATUS === "failure") return "failure";
  if (judgeOutcome) return judgeOutcome;
  return env.EVAL_OUTCOME || "failure";
}

function resolveJudgeOutcome(
  env: PrepareTelemetryEnv,
  judgeOutcome: string,
  verdictFailed: boolean,
): string {
  if (verdictFailed || env.JOB_STATUS === "failure") return "failure";
  return judgeOutcome;
}

function formatHandoffFlag(verdict: EvalLegVerdict | null): string {
  if (!verdict) return "";
  return verdict.handoff ? "true" : "false";
}

function resolveCoreFields(
  env: PrepareTelemetryEnv,
  options: EvalLegOptions | null,
  verdict: EvalLegVerdict | null,
) {
  const mode = env.MODE || options?.mode || "";
  const leg = env.LEG || options?.leg || "";
  const isKeyLeg = leg === "key";
  const isSubLeg = leg === "subscription";
  const pass = options?.pass ?? "";
  const judgeOutcome = verdict?.outcome ?? "";
  const handoffReason = verdict?.handoffReason ?? "";
  return {
    mode,
    isKeyLeg,
    isSubLeg,
    pass,
    judgeOutcome,
    handoffReason,
    runnerTemp: env.RUNNER_TEMP || "/tmp",
  };
}

function resolveEffortField(
  env: PrepareTelemetryEnv,
  options: EvalLegOptions | null,
): string {
  const fromEnv = (env.CLAUDE_CODE_EFFORT_LEVEL ?? "").trim();
  if (fromEnv) return fromEnv;
  if (options?.eventName === "workflow_run") return "unset";
  return (options?.effort ?? "").trim() || "unset";
}

export function resolveTelemetryFields(params: {
  readonly env: PrepareTelemetryEnv;
  readonly options: EvalLegOptions | null;
  readonly verdict: EvalLegVerdict | null;
  readonly verdictFailureReason?: string | undefined;
}): PreparedTelemetry {
  const { env, options, verdict } = params;
  const verdictFailureReason = (params.verdictFailureReason ?? "").trim();
  const verdictFailed = verdictFailureReason.length > 0;
  const core = resolveCoreFields(env, options, verdict);
  const writeCreditMarker =
    core.isKeyLeg &&
    options?.creditMarker === "key-credit-stop-EVALS_CLAUDE_API_KEY" &&
    core.handoffReason === "credit-stop";
  const defaultJobId = core.isSubLeg ? "run-eval-subscription" : "run-eval";

  return {
    outcome: resolveOutcome(env, core.judgeOutcome, verdictFailed),
    judgeOutcome: resolveJudgeOutcome(env, core.judgeOutcome, verdictFailed),
    failureClass: verdict?.laneClass || verdictFailureReason || "",
    handoff: formatHandoffFlag(verdict),
    handoffReason: core.handoffReason,
    fallbackReason: core.isSubLeg ? (env.FALLBACK_REASON ?? "") : "",
    credential: core.isKeyLeg
      ? "EVALS_CLAUDE_API_KEY"
      : "EVALS_CLAUDE_CODE_OAUTH_TOKEN",
    writeCreditMarker,
    jobId: options?.jobId || defaultJobId,
    pass: core.pass,
    model: options?.model ?? "",
    effort: resolveEffortField(env, options),
    suites: verdict?.suites ?? "",
    outDir: path.join(core.runnerTemp, core.mode === "pass" ? "pass" : "eval-results"),
    artifactTag: env.ARTIFACT_TAG || core.pass || core.mode,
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
  const verdictFailureReason = env.RUNNER_TEMP
    ? readFailureReasonFile(path.join(env.RUNNER_TEMP, VERDICT_FAILED_FILE_NAME))
    : "";
  const meta = resolveTelemetryFields({
    env,
    options,
    verdict,
    verdictFailureReason,
  });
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
      effort: meta.effort,
      suites: meta.suites,
      "out-dir": meta.outDir,
      "artifact-tag": meta.artifactTag,
    },
    env.GITHUB_OUTPUT,
  );
  return meta;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  runPrepareTelemetry();
}
