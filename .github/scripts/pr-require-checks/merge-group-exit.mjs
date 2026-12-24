import { execFileSync } from "node:child_process";

const MERGE_GROUP_REF_RE = /^(?:refs\/heads\/)?gh-readonly-queue\/(.+)\/pr-([0-9]+)-[0-9a-f]{40}$/u;

const PULL_REQUEST_STATE_QUERY = `query($o: String!, $r: String!, $n: Int!) {
  repository(owner: $o, name: $r) {
    pullRequest(number: $n) {
      state
      isInMergeQueue
    }
  }
}`;

export function parseMergeGroupRef(ref) {
  const match = MERGE_GROUP_REF_RE.exec(String(ref ?? ""));
  return match ? { queueBranch: match[1], prNumber: Number(match[2]) } : null;
}

function queryPullRequestStateWithGh({ o, r, n }) {
  const out = execFileSync(
    "gh",
    [
      "api",
      "graphql",
      "-f",
      `query=${PULL_REQUEST_STATE_QUERY}`,
      "-f",
      `o=${o}`,
      "-f",
      `r=${r}`,
      "-F",
      `n=${n}`,
    ],
    { encoding: "utf8" },
  );
  return JSON.parse(out);
}

function readPullRequest({ repo, prNumber, queryPullRequestState }) {
  const [o, r] = repo.split("/");
  const answer = queryPullRequestState({ o, r, n: prNumber });
  if ((answer?.errors?.length ?? 0) > 0) throw new Error("the answer holds errors");
  const pullRequest = answer?.data?.repository?.pullRequest;
  if (typeof pullRequest?.isInMergeQueue !== "boolean" || typeof pullRequest.state !== "string") {
    throw new TypeError("the answer holds no pull request state");
  }
  return pullRequest;
}

export function provenMergeGroupExit({
  repo,
  prNumber,
  log,
  queryPullRequestState = queryPullRequestStateWithGh,
}) {
  let pullRequest;
  try {
    pullRequest = readPullRequest({ repo, prNumber, queryPullRequestState });
  } catch {
    log(
      `Could not read whether #${prNumber} is still in the merge queue, so the queue checks run as usual.`,
    );
    return "";
  }
  if (pullRequest.isInMergeQueue) return "";
  const exit =
    pullRequest.state === "MERGED"
      ? `#${prNumber} is already merged`
      : `#${prNumber} is no longer in the merge queue`;
  log(`::notice::${exit}, so this merge group has nothing left to hold back.`);
  return exit;
}
