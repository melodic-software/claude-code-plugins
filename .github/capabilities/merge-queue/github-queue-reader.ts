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

export function isForeignPullRequest(pr: PullRequestQueueRecord, repository: string): boolean {
  return (
    pr.isCrossRepository ||
    (repository.length > 0 &&
      (pr.headRepositoryFullName !== repository || pr.baseRepositoryFullName !== repository))
  );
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
    pageInfo { hasNextPage endCursor }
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

const PR_QUEUE_LIST_FIELDS = `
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
  labels(first: 25) {
    pageInfo { hasNextPage }
    nodes { name }
  }
  timelineItems(last: 15, itemTypes: [REMOVED_FROM_MERGE_QUEUE_EVENT, ADDED_TO_MERGE_QUEUE_EVENT]) {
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

const PULL_REQUEST_FILES_PAGE_QUERY = `query($owner: String!, $repo: String!, $number: Int!, $after: String!) {
  repository(owner: $owner, name: $repo) {
    pullRequest(number: $number) {
      files(first: 100, after: $after) {
        pageInfo {
          hasNextPage
          endCursor
        }
        nodes {
          path
        }
      }
    }
  }
}`;

const LIST_OPEN_PRS_QUEUE_STATE_QUERY = `query($owner: String!, $repo: String!, $headRefName: String, $baseRefName: String, $first: Int!, $after: String) {
  repository(owner: $owner, name: $repo) {
    pullRequests(states: [OPEN], headRefName: $headRefName, baseRefName: $baseRefName, first: $first, after: $after, orderBy: { field: UPDATED_AT, direction: DESC }) {
      pageInfo {
        hasNextPage
        endCursor
      }
      nodes {
        ${PR_QUEUE_LIST_FIELDS}
      }
    }
  }
}`;

const LIST_PAGE_SIZE = 20;
const MAX_LIST_PAGES = 10;
const MAX_PR_FILE_PAGES = 30;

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
    readonly pageInfo?: {
      readonly hasNextPage?: boolean;
      readonly endCursor?: string | null;
    } | null;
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

type CreateGitHubClient = (
  options: Pick<GitHubAdapterConfig, "token" | "apiUrl" | "fetchImpl"> & {
    readonly log: (line: string) => void;
  },
) => GitHubClient;

export function resolveGitHubClient(config: GitHubAdapterConfig): GitHubClient {
  if (config.github) {
    return config.github;
  }
  if (!config.token) {
    throw new Error("GitHub adapter requires either a github client or a token");
  }
  return (createGitHub as CreateGitHubClient)({
    token: config.token,
    apiUrl: config.apiUrl,
    fetchImpl: config.fetchImpl,
    log: (line: string) => {
      process.stderr.write(`${line}\n`);
    },
  });
}

function normalizeActorLogin(actor: { readonly __typename?: string; readonly login?: string }): string {
  const login = actor.login ?? "";
  if (actor.__typename === "Bot" && login && !login.endsWith("[bot]")) {
    return `${login}[bot]`;
  }
  return login;
}

type RawTimelineNode = NonNullable<
  NonNullable<NonNullable<RawGraphQlPrNode["timelineItems"]>["nodes"]>[number]
>;

function toRemovalEvent(item: RawTimelineNode): MergeQueueRemovalEvent {
  return Object.freeze({
    reason: String(item.reason ?? "").trim().toLowerCase(),
    beforeCommitOid: item.beforeCommit?.oid ?? null,
    createdAt: String(item.createdAt ?? ""),
  });
}

function toAddedEvent(item: RawTimelineNode): MergeQueueAddedEvent {
  const enqueuer = item.actor ?? item.enqueuer ?? null;
  return Object.freeze({
    createdAt: String(item.createdAt ?? ""),
    enqueuerLogin: enqueuer ? normalizeActorLogin(enqueuer) : null,
  });
}

function extractTimelineQueueEvents(
  nodes: NonNullable<RawGraphQlPrNode["timelineItems"]>["nodes"],
): {
  readonly removalEvents: readonly MergeQueueRemovalEvent[];
  readonly addedEvents: readonly MergeQueueAddedEvent[];
} {
  const removalEvents: MergeQueueRemovalEvent[] = [];
  const addedEvents: MergeQueueAddedEvent[] = [];
  for (const item of nodes ?? []) {
    if (!item) {
      continue;
    }
    if (item.__typename === "RemovedFromMergeQueueEvent") {
      removalEvents.push(toRemovalEvent(item));
    } else if (item.__typename === "AddedToMergeQueueEvent") {
      addedEvents.push(toAddedEvent(item));
    }
  }
  return {
    removalEvents: Object.freeze(removalEvents),
    addedEvents: Object.freeze(addedEvents),
  };
}

function normalizePullRequestAuthor(
  author: RawGraphQlPrNode["author"],
): PullRequestQueueRecord["author"] {
  if (!author) {
    return null;
  }
  return Object.freeze({
    databaseId: author.databaseId ?? null,
    login: normalizeActorLogin(author),
    type: String(author.__typename ?? ""),
  });
}

function extractNodeStrings<T>(
  nodes: readonly (T | null)[] | undefined,
  pick: (entry: T | null) => string | undefined,
): readonly string[] {
  return Object.freeze(
    (nodes ?? []).map((entry) => pick(entry) ?? "").filter((value) => value.length > 0),
  );
}

interface PullRequestFilesResult {
  readonly files: readonly string[];
  readonly filesTruncated: boolean;
}

function normalizeCursor(rawCursor: string | null | undefined): string | null {
  return typeof rawCursor === "string" && rawCursor.length > 0 ? rawCursor : null;
}

function normalizePullRequestNode(
  node: RawGraphQlPrNode,
  filesOverride?: PullRequestFilesResult,
): PullRequestQueueRecord {
  const { removalEvents, addedEvents } = extractTimelineQueueEvents(node.timelineItems?.nodes);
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
    author: normalizePullRequestAuthor(node.author),
    labels: extractNodeStrings(node.labels?.nodes, (entry) => entry?.name),
    labelsTruncated: Boolean(node.labels?.pageInfo?.hasNextPage),
    files:
      filesOverride?.files ?? extractNodeStrings(node.files?.nodes, (entry) => entry?.path),
    filesTruncated:
      filesOverride?.filesTruncated ?? Boolean(node.files?.pageInfo?.hasNextPage),
    removalEvents,
    addedEvents,
  });
}

async function fetchWorkflowRunJobPage(
  github: GitHubClient,
  basePath: string,
  page: number,
): Promise<{ readonly jobs: readonly FailedJobSummary[]; readonly totalCount: number | null }> {
  const payload = (await github("GET", `${basePath}?per_page=100&page=${page}`)) as {
    readonly total_count?: number;
    readonly jobs?: readonly { readonly name?: string; readonly conclusion?: string | null }[];
  } | null;
  const rawJobs = Array.isArray(payload?.jobs) ? payload.jobs : [];
  const jobs = rawJobs.map((job) =>
    Object.freeze({
      name: String(job.name ?? ""),
      conclusion: String(job.conclusion ?? ""),
    }),
  );
  const totalCount = typeof payload?.total_count === "number" ? payload.total_count : null;
  return { jobs, totalCount };
}

async function fetchCommitCheckRunPage(
  github: GitHubClient,
  basePath: string,
  page: number,
): Promise<{ readonly runs: readonly CheckRunSummary[]; readonly totalCount: number | null }> {
  const payload = (await github("GET", `${basePath}?per_page=100&page=${page}`)) as {
    readonly total_count?: number;
    readonly check_runs?: readonly {
      readonly name?: string;
      readonly status?: string;
      readonly conclusion?: string | null;
      readonly details_url?: string | null;
    }[];
  } | null;
  const batch = Array.isArray(payload?.check_runs) ? payload.check_runs : [];
  const runs = batch.map((run) =>
    Object.freeze({
      name: String(run.name ?? ""),
      status: String(run.status ?? ""),
      conclusion: run.conclusion ?? null,
      detailsUrl: run.details_url ?? null,
    }),
  );
  const totalCount = typeof payload?.total_count === "number" ? payload.total_count : null;
  return { runs, totalCount };
}

interface OpenPullRequestsPageResult {
  readonly records: readonly PullRequestQueueRecord[];
  readonly hasNextPage: boolean;
  readonly endCursor: string | null;
}

async function fetchOpenPullRequestsPage(
  queryGraphQL: ReturnType<typeof graphQLReader>,
  variables: {
    readonly owner: string;
    readonly repo: string;
    readonly headRefName: string | null;
    readonly baseRefName: string | null;
    readonly first: number;
    readonly after: string | null;
  },
): Promise<OpenPullRequestsPageResult> {
  const data = (await queryGraphQL(LIST_OPEN_PRS_QUEUE_STATE_QUERY, variables)) as {
    readonly repository?: {
      readonly pullRequests?: {
        readonly pageInfo?: {
          readonly hasNextPage?: boolean;
          readonly endCursor?: string | null;
        } | null;
        readonly nodes?: readonly (RawGraphQlPrNode | null)[];
      } | null;
    } | null;
  } | null;
  const connection = data?.repository?.pullRequests;
  const rawNodes = Array.isArray(connection?.nodes) ? connection.nodes : [];
  const records = rawNodes
    .filter((node): node is RawGraphQlPrNode => node !== null && node !== undefined)
    .slice(0, variables.first)
    .map((node) => normalizePullRequestNode(node));
  const endCursor = normalizeCursor(connection?.pageInfo?.endCursor);
  return {
    records,
    hasNextPage: Boolean(connection?.pageInfo?.hasNextPage),
    endCursor,
  };
}

interface PullRequestFilesPage {
  readonly nodes: readonly ({ readonly path?: string } | null)[];
  readonly hasNextPage: boolean;
  readonly endCursor: string | null;
}

async function fetchPullRequestFilesPage(
  queryGraphQL: ReturnType<typeof graphQLReader>,
  variables: {
    readonly owner: string;
    readonly repo: string;
    readonly number: number;
    readonly after: string;
  },
): Promise<PullRequestFilesPage | null> {
  const data = (await queryGraphQL(PULL_REQUEST_FILES_PAGE_QUERY, variables)) as {
    readonly repository?: {
      readonly pullRequest?: {
        readonly files?: RawGraphQlPrNode["files"];
      } | null;
    } | null;
  } | null;
  const connection = data?.repository?.pullRequest?.files;
  if (!connection) {
    return null;
  }
  return {
    nodes: Array.isArray(connection.nodes) ? connection.nodes : [],
    hasNextPage: Boolean(connection.pageInfo?.hasNextPage),
    endCursor: normalizeCursor(connection.pageInfo?.endCursor),
  };
}

function appendUniquePaths(
  target: string[],
  seenPaths: Set<string>,
  nodes: readonly ({ readonly path?: string } | null)[] | undefined,
): void {
  for (const path of extractNodeStrings(nodes, (entry) => entry?.path)) {
    if (!seenPaths.has(path)) {
      seenPaths.add(path);
      target.push(path);
    }
  }
}

async function paginatePullRequestFiles(
  queryGraphQL: ReturnType<typeof graphQLReader>,
  target: { readonly owner: string; readonly repo: string; readonly number: number },
  initialConnection: RawGraphQlPrNode["files"],
): Promise<PullRequestFilesResult> {
  const files: string[] = [];
  const seenPaths = new Set<string>();
  appendUniquePaths(files, seenPaths, initialConnection?.nodes);

  let hasNextPage = Boolean(initialConnection?.pageInfo?.hasNextPage);
  let cursor = normalizeCursor(initialConnection?.pageInfo?.endCursor);
  const seenCursors = new Set<string>();

  for (let page = 2; hasNextPage && page <= MAX_PR_FILE_PAGES; page += 1) {
    if (cursor === null || seenCursors.has(cursor)) {
      return { files: Object.freeze(files), filesTruncated: true };
    }
    seenCursors.add(cursor);
    const nextPage = await fetchPullRequestFilesPage(queryGraphQL, {
      owner: target.owner,
      repo: target.repo,
      number: target.number,
      after: cursor,
    });
    if (nextPage === null) {
      return { files: Object.freeze(files), filesTruncated: true };
    }
    appendUniquePaths(files, seenPaths, nextPage.nodes);
    hasNextPage = nextPage.hasNextPage;
    cursor = nextPage.endCursor;
  }

  return {
    files: Object.freeze(files),
    filesTruncated: hasNextPage,
  };
}

function appendUniqueRecords(
  target: PullRequestQueueRecord[],
  incoming: readonly PullRequestQueueRecord[],
  seenPrNumbers: Set<number>,
  limit: number,
): void {
  for (const record of incoming) {
    if (target.length >= limit) {
      break;
    }
    if (record.number > 0) {
      if (seenPrNumbers.has(record.number)) {
        continue;
      }
      seenPrNumbers.add(record.number);
    }
    target.push(record);
  }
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
      if (!node) {
        return null;
      }
      const filesResult = await paginatePullRequestFiles(
        queryGraphQL,
        { owner, repo, number: prNumber },
        node.files,
      );
      return normalizePullRequestNode(node, filesResult);
    },

    async readWorkflowRunJobs(runId: number, attempt?: number): Promise<WorkflowRunJobsResult> {
      const basePath =
        attempt !== undefined && attempt >= 1
          ? `/repos/${owner}/${repo}/actions/runs/${runId}/attempts/${attempt}/jobs`
          : `/repos/${owner}/${repo}/actions/runs/${runId}/jobs`;
      const jobs: FailedJobSummary[] = [];
      let totalCount: number | null = null;
      for (let page = 1; page <= 10; page += 1) {
        const batch = await fetchWorkflowRunJobPage(github, basePath, page);
        if (batch.totalCount !== null) {
          totalCount = batch.totalCount;
        }
        jobs.push(...batch.jobs);
        if (batch.jobs.length < 100 || (totalCount !== null && jobs.length >= totalCount)) {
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
      const basePath = `/repos/${owner}/${repo}/commits/${encodeURIComponent(sha)}/check-runs`;
      const results: CheckRunSummary[] = [];
      for (let page = 1; page <= 10; page += 1) {
        const batch = await fetchCommitCheckRunPage(github, basePath, page);
        results.push(...batch.runs);
        if (
          batch.runs.length < 100 ||
          (batch.totalCount !== null && results.length >= batch.totalCount)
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
      const records: PullRequestQueueRecord[] = [];
      let cursor: string | null = null;
      const seenCursors = new Set<string>();
      const seenPrNumbers = new Set<number>();

      for (let pageIndex = 0; pageIndex < MAX_LIST_PAGES && records.length < limit; pageIndex += 1) {
        const remaining = limit - records.length;
        const page = await fetchOpenPullRequestsPage(queryGraphQL, {
          owner,
          repo,
          headRefName: filter.headBranch ?? null,
          baseRefName: filter.baseBranch ?? null,
          first: Math.min(LIST_PAGE_SIZE, remaining),
          after: cursor,
        });
        appendUniqueRecords(records, page.records, seenPrNumbers, limit);
        if (
          page.records.length === 0 ||
          !page.hasNextPage ||
          page.endCursor === null ||
          seenCursors.has(page.endCursor)
        ) {
          break;
        }
        seenCursors.add(page.endCursor);
        cursor = page.endCursor;
      }

      return Object.freeze(records);
    },
  });
}
