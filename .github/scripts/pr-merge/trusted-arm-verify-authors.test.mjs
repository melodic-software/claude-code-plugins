// test-scope: plugins/source-control/.claude-plugin/plugin.json
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { tempDir } from "../../../lib/test-tmp.mjs";
import { ARM_MUTATION, AUTO_MERGE_STATE_QUERY, DETAIL_QUERY, PULLS_QUERY, WAKE_OUTPUT, decideTrusted, main } from "./enable-auto-merge.mjs";

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = "melodic-software/claude-code-plugins";
const HEAD = "c".repeat(40);
const FILES = ["plugins/work-items/README.md"];
const RECORDED = JSON.parse(readFileSync(join(HERE, "fixtures/trusted-arm-pulls.json"), "utf8"));
const DETAIL_PULL = JSON.parse(readFileSync(join(HERE, "fixtures/trusted-arm-detail.json"), "utf8")).answer.data.repository.pullRequest;
const BASE_ENV = {
  EVENT_NAME: "schedule",
  GITHUB_REPOSITORY: REPO,
  KILL_SWITCH: "proceed",
  REPORT_ONLY: "false",
  LANES_BOT_LOGIN: "melodic-automation-lanes[bot]",
  TRACKER_CONFIG: "/nonexistent/work-items.yaml",
  RESOLVED_CONFIG: join(HERE, "fixtures/enable-auto-merge-resolved.json"),
  TRUSTED_ACTORS: join(HERE, "fixtures/trusted-actors.json"),
  VERIFY_EVIDENCE_SCRIPT: join(HERE, "../../../plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence.py"),
};

function cleanPull() {
  const rec = RECORDED["19361"];
  return {
    id: "PR_500",
    number: 500,
    isDraft: false,
    isCrossRepository: false,
    isInMergeQueue: false,
    headRefOid: HEAD,
    baseRefOid: "d".repeat(40),
    body: "Closes #499\n\n## Summary\n\nDone.",
    author: { __typename: rec.user.type, login: rec.user.login, databaseId: rec.user.id },
    labels: { totalCount: 0, nodes: [] },
    autoMergeRequest: null,
    stack: null,
  };
}

async function runSweep(envOverrides) {
  const pull = cleanPull();
  const calls = [];
  const verified = [];
  let laneSourceReads = 0;
  const output = join(tempDir("verify-authors-arm-"), "output");
  writeFileSync(output, "");
  const lines = [];
  const log = console.log;
  console.log = (line) => lines.push(String(line));
  try {
    await main({
      env: { ...BASE_ENV, GITHUB_OUTPUT: output, ...envOverrides },
      github: async (method, path, body) => {
        calls.push({ method, path, query: body?.query });
        if (method === "POST" && path === "/graphql" && body.query === PULLS_QUERY) {
          return { data: { repository: { pullRequests: { pageInfo: { hasNextPage: false, endCursor: null }, nodes: [{ ...pull }] } } } };
        }
        if (method === "POST" && path === "/graphql" && body.query === DETAIL_QUERY) {
          const empty = { totalCount: 0, nodes: [] };
          return { data: { repository: { pullRequest: { ...DETAIL_PULL, comments: empty, files: { totalCount: 1, nodes: [{ path: FILES[0], changeType: "MODIFIED" }] }, labels: empty } } } };
        }
        if (method === "POST" && path === "/graphql" && body.query === AUTO_MERGE_STATE_QUERY) {
          return { data: { node: { state: "OPEN", headRefOid: HEAD, isInMergeQueue: false, autoMergeRequest: null } } };
        }
        if (method === "POST" && path === "/graphql" && body.query === ARM_MUTATION) {
          return { data: { enablePullRequestAutoMerge: { pullRequest: { autoMergeRequest: { enabledAt: "2026-11-27T15:00:00Z" } } } } };
        }
        if (method === "POST" && path === `/repos/${REPO}/issues/500/comments`) {
          return {};
        }
        if (method === "GET" && path.startsWith(`/repos/${REPO}/pulls/500/files`)) {
          return FILES.map((filename) => ({ filename }));
        }
        throw new Error(`unexpected call ${method} ${path}`);
      },
      verify: async () => {
        throw new Error("lane verify called");
      },
      trustedVerify: async (target) => {
        verified.push(target.number);
        return { refusal: null, needsHuman: false, head: target.headRefOid, atHead: ["pass"], earlierFails: [], ignored: 0, detail: null, supersededAtHead: false };
      },
      laneSource: () => {
        laneSourceReads += 1;
        return [];
      },
      room: async () => ({ refusal: null, unreadable: null, count: 0, cap: 5, queued: [], rung: "C2" }),
      whole: { recover: () => [], request: () => null, toggle: () => null },
      sleep: async () => {},
      now: () => Date.parse("2026-11-27T15:00:00Z"),
    });
  } finally {
    console.log = log;
  }
  const armed = calls.filter(({ query }) => query === ARM_MUTATION).length;
  const outcome = readFileSync(output, "utf8").split("\n").find((line) => line.startsWith(`${WAKE_OUTPUT}=`))?.slice(WAKE_OUTPUT.length + 1);
  return { armed, calls, laneSourceReads, lines, outcome, verified };
}

test("VERIFY_AUTHORS=lane skips trusted-author file, lane-source, and verify reads while lanes-bot PRs still arm and unset/invalid falls back to lane-or-owner", async () => {
  const skipped = await runSweep({ VERIFY_AUTHORS: "lane" });
  assert.equal(skipped.armed, 0);
  assert.equal(skipped.laneSourceReads, 0);
  assert.deepEqual(skipped.verified, []);
  assert.equal(
    skipped.calls.some((call) => call.method === "GET" && call.path.startsWith(`/repos/${REPO}/pulls/500/files`)),
    false,
  );
  assert.ok(skipped.lines.some((line) => line.includes("#500 ") && line.includes("verify-authors is lane")));

  const none = { totalCount: 0, nodes: [] };
  const lanesBot = { ...cleanPull(), author: { __typename: "Bot", login: "melodic-automation-lanes", databaseId: 337595936 } };
  const armed = decideTrusted(
    lanesBot,
    "needs-human",
    {
      files: { paths: FILES, capped: false },
      laneSources: [],
      verify: { refusal: null, needsHuman: false, head: HEAD, atHead: ["pass"], earlierFails: [], ignored: 0, detail: null, supersededAtHead: false },
      comments: [],
      discussion: { comments: none, reviews: none, reviewThreads: none, labels: none },
    },
    "melodic-automation-lanes",
    undefined,
    { verifyAuthors: "lane" },
  );
  assert.equal(armed.action, "arm");

  const unset = await runSweep({});
  assert.equal(unset.armed, 1);

  for (const env of [{ VERIFY_AUTHORS: "" }, { VERIFY_AUTHORS: "Lane" }]) {
    const strict = await runSweep(env);
    assert.equal(strict.armed, 1);
    assert.ok(strict.lines.some((line) => line.startsWith("::warning::enable-auto-merge: ") && line.includes("falling back to lane-or-owner")));
  }
});
