import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import {
  type EvalLegOptions,
  OPTIONS_FILE_NAME,
  readJsonFile,
  writeGithubOutputs,
} from "./shared.ts";

export interface PlanFinalizationEnv {
  readonly MODE?: string | undefined;
  readonly EVENT_NAME?: string | undefined;
  readonly JUDGE_HANDOFF?: string | undefined;
  readonly STAGE_GO?: string | undefined;
  readonly RUNNER_TEMP?: string | undefined;
  readonly GITHUB_OUTPUT?: string | undefined;
}

export interface FinalizationPlan {
  readonly pass: string;
  readonly jobId: string;
  readonly plugin: string;
  readonly advisory: boolean;
  readonly runs: string;
  readonly dispatched: boolean;
  readonly redactFlag: string;
  readonly suiteNotHandedOff: boolean;
  readonly suiteDispatchReady: boolean;
  readonly scoreCalibration: boolean;
  readonly printBashErrors: boolean;
  readonly printBashCommands: boolean;
}

export function buildFinalizationPlan(
  env: PlanFinalizationEnv,
  options: EvalLegOptions | null,
): FinalizationPlan {
  const mode = env.MODE || options?.mode || "";
  const eventName = env.EVENT_NAME || options?.eventName || "";
  const isDispatch = eventName === "workflow_dispatch";
  const isWorkflowRun = eventName === "workflow_run";
  const suiteNotHandedOff =
    mode === "suite" &&
    env.STAGE_GO === "true" &&
    env.JUDGE_HANDOFF !== "true";
  const suiteDispatchReady = suiteNotHandedOff && isDispatch;

  return {
    pass: options?.pass ?? "",
    jobId: options?.jobId ?? "run-eval",
    plugin: options?.plugin ?? "",
    advisory: Boolean(options?.advisory),
    runs: options?.runs ?? "1",
    dispatched: isDispatch,
    redactFlag: isWorkflowRun ? "--redact" : "",
    suiteNotHandedOff,
    suiteDispatchReady,
    scoreCalibration: suiteDispatchReady && Boolean(options?.calibrate),
    printBashErrors: suiteDispatchReady && Boolean(options?.debugErrors),
    printBashCommands: suiteDispatchReady && Boolean(options?.debugCommands),
  };
}

export function runPlanFinalization(
  env: PlanFinalizationEnv = process.env,
): FinalizationPlan {
  const options = env.RUNNER_TEMP
    ? readJsonFile<EvalLegOptions>(path.join(env.RUNNER_TEMP, OPTIONS_FILE_NAME))
    : null;
  const plan = buildFinalizationPlan(env, options);
  writeGithubOutputs(
    {
      pass: plan.pass,
      "job-id": plan.jobId,
      plugin: plan.plugin,
      advisory: plan.advisory ? "true" : "false",
      runs: plan.runs,
      dispatched: plan.dispatched ? "true" : "false",
      "redact-flag": plan.redactFlag,
      "suite-not-handed-off": plan.suiteNotHandedOff ? "true" : "false",
      "suite-dispatch-ready": plan.suiteDispatchReady ? "true" : "false",
      "score-calibration": plan.scoreCalibration ? "true" : "false",
      "print-bash-errors": plan.printBashErrors ? "true" : "false",
      "print-bash-commands": plan.printBashCommands ? "true" : "false",
    },
    env.GITHUB_OUTPUT,
  );
  return plan;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  runPlanFinalization();
}
