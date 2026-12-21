import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { createRateLimitLatch, RateLimitStop } from "../../actions/log-api-budget/rate-guard.mjs";
import { commitPulls as readCommitPulls, createGitHub, GitHubError, readStore } from "./github-client.mjs";
import { tempDir } from "./github-test-helpers.mjs";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPOSITORY = "melodic-software/claude-code-plugins";
const HEAD_SHA = "1111111111111111111111111111111111111111";
const TIMEOUT_5S = { timeout: 5_000 };

test("createGitHub sends the token and raises GitHubError with the status on failure", async () => {
  const seen = [];
  const fetchImpl = async (url, init) => {
    seen.push({ url, auth: init.headers.Authorization, method: init.method });
    return url.endsWith("/ok")
      ? new Response(JSON.stringify({ ok: 1 }), { status: 200 })
      : new Response("{}", { status: 404 });
  };
  const github = createGitHub({ token: "t0ken", apiUrl: "https://api.example", fetchImpl });
  assert.deepEqual(await github("GET", "/ok"), { ok: 1 });
  await assert.rejects(github("GET", "/missing"), (error) => {
    assert.ok(error instanceof GitHubError);
    assert.equal(error.status, 404);
    return true;
  });
  assert.deepEqual(seen[0], { url: "https://api.example/ok", auth: "Bearer t0ken", method: "GET" });
});

test("createGitHub returns null for a success with no body", async () => {
  const fetchImpl = async () => new Response(null, { status: 201 });
  const github = createGitHub({ token: "t", apiUrl: "https://api.example", fetchImpl });
  assert.equal(await github("POST", "/repos/o/r/actions/runs/1/rerun"), null);
});

test("createGitHub raises on a GraphQL response that carries errors", async () => {
  const fetchImpl = async () =>
    new Response(JSON.stringify({ data: null, errors: [{ message: "nope" }] }), { status: 200 });
  const github = createGitHub({ token: "t", apiUrl: "https://api.example", fetchImpl });
  await assert.rejects(github("POST", "/graphql", { query: "{}" }), GitHubError);
});

test("createGitHub opted into keepGraphQLErrors returns the answer with its errors", async () => {
  const answer = { data: { repository: { p0: null } }, errors: [{ type: "NOT_FOUND", path: ["repository", "p0"] }] };
  const fetchImpl = async () => new Response(JSON.stringify(answer), { status: 200 });
  const github = createGitHub({ token: "t", apiUrl: "https://api.example", fetchImpl, keepGraphQLErrors: true });
  assert.deepEqual(await github("POST", "/graphql", { query: "{}" }), answer);
});

function conditional(answers) {
  const sent = [];
  const fetchImpl = async (url, init) => {
    const ifNoneMatch = init.headers["If-None-Match"];
    sent.push(`${init.method} ${url.slice("https://api.example".length)} ${init.headers.Authorization} ${ifNoneMatch ?? "-"}`);
    const { etag = null, body = "{}", status = 200, headers = {} } = answers.shift();
    const all = { ...headers, ...(etag === null ? {} : { etag }) };
    return status === 304 || (etag !== null && ifNoneMatch === etag)
      ? new Response(null, { status: 304, headers: all })
      : new Response(body, { status, headers: { "content-type": "application/json", ...all } });
  };
  const latch = { guard: (f) => f, waitOut: async () => {}, waits: () => false };
  const options = { token: "t", apiUrl: "https://api.example", fetchImpl, latch, sleep: async () => {}, random: () => 0, log: () => {} };
  return { sent, options };
}
const RUN_PATH = "/repos/o/r/actions/runs/7";

test("createGitHub sends a repeated GET with the kept ETag, and a 304 returns the kept body with the 304's rate-limit headers", async () => {
  const gh = conditional([
    { etag: '"e1"', body: '{"id":7}', headers: { "x-ratelimit-remaining": "10" } },
    { etag: '"e1"', headers: { "x-ratelimit-remaining": "9" } },
  ]);
  const seen = [];
  const github = createGitHub({ ...gh.options, onResponse: (response) => seen.push(response.headers.get("x-ratelimit-remaining")) });
  assert.deepEqual(await github("GET", RUN_PATH), { id: 7 });
  assert.deepEqual(await github("GET", RUN_PATH), { id: 7 });
  assert.deepEqual(gh.sent, [`GET ${RUN_PATH} Bearer t -`, `GET ${RUN_PATH} Bearer t "e1"`]);
  assert.deepEqual(seen, ["10", "9"]);
});

test("createGitHub returns a changed answer to a conditional GET and keeps it for the next one", async () => {
  const gh = conditional([{ etag: '"e1"', body: '{"id":1}' }, { etag: '"e2"', body: '{"id":2}' }, { etag: '"e2"' }]);
  const github = createGitHub(gh.options);
  assert.deepEqual(await github("GET", RUN_PATH), { id: 1 });
  assert.deepEqual(await github("GET", RUN_PATH), { id: 2 });
  assert.deepEqual(await github("GET", RUN_PATH), { id: 2 });
  assert.deepEqual(gh.sent.map((line) => line.split(" ").at(-1)), ["-", '"e1"', '"e2"']);
});

test("createGitHub fails closed: a 304 with no kept answer throws, as does any error to a conditional GET", async () => {
  const noEtag = conditional([{ body: '{"id":7}' }, { status: 304 }]);
  const github = createGitHub(noEtag.options);
  await github("GET", RUN_PATH);
  await assert.rejects(github("GET", RUN_PATH), (error) => error instanceof GitHubError && error.status === 304);
  assert.equal(noEtag.sent[1].split(" ").at(-1), "-");
  for (const status of [404, 403, 500]) {
    const gh = conditional([{ etag: '"e1"', body: '{"id":7}' }, { status }, { status }, { status }]);
    const client = createGitHub(gh.options);
    await client("GET", RUN_PATH);
    await assert.rejects(client("GET", RUN_PATH), (error) => error instanceof GitHubError && error.status === status, String(status));
  }
});

test("createGitHub keeps no body it could not parse, so the next read is unconditional", async () => {
  const broken = { etag: '"e1"', body: '{"id":' };
  const gh = conditional([broken, broken, broken, { etag: '"e1"', body: '{"id":7}' }]);
  const github = createGitHub(gh.options);
  await assert.rejects(github("GET", RUN_PATH), SyntaxError);
  assert.deepEqual(await github("GET", RUN_PATH), { id: 7 });
  assert.equal(gh.sent[3].split(" ").at(-1), "-");
});

test("createGitHub passes a GET with its own If-None-Match through, and never sends a POST conditionally", async () => {
  const gh = conditional([{ etag: '"e1"', body: "[]" }, { status: 304 }, { body: '{"data":{}}' }, { body: '{"data":{}}' }]);
  const github = createGitHub(gh.options);
  await github("GET", RUN_PATH);
  await assert.rejects(github("GET", RUN_PATH, undefined, { "If-None-Match": '"x"' }), (error) => error.status === 304);
  await github("POST", "/graphql", { query: "{}" });
  await github("POST", "/graphql", { query: "{}" });
  assert.deepEqual(gh.sent.slice(1).map((line) => line.split(" ").at(-1)), ['"x"', "-", "-"]);
});

test("a GITHUB_READ_STORE directory carries kept answers to a later client on the same token only", async () => {
  const base = tempDir("read-store-");
  try {
    const dir = path.join(base, "reads");
    const first = conditional([{ etag: '"e1"', body: '{"id":7}' }]);
    await createGitHub({ ...first.options, store: readStore(dir) })("GET", RUN_PATH);
    const later = conditional([{ etag: '"e1"' }]);
    assert.deepEqual(await createGitHub({ ...later.options, store: readStore(dir) })("GET", RUN_PATH), { id: 7 });
    assert.deepEqual(later.sent, [`GET ${RUN_PATH} Bearer t "e1"`]);
    const other = conditional([{ etag: '"e1"', body: '{"id":8}' }]);
    assert.deepEqual(await createGitHub({ ...other.options, token: "u", store: readStore(dir) })("GET", RUN_PATH), { id: 8 });
    assert.deepEqual(other.sent, [`GET ${RUN_PATH} Bearer u -`]);
  } finally {
    rmSync(base, { recursive: true, force: true });
  }
});

test("createGitHub keeps a JSON read and a diff read of one URL apart, and returns the diff as text", async () => {
  const gh = conditional([
    { etag: '"e1"', body: '{"id":7}' },
    { etag: '"e2"', body: "diff --git a/x b/x\n", headers: { "content-type": "application/vnd.github.diff; charset=utf-8" } },
    { status: 304 },
    { status: 304 },
  ]);
  const github = createGitHub(gh.options);
  assert.deepEqual(await github("GET", RUN_PATH), { id: 7 });
  assert.equal(await github("GET", RUN_PATH, undefined, { Accept: "application/vnd.github.diff" }), "diff --git a/x b/x\n");
  assert.equal(gh.sent[1].split(" ").at(-1), "-", "the diff read is not sent with the JSON read's ETag");
  assert.deepEqual(await github("GET", RUN_PATH), { id: 7 });
  assert.equal(await github("GET", RUN_PATH, undefined, { Accept: "application/vnd.github.diff" }), "diff --git a/x b/x\n");
  assert.deepEqual(gh.sent.slice(2).map((line) => line.split(" ").at(-1)), ['"e1"', '"e2"']);
});

test("a GITHUB_READ_STORE file that cannot be read, or names another URL, counts as absent", async () => {
  for (const spoil of [() => "{not json", (text) => text.replace("/runs/7", "/runs/8")]) {
    const dir = tempDir("read-store-");
    try {
      const first = conditional([{ etag: '"e1"', body: '{"id":7}' }]);
      await createGitHub({ ...first.options, store: readStore(dir) })("GET", RUN_PATH);
      const [file] = readdirSync(dir).map((name) => path.join(dir, name));
      writeFileSync(file, spoil(readFileSync(file, "utf8")));
      const later = conditional([{ etag: '"e1"', body: '{"id":7}' }]);
      await createGitHub({ ...later.options, store: readStore(dir) })("GET", RUN_PATH);
      assert.deepEqual(later.sent, [`GET ${RUN_PATH} Bearer t -`]);
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  }
});

function flaky(answers) {
  const sent = [];
  const slept = [];
  const fetchImpl = async (url, init) => {
    sent.push(`${init.method} ${url.slice("https://api.example".length)}`);
    const answer = answers.shift();
    if (answer instanceof Error) {
      throw answer;
    }
    return new Response(answer.body ?? "{}", { status: answer.status, headers: answer.headers });
  };
  const options = { token: "t", apiUrl: "https://api.example", fetchImpl, sleep: async (ms) => slept.push(ms), log: () => {} };
  return { sent, slept, options };
}
const PULLS_PATH = "/repos/o/r/commits/b71c10a14e3a918023100604e2272592ed11f677/pulls?per_page=100&page=1";

test("createGitHub sends a GET that answered 500 again and returns the next answer", async () => {
  const gh = flaky([{ status: 500 }, { status: 200, body: '[{"number":7}]' }]);
  const github = createGitHub({ ...gh.options, random: () => 0.5 });
  assert.deepEqual(await github("GET", PULLS_PATH), [{ number: 7 }]);
  assert.deepEqual(gh.sent, [`GET ${PULLS_PATH}`, `GET ${PULLS_PATH}`]);
  assert.deepEqual(gh.slept, [1000]);
});

test("createGitHub's resend waits are full jitter: none when random is 0, the whole cap when it is 1", async () => {
  for (const [random, waits] of [[0, [0, 0]], [1, [2000, 4000]]]) {
    const gh = flaky([{ status: 500 }, { status: 502 }, { status: 200, body: "[]" }]);
    const github = createGitHub({ ...gh.options, random: () => random });
    assert.deepEqual(await github("GET", PULLS_PATH), []);
    assert.deepEqual(gh.slept, waits, String(random));
  }
});

test("createGitHub sends a GET answered 200 with an empty body again", async () => {
  const gh = flaky([{ status: 200, body: "" }, { status: 200, body: '[{"number":7}]' }]);
  const github = createGitHub({ ...gh.options, random: () => 0.5 });
  assert.deepEqual(await github("GET", PULLS_PATH), [{ number: 7 }]);
  assert.deepEqual(gh.slept, [1000]);
});

test("createGitHub sends a GET answered 200 with cut-off JSON again", async () => {
  const json = { "content-type": "application/json; charset=utf-8" };
  const gh = flaky([{ status: 200, body: '[{"num', headers: json }, { status: 200, body: "[]", headers: json }]);
  const github = createGitHub({ ...gh.options, random: () => 0 });
  assert.deepEqual(await github("GET", PULLS_PATH), []);
  assert.equal(gh.sent.length, 2);
});

test("createGitHub sends a GET whose fetch threw again", async () => {
  const gh = flaky([new TypeError("fetch failed"), { status: 200, body: "[]" }]);
  const github = createGitHub({ ...gh.options, random: () => 1 });
  assert.deepEqual(await github("GET", PULLS_PATH), []);
  assert.deepEqual(gh.slept, [2000]);
});

test("createGitHub gives up on a GET after three 5xx answers and raises the last status", async () => {
  const gh = flaky([{ status: 500 }, { status: 502 }, { status: 503 }, { status: 200 }]);
  const github = createGitHub({ ...gh.options, random: () => 0.5 });
  await assert.rejects(github("GET", PULLS_PATH), (error) => error instanceof GitHubError && error.status === 503);
  assert.equal(gh.sent.length, 3);
  assert.deepEqual(gh.slept, [1000, 2000]);
});

test("createGitHub sends a 404, a 403 and a POST answered 500 once", async () => {
  const gh = flaky([{ status: 404 }, { status: 403 }, { status: 500 }]);
  const github = createGitHub({ ...gh.options, random: () => 0 });
  await assert.rejects(github("GET", "/missing"), (error) => error.status === 404);
  await assert.rejects(github("GET", "/refused"), (error) => error.status === 403);
  await assert.rejects(github("POST", "/repos/o/r/dispatches", {}), (error) => error.status === 500);
  assert.equal(gh.sent.length, 3);
  assert.deepEqual(gh.slept, []);
});

const FIELDS_PATH = "/repos/o/r/issues/7/issue-field-values";
test("createGitHub sends a resendOnce write answered 500 again once and returns the next answer", async () => {
  const gh = flaky([{ status: 500 }, { status: 200, body: '[{"issue_field_id":1}]' }]);
  const github = createGitHub({ ...gh.options, random: () => 0 });
  assert.deepEqual(await github("POST", FIELDS_PATH, {}, {}, { resendOnce: true }), [{ issue_field_id: 1 }]);
  assert.deepEqual(gh.sent, [`POST ${FIELDS_PATH}`, `POST ${FIELDS_PATH}`]);
  assert.deepEqual(gh.slept, [3000]);
});

test("createGitHub sends a resendOnce write that lost its socket again once", async () => {
  const reset = Object.assign(new TypeError("fetch failed"), { cause: { code: "ECONNRESET" } });
  const gh = flaky([reset, { status: 200, body: "[]" }]);
  const github = createGitHub({ ...gh.options, random: () => 0 });
  assert.deepEqual(await github("POST", FIELDS_PATH, {}, {}, { resendOnce: true }), []);
  assert.equal(gh.sent.length, 2);
});

test("createGitHub raises a resendOnce write's second 5xx and sends no third", async () => {
  const gh = flaky([{ status: 500 }, { status: 502 }, { status: 200, body: "[]" }]);
  const github = createGitHub({ ...gh.options, random: () => 0 });
  await assert.rejects(github("POST", FIELDS_PATH, {}, {}, { resendOnce: true }), (error) => error instanceof GitHubError && error.status === 502);
  assert.equal(gh.sent.length, 2);
  assert.deepEqual(gh.slept, [3000]);
});

test("createGitHub never resends a resendOnce write answered 429 or 403", async () => {
  const limited = { "x-ratelimit-remaining": "0", "x-ratelimit-reset": "9999999999", "retry-after": "60" };
  for (const answer of [{ status: 429, headers: limited }, { status: 403, body: '{"message":"secondary rate limit"}' }]) {
    const gh = flaky([answer, { status: 200, body: "[]" }]);
    const github = createGitHub({ ...gh.options, random: () => 0, latch: { guard: (f) => f, waitOut: async () => {}, waits: () => false } });
    await assert.rejects(github("POST", FIELDS_PATH, {}, {}, { resendOnce: true }), (error) => error.status === answer.status);
    assert.equal(gh.sent.length, 1, String(answer.status));
  }
});

test("createGitHub sends a write not marked resendOnce once on a 500", async () => {
  const gh = flaky([{ status: 500 }, { status: 200, body: "[]" }]);
  const github = createGitHub({ ...gh.options, random: () => 0 });
  await assert.rejects(github("POST", FIELDS_PATH, {}), (error) => error.status === 500);
  assert.equal(gh.sent.length, 1);
  assert.deepEqual(gh.slept, []);
});

const ISSUE_QUERY = 'query($n: Int!) { repository(owner: "o", name: "r") { issue(number: $n) { title } } }';
const dropped = () => Object.assign(new TypeError("fetch failed"), { cause: { code: "ECONNRESET" } });

test("createGitHub sends a GraphQL query that answered 502 or lost its socket again", async () => {
  const gh = flaky([{ status: 502 }, dropped(), { status: 200, body: '{"data":{"ok":true}}' }]);
  const github = createGitHub({ ...gh.options, random: () => 0.5 });
  assert.deepEqual(await github("POST", "/graphql", { query: ISSUE_QUERY, variables: { n: 1 } }), { data: { ok: true } });
  assert.deepEqual(gh.sent, ["POST /graphql", "POST /graphql", "POST /graphql"]);
  assert.deepEqual(gh.slept, [1000, 2000]);
});

test("createGitHub sends a GraphQL query again when a comment or the shorthand starts it", async () => {
  const gh = flaky([dropped(), { status: 200, body: '{"data":{}}' }, dropped(), { status: 200, body: '{"data":{}}' }]);
  const github = createGitHub({ ...gh.options, random: () => 0 });
  await github("POST", "/graphql", { query: `# the closer\n${ISSUE_QUERY}` });
  await github("POST", "/graphql", { query: "{ viewer { login } }" });
  assert.equal(gh.sent.length, 4);
});

test("createGitHub sends a GraphQL mutation once, on a 500 and on a dropped socket", async () => {
  const mutation = "mutation($id: ID!) { resolveReviewThread(input: {threadId: $id}) { thread { id } } }";
  const mixed = `${ISSUE_QUERY}\nmutation M { addStar(input: {}) { clientMutationId } }`;
  const hashed = 'query Q { search(query: "#1", type: ISSUE, first: 1) { issueCount } } mutation M { addStar(input: {}) { clientMutationId } }';
  const gh = flaky([{ status: 500 }, dropped(), dropped(), dropped()]);
  const github = createGitHub({ ...gh.options, random: () => 0 });
  await assert.rejects(github("POST", "/graphql", { query: mutation, variables: { id: "t" } }), (error) => error.status === 500);
  await assert.rejects(github("POST", "/graphql", { query: mutation, variables: { id: "t" } }), TypeError);
  await assert.rejects(github("POST", "/graphql", { query: mixed, operationName: "M" }), TypeError);
  await assert.rejects(github("POST", "/graphql", { query: hashed, operationName: "M" }), TypeError);
  assert.equal(gh.sent.length, 4);
  assert.deepEqual(gh.slept, []);
});

test("createGitHub waits at most 60 s on 5xx answers across all its calls", async () => {
  const gh = flaky(Array.from({ length: 40 }, () => ({ status: 500 })));
  const github = createGitHub({ ...gh.options, random: () => 1, now: () => 0 });
  for (let call = 0; call < 11; call += 1) {
    await assert.rejects(github("GET", PULLS_PATH), (error) => error.status === 500);
  }
  assert.deepEqual(gh.slept.slice(-2), [2000, 4000]);
  assert.equal(gh.slept.reduce((sum, ms) => sum + ms, 0), 60000);
  assert.equal(gh.sent.length, 10 * 3 + 1);
});

const hung = (sent) => async (url, init) => {
  sent.push(url);
  return new Promise((_, reject) => init.signal.addEventListener("abort", () => reject(init.signal.reason)));
};

test("createGitHub aborts a GET that never answers and sends it again", async () => {
  const sent = [];
  const slept = [];
  const github = createGitHub({
    token: "t",
    apiUrl: "https://api.example",
    fetchImpl: hung(sent),
    attemptTimeoutMs: 5,
    sleep: async (ms) => slept.push(ms),
    random: () => 0.5,
    log: () => {},
  });
  await assert.rejects(github("GET", PULLS_PATH), (error) => error.name === "TimeoutError");
  assert.equal(sent.length, 3);
  assert.deepEqual(slept, [1000, 2000]);
});

test("createGitHub never aborts a slow POST and sends it once", async () => {
  const sent = [];
  const github = createGitHub({
    token: "t",
    apiUrl: "https://api.example",
    fetchImpl: async (_url, init) => {
      sent.push(init.method);
      await new Promise((resolve) => setTimeout(resolve, 30));
      if (init.signal?.aborted) {
        throw init.signal.reason;
      }
      return new Response(null, { status: 204 });
    },
    attemptTimeoutMs: 5,
    sleep: async () => {},
    log: () => {},
  });
  assert.equal(await github("POST", "/repos/o/r/actions/workflows/pr-unblock-fix-ci.yml/dispatches", {}), null);
  assert.deepEqual(sent, ["POST"]);
});

test("createGitHub aborts a GraphQL query that never answers and sends it again", TIMEOUT_5S, async () => {
  const sent = [];
  const slept = [];
  const github = createGitHub({
    token: "t",
    apiUrl: "https://api.example",
    fetchImpl: hung(sent),
    attemptTimeoutMs: 5,
    sleep: async (ms) => slept.push(ms),
    random: () => 0.5,
    log: () => {},
  });
  await assert.rejects(github("POST", "/graphql", { query: "query { viewer { login } }" }), (error) => error.name === "TimeoutError");
  assert.equal(sent.length, 3);
  assert.deepEqual(slept, [1000, 2000]);
});

test("createGitHub never aborts a slow GraphQL mutation and sends it once", async () => {
  const sent = [];
  const github = createGitHub({
    token: "t",
    apiUrl: "https://api.example",
    fetchImpl: async (_url, init) => {
      sent.push(init.method);
      await new Promise((resolve) => setTimeout(resolve, 30));
      if (init.signal?.aborted) {
        throw init.signal.reason;
      }
      return new Response('{"data":{}}', { status: 200 });
    },
    attemptTimeoutMs: 5,
    sleep: async () => {},
    log: () => {},
  });
  assert.deepEqual(await github("POST", "/graphql", { query: "mutation { a }" }), { data: {} });
  assert.deepEqual(sent, ["POST"]);
});

test("createGitHub sends a GraphQL query answered 502 again and a GraphQL mutation answered 502 once", async () => {
  const gh = flaky([{ status: 502 }, { status: 200, body: '{"data":{"n":1}}' }, { status: 502 }, { status: 200 }]);
  const github = createGitHub({ ...gh.options, random: () => 0.5 });
  assert.deepEqual(await github("POST", "/graphql", { query: "query { n }" }), { data: { n: 1 } });
  await assert.rejects(github("POST", "/graphql", { query: "mutation { a }" }), (error) => error instanceof GitHubError && error.status === 502);
  assert.deepEqual(gh.sent, ["POST /graphql", "POST /graphql", "POST /graphql"]);
  assert.deepEqual(gh.slept, [1000]);
});

test("a GraphQL query answered 502 with retry-after is not sent again, and the next call sends nothing", async () => {
  const gh = flaky([{ status: 502, headers: { "retry-after": "60" } }, { status: 200 }, { status: 200 }]);
  const latch = createRateLimitLatch({ now: () => 0, log: () => {}, fail: () => {}, limits: () => ({}), stopFile: null });
  const github = createGitHub({ ...gh.options, random: () => 0, latch });
  await assert.rejects(github("POST", "/graphql", { query: "query { n }" }), RateLimitStop);
  assert.equal(gh.sent.length, 1);
  await assert.rejects(github("GET", PULLS_PATH), RateLimitStop);
  assert.equal(gh.sent.length, 1);
});

function latchClock({ hold = false, start = 0, tick = 0 } = {}) {
  const clock = { now: start };
  const slept = [];
  let failed = 0;
  const latch = createRateLimitLatch({
    now: () => (clock.now += tick),
    log: () => {},
    fail: () => {
      failed += 1;
    },
    limits: () => ({}),
    stopFile: null,
    hold,
  });
  const sleep = async (ms) => {
    slept.push(ms);
    clock.now += ms;
  };
  return { slept, latch, failed: () => failed, options: { latch, sleep, now: () => clock.now } };
}
const secondaryLimit = (seconds) => ({ status: 403, headers: { "retry-after": String(seconds) }, body: '{"message":"You have exceeded a secondary rate limit."}' });

test("createGitHub waits on the rate latch for a reset within the budget, and refuses one past it", async () => {
  const gh = flaky([secondaryLimit(30), { status: 200, body: '[{"number":7}]' }, secondaryLimit(20), { status: 200, body: "[]" }, secondaryLimit(120)]);
  const { slept, failed, options } = latchClock();
  const github = createGitHub({ ...gh.options, ...options, random: () => 0 });
  assert.deepEqual(await github("GET", PULLS_PATH), [{ number: 7 }]);
  assert.deepEqual(slept, [31_000]);
  assert.equal(failed(), 0, "a read that rode the limit out fails nothing");
  await assert.rejects(github("POST", "/graphql", { query: "mutation { a }" }), (error) => error instanceof GitHubError && error.status === 403);
  assert.equal(failed(), 1, "a refused mutation, never resent, fails the step");
  assert.deepEqual(await github("GET", PULLS_PATH), []);
  assert.deepEqual(slept, [31_000, 21_000]);
  assert.deepEqual(gh.sent, [`GET ${PULLS_PATH}`, `GET ${PULLS_PATH}`, "POST /graphql", `GET ${PULLS_PATH}`]);
  await assert.rejects(github("GET", PULLS_PATH), (error) => error instanceof GitHubError && error.status === 403);
  await assert.rejects(github("GET", PULLS_PATH), RateLimitStop);
  assert.equal(gh.sent.length, 5);
  assert.equal(failed(), 3);
});

test("a read answered retry-after 1 at the end of a second waits it out, not refused by the clock moving on", async () => {
  const gh = flaky([secondaryLimit(1), { status: 200, body: '[{"number":7}]' }]);
  const { failed, options } = latchClock({ start: 970, tick: 5 });
  const github = createGitHub({ ...gh.options, ...options, random: () => 0 });
  assert.deepEqual(await github("GET", PULLS_PATH), [{ number: 7 }]);
  assert.equal(failed(), 0);
  assert.equal(gh.sent.length, 2);
});

test("a read answered retry-after 60 mid-second still fits the 60 s budget and is resent", async () => {
  const gh = flaky([secondaryLimit(60), { status: 200, body: '[{"number":7}]' }]);
  const { failed, slept, options } = latchClock({ start: 500 });
  const github = createGitHub({ ...gh.options, ...options, random: () => 0 });
  assert.deepEqual(await github("GET", PULLS_PATH), [{ number: 7 }]);
  assert.equal(failed(), 0);
  assert.deepEqual(slept, [61_500]);
});

test("a read answered retry-after 0 mid-second waits out the 60 s fallback, as on a whole second", async () => {
  const gh = flaky([secondaryLimit(0), { status: 200, body: '[{"number":7}]' }]);
  const { failed, slept, options } = latchClock({ start: 500 });
  const github = createGitHub({ ...gh.options, ...options, random: () => 0 });
  assert.deepEqual(await github("GET", PULLS_PATH), [{ number: 7 }]);
  assert.equal(failed(), 0);
  assert.deepEqual(slept, [60_500]);
});

test("a read that rides out a short rate limit leaves the process green", () => {
  const script = `
    import { createGitHub } from "./.github/scripts/lib/github-client.mjs";
    const answers = [
      new Response('{"message":"You have exceeded a secondary rate limit."}', { status: 403, headers: { "retry-after": "1" } }),
      new Response('[{"number":7}]', { status: 200 }),
    ];
    const github = createGitHub({ token: "t", fetchImpl: async () => answers.shift() });
    console.log("read=" + JSON.stringify(await github("GET", "/repos/o/r/pulls")));
    process.exitCode = 0;
  `;
  const root = path.join(HERE, "../../..");
  const run = spawnSync(process.execPath, ["--input-type=module", "-e", script], { cwd: root, encoding: "utf8", env: { ...process.env, RESOLVED_CONFIG: "", RUNNER_TEMP: "", API_BUDGET_HOLD: "" } });
  assert.match(run.stdout, /read=\[\{"number":7\}\]/);
  assert.doesNotMatch(run.stdout, /::error::/);
  assert.equal(run.status, 0);
});

test("createGitHub counts the time a failed attempt took against the 60 s budget", async () => {
  let clock = 0;
  const sent = [];
  const slept = [];
  const github = createGitHub({
    token: "t",
    apiUrl: "https://api.example",
    fetchImpl: async (url) => {
      sent.push(url);
      clock += 28_000;
      throw new DOMException("The operation was aborted due to timeout", "TimeoutError");
    },
    now: () => clock,
    sleep: async (ms) => {
      slept.push(ms);
      clock += ms;
    },
    random: () => 1,
    log: () => {},
  });
  await assert.rejects(github("GET", PULLS_PATH), (error) => error.name === "TimeoutError");
  assert.equal(sent.length, 2);
  assert.deepEqual(slept, [2000]);
});

const limitedResponse = (seconds) => {
  const { status, headers, body } = secondaryLimit(seconds);
  return new Response(body, { status, headers });
};

test("createGitHub waits out the rate latch before an attempt's timeout starts, so the resent read goes out live", async () => {
  const clock = { now: 0 };
  const latch = createRateLimitLatch({ now: () => clock.now, log: () => {}, fail: () => {}, limits: () => ({}), stopFile: null });
  const sleep = async (ms) => {
    clock.now += ms;
    await new Promise((resolve) => setTimeout(resolve, 80));
  };
  const answers = [limitedResponse(1), new Response('[{"number":7}]', { status: 200 })];
  const aborted = [];
  const fetchImpl = async (_url, init) => {
    aborted.push(init.signal.aborted);
    init.signal.throwIfAborted();
    return answers.shift();
  };
  const github = createGitHub({ token: "t", apiUrl: "https://api.example", fetchImpl, latch, sleep, now: () => clock.now, attemptTimeoutMs: 30, random: () => 0, log: () => {} });
  assert.deepEqual(await github("GET", PULLS_PATH), [{ number: 7 }]);
  assert.deepEqual(aborted, [false, false], "the resent read goes out once, on a live signal");
});

test("createGitHub keeps the rate latch's wait out of the 60 s server-retry budget", async () => {
  const clock = { now: 0 };
  const latch = createRateLimitLatch({ now: () => clock.now, log: () => {}, fail: () => {}, limits: () => ({}), stopFile: null });
  const slept = [];
  const sleep = async (ms) => {
    slept.push(ms);
    clock.now += ms;
  };
  const answers = [
    () => limitedResponse(55),
    () => {
      clock.now += 5000;
      return new Response("{}", { status: 500 });
    },
    () => new Response('[{"number":7}]', { status: 200 }),
  ];
  let sent = 0;
  const fetchImpl = async () => answers[sent++]();
  const github = createGitHub({ token: "t", apiUrl: "https://api.example", fetchImpl, latch, sleep, now: () => clock.now, random: () => 0, log: () => {} });
  assert.deepEqual(await github("GET", PULLS_PATH), [{ number: 7 }]);
  assert.equal(sent, 3);
  assert.deepEqual(slept, [56_000, 0]);
});

const FAKE_TOKEN = "fake-secret-marker-9c41";

test("createGitHub raises a non-network fetch error at once and never logs its message", async () => {
  const lines = [];
  let sent = 0;
  const github = createGitHub({
    token: FAKE_TOKEN,
    apiUrl: "https://api.example",
    fetchImpl: async () => {
      sent += 1;
      throw new TypeError(`Headers.append: "Bearer ${FAKE_TOKEN}\n" is an invalid header value.`);
    },
    sleep: async () => {},
    log: (line) => lines.push(line),
  });
  await assert.rejects(github("GET", PULLS_PATH), TypeError);
  assert.equal(sent, 1);
  assert.ok(!lines.join("\n").includes(FAKE_TOKEN));
});

test("a network failure's retry line names the error and its code, not its message", async () => {
  const lines = [];
  const answers = [Object.assign(new TypeError("fetch failed"), { cause: Object.assign(new Error(`connect to ${FAKE_TOKEN}`), { code: "ECONNRESET" }) })];
  const github = createGitHub({
    token: "t",
    apiUrl: "https://api.example",
    fetchImpl: async () => {
      if (answers.length > 0) throw answers.shift();
      return new Response("[]", { status: 200 });
    },
    sleep: async () => {},
    random: () => 0,
    log: (line) => lines.push(line),
  });
  assert.deepEqual(await github("GET", PULLS_PATH), []);
  assert.equal(lines.length, 1);
  assert.match(lines[0], /failed \(TypeError ECONNRESET\)/);
  assert.ok(!lines[0].includes(FAKE_TOKEN));
});

const GRAPHQL_PULL_42 = {
  number: 42,
  state: "OPEN",
  isDraft: false,
  baseRefName: "main",
  baseRefOid: "2".repeat(40),
  headRefName: "feat/lane-probe",
  headRefOid: HEAD_SHA,
  headRepository: { nameWithOwner: REPOSITORY },
  author: { login: "kyle-sexton", databaseId: 153232337, __typename: "User" },
  labels: { nodes: [], pageInfo: { hasNextPage: false } },
};

test("commitPulls falls back to GraphQL on REST failure and never logs the REST error's message", async () => {
  const lines = [];
  const pulls = await readCommitPulls({
    repository: REPOSITORY,
    sha: HEAD_SHA,
    readRest: async () => {
      throw new TypeError(`Headers.append: "Bearer ${FAKE_TOKEN}\n" is an invalid header value.`);
    },
    readGraphQL: async () => ({
      repository: {
        object: {
          associatedPullRequests: {
            nodes: [GRAPHQL_PULL_42],
            pageInfo: { hasNextPage: false },
          },
        },
      },
    }),
    log: (line) => lines.push(line),
  });
  assert.equal(pulls[0].number, 42);
  assert.equal(pulls[0].head.sha, HEAD_SHA);
  assert.equal(lines.length, 1);
  assert.ok(!lines[0].includes(FAKE_TOKEN));
});
