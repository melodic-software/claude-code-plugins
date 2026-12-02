import { appendFileSync, existsSync, readFileSync } from "node:fs";

import { DISPATCH_HOLDS, SHARED_COPY_HOLDS } from "../lib/lane-vocabulary.mjs";
import { runAsScript } from "../lib/run-main.mjs";
import { isPrUnblockTitle } from "../lib/run-title.mjs";
import { loadTrustedList, trustedListPath } from "../lib/trusted-actors.mjs";
import { countRequests, DISPATCH_FLOOR_GRACE_MS, rateLimitLatch } from "../../actions/log-api-budget/rate-guard.mjs";
import { testedRun } from "../maintenance-reconcile-lost-runs/infra-failure.mjs";
import { LIMIT_DEFAULTS } from "../work-resolve-issue/limits.mjs";
import { DEPENDABOT_ID, policyPath } from "./dependency-classify.mjs";
import { dispatchDependencyReviews } from "./dependency-dispatch.mjs";
import { emptyRecord, isHandled, markHandled, pruneRecord, readRecord, RUN_ID, sendDispatch, writeRecord } from "./dispatch-record.mjs";
import { laneReader, withLaneBinding } from "./address-feedback.mjs";
import { prHold, reviewReader, unblockCheckNames } from "./gate-source.mjs";
import { shareWorkflowRuns } from "./feedback-dispatch.mjs";
import { adoptableOwnerIds, DEFAULTS as CI_FIX_DEFAULTS, dispatchCiFixes, dispatchTestScope, humanGatedLabel } from "./fix-ci-dispatch.mjs";
import { TRACKER_BINDING_PATH, trackerBindingText } from "../pr-merge/merge-holds.mjs";
import { DEFAULTS as DOCS_FIX_DEFAULTS, HISTORY_QUERY as DOCS_FIX_HISTORY_QUERY } from "./fix-docs-dispatch.mjs";
import { anyHandles, cappedAt, headLagStop, laneStop, limitStop, pendingStop, permanentlyHandles, releasedBy, stopRelease, unblockRuns, unblockWorkflow } from "./limit-stop.mjs";
import { budgetedFetch } from "./request-budget.mjs";
import { readConflictRecord } from "../lib/conflict-record.mjs";
import { verifyCapReader } from "./verify-cap.mjs";
import { readConfig, readPolicy } from "./review-dependency.mjs";

const [CHECK, EARLIER_CHECK] = unblockCheckNames("resolve-conflicts", "resolve-conflicts");
const [STOP_CHECK, EARLIER_STOP_CHECK] = unblockCheckNames("resolve-conflicts", "apply-conflict-patch");

export const DEFAULTS = Object.freeze({
  base: "main",
  workflow: unblockWorkflow("resolve-conflicts"),
  activity: "resolve-conflicts",
  checkName: CHECK,
  earlierCheckName: EARLIER_CHECK,
  stopCheckName: STOP_CHECK,
  earlierStopCheckName: EARLIER_STOP_CHECK,
  appId: 15368,
  maxDispatch: 3,
  unknownRetries: 5,
  unknownDelayMs: 10_000,
  holdLabels: DISPATCH_HOLDS,
});

const SHA = /^[0-9a-f]{40}$/;
export const COUNTED_PAGES = 20;

const listNamed = async (api, { sha, names, appId }) => (await Promise.all(names.map((checkName) => api.listCheckRuns({ sha, checkName, appId })))).flat();
const handledUnder = (record, names, head) => names.some((name) => isHandled(record, name, head));
const activeRuns = async (api, workflow) => (await unblockRuns(api, "listWorkflowRuns", workflow)).filter((run) => run.status !== "completed");

const handleOptions = (limits) => ({ limits, failuresRetry: true, heldSkipsRelease: true, lagStopsRelease: true });

function holdReads(api, node) {
  return {
    labels: (node.labels?.nodes ?? []).map((label) => label?.name),
    head: node.headRefOid,
    readTimeline: () => api.listTimeline(node.number),
    readReviews: reviewReader(api, node.number),
  };
}

function inFlightRun(log, active, { workflow, activity, node }) {
  const inFlight = active.find((run) => isPrUnblockTitle(run.display_title, activity, node.number));
  if (inFlight) {
    log(`skip #${node.number}: ${workflow} run ${inFlight.id} for ${activity} is not done yet`);
  }
  return inFlight;
}

// Compare lists at most 300 files, only on page 1; a longer list is incomplete.
// https://docs.github.com/en/rest/commits/commits#compare-two-commits
const COMPARE_FILE_LIMIT = 300;

async function conflictUntouched(api, log, { node, base, conflict, readTip }) {
  try {
    const { oid } = await readTip();
    if (oid === conflict.base) {
      return oid;
    }
    const { status, files } = await api.compareCommits(conflict.base, oid);
    if (status !== "ahead" || !Array.isArray(files) || files.length >= COMPARE_FILE_LIMIT) {
      return null;
    }
    const paths = new Set(conflict.paths);
    return files.some((file) => paths.has(file?.filename) || paths.has(file?.previous_filename)) ? null : oid;
  } catch (error) {
    log(`::warning::#${node.number}: could not compare ${base} ${conflict.base} with its tip: ${error.message}; sent as if it had changed the conflicted paths`);
    return null;
  }
}

function lagRefire(log, node, checkName, existing, handled) {
  if (!handled && existing.some(headLagStop)) {
    log(`refire: #${node.number}: head ${node.headRefOid}'s ${checkName} was stopped head-lag; sending it again`);
  }
}

function isDependabotHead(node) {
  return String(node.headRefName ?? "").startsWith("dependabot/") && node.author?.databaseId === DEPENDABOT_ID;
}

function inState(node, base, mergeable) {
  return (
    node.isDraft === false &&
    node.isCrossRepository === false &&
    !isDependabotHead(node) &&
    node.baseRefName === base &&
    node.mergeable === mergeable
  );
}

const isCandidate = (node, base) => inState(node, base, "CONFLICTING");
const isPending = (node, base) => inState(node, base, "UNKNOWN");

export async function listAll(api, base) {
  const nodes = [];
  let after;
  for (;;) {
    const page = await api.listOpenPulls({ base, after });
    nodes.push(...page.nodes);
    if (!page.pageInfo.hasNextPage) {
      return nodes;
    }
    after = page.pageInfo.endCursor;
  }
}

export async function dispatchConflicting({
  api,
  runId,
  sleep,
  log,
  base = DEFAULTS.base,
  workflow = DEFAULTS.workflow,
  activity = DEFAULTS.activity,
  checkName = DEFAULTS.checkName,
  earlierCheckName = DEFAULTS.earlierCheckName,
  stopCheckName = DEFAULTS.stopCheckName,
  earlierStopCheckName = DEFAULTS.earlierStopCheckName,
  appId = DEFAULTS.appId,
  maxDispatch = DEFAULTS.maxDispatch,
  unknownRetries = DEFAULTS.unknownRetries,
  unknownDelayMs = DEFAULTS.unknownDelayMs,
  now = Date.now(),
  limits,
  listed,
  record = emptyRecord(),
  holdLabels = DEFAULTS.holdLabels,
  gateLabel = "needs-human",
  appSenderId,
}) {
  const names = [checkName, earlierCheckName];
  const nodes = listed ?? (await listAll(api, base));
  let tipRead = null;
  const readTip = () => (tipRead ??= api.readBaseTip(base));
  const moved = new Set();
  if (nodes.some((node) => record.bases.has(node.headRefOid))) {
    try {
      const { oid } = await readTip();
      for (const node of nodes) {
        const judged = record.bases.get(node.headRefOid);
        if (judged !== undefined && judged !== oid) {
          moved.add(node.headRefOid);
        }
      }
    } catch (error) {
      log(`::warning::could not read the ${base} tip: ${error.message}; heads recorded on a select job's stop stay skipped, a later run retries`);
    }
  }
  const recorded = (node) => {
    if (!handledUnder(record, names, node.headRefOid) || moved.has(node.headRefOid)) {
      return false;
    }
    log(`skip #${node.number}: head ${node.headRefOid} already has a ${checkName} check run (recorded)`);
    return true;
  };
  const candidates = nodes.filter((node) => isCandidate(node, base) && !recorded(node));
  let pending = nodes.filter((node) => isPending(node, base) && !recorded(node)).map((node) => node.number);

  for (let attempt = 1; pending.length > 0 && attempt <= unknownRetries; attempt += 1) {
    await sleep(unknownDelayMs);
    let reread;
    try {
      reread = await api.getPulls(pending);
    } catch (error) {
      log(`::warning::could not re-query the mergeable state of #${pending.join(", #")}: ${error.message}; skipped, a later run retries`);
      pending = [];
      break;
    }
    candidates.push(...reread.filter((node) => isCandidate(node, base) && !recorded(node)));
    pending = reread.filter((node) => isPending(node, base) && !recorded(node)).map((node) => node.number);
  }
  for (const number of pending) {
    log(
      `skip #${number}: mergeable still UNKNOWN after ${unknownRetries} re-queries; a later run retries`,
    );
  }

  candidates.sort((a, b) => moved.has(a.headRefOid) - moved.has(b.headRefOid) || a.number - b.number);
  const dispatched = [];
  let failed = 0;
  let active = [];
  if (candidates.length > 0) {
    try {
      active = await activeRuns(api, workflow);
    } catch (error) {
      log(`::warning::${workflow} run listing ${error.rateLimited ? "is rate limited" : "could not be read"} (${error.message}); no ${activity} dispatched, a later run retries`);
      return { dispatched, failed };
    }
  }
  let sent = 0;
  for (const node of candidates) {
    if (sent >= maxDispatch) {
      log(`defer #${node.number}: ${maxDispatch} dispatches this run; left for a later run`);
      continue;
    }
    if (inFlightRun(log, active, { workflow, activity, node })) {
      continue;
    }
    let handled;
    let waiting = null;
    let conflict = null;
    try {
      const { held, why } = await prHold({ ...holdReads(api, node), holdLabels, gateLabel, activity, appId: appSenderId });
      if (held) {
        log(`skip #${node.number}: ${why}`);
        continue;
      }
      let existing = await listNamed(api, { sha: node.headRefOid, names, appId });
      const options = handleOptions(limits);
      if (anyHandles(existing, { now, ...options })) {
        const cap = (limits ?? LIMIT_DEFAULTS)["limit-stops-per-head"];
        const { cut, stops, newest } = stopRelease(await listNamed(api, { sha: node.headRefOid, names: [stopCheckName, earlierStopCheckName], appId }), cap);
        existing = releasedBy(existing, cut, limits);
        conflict = cut === null ? null : readConflictRecord(newest?.output?.text);
        if (cut === null && stops >= cap) {
          log(`::warning::#${node.number}: head ${node.headRefOid}'s ${stopCheckName} stopped ${stops} time(s), the most one head gets; no ${activity} retry until a new push`);
        }
      }
      if (existing.some(laneStop)) {
        const { committedAt } = await readTip();
        existing = existing.filter((run) => !(laneStop(run) && Date.parse(run.started_at ?? "") < committedAt));
      }
      handled = anyHandles(existing, { now, ...options });
      lagRefire(log, node, checkName, existing, handled);
      waiting = handled && !anyHandles(existing, { now: Infinity, ...options }) ? pendingStop(existing, { now, limits }) : null;
      if (permanentlyHandles(existing, options)) {
        const capped = cappedAt(existing, options);
        if (capped > 0) {
          const newest = existing.filter((run) => run.status === "completed").sort((a, b) => Date.parse(b.completed_at ?? "") - Date.parse(a.completed_at ?? ""))[0];
          const stop = newest ? limitStop(newest, limits) : null;
          log(
            `::warning::#${node.number}: head ${node.headRefOid}'s ${checkName} failed or was skipped while held ${capped} time(s), the most one head gets; no ${activity} until a new push${stop ? `; the last run stopped on class=${stop.failureClass}` : ""}`,
          );
        }
        markHandled(record, checkName, node.headRefOid);
        if (permanentlyHandles(existing.filter((run) => !laneStop(run)), options)) {
          record.bases.delete(node.headRefOid);
        } else {
          record.bases.set(node.headRefOid, (await readTip()).oid);
        }
      }
    } catch (error) {
      log(`::warning::#${node.number}: could not read its holds or check runs for ${node.headRefOid}: ${error.message}; skipped, a later run retries`);
      continue;
    }
    if (waiting) {
      log(
        `::notice::#${node.number}: head ${node.headRefOid}'s ${checkName} stopped on class=${waiting.failureClass}; no ${activity} before ${new Date(waiting.resetsAt).toISOString()}`,
      );
      continue;
    }
    if (handled) {
      log(`skip #${node.number}: head ${node.headRefOid} already has a ${checkName} check run`);
      continue;
    }
    const untouchedAt = conflict ? await conflictUntouched(api, log, { node, base, conflict, readTip }) : null;
    if (untouchedAt !== null) {
      log(`skip #${node.number}: head ${node.headRefOid}'s last ${activity} stopped unresolved-conflict on ${base} ${conflict.base}, and no ${base} commit since touches its conflicted paths`);
      markHandled(record, checkName, node.headRefOid);
      record.bases.set(node.headRefOid, untouchedAt);
      continue;
    }
    sent += 1;
    const id = await sendDispatch(api, log, { workflow, base, node, inputs: { "pr-number": String(node.number), "dispatcher-run-id": String(runId) } });
    if (id === null) {
      failed += 1;
    } else {
      dispatched.push({ number: node.number, workflowRunId: id });
    }
  }
  return { dispatched, failed };
}

const [SHARED_COPY_CHECK, EARLIER_SHARED_COPY_CHECK] = unblockCheckNames("sync-shared-copies", "sync-shared-copies");

export const SHARED_COPY_DEFAULTS = Object.freeze({
  workflow: unblockWorkflow("sync-shared-copies"),
  activity: "sync-shared-copies",
  checkName: SHARED_COPY_CHECK,
  earlierCheckName: EARLIER_SHARED_COPY_CHECK,
  maxDispatch: 3,
});

export async function dispatchSharedCopies({
  api,
  runId,
  log,
  listed,
  record = emptyRecord(),
  gateLabel,
  appSenderId,
  base = DEFAULTS.base,
  workflow = SHARED_COPY_DEFAULTS.workflow,
  appId = DEFAULTS.appId,
  maxDispatch = SHARED_COPY_DEFAULTS.maxDispatch,
  limits,
  now = Date.now(),
}) {
  const { activity, checkName, earlierCheckName } = SHARED_COPY_DEFAULTS;
  const names = [checkName, earlierCheckName];
  const dispatched = [];
  let failed = 0;
  if (gateLabel === null || !Number.isSafeInteger(appSenderId)) {
    return { dispatched, failed };
  }
  const candidates = listed
    .filter(
      (node) =>
        node.isDraft === false &&
        node.isCrossRepository === false &&
        node.baseRefName === base &&
        node.author?.databaseId === appSenderId &&
        (node.labels?.nodes ?? []).some((label) => label?.name === gateLabel) &&
        !handledUnder(record, names, node.headRefOid),
    )
    .sort((a, b) => a.number - b.number);
  let active = null;
  let sent = 0;
  for (const node of candidates) {
    if (sent >= maxDispatch) {
      log(`defer #${node.number}: ${maxDispatch} ${activity} dispatches this run; left for a later run`);
      continue;
    }
    try {
      const { laneEscalated, why } = await prHold({ ...holdReads(api, node), holdLabels: SHARED_COPY_HOLDS, gateLabel, activity, appId: appSenderId });
      if (!laneEscalated) {
        log(`skip #${node.number}: no shared-copy refusal at head ${node.headRefOid} to answer${why ? ` (${why})` : ""}`);
        continue;
      }
      const existing = await listNamed(api, { sha: node.headRefOid, names, appId });
      const options = handleOptions(limits);
      if (permanentlyHandles(existing, options)) {
        const capped = cappedAt(existing, options);
        if (capped > 0) {
          log(`::warning::#${node.number}: head ${node.headRefOid}'s ${checkName} failed or was skipped while held ${capped} time(s), the most one head gets; no ${activity} until a new push`);
        }
        markHandled(record, checkName, node.headRefOid);
      }
      if (anyHandles(existing, { now, ...options })) {
        log(`skip #${node.number}: head ${node.headRefOid} already has a ${checkName} check run`);
        continue;
      }
      active ??= await activeRuns(api, workflow);
      if (inFlightRun(log, active, { workflow, activity, node })) {
        continue;
      }
      lagRefire(log, node, checkName, existing, false);
    } catch (error) {
      log(`::warning::#${node.number}: could not read its refusal, check runs or runs for ${node.headRefOid}: ${error.message}; skipped, a later run retries`);
      continue;
    }
    sent += 1;
    const id = await sendDispatch(api, log, { workflow, base, node, label: `${activity} `, errorLabel: `${activity} `, inputs: { "pr-number": String(node.number), "dispatcher-run-id": String(runId) } });
    if (id === null) {
      failed += 1;
    } else {
      dispatched.push({ number: node.number, workflowRunId: id });
    }
  }
  return { dispatched, failed };
}

const PULL_FIELDS =
  "number isDraft isCrossRepository mergeable baseRefName headRefOid headRefName state title body author { login ... on Bot { databaseId } } labels(first: 100) { nodes { name } } changedFiles commits { totalCount }";

const BASE_TIP_QUERY = `query($owner: String!, $name: String!, $base: String!) {
  repository(owner: $owner, name: $name) {
    ref(qualifiedName: $base) { target { oid ... on Commit { committedDate } } }
  }
}`;

const LIST_NODE_FIELDS = `number isDraft isCrossRepository mergeable baseRefName baseRefOid headRefOid headRefName title body updatedAt changedFiles
        author { __typename ... on Bot { databaseId } ... on User { databaseId } }
        labels(first: 100) { nodes { name } }
        commits(last: 1) {
          totalCount
          nodes {
            commit {
              oid committedDate
              statusCheckRollup {
                contexts(first: 100) {
                  nodes {
                    __typename
                    ... on CheckRun { name status conclusion title completedAt checkSuite { app { databaseId } } }
                    ... on StatusContext { context state createdAt creator { __typename ... on Bot { databaseId } } }
                  }
                  pageInfo { hasNextPage }
                }
              }
            }
          }
        }`;

export const LIST_QUERY = `query($owner: String!, $name: String!, $base: String!, $after: String) {
  rateLimit { cost remaining }
  repository(owner: $owner, name: $name) {
    ref(qualifiedName: $base) { target { ... on Commit { committedDate } } }
    pullRequests(states: OPEN, baseRefName: $base, first: 50, after: $after) {
      nodes {
        ${LIST_NODE_FIELDS}
      }
      pageInfo { hasNextPage endCursor }
    }
  }
}`;

export const PULL_QUERY = `query($owner: String!, $name: String!, $number: Int!) {
  rateLimit { cost remaining }
  repository(owner: $owner, name: $name) {
    pullRequest(number: $number) {
      ${LIST_NODE_FIELDS}
      state additions deletions
      author { login }
      files(first: 100) { nodes { path } pageInfo { hasNextPage } }
      commits(last: 1) { nodes { commit { signature { isValid } author { user { login } } committer { email } } } }
    }
  }
}`;

export function createGitHubApi({
  token,
  repository,
  apiUrl,
  graphqlUrl,
  fetch: rawFetch = rateLimitLatch.guard(globalThis.fetch, { floorGraceMs: DISPATCH_FLOOR_GRACE_MS }),
}) {
  const fetch = countRequests(rawFetch);
  const [owner, name] = repository.split("/");
  const headers = {
    Accept: "application/vnd.github+json",
    Authorization: `Bearer ${token}`,
    "X-GitHub-Api-Version": "2022-11-28",
    Connection: "close",
  };

  const repoUrl = `${apiUrl}/repos/${owner}/${name}`;

  const httpError = (method, url, response) =>
    Object.assign(new Error(`${method} ${url} returned ${response.status}`), { status: response.status, rateLimited: response.rateLimited === true });

  async function request(url, method = "GET", body) {
    const response = await fetch(url, {
      method,
      headers: body === undefined ? headers : { ...headers, "Content-Type": "application/json" },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    if (!response.ok) {
      throw httpError(method, url, response);
    }
    return response.status === 204 ? {} : response.json();
  }

  async function paginate(path) {
    const rows = [];
    let url = `${repoUrl}/${path}${path.includes("?") ? "&" : "?"}per_page=100`;
    while (url) {
      const response = await fetch(url, { headers });
      if (!response.ok) {
        throw httpError("GET", url, response);
      }
      rows.push(...(await response.json()));
      url = /<([^>]+)>;\s*rel="next"/.exec(response.headers.get("link") ?? "")?.[1] ?? "";
    }
    return rows;
  }

  async function graphql(query, variables) {
    const result = await request(graphqlUrl, "POST", { query, variables });
    if (result.errors?.length) {
      throw new Error(`GraphQL: ${result.errors.map((error) => error.message).join("; ")}`);
    }
    return result.data;
  }

  const pages = new Map();
  function listPage(base, after) {
    const key = JSON.stringify([base, after ?? null]);
    if (!pages.has(key)) {
      pages.set(
        key,
        graphql(LIST_QUERY, { owner, name, base, after: after ?? null }).catch((error) => {
          pages.delete(key);
          throw error;
        }),
      );
    }
    return pages.get(key);
  }

  async function counted(url, key) {
    const rows = [];
    for (let page = 1; page <= COUNTED_PAGES; page += 1) {
      const data = await request(page === 1 ? url : `${url}&page=${page}`);
      const batch = Array.isArray(data?.[key]) ? data[key] : [];
      rows.push(...batch);
      if (batch.length < 100 || rows.length >= data.total_count) {
        return Object.assign(rows, { complete: rows.length >= data.total_count });
      }
    }
    return Object.assign(rows, { complete: false });
  }

  async function latestJobs(runId) {
    const jobs = await counted(`${repoUrl}/actions/runs/${runId}/jobs?filter=latest&per_page=100`, "jobs");
    if (!jobs.complete) {
      throw new Error(`run ${runId}'s job listing is not complete`);
    }
    return [...jobs];
  }

  return {
    async listOpenPulls({ base, after }) {
      return (await listPage(base, after)).repository.pullRequests;
    },
    async readBaseTip(base) {
      const target = (await graphql(BASE_TIP_QUERY, { owner, name, base })).repository.ref?.target;
      const committedAt = Date.parse(target?.committedDate ?? "");
      if (!SHA.test(target?.oid ?? "") || !Number.isFinite(committedAt)) {
        throw new Error(`the ${base} tip is not a commit`);
      }
      return { oid: target.oid, committedAt };
    },
    async listCiFixCandidates({ base, after }) {
      const data = await listPage(base, after);
      return { rateLimit: data.rateLimit, pullRequests: data.repository.pullRequests, baseCommittedAt: data.repository.ref?.target?.committedDate };
    },
    async readDocsFixCandidate(number) {
      if (!Number.isSafeInteger(number) || number < 1) {
        throw new Error(`not a PR number: ${number}`);
      }
      const data = await graphql(PULL_QUERY, { owner, name, number });
      const node = data.repository.pullRequest;
      return { rateLimit: data.rateLimit, pullRequests: { nodes: node?.state === "OPEN" ? [node] : [], pageInfo: { hasNextPage: false } } };
    },
    async readDocsFixHistory({ number, appId, checkName, earlierCheckName }) {
      const data = await graphql(DOCS_FIX_HISTORY_QUERY, { owner, name, number, appId, checkName, earlierCheckName });
      return { rateLimit: data.rateLimit, pullRequest: data.repository.pullRequest };
    },
    async getPulls(numbers) {
      const fields = numbers
        .map((number) => {
          if (!Number.isSafeInteger(number) || number < 1) {
            throw new Error(`not a PR number: ${number}`);
          }
          return `pr${number}: pullRequest(number: ${number}) { ${PULL_FIELDS} }`;
        })
        .join("\n");
      const data = await graphql(
        `query($owner: String!, $name: String!) { repository(owner: $owner, name: $name) { ${fields} } }`,
        { owner, name },
      );
      return Object.values(data.repository).filter((node) => node?.state === "OPEN");
    },
    listPullFiles: (number) => paginate(`pulls/${Number(number)}/files`),
    listPullCommits: (number) => paginate(`pulls/${Number(number)}/commits`),
    async getCommit(sha) {
      return request(`${repoUrl}/commits/${encodeURIComponent(sha)}`);
    },
    async compareCommits(base, head) {
      if (!SHA.test(base) || !SHA.test(head)) {
        throw new Error("not a commit SHA");
      }
      const { status, files } = await request(`${repoUrl}/compare/${base}...${head}?per_page=1`);
      return { status, files };
    },
    listTimeline: (number) => paginate(`issues/${Number(number)}/timeline`),
    listReviewComments: (number, since) => paginate(`pulls/${Number(number)}/comments${since === undefined ? "" : `?since=${encodeURIComponent(since)}`}`),
    listReviews: (number) => paginate(`pulls/${Number(number)}/reviews`),
    listIssueComments: (number) => paginate(`issues/${Number(number)}/comments`),
    async rerunJob(jobId) {
      if (!RUN_ID.test(String(jobId))) {
        throw new Error("not a job id");
      }
      return request(`${repoUrl}/actions/jobs/${jobId}/rerun`, "POST");
    },
    listCommitCheckRuns: (sha) => counted(`${repoUrl}/commits/${sha}/check-runs?filter=all&per_page=100`, "check_runs"),
    async listCheckRuns({ sha, checkName, appId }) {
      const query = new URLSearchParams({
        check_name: checkName,
        app_id: String(appId),
        filter: "all",
        per_page: "100",
      });
      return (await request(`${repoUrl}/commits/${sha}/check-runs?${query}`)).check_runs;
    },
    async listAnnotations(checkRunId) {
      if (!Number.isSafeInteger(checkRunId) || checkRunId < 1) {
        throw new Error("not a check run id");
      }
      return request(`${repoUrl}/check-runs/${checkRunId}/annotations?per_page=100`);
    },
    async readRequiredRun(sha, path = ".github/workflows/pr-require-checks.yml") {
      if (!SHA.test(sha)) {
        throw new Error("not a commit SHA");
      }
      const listing = await request(`${repoUrl}/actions/runs?head_sha=${sha}&event=pull_request&per_page=100`);
      const runs = (listing.workflow_runs ?? [])
        .filter((run) => run.path === path && run.head_repository?.full_name === repository)
        .sort((a, b) => Date.parse(b.created_at) - Date.parse(a.created_at) || b.id - a.id);
      const tested = await testedRun(runs, (run) => latestJobs(run.id));
      return { run: tested?.run ?? null, jobs: tested?.jobs ?? [] };
    },
    async readRunJobs(runId) {
      if (!RUN_ID.test(String(runId))) {
        throw new Error("not a run id");
      }
      let run;
      try {
        run = await request(`${repoUrl}/actions/runs/${runId}`);
      } catch (error) {
        if (error.status === 404) {
          return null;
        }
        throw error;
      }
      return { status: run.status, jobs: await latestJobs(runId) };
    },
    async readLatestJobs(runId) {
      if (!RUN_ID.test(String(runId))) {
        throw new Error("not a run id");
      }
      try {
        return { jobs: await latestJobs(runId) };
      } catch (error) {
        if (error.status === 404) {
          return null;
        }
        throw error;
      }
    },
    async listWorkflowRuns(workflow) {
      const result = await request(`${repoUrl}/actions/workflows/${workflow}/runs?event=workflow_dispatch&per_page=100`);
      return result.workflow_runs ?? [];
    },
    async dispatchWorkflow({ workflow, ref, inputs }) {
      const result = await request(`${repoUrl}/actions/workflows/${workflow}/dispatches`, "POST", { ref, inputs, return_run_details: true });
      return { workflowRunId: result.workflow_run_id };
    },
  };
}

const basePath = (env) => env.BASE_PATH || ".base";

async function fromBase(env, reader) {
  const resolver = await import(new URL("../../actions/resolve-config/resolve-config.mjs", import.meta.url).href);
  return resolver[reader]({ BASE_PATH: basePath(env), STANDARDS_DIR: env.STANDARDS_DIR });
}

export async function loadBaseLimits(env) {
  return fromBase(env, "limitsFromBase");
}

export function baseHumanGatedLabel(env) {
  let text = null;
  try {
    text = trackerBindingText(`${basePath(env)}/${TRACKER_BINDING_PATH}`);
  } catch (error) {
    if (error.code !== "ENOENT") {
      throw error;
    }
  }
  return humanGatedLabel(text);
}

export async function loadBaseAdoption(env) {
  return fromBase(env, "adoptionFromBase");
}

export async function loadBaseOwnedBranches(env) {
  return fromBase(env, "ownedBranchesFromBase");
}

export async function loadBaseTidyCutoffs(env) {
  return fromBase(env, "tidyCutoffsFromBase");
}

export async function loadBaseRefineActivities(env) {
  return fromBase(env, "refineDispatchActivitiesFromBase");
}

export async function loadBaseDocsPlan(env, log = (line) => console.log(line)) {
  const ownersPath = `${basePath(env)}/.github/CODEOWNERS`;
  const codeowners = existsSync(ownersPath) ? readFileSync(ownersPath, "utf8") : undefined;
  return docsPlanFrom(await fromBase(env, "configFromBase"), codeowners, log);
}

export async function docsPlanFrom(doc, codeowners, log) {
  const { laneSlots, slotTargets } = await import(new URL("../../actions/resolve-config/resolve.mjs", import.meta.url).href);
  const { planPasses } = await import(new URL("../pr-refine/plan-passes.mjs", import.meta.url).href);
  let slots;
  try {
    slots = laneSlots(doc, "pr-refine");
  } catch (error) {
    if (error.code !== "undefined-lane") {
      throw error;
    }
    log(`::warning::the base config has no pr-refine lane (${error.message}); fix-docs targets nothing and is not dispatched`);
    return () => false;
  }
  if (!slots.some((slot) => slot.name === DOCS_FIX_DEFAULTS.activity)) {
    log(`::warning::the base config's pr-refine lane has no ${DOCS_FIX_DEFAULTS.activity} slot; fix-docs targets nothing and is not dispatched`);
    return () => false;
  }
  const targetsOf = (slot, paths) => ((slot.activity.inputs ?? []).includes("changed-paths") ? slotTargets(slot, paths, codeowners) : null);
  return (paths) => planPasses({ slots, changedPaths: paths, targetsOf }).passes.some((pass) => pass.name === DOCS_FIX_DEFAULTS.activity);
}

export function wrapRunIds(base, env) {
  return {
    ...base,
    async dispatchWorkflow(request) {
      const result = await base.dispatchWorkflow(request);
      if (env.RUN_IDS_FILE && RUN_ID.test(String(result.workflowRunId))) {
        appendFileSync(env.RUN_IDS_FILE, `${result.workflowRunId}\n`);
      }
      return result;
    },
  };
}

export function shareTimeline(base) {
  const shared = (method) => {
    const seen = new Map();
    return (...args) => {
      const key = args.join(" ");
      if (!seen.has(key)) {
        seen.set(key, base[method](...args));
      }
      return seen.get(key);
    };
  };
  return { ...base, listTimeline: shared("listTimeline"), listReviewComments: shared("listReviewComments"), listReviews: shared("listReviews") };
}

export async function main(
  env,
  {
    api,
    actions,
    sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms)),
    log = (line) => console.log(line),
    loadLimits = loadBaseLimits,
    loadAdoption = loadBaseAdoption,
    loadOwnedBranches = loadBaseOwnedBranches,
    verifyCapped = env.VERIFY_EVIDENCE_SCRIPT ? verifyCapReader(env, { log }) : undefined,
    now,
  } = {},
) {
  for (const key of ["GITHUB_TOKEN", "GITHUB_REPOSITORY", "GITHUB_RUN_ID", "GITHUB_OUTPUT"]) {
    if (!env[key]) {
      throw new Error(`${key} is not set`);
    }
  }
  const budget = api ? null : budgetedFetch({ log, floorGraceMs: DISPATCH_FLOOR_GRACE_MS });
  const base = withLaneBinding(
    api ??
      createGitHubApi({
        token: env.GITHUB_TOKEN,
        repository: env.GITHUB_REPOSITORY,
        apiUrl: env.GITHUB_API_URL ?? "https://api.github.com",
        graphqlUrl: env.GITHUB_GRAPHQL_URL ?? "https://api.github.com/graphql",
        fetch: budget.fetch,
      }),
    actions ?? laneReader(env, { fetch: budget?.fetch }),
  );
  try {
    return await dispatchAll(env, { client: shareWorkflowRuns(shareTimeline(wrapRunIds(base, env))), sleep, log, loadLimits, loadAdoption, loadOwnedBranches, verifyCapped, now });
  } finally {
    if (budget) {
      log(budget.summary());
    }
  }
}

async function dispatchAll(env, { client, sleep, log, loadLimits, loadAdoption, loadOwnedBranches, verifyCapped, now }) {
  const limits = await loadLimits(env);
  const adoption = await loadAdoption(env);
  const ownedBranches = await loadOwnedBranches(env);
  let listed;
  try {
    listed = await listAll(client, DEFAULTS.base);
  } catch (error) {
    log(`::warning::the open pull request listing could not be read (${error.message}); nothing dispatched, a later run retries`);
    return 0;
  }
  appendFileSync(env.GITHUB_OUTPUT, "listed=true\n");
  const { record, text } = readRecord(env.DISPATCH_RECORD);
  pruneRecord(record, new Set(listed.map((node) => node.headRefOid)));
  const appSenderId = /^[1-9][0-9]*$/.test(env.APP_SENDER_ID ?? "") ? Number(env.APP_SENDER_ID) : undefined;
  let gateLabel = null;
  try {
    gateLabel = baseHumanGatedLabel(env);
  } catch (error) {
    log(`::warning::cannot read the human-gated label from the base tracker binding (${error.message}); it holds every PR it is on`);
  }
  const gate = { gateLabel, appSenderId };
  const conflicts = await dispatchConflicting({ api: client, runId: env.GITHUB_RUN_ID, sleep, log, limits, now, listed, record, ...gate });
  const reviews = await dispatchDependencyReviews({
    api: client,
    runId: env.GITHUB_RUN_ID,
    log,
    limits,
    now,
    listed,
    record,
    config: readConfig(env.DEPENDABOT_CONFIG ?? ".base/.github/dependabot.yml", log),
    policy: readPolicy(policyPath(env, env.DEPENDABOT_POLICY), log),
    repository: env.GITHUB_REPOSITORY,
    laneAppId: appSenderId,
  });
  let fixes = { dispatched: [], failed: 1 };
  let ownerIds = [];
  let holdLabels = CI_FIX_DEFAULTS.holdLabels;
  let ownersHeld = "";
  if (adoption["idle-hours"] !== undefined) {
    try {
      ownerIds = adoptableOwnerIds(loadTrustedList(trustedListPath(env)).ids);
      holdLabels = [...new Set([...holdLabels, baseHumanGatedLabel(env)])];
    } catch (error) {
      log(`::error::cannot read the base trusted-actors list or the human-gated label from the base tracker binding (${error.message}); no adopted PR gets fix-ci`);
      ownersHeld = "base trusted-actors list or tracker config unreadable";
    }
  }
  if (appSenderId !== undefined) {
    fixes = await dispatchCiFixes({
      api: client,
      record,
      runId: env.GITHUB_RUN_ID,
      log,
      appSenderId,
      maxDispatch: limits["fix-ci-per-run"] ?? 2,
      restarts: limits["fix-ci-restarts"] ?? 1,
      maxRunsPerHead: limits["limit-stops-per-head"] ?? CI_FIX_DEFAULTS.maxRunsPerHead,
      adoption: { ownerIds, idleHours: adoption["idle-hours"], held: ownersHeld },
      ownedBranches,
      holdLabels,
      gateLabel,
      verifyCapped,
      now,
    });
    fixes.failed += ownersHeld === "" ? 0 : 1;
  } else {
    log("::error::APP_SENDER_ID is not the lanes App's user id; no fix-ci dispatched");
  }
  const copies = await dispatchSharedCopies({ api: client, runId: env.GITHUB_RUN_ID, log, listed, record, limits, now, ...gate });
  const scopes = await dispatchTestScope({ api: client, runId: env.GITHUB_RUN_ID, log, listed, record });
  const dispatched = [...conflicts.dispatched, ...reviews.dispatched, ...fixes.dispatched, ...copies.dispatched, ...scopes.dispatched];
  const failed = conflicts.failed + reviews.failed + fixes.failed + copies.failed + scopes.failed;
  if (dispatched.length > 0) {
    const ids = dispatched.map((run) => run.workflowRunId).join(" ");
    appendFileSync(env.GITHUB_OUTPUT, `run-ids=${ids}\n`);
  }
  if (writeRecord(env.DISPATCH_RECORD, record, text)) {
    appendFileSync(env.GITHUB_OUTPUT, "record-changed=true\n");
  }
  log(`dispatched ${dispatched.length} run(s), ${failed} failure(s)`);
  return failed === 0 ? 0 : 1;
}

runAsScript(import.meta.url, "pr-unblock dispatch", () => main(process.env));
