import { appendFileSync } from "node:fs";
import process from "node:process";
import { fileURLToPath } from "node:url";

const GITHUB_ACTIONS_BOT_ID = "41898282"; // magic-id: allow GitHub platform github-actions[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)

const PR_CHECKS_WORKFLOW = "PR Require Checks";
const SILENT_REVERT_WORKFLOW = "Post Merge Detect Silent Revert";

export const ALLOWED_WORKFLOW_EVENTS = new Set([
  `${PR_CHECKS_WORKFLOW}:schedule`,
  `${PR_CHECKS_WORKFLOW}:workflow_dispatch`,
  `${SILENT_REVERT_WORKFLOW}:push`,
]);

export const RED_CONCLUSIONS = new Set([
  "failure",
  "timed_out",
  "startup_failure",
  "cancelled",
]);

const PR_CHECKS_CONCLUSIONS = "success failure timed_out startup_failure cancelled";
const SILENT_REVERT_CONCLUSIONS =
  "success failure timed_out startup_failure cancelled neutral skipped action_required";

const BASE_RESULT = Object.freeze({
  verify: "false",
  "run-demotion": "false",
  "run-close-cleared": "false",
  "trusted-path": "",
  "trusted-conclusions": "success",
  "trusted-events": "",
  "bot-sender-ids": GITHUB_ACTIONS_BOT_ID,
});

function evaluateDispatch(ref, closeCleared) {
  const onMain = ref === "refs/heads/main";
  const isClose = closeCleared === "true";
  return {
    ...BASE_RESULT,
    verify: "true",
    "run-demotion": onMain && !isClose ? "true" : "false",
    "run-close-cleared": onMain && isClose ? "true" : "false",
  };
}

function isAllowedWorkflowRun(workflowRun, repository) {
  const name = String(workflowRun.name ?? "");
  const runEvent = String(workflowRun.event ?? "");
  return (
    workflowRun.head_branch === "main" &&
    workflowRun.head_repository?.full_name === repository &&
    ALLOWED_WORKFLOW_EVENTS.has(`${name}:${runEvent}`)
  );
}

function evaluateWorkflowRun(workflowRun, repository) {
  if (!workflowRun || typeof workflowRun !== "object" || !isAllowedWorkflowRun(workflowRun, repository)) {
    return { ...BASE_RESULT };
  }
  const name = String(workflowRun.name ?? "");
  const runEvent = String(workflowRun.event ?? "");
  const conclusion = String(workflowRun.conclusion ?? "");
  const runAttempt = Number(workflowRun.run_attempt ?? 1);
  const isSilentRevert = name === SILENT_REVERT_WORKFLOW;
  const runDemotion =
    isSilentRevert ||
    RED_CONCLUSIONS.has(conclusion) ||
    (conclusion === "success" && runAttempt >= 2);
  const runCloseCleared = name === PR_CHECKS_WORKFLOW && runEvent === "schedule";

  return {
    ...BASE_RESULT,
    verify: "true",
    "run-demotion": runDemotion ? "true" : "false",
    "run-close-cleared": runCloseCleared ? "true" : "false",
    "trusted-path": isSilentRevert
      ? ".github/workflows/post-merge-detect-silent-revert.yml"
      : ".github/workflows/pr-require-checks.yml",
    "trusted-conclusions": isSilentRevert ? SILENT_REVERT_CONCLUSIONS : PR_CHECKS_CONCLUSIONS,
    "trusted-events": isSilentRevert ? "push" : "schedule workflow_dispatch",
  };
}

export function evaluateDemotionTrigger({
  eventName,
  ref,
  repository,
  closeCleared,
  workflowRun,
}) {
  if (eventName === "workflow_dispatch") {
    return evaluateDispatch(ref, closeCleared);
  }
  if (eventName === "workflow_run") {
    return evaluateWorkflowRun(workflowRun, repository);
  }
  return { ...BASE_RESULT };
}

export function main(env = process.env) {
  const raw = env.WORKFLOW_RUN_JSON?.trim() ?? "";
  const workflowRun = raw ? JSON.parse(raw) : null;
  const result = evaluateDemotionTrigger({
    eventName: env.EVENT_NAME ?? "",
    ref: env.GITHUB_REF ?? "",
    repository: env.REPOSITORY ?? "",
    closeCleared: env.CLOSE_CLEARED ?? "",
    workflowRun,
  });
  const lines = Object.entries(result).map(([key, value]) => `${key}=${value}`);
  if (env.GITHUB_OUTPUT) {
    appendFileSync(env.GITHUB_OUTPUT, `${lines.join("\n")}\n`);
  }
  return result;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  main();
}
