// test-scope: .github/capabilities/upstream-changelog/npm-latest-release.ts
import assert from "node:assert/strict";
import { test } from "node:test";

import { readLatestClaudeCodeRelease } from "./npm-latest-release.ts";

const EXPECTED_NPM_LATEST_URL = "https://registry.npmjs.org/@anthropic-ai/claude-code/latest";

test("readLatestClaudeCodeRelease fetches NPM_LATEST_URL with timeout signal and decodes string version", async () => {
  let seenUrl: string | URL | Request | undefined;
  let seenSignal: AbortSignal | null | undefined;
  const fetchImpl: typeof fetch = async (input, init) => {
    seenUrl = input;
    seenSignal = init?.signal;
    return new Response(JSON.stringify({ version: "2.1.350" }), { status: 200 });
  };

  const result = await readLatestClaudeCodeRelease(fetchImpl);
  assert.deepEqual(result, { ok: true, version: "2.1.350" });
  assert.equal(seenUrl, EXPECTED_NPM_LATEST_URL);
  assert.ok(seenSignal instanceof AbortSignal);
});

test("readLatestClaudeCodeRelease returns empty version when payload version is not a string", async () => {
  for (const body of [{}, { version: 123 }, { version: null }]) {
    const result = await readLatestClaudeCodeRelease(
      async () => new Response(JSON.stringify(body), { status: 200 }),
    );
    assert.deepEqual(result, { ok: true, version: "" });
  }
});

test("readLatestClaudeCodeRelease returns http failure on non-2xx responses", async () => {
  const result = await readLatestClaudeCodeRelease(
    async () => new Response("unavailable", { status: 503 }),
  );
  assert.deepEqual(result, { ok: false, reason: "http", status: 503 });
});

test("readLatestClaudeCodeRelease returns error failure on fetch rejection or malformed JSON", async () => {
  const boom = new Error("network down");
  const rejected = await readLatestClaudeCodeRelease(async () => {
    throw boom;
  });
  assert.equal(rejected.ok, false);
  assert.equal(rejected.reason, "error");
  assert.equal(rejected.error, boom);

  const badJson = await readLatestClaudeCodeRelease(
    async () => new Response("not-json", { status: 200 }),
  );
  assert.equal(badJson.ok, false);
  assert.equal(badJson.reason, "error");
  assert.ok(badJson.error instanceof SyntaxError);
});
