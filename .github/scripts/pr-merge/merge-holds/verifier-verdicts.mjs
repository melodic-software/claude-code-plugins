import { isRepo } from "./github-syntax.mjs";

export const VERIFY_HOLD_STEP = "Require a pr-verify pass on this head";
export const VERIFY_STATES = Object.freeze(["error", "failure", "pending"]);
export const verifyMissingLine = (number, head) =>
  `#${number}: pr-verify has no verdict on ${head} yet; pr-verify judges this head when this run ends, and its verdict re-runs ci-status.`;
export const verifyNotPassedLine = (number, head, state) =>
  `#${number}: pr-verify's status on ${head} is ${state}; a pass at a new head, a re-judgment after a trusted person edits the body, or an approving review of this head by a person on the trusted-actor list lifts it, and ci-status re-runs then.`;
export function verifyState(combined, number) {
  const statuses = combined?.statuses;
  if (
    !Array.isArray(statuses) ||
    !Number.isSafeInteger(combined.total_count) ||
    combined.total_count > statuses.length
  ) {
    throw new Error("the combined status did not come back whole");
  }
  const status = statuses.find((entry) => entry?.context === "pr-verify");
  return String(status?.description ?? "").startsWith(`#${number}: `) ? String(status.state) : "";
}
export function verifyHold(combined, number, head) {
  const state = verifyState(combined, number);
  if (state === "success") return null;
  return state === "" ? verifyMissingLine(number, head) : verifyNotPassedLine(number, head, state);
}

export const VERIFY_PATH = ".github/workflows/pr-verify.yml";
const PASSES = Object.freeze(["pass", "pass-notes"]);

export function verdictHold(records, repo, branch = "main") {
  if (!Array.isArray(records) || !isRepo(repo)) {
    return "its pr-verify verdicts could not be read";
  }
  const pass = records.find(
    ({ verdict, runId, run } = {}) =>
      PASSES.includes(verdict) &&
      Number.isSafeInteger(runId) &&
      run?.id === runId &&
      run.path === VERIFY_PATH &&
      run.event === "workflow_run" &&
      run.head_branch === branch &&
      run.repository?.full_name === repo &&
      run.head_repository?.full_name === repo &&
      run.status === "completed" &&
      run.conclusion === "success",
  );
  return pass ? null : "pr-verify has not passed this head";
}

export const VERIFIER_TITLE = "pr-verify hold";

const PASS_REFUSALS = Object.freeze([
  "verify:missing",
  "verify:spec-changed",
  "verify:untrusted-spec",
]);

export function evidenceHold(report, head) {
  if (
    report === null ||
    typeof report !== "object" ||
    Array.isArray(report) ||
    report.head !== head ||
    !("refusal" in report) ||
    (report.refusal !== null && typeof report.refusal !== "string")
  ) {
    return "its pr-verify FAILs could not be read";
  }
  const { refusal, detail } = report;
  if (refusal === null || PASS_REFUSALS.includes(refusal)) {
    return null;
  }
  return `pr-verify's reader refuses this head (${refusal}${typeof detail === "string" && detail ? `: ${detail}` : ""})`;
}

export function passRefusalOf(evidence, head) {
  return evidence?.head === head && PASS_REFUSALS.includes(evidence.refusal)
    ? evidence.refusal
    : null;
}

export const STALE = "verify:spec-changed";
