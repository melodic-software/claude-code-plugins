import { appendFileSync, existsSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import process from "node:process";
import { fileURLToPath, pathToFileURL } from "node:url";

function findRepoRoot(startUrl) {
  let dir = dirname(fileURLToPath(startUrl));
  while (true) {
    if (existsSync(join(dir, "lib", "yaml-subset.mjs")) || existsSync(join(dir, ".git"))) {
      return dir;
    }
    const parent = dirname(dir);
    if (parent === dir) {
      throw new Error(`Could not locate repository root from ${startUrl}`);
    }
    dir = parent;
  }
}

const { parse: parseYamlSubset } = await import(
  pathToFileURL(join(findRepoRoot(import.meta.url), "lib", "yaml-subset.mjs")).href
);

const DEPENDABOT_BOT_ID = 49699333; // magic-id: allow GitHub platform dependabot[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)

const IGNORED_CONCLUSIONS = new Set(["skipped", "cancelled", "neutral"]);
const ALLOWED_WORKFLOW_RUN_EVENTS = new Set(["pull_request", "pull_request_target", "workflow_dispatch"]);
const SKIP = Object.freeze({ proceed: "false", "download-standards": "false" });

export function loadSelfMergingAppIds(configFile) {
  const ids = new Set();
  if (!configFile || !existsSync(configFile)) {
    return ids;
  }
  const parsed = parseYamlSubset(readFileSync(configFile, "utf8"));
  const apps = parsed?.adoption?.["self-merging-apps"];
  if (!Array.isArray(apps)) {
    return ids;
  }
  for (const id of apps) {
    if (typeof id === "number" && Number.isSafeInteger(id) && id >= 1) {
      ids.add(id);
    }
  }
  return ids;
}

function isAllowedPrActor(event, pr, selfMergingAppIds) {
  const senderId = Number(event.sender?.id ?? 0);
  const authorId = Number(pr.user?.id ?? 0);
  if (selfMergingAppIds.has(senderId) || selfMergingAppIds.has(authorId)) {
    return false;
  }
  return senderId === DEPENDABOT_BOT_ID && authorId === DEPENDABOT_BOT_ID;
}

function isEligiblePrTarget(event, repository, repositoryId, selfMergingAppIds) {
  const pr = event?.pull_request;
  if (!pr || pr.draft) return false;
  if (pr.head?.repo?.full_name !== repository || String(pr.head?.repo?.id ?? "") !== String(repositoryId)) {
    return false;
  }
  if (event.action === "unlabeled" && event.label?.name !== "do-not-merge") return false;
  if ((pr.labels ?? []).some((label) => label?.name === "do-not-merge")) return false;
  return isAllowedPrActor(event, pr, selfMergingAppIds);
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

export function evaluateMergeTrigger({
  eventName,
  ref,
  repository,
  repositoryId,
  event,
  selfMergingAppIds = new Set(),
}) {
  const selfMergingSet =
    selfMergingAppIds instanceof Set ? selfMergingAppIds : new Set(selfMergingAppIds);
  if (eventName === "workflow_dispatch") {
    return ref === "refs/heads/main" ? { proceed: "true", "download-standards": "true" } : { ...SKIP };
  }
  if (eventName === "pull_request_target") {
    return isEligiblePrTarget(event, repository, repositoryId, selfMergingSet)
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
  const selfMergingAppIds = loadSelfMergingAppIds(env.PIPELINE_CONFIG_FILE ?? "");
  const result = evaluateMergeTrigger({
    eventName: env.GITHUB_EVENT_NAME ?? "",
    ref: env.GITHUB_REF ?? "",
    repository: env.GITHUB_REPOSITORY ?? "",
    repositoryId: env.GITHUB_REPOSITORY_ID ?? "",
    event,
    selfMergingAppIds,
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
