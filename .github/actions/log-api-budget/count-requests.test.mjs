// test-scope: scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";

import { apiBudgetLibrary } from "../../scripts/lib/api-budget-library.mjs";
import { createGitHub } from "../../scripts/lib/github-client.mjs";
import { createGitHubApi } from "../../scripts/lib/github-git-api.mjs";
import { tempDir } from "../../scripts/lib/github-test-helpers.mjs";
import { withEnv } from "./api-budget.fixtures.mjs";
import { countRequests, createRateLimitLatch } from "./rate-guard.mjs";

const API = "https://api.github.com";
const READING = {
  "x-ratelimit-limit": "5000",
  "x-ratelimit-remaining": "4990",
  "x-ratelimit-used": "10",
  "x-ratelimit-reset": "1792751600",
  "x-ratelimit-resource": "core",
};
const LINE = "200 5000 4990 10 1792751600 core\n";

const fake = (body = {}) => {
  const sent = [];
  const fetch = async (url, init = {}) => {
    sent.push(`${init.method ?? "GET"} ${url}`);
    return new Response(JSON.stringify(body), { status: 200, headers: READING });
  };
  return { sent, fetch };
};

async function withBudget(vars, fn) {
  const dir = tempDir("count-requests-");
  const cleared = {
    API_BUDGET_TOKEN: undefined,
    API_BUDGET_OVERRIDE_TOKEN: undefined,
    GH_TOKEN: undefined,
    GITHUB_TOKEN: undefined,
  };
  const raw = (name) => {
    const file = join(dir, "api-budget", name);
    return existsSync(file) ? readFileSync(file, "utf8") : "";
  };
  const lines = Object.assign((name) => raw(name).replace(/ \S+$/gm, ""), {
    routes: (name) =>
      raw(name)
        .split("\n")
        .filter(Boolean)
        .map((line) => line.split(" ")[6]),
  });
  try {
    return await withEnv({ ...cleared, RUNNER_TEMP: dir, ...vars }, () => fn(lines));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

const quietLatch = () =>
  createRateLimitLatch({ log: () => {}, fail: () => {}, limits: () => ({}), stopFile: null });

test("countRequests records each request's templated route last on its line", async () => {
  await withBudget({ API_BUDGET_TOKEN: "github-token" }, async (lines) => {
    const send = countRequests(fake().fetch);
    await send(`${API}/repos/melodic-software/claude-code-plugins/issues/12/comments?per_page=100`);
    await send(new Request(`${API}/graphql`, { method: "POST" }));
    await send(`${API}/repos/o/r/git/ref/heads/ghp_secret`);
    assert.deepEqual(lines.routes("github-token"), [
      "repos/{repo}/issues/{n}/comments",
      "graphql",
      "repos/{repo}/git/ref/{x}/{x}",
    ]);
  });
});

test("createGitHub counts each request under API_BUDGET_TOKEN", async () => {
  await withBudget({ API_BUDGET_TOKEN: "github-token" }, async (lines) => {
    const github = createGitHub({
      token: "t",
      fetchImpl: fake().fetch,
      latch: quietLatch(),
      log: () => {},
    });
    await github("GET", "/repos/o/r/pulls/1");
    await github("GET", "/repos/o/r/pulls/2");
    assert.equal(lines("github-token"), LINE + LINE);
  });
});

test("a client on another token than the step's GH_TOKEN counts under API_BUDGET_OVERRIDE_TOKEN", async () => {
  await withBudget(
    { API_BUDGET_TOKEN: "lanes-app", API_BUDGET_OVERRIDE_TOKEN: "github-token", GH_TOKEN: "lane" },
    async (lines) => {
      const latch = quietLatch();
      const own = createGitHub({ token: "lane", fetchImpl: fake().fetch, latch, log: () => {} });
      const job = createGitHub({ token: "job", fetchImpl: fake().fetch, latch, log: () => {} });
      await own("GET", "/repos/o/r/pulls/1");
      await job("GET", "/repos/o/r/actions/runs");
      await job("GET", "/repos/o/r/actions/runs");
      assert.equal(lines("lanes-app"), LINE);
      assert.equal(lines("github-token"), LINE + LINE);
    },
  );
});

test("without API_BUDGET_OVERRIDE_TOKEN, or with no GH_TOKEN or GITHUB_TOKEN to compare, every client counts under API_BUDGET_TOKEN", async () => {
  for (const vars of [{ GH_TOKEN: "lane" }, { API_BUDGET_OVERRIDE_TOKEN: "github-token" }]) {
    await withBudget({ API_BUDGET_TOKEN: "lanes-app", ...vars }, async (lines) => {
      await createGitHub({
        token: "job",
        fetchImpl: fake().fetch,
        latch: quietLatch(),
        log: () => {},
      })("GET", "/repos/o/r/actions/runs");
      assert.equal(lines("lanes-app"), LINE, JSON.stringify(vars));
      assert.equal(lines("github-token"), "", JSON.stringify(vars));
    });
  }
});

test("GITHUB_TOKEN is the step's own token when GH_TOKEN is unset", async () => {
  await withBudget(
    {
      API_BUDGET_TOKEN: "github-token",
      API_BUDGET_OVERRIDE_TOKEN: "lanes-app",
      GITHUB_TOKEN: "job",
    },
    async (lines) => {
      const latch = quietLatch();
      await createGitHub({ token: "job", fetchImpl: fake().fetch, latch, log: () => {} })(
        "GET",
        "/repos/o/r/pulls/1",
      );
      await createGitHub({ token: "app", fetchImpl: fake().fetch, latch, log: () => {} })(
        "GET",
        "/repos/o/r/pulls/1",
      );
      assert.equal(lines("github-token"), LINE);
      assert.equal(lines("lanes-app"), LINE);
    },
  );
});

test("a fetch that already counts is counted once, however often it is wrapped", async () => {
  await withBudget({ API_BUDGET_TOKEN: "github-token" }, async (lines) => {
    const latch = quietLatch();
    const twice = countRequests(latch.guard(countRequests(fake().fetch)));
    await twice(`${API}/repos/o/r/pulls/1`);
    assert.equal(lines("github-token"), LINE);
  });
});

test("github-git-api counts each attempt, a resent read included, through the rate guard", async () => {
  await withBudget({ API_BUDGET_TOKEN: "github-token" }, async (lines) => {
    const answers = [500, 200];
    const fetch = async () =>
      new Response(JSON.stringify({ number: 1 }), { status: answers.shift(), headers: READING });
    const api = createGitHubApi({
      token: "t",
      repository: "o/r",
      apiUrl: API,
      fetch: quietLatch().guard(fetch),
      sleep: async () => {},
    });
    assert.deepEqual(await api.getPull(1), { number: 1 });
    assert.equal(lines("github-token"), `500 5000 4990 10 1792751600 core\n${LINE}`);
  });
});

const NOW_MS = 1_800_000_000_000;
const stopLatch = (dir, stopped) => {
  const stopFile = join(dir, "stop");
  writeFileSync(stopFile, stopped ? `core ${NOW_MS / 1000 + 3600}\n` : "");
  return createRateLimitLatch({
    stopFile,
    now: () => NOW_MS,
    log: () => {},
    fail: () => {},
    limits: () => ({}),
  });
};

test("github-git-api sends nothing while the job's stop file holds the REST pool, and reads without it", async () => {
  const dir = tempDir("guarded-fetch-");
  try {
    const held = fake({ number: 1 });
    const refused = createGitHubApi({
      token: "t",
      repository: "o/r",
      apiUrl: API,
      fetch: stopLatch(dir, true).guard(held.fetch),
      sleep: async () => {},
    });
    await assert.rejects(refused.getPull(1), { name: "RateLimitStop" });
    assert.deepEqual(held.sent, []);
    const open = fake({ number: 1 });
    const read = createGitHubApi({
      token: "t",
      repository: "o/r",
      apiUrl: API,
      fetch: stopLatch(dir, false).guard(open.fetch),
      sleep: async () => {},
    });
    assert.deepEqual(await read.getPull(1), { number: 1 });
    assert.deepEqual(open.sent, [`GET ${API}/repos/o/r/pulls/1`]);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

const STEP_CALLS = `
import { createGitHub } from ${JSON.stringify(new URL("../../scripts/lib/github-client.mjs", import.meta.url).href)};
const answer = (status, resource) => new Response(status === 304 ? null : "{}", { status, headers: { "x-ratelimit-limit": "5000", "x-ratelimit-remaining": "4990", "x-ratelimit-used": "10", "x-ratelimit-reset": "1792751600", "x-ratelimit-resource": resource } });
const fetchImpl = async (url, init) => (init.headers["If-None-Match"] ? answer(304, "core") : url.endsWith("/graphql") ? answer(200, "graphql") : answer(200, "core"));
const own = createGitHub({ token: "own", fetchImpl, log: () => {} });
await own("GET", "/repos/o/r/pulls/1");
await own("GET", "/repos/o/r/pulls/2");
await own("GET", "/repos/o/r/pulls/3", undefined, { "If-None-Match": "etag" }).catch(() => {});
await own("POST", "/graphql", { query: "{ viewer { login } }" });
await createGitHub({ token: "other", fetchImpl, log: () => {} })("GET", "/repos/o/r");
`;
const LIB = await apiBudgetLibrary();
const runStep = (script) => {
  const dir = tempDir("count-requests-step-");
  const env = {
    PATH: process.env.PATH,
    RUNNER_TEMP: dir,
    GH_TOKEN: "own",
    API_BUDGET_TOKEN: "github-token",
    API_BUDGET_OVERRIDE_TOKEN: "lanes-app",
  };
  try {
    const step = spawnSync(process.execPath, ["--input-type=module", "-e", STEP_CALLS], {
      encoding: "utf8",
      env: script === undefined ? env : { ...env, API_BUDGET_SCRIPT: script },
    });
    assert.equal(step.status, 0, step.stderr);
    const job = spawnSync(
      "bash",
      ["-c", `. ${JSON.stringify(LIB)}; api_budget_emit_calls github-token lanes-app`],
      { encoding: "utf8", env: { ...env, API_BUDGET_FORMAT: "notice" } },
    );
    return { step: step.stdout, job: job.stdout };
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
};

test("API_BUDGET_SCRIPT ends the process with its own api-calls line, which the job-end lines agree with", () => {
  const { step, job } = runStep("who");
  assert.equal(
    step,
    "::notice title=api-calls::script=who github-token=3 lanes-app=1 not-modified=1 graphql=1\n",
  );
  assert.equal(
    job,
    "::notice title=api-calls::github-token=3 not-modified=1 graphql=1 core-by-reset=1792751600:2 core-unread=0\n" +
      "::notice title=api-calls::lanes-app=1 not-modified=0 graphql=0 core-by-reset=1792751600:1 core-unread=0\n",
  );
});

test("without API_BUDGET_SCRIPT, or with one that is not lower-case kebab case, the same calls print nothing", () => {
  for (const script of [undefined, "Who", "who::x", ""]) {
    const { step, job } = runStep(script);
    assert.equal(step, "", String(script));
    assert.match(
      job,
      /^::notice title=api-calls::github-token=3 not-modified=1 graphql=1 core-by-reset=1792751600:2 core-unread=0$/m,
    );
  }
});

test("a 4xx or 5xx answer is a lane run report row, by path with no query; a 2xx or 304 is not", async () => {
  await withBudget({ API_BUDGET_TOKEN: "github-token" }, async () => {
    const answers = [404, 200, 304, 503];
    const send = countRequests(
      async () => new Response(null, { status: answers.shift(), headers: READING }),
    );
    await send(`${API}/repos/o/r/pulls/1?per_page=100&token=x`);
    await send(`${API}/repos/o/r`);
    await send(`${API}/repos/o/r`);
    await send(`${API}/graphql`, { method: "post" });
    const file = join(process.env.RUNNER_TEMP, "lane-run-report", "api-failures.jsonl");
    assert.deepEqual(
      readFileSync(file, "utf8")
        .trim()
        .split("\n")
        .map((line) => JSON.parse(line)),
      [
        { method: "GET", path: "/repos/o/r/pulls/1", status: 404 },
        { method: "POST", path: "/graphql", status: 503 },
      ],
    );
  });
});

test("a GET 404 on a tag ref is no lane run report row, twice over; a 404 on another ref still is", async () => {
  await withBudget({ API_BUDGET_TOKEN: "github-token" }, async () => {
    const answers = [404, 404, 404];
    const send = countRequests(
      async () => new Response(null, { status: answers.shift(), headers: READING }),
    );
    await send(`${API}/repos/o/r/git/ref/tags/main`);
    await send(`${API}/repos/o/r/git/ref/tags/main`);
    await send(`${API}/repos/o/r/git/ref/heads/main`);
    const file = join(process.env.RUNNER_TEMP, "lane-run-report", "api-failures.jsonl");
    assert.deepEqual(
      readFileSync(file, "utf8")
        .trim()
        .split("\n")
        .map((line) => JSON.parse(line)),
      [{ method: "GET", path: "/repos/o/r/git/ref/heads/main", status: 404 }],
    );
  });
});

test("without RUNNER_TEMP a failed answer is returned and nothing is written", async () => {
  await withBudget({}, async () => {
    delete process.env.RUNNER_TEMP;
    const send = countRequests(async () => new Response("{}", { status: 500 }));
    assert.equal((await send(`${API}/x`)).status, 500);
  });
});
