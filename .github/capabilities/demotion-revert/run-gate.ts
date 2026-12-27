export type DemotionSignal = "schedule" | "dispatch" | "canary";
export type RecordSignal = DemotionSignal | "revert";
export type RecordKind = "babysit-merge-demotion" | "post-merge-failure";

export const SHA40_PATTERN = /^[0-9a-f]{40}$/u;
export const POSITIVE_INT_PATTERN = /^[1-9][0-9]*$/u;
const NON_NEGATIVE_INT_PATTERN = /^[0-9]+$/u;
export const BOT_LOGIN_PATTERN = /^[A-Za-z0-9]+(-[A-Za-z0-9]+)*\[bot\]$/u;
export const IDENTITY_LOGIN_PATTERN = /^[A-Za-z0-9-]+(\[bot\])?$/u;

export const ACTIONS_BOT_LOGIN = "github-actions[bot]";
const DEFAULT_HUMAN_POLLS = 20;
const DEFAULT_BOT_POLLS = 40;
const MAX_BOT_POLLS = 60;

export interface RunGateInput {
  readonly workflow: string;
  readonly event: string;
  readonly conclusion: string;
  readonly attempt: string;
  readonly branch: string;
  readonly repo: string;
  readonly targetRepo: string;
  readonly sha: string;
  readonly eventName: string;
}

type RunGateIgnoreReason =
  "not-post-merge-signal" | "conclusion-not-actionable" | "passed-attempt-1" | "not-main-branch";

type RunGateErrorReason = "invalid-sha" | "invalid-attempt";

export type RunGateDecision =
  | {
      readonly outcome: "ignore";
      readonly reason: RunGateIgnoreReason;
      readonly message: string;
      readonly exitCode: 0;
    }
  | {
      readonly outcome: "error";
      readonly reason: RunGateErrorReason;
      readonly message: string;
      readonly exitCode: 1;
    }
  | {
      readonly outcome: "proceed";
      readonly signal: DemotionSignal;
      readonly passed: boolean;
      readonly quiet: boolean;
      readonly attempt: number;
      readonly checkCancelledZeroJobs: boolean;
    };

export interface CancelledRunCheckResult {
  readonly skip: boolean;
  readonly message?: string | undefined;
}

export interface RerunPollPolicy {
  readonly shouldPoll: boolean;
  readonly triggerRerun: boolean;
  readonly polls: number;
}

export type RerunPollDecision =
  | { readonly action: "passed"; readonly attempt: number; readonly message: string }
  | { readonly action: "failed-rerun"; readonly attempt: number }
  | { readonly action: "keep-polling" };

function resolveSignal(workflow: string, event: string): DemotionSignal | null {
  switch (`${workflow}:${event}`) {
    case "PR Require Checks:schedule":
      return "schedule";
    case "PR Require Checks:workflow_dispatch":
      return "dispatch";
    case "Post Merge Detect Silent Revert:push":
      return "canary";
    default:
      return null;
  }
}

type ConclusionEvaluation =
  | { readonly ignore: true; readonly reason: RunGateIgnoreReason; readonly message: string }
  | { readonly ignore: false; readonly passed: boolean; readonly quiet: boolean };

function evaluateConclusion(signal: DemotionSignal, input: RunGateInput): ConclusionEvaluation {
  switch (input.conclusion) {
    case "failure":
    case "timed_out":
    case "startup_failure":
    case "cancelled":
      return { ignore: false, passed: false, quiet: false };
    case "action_required":
      if (signal === "canary") return { ignore: false, passed: false, quiet: true };
      if (input.eventName !== "workflow_dispatch") {
        return {
          ignore: true,
          reason: "conclusion-not-actionable",
          message: `${input.workflow} concluded ${input.conclusion}: nothing to file`,
        };
      }
      return { ignore: false, passed: false, quiet: false };
    case "success":
      if (NON_NEGATIVE_INT_PATTERN.test(input.attempt) && Number(input.attempt) >= 2) {
        return { ignore: false, passed: true, quiet: false };
      }
      if (signal === "canary") return { ignore: false, passed: false, quiet: true };
      return {
        ignore: true,
        reason: "passed-attempt-1",
        message: `${input.workflow} passed on attempt ${input.attempt}: nothing to file`,
      };
    default:
      if (signal === "canary") return { ignore: false, passed: false, quiet: true };
      return {
        ignore: true,
        reason: "conclusion-not-actionable",
        message: `${input.workflow} concluded ${input.conclusion}: nothing to file`,
      };
  }
}

export function evaluateRunGate(input: RunGateInput): RunGateDecision {
  const signal = resolveSignal(input.workflow, input.event);
  if (signal === null) {
    return {
      outcome: "ignore",
      reason: "not-post-merge-signal",
      message: `${input.workflow} on ${input.event} is not a post-merge signal`,
      exitCode: 0,
    };
  }

  const conclusion = evaluateConclusion(signal, input);
  if (conclusion.ignore) {
    return {
      outcome: "ignore",
      reason: conclusion.reason,
      message: conclusion.message,
      exitCode: 0,
    };
  }

  if (input.branch !== "main" || input.repo !== input.targetRepo) {
    return {
      outcome: "ignore",
      reason: "not-main-branch",
      message: "the run is not on this repository's main branch",
      exitCode: 0,
    };
  }
  if (!SHA40_PATTERN.test(input.sha)) {
    return {
      outcome: "error",
      reason: "invalid-sha",
      message: `::error::head SHA '${input.sha}' is not a full commit SHA`,
      exitCode: 1,
    };
  }
  if (!POSITIVE_INT_PATTERN.test(input.attempt)) {
    return {
      outcome: "error",
      reason: "invalid-attempt",
      message: `::error::run attempt '${input.attempt}' is not a positive integer`,
      exitCode: 1,
    };
  }

  return {
    outcome: "proceed",
    signal,
    passed: conclusion.passed,
    quiet: conclusion.quiet,
    attempt: Number(input.attempt),
    checkCancelledZeroJobs: input.conclusion === "cancelled" && signal !== "canary",
  };
}

export function shouldSkipCancelledRun(
  jobCount: number | null,
  workflow: string,
): CancelledRunCheckResult {
  if (jobCount === 0) {
    return {
      skip: true,
      message: `${workflow} was cancelled before any job started (a newer dispatch replaced it): nothing to file`,
    };
  }
  return { skip: false };
}

export function resolveConfirmWaitPolls(
  attempt: number,
  triggeringActor: string,
  eventName: string,
  configuredMinutes?: number | null,
): RerunPollPolicy {
  if (
    attempt !== 1 ||
    (triggeringActor === ACTIONS_BOT_LOGIN && eventName !== "workflow_dispatch")
  ) {
    return { shouldPoll: false, triggerRerun: false, polls: 0 };
  }
  if (triggeringActor === ACTIONS_BOT_LOGIN) {
    const valid =
      typeof configuredMinutes === "number" &&
      Number.isInteger(configuredMinutes) &&
      configuredMinutes >= 1;
    const polls = valid ? Math.min(configuredMinutes, MAX_BOT_POLLS) : DEFAULT_BOT_POLLS;
    return { shouldPoll: true, triggerRerun: false, polls };
  }
  return { shouldPoll: true, triggerRerun: true, polls: DEFAULT_HUMAN_POLLS };
}

export function evaluateRerunPoll(
  attempt: number | null,
  status: string,
  conclusion: string,
): RerunPollDecision {
  if (
    typeof attempt === "number" &&
    Number.isInteger(attempt) &&
    attempt >= 2 &&
    status === "completed"
  ) {
    if (conclusion === "success") {
      return {
        action: "passed",
        attempt,
        message: `attempt ${attempt}, the re-run of the failed jobs, passed: nothing to file`,
      };
    }
    return { action: "failed-rerun", attempt };
  }
  return { action: "keep-polling" };
}
