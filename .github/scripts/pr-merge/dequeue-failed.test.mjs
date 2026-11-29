import assert from "node:assert/strict";
import { readFileSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { after, test } from "node:test";

import { DEQUEUE_MUTATION, QUEUE_ENTRY_QUERY } from "../pr-unblock/address-feedback.mjs";
import { main } from "./dequeue-failed.mjs";
import { tempDir } from "../../../lib/test-tmp.mjs";

const REPO = "melodic-software/claude-code-plugins";
const FAILED = "a".repeat(40);
const LATER = "c".repeat(40);
const dir = tempDir("dequeue-failed-");
after(() => rmSync(dir, { recursive: true, force: true }));

function github({ head = FAILED, queued = true, dequeueErrors = null } = {}) {
  const calls = [];
  const fetch = async (url, init) => {
    const body = JSON.parse(init.body);
    const token = init.headers.Authorization.replace("Bearer ", "");
    calls.push({ token, query: body.query, variables: body.variables });
    const data =
      body.query === QUEUE_ENTRY_QUERY
        ? { data: { repository: { pullRequest: { id: "PR_node41", headRefOid: head, mergeQueueEntry: queued ? { id: "MQE_41" } : null } } } }
        : body.query === DEQUEUE_MUTATION
          ? dequeueErrors === null
            ? { data: { dequeuePullRequest: { clientMutationId: null } } }
            : { errors: dequeueErrors.map((message) => ({ message })) }
          : assert.fail(`unexpected query ${body.query}`);
    return new Response(JSON.stringify(data), { status: 200, headers: { "content-type": "application/json" } });
  };
  return { calls, fetch };
}

async function run(fake, env = {}) {
  const output = join(dir, `output-${Math.random()}`);
  writeFileSync(output, "");
  const lines = [];
  const saved = globalThis.fetch;
  globalThis.fetch = fake.fetch;
  try {
    await main(
      { GITHUB_TOKEN: "actions-token", LANE_TOKEN: "lane-token", GITHUB_REPOSITORY: REPO, GITHUB_GRAPHQL_URL: "https://api.test/graphql", GITHUB_OUTPUT: output, PR: "41", HEAD_SHA: FAILED, ...env },
      { log: (line) => lines.push(line) },
    );
  } finally {
    globalThis.fetch = saved;
  }
  return { lines, output: readFileSync(output, "utf8"), calls: fake.calls };
}

const notice = (outcome) => `::notice title=hold-label-dequeue::pr=41 label=pr-verify-failed outcome=${outcome}`;

test("a fail wake dequeues the pull request queued at the failed head: the read on GITHUB_TOKEN, the dequeue on the lane token", async () => {
  const { lines, output, calls } = await run(github());
  assert.deepEqual(
    calls.map(({ token, query, variables }) => [token, query, variables]),
    [
      ["actions-token", QUEUE_ENTRY_QUERY, { owner: "melodic-software", name: "claude-code-plugins", pr: 41 }],
      ["lane-token", DEQUEUE_MUTATION, { id: "PR_node41" }],
    ],
  );
  assert.ok(lines.includes(notice("dequeued")), lines.join("\n"));
  assert.equal(output, "outcome=dequeued\n");
});

test("a fail wake on a pull request not in the merge queue reads once and writes nothing", async () => {
  const { lines, output, calls } = await run(github({ queued: false }));
  assert.deepEqual(calls.map(({ token }) => token), ["actions-token"]);
  assert.ok(lines.includes(notice("not-queued")), lines.join("\n"));
  assert.equal(output, "outcome=not-queued\n");
});

test("a fail wake whose judged head differs from the head the pull request is queued at leaves it queued", async () => {
  const { lines, output, calls } = await run(github({ head: LATER }));
  assert.deepEqual(calls.map(({ token }) => token), ["actions-token"]);
  assert.ok(lines.some((line) => line.startsWith(`#41: queued at ${LATER}, not at the failed head ${FAILED}`)), lines.join("\n"));
  assert.equal(output, "outcome=not-queued\n");
});

test("a refused dequeue warns, names the outcome, and the step still passes", async () => {
  const { lines, output } = await run(github({ dequeueErrors: ["Resource not accessible by integration"] }));
  assert.ok(lines.some((line) => line.startsWith("::warning::#41: could not dequeue it (GraphQL: Resource not accessible by integration)")), lines.join("\n"));
  assert.equal(output, "outcome=refused:dequeue-failed\n");
});

test("a pull request number or head that is not one fails before any call", async () => {
  for (const env of [{ PR: "041" }, { PR: "41; x" }, { HEAD_SHA: "" }, { HEAD_SHA: FAILED.toUpperCase() }, { LANE_TOKEN: "" }]) {
    const fake = github();
    await assert.rejects(run(fake, env), JSON.stringify(env));
    assert.deepEqual(fake.calls, [], JSON.stringify(env));
  }
});
