// test-scope: scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";

import { createRateLimitLatch } from "../../actions/log-api-budget/rate-guard.mjs";
import { createGitHubApi } from "./github-git-api.mjs";
import { droppedSocket, tempDir } from "./github-test-helpers.mjs";

test("createGitHubApi sends a read and each repeatable write again after a dropped socket, and createRef once", async () => {
  const dropped = () => droppedSocket({ code: "UND_ERR_SOCKET" });
  const script = [
    dropped(),
    { number: 7 },
    dropped(),
    { sha: "b" },
    dropped(),
    { sha: "t" },
    dropped(),
    { sha: "c" },
    dropped(),
    {},
    dropped(),
  ];
  const sent = [];
  const fetch = async (url, init) => {
    sent.push(`${init.method} ${url}`);
    const answer = script.shift();
    if (answer instanceof Error) {
      throw answer;
    }
    return new Response(JSON.stringify(answer), { status: 200 });
  };
  const api = createGitHubApi({
    token: "t",
    repository: "o/r",
    apiUrl: "https://api",
    fetch,
    sleep: async () => {},
  });
  assert.deepEqual(await api.getPull(7), { number: 7 });
  assert.equal(await api.createBlob("Zm9v"), "b");
  assert.equal(await api.createTree("base", []), "t");
  assert.equal(await api.createCommit("m", "t", ["p"]), "c");
  await api.updateRef("heads/x", "a".repeat(40), false);
  await assert.rejects(api.createRef("refs/heads/x", "a".repeat(40)), TypeError);
  const twice = (line) => [line, line];
  assert.deepEqual(sent, [
    ...twice("GET https://api/repos/o/r/pulls/7"),
    ...twice("POST https://api/repos/o/r/git/blobs"),
    ...twice("POST https://api/repos/o/r/git/trees"),
    ...twice("POST https://api/repos/o/r/git/commits"),
    ...twice("PATCH https://api/repos/o/r/git/refs/heads/x"),
    "POST https://api/repos/o/r/git/refs",
  ]);
});

test("createGitHubApi's failed ref update names GitHub's answer, with the token and credentials redacted and no line break", async () => {
  const token = `ghs_${"T".repeat(36)}`;
  const answers = [
    new Response(
      JSON.stringify({
        message: "Update is not a fast forward",
        documentation_url: "https://docs",
      }),
      { status: 422 },
    ),
    new Response(`bad\n::set-output name=x::${token} ${`github_pat_${"a".repeat(30)}`}`, {
      status: 403,
    }),
    new Response("", { status: 404 }),
  ];
  const fetch = async () => answers.shift();
  const api = createGitHubApi({
    token,
    repository: "o/r",
    apiUrl: "https://api",
    fetch,
    sleep: async () => {},
  });
  await assert.rejects(api.updateRef("heads/release/plugins", "a".repeat(40), false), {
    message:
      'PATCH git/refs/heads/release/plugins returned 422: {"message":"Update is not a fast forward"}',
  });
  await assert.rejects(api.updateRef("heads/x", "a".repeat(40), false), {
    message: "PATCH git/refs/heads/x returned 403: bad ::set-output name=x::[redacted] [redacted]",
  });
  await assert.rejects(api.updateRef("heads/x", "a".repeat(40), false), {
    message: "PATCH git/refs/heads/x returned 404",
  });
});

test("createGitHubApi reads a comparison and a tree", async () => {
  const sent = [];
  const fetch = async (url, init) => {
    sent.push(`${init.method} ${url}`);
    return new Response(JSON.stringify({ ok: 1 }), { status: 200 });
  };
  const api = createGitHubApi({
    token: "t",
    repository: "o/r",
    apiUrl: "https://api",
    fetch,
    sleep: async () => {},
  });
  await api.compare("a".repeat(40), "b".repeat(40));
  await api.getTree("c".repeat(40));
  assert.deepEqual(sent, [
    `GET https://api/repos/o/r/compare/${"a".repeat(40)}...${"b".repeat(40)}`,
    `GET https://api/repos/o/r/git/trees/${"c".repeat(40)}`,
  ]);
});

test("createGitHubApi refuses to build without a fetch, so no importer falls back to one the rate guard never sees", () => {
  assert.throws(
    () => createGitHubApi({ token: "t", repository: "o/r", apiUrl: "https://api" }),
    TypeError,
  );
});

test("createGitHubApi over the rate guard's fetch, as its checkout importers build it, sends nothing while the stop file holds the REST pool", async () => {
  const dir = tempDir("github-git-api-stop-");
  try {
    const nowMs = 1_800_000_000_000;
    const stopFile = join(dir, "stop");
    const compareOnce = async (stopLine) => {
      writeFileSync(stopFile, stopLine);
      const sent = [];
      const stub = async (url, init = {}) => {
        sent.push(`${init.method ?? "GET"} ${url}`);
        return new Response(JSON.stringify({ ok: 1 }), { status: 200 });
      };
      const latch = createRateLimitLatch({
        stopFile,
        now: () => nowMs,
        log: () => {},
        fail: () => {},
        limits: () => ({}),
      });
      const api = createGitHubApi({
        token: "t",
        repository: "o/r",
        apiUrl: "https://api",
        fetch: latch.guard(stub),
        sleep: async () => {},
      });
      return { sent, result: api.compare("a".repeat(40), "b".repeat(40)) };
    };
    const held = await compareOnce(`core ${nowMs / 1000 + 3600}\n`);
    await assert.rejects(held.result, { name: "RateLimitStop" });
    assert.deepEqual(held.sent, []);
    const open = await compareOnce("");
    await open.result;
    assert.deepEqual(open.sent, [
      `GET https://api/repos/o/r/compare/${"a".repeat(40)}...${"b".repeat(40)}`,
    ]);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
