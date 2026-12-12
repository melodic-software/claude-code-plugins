import process from "node:process";
import { pathToFileURL } from "node:url";

import { writeOutputs } from "../../actions/check-kill-switch/check-kill-switch.mjs";
import {
  parseDeniedIds,
  readRerunner,
  REPOSITORY,
} from "../../actions/check-trusted-trigger/check-trusted-trigger.mjs";
import { createGitHub } from "../lib/github-client.mjs";
import { loadTrustedList, trustedListPath } from "../lib/trusted-actors.mjs";

export async function evaluateScheduleRerun({
  eventName,
  repository,
  runId,
  runAttempt,
  list,
  deniedIds = new Set(),
  github,
}) {
  if (eventName !== "schedule" || !REPOSITORY.test(repository ?? "")) {
    return { proceed: "false", reason: "no-pr" };
  }
  if (String(runAttempt) === "1") {
    return { proceed: "false", reason: "untrusted-rerunner" };
  }
  let rerunnerId;
  try {
    rerunnerId = await readRerunner(github, repository, String(runId ?? ""), String(runAttempt ?? ""));
  } catch (error) {
    return {
      proceed: "false",
      reason: error instanceof Error && typeof error.reason === "string" ? error.reason : "untrusted-rerunner",
    };
  }
  if (!list.humans.has(rerunnerId) || deniedIds.has(rerunnerId)) {
    return { proceed: "false", reason: "untrusted-rerunner" };
  }
  return { proceed: "true", reason: "ok" };
}

export async function main({ env = process.env, github } = {}) {
  let result;
  try {
    const list = loadTrustedList(trustedListPath(env));
    const deniedIds = parseDeniedIds(env.DENIED_ACTOR_IDS ?? "");
    const client = github ?? createGitHub({ token: env.GITHUB_TOKEN, apiUrl: env.GITHUB_API_URL });
    result = await evaluateScheduleRerun({
      eventName: env.GITHUB_EVENT_NAME ?? "",
      repository: env.GITHUB_REPOSITORY ?? "",
      runId: env.GITHUB_RUN_ID ?? "",
      runAttempt: env.GITHUB_RUN_ATTEMPT ?? "",
      list,
      deniedIds,
      github: client,
    });
  } catch {
    result = { proceed: "false", reason: "list-unreadable" };
  }
  try {
    writeOutputs(result, env.GITHUB_OUTPUT);
  } catch {
    console.log("check-schedule-rerun: could not write outputs; the lane stays stopped");
  }
  console.log(`check-schedule-rerun: proceed=${result.proceed} reason=${result.reason}`);
  return result;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  await main();
}
