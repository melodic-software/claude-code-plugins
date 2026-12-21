import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import {
  type EvalLegOptions,
  OPTIONS_FILE_NAME,
  parseBoolFlag,
  writeGithubOutputs,
  writeJsonFile,
} from "./shared.ts";

export interface ResolveOptionsEnv {
  readonly OPTIONS_JSON?: string | undefined;
  readonly LEG_OPTIONS_JSON?: string | undefined;
  readonly RUNNER_TEMP?: string | undefined;
  readonly GITHUB_OUTPUT?: string | undefined;
  readonly MODE?: string | undefined;
  readonly LEG?: string | undefined;
  readonly JOB_ID?: string | undefined;
  readonly LANE?: string | undefined;
  readonly LANE_BLOCK?: string | undefined;
  readonly EVENT_NAME?: string | undefined;
  readonly PR_BASE_SHA?: string | undefined;
  readonly PR_HEAD_SHA?: string | undefined;
  readonly CREDIT_NEXT_LEG?: string | undefined;
  readonly CREDIT_NEXT_REASON?: string | undefined;
  readonly CREDIT_MARKER?: string | undefined;
  readonly PREV_REASON?: string | undefined;
  readonly ALLOW_SUBSCRIPTION?: string | undefined;
  readonly TARGET?: string | undefined;
  readonly PLUGIN?: string | undefined;
  readonly PASS?: string | undefined;
  readonly CASE?: string | undefined;
  readonly CASES?: string | undefined;
  readonly TAGS?: string | undefined;
  readonly RUNS?: string | undefined;
  readonly MAX_COST_USD?: string | undefined;
  readonly DETERMINISTIC_ONLY?: string | undefined;
  readonly ALLOW_TOOLS?: string | undefined;
  readonly ALLOW_REAL_SERVERS?: string | undefined;
  readonly DEBUG_ERRORS?: string | undefined;
  readonly DEBUG_COMMANDS?: string | undefined;
  readonly ENV_SCRUB?: string | undefined;
  readonly MODEL?: string | undefined;
  readonly EFFORT?: string | undefined;
  readonly JUDGE_MODEL?: string | undefined;
  readonly CALIBRATE?: string | undefined;
  readonly ADVISORY?: string | undefined;
  readonly ABLATION?: string | undefined;
  readonly PROBES?: string | undefined;
  readonly EDIT_ARTIFACT_ID?: string | undefined;
  readonly EDIT_SHA256?: string | undefined;
}

export function parseOptionsObject(
  raw: string | undefined,
): Readonly<Record<string, unknown>> {
  const trimmed = (raw ?? "").trim();
  if (!trimmed) return {};
  let parsed: unknown;
  try {
    parsed = JSON.parse(trimmed);
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    throw new Error(`options-json is not valid JSON: ${message}`);
  }
  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
    throw new Error("options-json must be a JSON object");
  }
  return parsed as Readonly<Record<string, unknown>>;
}

function readStringOption(
  overrides: Readonly<Record<string, unknown>>,
  key: string,
  legacy: string | undefined,
  fallback = "",
): string {
  if (Object.hasOwn(overrides, key)) {
    const value = overrides[key];
    if (value !== undefined && value !== null) {
      return String(value);
    }
  }
  return legacy ?? fallback;
}

function readNumberStringOption(
  overrides: Readonly<Record<string, unknown>>,
  key: string,
  legacy: string | undefined,
  fallback: string,
): string {
  const candidate = readStringOption(overrides, key, legacy, "").trim();
  return candidate || fallback;
}

function readBoolOption(
  overrides: Readonly<Record<string, unknown>>,
  key: string,
  legacy: string | undefined,
  fallback: boolean,
): boolean {
  if (Object.hasOwn(overrides, key)) {
    const value = overrides[key];
    if (value !== undefined && value !== null) {
      return parseBoolFlag(value, fallback);
    }
  }
  return parseBoolFlag(legacy, fallback);
}

export function resolveLegOptions(env: ResolveOptionsEnv): EvalLegOptions {
  const overrides: Readonly<Record<string, unknown>> = {
    ...parseOptionsObject(env.OPTIONS_JSON),
    ...parseOptionsObject(env.LEG_OPTIONS_JSON),
  };
  const mode = readStringOption(overrides, "mode", env.MODE);
  const leg = readStringOption(overrides, "leg", env.LEG);
  const defaultJobId = leg === "subscription" ? "run-eval-subscription" : "run-eval";
  const jobId = readStringOption(overrides, "job-id", env.JOB_ID) || defaultJobId;

  return {
    mode,
    leg,
    jobId,
    lane: readStringOption(overrides, "lane", env.LANE),
    laneBlock: readStringOption(overrides, "lane-block", env.LANE_BLOCK),
    eventName: readStringOption(overrides, "event-name", env.EVENT_NAME),
    prBaseSha: readStringOption(overrides, "pr-base-sha", env.PR_BASE_SHA),
    prHeadSha: readStringOption(overrides, "pr-head-sha", env.PR_HEAD_SHA),
    creditNextLeg: readStringOption(overrides, "credit-next-leg", env.CREDIT_NEXT_LEG),
    creditNextReason: readStringOption(
      overrides,
      "credit-next-reason",
      env.CREDIT_NEXT_REASON,
    ),
    creditMarker: readStringOption(overrides, "credit-marker", env.CREDIT_MARKER),
    prevReason: readStringOption(overrides, "prev-reason", env.PREV_REASON),
    allowSubscription: readBoolOption(
      overrides,
      "allow-subscription",
      env.ALLOW_SUBSCRIPTION,
      false,
    ),
    target: readStringOption(overrides, "target", env.TARGET),
    plugin: readStringOption(overrides, "plugin", env.PLUGIN),
    pass: readStringOption(overrides, "pass", env.PASS),
    caseGlob: readStringOption(overrides, "case", env.CASE),
    cases: readStringOption(overrides, "cases", env.CASES),
    tags: readStringOption(overrides, "tags", env.TAGS),
    runs: readNumberStringOption(overrides, "runs", env.RUNS, "1"),
    maxCostUsd: readNumberStringOption(
      overrides,
      "max-cost-usd",
      env.MAX_COST_USD,
      "5",
    ),
    deterministicOnly: readBoolOption(
      overrides,
      "deterministic-only",
      env.DETERMINISTIC_ONLY,
      false,
    ),
    allowTools: readStringOption(overrides, "allow-tools", env.ALLOW_TOOLS),
    allowRealServers: readBoolOption(
      overrides,
      "allow-real-servers",
      env.ALLOW_REAL_SERVERS,
      false,
    ),
    debugErrors: readBoolOption(overrides, "debug-errors", env.DEBUG_ERRORS, false),
    debugCommands: readBoolOption(
      overrides,
      "debug-commands",
      env.DEBUG_COMMANDS,
      false,
    ),
    envScrub: readBoolOption(overrides, "env-scrub", env.ENV_SCRUB, true),
    model: readStringOption(overrides, "model", env.MODEL),
    effort: readStringOption(overrides, "effort", env.EFFORT),
    judgeModel: readStringOption(overrides, "judge-model", env.JUDGE_MODEL),
    calibrate: readBoolOption(overrides, "calibrate", env.CALIBRATE, false),
    advisory: readBoolOption(overrides, "advisory", env.ADVISORY, false),
    ablation: readStringOption(overrides, "ablation", env.ABLATION),
    probes: readBoolOption(overrides, "probes", env.PROBES, false),
    editArtifactId: readStringOption(
      overrides,
      "edit-artifact-id",
      env.EDIT_ARTIFACT_ID,
    ),
    editSha256: readStringOption(overrides, "edit-sha256", env.EDIT_SHA256),
  };
}

function flagString(value: boolean): string {
  return value ? "true" : "false";
}

export function buildOptionOutputs(
  options: EvalLegOptions,
): Readonly<Record<string, string>> {
  const isDispatch = options.eventName === "workflow_dispatch";
  const isWorkflowRun = options.eventName === "workflow_run";
  const envScrubFlag = isWorkflowRun || options.envScrub ? "1" : "0";
  const effectiveCalibrate = isDispatch && options.calibrate;
  const effectiveProbes =
    options.mode === "pass" ? options.probes : isDispatch && options.probes;

  return {
    "job-id": options.jobId,
    "event-name": options.eventName,
    "pr-base-sha": options.prBaseSha,
    "pr-head-sha": options.prHeadSha,
    "credit-next-leg": options.creditNextLeg,
    "credit-next-reason": options.creditNextReason,
    "credit-marker": options.creditMarker,
    "prev-reason": options.prevReason,
    "allow-subscription": flagString(options.allowSubscription),
    target: options.target,
    plugin: options.plugin,
    pass: options.pass,
    case: options.caseGlob,
    cases: options.cases,
    tags: options.tags,
    runs: options.runs,
    "max-cost-usd": options.maxCostUsd,
    "deterministic-only": flagString(options.deterministicOnly),
    "allow-tools": options.allowTools,
    "allow-real-servers": flagString(options.allowRealServers),
    "debug-errors": flagString(options.debugErrors),
    "debug-commands": flagString(options.debugCommands),
    "env-scrub": flagString(options.envScrub),
    "env-scrub-flag": envScrubFlag,
    model: options.model,
    effort: options.effort,
    "judge-model": options.judgeModel,
    calibrate: flagString(options.calibrate),
    "effective-calibrate": flagString(effectiveCalibrate),
    advisory: flagString(options.advisory),
    ablation: options.ablation,
    probes: flagString(options.probes),
    "effective-probes": flagString(effectiveProbes),
    "edit-artifact-id": options.editArtifactId,
    "edit-sha256": options.editSha256,
    "stage-root": isWorkflowRun ? ".head" : ".base",
    "effective-deterministic": flagString(isWorkflowRun || options.deterministicOnly),
    "run-stage-hooks": flagString(!isWorkflowRun),
    "artifact-tag": options.pass || options.mode,
  };
}

export function runResolveOptions(
  env: ResolveOptionsEnv = process.env,
): EvalLegOptions {
  const options = resolveLegOptions(env);
  if (env.RUNNER_TEMP) {
    writeJsonFile(path.join(env.RUNNER_TEMP, OPTIONS_FILE_NAME), options);
  }
  writeGithubOutputs(buildOptionOutputs(options), env.GITHUB_OUTPUT);
  return options;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  try {
    runResolveOptions();
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    process.stdout.write(`::error::${message}\n`);
    process.exitCode = 1;
  }
}
