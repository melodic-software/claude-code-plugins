import { appendFileSync } from "node:fs";

import { rateLimitLatch } from "../../actions/log-api-budget/rate-guard.mjs";
import { runAsScript } from "../lib/run-main.mjs";
import { PR_VERIFY_FAILED_LABEL } from "../lib/lane-vocabulary.mjs";
import { createGitHubApi, leaveQueueOnHold, need } from "../pr-unblock/address-feedback.mjs";

const PR = /^[1-9][0-9]{0,15}$/;
const SHA = /^[0-9a-f]{40}$/;

export async function dequeueFailed({ reader, writer, pr, head, log }) {
  const readQueueEntry = async (n) => {
    const entry = await reader.readQueueEntry(n);
    if (entry.queued && entry.head !== head) {
      log(`#${pr}: queued at ${entry.head}, not at the failed head ${head}; left in the merge queue`);
      return { ...entry, queued: false };
    }
    return entry;
  };
  return leaveQueueOnHold({ readQueueEntry, dequeuePull: (id) => writer.dequeuePull(id), pr, label: PR_VERIFY_FAILED_LABEL, log });
}

export async function main(env, { reader, writer, log = (line) => console.log(line) } = {}) {
  need(env, ["GITHUB_TOKEN", "LANE_TOKEN", "GITHUB_REPOSITORY", "GITHUB_OUTPUT", "PR", "HEAD_SHA"]);
  if (!PR.test(env.PR) || !SHA.test(env.HEAD_SHA)) {
    throw new Error("PR must be a pull request number and HEAD_SHA a commit SHA");
  }
  const client = (token) =>
    createGitHubApi({
      token,
      repository: env.GITHUB_REPOSITORY,
      apiUrl: env.GITHUB_API_URL ?? "https://api.github.com",
      graphqlUrl: env.GITHUB_GRAPHQL_URL ?? "https://api.github.com/graphql",
      fetch: rateLimitLatch.guard(globalThis.fetch),
    });
  const outcome = await dequeueFailed({ reader: reader ?? client(env.GITHUB_TOKEN), writer: writer ?? client(env.LANE_TOKEN), pr: Number(env.PR), head: env.HEAD_SHA, log });
  appendFileSync(env.GITHUB_OUTPUT, `outcome=${outcome}\n`);
  return 0;
}

runAsScript(import.meta.url, "dequeue-failed", () => main(process.env));
