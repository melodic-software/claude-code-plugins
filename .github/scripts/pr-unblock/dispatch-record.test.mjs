import assert from "node:assert/strict";
import { test } from "node:test";

import { sendDispatch } from "./dispatch-record.mjs";

const HEAD = "a".repeat(40);
const lost = (code = "ECONNRESET") => new TypeError("fetch failed", { cause: Object.assign(new Error(`read ${code}`), { code }) });

function fakeApi(answers) {
  const sent = [];
  return {
    sent,
    async dispatchWorkflow(request) {
      sent.push(request);
      const answer = answers.shift();
      if (answer instanceof Error) {
        throw answer;
      }
      return { workflowRunId: answer };
    },
  };
}

async function send(api, options = {}) {
  const lines = [];
  const settled = await sendDispatch(api, (line) => lines.push(line), {
    workflow: "pr-unblock-resolve-conflicts.yml",
    base: "main",
    node: { number: 7, headRefOid: HEAD },
    inputs: { "pr-number": "7" },
    ...options,
  }).then(
    (id) => ({ id }),
    (error) => ({ error }),
  );
  return { ...settled, lines };
}

test("a dispatch is sent on the base branch and logs its run id", async () => {
  const api = fakeApi([38000000001]);
  const { id, lines } = await send(api, { label: "fix-ci ", note: () => " (cause: x)" });
  assert.equal(id, "38000000001");
  assert.deepEqual(api.sent, [{ workflow: "pr-unblock-resolve-conflicts.yml", ref: "refs/heads/main", inputs: { "pr-number": "7" } }]);
  assert.deepEqual(lines, [`dispatched fix-ci #7 head ${HEAD} workflow_run_id=38000000001 (cause: x)`]);
});

test("a node with no head logs no head", async () => {
  const { lines } = await send(fakeApi([38000000001]), { node: { number: 7 } });
  assert.deepEqual(lines, ["dispatched #7 workflow_run_id=38000000001"]);
});

for (const code of ["ECONNRESET", "UND_ERR_SOCKET"]) {
  test(`a dispatch whose connection broke (${code}) with no run listed is sent once more`, async () => {
    const api = fakeApi([lost(code), 38000000002]);
    const { id, lines } = await send(api);
    assert.equal(id, "38000000002");
    assert.equal(api.sent.length, 2);
    assert.deepEqual(api.sent[0], api.sent[1]);
    assert.match(lines[0], new RegExp(`^::warning::#7: the pr-unblock-resolve-conflicts.yml dispatch got no answer \\(TypeError ${code}\\); sending it once more$`));
  });
}

test("a dispatch whose connection broke is not sent again when findStarted lists its run", async () => {
  const api = fakeApi([lost()]);
  const { id, lines } = await send(api, { findStarted: async () => ({ id: 38000000077 }) });
  assert.equal(id, "38000000077");
  assert.equal(api.sent.length, 1);
  assert.match(lines[0], /run 38000000077 for it is listed, so it is not sent again$/);
});

test("a dispatch is sent at most twice, and any other error never again", async () => {
  const twice = fakeApi([lost(), lost()]);
  assert.match((await send(twice, { throws: true })).error.message, /fetch failed/);
  assert.equal(twice.sent.length, 2);

  const refused = fakeApi([new Error("returned 422")]);
  const { error } = await send(refused, { throws: true, findStarted: async () => assert.fail("an HTTP answer lists no runs") });
  assert.match(error.message, /returned 422/);
  assert.equal(refused.sent.length, 1);
});

test("by default a failed dispatch logs an error and returns null", async () => {
  const failed = await send(fakeApi([new Error("boom")]), { errorLabel: "fix-ci " });
  assert.equal(failed.id, null);
  assert.deepEqual(failed.lines, ["::error::#7: fix-ci dispatch failed: boom"]);

  const invalid = await send(fakeApi([null]), { errorLabel: "fix-ci " });
  assert.equal(invalid.id, null);
  assert.deepEqual(invalid.lines, ["::error::#7: fix-ci dispatch returned no valid workflow_run_id"]);
});

test("with throws a failed dispatch throws and logs nothing", async () => {
  const failed = await send(fakeApi([new Error("boom")]), { throws: true });
  assert.equal(failed.error.message, "boom");
  assert.deepEqual(failed.lines, []);

  const invalid = await send(fakeApi([null]), { throws: true });
  assert.equal(invalid.error.message, "#7: dispatch returned no valid workflow_run_id");
  assert.deepEqual(invalid.lines, []);
});
