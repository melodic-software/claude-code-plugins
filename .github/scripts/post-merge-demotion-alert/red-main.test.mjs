import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { attemptFailingChecks } from "./failing-checks.mjs";
import {
  ALERT_FAILED,
  attribute,
  commitStatus,
  confirm,
  countRevertsToday,
  decide,
  extractRevertCulprit,
  failingChecks,
  firstParentRange,
  isRevert,
  plannedRevert,
  RENAMED_JOBS,
  renderReport,
  renderRevertCommitMessage,
  renderRevertFailureEscalation,
  renderRevertPrBody,
  resolveRedMain,
  revertMarker,
} from "./red-main.mjs";

const job = (id, name, conclusion, failedSteps = ["Run tests"]) => ({
  id,
  name,
  conclusion,
  steps: failedSteps.map((step) => ({ name: step, conclusion: "failure" })),
});

test("the demotion alert's failing checks are the shared vectors' (babysit_postmerge.py failing_checks runs them too)", () => {
  const { failing_checks: cases } = JSON.parse(
    readFileSync(new URL("./demotion-record.vectors.json", import.meta.url), "utf8"),
  );
  assert.ok(cases.length > 0);
  for (const { name, jobs, annotations, expect, expect_baseline: baseline } of cases) {
    const alert = { failed: ALERT_FAILED, noFailedJobs: true };
    assert.deepEqual(failingChecks(jobs, annotations, alert).sort(), expect, name);
    assert.deepEqual(
      failingChecks(jobs, annotations, { ...alert, baseline: true }).sort(),
      baseline ?? expect,
      `${name} (baseline)`,
    );
  }
});

test("a value outside the schema's range falls back to the default", () => {
  assert.deepEqual(
    resolveRedMain({
      "dry-run": "no",
      "daily-cap": 11,
      "max-culprit-age-hours": 0,
      "confirm-wait-minutes": 61,
      remedy: "revert",
    }),
    {
      "dry-run": true,
      "daily-cap": 3,
      "max-culprit-age-hours": 24,
      "confirm-wait-minutes": 55,
      remedy: "rollback",
    },
  );
  assert.deepEqual(
    resolveRedMain({
      "dry-run": false,
      "daily-cap": 0,
      "max-culprit-age-hours": 6,
      "confirm-wait-minutes": 0,
      remedy: "fail-forward",
    }),
    {
      "dry-run": false,
      "daily-cap": 0,
      "max-culprit-age-hours": 6,
      "confirm-wait-minutes": 0,
      remedy: "fail-forward",
    },
  );
});

test("the remedy defaults to rollback and takes rollback or fail-forward", () => {
  assert.equal(resolveRedMain({}).remedy, "rollback");
  assert.equal(resolveRedMain({ remedy: "rollback" }).remedy, "rollback");
  assert.equal(resolveRedMain({ remedy: "fail-forward" }).remedy, "fail-forward");
  assert.equal(resolveRedMain({ remedy: "Fail-Forward" }).remedy, "rollback");
});

test("a failed job is a check; a cancelled or timed-out job is not", () => {
  assert.deepEqual(
    failingChecks([
      job(1, "Test Node", "failure"),
      job(2, "Test Bash", "cancelled"),
      job(3, "Test Python", "timed_out"),
    ]),
    ["Test Node"],
  );
});

test("a run tested before the rename names its checks as one tested after it does", () => {
  const titled = { 7: [{ annotation_level: "failure", title: "typos failed" }] };
  assert.deepEqual(
    failingChecks(
      [
        job(1, "test-node", "failure"),
        job(2, "test-bash (3)", "failure"),
        job(7, "lint-repo", "failure", ["Aggregate hygiene results"]),
      ],
      titled,
    ),
    ["Test Node", "Test Bash (3)", "Lint Repo: typos failed"],
  );
  assert.deepEqual(failingChecks([job(1, "other-job", "failure")]), ["other-job"]);
});

const RETIRED_RENAMED_JOBS = new Set(["lint-repo-tree"]);

test("each renamed job maps to its pr-require-checks.yml display name", () => {
  const yml = readFileSync(
    new URL("../../workflows/pr-require-checks.yml", import.meta.url),
    "utf8",
  );
  for (const [id, name] of Object.entries(RENAMED_JOBS)) {
    if (RETIRED_RENAMED_JOBS.has(id)) {
      continue;
    }
    assert.match(
      yml,
      new RegExp(
        `\\n  ${id}:\\n(?: {4}#.*\\n)* {4}name: ${name}(?: \\(\\$\\{\\{ matrix\\.partition \\}\\}\\))?\\n`,
      ),
      id,
    );
  }
});

test("ci-status beside another failed job adds nothing; alone it is the check", () => {
  assert.deepEqual(
    failingChecks([job(1, "ci-status", "failure"), job(2, "Lint Repo", "failure")]),
    ["Lint Repo"],
  );
  assert.deepEqual(failingChecks([job(1, "ci-status", "failure")]), ["ci-status"]);
});

test("CI Status and its ci-status alias are one check: nothing beside another failed job, CI Status alone", () => {
  const gate = job(1, "CI Status", "failure");
  const alias = job(9, "ci-status", "failure");
  assert.deepEqual(failingChecks([gate, alias, job(2, "Lint Repo", "failure")]), ["Lint Repo"]);
  assert.deepEqual(failingChecks([alias, gate]), ["CI Status"]);
  assert.deepEqual(failingChecks([job(1, "CI Status", "success"), alias]), ["ci-status"]);
});

test("a hygiene gate is its own check, and the all-branches gitleaks gate counts against no merge", () => {
  const aggregatorOnly = job(7, "Lint Repo", "failure", ["Aggregate hygiene results"]);
  const titled = (title) => ({ annotation_level: "failure", title });
  assert.deepEqual(failingChecks([aggregatorOnly], { 7: [titled("gitleaks failed")] }), []);
  assert.deepEqual(
    failingChecks([aggregatorOnly], { 7: [titled("typos failed"), titled("gitleaks failed")] }),
    ["Lint Repo: typos failed"],
  );
});

const GITLEAKS = { 7: [{ annotation_level: "failure", title: "gitleaks failed" }] };

test("a failed job listing no failed step is a check of its own; the full list keeps the gitleaks excuse", () => {
  const withSteps = (steps) => ({ id: 7, name: "Lint Repo", conclusion: "failure", steps });
  assert.deepEqual(failingChecks([withSteps([])], GITLEAKS), ["Lint Repo"]);
  assert.deepEqual(failingChecks([{ id: 7, name: "Lint Repo", conclusion: "failure" }], GITLEAKS), [
    "Lint Repo",
  ]);
  assert.deepEqual(
    failingChecks([withSteps([{ name: "Set up job", conclusion: "success" }])], GITLEAKS),
    ["Lint Repo"],
  );
  assert.deepEqual(
    failingChecks(
      [
        withSteps([
          { name: "Set up job", conclusion: "success" },
          { name: "Aggregate hygiene results", conclusion: "failure" },
        ]),
      ],
      GITLEAKS,
    ),
    [],
  );
  assert.deepEqual(
    failingChecks(
      [
        withSteps([
          { name: "Aggregate hygiene results", conclusion: "failure" },
          { name: "Test hygiene result aggregation", conclusion: "failure" },
        ]),
      ],
      GITLEAKS,
    ),
    ["Lint Repo"],
  );
});

test("the alert's two modes: a judged run counts a job with unknown steps whole, a baseline leaves it out", () => {
  const lint = (steps) => ({ id: 7, name: "Lint Repo", conclusion: "failure", steps });
  const lists = {
    empty: [],
    cut: [
      { name: "Set up job", conclusion: "success" },
      { name: "Check out", conclusion: "success" },
    ],
    full: [
      { name: "Set up job", conclusion: "success" },
      { name: "Aggregate hygiene results", conclusion: "failure" },
    ],
  };
  const alert = { failed: ALERT_FAILED, noFailedJobs: true };
  for (const [label, judged, base] of [
    ["empty", ["Lint Repo"], []],
    ["cut", ["Lint Repo"], []],
    ["full", [], []],
  ]) {
    assert.deepEqual(failingChecks([lint(lists[label])], GITLEAKS, alert), judged, label);
    assert.deepEqual(
      failingChecks([lint(lists[label])], GITLEAKS, { ...alert, baseline: true }),
      base,
      label,
    );
  }
  const real = lint([{ name: "Test hygiene result aggregation", conclusion: "failure" }]);
  assert.deepEqual(failingChecks([real], GITLEAKS, { ...alert, baseline: true }), ["Lint Repo"]);
  const cancelled = { id: 9, name: "Test Bash", conclusion: "cancelled", steps: [] };
  assert.deepEqual(failingChecks([cancelled], {}, alert), ["Test Bash"]);
  assert.deepEqual(failingChecks([cancelled], {}), []);
  assert.deepEqual(failingChecks([], {}, alert), ["pr-require-checks.yml: no failed jobs"]);
});

test("failing-checks.mjs reads each red job's annotations and applies the mode", () => {
  const calls = [];
  const jobs = [
    { id: 7, name: "Lint Repo", conclusion: "failure", steps: [] },
    { id: 8, name: "Test Node", conclusion: "success", steps: [] },
  ];
  const api = (args) => {
    calls.push(args.find((a) => a.startsWith("repos/")));
    return args.includes("--paginate")
      ? jobs
      : [{ annotation_level: "failure", title: "gitleaks failed" }];
  };
  assert.deepEqual(attemptFailingChecks("o/r", "42", "2", { api }), ["Lint Repo"]);
  assert.deepEqual(attemptFailingChecks("o/r", "42", "2", { api, baseline: true }), []);
  assert.deepEqual(calls.slice(0, 2), [
    "repos/o/r/actions/runs/42/attempts/2/jobs?per_page=100",
    "repos/o/r/check-runs/7/annotations?per_page=100",
  ]);
});

test("failing-checks.mjs names an aggregate gate job only when no other job failed", () => {
  const gate = { id: 1, name: "CI Status", conclusion: "failure", steps: [] };
  const alias = { id: 2, name: "ci-status", conclusion: "failure", steps: [] };
  const lane = { id: 3, name: "Lint Repo", conclusion: "failure", steps: [] };
  const checks = (jobs) => {
    const api = (args) =>
      args.includes("--paginate")
        ? jobs
        : [{ annotation_level: "failure", title: "markdownlint failed" }];
    return attemptFailingChecks("o/r", "42", "2", { api });
  };
  assert.deepEqual(checks([gate, alias, lane]), ["Lint Repo", "Lint Repo: markdownlint failed"]);
  assert.deepEqual(checks([gate, alias]), ["CI Status", "CI Status: markdownlint failed"]);
});

const attempt = (n, conclusion, checks) => ({ attempt: n, conclusion, checks });

test("confirmed red: the run fails and its one re-run fails again in the same job", () => {
  const verdict = confirm(
    attempt(1, "failure", ["test-node", "lint-repo"]),
    attempt(2, "failure", ["test-node"]),
  );
  assert.equal(verdict.confirmed, true);
  assert.deepEqual(verdict.checks, ["test-node"]);
});

test("a re-run that passes, or one that never finished, is not a confirmed red", () => {
  assert.equal(
    confirm(attempt(1, "failure", ["test-node"]), attempt(2, "success", [])).confirmed,
    false,
  );
  assert.equal(confirm(attempt(1, "failure", ["test-node"]), null).confirmed, false);
});

test("a re-run that fails only in another job is not a confirmed red", () => {
  assert.equal(
    confirm(attempt(1, "failure", ["test-node"]), attempt(2, "failure", ["test-bash"])).confirmed,
    false,
  );
});

test("a cancelled run or a cancelled re-run never triggers", () => {
  assert.equal(
    confirm(attempt(1, "cancelled", ["test-node"]), attempt(2, "failure", ["test-node"])).confirmed,
    false,
  );
  assert.equal(
    confirm(attempt(1, "failure", ["test-node"]), attempt(2, "cancelled", ["test-node"])).confirmed,
    false,
  );
});

const sha = (c) => c.repeat(40);
const [BASE, A, B, H] = ["0", "a", "b", "f"].map(sha);

test("the range is the first-parent chain from the last green run to the failing head", () => {
  const commits = [
    { sha: A, parent: BASE },
    { sha: sha("e"), parent: A },
    { sha: B, parent: A },
    { sha: H, parent: B },
  ];
  assert.deepEqual(firstParentRange(BASE, H, commits), [A, B, H]);
  assert.equal(firstParentRange(BASE, H, [{ sha: H, parent: B }]), null);
});

test("a range of one merge: that merge is the culprit, since its parent is the last green run", () => {
  assert.equal(attribute(BASE, [H], { [H]: "red" }).culprit, H);
});

test("a range of several: the one merge that fails where its parent passes is the culprit", () => {
  assert.equal(attribute(BASE, [A, B, H], { [A]: "red", [B]: "untested", [H]: "red" }).culprit, A);
});

test("a range whose oldest merge has no full run of its own pins no culprit, and names the merges to test", () => {
  const result = attribute(BASE, [A, B, H], { [A]: "untested", [B]: "untested", [H]: "red" });
  assert.equal(result.culprit, null);
  assert.deepEqual(result.untested, [A, B]);
});

test("two green-to-red transitions pin no culprit", () => {
  assert.equal(attribute(BASE, [A, B, H], { [A]: "red", [B]: "green", [H]: "red" }).culprit, null);
});

test("a merge that failed without a confirming re-run is no culprit", () => {
  assert.equal(attribute(BASE, [A, H], { [A]: "red-unconfirmed", [H]: "red" }).culprit, null);
});

test("a merge's own run is red only when confirmed in a check the head also fails", () => {
  const run = (latestChecks) => ({
    conclusion: "failure",
    first: attempt(1, "failure", ["test-node"]),
    latest: attempt(2, "failure", latestChecks),
  });
  assert.equal(commitStatus(run(["test-node"]), ["test-node"]), "red");
  assert.equal(commitStatus(run(["test-node"]), ["test-bash"]), "red-unconfirmed");
  assert.equal(commitStatus({ conclusion: "success" }, ["test-node"]), "green");
  assert.equal(commitStatus(undefined, ["test-node"]), "untested");
});

const NOW = "2026-10-20T12:00:00Z";
const LANES = "melodic-automation-lanes[bot]";
const CONFIG = resolveRedMain({});
const laneMerge = (over = {}) => ({
  sha: A,
  number: 101,
  enqueuer: LANES,
  message: "fix(x): y (#101)",
  labels: [],
  mergedAt: "2026-10-20T10:00:00Z",
  ...over,
});
const decideFor = (culprit, over = {}) =>
  decide({
    culprit,
    agentIdentity: LANES,
    config: CONFIG,
    now: NOW,
    revertsToday: 0,
    culpritDecided: false,
    platformFault: null,
    revertApplies: true,
    ...over,
  });

test("a pinned lane merge under every limit auto-reverts", () => {
  assert.deepEqual(decideFor(laneMerge()), { decision: "auto-revert", reasons: [] });
});

test("an owner merge never auto-reverts", () => {
  assert.equal(decideFor(laneMerge({ enqueuer: "kyle-sexton" })).decision, "fix-forward");
  assert.equal(decideFor(laneMerge({ enqueuer: "" })).decision, "fix-forward");
});

test("a revert is never reverted", () => {
  assert.equal(
    decideFor(laneMerge({ message: 'Revert "fix(x): y (#101)" (#102)' })).decision,
    "fix-forward",
  );
  assert.equal(
    decideFor(laneMerge({ message: "revert: y (#102)\n\nThis reverts commit abcdef1." })).decision,
    "fix-forward",
  );
  assert.equal(decideFor(laneMerge({ labels: ["auto-revert"] })).decision, "fix-forward");
  assert.equal(isRevert("feat: reverse the list (#103)"), false);
});

test("only a culprit merged under 24 hours ago auto-reverts", () => {
  assert.equal(decideFor(laneMerge({ mergedAt: "2026-10-19T12:30:00Z" })).decision, "auto-revert");
  assert.equal(decideFor(laneMerge({ mergedAt: "2026-10-19T12:00:00Z" })).decision, "fix-forward");
  assert.equal(decideFor(laneMerge({ mergedAt: "" })).decision, "fix-forward");
});

test("at most 3 auto-reverts a day", () => {
  assert.equal(decideFor(laneMerge(), { revertsToday: 2 }).decision, "auto-revert");
  assert.equal(decideFor(laneMerge(), { revertsToday: 3 }).decision, "fix-forward");
});

test("one auto-revert per culprit", () => {
  assert.equal(decideFor(laneMerge(), { culpritDecided: true }).decision, "fix-forward");
});

test("a suspected platform fault or a revert that does not apply fixes forward", () => {
  assert.equal(
    decideFor(laneMerge(), { platformFault: "canary record #9 is open" }).decision,
    "fix-forward",
  );
  assert.equal(decideFor(laneMerge(), { revertApplies: false }).decision, "fix-forward");
  assert.equal(decideFor(laneMerge(), { revertApplies: null }).decision, "fix-forward");
});

test("under fail-forward even a lane merge under every limit fixes forward, named by the remedy", () => {
  const verdict = decideFor(laneMerge(), { config: resolveRedMain({ remedy: "fail-forward" }) });
  assert.equal(verdict.decision, "fix-forward");
  assert.equal(verdict.reasons.length, 1);
  assert.match(verdict.reasons[0], /fail-forward/);
});

test("a failed guard plans no revert; the bot's goes through the merge queue", () => {
  assert.equal(plannedRevert(laneMerge(), "fix-forward", "https://example.test/run"), null);
  const bot = plannedRevert(laneMerge(), "auto-revert", "https://example.test/run");
  assert.deepEqual(bot.labels, ["auto-revert"]);
  assert.equal(bot.command, `git revert --no-edit ${A}`);
  assert.equal(bot.title, "revert: fix(x): y");
  assert.match(bot.merge, /merge queue/);
});

test("countRevertsToday deduplicates the same culprit SHA across ownReverts and log decisions", () => {
  const since = Date.parse("2026-10-19T12:00:00Z");
  const recent = "2026-10-20T09:00:00Z";
  const old = "2026-10-18T09:00:00Z";
  assert.equal(extractRevertCulprit(`intro\n${revertMarker(A)}\nend`), A);
  assert.equal(extractRevertCulprit("no marker here"), null);
  assert.equal(
    countRevertsToday({
      ownReverts: [
        { number: 301, created_at: recent, body: `Revert\n${revertMarker(A)}` },
        { number: 302, created_at: recent, body: "Legacy revert without marker" },
        { number: 303, created_at: old, body: `Old\n${revertMarker(B)}` },
      ],
      decided: [
        { at: recent, match: ["", "11", "2", A, "auto-revert"] },
        { at: recent, match: ["", "12", "2", H, "auto-revert"] },
        { at: old, match: ["", "13", "2", B, "auto-revert"] },
      ],
      since,
    }),
    3,
  );
});

const RUN = { id: 500, attempt: 2, sha: H, url: "https://example.test/runs/500" };
const VERDICT = { confirmed: true, reason: "attempts 1 and 2 both failed", checks: ["Test Node"] };

test("renderRevertCommitMessage and renderRevertPrBody satisfy signing, linkage, and revert markers", () => {
  const culprit = laneMerge();
  const message = renderRevertCommitMessage({ culprit, runUrl: RUN.url, checks: VERDICT.checks });
  assert.match(message, /^revert: fix\(x\): y\n/);
  assert.match(message, new RegExp(`This reverts commit ${A}\\.`));
  assert.match(message, new RegExp(revertMarker(A)));

  const withRecord = renderRevertPrBody({
    culprit,
    run: RUN,
    verdict: VERDICT,
    record: 42,
    log: 77,
  });
  for (const heading of ["## Summary", "## Fix", "## Verification", "## Related"]) {
    assert.ok(withRecord.includes(heading), `missing ${heading}`);
  }
  assert.match(withRecord, /^Refs: #42$/m);
  assert.doesNotMatch(withRecord, /\b(?:Closes|Fixes|Resolves)\s+#/i);
  assert.ok(withRecord.includes(revertMarker(A)));
  assert.doesNotMatch(withRecord, /^committer /m);

  const withoutRecord = renderRevertPrBody({
    culprit,
    run: RUN,
    verdict: VERDICT,
    record: null,
    log: 77,
  });
  assert.match(withoutRecord, /^Refs: #77$/m);
});

test("renderRevertFailureEscalation and live renderReport format live outcomes cleanly", () => {
  const culprit = laneMerge();
  const revert = plannedRevert(culprit, "auto-revert", RUN.url);
  const escalation = renderRevertFailureEscalation({
    culprit,
    revert,
    run: RUN,
    stage: "push",
    error: "HTTP 403\nforbidden",
  });
  assert.match(escalation, new RegExp(`^<!-- red-main-revert-failed culprit=${A} stage=push -->`));
  assert.match(escalation, /HTTP 403 forbidden/);

  const base = { sha: BASE, url: "https://example.test/runs/400" };
  const live = (enqueuer, decision, planned) =>
    renderReport({
      run: RUN,
      verdict: VERDICT,
      base,
      range: [{ sha: A, number: 101, enqueuer, evidence: "run", status: "red" }],
      attribution: { culprit: A, transitions: [A], untested: [], reason: "" },
      culprit: laneMerge({ enqueuer }),
      decision,
      revert: planned,
      config: resolveRedMain({ "dry-run": false }),
      record: 42,
    });
  const livePrepared = live(LANES, { decision: "auto-revert", reasons: [] }, revert);
  assert.match(livePrepared, /auto-revert prepared/);
  assert.match(livePrepared, /Mode: live auto-revert; queued for split push and publish jobs\./);
  assert.doesNotMatch(livePrepared, /this version only reports/);

  const liveFixForward = live(
    "kyle-sexton",
    { decision: "fix-forward", reasons: ["the culprit was merged by kyle-sexton"] },
    null,
  );
  assert.match(liveFixForward, /fixed forward, no revert/);
  assert.match(liveFixForward, /Mode: live auto-revert; no revert opened\./);
});
