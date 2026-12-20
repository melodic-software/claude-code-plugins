import assert from "node:assert/strict";
import { test } from "node:test";

import { createRateLimitLatch } from "../../actions/log-api-budget/rate-guard.mjs";
import * as githubClient from "./github-client.mjs";
import { errorLabel, isGraphQLRead, networkFailure, RESEND_ONCE, retryRequest } from "./retry-core.mjs";
import * as retryFetchModule from "./retry-fetch.mjs";

const dropped = () => Object.assign(new TypeError("fetch failed"), { cause: { code: "ECONNRESET", message: "Bearer ghs_secret" } });
const quietLatch = () => createRateLimitLatch({ log: () => {}, fail: () => {}, limits: () => ({}), stopFile: null });

test("retry-fetch and github-client import shared predicates from retry-core and retryApi is removed", () => {
  assert.equal(retryFetchModule.isGraphQLRead, isGraphQLRead);
  assert.equal(retryFetchModule.networkError, networkFailure);
  assert.equal(retryFetchModule.errorLabel, errorLabel);
  assert.equal(githubClient.graphqlQuery, isGraphQLRead);
  assert.equal(githubClient.networkFailure, networkFailure);
  assert.equal(githubClient.errorLabel, errorLabel);
  assert.equal(githubClient.RESEND_ONCE, RESEND_ONCE);
  assert.equal("retryApi" in retryFetchModule, false);
});

test("networkFailure and errorLabel classify failures without leaking error messages", () => {
  assert.equal(networkFailure(dropped()), true);
  assert.equal(networkFailure(new DOMException("aborted", "TimeoutError")), true);
  assert.equal(networkFailure(new DOMException("aborted", "AbortError")), true);
  assert.equal(networkFailure(new TypeError("invalid header")), false);
  assert.equal(networkFailure(new Error("boom")), false);
  assert.equal(errorLabel(dropped()), "TypeError ECONNRESET");
  assert.doesNotMatch(errorLabel(dropped()), /ghs_secret/);
  assert.equal(errorLabel(new TypeError("Bearer secret-token")), "TypeError");
});

const GRAPHQL_CASES = [
  { name: "named query without operationName", method: "POST", path: "/graphql", body: { query: "query($n: Int!) { repository { issue(number: $n) { title } } }" }, resend: true },
  { name: "anonymous query", method: "POST", path: "/graphql", body: { query: "query { viewer { login } }" }, resend: true },
  { name: "shorthand query", method: "POST", path: "/graphql", body: { query: "{ viewer { login } }" }, resend: true },
  { name: "commented query", method: "POST", path: "/graphql", body: { query: "# note\nquery { viewer { login } }" }, resend: true },
  { name: "commented shorthand query", method: "POST", path: "/graphql", body: { query: "# note\n{ viewer { login } }" }, resend: true },
  { name: "mutation", method: "POST", path: "/graphql", body: { query: "mutation { addStar(input: {}) { clientMutationId } }" }, resend: false },
  { name: "subscription", method: "POST", path: "/graphql", body: { query: "subscription { commentAdded { id } }" }, resend: false },
  { name: "mixed query and mutation document", method: "POST", path: "/graphql", body: { query: "query A { x } mutation B { y }" }, resend: false },
  { name: "mutation after hash in string literal", method: "POST", path: "/graphql", body: { query: 'query A { x(s: "#") } mutation B { y }' }, resend: false },
  { name: "query with operationName", method: "POST", path: "/graphql", body: { query: "query Q { viewer { login } }", operationName: "Q" }, resend: false },
  { name: "mixed document with operationName", method: "POST", path: "/graphql", body: { query: "query Q { x } mutation M { y }", operationName: "M" }, resend: false },
  { name: "query with null operationName", method: "POST", path: "/graphql", body: { query: "query { viewer { login } }", operationName: null }, resend: false },
  { name: "non-POST method to /graphql", method: "PUT", path: "/graphql", body: { query: "query { viewer { login } }" }, resend: false },
  { name: "POST to non-graphql endpoint with query body", method: "POST", path: "/repos/o/r/issues", body: { query: "query { viewer { login } }" }, resend: false },
];

function makeFirstFailureFetch(failure) {
  let calls = 0;
  const fetchImpl = async () => {
    calls += 1;
    if (calls === 1) {
      if (failure === "network") throw dropped();
      return new Response("{}", { status: 502 });
    }
    return new Response('{"data":{"ok":true}}', { status: 200, headers: { "content-type": "application/json" } });
  };
  return { fetchImpl, count: () => calls };
}

async function runCaseThroughEntryPoint({ entry, testCase, failure }) {
  const { fetchImpl, count } = makeFirstFailureFetch(failure);
  const url = `https://api.example${testCase.path}`;
  const rawInit = { method: testCase.method, body: JSON.stringify(testCase.body) };
  const opts = { sleep: async () => {}, random: () => 0, log: () => {} };
  if (entry === "retryRequest") {
    const send = retryRequest(fetchImpl, opts);
    await send(url, rawInit).catch(() => {});
  } else if (entry === "retryFetch") {
    const send = retryFetchModule.retryFetch(fetchImpl, opts);
    await send(url, rawInit).catch(() => {});
  } else if (entry === "retryServerErrors") {
    const send = githubClient.retryServerErrors(fetchImpl, { ...opts, latch: quietLatch() });
    await send(url, rawInit).catch(() => {});
  } else if (entry === "createGitHub") {
    const github = githubClient.createGitHub({ token: "t", apiUrl: "https://api.example", fetchImpl, latch: quietLatch(), ...opts });
    await github(testCase.method, testCase.path, testCase.body).catch(() => {});
  }
  return count() > 1;
}

test("every client entry point makes the same resend decision across GraphQL read, mutation, operationName, and method cases", async () => {
  const entries = ["retryRequest", "retryFetch", "retryServerErrors", "createGitHub"];
  for (const testCase of GRAPHQL_CASES) {
    const url = `https://api.example${testCase.path}`;
    const init = { method: testCase.method, body: JSON.stringify(testCase.body) };
    assert.equal(isGraphQLRead(url, init), testCase.resend, `isGraphQLRead: ${testCase.name}`);
    assert.equal(githubClient.graphqlQuery(url, init), testCase.resend, `graphqlQuery: ${testCase.name}`);
    for (const failure of ["network", "502"]) {
      const decisions = [];
      for (const entry of entries) {
        decisions.push([entry, await runCaseThroughEntryPoint({ entry, testCase, failure })]);
      }
      for (const [entry, resent] of decisions) {
        assert.equal(resent, testCase.resend, `${entry} (${failure}): ${testCase.name}`);
      }
    }
  }
});

test("isGraphQLRead returns false for unparsable JSON bodies across raw retry entry points", async () => {
  const init = { method: "POST", body: "{not json" };
  assert.equal(isGraphQLRead("https://api.example/graphql", init), false);
  for (const wrap of [
    (f) => retryRequest(f, { sleep: async () => {}, random: () => 0, log: () => {} }),
    (f) => retryFetchModule.retryFetch(f, { sleep: async () => {}, random: () => 0, log: () => {} }),
    (f) => githubClient.retryServerErrors(f, { sleep: async () => {}, random: () => 0, log: () => {}, latch: quietLatch() }),
  ]) {
    const { fetchImpl, count } = makeFirstFailureFetch("502");
    const response = await wrap(fetchImpl)("https://api.example/graphql", init);
    assert.equal(response.status, 502);
    assert.equal(count(), 1);
  }
});
