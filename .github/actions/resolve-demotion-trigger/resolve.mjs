import { appendFileSync } from "node:fs";
import process from "node:process";
import { fileURLToPath } from "node:url";

const GITHUB_ACTIONS_BOT_ID = "41898282"; // magic-id: allow GitHub platform github-actions[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)

const PR_CHECKS_WORKFLOW = "PR Require Checks";
const SILENT_REVERT_WORKFLOW = "Post Merge Detect Silent Revert";

const ALLOWED_WORKFLOW_EVENTS = new Set([
  `${PR_CHECKS_WORKFLOW}:schedule`,
  `${PR_CHECKS_WORKFLOW}:workflow_dispatch`,
  `${SILENT_REVERT_WORKFLOW}:push`,
]);

const RED_CONCLUSIONS = new Set([
  "failure",
  "timed_out",
  "startup_failure",
  "cancelled",
]);

const PR_CHECKS_CONCLUSIONS = "success failure timed_out startup_failure cancelled";
const SILENT_REVERT_CONCLUSIONS =
  "success failure timed_out startup_failure cancelled neutral skipped action_required";

export function evaluateDemotionTrigger({
  eventName,
  ref,
  repository,
  closeCleared,
  workflowRun,
}) {
  const base = {
    verify: "false",
    "run-demotion": "false",
    "run-close-cleared": "false",
    "trusted-path": "",
    "trusted-conclusions": "success",
    "trusted-events": "",
    "bot-sender-ids": GITHUB_ACTIONS_BOT_ID,
  };

  if (eventName === "workflow_dispatch") {
    const onMain = ref === "refs/heads/main";
    const isClose = closeCleared === "true";
    return {
      ...base,
      verify: "true",
      "run-demotion": onMain && !isClose ? "true" : "false",
      "run-close-cleared": onMain && isClose ? "true" : "false",
    };
  }

  if (eventName !== "workflow_run" || !workflowRun || typeof workflowRun !== "object") {
    return base;
  }

  const name = String(workflowRun.name ?? "");
  const runEvent = String(workflowRun.event ?? "");
  const headBranch = String(workflowRun.head_branch ?? "");
  const headRepo = String(workflowRun.head_repository?.full_name ?? "");
  const conclusion = String(workflowRun.conclusion ?? "");
  const runAttempt = Number(workflowRun.run_attempt ?? 1);

  if (
    headBranch !== "main" ||
    headRepo !== repository ||
    !ALLOWED_WORKFLOW_EVENTS.has(`${name}:${runEvent}`)
  ) {
    return base;
  }

  const isSilentRevert = name === SILENT_REVERT_WORKFLOW;
  const runDemotion =
    isSilentRevert ||
    RED_CONCLUSIONS.has(conclusion) ||
    (conclusion === "success" && runAttempt >= 2);
  const runCloseCleared = name === PR_CHECKS_WORKFLOW && runEvent === "schedule";

  return {
    ...base,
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

export function main(env = process.env) {
  let workflowRun = null;
  if (env.WORKFLOW_RUN_JSON && env.WORKFLOW_RUN_JSON.trim() !== "") {
    workflowRun = JSON.parse(env.WORKFLOW_RUN_JSON);
  }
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
