import process from "node:process";

import { createGitHub, graphQLReader } from "../../scripts/lib/github-client.mjs";
import type { FailedJobSummary, MergeQueueRemovalEvent } from "./classify-ejection.ts";

export type GitHubClient = (
  method: string,
  apiPath: string,
  body?: unknown,
  headers?: Record<string, string>,
  options?: { readonly signal?: AbortSignal; readonly resendOnce?: boolean },
) => Promise<unknown>;

export interface GitHubAdapterConfig {
  readonly repository: string;
  readonly github?: GitHubClient | undefined;
  readonly token?: string | undefined;
  readonly apiUrl?: string | undefined;
  readonly fetchImpl?: typeof fetch | undefined;
}

interface PullRequestAuthor {
  readonly databaseId: number | null;
  readonly login: string;
  readonly type: string;
}

interface MergeQueueAddedEvent {
  readonly createdAt: string;
  readonly enqueuerLogin: string | null;
}

export interface PullRequestQueueRecord {
  readonly id: string;
  readonly number: number;
  readonly state: string;
  readonly isDraft: boolean;
  readonly isCrossRepository: boolean;
  readonly isInMergeQueue: boolean;
  readonly headRefName: string;
  readonly headRefOid: string;
  readonly baseRefName: string;
  readonly baseRefOid: string;
  readonly headRepositoryFullName: string | null;
  readonly baseRepositoryFullName: string | null;
  readonly mergeable: string | null;
  readonly mergeStateStatus: string | null;
  readonly createdAt: string;
  readonly updatedAt: string;
  readonly author: PullRequestAuthor | null;
  readonly labels: readonly string[];
  readonly labelsTruncated: boolean;
  readonly files: readonly string[];
  readonly filesTruncated: boolean;
  readonly removalEvents: readonly MergeQueueRemovalEvent[];
  readonly addedEvents: readonly MergeQueueAddedEvent[];
}

interface WorkflowRunJobsResult {
  readonly totalCount: number;
  readonly jobs: readonly FailedJobSummary[];
  readonly failedJobs: readonly FailedJobSummary[];
  readonly truncated: boolean;
}

interface CheckRunSummary {
  readonly name: string;
  readonly status: string;
  readonly conclusion: string | null;
  readonly detailsUrl: string | null;
}

interface OpenPullRequestsFilter {
  readonly headBranch?: string | undefined;
  readonly baseBranch?: string | undefined;
  readonly limit?: number | undefined;
}

export interface MergeQueueSnapshotReader {
  readPullRequestQueueState(prNumber: number): Promise<PullRequestQueueRecord | null>;
  readWorkflowRunJobs(runId: number, attempt?: number): Promise<WorkflowRunJobsResult>;
  readCommitCheckRuns(sha: string): Promise<readonly CheckRunSummary[]>;
  listOpenPullRequestsWithQueueState(
    filter?: OpenPullRequestsFilter,
  ): Promise<readonly PullRequestQueueRecord[]>;
}

const PR_QUEUE_FIELDS = `
  id
  number
  state
  isDraft
  isCrossRepository
  isInMergeQueue
  headRefName
  headRefOid
  baseRefName
  baseRefOid
  mergeable
  mergeStateStatus
  createdAt
  updatedAt
  headRepository { nameWithOwner }
  baseRepository { nameWithOwner }
  author {
    __typename
    login
    ... on User { databaseId }
    ... on Bot { databaseId }
  }
  labels(first: 50) {
    pageInfo { hasNextPage }
    nodes { name }
  }
  files(first: 100) {
    pageInfo { hasNextPage }
    nodes { path }
  }
  timelineItems(last: 25, itemTypes: [REMOVED_FROM_MERGE_QUEUE_EVENT, ADDED_TO_MERGE_QUEUE_EVENT]) {
    nodes {
      __typename
      ... on RemovedFromMergeQueueEvent {
        reason
        createdAt
        beforeCommit { oid }
      }
      ... on AddedToMergeQueueEvent {
        createdAt
        actor { __typename login }
        enqueuer { __typename login }
      }
    }
  }
`;

const PULL_REQUEST_QUEUE_STATE_QUERY = `query($owner: String!, $repo: String!, $number: Int!) {
  repository(owner: $owner, name: $repo) {
    pullRequest(number: $number) {
      ${PR_QUEUE_FIELDS}
    }
  }
}`;

const LIST_OPEN_PRS_QUEUE_STATE_QUERY = `query($owner: String!, $repo: String!, $headRefName: String, $baseRefName: String, $limit: Int!) {
  repository(owner: $owner, name: $repo) {
    pullRequests(states: [OPEN], headRefName: $headRefName, baseRefName: $baseRefName, first: $limit, orderBy: { field: UPDATED_AT, direction: DESC }) {
      nodes {
        ${PR_QUEUE_FIELDS}
      }
    }
  }
}`;

const FAILURE_JOB_CONCLUSIONS = new Set([
  "failure",
  "timed_out",
  "action_required",
  "startup_failure",
]);

interface RawGraphQlPrNode {
  readonly id?: string;
  readonly number?: number;
  readonly state?: string;
  readonly isDraft?: boolean;
  readonly isCrossRepository?: boolean;
  readonly isInMergeQueue?: boolean;
  readonly headRefName?: string;
  readonly headRefOid?: string;
  readonly baseRefName?: string;
  readonly baseRefOid?: string;
  readonly mergeable?: string | null;
  readonly mergeStateStatus?: string | null;
  readonly createdAt?: string;
  readonly updatedAt?: string;
  readonly headRepository?: { readonly nameWithOwner?: string } | null;
  readonly baseRepository?: { readonly nameWithOwner?: string } | null;
  readonly author?: {
    readonly __typename?: string;
    readonly login?: string;
    readonly databaseId?: number | null;
  } | null;
  readonly labels?: {
    readonly pageInfo?: { readonly hasNextPage?: boolean };
    readonly nodes?: readonly ({ readonly name?: string } | null)[];
  } | null;
  readonly files?: {
    readonly pageInfo?: { readonly hasNextPage?: boolean };
    readonly nodes?: readonly ({ readonly path?: string } | null)[];
  } | null;
  readonly timelineItems?: {
    readonly nodes?: readonly (
      | {
          readonly __typename?: string;
          readonly reason?: string | null;
          readonly createdAt?: string;
          readonly beforeCommit?: { readonly oid?: string | null } | null;
          readonly actor?: { readonly __typename?: string; readonly login?: string } | null;
          readonly enqueuer?: { readonly __typename?: string; readonly login?: string } | null;
        }
      | null
    )[];
  } | null;
}

export function splitRepository(repository: string): readonly [string, string] {
  const parts = repository.trim().split("/");
  if (parts.length !== 2 || !parts[0] || !parts[1]) {
    throw new Error(`Invalid repository "${repository}": expected "owner/name"`);
  }
  return [parts[0], parts[1]] as const;
}

export function resolveGitHubClient(config: GitHubAdapterConfig): GitHubClient {
  if (config.github) {
    return config.github;
  }
  if (!config.token) {
    throw new Error("GitHub adapter requires either a github client or a token");
  }
  return createGitHub({
    token: config.token,
    apiUrl: config.apiUrl,
    fetchImpl: config.fetchImpl,
    log: (line: string) => {
      process.stderr.write(`${line}\n`);
    },
  }) as GitHubClient;
}

function normalizeActorLogin(actor: { readonly __typename?: string; readonly login?: string }): string {
  const login = actor.login ?? "";
  if (actor.__typename === "Bot" && login && !login.endsWith("[bot]")) {
    return `${login}[bot]`;
  }
  return login;
}

function normalizePullRequestNode(node: RawGraphQlPrNode): PullRequestQueueRecord {
  const labels = (node.labels?.nodes ?? [])
    .map((entry) => entry?.name ?? "")
    .filter((name) => name.length > 0);
  const files = (node.files?.nodes ?? [])
    .map((entry) => entry?.path ?? "")
    .filter((path) => path.length > 0);

  const removalEvents: MergeQueueRemovalEvent[] = [];
  const addedEvents: MergeQueueAddedEvent[] = [];
  for (const item of node.timelineItems?.nodes ?? []) {
    if (!item) {
      continue;
    }
    if (item.__typename === "RemovedFromMergeQueueEvent") {
      removalEvents.push(
        Object.freeze({
          reason: String(item.reason ?? "").trim().toLowerCase(),
          beforeCommitOid: item.beforeCommit?.oid ?? null,
          createdAt: String(item.createdAt ?? ""),
        }),
      );
    } else if (item.__typename === "AddedToMergeQueueEvent") {
      const enqueuer = item.actor ?? item.enqueuer ?? null;
      addedEvents.push(
        Object.freeze({
          createdAt: String(item.createdAt ?? ""),
          enqueuerLogin: enqueuer ? normalizeActorLogin(enqueuer) : null,
        }),
      );
    }
  }

  return Object.freeze({
    id: String(node.id ?? ""),
    number: Number(node.number ?? 0),
    state: String(node.state ?? ""),
    isDraft: Boolean(node.isDraft),
    isCrossRepository: Boolean(node.isCrossRepository),
    isInMergeQueue: Boolean(node.isInMergeQueue),
    headRefName: String(node.headRefName ?? ""),
    headRefOid: String(node.headRefOid ?? ""),
    baseRefName: String(node.baseRefName ?? ""),
    baseRefOid: String(node.baseRefOid ?? ""),
    headRepositoryFullName: node.headRepository?.nameWithOwner ?? null,
    baseRepositoryFullName: node.baseRepository?.nameWithOwner ?? null,
    mergeable: node.mergeable ?? null,
    mergeStateStatus: node.mergeStateStatus ?? null,
    createdAt: String(node.createdAt ?? ""),
    updatedAt: String(node.updatedAt ?? ""),
    author: node.author
      ? Object.freeze({
          databaseId: node.author.databaseId ?? null,
          login: normalizeActorLogin(node.author),
          type: String(node.author.__typename ?? ""),
        })
      : null,
    labels: Object.freeze(labels),
    labelsTruncated: Boolean(node.labels?.pageInfo?.hasNextPage),
    files: Object.freeze(files),
    filesTruncated: Boolean(node.files?.pageInfo?.hasNextPage),
    removalEvents: Object.freeze(removalEvents),
    addedEvents: Object.freeze(addedEvents),
  });
}

export function createGitHubQueueReader(config: GitHubAdapterConfig): MergeQueueSnapshotReader {
  const [owner, repo] = splitRepository(config.repository);
  const github = resolveGitHubClient(config);
  const queryGraphQL = graphQLReader(github);

  return Object.freeze({
    async readPullRequestQueueState(prNumber: number): Promise<PullRequestQueueRecord | null> {
      const data = (await queryGraphQL(PULL_REQUEST_QUEUE_STATE_QUERY, {
        owner,
        repo,
        number: prNumber,
      })) as {
        readonly repository?: { readonly pullRequest?: RawGraphQlPrNode | null } | null;
      } | null;
      const node = data?.repository?.pullRequest;
      return node ? normalizePullRequestNode(node) : null;
    },

    async readWorkflowRunJobs(runId: number, attempt?: number): Promise<WorkflowRunJobsResult> {
      const basePath =
        attempt !== undefined && attempt >= 1
          ? `/repos/${owner}/${repo}/actions/runs/${runId}/attempts/${attempt}/jobs`
          : `/repos/${owner}/${repo}/actions/runs/${runId}/jobs`;
      const jobs: FailedJobSummary[] = [];
      const maxPages = 10;
      let totalCount: number | null = null;
      for (let page = 1; page <= maxPages; page += 1) {
        const payload = (await github("GET", `${basePath}?per_page=100&page=${page}`)) as {
          readonly total_count?: number;
          readonly jobs?: readonly { readonly name?: string; readonly conclusion?: string | null }[];
        } | null;
        const rawJobs = Array.isArray(payload?.jobs) ? payload.jobs : [];
        if (typeof payload?.total_count === "number") {
          totalCount = payload.total_count;
        }
        for (const job of rawJobs) {
          jobs.push(
            Object.freeze({
              name: String(job.name ?? ""),
              conclusion: String(job.conclusion ?? ""),
            }),
          );
        }
        if (rawJobs.length < 100 || (totalCount !== null && jobs.length >= totalCount)) {
          break;
        }
      }
      const effectiveTotal = totalCount ?? jobs.length;
      const failedJobs = jobs.filter((job) =>
        FAILURE_JOB_CONCLUSIONS.has(job.conclusion.trim().toLowerCase()),
      );
      return Object.freeze({
        totalCount: effectiveTotal,
        jobs: Object.freeze(jobs),
        failedJobs: Object.freeze(failedJobs),
        truncated: effectiveTotal > jobs.length,
      });
    },

    async readCommitCheckRuns(sha: string): Promise<readonly CheckRunSummary[]> {
      const results: CheckRunSummary[] = [];
      const maxPages = 10;
      for (let page = 1; page <= maxPages; page += 1) {
        const payload = (await github(
          "GET",
          `/repos/${owner}/${repo}/commits/${encodeURIComponent(sha)}/check-runs?per_page=100&page=${page}`,
        )) as {
          readonly total_count?: number;
          readonly check_runs?: readonly {
            readonly name?: string;
            readonly status?: string;
            readonly conclusion?: string | null;
            readonly details_url?: string | null;
          }[];
        } | null;
        const batch = Array.isArray(payload?.check_runs) ? payload.check_runs : [];
        for (const run of batch) {
          results.push(
            Object.freeze({
              name: String(run.name ?? ""),
              status: String(run.status ?? ""),
              conclusion: run.conclusion ?? null,
              detailsUrl: run.details_url ?? null,
            }),
          );
        }
        if (
          batch.length < 100 ||
          (typeof payload?.total_count === "number" && results.length >= payload.total_count)
        ) {
          break;
        }
      }
      return Object.freeze(results);
    },

    async listOpenPullRequestsWithQueueState(
      filter: OpenPullRequestsFilter = {},
    ): Promise<readonly PullRequestQueueRecord[]> {
      const rawLimit = filter.limit ?? 50;
      const limit = Number.isFinite(rawLimit) ? Math.min(100, Math.max(1, Math.trunc(rawLimit))) : 50;
      const data = (await queryGraphQL(LIST_OPEN_PRS_QUEUE_STATE_QUERY, {
        owner,
        repo,
        headRefName: filter.headBranch ?? null,
        baseRefName: filter.baseBranch ?? null,
        limit,
      })) as {
        readonly repository?: {
          readonly pullRequests?: { readonly nodes?: readonly (RawGraphQlPrNode | null)[] } | null;
        } | null;
      } | null;
      const nodes = data?.repository?.pullRequests?.nodes ?? [];
      return Object.freeze(
        nodes.filter((node): node is RawGraphQlPrNode => node !== null).map(normalizePullRequestNode),
      );
    },
  });
}
