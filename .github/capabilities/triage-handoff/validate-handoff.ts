import process from "node:process";
import { pathToFileURL } from "node:url";

import { setOutputs } from "../../scripts/lib/step-runtime.mjs";

export interface TriageHandoffEnv {
  readonly EVENT_NAME?: string | undefined;
  readonly EXPECTED_LABEL?: string | undefined;
  readonly EXPECTED_LABELS?: string | undefined;
  readonly INPUT_ISSUE?: string | undefined;
  readonly INPUT_LABEL?: string | undefined;
  readonly HANDOFF_OK?: string | undefined;
  readonly HANDOFF_ISSUE?: string | undefined;
  readonly HANDOFF_LABEL?: string | undefined;
  readonly HANDOFF_TRACE?: string | undefined;
  readonly GATE_TRACE?: string | undefined;
  readonly GITHUB_OUTPUT?: string | undefined;
}

export type TriageHandoffDecision =
  | { readonly shouldInvoke: false }
  | {
      readonly shouldInvoke: true;
      readonly issueNumber: string;
      readonly commandLabel: string;
      readonly traceparent: string;
    };

const POSITIVE_INT_RE = /^[1-9][0-9]*$/u;

function parseExpectedLabels(env: TriageHandoffEnv): string[] {
  return (env.EXPECTED_LABELS || env.EXPECTED_LABEL || "")
    .split(",")
    .map((entry) => entry.trim())
    .filter((entry) => entry.length > 0);
}

export function resolveTriageHandoff(
  env: TriageHandoffEnv,
): TriageHandoffDecision {
  const expectedLabels = parseExpectedLabels(env);
  const gateTrace = (env.GATE_TRACE || "").trim();

  if (env.EVENT_NAME === "workflow_run") {
    const issue = (env.HANDOFF_ISSUE || "").trim();
    const label = (env.HANDOFF_LABEL || "").trim();
    if (
      env.HANDOFF_OK !== "true" ||
      !expectedLabels.includes(label) ||
      !POSITIVE_INT_RE.test(issue)
    ) {
      return { shouldInvoke: false };
    }
    return {
      shouldInvoke: true,
      issueNumber: issue,
      commandLabel: label,
      traceparent: (env.HANDOFF_TRACE || "").trim() || gateTrace,
    };
  }

  const inputIssue = (env.INPUT_ISSUE || "").trim();
  const inputLabel = (env.INPUT_LABEL || "").trim() || expectedLabels[0] || "";
  if (
    !POSITIVE_INT_RE.test(inputIssue) ||
    (expectedLabels.length > 0 && !expectedLabels.includes(inputLabel))
  ) {
    return { shouldInvoke: false };
  }
  return {
    shouldInvoke: true,
    issueNumber: inputIssue,
    commandLabel: inputLabel,
    traceparent: gateTrace,
  };
}

export function emitTriageHandoffOutputs(
  env: TriageHandoffEnv = process.env,
): TriageHandoffDecision {
  const decision = resolveTriageHandoff(env);
  const outputs: Record<string, string> = {
    "should-invoke": decision.shouldInvoke ? "true" : "false",
  };
  if (decision.shouldInvoke) {
    outputs["issue-number"] = decision.issueNumber;
    outputs["command-label"] = decision.commandLabel;
    outputs.traceparent = decision.traceparent;
  }
  const payload = setOutputs(outputs, env.GITHUB_OUTPUT);
  if (!env.GITHUB_OUTPUT) {
    process.stdout.write(payload);
  }
  return decision;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  emitTriageHandoffOutputs();
}
