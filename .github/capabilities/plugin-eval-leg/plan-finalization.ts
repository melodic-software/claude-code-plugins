import process from "node:process";
import { pathToFileURL } from "node:url";

import {
  type EvalLegOptions,
  readLegOptions,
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
  const options = readLegOptions(env.RUNNER_TEMP);
  const plan = buildFinalizationPlan(env, options);
  writeGithubOutputs(
    {
      pass: plan.pass,
      "job-id": plan.jobId,
      plugin: plan.plugin,
      advisory: plan.advisory,
      runs: plan.runs,
      dispatched: plan.dispatched,
      "redact-flag": plan.redactFlag,
      "suite-not-handed-off": plan.suiteNotHandedOff,
      "suite-dispatch-ready": plan.suiteDispatchReady,
      "score-calibration": plan.scoreCalibration,
      "print-bash-errors": plan.printBashErrors,
      "print-bash-commands": plan.printBashCommands,
    },
    env.GITHUB_OUTPUT,
  );
  return plan;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  runPlanFinalization();
}
