// test-scope: .github/scripts/lib/*.mjs shared-files.json shared-files.mjs
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import process from "node:process";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { createRateLimitLatch, RateLimitStop } from "../../actions/log-api-budget/rate-guard.mjs";
import * as githubClient from "./github-client.mjs";
import * as githubGitApi from "./github-git-api.mjs";
import {
  detailSuffix,
  failedAnswer,
  GITHUB_API_URL,
  GitHubError,
  githubHeaders,
  isFault,
  paginate,
  responseDetail,
} from "./github-request-core.mjs";
import * as githubRest from "./github-rest.mjs";

const LIB_DIR = fileURLToPath(new URL(".", import.meta.url));
const quietLatch = () =>
  createRateLimitLatch({ log: () => {}, fail: () => {}, limits: () => ({}), stopFile: null });

test("github-request-core owns base headers and API version; no other non-test .mjs in .github/scripts/lib builds them", () => {
  assert.equal(GITHUB_API_URL, "https://api.github.com");
  assert.deepEqual(githubHeaders("tok"), {
    Accept: "application/vnd.github+json",
    Authorization: "Bearer tok",
    "X-GitHub-Api-Version": "2022-11-28",
  });
  assert.deepEqual(
    githubHeaders("tok", { hasBody: true, extra: { Accept: "application/vnd.github.diff" } }),
    {
      Accept: "application/vnd.github.diff",
      Authorization: "Bearer tok",
      "X-GitHub-Api-Version": "2022-11-28",
      "Content-Type": "application/json",
    },
  );
  assert.deepEqual(githubHeaders("tok", { hasBody: true, lowercase: true }), {
    accept: "application/vnd.github+json",
    authorization: "Bearer tok",
    "x-github-api-version": "2022-11-28",
    "content-type": "application/json",
  });
  const others = readdirSync(LIB_DIR).filter(
    (name) =>
      name.endsWith(".mjs") && !name.endsWith(".test.mjs") && name !== "github-request-core.mjs",
  );
  for (const name of others) {
    const source = readFileSync(join(LIB_DIR, name), "utf8");
    assert.doesNotMatch(source, /["']2022-11-28["']/, `${name} must not hardcode API version`);
    assert.doesNotMatch(
      source,
      /["']application\/vnd\.github\+json["']/,
      `${name} must not hardcode Accept header`,
    );
    assert.doesNotMatch(
      source,
      /["']x-github-api-version["']/i,
      `${name} must not hardcode X-GitHub-Api-Version`,
    );
  }
});

test("re-exports preserve symbol identity across github-client, github-git-api, and github-rest", () => {
  assert.equal(githubClient.GitHubError, GitHubError);
  assert.equal(githubClient.responseDetail, responseDetail);
  assert.equal(githubClient.detailSuffix, detailSuffix);
  assert.equal(githubClient.isFault, isFault);
  assert.equal(githubClient.paginate, paginate);
  assert.equal(githubGitApi.failedAnswer, failedAnswer);
});

test("all three clients throw GitHubError with status and redacted detail, and isFault classifies errors from all of them", async (t) => {
  const secret = `ghs_${"S".repeat(36)}`;
  const pat = `github_pat_${"p".repeat(24)}`;
  const makeResponse = (status) =>
    new Response(JSON.stringify({ message: `leaked ${secret} and ${pat}` }), {
      status,
      headers: { "x-ratelimit-remaining": "42", "x-ratelimit-resource": "core" },
    });

  for (const [status, expectedFault] of [
    [500, true],
    [502, true],
    [403, false],
    [404, false],
    [422, false],
    [429, true],
  ]) {
    const fetchStub = async () => makeResponse(status);
    const client = githubClient.createGitHub({
      token: secret,
      apiUrl: "https://api.test",
      fetchImpl: fetchStub,
      latch: quietLatch(),
      sleep: async () => {},
      random: () => 0,
      log: () => {},
    });
    const gitApi = githubGitApi.createGitHubApi({
      token: secret,
      repository: "o/r",
      apiUrl: "https://api.test",
      fetch: fetchStub,
      sleep: async () => {},
    });
    const errors = [
      await client("POST", "/repos/o/r/issues", {}).catch((e) => e),
      await gitApi.createRef("refs/heads/x", "a".repeat(40)).catch((e) => e),
    ];
    if (status !== 429) {
      t.mock.method(globalThis, "fetch", fetchStub);
      const rest = githubRest.budgetedClient({
        GITHUB_API_URL: "https://api.test",
        GITHUB_TOKEN: secret,
      });
      errors.push(await rest("POST", "/repos/o/r/issues", {}).catch((e) => e));
    }
    for (const err of errors) {
      assert.ok(
        err instanceof GitHubError,
        `expected GitHubError for status ${status}, got ${err?.name}`,
      );
      assert.equal(err.name, "GitHubError");
      assert.equal(err.status, status);
      assert.equal(typeof err.detail, "string");
      assert.match(err.detail, new RegExp(`^status=${status} `));
      assert.doesNotMatch(err.detail, /ghs_|github_pat_/);
      assert.match(err.detail, /\[redacted\]/);
      assert.equal(isFault(err), expectedFault, `isFault for status ${status}`);
    }
  }

  const rest429 = spawnSync(
    process.execPath,
    [
      "--input-type=module",
      "-e",
      `
        import assert from "node:assert/strict";
        import { budgetedClient } from ${JSON.stringify(new URL("./github-rest.mjs", import.meta.url).href)};
        import { GitHubError, isFault } from ${JSON.stringify(new URL("./github-request-core.mjs", import.meta.url).href)};
        const secret = ${JSON.stringify(secret)};
        globalThis.fetch = async () => new Response(JSON.stringify({ message: "leaked " + secret }), { status: 429 });
        const err = await budgetedClient({ GITHUB_API_URL: "https://api.test", GITHUB_TOKEN: secret })("POST", "/repos/o/r/issues", {}).catch((e) => e);
        assert.ok(err instanceof GitHubError);
        assert.equal(err.name, "GitHubError");
        assert.equal(err.status, 429);
        assert.doesNotMatch(err.detail, /ghs_/);
        assert.match(err.detail, /\\[redacted\\]/);
        assert.equal(isFault(err), true);
        console.log("OK_429");
      `,
    ],
    {
      encoding: "utf8",
      env: { ...process.env, RUNNER_TEMP: "", API_BUDGET_HOLD: "" },
    },
  );
  assert.equal(rest429.status, 1, "rate-guard sets exitCode=1 on HTTP 429");
  assert.equal(rest429.stderr, "");
  assert.match(rest429.stdout, /\bOK_429\b/);

  assert.equal(isFault(new RateLimitStop("GET /x", "core", 1800000000)), true);
  assert.equal(
    isFault(Object.assign(new TypeError("fetch failed"), { cause: { code: "ECONNRESET" } })),
    true,
  );
  assert.equal(isFault(new Error("generic")), false);
});
