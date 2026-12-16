import { appendFileSync, readFileSync } from "node:fs";
import process from "node:process";
import { fileURLToPath } from "node:url";

const DEPENDABOT_BOT_ID = 49699333; // magic-id: allow GitHub platform dependabot[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
const MELODIC_RELEASE_BOT_ID = 337859524; // magic-id: allow melodic-release[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)

const IGNORED_CONCLUSIONS = new Set(["skipped", "cancelled", "neutral"]);
const ALLOWED_WORKFLOW_RUN_EVENTS = new Set(["pull_request", "pull_request_target", "workflow_dispatch"]);
const SKIP = Object.freeze({ proceed: "false", "download-standards": "false" });

function isAllowedPrActor(event, pr) {
  const senderId = Number(event.sender?.id ?? 0);
  const authorId = Number(pr.user?.id ?? 0);
  if (senderId === DEPENDABOT_BOT_ID && authorId === DEPENDABOT_BOT_ID) {
    return true;
  }
  return (
    senderId === MELODIC_RELEASE_BOT_ID &&
    authorId === MELODIC_RELEASE_BOT_ID &&
    pr.user?.login === "melodic-release[bot]" &&
    String(pr.head?.ref ?? "").startsWith("release/")
  );
}

function isEligiblePrTarget(event, repository, repositoryId) {
  const pr = event?.pull_request;
  if (!pr || pr.draft) return false;
  if (pr.head?.repo?.full_name !== repository || String(pr.head?.repo?.id ?? "") !== String(repositoryId)) {
    return false;
  }
  if (event.action === "unlabeled" && event.label?.name !== "do-not-merge") return false;
  if ((pr.labels ?? []).some((label) => label?.name === "do-not-merge")) return false;
  return isAllowedPrActor(event, pr);
}

function isEligibleWorkflowRun(wr, repository) {
  if (!wr) return false;
  if (wr.repository?.full_name !== repository || wr.head_repository?.full_name !== repository) {
    return false;
  }
  if (IGNORED_CONCLUSIONS.has(String(wr.conclusion ?? ""))) return false;
  if (!ALLOWED_WORKFLOW_RUN_EVENTS.has(String(wr.event ?? ""))) return false;
  if (wr.name !== "PR Require Checks") return true;
  const isDependabotBranch = String(wr.head_branch ?? "").startsWith("dependabot");
  return (
    wr.event === "pull_request" &&
    (wr.conclusion === "failure" || (wr.conclusion === "success" && isDependabotBranch))
  );
}

function evaluateWorkflowRun(wr, repository) {
  if (!isEligibleWorkflowRun(wr, repository)) return { ...SKIP };
  const isDependabotBranch = String(wr.head_branch ?? "").startsWith("dependabot");
  const downloadStandards =
    (wr.path === ".github/workflows/pr-require-checks.yml" && wr.conclusion === "success") ||
    (wr.path === ".github/workflows/on-pull-request-review.yml" &&
      wr.conclusion === "success" &&
      isDependabotBranch);
  return {
    proceed: "true",
    "download-standards": downloadStandards ? "true" : "false",
  };
}

export function evaluateMergeTrigger({ eventName, ref, repository, repositoryId, event }) {
  if (eventName === "workflow_dispatch") {
    return ref === "refs/heads/main" ? { proceed: "true", "download-standards": "true" } : { ...SKIP };
  }
  if (eventName === "pull_request_target") {
    return isEligiblePrTarget(event, repository, repositoryId)
      ? { proceed: "true", "download-standards": "true" }
      : { ...SKIP };
  }
  if (eventName === "workflow_run") {
    return evaluateWorkflowRun(event?.workflow_run, repository);
  }
  return { ...SKIP };
}

export function main(env = process.env) {
  const event = env.GITHUB_EVENT_PATH ? JSON.parse(readFileSync(env.GITHUB_EVENT_PATH, "utf8")) : {};
  const result = evaluateMergeTrigger({
    eventName: env.GITHUB_EVENT_NAME ?? "",
    ref: env.GITHUB_REF ?? "",
    repository: env.GITHUB_REPOSITORY ?? "",
    repositoryId: env.GITHUB_REPOSITORY_ID ?? "",
    event,
  });
  if (env.GITHUB_OUTPUT) {
    appendFileSync(
      env.GITHUB_OUTPUT,
      `proceed=${result.proceed}\ndownload-standards=${result["download-standards"]}\n`,
    );
  }
  return result;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  main();
}
