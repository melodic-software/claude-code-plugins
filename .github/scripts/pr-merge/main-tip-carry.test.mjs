// test-scope: scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { join } from "node:path";
import { test } from "node:test";

import { tempDir } from "../lib/github-test-helpers.mjs";
import { forgetMainTip, onMain } from "./head-ref-map.mjs";
import { mainCall, TIP } from "./on-main.fixture.mjs";
import { sharedReads } from "./rotation.mjs";

const REPO = "melodic-software/claude-code-plugins";

async function sweep(env, processes) {
  const shared = join(tempDir("main-tip-reads-"), "reads.json");
  const calls = [];
  const client = async (method, url) => {
    calls.push(url);
    return mainCall(url, { offMain: ["9".repeat(40)] });
  };
  const answers = [];
  for (let n = 0; n < processes; n += 1) {
    forgetMainTip();
    const actions = sharedReads(client, shared);
    answers.push(
      await onMain({ repo: REPO, actions, sha: "7".repeat(40), env }),
      await onMain({ repo: REPO, actions, sha: "9".repeat(40), env }),
    );
  }
  return {
    answers,
    refs: calls.filter((url) => url.includes("/git/ref/")).length,
    compares: calls.filter((url) => url.includes("/compare/")).length,
  };
}

test("a sweep's four reader processes read the 404 tag once each and main once, and with PR_MERGE_MAIN_TIP no ref, deciding the same", async () => {
  const before = await sweep({}, 4);
  assert.equal(before.refs, 5, "four unshared tag reads and one shared tip read");
  const after = await sweep({ PR_MERGE_MAIN_TIP: TIP }, 4);
  assert.equal(after.refs, 0, "no ref read with PR_MERGE_MAIN_TIP");
  assert.deepEqual(after.answers, before.answers);
  assert.deepEqual(before.answers, [true, false, true, false, true, false, true, false]);
  assert.equal(before.compares, 2, "each head compared once for the job");
  assert.equal(after.compares, 2, "each head compared once for the job");
});
