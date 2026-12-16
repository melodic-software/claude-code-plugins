import { appendFileSync, readFileSync } from "node:fs";
import process from "node:process";
import { fileURLToPath } from "node:url";

const DEPENDABOT_BOT_ID = 49699333; // magic-id: allow GitHub platform dependabot[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
const MELODIC_RELEASE_BOT_ID = 337859524; // magic-id: allow melodic-release[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)

const IGNORED_CONCLUSIONS = new Set(["skipped", "cancelled", "neutral"]);
const ALLOWED_WORKFLOW_RUN_EVENTS = new Set(["pull_request", "pull_request_target", "workflow_dispatch"]);

export function evaluateMergeTrigger({ eventName, ref, repository, repositoryId, event }) {
  const skip = { proceed: "false", "download-standards": "false" };

  if (eventName === "workflow_dispatch") {
    if (ref !== "refs/heads/main") return skip;
    return { proceed: "true", "download-standards": "true" };
  }

  if (eventName === "pull_request_target") {
    const pr = event?.pull_request;
    if (!pr || pr.draft) return skip;
    if (pr.head?.repo?.full_name !== repository || String(pr.head?.repo?.id ?? "") !== String(repositoryId)) {
      return skip;
    }
    if (event.action === "unlabeled" && event.label?.name !== "do-not-merge") return skip;
    if ((pr.labels ?? []).some((label) => label?.name === "do-not-merge")) return skip;

    const senderId = Number(event.sender?.id ?? 0);
    const authorId = Number(pr.user?.id ?? 0);
    const isDependabot = senderId === DEPENDABOT_BOT_ID && authorId === DEPENDABOT_BOT_ID;
    const isRelease =
      senderId === MELODIC_RELEASE_BOT_ID &&
      authorId === MELODIC_RELEASE_BOT_ID &&
      pr.user?.login === "melodic-release[bot]" &&
      String(pr.head?.ref ?? "").startsWith("release/");

    if (!isDependabot && !isRelease) return skip;
    return { proceed: "true", "download-standards": "true" };
  }

  if (eventName === "workflow_run") {
    const wr = event?.workflow_run;
    if (!wr) return skip;
    if (wr.repository?.full_name !== repository || wr.head_repository?.full_name !== repository) {
      return skip;
    }
    if (IGNORED_CONCLUSIONS.has(String(wr.conclusion ?? ""))) return skip;
    if (!ALLOWED_WORKFLOW_RUN_EVENTS.has(String(wr.event ?? ""))) return skip;

    const isPrChecks = wr.name === "PR Require Checks";
    const isDependabotBranch = String(wr.head_branch ?? "").startsWith("dependabot");
    if (isPrChecks) {
      const okPrChecks =
        wr.event === "pull_request" &&
        (wr.conclusion === "failure" || (wr.conclusion === "success" && isDependabotBranch));
      if (!okPrChecks) return skip;
    }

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

  return skip;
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
