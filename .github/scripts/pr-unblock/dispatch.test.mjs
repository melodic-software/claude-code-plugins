import assert from "node:assert/strict";
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";

import { createRateLimitLatch } from "../../actions/log-api-budget/rate-guard.mjs";
import { LIMIT_DEFAULTS } from "../work-resolve-issue/limits.mjs";
import { recordLine } from "../lib/conflict-record.mjs";
import { emptyRecord, markHandled, parseRecord, serializeRecord } from "./dispatch-record.mjs";
import { createGitHubApi, dispatchConflicting, dispatchSharedCopies, LIST_QUERY, listAll, main, PULL_QUERY, shareTimeline } from "./dispatch.mjs";
import { dispatchCiFixes } from "./fix-ci-dispatch.mjs";
import { dispatchDocsFixes } from "./fix-docs-dispatch.mjs";
import { budgetedFetch } from "./request-budget.mjs";
import { tempDir } from "../../../lib/test-tmp.mjs";

const CHECK_NAME = "pr-unblock-resolve-conflicts / resolve-conflicts";
const EARLIER_CHECK_NAME = "pr-unblock / resolve-conflicts";
// The lanes App bot's user id (https://github.com/melodic-software/standards/blob/main/components/trusted-actors/trusted-actors.json).
const LANES_APP = 337595936;
function pr_unblockTitle(activity, number) {
  const workflow = readFileSync(new URL("../../workflows/pr-unblock.yml", import.meta.url), "utf8");
  const raw = /^run-name:[ \t]*(.*)$/m.exec(workflow)?.[1] ?? "";
  const value = raw.startsWith('"') ? JSON.parse(raw.slice(0, raw.lastIndexOf('"') + 1)) : raw.split(/[ \t]#/)[0].trim();
  return value
    .replaceAll("${{ inputs.activity }}", activity)
    .replaceAll("${{ inputs.pr-number }}", String(number));
}
const SUCCESS_RUN = { status: "completed", conclusion: "success", output: { title: "Resolved" } };
const recordText = (activity, fields) =>
  `lane-outcome ${JSON.stringify({
    v: 1,
    lane: "pr-unblock",
    activity,
    outcome: "failure",
    credential: { secret: "PR_UNBLOCK_CLAUDE_CODE_OAUTH_TOKEN", kind: "oauth-token", role: "PR_UNBLOCK" },
    ...fields,
  })}`;
const resets = (at) => ({ resets: { at, window: "five_hour" } });
const failedRun = (completed, fields = {}) => ({
  name: EARLIER_CHECK_NAME,
  status: "completed",
  conclusion: "failure",
  completed_at: completed,
  output: {
    title: "Failed",
    summary: "The activity step failed.",
    ...(fields === null ? {} : { text: recordText("resolve-conflicts", { class: "rate-limit", ...fields }) }),
  },
});
const UNTRUSTED_SKIP = {
  status: "completed",
  conclusion: "neutral",
  output: { title: "Skipped: untrusted-trigger" },
};

function pr(number, overrides = {}) {
  return {
    number,
    isDraft: false,
    isCrossRepository: false,
    mergeable: "CONFLICTING",
    baseRefName: "main",
    headRefOid: String(number).padStart(40, "a"),
    ...overrides,
  };
}

const listedIn = (runs, workflow) => (Array.isArray(runs) ? (workflow === "pr-unblock.yml" ? [] : runs) : (runs[workflow] ?? []));

function fakeApi({
  baseTip = { oid: "b".repeat(40), committedAt: 0 },
  stops = new Map(),
  pages = [[]],
  requeries = [],
  checked = new Set(),
  failDispatch = new Set(),
  failChecks = new Set(),
  runIds = new Map(),
  workflowRuns = [],
  ciFixPulls = [],
  docsPulls = [],
  comments = new Map(),
  labelEvents = new Map(),
  reviewComments = new Map(),
  compare = () => assert.fail("no comparison expected"),
  named = new Map(),
} = {}) {
  const calls = { list: [], get: [], checks: [], stops: [], dispatch: [], runs: [], timeline: [], reviewComments: [], reviews: [], tips: [], docs: [], compares: [] };
  let round = 0;
  return {
    calls,
    async listCiFixCandidates() {
      return { rateLimit: { cost: 1, remaining: 4999 }, pullRequests: { nodes: ciFixPulls, pageInfo: { hasNextPage: false, endCursor: null } } };
    },
    async listDocsFixCandidates() {
      calls.docs.push("list");
      return { rateLimit: { cost: 1, remaining: 4999 }, pullRequests: { nodes: docsPulls, pageInfo: { hasNextPage: false, endCursor: null } } };
    },
    async readDocsFixHistory() {
      calls.docs.push("history");
      return { rateLimit: { cost: 1, remaining: 4999 }, pullRequest: { commits: { nodes: [] } } };
    },
    async readBaseTip(base) {
      calls.tips.push(base);
      if (baseTip instanceof Error) {
        throw baseTip;
      }
      return baseTip;
    },
    async listOpenPulls({ base, after }) {
      calls.list.push({ base, after });
      const index = after === undefined ? 0 : Number(after);
      return {
        nodes: pages[index],
        pageInfo: { hasNextPage: index + 1 < pages.length, endCursor: String(index + 1) },
      };
    },
    async listPullCommits() {
      return [];
    },
    async getCommit(sha) {
      return { sha, files: [] };
    },
    async compareCommits(base, head) {
      calls.compares.push(`${base}...${head}`);
      return compare(base, head);
    },
    async listPullFiles() {
      return [];
    },
    async getPulls(numbers) {
      calls.get.push([...numbers]);
      const answer = requeries[Math.min(round, requeries.length - 1)] ?? [];
      round += 1;
      return answer.filter((node) => numbers.includes(node.number));
    },
    async listCheckRuns({ sha, checkName, appId }) {
      if (named.has(`${sha} ${checkName}`)) {
        return named.get(`${sha} ${checkName}`);
      }
      if (!checkName.startsWith("pr-unblock / ")) {
        return [];
      }
      if (checkName === "pr-unblock / apply-conflict-patch") {
        calls.stops.push({ sha, appId });
        return stops.get(sha) ?? [];
      }
      calls.checks.push({ sha, checkName, appId });
      if (failChecks.has(sha)) {
        throw new Error("check-runs read failed");
      }
      if (checked instanceof Map) {
        return checked.get(sha) ?? [];
      }
      return checked.has(sha) ? [SUCCESS_RUN] : [];
    },
    async readRequiredRun() {
      return { run: null, jobs: [] };
    },
    async listTimeline(number) {
      calls.timeline.push(number);
      return [...(comments.get(number) ?? []).map((comment) => ({ event: "commented", ...comment })), ...(labelEvents.get(number) ?? [])];
    },
    async listReviewComments(number) {
      calls.reviewComments.push(number);
      return reviewComments.get(number) ?? [];
    },
    async listReviews(number) {
      calls.reviews.push(number);
      return [];
    },
    async listWorkflowRuns(workflow) {
      calls.runs.push(workflow);
      if (workflowRuns instanceof Error) {
        throw workflowRuns;
      }
      return listedIn(workflowRuns, workflow);
    },
    async dispatchWorkflow({ workflow, ref, inputs }) {
      calls.dispatch.push({ workflow, ref, inputs });
      if (failDispatch.has(inputs["pr-number"])) {
        throw new Error("dispatch failed");
      }
      if (runIds.has(inputs["pr-number"])) {
        return { workflowRunId: runIds.get(inputs["pr-number"]) };
      }
      return { workflowRunId: 9000 + Number(inputs["pr-number"]) };
    },
  };
}

function harness(apiOptions, options = {}) {
  const api = fakeApi(apiOptions);
  const sleeps = [];
  const lines = [];
  const run = () =>
    dispatchConflicting({
      api,
      runId: "4242",
      sleep: async (ms) => {
        sleeps.push(ms);
      },
      log: (line) => lines.push(line),
      ...options,
    });
  return { api, sleeps, lines, run };
}

const dispatchedNumbers = (api) => api.calls.dispatch.map((call) => call.inputs["pr-number"]);

test("dispatches only open, non-draft, same-repo CONFLICTING PRs into main", async () => {
  const { api, run } = harness({
    pages: [
      [
        pr(1),
        pr(2, { isDraft: true }),
        pr(3, { isCrossRepository: true }),
        pr(4, { mergeable: "MERGEABLE" }),
        pr(5, { baseRefName: "release" }),
      ],
    ],
  });
  await run();
  assert.deepEqual(dispatchedNumbers(api), ["1"]);
  assert.deepEqual(api.calls.list, [{ base: "main", after: undefined }]);
});

test("never dispatches resolve-conflicts on a Dependabot head", async () => {
  const dependabot = { login: "dependabot", databaseId: 49699333 };
  const { api, run } = harness({
    pages: [
      [
        pr(1, { headRefName: "dependabot/npm_and_yarn/x-1.2.3", author: dependabot }),
        pr(2, { headRefName: "dependabot/npm_and_yarn/x-1.2.3", author: { login: "octocat", databaseId: 583231 } }),
        pr(3, { headRefName: "feature/x", author: dependabot }),
        pr(4, { headRefName: "dependabot/pip/y-2.0.0", author: dependabot, mergeable: "UNKNOWN" }),
      ],
    ],
  });
  await run();
  assert.deepEqual(dispatchedNumbers(api), ["2", "3"]);
  assert.deepEqual(api.calls.get, []);
});

test("follows the listing past the first 100 PRs", async () => {
  const first = Array.from({ length: 100 }, (_, i) => pr(i + 1, { mergeable: "MERGEABLE" }));
  const second = Array.from({ length: 50 }, (_, i) =>
    pr(i + 101, { mergeable: i + 101 === 140 ? "CONFLICTING" : "MERGEABLE" }),
  );
  const { api, run } = harness({ pages: [first, second] });
  await run();
  assert.deepEqual(api.calls.list, [
    { base: "main", after: undefined },
    { base: "main", after: "1" },
  ]);
  assert.deepEqual(dispatchedNumbers(api), ["140"]);
});

test("re-queries an UNKNOWN PR 10 s apart and dispatches it once it reads CONFLICTING", async () => {
  const { api, sleeps, run } = harness({
    pages: [[pr(7, { mergeable: "UNKNOWN" })]],
    requeries: [[pr(7, { mergeable: "UNKNOWN" })], [pr(7)]],
  });
  await run();
  assert.deepEqual(sleeps, [10_000, 10_000]);
  assert.deepEqual(api.calls.get, [[7], [7]]);
  assert.deepEqual(dispatchedNumbers(api), ["7"]);
});

test("gives up on a PR still UNKNOWN after 5 re-queries, logging the skip", async () => {
  const { api, sleeps, lines, run } = harness({
    pages: [[pr(8, { mergeable: "UNKNOWN" })]],
    requeries: [[pr(8, { mergeable: "UNKNOWN" })]],
  });
  await run();
  assert.deepEqual(sleeps, [10_000, 10_000, 10_000, 10_000, 10_000]);
  assert.equal(api.calls.get.length, 5);
  assert.deepEqual(api.calls.dispatch, []);
  assert.ok(lines.some((line) => line.includes("#8") && /unknown/i.test(line)));
});

test("drops an UNKNOWN PR that resolves MERGEABLE or becomes a draft", async () => {
  const { api, run } = harness({
    pages: [[pr(9, { mergeable: "UNKNOWN" }), pr(10, { mergeable: "UNKNOWN" })]],
    requeries: [[pr(9, { mergeable: "MERGEABLE" }), pr(10, { isDraft: true })]],
  });
  await run();
  assert.equal(api.calls.get.length, 1);
  assert.deepEqual(api.calls.dispatch, []);
});

test("skips a PR whose current head already has a pr-unblock / resolve-conflicts check run", async () => {
  const done = pr(11);
  const { api, lines, run } = harness({
    pages: [[done, pr(12)]],
    checked: new Set([done.headRefOid]),
  });
  await run();
  assert.deepEqual(api.calls.checks[0], {
    sha: done.headRefOid,
    checkName: EARLIER_CHECK_NAME,
    appId: 15368,
  });
  assert.deepEqual(dispatchedNumbers(api), ["12"]);
  assert.ok(lines.some((line) => line.includes("#11")));
});

test("an untrusted-trigger neutral skip does not count as handled", async () => {
  const skipped = pr(13);
  const { api, run } = harness({
    pages: [[skipped]],
    checked: new Map([[skipped.headRefOid, [UNTRUSTED_SKIP]]]),
  });
  await run();
  assert.deepEqual(dispatchedNumbers(api), ["13"]);
});

test("an in-progress run or any other completed conclusion but a failure counts as handled", async () => {
  const running = pr(14);
  const otherNeutral = pr(16);
  const mixed = pr(17);
  const sameTitleRunning = pr(19);
  const { api, run } = harness({
    pages: [[running, otherNeutral, mixed, sameTitleRunning]],
    checked: new Map([
      [running.headRefOid, [{ status: "in_progress", conclusion: null, output: { title: null } }]],
      [
        otherNeutral.headRefOid,
        [
          {
            status: "completed",
            conclusion: "neutral",
            output: { title: "Skipped: not-conflicting" },
          },
        ],
      ],
      [mixed.headRefOid, [UNTRUSTED_SKIP, SUCCESS_RUN]],
      [
        sameTitleRunning.headRefOid,
        [{ ...UNTRUSTED_SKIP, status: "in_progress", conclusion: null }],
      ],
    ]),
  });
  await run();
  assert.deepEqual(api.calls.dispatch, []);
});

test("a limit-stopped run counts as handled only until its limit resets", async () => {
  const now = Date.parse("2026-10-17T12:00:00Z");
  const [statedPast, statedFuture, fallbackPast, fallbackFuture, noRecord] = [pr(21), pr(22), pr(23), pr(24), pr(25)];
  const { api, run } = harness(
    {
      pages: [[statedPast, statedFuture, fallbackPast, fallbackFuture, noRecord]],
      checked: new Map([
        [statedPast.headRefOid, [failedRun("2026-10-17T10:00:00Z", { ...resets("2026-10-17T11:00:00Z"), turns: 3 })]],
        [statedFuture.headRefOid, [failedRun("2026-10-17T10:00:00Z", resets("2026-10-17T13:00:00Z"))]],
        [fallbackPast.headRefOid, [failedRun("2026-10-17T06:00:00Z")]],
        [fallbackFuture.headRefOid, [failedRun("2026-10-17T08:00:00Z", { turns: 2 })]],
        [noRecord.headRefOid, [failedRun("2026-10-01T00:00:00Z", null)]],
      ]),
    },
    { now, maxDispatch: 10 },
  );
  await run();
  assert.deepEqual(dispatchedNumbers(api), ["21", "23", "25"]);
});

test("the resolved limits set how many reset limit stops hold a head", async () => {
  const now = Date.parse("2026-10-17T12:00:00Z");
  const stopped = pr(28);
  const apiOptions = { pages: [[stopped]], checked: new Map([[stopped.headRefOid, [failedRun("2026-10-17T06:00:00Z")]]]) };
  const defaults = harness(apiOptions, { now });
  await defaults.run();
  assert.deepEqual(dispatchedNumbers(defaults.api), ["28"]);
  const one = harness(apiOptions, { now, limits: { ...LIMIT_DEFAULTS, "limit-stops-per-head": 1 } });
  await one.run();
  assert.deepEqual(dispatchedNumbers(one.api), []);
});

const authRun = (completed) => ({
  ...failedRun(completed, null),
  output: { title: "Failed", summary: "The activity step failed.", text: recordText("resolve-conflicts", { class: "auth", turns: 1 }) },
});

test("a head whose run was refused its credential waits out fallback-reset, logged with its class, and is not recorded", async () => {
  const now = Date.parse("2026-10-25T22:03:00Z");
  const refused = pr(41);
  const reset = pr(42);
  const unrecorded = pr(43);
  const record = emptyRecord();
  const { api, lines, run } = harness(
    {
      pages: [[refused, reset, unrecorded]],
      checked: new Map([
        [refused.headRefOid, [authRun("2026-10-25T21:44:25Z")]],
        [reset.headRefOid, [authRun("2026-10-25T16:00:00Z")]],
        [unrecorded.headRefOid, [failedRun("2026-10-25T21:44:25Z", null)]],
      ]),
    },
    { now, record, maxDispatch: 9 },
  );
  await run();
  assert.deepEqual(dispatchedNumbers(api), ["42", "43"]);
  assert.ok(
    lines.includes(
      `::notice::#41: head ${refused.headRefOid}'s ${CHECK_NAME} stopped on class=auth; no resolve-conflicts before 2026-10-26T02:44:25.000Z`,
    ),
    lines.join("\n"),
  );
  assert.deepEqual([...(record.handled.get(CHECK_NAME) ?? [])], []);
});

test("a head with a success beside an unreset stop is skipped as handled, not as waiting", async () => {
  const now = Date.parse("2026-10-25T22:03:00Z");
  const done = pr(44);
  const { api, lines, run } = harness({ pages: [[done]], checked: new Map([[done.headRefOid, [authRun("2026-10-25T21:44:25Z"), SUCCESS_RUN]]]) }, { now });
  await run();
  assert.deepEqual(dispatchedNumbers(api), []);
  assert.ok(!lines.some((line) => line.includes("stopped on class=")), lines.join("\n"));
});

test("a failed run is retried until three failures stand on the head", async () => {
  const once = pr(31);
  const twice = pr(32);
  const thrice = pr(33);
  const failed = failedRun("2026-10-17T10:00:00Z", null);
  const record = emptyRecord();
  const { api, run } = harness(
    {
      pages: [[once, twice, thrice]],
      checked: new Map([
        [once.headRefOid, [failed]],
        [twice.headRefOid, [failed, failed]],
        [thrice.headRefOid, [failed, failed, failed]],
      ]),
    },
    { record, maxDispatch: 9 },
  );
  await run();
  assert.deepEqual(dispatchedNumbers(api), ["31", "32"]);
  assert.deepEqual([...(record.handled.get(CHECK_NAME) ?? [])], [thrice.headRefOid]);
});

const HELD_SKIP = { status: "completed", conclusion: "neutral", output: { title: "Skipped: awaiting-human" } };
const LABELS = (...names) => ({ labels: { nodes: names.map((name) => ({ name })) } });
const OWNER = { login: "kyle-sexton", id: 153232337, type: "User" };
const APP_USER = { login: "melodic-automation-lanes[bot]", id: LANES_APP, type: "Bot" };
const labeledBy = (actor) => [{ event: "labeled", actor, label: { name: "needs-human" }, created_at: "2026-10-18T10:00:00Z" }];
const escalationComment = (reason) => [
  {
    user: APP_USER,
    created_at: "2026-10-18T10:00:05Z",
    body: `<!-- work-items:escalation lane=pr-unblock kind=escalated -->\n<!-- pr-unblock resume-key=${"b".repeat(40)} -->\nStopped.\n\n- Reason: \`${reason}\``,
  },
];

test("a head skipped while held is dispatched once no hold label is on, and not recorded while held", async () => {
  const released = pr(41);
  const personHeld = pr(42, LABELS("needs-human"));
  const doNotMerge = pr(43, LABELS("do-not-merge"));
  const record = emptyRecord();
  const { api, run } = harness(
    {
      pages: [[released, personHeld, doNotMerge]],
      checked: new Map([
        [released.headRefOid, [HELD_SKIP]],
        [personHeld.headRefOid, [HELD_SKIP]],
        [doNotMerge.headRefOid, [HELD_SKIP]],
      ]),
      labelEvents: new Map([[42, labeledBy(OWNER)]]),
    },
    { record, appSenderId: LANES_APP, maxDispatch: 9 },
  );
  await run();
  assert.deepEqual(dispatchedNumbers(api), ["41"]);
  assert.deepEqual(api.calls.checks.map((call) => call.sha), [released.headRefOid], "a held PR's check runs are not read");
  assert.deepEqual([...(record.handled.get(CHECK_NAME) ?? [])], []);
});

test("another lane's escalation does not hold resolve-conflicts; its own does", async () => {
  const disputed = pr(51, LABELS("needs-human"));
  const unresolved = pr(52, LABELS("needs-human"));
  const { api, run } = harness(
    {
      pages: [[disputed, unresolved]],
      labelEvents: new Map([
        [51, labeledBy(APP_USER)],
        [52, labeledBy(APP_USER)],
      ]),
      comments: new Map([
        [51, escalationComment("feedback-disputed")],
        [52, escalationComment("unresolved-conflict")],
      ]),
    },
    { appSenderId: LANES_APP, maxDispatch: 9 },
  );
  await run();
  assert.deepEqual(dispatchedNumbers(api), ["51"]);
  const noApp = harness({ pages: [[disputed]], labelEvents: new Map([[51, labeledBy(APP_USER)]]), comments: new Map([[51, escalationComment("feedback-disputed")]]) });
  await noApp.run();
  assert.deepEqual(dispatchedNumbers(noApp.api), [], "with no lanes App id the label holds");
});

test("main reads a held PR's timeline once, however many dispatchers ask", async () => {
  const held = pr(61, LABELS("needs-human"));
  const ci = { ...ciFixPull(61), labels: { nodes: [{ name: "needs-human" }] } };
  const api = fakeApi({ pages: [[held]], ciFixPulls: [ci], labelEvents: new Map([[61, labeledBy(OWNER)]]) });
  const dir = tempDir("pr-unblock-dispatch-");
  try {
    await main(
      { GITHUB_TOKEN: "t", GITHUB_REPOSITORY: "o/r", GITHUB_RUN_ID: "1", GITHUB_OUTPUT: join(dir, "out"), APP_SENDER_ID: String(LANES_APP), BASE_PATH: dir },
      { api, sleep: async () => {}, log: () => {}, loadLimits: async () => LIMIT_DEFAULTS, loadAdoption: async () => ({}), loadOwnedBranches: async () => [] },
    );
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
  assert.deepEqual(api.calls.dispatch, [], "a person's label holds both");
  assert.deepEqual(api.calls.timeline, [61]);
  assert.deepEqual(api.calls.reviewComments, [], "a PR the timeline alone holds needs no review read");
});

const inlineReply = (user) => [{ id: 2, in_reply_to_id: 1, user, body: "Wait.", created_at: "2026-10-18T11:00:00Z", updated_at: "2026-10-18T11:00:00Z" }];

test("a person's inline review-thread reply since another lane's escalation holds both, read once", async () => {
  const held = pr(71, LABELS("needs-human"));
  const ci = { ...ciFixPull(71), labels: { nodes: [{ name: "needs-human" }] } };
  const api = fakeApi({
    pages: [[held]],
    ciFixPulls: [ci],
    labelEvents: new Map([[71, labeledBy(APP_USER)]]),
    comments: new Map([[71, escalationComment("feedback-disputed")]]),
    reviewComments: new Map([[71, inlineReply(OWNER)]]),
  });
  const dir = tempDir("pr-unblock-dispatch-");
  try {
    await main(
      { GITHUB_TOKEN: "t", GITHUB_REPOSITORY: "o/r", GITHUB_RUN_ID: "1", GITHUB_OUTPUT: join(dir, "out"), APP_SENDER_ID: String(LANES_APP), BASE_PATH: dir },
      { api, sleep: async () => {}, log: () => {}, loadLimits: async () => LIMIT_DEFAULTS, loadAdoption: async () => ({}), loadOwnedBranches: async () => [] },
    );
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
  assert.deepEqual(api.calls.dispatch, [], "the person's inline reply holds both");
  assert.deepEqual([api.calls.timeline, api.calls.reviewComments, api.calls.reviews], [[71], [71], [71]]);
});

test("a bot's inline review-thread reply leaves another lane's escalation workable for resolve-conflicts", async () => {
  const disputed = pr(81, LABELS("needs-human"));
  const { api, run } = harness(
    {
      pages: [[disputed]],
      labelEvents: new Map([[81, labeledBy(APP_USER)]]),
      comments: new Map([[81, escalationComment("feedback-disputed")]]),
      reviewComments: new Map([[81, inlineReply(APP_USER)]]),
    },
    { appSenderId: LANES_APP, maxDispatch: 9 },
  );
  await run();
  assert.deepEqual(dispatchedNumbers(api), ["81"]);
});

test("skips a PR while a resolve-conflicts run for it is queued or going, in its own workflow file or in pr-unblock.yml", async () => {
  for (const workflow of ["pr-unblock-resolve-conflicts.yml", "pr-unblock.yml"]) {
    for (const status of ["queued", "in_progress", "waiting", "pending"]) {
      const { api, lines, run } = harness({
        pages: [[pr(26), pr(27)]],
        workflowRuns: { [workflow]: [{ id: 1, status, display_title: pr_unblockTitle("resolve-conflicts", 26) }] },
      });
      await run();
      assert.deepEqual(api.calls.runs, ["pr-unblock-resolve-conflicts.yml", "pr-unblock.yml"], `${workflow} ${status}`);
      assert.deepEqual(dispatchedNumbers(api), ["27"], `${workflow} ${status}`);
      assert.ok(lines.some((line) => line.includes("#26") && line.includes("run 1")), `${workflow} ${status}`);
    }
  }
  const { api, run } = harness({
    pages: [[pr(26), pr(27)]],
    workflowRuns: [{ id: 1, status: "queued", display_title: "PR Unblock resolve-conflicts #26" }],
  });
  await run();
  assert.deepEqual(dispatchedNumbers(api), ["27"], "a queued run under the Title Case run-name holds its PR");
});

test("a finished run, another PR's run or another activity's run does not hold the dispatch", async () => {
  const { api, run } = harness({
    pages: [[pr(28)]],
    workflowRuns: [
      { id: 1, status: "completed", display_title: pr_unblockTitle("resolve-conflicts", 28) },
      { id: 2, status: "in_progress", display_title: pr_unblockTitle("resolve-conflicts", 280) },
      { id: 3, status: "queued", display_title: pr_unblockTitle("address-feedback", 28) },
    ],
  });
  await run();
  assert.deepEqual(dispatchedNumbers(api), ["28"]);
});

test("an unreadable run listing holds: nothing dispatched, a warning, and no failure", async () => {
  const { api, lines, run } = harness({
    pages: [[pr(29)]],
    workflowRuns: new Error("runs read failed"),
  });
  const result = await run();
  assert.deepEqual(api.calls.dispatch, []);
  assert.deepEqual(result, { dispatched: [], failed: 0 });
  assert.ok(lines.some((line) => line.startsWith("::warning::") && line.includes("could not be read") && line.includes("runs read failed")));
  assert.ok(!lines.some((line) => line.startsWith("::error::")));
});

const rateLimitedListing = () =>
  Object.assign(new Error("GET https://api.example/repos/o/r/actions/workflows/pr-unblock.yml/runs returned 403"), { rateLimited: true });

test("a rate-limited run listing defers: nothing dispatched, a warning, and no failure", async () => {
  const { api, lines, run } = harness({ pages: [[pr(29)]], workflowRuns: rateLimitedListing() });
  const result = await run();
  assert.deepEqual(api.calls.dispatch, []);
  assert.deepEqual(result, { dispatched: [], failed: 0 });
  assert.ok(lines.some((line) => line.startsWith("::warning::") && line.includes("rate limited") && line.includes("returned 403")));
  assert.ok(!lines.some((line) => line.startsWith("::error::")));
});

test("maxDispatch defaults to 3, in ascending PR number, logging the PRs left for a later run", async () => {
  const { api, lines, run } = harness({ pages: [[pr(25), pr(23), pr(21), pr(24), pr(22)]] });
  await run();
  assert.deepEqual(dispatchedNumbers(api), ["21", "22", "23"]);
  for (const left of ["#24", "#25"]) {
    assert.ok(
      lines.some((line) => line.includes(left) && /later run/.test(line)),
      left,
    );
  }
  assert.equal(api.calls.checks.length, 3);
});

test("maxDispatch can be overridden", async () => {
  const { api, run } = harness({ pages: [[pr(32), pr(31), pr(33)]] }, { maxDispatch: 1 });
  await run();
  assert.deepEqual(dispatchedNumbers(api), ["31"]);
});

test("a skipped PR does not use one of the maxDispatch slots", async () => {
  const done = pr(41);
  const { api, run } = harness({
    pages: [[done, pr(42), pr(43), pr(44), pr(45)]],
    checked: new Set([done.headRefOid]),
  });
  await run();
  assert.deepEqual(dispatchedNumbers(api), ["42", "43", "44"]);
});

test("dispatches pr-unblock-resolve-conflicts.yml on main with pr-number and dispatcher-run-id and no activity input, logging workflow_run_id", async () => {
  const { api, lines, run } = harness({ pages: [[pr(51)]] });
  const result = await run();
  assert.deepEqual(api.calls.dispatch, [
    {
      workflow: "pr-unblock-resolve-conflicts.yml",
      ref: "refs/heads/main",
      inputs: { "pr-number": "51", "dispatcher-run-id": "4242" },
    },
  ]);
  assert.ok(lines.some((line) => line.includes("#51") && line.includes("workflow_run_id=9051")));
  assert.equal(result.failed, 0);
});

test("a failed dispatch counts as a failure, a failed check-run read skips its PR with a warning, and the other PRs still go", async () => {
  const unreadable = pr(61);
  const { api, lines, run } = harness({
    pages: [[unreadable, pr(62), pr(63)]],
    failChecks: new Set([unreadable.headRefOid]),
    failDispatch: new Set(["62"]),
  });
  const result = await run();
  assert.deepEqual(dispatchedNumbers(api), ["62", "63"]);
  assert.equal(result.failed, 1);
  assert.ok(lines.some((line) => line.startsWith("::warning::#61:") && line.includes("check-runs read failed")));
});

test("a 200 dispatch with no workflow_run_id counts as failed and is not reported dispatched", async () => {
  const { api, lines, run } = harness({
    pages: [[pr(71), pr(72)]],
    runIds: new Map([["71", undefined]]),
  });
  const result = await run();
  assert.deepEqual(dispatchedNumbers(api), ["71", "72"]);
  assert.deepEqual(result.dispatched, [{ number: 72, workflowRunId: "9072" }]);
  assert.equal(result.failed, 1);
  assert.ok(lines.some((line) => line.startsWith("::error::") && line.includes("#71")));
  assert.ok(!lines.some((line) => line.startsWith("dispatched #71")));
});

test("a dispatch with an unusable workflow_run_id still uses one of the maxDispatch slots", async () => {
  const { api, lines, run } = harness({
    pages: [[pr(131), pr(132), pr(133), pr(134)]],
    runIds: new Map([["131", undefined]]),
  });
  const result = await run();
  assert.deepEqual(dispatchedNumbers(api), ["131", "132", "133"]);
  assert.deepEqual(result.dispatched, [
    { number: 132, workflowRunId: "9132" },
    { number: 133, workflowRunId: "9133" },
  ]);
  assert.equal(result.failed, 1);
  assert.ok(lines.some((line) => line.includes("#134") && /later run/.test(line)));
});

test("a dispatch call that throws still uses one of the maxDispatch slots", async () => {
  const { api, lines, run } = harness({
    pages: [[pr(141), pr(142), pr(143), pr(144)]],
    failDispatch: new Set(["141"]),
  });
  const result = await run();
  assert.deepEqual(dispatchedNumbers(api), ["141", "142", "143"]);
  assert.equal(result.failed, 1);
  assert.ok(lines.some((line) => line.includes("#144") && /later run/.test(line)));
});

test("a workflow_run_id that is not 1 to 15 digits without a leading zero counts as failed", async () => {
  const bad = [
    ["81", "0123"],
    ["82", 0],
    ["83", "12a"],
    ["84", 1.5],
    ["85", "1234567890123456"],
    ["86", ""],
    ["87", null],
    ["88", -5],
  ];
  const { lines, run } = harness(
    { pages: [bad.map(([number]) => pr(Number(number)))], runIds: new Map(bad) },
    { maxDispatch: 10 },
  );
  const result = await run();
  assert.deepEqual(result.dispatched, []);
  assert.equal(result.failed, bad.length);
  for (const [number] of bad) {
    assert.ok(
      lines.some((line) => line.startsWith("::error::") && line.includes(`#${number}`)),
      number,
    );
  }
});

test("a check-run read that fails, on a 5xx after its retries or any other answer, skips that PR with a warning and fails nothing", async () => {
  const { api, lines, run } = harness({ pages: [[pr(97), pr(98)]] });
  const listCheckRuns = api.listCheckRuns;
  let error = Object.assign(new Error("GET check-runs returned 503"), { status: 503 });
  api.listCheckRuns = async (query) => {
    if (query.sha === pr(97).headRefOid) {
      throw error;
    }
    return listCheckRuns(query);
  };
  assert.deepEqual(await run(), { dispatched: [{ number: 98, workflowRunId: "9098" }], failed: 0 });
  assert.ok(lines.some((line) => line.startsWith("::warning::#97:") && line.includes("503")));
  error = Object.assign(new Error("GET check-runs returned 401"), { status: 401 });
  assert.equal((await run()).failed, 0);
  assert.ok(lines.some((line) => line.startsWith("::warning::#97:") && line.includes("401")));
  assert.ok(!lines.some((line) => line.startsWith("::error::")));
});

test("a mergeable re-query that fails skips the PRs it was for with a warning, fails nothing, and the others still go", async () => {
  const { api, lines, run } = harness({ pages: [[pr(201, { mergeable: "UNKNOWN" }), pr(202)]] });
  api.getPulls = async () => {
    throw Object.assign(new Error("POST https://api.example/graphql returned 404"), { status: 404 });
  };
  assert.deepEqual(await run(), { dispatched: [{ number: 202, workflowRunId: "9202" }], failed: 0 });
  assert.ok(lines.includes("::warning::could not re-query the mergeable state of #201: POST https://api.example/graphql returned 404; skipped, a later run retries"), lines.join("\n"));
  assert.ok(!lines.some((line) => line.includes("still UNKNOWN")), "a failed re-query is not reported as still UNKNOWN");
});

test("a 15-digit workflow_run_id is accepted", async () => {
  const { run } = harness({
    pages: [[pr(91)]],
    runIds: new Map([["91", 123456789012345]]),
  });
  const result = await run();
  assert.deepEqual(result.dispatched, [{ number: 91, workflowRunId: "123456789012345" }]);
  assert.equal(result.failed, 0);
});

async function runMain(apiOptions, limits = LIMIT_DEFAULTS, now = undefined) {
  const dir = tempDir("pr-unblock-dispatch-");
  const output = join(dir, "output");
  writeFileSync(output, "");
  try {
    const code = await main(
      {
        GITHUB_TOKEN: "t0ken",
        GITHUB_REPOSITORY: "octo/repo",
        GITHUB_RUN_ID: "4242",
        GITHUB_OUTPUT: output,
        APP_SENDER_ID: String(LANES_APP),
      },
      { api: fakeApi(apiOptions), sleep: async () => {}, log: () => {}, loadLimits: async () => limits, loadAdoption: async () => ({}), loadOwnedBranches: async () => [], now },
    );
    return { code, output: readFileSync(output, "utf8") };
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("main writes run-ids to GITHUB_OUTPUT in ascending PR order", async () => {
  const { code, output } = await runMain({
    pages: [[pr(103), pr(101), pr(102)]],
    runIds: new Map([
      ["101", 38255833396],
      ["102", 38255833401],
      ["103", 38255833399],
    ]),
  });
  assert.equal(code, 0);
  assert.equal(output, "listed=true\nrun-ids=38255833396 38255833401 38255833399\n");
});

test("main writes the recorded ids and exits 1 when another dispatch failed", async () => {
  const { code, output } = await runMain({
    pages: [[pr(111), pr(112), pr(113)]],
    failDispatch: new Set(["112"]),
    runIds: new Map([
      ["111", 500],
      ["113", undefined],
    ]),
  });
  assert.equal(code, 1);
  assert.equal(output, "listed=true\nrun-ids=500\n");
});

test("main records a review-dependency dispatch beside the conflict dispatches", async () => {
  const dependabot = pr(131, {
    mergeable: "MERGEABLE",
    author: { login: "dependabot", databaseId: 49699333 },
    headRefName: "dependabot/npm_and_yarn/x-2.0.0",
    title: "build(deps): bump x from 1.0.0 to 2.0.0",
    body: "",
    labels: { nodes: [] },
    changedFiles: 0,
  });
  const { code, output } = await runMain({ pages: [[pr(130), dependabot]] });
  assert.equal(code, 0);
  assert.equal(output, "listed=true\nrun-ids=9130 9131\n");
});

test("main holds a limit-stopped review-dependency head until its reset, by the resolved limits", async () => {
  const dependabot = pr(135, {
    mergeable: "MERGEABLE",
    author: { login: "dependabot", databaseId: 49699333 },
    headRefName: "dependabot/npm_and_yarn/x-2.0.0",
    title: "build(deps): bump x from 1.0.0 to 2.0.0",
    body: "",
    labels: { nodes: [] },
    changedFiles: 0,
  });
  const stop = {
    name: "pr-unblock / review-dependency",
    status: "completed",
    conclusion: "failure",
    started_at: "2026-10-17T10:00:00Z",
    completed_at: "2026-10-17T10:00:00Z",
    output: { title: "Failed", text: recordText("review-dependency", { class: "rate-limit", ...resets("2026-10-17T11:00:00Z") }) },
  };
  const options = { pages: [[dependabot]], checked: new Map([[dependabot.headRefOid, [stop]]]) };
  const before = await runMain(options, LIMIT_DEFAULTS, Date.parse("2026-10-17T10:30:00Z"));
  assert.deepEqual(before, { code: 0, output: "listed=true\n" }, "held before the reset");
  const after = await runMain(options, LIMIT_DEFAULTS, Date.parse("2026-10-17T12:00:00Z"));
  assert.deepEqual(after, { code: 0, output: "listed=true\nrun-ids=9135\n" }, "dispatched after the reset");
  const capped = await runMain(options, { ...LIMIT_DEFAULTS, "limit-stops-per-head": 1 }, Date.parse("2026-10-17T12:00:00Z"));
  assert.deepEqual(capped, { code: 0, output: "listed=true\n" }, "one stop reaches a cap of 1");
});

const ciFixPull = (number) => {
  const head = String(number).padStart(40, "c");
  return {
    number,
    isDraft: false,
    isCrossRepository: false,
    baseRefName: "main",
    headRefOid: head,
    author: { login: "melodic-automation-lanes", databaseId: LANES_APP },
    labels: { nodes: [] },
    commits: {
      nodes: [
        {
          commit: {
            oid: head,
            statusCheckRollup: {
              contexts: {
                nodes: [
                  { __typename: "CheckRun", name: "ci-status", status: "COMPLETED", conclusion: "FAILURE", checkSuite: { app: { databaseId: 15368 } } },
                  { __typename: "StatusContext", context: "ci-lanes", state: "FAILURE", creator: { __typename: "Bot", login: "github-actions", databaseId: 41898282 } },
                ],
              },
            },
          },
        },
      ],
    },
  };
};

test("main records fix-ci dispatches beside the others, capped by limits.fix-ci-per-run", async () => {
  const pulls = [ciFixPull(141), ciFixPull(142), ciFixPull(143)];
  const capped = await runMain({ pages: [[pr(140)]], ciFixPulls: pulls }, { ...LIMIT_DEFAULTS, "fix-ci-per-run": 1, "fix-ci-restarts": 1 });
  assert.deepEqual(capped, { code: 0, output: "listed=true\nrun-ids=9140 9141\n" });
  const fallback = await runMain({ pages: [[]], ciFixPulls: pulls });
  assert.deepEqual(fallback, { code: 0, output: "listed=true\nrun-ids=9141 9142\n" }, "with no fix-ci limit the default of 2 holds");
});

const docsPull = (number) => {
  const head = String(number).padStart(40, "d");
  return {
    number,
    isDraft: false,
    isCrossRepository: false,
    baseRefName: "main",
    headRefOid: head,
    author: { __typename: "User", login: "someone", databaseId: 4242 },
    labels: { nodes: [] },
    files: { nodes: [{ path: "README.md" }], pageInfo: { hasNextPage: false } },
    commits: { nodes: [{ commit: { oid: head, statusCheckRollup: { contexts: { nodes: [] } } } }] },
  };
};

test("a push, tick or hand run starts no fix-docs, with fix-docs candidates listed and limits.fix-docs-per-run on", async () => {
  for (const limits of [{ ...LIMIT_DEFAULTS, "fix-docs-per-run": 2 }, { ...LIMIT_DEFAULTS, "fix-docs-per-run": undefined }]) {
    const api = fakeApi({ pages: [[pr(170)]], docsPulls: [docsPull(171), docsPull(172)] });
    const dir = tempDir("pr-unblock-dispatch-");
    try {
      const out = join(dir, "out");
      const code = await main(
        { GITHUB_TOKEN: "t", GITHUB_REPOSITORY: "o/r", GITHUB_RUN_ID: "1", GITHUB_OUTPUT: out, APP_SENDER_ID: String(LANES_APP), BASE_PATH: dir },
        { api, sleep: async () => {}, log: () => {}, loadLimits: async () => limits, loadAdoption: async () => ({}), loadOwnedBranches: async () => [] },
      );
      assert.equal(code, 0);
      assert.equal(readFileSync(out, "utf8"), "listed=true\nrun-ids=9170\n", "only the conflicting PR's resolve-conflicts run");
      assert.deepEqual(api.calls.dispatch.filter((call) => call.workflow === "pr-refine.yml"), [], "no pr-refine.yml dispatch");
      assert.deepEqual(api.calls.docs, [], "no fix-docs listing or history read");
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  }
});

async function mainWithFailedListing(error) {
  const api = fakeApi({ pages: [[pr(181)]], ciFixPulls: [ciFixPull(182)], workflowRuns: error });
  const lines = [];
  const dir = tempDir("pr-unblock-dispatch-");
  try {
    const code = await main(
      { GITHUB_TOKEN: "t", GITHUB_REPOSITORY: "o/r", GITHUB_RUN_ID: "1", GITHUB_OUTPUT: join(dir, "out"), APP_SENDER_ID: String(LANES_APP), BASE_PATH: dir },
      { api, sleep: async () => {}, log: (line) => lines.push(line), loadLimits: async () => LIMIT_DEFAULTS, loadAdoption: async () => ({}), loadOwnedBranches: async () => [] },
    );
    return { api, code, lines };
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("main lists each workflow's runs once, and a rate-limited listing ends the run green with nothing dispatched", async () => {
  const { api, code, lines } = await mainWithFailedListing(rateLimitedListing());
  assert.equal(code, 0);
  assert.deepEqual(api.calls.dispatch, []);
  assert.deepEqual(
    api.calls.runs,
    ["pr-unblock-resolve-conflicts.yml", "pr-unblock.yml", "pr-unblock-fix-ci.yml"],
    "resolve-conflicts and fix-ci each list their own file, pr-unblock.yml is listed once for both, and no pr-refine.yml listing is read",
  );
  assert.ok(lines.includes("dispatched 0 run(s), 0 failure(s)"));
});

test("main also ends green with nothing dispatched on a run listing that fails for any other reason", async () => {
  const { api, code, lines } = await mainWithFailedListing(new Error("GET runs returned 404"));
  assert.equal(code, 0);
  assert.deepEqual(api.calls.dispatch, []);
  assert.ok(lines.includes("dispatched 0 run(s), 0 failure(s)"));
  assert.ok(lines.some((line) => line.startsWith("::warning::pr-unblock-resolve-conflicts.yml run listing could not be read (GET runs returned 404)")), lines.join("\n"));
});

test("main ends green, dispatching and recording nothing, on an open pull request listing it cannot read", async () => {
  const api = fakeApi({ pages: [[pr(185)]] });
  api.listOpenPulls = async () => {
    throw Object.assign(new Error("POST https://api.example/graphql returned 401"), { status: 401 });
  };
  const lines = [];
  const dir = tempDir("pr-unblock-dispatch-");
  try {
    const out = join(dir, "out");
    const code = await main(
      { GITHUB_TOKEN: "t", GITHUB_REPOSITORY: "o/r", GITHUB_RUN_ID: "1", GITHUB_OUTPUT: out, APP_SENDER_ID: String(LANES_APP), BASE_PATH: dir },
      { api, sleep: async () => {}, log: (line) => lines.push(line), loadLimits: async () => LIMIT_DEFAULTS, loadAdoption: async () => ({}), loadOwnedBranches: async () => [] },
    );
    assert.equal(code, 0);
    assert.deepEqual(api.calls.dispatch, []);
    assert.equal(existsSync(out), false, "no run-ids, record-changed or listed output");
    assert.deepEqual(lines, ["::warning::the open pull request listing could not be read (POST https://api.example/graphql returned 401); nothing dispatched, a later run retries"]);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

async function docsWithHistoryAnswers(answers, pulls) {
  const sent = new Map();
  const fetch = async (_url, init) => {
    const { number } = JSON.parse(init.body).variables;
    sent.set(number, (sent.get(number) ?? 0) + 1);
    const answer = answers.get(number)?.shift();
    if (answer) {
      return answer();
    }
    const data = { rateLimit: { cost: 1, remaining: 4999 }, repository: { pullRequest: { commits: { nodes: [] } } } };
    return new Response(JSON.stringify({ data }), { status: 200, headers: { "content-type": "application/json" } });
  };
  const latch = createRateLimitLatch({ log: () => {}, fail: () => {}, limits: () => ({}), stopFile: null });
  const budget = budgetedFetch({ fetch, log: () => {}, sleep: async () => {}, random: () => 0, latch });
  const adapter = createGitHubApi({ token: "t", repository: "o/r", apiUrl: "https://api.example", graphqlUrl: "https://api.example/graphql", fetch: budget.fetch });
  const api = { ...fakeApi({ docsPulls: pulls }), readDocsFixHistory: adapter.readDocsFixHistory };
  const lines = [];
  const { failed } = await dispatchDocsFixes({ api, runId: "1", log: (line) => lines.push(line), maxDispatch: 2 });
  return { api, failed, lines, sent };
}

const badGateway = () => new Response("bad gateway", { status: 502 });

test("a fix-docs history read answered 502 twice is sent again and the PR dispatched", async () => {
  const { api, failed, sent } = await docsWithHistoryAnswers(new Map([[191, [badGateway, badGateway]]]), [docsPull(191)]);
  assert.equal(sent.get(191), 3);
  assert.deepEqual(dispatchedNumbers(api), ["191"]);
  assert.equal(failed, 0);
});

test("a fix-docs history read that keeps answering 502 skips that PR with a warning, dispatches the others, and fails nothing", async () => {
  const always = Array.from({ length: 10 }, () => badGateway);
  const { api, failed, lines, sent } = await docsWithHistoryAnswers(new Map([[192, always]]), [docsPull(192), docsPull(193)]);
  assert.equal(sent.get(192), 3, "the first send and the two bounded retries");
  assert.deepEqual(dispatchedNumbers(api), ["193"]);
  assert.ok(lines.some((line) => line.startsWith("::warning::") && line.includes("#192") && line.includes("502")));
  assert.ok(!lines.some((line) => line.startsWith("::error::")));
  assert.equal(failed, 0);
});

test("a rate-limited fix-docs history read is sent once and holds that PR", async () => {
  const reset = Math.floor(Date.now() / 1000) + 19 * 60;
  const limited = () =>
    new Response('{"message":"API rate limit exceeded for installation."}', {
      status: 403,
      headers: { "x-ratelimit-remaining": "0", "x-ratelimit-reset": String(reset), "x-ratelimit-resource": "graphql" },
    });
  const { api, failed, lines, sent } = await docsWithHistoryAnswers(new Map([[194, [limited, limited]]]), [docsPull(194)]);
  assert.equal(sent.get(194), 1);
  assert.deepEqual(dispatchedNumbers(api), []);
  assert.ok(lines.some((line) => line.startsWith("::warning::#194: could not read fix-docs history or holds")), lines.join("\n"));
  assert.equal(failed, 0);
});

test("the adapter marks a run listing budgetedFetch gave up on as rate limited, and a refusal as not", async () => {
  const reset = Math.floor(Date.now() / 1000) + 19 * 60;
  const apiFor = (answer) => {
    const latch = createRateLimitLatch({ log: () => {}, fail: () => {}, limits: () => ({}), stopFile: null });
    const budget = budgetedFetch({ fetch: async () => answer, log: () => {}, sleep: async () => assert.fail("no wait fits"), latch });
    return createGitHubApi({ token: "t", repository: "o/r", apiUrl: "https://api.example", graphqlUrl: "https://api.example/graphql", fetch: budget.fetch });
  };
  const limited = apiFor(
    new Response('{"message":"API rate limit exceeded for installation."}', {
      status: 403,
      headers: { "x-ratelimit-remaining": "0", "x-ratelimit-reset": String(reset) },
    }),
  );
  await assert.rejects(limited.listWorkflowRuns("pr-unblock.yml"), (error) => error.rateLimited === true && /returned 403/.test(error.message));
  await assert.rejects(limited.listWorkflowRuns("pr-refine.yml"), (error) => error.rateLimited === true, "a refused later listing is rate limited too");
  const refused = apiFor(new Response('{"message":"Resource not accessible by integration"}', { status: 403, headers: { "x-ratelimit-remaining": "4000" } }));
  await assert.rejects(refused.listWorkflowRuns("pr-refine.yml"), (error) => error.rateLimited !== true && /returned 403/.test(error.message));
});

test("without the lanes App sender id main still dispatches conflicts, dispatches no fix-ci, and exits 1", async () => {
  const dir = tempDir("pr-unblock-dispatch-");
  try {
    const output = join(dir, "output");
    writeFileSync(output, "");
    const code = await main(
      { GITHUB_TOKEN: "t", GITHUB_REPOSITORY: "o/r", GITHUB_RUN_ID: "1", GITHUB_OUTPUT: output },
      { api: fakeApi({ pages: [[pr(150)]], ciFixPulls: [ciFixPull(151)] }), log: () => {}, loadLimits: async () => LIMIT_DEFAULTS, loadAdoption: async () => ({}), loadOwnedBranches: async () => [] },
    );
    assert.equal(code, 1);
    assert.equal(readFileSync(output, "utf8"), "listed=true\nrun-ids=9150\n");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("main appends each run id to RUN_IDS_FILE as soon as its dispatch returns", async () => {
  const dir = tempDir("pr-unblock-dispatch-");
  try {
    const file = join(dir, "ids");
    const api = fakeApi({ pages: [[pr(160), pr(161)]], runIds: new Map([["161", undefined]]) });
    const seen = [];
    const dispatch = api.dispatchWorkflow;
    api.dispatchWorkflow = async (request) => {
      seen.push(readFileSync(file, { encoding: "utf8", flag: "a+" }));
      return dispatch(request);
    };
    await main(
      { GITHUB_TOKEN: "t", GITHUB_REPOSITORY: "o/r", GITHUB_RUN_ID: "1", GITHUB_OUTPUT: join(dir, "out"), APP_SENDER_ID: String(LANES_APP), RUN_IDS_FILE: file },
      { api, log: () => {}, loadLimits: async () => LIMIT_DEFAULTS, loadAdoption: async () => ({}), loadOwnedBranches: async () => [] },
    );
    assert.deepEqual(seen, ["", "9160\n"], "the first id is on disk before the second dispatch");
    assert.equal(readFileSync(file, "utf8"), "9160\n", "an id that is not a run id is not recorded");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("main writes only listed to GITHUB_OUTPUT when no run was dispatched", async () => {
  const noPulls = await runMain({ pages: [[pr(121, { mergeable: "MERGEABLE" })]] });
  assert.deepEqual(noPulls, { code: 0, output: "listed=true\n" });
  const noRunId = await runMain({
    pages: [[pr(122)]],
    runIds: new Map([["122", undefined]]),
  });
  assert.deepEqual(noRunId, { code: 1, output: "listed=true\n" });
});

test("the GitHub adapter sends the dispatch on a connection no earlier request used", async () => {
  const { createServer } = await import("node:http");
  const seen = new Map();
  const used = [];
  const server = createServer((req, res) => {
    if (!seen.has(req.socket)) {
      seen.set(req.socket, seen.size + 1);
    }
    used.push(`${req.method} ${req.url.split("?")[0]} socket ${seen.get(req.socket)}`);
    const answers = {
      "/graphql": { data: { repository: { pullRequests: { nodes: [pr(1)], pageInfo: { hasNextPage: false, endCursor: null } } } } },
      "/repos/octo/repo/commits/abc/check-runs": { total_count: 0, check_runs: [] },
      "/repos/octo/repo/actions/workflows/pr-unblock.yml/dispatches": { workflow_run_id: 77 },
    };
    res.setHeader("content-type", "application/json");
    res.end(JSON.stringify(answers[req.url.split("?")[0]] ?? {}));
  });
  server.keepAliveTimeout = 60_000;
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  try {
    const apiUrl = `http://127.0.0.1:${server.address().port}`;
    const api = createGitHubApi({ token: "t0ken", repository: "octo/repo", apiUrl, graphqlUrl: `${apiUrl}/graphql`, fetch: globalThis.fetch });
    const pause = () => new Promise((resolve) => setTimeout(resolve, 50));
    await api.listOpenPulls({ base: "main" });
    await pause();
    await api.listCheckRuns({ sha: "abc", checkName: EARLIER_CHECK_NAME, appId: 15368 });
    await pause();
    assert.deepEqual(await api.dispatchWorkflow({ workflow: "pr-unblock.yml", ref: "refs/heads/main", inputs: {} }), { workflowRunId: 77 });
    const socket = (line) => line.split(" socket ")[1];
    const dispatch = used.at(-1);
    assert.match(dispatch, /^POST \/repos\/octo\/repo\/actions\/workflows\/pr-unblock\.yml\/dispatches /);
    assert.ok(!used.slice(0, -1).some((line) => socket(line) === socket(dispatch)), used.join("; "));
  } finally {
    server.closeAllConnections();
    server.close();
  }
});

test("the GitHub adapter calls the documented endpoints", async () => {
  const requests = [];
  const responses = [
    {
      data: {
        repository: {
          pullRequests: { nodes: [pr(1)], pageInfo: { hasNextPage: false, endCursor: null } },
        },
      },
    },
    { total_count: 1, check_runs: [SUCCESS_RUN] },
    { workflow_run_id: 77, run_url: "u", html_url: "h" },
    { total_count: 1, workflow_runs: [{ id: 5, status: "queued" }] },
    { status: "ahead", ahead_by: 2, commits: [{}], files: [{ filename: "a.md" }] },
  ];
  const fetchStub = async (url, init) => {
    requests.push({
      url,
      method: init.method,
      body: init.body && JSON.parse(init.body),
      auth: init.headers.Authorization,
    });
    const body = init.body && JSON.parse(init.body);
    if (url.endsWith("/dispatches") && body.return_run_details !== true) {
      responses.shift();
      return { ok: true, status: 204, json: async () => assert.fail("204 has no body") };
    }
    return { ok: true, status: 200, json: async () => responses.shift() };
  };
  const api = createGitHubApi({
    token: "t0ken",
    repository: "octo/repo",
    apiUrl: "https://api.example",
    graphqlUrl: "https://api.example/graphql",
    fetch: fetchStub,
  });
  const page = await api.listOpenPulls({ base: "main" });
  assert.equal(page.nodes[0].number, 1);
  assert.equal(requests[0].url, "https://api.example/graphql");
  assert.deepEqual(
    {
      owner: requests[0].body.variables.owner,
      name: requests[0].body.variables.name,
      base: requests[0].body.variables.base,
    },
    { owner: "octo", name: "repo", base: "main" },
  );
  assert.deepEqual(await api.listCheckRuns({ sha: "abc", checkName: EARLIER_CHECK_NAME, appId: 15368 }), [
    SUCCESS_RUN,
  ]);
  assert.equal(
    requests[1].url,
    "https://api.example/repos/octo/repo/commits/abc/check-runs?check_name=pr-unblock+%2F+resolve-conflicts&app_id=15368&filter=all&per_page=100",
  );
  const sent = await api.dispatchWorkflow({
    workflow: "pr-unblock.yml",
    ref: "refs/heads/main",
    inputs: { "pr-number": "1" },
  });
  assert.deepEqual(sent, { workflowRunId: 77 });
  assert.equal(
    requests[2].url,
    "https://api.example/repos/octo/repo/actions/workflows/pr-unblock.yml/dispatches",
  );
  assert.deepEqual(requests[2].body, {
    ref: "refs/heads/main",
    inputs: { "pr-number": "1" },
    return_run_details: true,
  });
  assert.equal(requests[2].method, "POST");
  assert.equal(requests[2].auth, "Bearer t0ken");
  assert.deepEqual(await api.listWorkflowRuns("pr-unblock.yml"), [{ id: 5, status: "queued" }]);
  assert.equal(
    requests[3].url,
    "https://api.example/repos/octo/repo/actions/workflows/pr-unblock.yml/runs?event=workflow_dispatch&per_page=100",
  );
  assert.deepEqual(await api.compareCommits(OLD_TIP, NEW_TIP), { status: "ahead", files: [{ filename: "a.md" }] });
  assert.equal(requests[4].url, `https://api.example/repos/octo/repo/compare/${OLD_TIP}...${NEW_TIP}?per_page=1`);
  await assert.rejects(api.compareCommits("main", NEW_TIP), /not a commit SHA/);
});

test("resolve-conflicts and fix-ci page through one listing: each page is one GraphQL request, and a failed page is sent again", async () => {
  const draft = (number) => ({ ...pr(number), isDraft: true, headRefOid: String(number).repeat(40).slice(0, 40) });
  const page = (nodes, endCursor) => ({
    data: {
      rateLimit: { cost: 2, remaining: 4000 },
      repository: { ref: { target: { committedDate: "2026-11-01T00:00:00Z" } }, pullRequests: { nodes, pageInfo: { hasNextPage: endCursor !== null, endCursor } } },
    },
  });
  const sent = [];
  let failSecondPage = true;
  const api = createGitHubApi({
    token: "t0ken",
    repository: "octo/repo",
    apiUrl: "https://api.example",
    graphqlUrl: "https://api.example/graphql",
    fetch: async (url, init) => {
      const body = JSON.parse(init.body);
      sent.push(body);
      if (body.variables.after === "c1" && failSecondPage) {
        failSecondPage = false;
        return { ok: false, status: 502, json: async () => ({}) };
      }
      return { ok: true, status: 200, json: async () => (body.variables.after === null ? page([draft(5)], "c1") : page([draft(6)], null)) };
    },
  });
  await assert.rejects(listAll(api, "main"), /returned 502/);
  assert.deepEqual((await listAll(api, "main")).map((node) => node.number), [5, 6]);
  const lines = [];
  const log = (line) => lines.push(line);
  assert.deepEqual(await dispatchCiFixes({ api, runId: "1", log, appSenderId: 100, maxDispatch: 2, restarts: 1 }), { dispatched: [], failed: 0 });
  assert.deepEqual(sent.map((body) => body.variables.after), [null, "c1", "c1"], "page 1 once, page 2 again only after it failed");
  assert.ok(sent.every((body) => body.query === LIST_QUERY));
  for (const n of [1, 2]) {
    assert.ok(lines.includes(`fix-ci listing page ${n}: rateLimit.cost=2 remaining=4000`), `fix-ci page ${n}`);
  }
  const ci = await api.listCiFixCandidates({ base: "main" });
  assert.equal(ci.baseCommittedAt, "2026-11-01T00:00:00Z");
  assert.equal(sent.length, 3, "the later view reads no page again");
  for (const field of ["mergeable", "changedFiles", "commits(last: 1) {\n          totalCount", "conclusion title completedAt", "first: 50"]) {
    assert.ok(LIST_QUERY.includes(field), field);
  }
});

test("fields only fix-docs reads are in its one-PR query, not the tick's listing", () => {
  for (const field of ["files(first: 100)", "additions", "deletions", "author { login }", "signature { isValid }", "author { user { login } }", "committer { email }"]) {
    assert.ok(PULL_QUERY.includes(field), `PULL_QUERY reads ${field}`);
    assert.ok(!LIST_QUERY.includes(field), `LIST_QUERY leaves out ${field}`);
  }
  assert.ok(!/\blogin\b/.test(LIST_QUERY), "LIST_QUERY reads no login");
});

test("the required-run read takes the newest pr-require-checks run that tested the head", async () => {
  const head = "c".repeat(40);
  const urls = [];
  const failed = (id, path, created) => ({ id, path, created_at: created, status: "completed", conclusion: "failure", head_repository: { full_name: "octo/repo" } });
  const contractOnly = [
    { name: "ci-status", conclusion: "failure" },
    { name: "Lint Repo", conclusion: "skipped" },
  ];
  const responses = [
    {
      total_count: 4,
      workflow_runs: [
        failed(11, ".github/workflows/pr-require-checks.yml", "2026-10-22T02:00:00Z"),
        failed(12, ".github/workflows/pr-require-checks.yml", "2026-10-22T03:00:00Z"),
        failed(13, ".github/workflows/pr-test-platforms.yml", "2026-10-22T04:00:00Z"),
        failed(14, ".github/workflows/pr-require-checks.yml", "2026-10-22T03:00:14Z"),
      ],
    },
    { total_count: 2, jobs: contractOnly },
    { total_count: 1, jobs: [{ name: "Test Node", conclusion: "cancelled" }] },
    { total_count: 0, workflow_runs: [] },
    { total_count: 1, workflow_runs: [failed(11, ".github/workflows/pr-require-checks.yml", "2026-10-22T02:00:00Z"), failed(13, ".github/workflows/pr-test-platforms.yml", "2026-10-22T04:00:00Z")] },
    { total_count: 1, jobs: [{ name: "Test Macos Planning Shared", conclusion: "failure" }] },
  ];
  const api = createGitHubApi({
    token: "t0ken",
    repository: "octo/repo",
    apiUrl: "https://api.example",
    graphqlUrl: "https://api.example/graphql",
    fetch: async (url) => {
      urls.push(url);
      return { ok: true, status: 200, json: async () => responses.shift() };
    },
  });
  assert.deepEqual(await api.readRequiredRun(head), {
    run: failed(12, ".github/workflows/pr-require-checks.yml", "2026-10-22T03:00:00Z"),
    jobs: [{ name: "Test Node", conclusion: "cancelled" }],
  });
  assert.deepEqual(urls, [
    `https://api.example/repos/octo/repo/actions/runs?head_sha=${head}&event=pull_request&per_page=100`,
    "https://api.example/repos/octo/repo/actions/runs/14/jobs?filter=latest&per_page=100",
    "https://api.example/repos/octo/repo/actions/runs/12/jobs?filter=latest&per_page=100",
  ]);
  assert.deepEqual(await api.readRequiredRun(head), { run: null, jobs: [] });
  assert.deepEqual(await api.readRequiredRun(head, ".github/workflows/pr-test-platforms.yml"), {
    run: failed(13, ".github/workflows/pr-test-platforms.yml", "2026-10-22T04:00:00Z"),
    jobs: [{ name: "Test Macos Planning Shared", conclusion: "failure" }],
  });
  assert.equal(urls.at(-1), "https://api.example/repos/octo/repo/actions/runs/13/jobs?filter=latest&per_page=100");
  await assert.rejects(api.readRequiredRun("main"), /not a commit SHA/);
});

test("the required-run read pages a run's jobs past 100, as a wide test-bash matrix lists them, and refuses a listing short of total_count", async () => {
  const head = "c".repeat(40);
  const run = { id: 31, path: ".github/workflows/pr-require-checks.yml", created_at: "2026-10-22T02:00:00Z", status: "completed", conclusion: "failure", head_repository: { full_name: "octo/repo" } };
  const shards = Array.from({ length: 101 }, (_, index) => ({ name: `Test Bash (${index})`, conclusion: index === 100 ? "failure" : "success" }));
  const jobs = [...shards, { name: "CI Status", conclusion: "failure" }];
  const read = (pagesServed) => {
    const urls = [];
    const responses = [{ total_count: 1, workflow_runs: [run] }, ...pagesServed];
    const api = createGitHubApi({
      token: "t0ken",
      repository: "octo/repo",
      apiUrl: "https://api.example",
      graphqlUrl: "https://api.example/graphql",
      fetch: async (url) => {
        urls.push(url);
        return { ok: true, status: 200, json: async () => responses.shift() };
      },
    });
    return { urls, result: api.readRequiredRun(head) };
  };
  const full = read([
    { total_count: jobs.length, jobs: jobs.slice(0, 100) },
    { total_count: jobs.length, jobs: jobs.slice(100) },
  ]);
  assert.deepEqual(await full.result, { run, jobs });
  assert.deepEqual(full.urls.slice(1), [
    "https://api.example/repos/octo/repo/actions/runs/31/jobs?filter=latest&per_page=100",
    "https://api.example/repos/octo/repo/actions/runs/31/jobs?filter=latest&per_page=100&page=2",
  ]);
  const short = read([
    { total_count: 300, jobs: jobs.slice(0, 100) },
    { total_count: 300, jobs: jobs.slice(100) },
  ]);
  await assert.rejects(short.result, /job listing is not complete/);
});

test("the required-run read skips a fork's newer run at the same head SHA", async () => {
  const head = "c".repeat(40);
  const urls = [];
  const own = { id: 21, path: ".github/workflows/pr-require-checks.yml", created_at: "2026-10-22T02:00:00Z", status: "completed", conclusion: "failure", head_repository: { full_name: "octo/repo" } };
  const fork = { ...own, id: 22, created_at: "2026-10-22T03:00:00Z", status: "in_progress", conclusion: null, head_repository: { full_name: "someone/repo" } };
  const responses = [{ total_count: 2, workflow_runs: [fork, own] }, { total_count: 1, jobs: [{ name: "Test Node", conclusion: "failure" }] }];
  const api = createGitHubApi({
    token: "t0ken",
    repository: "octo/repo",
    apiUrl: "https://api.example",
    graphqlUrl: "https://api.example/graphql",
    fetch: async (url) => {
      urls.push(url);
      return { ok: true, status: 200, json: async () => responses.shift() };
    },
  });
  assert.deepEqual(await api.readRequiredRun(head), { run: own, jobs: [{ name: "Test Node", conclusion: "failure" }] });
  assert.equal(urls.at(-1), "https://api.example/repos/octo/repo/actions/runs/21/jobs?filter=latest&per_page=100");
});

const recordState = () => ({
  pages: [[pr(1), pr(2), pr(3, { mergeable: "UNKNOWN" })]],
  requeries: [[pr(3)]],
  checked: new Set([pr(1).headRefOid, pr(3).headRefOid]),
});

test("a run records heads a finished run handled, and the next run skips their reads and re-queries", async () => {
  const record = emptyRecord();
  const first = harness(recordState(), { record });
  await first.run();
  assert.deepEqual(dispatchedNumbers(first.api), ["2"]);
  assert.equal(first.api.calls.checks.length, 3);
  assert.equal(first.api.calls.get.length, 1);
  assert.deepEqual(first.sleeps, [10_000]);
  assert.deepEqual([...record.handled.get(CHECK_NAME)].sort(), [pr(1).headRefOid, pr(3).headRefOid]);

  const second = harness(recordState(), { record: parseRecord(serializeRecord(record)) });
  await second.run();
  assert.deepEqual(dispatchedNumbers(second.api), ["2"]);
  assert.deepEqual(second.api.calls.checks.map((call) => call.sha), [pr(2).headRefOid]);
  assert.equal(second.api.calls.get.length, 0);
  assert.deepEqual(second.sleeps, []);
  assert.ok(second.lines.includes(`skip #1: head ${pr(1).headRefOid} already has a ${CHECK_NAME} check run (recorded)`));
});

test("a run whose every candidate is recorded lists no workflow runs", async () => {
  const record = emptyRecord();
  markHandled(record, CHECK_NAME, pr(1).headRefOid);
  const { api, run } = harness({ pages: [[pr(1)]] }, { record });
  await run();
  assert.deepEqual(api.calls.runs, []);
  assert.deepEqual(api.calls.checks, []);
});

test("only a finished run that handles the head for good is recorded", async () => {
  const runs = new Map([
    [pr(1).headRefOid, [UNTRUSTED_SKIP]],
    [pr(2).headRefOid, [{ status: "in_progress", conclusion: null }]],
    [pr(3).headRefOid, [failedRun("2026-10-17T10:00:00Z", resets("2026-10-17T12:00:00Z"))]],
    [pr(4).headRefOid, [failedRun("2026-10-17T10:00:00Z", null)]],
    [pr(5).headRefOid, [SUCCESS_RUN]],
  ]);
  const record = emptyRecord();
  const { run } = harness({ pages: [[pr(1), pr(2), pr(3), pr(4), pr(5)]], checked: runs }, { record, maxDispatch: 9 });
  await run();
  assert.deepEqual([...(record.handled.get(CHECK_NAME) ?? [])], [pr(5).headRefOid]);
});

test("main never reads the base's synced Dependabot policy copy: with no standards checkout and no DEPENDABOT_POLICY the policy is unreadable", async () => {
  const dir = tempDir("pr-unblock-policy-");
  const copy = join(dir, ".base/.github/standards/dependabot-policy");
  mkdirSync(copy, { recursive: true });
  writeFileSync(join(copy, "policy.json"), JSON.stringify({ autoMerge: { reviewOnly: [] } }));
  writeFileSync(join(dir, "output"), "");
  const env = { GITHUB_TOKEN: "t0ken", GITHUB_REPOSITORY: "octo/repo", GITHUB_RUN_ID: "4242", GITHUB_OUTPUT: join(dir, "output"), APP_SENDER_ID: String(LANES_APP), DISPATCH_RECORD: join(dir, "record.json") };
  const lines = [];
  const cwd = process.cwd();
  try {
    process.chdir(dir);
    await main(env, { api: fakeApi({ pages: [[pr(1)]], checked: new Set([pr(1).headRefOid]) }), sleep: async () => {}, log: (line) => lines.push(line), loadLimits: async () => LIMIT_DEFAULTS, loadAdoption: async () => ({}), loadOwnedBranches: async () => [] });
  } finally {
    process.chdir(cwd);
    rmSync(dir, { recursive: true, force: true });
  }
  assert.ok(lines.some((line) => line.startsWith("::warning::cannot read the Dependabot policy (no path)")), lines.join("\n"));
});

test("main carries the record in DISPATCH_RECORD and writes it only when it changed", async () => {
  const dir = tempDir("pr-unblock-record-");
  const output = join(dir, "output");
  const path = join(dir, "record.json");
  const env = {
    GITHUB_TOKEN: "t0ken",
    GITHUB_REPOSITORY: "octo/repo",
    GITHUB_RUN_ID: "4242",
    GITHUB_OUTPUT: output,
    APP_SENDER_ID: String(LANES_APP),
    DISPATCH_RECORD: path,
  };
  const gone = emptyRecord();
  markHandled(gone, CHECK_NAME, "f".repeat(40));
  gone.bases.set("f".repeat(40), "b".repeat(40));
  writeFileSync(path, serializeRecord(gone));
  const options = () => ({ api: fakeApi({ pages: [[pr(1)]], checked: new Set([pr(1).headRefOid]) }), sleep: async () => {}, log: () => {}, loadLimits: async () => LIMIT_DEFAULTS, loadAdoption: async () => ({}), loadOwnedBranches: async () => [] });
  try {
    writeFileSync(output, "");
    assert.equal(await main(env, options()), 0);
    assert.equal(readFileSync(output, "utf8"), "listed=true\nrecord-changed=true\n");
    const written = readFileSync(path, "utf8");
    const kept = parseRecord(written);
    assert.deepEqual([...kept.handled.get(CHECK_NAME)], [pr(1).headRefOid]);
    assert.equal(kept.bases.size, 0);
    assert.equal(serializeRecord(kept), written, "the reader and writer round-trip the file");
    writeFileSync(output, "");
    assert.equal(await main(env, options()), 0);
    assert.equal(readFileSync(output, "utf8"), "listed=true\n");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a head at the resolve-conflicts cap is warned about once, as it is recorded; a head done for another reason is not", async () => {
  const capped = pr(61);
  const done = pr(62);
  const resolved = pr(63);
  const failed = failedRun("2026-10-17T10:00:00Z", null);
  const state = () => ({
    pages: [[capped, done, resolved]],
    checked: new Map([
      [capped.headRefOid, [failed, HELD_SKIP, failed]],
      [done.headRefOid, [SUCCESS_RUN]],
      [resolved.headRefOid, [failed, failed, failed, SUCCESS_RUN]],
    ]),
  });
  const warning = `::warning::#61: head ${capped.headRefOid}'s ${CHECK_NAME} failed or was skipped while held 3 time(s), the most one head gets; no resolve-conflicts until a new push`;
  const record = emptyRecord();
  const first = harness(state(), { record });
  await first.run();
  assert.deepEqual(first.lines.filter((line) => line.startsWith("::warning::")), [warning]);
  assert.deepEqual([...record.handled.get(CHECK_NAME)].sort(), [capped.headRefOid, done.headRefOid, resolved.headRefOid]);

  const second = harness(state(), { record: parseRecord(serializeRecord(record)) });
  await second.run();
  assert.deepEqual(second.lines.filter((line) => line.startsWith("::warning::")), []);
  assert.deepEqual([second.api.calls.checks, second.api.calls.timeline, second.api.calls.runs], [[], [], []]);
});

test("a head capped by refused-credential stops names the class in its cap warning", async () => {
  const capped = pr(64);
  const stops = ["2026-10-25T21:44:25Z", "2026-10-26T02:50:00Z", "2026-10-26T08:00:00Z"].map((at) => authRun(at));
  const { lines, run } = harness({ pages: [[capped]], checked: new Map([[capped.headRefOid, stops]]) }, { now: Date.parse("2026-10-26T14:00:00Z") });
  await run();
  assert.deepEqual(lines.filter((line) => line.startsWith("::warning::")), [
    `::warning::#64: head ${capped.headRefOid}'s ${CHECK_NAME} failed or was skipped while held 3 time(s), the most one head gets; no resolve-conflicts until a new push; the last run stopped on class=auth`,
  ]);
});

test("main records a fix-ci head at the per-head cap in DISPATCH_RECORD, warns once, and reads nothing for it on the next run", async () => {
  const dir = tempDir("pr-unblock-record-");
  const output = join(dir, "output");
  const path = join(dir, "record.json");
  const env = {
    GITHUB_TOKEN: "t0ken",
    GITHUB_REPOSITORY: "octo/repo",
    GITHUB_RUN_ID: "4242",
    GITHUB_OUTPUT: output,
    APP_SENDER_ID: String(LANES_APP),
    DISPATCH_RECORD: path,
  };
  const fixCi = ciFixPull(151);
  const notApplicable = { name: "pr-unblock / fix-ci", status: "completed", conclusion: "neutral", output: { title: "Skipped: not-applicable" }, completed_at: "2026-10-17T10:00:00Z" };
  const once = () => {
    const api = fakeApi({
      pages: [[{ ...fixCi, mergeable: "MERGEABLE" }]],
      ciFixPulls: [fixCi],
      checked: new Map([[fixCi.headRefOid, [notApplicable, notApplicable, notApplicable]]]),
    });
    const lines = [];
    return { api, lines, options: { api, sleep: async () => {}, log: (line) => lines.push(line), loadLimits: async () => LIMIT_DEFAULTS, loadAdoption: async () => ({}), loadOwnedBranches: async () => [] } };
  };
  const warning = `::warning::#151: head ${fixCi.headRefOid}'s pr-unblock-fix-ci / fix-ci ran 3 time(s), the most one head gets; no fix-ci until a new push`;
  try {
    writeFileSync(output, "");
    const first = once();
    assert.equal(await main(env, first.options), 0);
    assert.deepEqual(first.api.calls.dispatch, []);
    assert.deepEqual(first.lines.filter((line) => line.startsWith("::warning::#151")), [warning]);
    assert.deepEqual(JSON.parse(readFileSync(path, "utf8")).handled, { "pr-unblock-fix-ci / fix-ci": [fixCi.headRefOid] });

    const second = once();
    assert.equal(await main(env, second.options), 0);
    assert.deepEqual(second.lines.filter((line) => line.startsWith("::warning::#151")), []);
    assert.deepEqual([second.api.calls.checks, second.api.calls.timeline, second.api.calls.runs], [[], [], []]);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("the dispatcher lists review comments since a time when given one, and shares each read by PR and time", async () => {
  const urls = [];
  const fetch = async (url) => {
    urls.push(url);
    return { ok: true, status: 200, json: async () => [], headers: { get: () => "" } };
  };
  const base = createGitHubApi({ token: "t", repository: "o/r", apiUrl: "https://api.example", graphqlUrl: "https://api.example/graphql", fetch });
  const api = shareTimeline(base);
  await Promise.all([api.listReviewComments(5, "2026-10-18T10:00:00Z"), api.listReviewComments(5, "2026-10-18T10:00:00Z"), api.listReviewComments(5, "2026-10-18T11:00:00Z")]);
  await base.listReviewComments(5);
  assert.deepEqual(urls, [
    "https://api.example/repos/o/r/pulls/5/comments?since=2026-10-18T10%3A00%3A00Z&per_page=100",
    "https://api.example/repos/o/r/pulls/5/comments?since=2026-10-18T11%3A00%3A00Z&per_page=100",
    "https://api.example/repos/o/r/pulls/5/comments?per_page=100",
  ]);
});

const at = (time) => `2026-10-26T${time}:00Z`;
const modelRun = (time) => ({ ...SUCCESS_RUN, started_at: at(time), completed_at: at(time) });
const laneStopRun = (time) => ({ status: "completed", conclusion: "neutral", output: { title: "Skipped: lane-stopped" }, started_at: at(time) });

test("a push job's lane stop releases the head for a same-head retry, up to limit-stops-per-head stops", async () => {
  const head = pr(1).headRefOid;
  const once = harness({ pages: [[pr(1)]], checked: new Map([[head, [modelRun("10:00")]]]), stops: new Map([[head, [laneStopRun("10:05")]]]) });
  await once.run();
  assert.deepEqual(dispatchedNumbers(once.api), ["1"], "one stop: retried");

  const record = emptyRecord();
  const three = harness(
    {
      pages: [[pr(1)]],
      checked: new Map([[head, [modelRun("10:00"), modelRun("10:30"), modelRun("11:00")]]]),
      stops: new Map([[head, [laneStopRun("10:05"), laneStopRun("10:35"), laneStopRun("11:05")]]]),
    },
    { record },
  );
  await three.run();
  assert.deepEqual(dispatchedNumbers(three.api), [], "three stops: the cap");
  assert.ok(three.lines.some((line) => line.startsWith("::warning::#1:") && line.includes("stopped 3 time(s)")));
  assert.ok(record.handled.get(CHECK_NAME).has(head), "the capped head is recorded");
});

test("a retry that did not stop, or a select job's own lane stop, handles the head", async () => {
  const head = pr(1).headRefOid;
  const landed = harness({
    pages: [[pr(1)]],
    checked: new Map([[head, [modelRun("10:00"), modelRun("10:30")]]]),
    stops: new Map([[head, [laneStopRun("10:05"), { ...SUCCESS_RUN, started_at: at("10:35") }]]]),
  });
  await landed.run();
  assert.deepEqual(dispatchedNumbers(landed.api), []);
  const terminal = harness({ pages: [[pr(1)]], checked: new Map([[head, [laneStopRun("10:00")]]]) });
  await terminal.run();
  assert.deepEqual(dispatchedNumbers(terminal.api), []);
  assert.deepEqual(terminal.api.calls.stops.map((call) => call.sha), [head], "the push job's checks are read, and hold no stop");
});

const STOP_BASE = "e".repeat(40);
const conflictStop = (time, paths = ["docs/contract.md", "src/a.mjs"]) => ({
  ...laneStopRun(time),
  output: { title: "Skipped: lane-stopped", text: `${recordLine({ base: STOP_BASE, paths })}\n\nSkip reason: lane-stopped` },
});
const conflictState = (extra = {}) => {
  const head = pr(1).headRefOid;
  return {
    pages: [[pr(1)]],
    checked: new Map([[head, [modelRun("10:00")]]]),
    stops: new Map([[head, [conflictStop("10:05")]]]),
    baseTip: tipAt(NEW_TIP, "10:30"),
    ...extra,
  };
};
const changed = (...filenames) => () => ({ status: "ahead", files: filenames.map((filename) => ({ filename })) });

test("an unresolved-conflict stop is not sent again when main's commits since its base leave its conflicted paths alone", async () => {
  const head = pr(1).headRefOid;
  const record = emptyRecord();
  const { api, lines, run } = harness(conflictState({ compare: changed("README.md", ".changes/x.md") }), { record });
  await run();
  assert.deepEqual(dispatchedNumbers(api), []);
  assert.deepEqual(api.calls.compares, [`${STOP_BASE}...${NEW_TIP}`], "one comparison, from the stop's base to the tip");
  assert.ok(lines.some((line) => line.startsWith(`skip #1: head ${head}'s last resolve-conflicts stopped unresolved-conflict`)));
  assert.ok(record.handled.get(CHECK_NAME).has(head));
  assert.equal(record.bases.get(head), NEW_TIP, "kept with the tip it was compared to");

  const same = harness(conflictState({ baseTip: tipAt(STOP_BASE, "10:00") }));
  await same.run();
  assert.deepEqual([dispatchedNumbers(same.api), same.api.calls.compares], [[], []], "an unmoved base needs no comparison");
});

test("an unresolved-conflict stop is sent again once main changes one of its conflicted paths, a rename's old name included", async () => {
  for (const compare of [changed("README.md", "src/a.mjs"), () => ({ status: "ahead", files: [{ filename: "src/b.mjs", previous_filename: "docs/contract.md" }] })]) {
    const { api, run } = harness(conflictState({ compare }));
    await run();
    assert.deepEqual(dispatchedNumbers(api), ["1"]);
    assert.deepEqual(api.calls.compares, [`${STOP_BASE}...${NEW_TIP}`]);
  }
});

test("a stop with no conflict record is sent again as before, with no comparison", async () => {
  const head = pr(1).headRefOid;
  const bare = harness(conflictState({ stops: new Map([[head, [laneStopRun("10:05")]]]) }));
  await bare.run();
  assert.deepEqual([dispatchedNumbers(bare.api), bare.api.calls.compares], [["1"], []]);
  const malformed = { ...laneStopRun("10:05"), output: { title: "Skipped: lane-stopped", text: 'conflict-record {"base":"main","paths":["a"]}' } };
  const broken = harness(conflictState({ stops: new Map([[head, [malformed]]]) }));
  await broken.run();
  assert.deepEqual([dispatchedNumbers(broken.api), broken.api.calls.compares], [["1"], []]);
});

test("a new head is sent with no comparison: the stop's record stays on the head it was posted on", async () => {
  const old = pr(1).headRefOid;
  const moved = pr(1, { headRefOid: "f".repeat(40) });
  const { api, run } = harness(conflictState({ pages: [[moved]], checked: new Map([[old, [modelRun("10:00")]]]), stops: new Map([[old, [conflictStop("10:05")]]]) }));
  await run();
  assert.deepEqual([dispatchedNumbers(api), api.calls.compares], [["1"], []]);
});

test("a comparison that fails, is not the tip ahead of the stop's base, or may be cut short sends the head", async () => {
  const many = Array.from({ length: 300 }, (_, index) => `f${index}.md`);
  for (const compare of [
    () => {
      throw new Error("compare returned 502");
    },
    () => ({ status: "diverged", files: [] }),
    changed(...many),
  ]) {
    const { api, run } = harness(conflictState({ compare }));
    await run();
    assert.deepEqual(dispatchedNumbers(api), ["1"]);
  }
  const unread = harness(conflictState({ baseTip: new Error("GraphQL: boom") }));
  await unread.run();
  assert.deepEqual([dispatchedNumbers(unread.api), unread.api.calls.compares], [["1"], []], "an unreadable tip sends too");
});

test("a head held untouched is read again on the next base move and compared from the stop's own base", async () => {
  const head = pr(1).headRefOid;
  const record = emptyRecord();
  markHandled(record, CHECK_NAME, head);
  record.bases.set(head, OLD_TIP);
  const carried = () => parseRecord(serializeRecord(record));
  const same = harness(conflictState({ baseTip: tipAt(OLD_TIP, "10:20") }), { record: carried() });
  await same.run();
  assert.deepEqual([dispatchedNumbers(same.api), same.api.calls.checks, same.api.calls.compares], [[], [], []]);
  const moved = harness(conflictState({ compare: changed("docs/contract.md") }), { record: carried() });
  await moved.run();
  assert.deepEqual([dispatchedNumbers(moved.api), moved.api.calls.compares], [["1"], [`${STOP_BASE}...${NEW_TIP}`]]);
});

const COPY_APP = { login: "melodic-automation-lanes[bot]", id: LANES_APP, type: "Bot" };
const copyPr = (number, overrides = {}) =>
  pr(number, { mergeable: "MERGEABLE", author: { login: COPY_APP.login, databaseId: LANES_APP }, labels: { nodes: [{ name: "needs-human" }] }, ...overrides });
const copyRefusal = (head, reason = "shared-copy-sources-changed:lib/x.sh changed on main since merge base c") => [
  {
    event: "commented",
    user: COPY_APP,
    body: `<!-- babysit-merge-shared-copy-escalation -->\nUnattended merge: the copies are stale at head \`${head}\`.\n\nRefusal: \`${reason}\``,
    created_at: "2026-10-18T09:59:58Z",
    updated_at: "2026-10-18T09:59:58Z",
  },
  { event: "labeled", actor: COPY_APP, label: { name: "needs-human" }, created_at: "2026-10-18T10:00:00Z" },
];
function copyApi({ timelines = new Map(), checks = new Map(), runs = [], named = new Map() } = {}) {
  const calls = { dispatched: [], checkReads: [], runs: [] };
  return {
    calls,
    listTimeline: async (number) => timelines.get(number) ?? [],
    listReviewComments: async () => [],
    listReviews: async () => [],
    async listCheckRuns({ sha, checkName }) {
      calls.checkReads.push({ sha, checkName });
      return named.get(`${sha} ${checkName}`) ?? (checkName.startsWith("pr-unblock / ") ? checks.get(sha) : undefined) ?? [];
    },
    async listWorkflowRuns(workflow) {
      calls.runs.push(workflow);
      return listedIn(runs, workflow);
    },
    async dispatchWorkflow(request) {
      calls.dispatched.push(request);
      return { workflowRunId: 7000 + calls.dispatched.length };
    },
  };
}
const copyDispatch = (api, listed, extra = {}) =>
  dispatchSharedCopies({ api, runId: "55", log: () => {}, listed, gateLabel: "needs-human", appSenderId: LANES_APP, ...extra });

test("sync-shared-copies: dispatches a lanes App PR whose newest pr-merge refusal at its head is shared-copy-sources-changed", async () => {
  const node = copyPr(41);
  const api = copyApi({ timelines: new Map([[41, copyRefusal(node.headRefOid)]]) });
  const result = await copyDispatch(api, [node]);
  assert.deepEqual(result, { dispatched: [{ number: 41, workflowRunId: "7001" }], failed: 0 });
  assert.deepEqual(api.calls.dispatched, [
    { workflow: "pr-unblock-sync-shared-copies.yml", ref: "refs/heads/main", inputs: { "pr-number": "41", "dispatcher-run-id": "55" } },
  ]);
  assert.deepEqual(api.calls.checkReads, [
    { sha: node.headRefOid, checkName: "pr-unblock-sync-shared-copies / sync-shared-copies" },
    { sha: node.headRefOid, checkName: "pr-unblock / sync-shared-copies" },
  ]);
});

test("sync-shared-copies: no dispatch for another author, another reason, an older head, a draft or no label", async () => {
  const head = pr(42).headRefOid;
  const cases = [
    [copyPr(42, { author: { login: "kyle-sexton", databaseId: 153232337 } }), copyRefusal(head)],
    [copyPr(42), copyRefusal(head, "check-inputs-changed:x changed on main")],
    [copyPr(42), copyRefusal("b".repeat(40))],
    [copyPr(42, { isDraft: true }), copyRefusal(head)],
    [copyPr(42, { labels: { nodes: [] } }), copyRefusal(head)],
    [copyPr(42, { labels: { nodes: [{ name: "needs-human" }, { name: "do-not-merge" }] } }), copyRefusal(head)],
  ];
  for (const [node, timeline] of cases) {
    const api = copyApi({ timelines: new Map([[42, timeline]]) });
    assert.deepEqual(await copyDispatch(api, [node]), { dispatched: [], failed: 0 }, JSON.stringify(node.author) + JSON.stringify(node.labels));
    assert.equal(api.calls.dispatched.length, 0);
  }
});

test("sync-shared-copies: a head with its check run is skipped, and recorded once the run completed; a run in flight holds it", async () => {
  const node = copyPr(43);
  const timelines = new Map([[43, copyRefusal(node.headRefOid)]]);
  const record = emptyRecord();
  const done = copyApi({ timelines, checks: new Map([[node.headRefOid, [{ status: "completed", conclusion: "neutral" }]]]) });
  assert.deepEqual(await copyDispatch(done, [node], { record }), { dispatched: [], failed: 0 });
  const next = copyApi({ timelines });
  assert.deepEqual(await copyDispatch(next, [node], { record }), { dispatched: [], failed: 0 });
  assert.deepEqual(next.calls.checkReads, []);
  for (const workflow of ["pr-unblock-sync-shared-copies.yml", "pr-unblock.yml"]) {
    const flying = copyApi({ timelines, runs: { [workflow]: [{ id: 9, status: "in_progress", display_title: pr_unblockTitle("sync-shared-copies", 43) }] } });
    assert.deepEqual(await copyDispatch(flying, [node]), { dispatched: [], failed: 0 }, `a run going in ${workflow} holds it`);
    assert.deepEqual(flying.calls.runs, ["pr-unblock-sync-shared-copies.yml", "pr-unblock.yml"]);
  }
});

test("sync-shared-copies: a failed select job's failure is retried until limit-stops-per-head failures stand on the head, then recorded", async () => {
  const node = copyPr(44);
  const timelines = new Map([[44, copyRefusal(node.headRefOid)]]);
  const cap = LIMIT_DEFAULTS["limit-stops-per-head"];
  const failure = { name: "pr-unblock / sync-shared-copies", status: "completed", conclusion: "failure", completed_at: "2026-10-18T10:05:00Z", output: { title: "Failed", summary: "The activity step failed." } };
  for (let failures = 1; failures < cap; failures += 1) {
    const api = copyApi({ timelines, checks: new Map([[node.headRefOid, Array(failures).fill(failure)]]) });
    assert.equal((await copyDispatch(api, [node])).dispatched.length, 1, `${failures} failure(s): sent again`);
  }
  const record = emptyRecord();
  const capped = copyApi({ timelines, checks: new Map([[node.headRefOid, Array(cap).fill(failure)]]) });
  assert.deepEqual(await copyDispatch(capped, [node], { record }), { dispatched: [], failed: 0 });
  const next = copyApi({ timelines });
  assert.deepEqual(await copyDispatch(next, [node], { record }), { dispatched: [], failed: 0 });
  assert.deepEqual(next.calls.checkReads, [], "recorded at the cap: nothing read again");
});

const lagStop = (time) => ({ status: "completed", conclusion: "neutral", output: { title: "Skipped: superseded-sha" }, started_at: at(time), completed_at: at(time) });

test("resolve-conflicts: a head-lag stop on the current head is sent again once, under the cap", async () => {
  const head = pr(1).headRefOid;
  const cap = LIMIT_DEFAULTS["limit-stops-per-head"];
  const once = harness({ pages: [[pr(1)]], checked: new Map([[head, [lagStop("10:00")]]]) });
  await once.run();
  assert.deepEqual(dispatchedNumbers(once.api), ["1"]);
  assert.ok(once.lines.includes(`refire: #1: head ${head}'s ${CHECK_NAME} was stopped head-lag; sending it again`), once.lines.join("\n"));
  for (const [label, options] of [
    ["the round it sent is still going", { checked: new Map([[head, [lagStop("10:00")]]]), workflowRuns: [{ id: 1, status: "queued", display_title: pr_unblockTitle("resolve-conflicts", 1) }] }],
    ["a newer round resolved it", { checked: new Map([[head, [lagStop("10:00"), { status: "completed", conclusion: "success", output: { title: "Passed" }, started_at: at("10:30") }]]]) }],
    ["the head is at the cap", { checked: new Map([[head, Array.from({ length: cap }, (_, i) => lagStop(`1${i}:00`))]]) }],
    ["the stop is on a head the PR left", { pages: [[pr(1)]], checked: new Map([["e".repeat(40), [lagStop("10:00")]], [head, [{ status: "completed", conclusion: "success", output: { title: "Passed" } }]]]) }],
  ]) {
    const { api, run } = harness({ pages: [[pr(1)]], ...options });
    await run();
    assert.deepEqual(dispatchedNumbers(api), [], label);
  }
});

test("a version 5 record that holds a head-lag-stopped head is ignored, and resolve-conflicts and sync-shared-copies send it again", async () => {
  const head = pr(1).headRefOid;
  const record = parseRecord(JSON.stringify({ version: 5, handled: { [CHECK_NAME]: [head], "pr-unblock / sync-shared-copies": [copyPr(46).headRefOid] }, bases: {}, dispatched: {} }));
  assert.equal(record.handled.size, 0, "read as empty");
  const { api, run } = harness({ pages: [[pr(1)]], checked: new Map([[head, [lagStop("10:00")]]]) }, { record });
  await run();
  assert.deepEqual(dispatchedNumbers(api), ["1"]);
  const node = copyPr(46);
  const copies = copyApi({ timelines: new Map([[46, copyRefusal(node.headRefOid)]]), checks: new Map([[node.headRefOid, [lagStop("10:00")]]]) });
  assert.equal((await copyDispatch(copies, [node], { record })).dispatched.length, 1);
});

test("sync-shared-copies: a head-lag stop on the current head is sent again once, under the cap", async () => {
  const node = copyPr(45);
  const timelines = new Map([[45, copyRefusal(node.headRefOid)]]);
  const cap = LIMIT_DEFAULTS["limit-stops-per-head"];
  const lines = [];
  const once = copyApi({ timelines, checks: new Map([[node.headRefOid, [lagStop("10:00")]]]) });
  assert.equal((await copyDispatch(once, [node], { log: (line) => lines.push(line) })).dispatched.length, 1);
  assert.ok(lines.includes(`refire: #45: head ${node.headRefOid}'s pr-unblock-sync-shared-copies / sync-shared-copies was stopped head-lag; sending it again`), lines.join("\n"));
  for (const [label, api] of [
    ["the round it sent is still going", copyApi({ timelines, checks: new Map([[node.headRefOid, [lagStop("10:00")]]]), runs: [{ id: 9, status: "queued", display_title: pr_unblockTitle("sync-shared-copies", 45) }] })],
    ["a newer round passed", copyApi({ timelines, checks: new Map([[node.headRefOid, [lagStop("10:00"), { status: "completed", conclusion: "success", output: { title: "Passed" } }]]]) })],
    ["the head is at the cap", copyApi({ timelines, checks: new Map([[node.headRefOid, Array.from({ length: cap }, () => lagStop("10:00"))]]) })],
  ]) {
    assert.equal((await copyDispatch(api, [node])).dispatched.length, 0, label);
  }
});

const OLD_TIP = "c".repeat(40);
const NEW_TIP = "d".repeat(40);
const tipAt = (oid, time) => ({ oid, committedAt: Date.parse(at(time)) });

test("a select job's stop is retried once the base tip was committed after it started", async () => {
  const head = pr(1).headRefOid;
  const checked = () => new Map([[head, [laneStopRun("10:00")]]]);
  const moved = harness({ pages: [[pr(1)]], checked: checked(), baseTip: tipAt(NEW_TIP, "10:30") });
  await moved.run();
  assert.deepEqual(dispatchedNumbers(moved.api), ["1"]);

  const record = emptyRecord();
  const same = harness({ pages: [[pr(1)]], checked: checked(), baseTip: tipAt(OLD_TIP, "09:30") }, { record });
  await same.run();
  assert.deepEqual(dispatchedNumbers(same.api), []);
  assert.ok(record.handled.get(CHECK_NAME).has(head));
  assert.equal(record.bases.get(head), OLD_TIP, "kept with the tip it was judged against");
});

test("a head recorded on a select job's stop is skipped under the same tip and read again under a new one", async () => {
  const head = pr(1).headRefOid;
  const record = emptyRecord();
  markHandled(record, CHECK_NAME, head);
  record.bases.set(head, OLD_TIP);
  const carried = () => parseRecord(serializeRecord(record));
  const state = (baseTip) => ({ pages: [[pr(1)]], checked: new Map([[head, [laneStopRun("10:00")]]]), baseTip });

  const same = harness(state(tipAt(OLD_TIP, "09:30")), { record: carried() });
  await same.run();
  assert.deepEqual([dispatchedNumbers(same.api), same.api.calls.checks], [[], []]);
  assert.ok(same.lines.includes(`skip #1: head ${head} already has a ${CHECK_NAME} check run (recorded)`));

  const moved = harness(state(tipAt(NEW_TIP, "10:30")), { record: carried() });
  await moved.run();
  assert.deepEqual(moved.api.calls.checks.map((call) => call.sha), [head]);
  assert.deepEqual(dispatchedNumbers(moved.api), ["1"]);
  assert.deepEqual(moved.api.calls.tips, ["main"], "the tip is read once a run");
});

test("a base move releases only a select job's stop: a finished run and a slot skip still handle the head", async () => {
  const done = pr(1);
  const slot = pr(2);
  const slotSkip = { status: "completed", conclusion: "neutral", output: { title: "Skipped: not-applicable" }, started_at: at("10:00") };
  const record = emptyRecord();
  const { api, run } = harness(
    {
      pages: [[done, slot]],
      checked: new Map([
        [done.headRefOid, [modelRun("09:00"), laneStopRun("10:00")]],
        [slot.headRefOid, [slotSkip]],
      ]),
      baseTip: tipAt(NEW_TIP, "10:30"),
    },
    { record },
  );
  await run();
  assert.deepEqual(dispatchedNumbers(api), []);
  assert.deepEqual([...record.handled.get(CHECK_NAME)].sort(), [done.headRefOid, slot.headRefOid]);
  assert.deepEqual([...record.bases.keys()], [], "handled whatever the base: no tip kept");
});

test("heads retried on a moved base go after heads never tried", async () => {
  const record = emptyRecord();
  markHandled(record, CHECK_NAME, pr(1).headRefOid);
  record.bases.set(pr(1).headRefOid, OLD_TIP);
  const { api, lines, run } = harness(
    { pages: [[pr(1), pr(2)]], checked: new Map([[pr(1).headRefOid, [laneStopRun("10:00")]]]), baseTip: tipAt(NEW_TIP, "10:30") },
    { record, maxDispatch: 1 },
  );
  await run();
  assert.deepEqual(dispatchedNumbers(api), ["2"]);
  assert.ok(lines.includes("defer #1: 1 dispatches this run; left for a later run"));
});

test("an unreadable base tip leaves a head recorded on a select job's stop skipped", async () => {
  const head = pr(1).headRefOid;
  const record = emptyRecord();
  markHandled(record, CHECK_NAME, head);
  record.bases.set(head, OLD_TIP);
  const { api, lines, run } = harness({ pages: [[pr(1)]], baseTip: new Error("GraphQL: boom") }, { record });
  await run();
  assert.deepEqual([dispatchedNumbers(api), api.calls.checks], [[], []]);
  assert.ok(lines.some((line) => line.startsWith("::warning::could not read the main tip: GraphQL: boom")));
});

test("readBaseTip returns the base ref's commit and its committed time, and refuses a target that is not one", async () => {
  const responses = [
    { data: { repository: { ref: { target: { oid: NEW_TIP, committedDate: "2026-11-02T22:30:00Z" } } } } },
    { data: { repository: { ref: null } } },
  ];
  const bodies = [];
  const api = createGitHubApi({
    token: "t0ken",
    repository: "octo/repo",
    apiUrl: "https://api.example",
    graphqlUrl: "https://api.example/graphql",
    fetch: async (url, init) => {
      bodies.push(JSON.parse(init.body));
      return { ok: true, status: 200, json: async () => responses.shift() };
    },
  });
  assert.deepEqual(await api.readBaseTip("main"), { oid: NEW_TIP, committedAt: Date.parse("2026-11-02T22:30:00Z") });
  assert.deepEqual(bodies[0].variables, { owner: "octo", name: "repo", base: "main" });
  await assert.rejects(api.readBaseTip("main"), /the main tip is not a commit/);
});

test("the adapter lists a PR's issue comments over pages and re-runs one job by id", async () => {
  const requests = [];
  const api = createGitHubApi({
    token: "t0ken",
    repository: "octo/repo",
    apiUrl: "https://api.example",
    graphqlUrl: "https://api.example/graphql",
    fetch: async (url, init = {}) => {
      requests.push({ url, method: init.method ?? "GET" });
      if (url.includes("/comments")) {
        const next = url.endsWith("page=2") ? "" : '<https://api.example/repos/octo/repo/issues/9/comments?per_page=100&page=2>; rel="next"';
        return { ok: true, status: 200, headers: { get: () => next }, json: async () => [{ id: requests.length }] };
      }
      return { ok: true, status: 201, json: async () => ({}) };
    },
  });
  assert.deepEqual(await api.listIssueComments(9), [{ id: 1 }, { id: 2 }]);
  assert.equal(requests[0].url, "https://api.example/repos/octo/repo/issues/9/comments?per_page=100");
  await api.rerunJob(4242);
  assert.deepEqual(requests[2], { url: "https://api.example/repos/octo/repo/actions/jobs/4242/rerun", method: "POST" });
  await assert.rejects(api.rerunJob("1/../2"), /not a job id/);
  assert.equal(requests.length, 3, "a refused job id sends nothing");
});

test("resolve-conflicts: a finished run under either check name handles the head", async () => {
  for (const name of [EARLIER_CHECK_NAME, CHECK_NAME]) {
    const done = pr(11);
    const { api, lines, run } = harness({ pages: [[done]], named: new Map([[`${done.headRefOid} ${name}`, [SUCCESS_RUN]]]) });
    await run();
    assert.deepEqual(dispatchedNumbers(api), [], name);
    assert.ok(lines.includes(`skip #11: head ${done.headRefOid} already has a ${CHECK_NAME} check run`), `${name}\n${lines.join("\n")}`);
  }
});

test("resolve-conflicts: failures under both check names count together toward the per-head cap", async () => {
  const capped = pr(61);
  const failed = failedRun("2026-10-17T10:00:00Z", null);
  const record = emptyRecord();
  const split = harness(
    { pages: [[capped]], checked: new Map([[capped.headRefOid, [failed, HELD_SKIP]]]), named: new Map([[`${capped.headRefOid} ${CHECK_NAME}`, [failed]]]) },
    { record },
  );
  await split.run();
  assert.deepEqual(dispatchedNumbers(split.api), []);
  assert.deepEqual(split.lines.filter((line) => line.startsWith("::warning::")), [
    `::warning::#61: head ${capped.headRefOid}'s ${CHECK_NAME} failed or was skipped while held 3 time(s), the most one head gets; no resolve-conflicts until a new push`,
  ]);
  assert.ok(record.handled.get(CHECK_NAME).has(capped.headRefOid));
  const under = harness({ pages: [[capped]], checked: new Map([[capped.headRefOid, [failed, HELD_SKIP]]]) });
  await under.run();
  assert.deepEqual(dispatchedNumbers(under.api), ["61"], "two under one name stay under the cap");
});

test("resolve-conflicts: apply-conflict-patch stops under both check names release the head and count toward the stop cap", async () => {
  const head = pr(1).headRefOid;
  const newStop = `${head} pr-unblock-resolve-conflicts / apply-conflict-patch`;
  const released = harness({ pages: [[pr(1)]], named: new Map([[`${head} ${CHECK_NAME}`, [modelRun("10:00")]], [newStop, [laneStopRun("10:05")]]]) });
  await released.run();
  assert.deepEqual(dispatchedNumbers(released.api), ["1"], "a stop under the pr-unblock-resolve-conflicts name releases the head");
  const three = harness({
    pages: [[pr(1)]],
    checked: new Map([[head, [modelRun("10:00"), modelRun("10:30")]]]),
    named: new Map([[`${head} ${CHECK_NAME}`, [modelRun("11:00")]], [newStop, [laneStopRun("11:05")]]]),
    stops: new Map([[head, [laneStopRun("10:05"), laneStopRun("10:35")]]]),
  });
  await three.run();
  assert.deepEqual(dispatchedNumbers(three.api), [], "three stops across both names: the cap");
  assert.ok(three.lines.some((line) => line.startsWith("::warning::#1:") && line.includes("stopped 3 time(s)")), three.lines.join("\n"));
});

test("resolve-conflicts and sync-shared-copies: a head recorded under the pr-unblock name is skipped unread", async () => {
  const record = emptyRecord();
  markHandled(record, EARLIER_CHECK_NAME, pr(1).headRefOid);
  const conflicts = harness({ pages: [[pr(1)]] }, { record });
  await conflicts.run();
  assert.deepEqual([dispatchedNumbers(conflicts.api), conflicts.api.calls.checks], [[], []]);
  const node = copyPr(47);
  markHandled(record, "pr-unblock / sync-shared-copies", node.headRefOid);
  const copies = copyApi({ timelines: new Map([[47, copyRefusal(node.headRefOid)]]) });
  assert.deepEqual(await copyDispatch(copies, [node], { record }), { dispatched: [], failed: 0 });
  assert.deepEqual(copies.calls.checkReads, []);
});

test("sync-shared-copies: runs under both check names are read together", async () => {
  const node = copyPr(48);
  const timelines = new Map([[48, copyRefusal(node.headRefOid)]]);
  const current = `${node.headRefOid} pr-unblock-sync-shared-copies / sync-shared-copies`;
  const lines = [];
  const done = copyApi({ timelines, named: new Map([[current, [SUCCESS_RUN]]]) });
  assert.deepEqual(await copyDispatch(done, [node], { log: (line) => lines.push(line) }), { dispatched: [], failed: 0 });
  assert.ok(lines.includes(`skip #48: head ${node.headRefOid} already has a pr-unblock-sync-shared-copies / sync-shared-copies check run`), lines.join("\n"));
  const cap = LIMIT_DEFAULTS["limit-stops-per-head"];
  const failure = { status: "completed", conclusion: "failure", completed_at: "2026-10-18T10:05:00Z", output: { title: "Failed", summary: "The activity step failed." } };
  const record = emptyRecord();
  const capped = copyApi({ timelines, checks: new Map([[node.headRefOid, Array(cap - 1).fill(failure)]]), named: new Map([[current, [failure]]]) });
  assert.deepEqual(await copyDispatch(capped, [node], { record }), { dispatched: [], failed: 0 });
  assert.ok(record.handled.get("pr-unblock-sync-shared-copies / sync-shared-copies").has(node.headRefOid), "the cap across both names records the head");
});
