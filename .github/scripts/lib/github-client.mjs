import { createHash } from "node:crypto";
import { mkdirSync, readFileSync, renameSync, writeFileSync } from "node:fs";
import { join } from "node:path";

import {
  rateLimitLatch,
  SERVER_RETRY_BUDGET_MS,
} from "../../actions/log-api-budget/rate-guard.mjs";
import {
  detailSuffix,
  GITHUB_API_URL,
  GitHubError,
  isFault,
  paginate,
  requestGitHub,
  responseDetail,
} from "./github-request-core.mjs";
import {
  ATTEMPT_TIMEOUT_MS,
  brokenText,
  errorLabel,
  isGraphQLRead,
  networkFailure,
  RESEND_ONCE,
  retryRequest,
} from "./retry-core.mjs";

const SERVER_RETRY_DELAYS_MS = [2000, 4000];

export {
  detailSuffix,
  errorLabel,
  GitHubError,
  isFault,
  isGraphQLRead as graphqlQuery,
  networkFailure,
  paginate,
  RESEND_ONCE,
  responseDetail,
};

export function retryServerErrors(fetchImpl, options = {}) {
  const {
    sleep,
    random,
    log,
    now,
    attemptTimeoutMs = ATTEMPT_TIMEOUT_MS,
    latch = rateLimitLatch,
    resendLimited = false,
    floorGraceMs = 0,
  } = options;
  return retryRequest(fetchImpl, {
    delaysMs: SERVER_RETRY_DELAYS_MS,
    attemptTimeoutMs,
    checkBrokenBody: true,
    retryBudgetMs: SERVER_RETRY_BUDGET_MS,
    latch,
    resendLimited,
    floorGraceMs,
    sleep,
    random,
    log,
    now,
  });
}

// A 304 replays the kept file as GitHub's answer. Name a directory under RUNNER_TEMP, and only on steps that run before any step that runs pull request or model code.
// https://docs.github.com/en/rest/using-the-rest-api/best-practices-for-using-the-rest-api#use-conditional-requests
export function readStore(dir = "") {
  const kept = new Map();
  const file = (key) => join(dir, `${key}.json`);
  return {
    get(key, url) {
      if (!kept.has(key) && dir) {
        try {
          const entry = JSON.parse(readFileSync(file(key), "utf8"));
          new Headers(entry.headers);
          if (
            entry.url === url &&
            typeof entry.etag === "string" &&
            typeof entry.body === "string"
          ) {
            kept.set(key, entry);
          }
        } catch {}
      }
      return kept.get(key);
    },
    set(key, entry) {
      kept.set(key, entry);
      if (dir) {
        try {
          mkdirSync(dir, { recursive: true });
          const temp = `${file(key)}.${process.pid}.tmp`;
          writeFileSync(temp, JSON.stringify(entry), { mode: 0o600 });
          renameSync(temp, file(key));
        } catch {}
      }
    },
  };
}

const headerOf = (headers, name) =>
  typeof headers?.get === "function"
    ? (headers.get(name) ?? undefined)
    : Object.entries(headers ?? {}).find(([key]) => key.toLowerCase() === name)?.[1];
const withHeader = (headers, name, value) => {
  if (typeof headers?.get !== "function") {
    return { ...headers, [name]: value };
  }
  const next = new Headers(headers);
  next.set(name, value);
  return next;
};

function conditionalReadKey(url, init) {
  if ((init.method ?? "GET") !== "GET" || headerOf(init.headers, "if-none-match") !== undefined)
    return null;
  const auth = headerOf(init.headers, "authorization") ?? "";
  const accept = headerOf(init.headers, "accept") ?? "";
  return createHash("sha256").update(`${auth}\n${accept}\n${url}`).digest("hex");
}

function replayNotModified(kept, response) {
  const headers = new Headers(kept.headers);
  response.headers?.forEach?.((value, name) => {
    if (name.startsWith("x-ratelimit-")) headers.set(name, value);
  });
  return new Response(kept.body, { status: 200, headers });
}

export function conditionalReads(send, store = readStore()) {
  return async function read(url, init = {}) {
    const key = conditionalReadKey(url, init);
    const kept = key === null ? undefined : store.get(key, String(url));
    const response = await send(
      url,
      kept === undefined
        ? init
        : { ...init, headers: withHeader(init.headers, "If-None-Match", kept.etag) },
    );
    if (kept !== undefined && response.status === 304) return replayNotModified(kept, response);
    const etag = response.headers?.get?.("etag");
    if (key !== null && etag && response.status === 200) {
      const body = await response.clone().text();
      if (!brokenText(body, response.headers.get("content-type"))) {
        store.set(key, { url: String(url), etag, body, headers: [...response.headers] });
      }
    }
    return response;
  };
}

export const ETAG = Symbol.for("github.etag");

function parseGitHubJsonBody({ text, response, method, apiPath, keepGraphQLErrors }) {
  if (text === "") return null;
  const json = JSON.parse(text);
  if (!keepGraphQLErrors && Array.isArray(json?.errors) && json.errors.length > 0) {
    throw new GitHubError(response.status, `${method} ${apiPath} (GraphQL errors)`);
  }
  if (Array.isArray(json)) {
    Object.defineProperty(json, Symbol.for("github.link"), { value: response.headers.get("link") });
  }
  const etag = response.headers.get("etag");
  if (etag && json !== null && typeof json === "object") {
    Object.defineProperty(json, ETAG, { value: etag });
  }
  return json;
}

export function createGitHub({
  token,
  apiUrl = GITHUB_API_URL,
  fetchImpl = fetch,
  onResponse,
  keepGraphQLErrors = false,
  sleep,
  random,
  log,
  now,
  attemptTimeoutMs,
  latch,
  store = readStore(process.env.GITHUB_READ_STORE ?? ""),
}) {
  const send = conditionalReads(
    retryServerErrors(fetchImpl, {
      sleep,
      random,
      log,
      now,
      attemptTimeoutMs,
      latch,
      resendLimited: true,
    }),
    store,
  );
  return async function github(
    method,
    apiPath,
    body,
    headers = {},
    { signal, resendOnce = false } = {},
  ) {
    const response = await requestGitHub({
      send,
      url: `${apiUrl}${apiPath}`,
      method,
      token,
      body,
      headers,
      initExtra: { [RESEND_ONCE]: resendOnce, ...(signal === undefined ? {} : { signal }) },
      onResponse,
      errorLabel: `${method} ${apiPath}`,
    });
    const text = await response.text();
    if (headers.Accept !== undefined && !headers.Accept.includes("json")) return text;
    return parseGitHubJsonBody({ text, response, method, apiPath, keepGraphQLErrors });
  };
}

export const COMMIT_PULLS_QUERY = `query($owner: String!, $name: String!, $oid: GitObjectID!) {
  repository(owner: $owner, name: $name) {
    object(oid: $oid) {
      ... on Commit {
        associatedPullRequests(first: 100) {
          pageInfo { hasNextPage }
          nodes {
            number state isDraft mergedAt headRefName headRefOid baseRefName baseRefOid
            headRepository { nameWithOwner }
            author { __typename login ... on User { databaseId } ... on Bot { databaseId } }
            labels(first: 100) { nodes { name } pageInfo { hasNextPage } }
          }
        }
      }
    }
  }
}`;

export function commitPullsFromGraphQL(data) {
  const list = data?.repository?.object?.associatedPullRequests;
  if (
    !Array.isArray(list?.nodes) ||
    !Object.is(list.pageInfo?.hasNextPage, false) ||
    list.nodes.some(
      (node) =>
        !Array.isArray(node?.labels?.nodes) || !Object.is(node.labels.pageInfo?.hasNextPage, false),
    )
  ) {
    const pastPage =
      Object.is(list?.pageInfo?.hasNextPage, true) ||
      (Array.isArray(list?.nodes) &&
        list.nodes.some((node) => Object.is(node?.labels?.pageInfo?.hasNextPage, true)));
    throw Object.assign(
      new Error("the commit's pull requests could not be read through GraphQL"),
      pastPage ? {} : { incomplete: true },
    );
  }
  return list.nodes.map((node) => ({
    number: node.number,
    state: node.state === "OPEN" ? "open" : "closed",
    draft: node.isDraft,
    merged_at: node.mergedAt ?? null,
    user: node.author
      ? {
          id: node.author.databaseId ?? null,
          login: node.author.__typename === "Bot" ? `${node.author.login}[bot]` : node.author.login,
          type: node.author.__typename,
        }
      : null,
    labels: node.labels.nodes.map((label) => ({ name: label.name })),
    head: {
      sha: node.headRefOid,
      ref: node.headRefName,
      repo: node.headRepository ? { full_name: node.headRepository.nameWithOwner } : null,
    },
    base: { ref: node.baseRefName, sha: node.baseRefOid },
  }));
}

export async function commitPulls({
  repository,
  sha,
  readRest,
  readGraphQL,
  log = (line) => process.stdout.write(`${line}\n`),
  timeoutMs = ATTEMPT_TIMEOUT_MS,
}) {
  try {
    const pulls = await readRest();
    if (Array.isArray(pulls)) {
      return pulls;
    }
    throw new Error("the answer is not a list");
  } catch (error) {
    if (Object.is(error?.fallback, false)) {
      throw error;
    }
    log(
      `::warning::the REST read of ${sha}'s pull requests failed (${errorLabel(error)}${Number.isInteger(error?.status) ? ` ${error.status}` : ""}); reading them through GraphQL`,
    );
    const [owner, name] = repository.split("/");
    return commitPullsFromGraphQL(
      await readGraphQL(
        COMMIT_PULLS_QUERY,
        { owner, name, oid: sha },
        AbortSignal.timeout(timeoutMs),
      ),
    );
  }
}

export const graphQLReader = (github) => async (query, variables, signal) =>
  (await github("POST", "/graphql", { query, variables }, {}, { signal }))?.data;
