// test-scope: .github/actions/select-pr-unblock-activity/action.yml
// test-scope: .github/scripts/pr-unblock/fixtures/artifacts-46196013228-none.json .github/scripts/pr-unblock/fixtures/artifacts-46196579344-fail.json
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { copyFileSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";

import { WAIT_BUDGET_SECONDS } from "../../actions/log-api-budget/rate-guard.mjs";
import { cdnPinsFrom } from "../apply-patch/apply-patch.mjs";
import { isVerdictName, verifyStatusMarker } from "../pr-verify/write-verdict.mjs";
import { laneBranchIssue } from "../work-resolve-issue/report-outcome.mjs";
import { MAX_THREADS } from "./adjudicate-feedback.mjs";
import { DEFERRED_RECORD } from "./feedback-dispatch.mjs";
import { REFINE_ACTIVITIES } from "./refine-event-dispatch.mjs";
import { evaluate as evaluateIn } from "../lib/gate-expression.mjs";
import { ifOf, stepsOf, workflowText } from "../lib/workflow-text.mjs";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const read = (file) => readFileSync(new URL(`../../workflows/${file}`, import.meta.url), "utf8");
const readAction = (name) => readFileSync(new URL(`../../actions/${name}/action.yml`, import.meta.url), "utf8");

function actionOutput(name, key) {
  const lines = readAction(name).split("\n");
  const at = lines.findIndex((line) => line === `  ${key}:`);
  assert.notEqual(at, -1, `${name}: missing output ${key}`);
  const valLine = lines.findIndex((line, i) => i > at && /^ {4}value: /.test(line));
  assert.notEqual(valLine, -1, `${name}: output ${key} has no value`);
  const first = lines[valLine].slice("    value: ".length);
  if (first !== ">-") return first;
  const folded = [];
  for (const line of lines.slice(valLine + 1)) {
    if (!line.startsWith("      ")) break;
    folded.push(line.trim());
  }
  return folded.join(" ");
}

function actionStepBlock(name, stepName) {
  const lines = readAction(name).split("\n");
  const start = lines.findIndex((line) => line === `    - name: ${stepName}`);
  assert.notEqual(start, -1, `${name}: missing step ${stepName}`);
  const end = lines.findIndex((line, i) => i > start && /^ {4}- /.test(line));
  return lines.slice(start, end === -1 ? undefined : end);
}

function jobIf(file, job) {
  const block = workflowText(read(file)).job(job);
  assert.match(block, /^ {2}\S+:\n(?: {4}#.*\n)*(?: {4}name: .*\n)? {4}if: >-\n/, `${file}: job ${job} has a folded if:`);
  return ifOf(block, 4);
}

const jobBlock = (file, job) => workflowText(read(file)).job(job).split("\n").slice(1);

const ifAt = (lines, at, indent) => ifOf(lines.slice(at).join("\n"), indent);

function jobGate(file, job) {
  const block = workflowText(read(file)).job(job);
  const gate = ifOf(block, 4);
  assert.notEqual(gate, "", `${file}: job ${job} has an if:`);
  const needs = (/^ {4}needs: (.*)$/m.exec(block)?.[1] ?? "[]").replace(/^\[|\]$/g, "").split(",").map((name) => name.trim()).filter(Boolean);
  return { gate, needs };
}

const evaluate = (expression, context) =>
  evaluateIn(expression, (path) => {
    assert.ok(Object.hasOwn(context, path), `an unresolved context reference ${path} in ${expression}`);
    return context[path];
  });

const evaluateSelectAction = (expression, context) =>
  evaluateIn(expression, (path) => (Object.hasOwn(context, path) ? context[path] : path.startsWith("steps.") ? "" : assert.fail(`an unresolved context reference ${path} in ${expression}`)));

const LANE_BRANCH = "work-resolve-issue/issue-12-345-1";
const LANES_APP_ID = "2";
const RELAY_ON = { "github.event.workflow_run.actor.type": "User", "github.event.workflow_run.actor.id": 1001, "vars.AUTOMATION_LANES_APP_SENDER_ID": LANES_APP_ID };

test("pr-dispatch-feedback.yml starts no runner for a skipped or cancelled review run", () => {
  const gate = jobIf("pr-dispatch-feedback.yml", "dispatch");
  const runs = (conclusion, event = "pull_request", posted = "", branch = LANE_BRANCH, passed = "", rerun = {}) =>
    evaluate(gate, {
      "github.ref": "refs/heads/main",
      "github.repository": "melodic-software/claude-code-plugins",
      "github.event.workflow_run.path": ".github/workflows/pr-review-hosted.yml",
      "github.event.workflow_run.event": event,
      "github.event.workflow_run.repository.full_name": "melodic-software/claude-code-plugins",
      "github.event.workflow_run.head_repository.full_name": "melodic-software/claude-code-plugins",
      "github.event.workflow_run.head_branch": branch,
      "github.event.workflow_run.conclusion": conclusion,
      "needs.post-verify-notes.outputs.head-sha": posted,
      "needs.post-verify-notes.outputs.pass-head-sha": passed,
      "github.run_attempt": "1",
      "github.triggering_actor": "a-person",
      ...RELAY_ON,
      ...rerun,
    });
  assert.equal(runs("skipped"), false);
  assert.equal(runs("cancelled"), false);
  for (const conclusion of ["success", "failure"]) {
    assert.equal(runs(conclusion), true, conclusion);
  }
  assert.equal(runs("success", "workflow_run"), false);
  assert.equal(runs("success", "workflow_run", "a".repeat(40)), true);
  assert.equal(runs("success", "workflow_run", "a".repeat(40), "main"), true);
  assert.equal(runs("success", "workflow_run", "", "main"), false);
  assert.equal(runs("success", "workflow_run", "", "main", "a".repeat(40)), true);
  const bot = { "github.run_attempt": "2", "github.triggering_actor": "github-actions[bot]" };
  assert.equal(runs("success", "workflow_run", "a".repeat(40), "main", "", bot), false);
  assert.equal(runs("success", "workflow_run", "", "main", "a".repeat(40), bot), false);
  assert.equal(runs("success", "workflow_run", "a".repeat(40), "main", "", { "github.run_attempt": "2" }), true);
});

test("pr-dispatch-feedback.yml starts a runner for a same-repository review run on any branch but Dependabot's", () => {
  const gate = jobIf("pr-dispatch-feedback.yml", "dispatch");
  const runs = (branch, head = "melodic-software/claude-code-plugins") =>
    evaluate(gate, {
      "github.ref": "refs/heads/main",
      "github.repository": "melodic-software/claude-code-plugins",
      "github.event.workflow_run.path": ".github/workflows/pr-review-hosted.yml",
      "github.event.workflow_run.event": "pull_request",
      "github.event.workflow_run.repository.full_name": "melodic-software/claude-code-plugins",
      "github.event.workflow_run.head_repository.full_name": head,
      "github.event.workflow_run.head_branch": branch,
      "github.event.workflow_run.conclusion": "success",
      "needs.post-verify-notes.outputs.head-sha": "",
      "needs.post-verify-notes.outputs.pass-head-sha": "",
      "github.run_attempt": "1",
      "github.triggering_actor": "a-person",
      ...RELAY_ON,
    });
  for (const branch of [LANE_BRANCH, "feat/x", "fix/pr-merge-infra-ejections", "release/plugins"]) {
    assert.equal(runs(branch), true, branch);
  }
  assert.equal(laneBranchIssue(`x${LANE_BRANCH}`), null);
  for (const branch of ["feat/x", "release/plugins", "dependabot/npm/x", "work-resolve-issue"]) {
    assert.equal(laneBranchIssue(branch), null, branch);
  }
  assert.equal(runs("dependabot/npm_and_yarn/x"), false, "a Dependabot branch");
  assert.equal(runs("feat/x", "fork/claude-code-plugins"), false, "a fork's head");
  const prefix = /startsWith\(github\.event\.workflow_run\.head_branch, '(work-resolve-issue[^']*)'\)/.exec(gate)?.[1];
  assert.ok(prefix, "the pr-merge and relay clauses check the lane branch");
  assert.equal(laneBranchIssue(LANE_BRANCH), 12);
  assert.ok(LANE_BRANCH.startsWith(prefix), `${LANE_BRANCH} starts with ${prefix}`);
});

test("pr-dispatch-feedback.yml starts no runner for a review run a bot other than the lanes App made", () => {
  const gate = jobIf("pr-dispatch-feedback.yml", "dispatch");
  const repo = "melodic-software/claude-code-plugins";
  const runs = (actor, overrides = {}) =>
    evaluate(gate, {
      "github.ref": "refs/heads/main",
      "github.repository": repo,
      "github.event.workflow_run.path": ".github/workflows/pr-review-hosted.yml",
      "github.event.workflow_run.event": "pull_request",
      "github.event.workflow_run.repository.full_name": repo,
      "github.event.workflow_run.head_repository.full_name": repo,
      "github.event.workflow_run.head_branch": "release/plugins",
      "github.event.workflow_run.conclusion": "success",
      "needs.post-verify-notes.outputs.head-sha": "",
      "needs.post-verify-notes.outputs.pass-head-sha": "",
      "github.run_attempt": "1",
      "github.triggering_actor": "a-person",
      ...RELAY_ON,
      "github.event.workflow_run.actor.type": actor.type,
      "github.event.workflow_run.actor.id": actor.id,
      ...overrides,
    });
  assert.equal(runs({ type: "User", id: 1001 }), true, "a person");
  assert.equal(runs({ type: "Bot", id: Number(LANES_APP_ID) }), true, "the lanes App");
  assert.equal(runs({ type: "Bot", id: 49699333 }), false, "another bot, such as the release bot");
  assert.equal(runs({ type: "Bot", id: Number(LANES_APP_ID) }, { "vars.AUTOMATION_LANES_APP_SENDER_ID": "" }), false, "no lanes App id set");
  assert.equal(
    runs({ type: "Bot", id: 49699333 }, { "github.event.workflow_run.path": ".github/workflows/pr-unblock-dispatch.yml", "github.event.workflow_run.event": "schedule", "github.event.workflow_run.head_branch": "main" }),
    true,
    "the sweep does not read the review actor",
  );
});

test("pr-dispatch-feedback.yml sweeps only after a scheduled pr-unblock-dispatch.yml run on main of this repository", () => {
  const gate = jobIf("pr-dispatch-feedback.yml", "dispatch");
  const repo = "melodic-software/claude-code-plugins";
  const runs = (overrides = {}) =>
    evaluate(gate, {
      "github.ref": "refs/heads/main",
      "github.repository": repo,
      "github.event.workflow_run.path": ".github/workflows/pr-unblock-dispatch.yml",
      "github.event.workflow_run.event": "schedule",
      "github.event.workflow_run.repository.full_name": repo,
      "github.event.workflow_run.head_repository.full_name": repo,
      "github.event.workflow_run.head_branch": "main",
      "github.event.workflow_run.conclusion": "success",
      "needs.post-verify-notes.outputs.head-sha": "",
      "needs.post-verify-notes.outputs.pass-head-sha": "",
      "github.run_attempt": "1",
      "github.triggering_actor": "a-person",
      ...RELAY_ON,
      ...overrides,
    });
  assert.equal(runs(), true);
  assert.equal(runs({ "github.event.workflow_run.conclusion": "failure" }), true, "a failed tick still sweeps");
  assert.equal(runs({ "github.event.workflow_run.conclusion": "skipped" }), false, "a skipped tick starts no runner");
  assert.equal(runs({ "github.event.workflow_run.conclusion": "cancelled" }), false, "a cancelled tick starts no runner");
  for (const [label, overrides] of [
    ["a push to main", { "github.event.workflow_run.event": "push" }],
    ["a hand-started tick", { "github.event.workflow_run.event": "workflow_dispatch" }],
    ["a pull request's refine run", { "github.event.workflow_run.event": "pull_request_target", "github.event.workflow_run.head_branch": "feat/x" }],
    ["another branch", { "github.event.workflow_run.head_branch": "feat/x" }],
    ["another repository", { "github.event.workflow_run.repository.full_name": "fork/claude-code-plugins" }],
    ["another workflow's schedule", { "github.event.workflow_run.path": ".github/workflows/maintenance-reconcile-lost-runs.yml" }],
  ]) {
    assert.equal(runs(overrides), false, label);
  }
});

test("pr-dispatch-feedback.yml dispatches for a relayed review comment only from a person on a lane branch of this repository", () => {
  const gate = jobIf("pr-dispatch-feedback.yml", "dispatch");
  const repo = "melodic-software/claude-code-plugins";
  const runs = (overrides = {}) =>
    evaluate(gate, {
      "github.ref": "refs/heads/main",
      "github.repository": repo,
      "github.event.workflow_run.path": ".github/workflows/pr-review-comment-relay.yml",
      "github.event.workflow_run.event": "pull_request_review_comment",
      "github.event.workflow_run.repository.full_name": repo,
      "github.event.workflow_run.head_repository.full_name": repo,
      "github.event.workflow_run.head_branch": LANE_BRANCH,
      "github.event.workflow_run.conclusion": "success",
      "needs.post-verify-notes.outputs.head-sha": "",
      "needs.post-verify-notes.outputs.pass-head-sha": "",
      "github.run_attempt": "1",
      "github.triggering_actor": "a-person",
      ...RELAY_ON,
      ...overrides,
    });
  assert.equal(runs(), true);
  for (const [label, overrides] of [
    ["a relay run its own condition skipped", { "github.event.workflow_run.conclusion": "skipped" }],
    ["a relay run that failed", { "github.event.workflow_run.conclusion": "failure" }],
    ["a relay run on another event", { "github.event.workflow_run.event": "pull_request_target" }],
    ["a review-comment run of another workflow", { "github.event.workflow_run.path": ".github/workflows/copy.yml" }],
    ["a fork's PR", { "github.event.workflow_run.head_repository.full_name": "fork/claude-code-plugins" }],
    ["another repository", { "github.event.workflow_run.repository.full_name": "fork/claude-code-plugins" }],
    ["a branch the lanes App opens no PR from", { "github.event.workflow_run.head_branch": "feat/x" }],
    ["a bot's comment", { "github.event.workflow_run.actor.type": "Bot" }],
    ["a run off main", { "github.ref": "refs/heads/feat/x" }],
  ]) {
    assert.equal(runs(overrides), false, label);
  }
});

test("pr-review-comment-relay.yml is a workflow_run upstream and reaches no token, secret or event text in a step", () => {
  const relay = readFileSync(new URL("../../workflows/pr-review-comment-relay.yml", import.meta.url), "utf8");
  const dispatcher = readFileSync(new URL("../../workflows/pr-dispatch-feedback.yml", import.meta.url), "utf8");
  assert.equal(/^name: (.+)$/m.exec(relay)?.[1], "PR Review Comment Relay");
  const upstreams = dispatcher.match(/\n    workflows: \[([^\]]*)\]\n/)[1].split(",").map((name) => name.trim());
  assert.ok(upstreams.includes("PR Review Comment Relay"));
  assert.match(relay, /\non:\n  pull_request_review_comment:\n    types: \[created\]\n\npermissions: \{\}\n/);
  const steps = relay.slice(relay.indexOf("    steps:"));
  assert.doesNotMatch(relay, /secrets\.|actions\/checkout|permissions: (?!\{\})/);
  assert.doesNotMatch(steps, /github\.event|\$\{\{/);
});

test("pr-review-comment-relay.yml starts a runner only for a person's comment on a lane branch of this repository", () => {
  const gate = jobIf("pr-review-comment-relay.yml", "relay");
  const repo = "melodic-software/claude-code-plugins";
  const runs = (o = {}) =>
    evaluate(gate, {
      "github.repository": repo,
      "github.event.comment.user.type": "User",
      "github.event.pull_request.head.repo.full_name": repo,
      "github.event.pull_request.head.ref": LANE_BRANCH,
      ...o,
    });
  assert.equal(runs(), true);
  assert.equal(runs({ "github.event.comment.user.type": "Bot" }), false);
  assert.equal(runs({ "github.event.pull_request.head.repo.full_name": "fork/repo" }), false);
  assert.equal(runs({ "github.event.pull_request.head.ref": "feat/x" }), false);
});

test("pr-dispatch-feedback.yml dispatches only behind the kill switch, for a relayed round too", () => {
  const block = jobBlock("pr-dispatch-feedback.yml", "dispatch");
  const at = block.findIndex((line) => line.trim() === "- name: Dispatch address-feedback");
  assert.notEqual(at, -1);
  const gate = ifAt(block, block.findIndex((line, i) => i > at && /^ {8}if: /.test(line)), 8);
  assert.match(gate, /steps\.kill\.outputs\.proceed == 'true'/);
});

test("pr-merge.yml wakes on a pull request's unlabeled event", () => {
  const text = readFileSync(new URL("../../workflows/pr-merge.yml", import.meta.url), "utf8");
  assert.match(text, /\n {2}pull_request_target:.*\n {4}types: \[unlabeled\]\n/);
});

test("pr-dispatch-feedback.yml decides a lane branch's head again after a pull_request_target run of pr-merge.yml, whatever its conclusion", () => {
  const gate = jobIf("pr-dispatch-feedback.yml", "dispatch");
  const repo = "melodic-software/claude-code-plugins";
  const runs = (overrides = {}) =>
    evaluate(gate, {
      "github.ref": "refs/heads/main",
      "github.repository": repo,
      "github.event.workflow_run.path": ".github/workflows/pr-merge.yml",
      "github.event.workflow_run.event": "pull_request_target",
      "github.event.workflow_run.repository.full_name": repo,
      "github.event.workflow_run.head_repository.full_name": repo,
      "github.event.workflow_run.head_branch": LANE_BRANCH,
      "github.event.workflow_run.conclusion": "skipped",
      "needs.post-verify-notes.outputs.head-sha": "",
      "needs.post-verify-notes.outputs.pass-head-sha": "",
      "github.run_attempt": "1",
      "github.triggering_actor": "a-person",
      ...RELAY_ON,
      ...overrides,
    });
  assert.equal(runs(), true, "the lanes App's own unlabel skips pr-merge's job and still counts");
  assert.equal(runs({ "github.event.workflow_run.conclusion": "success" }), true);
  for (const [label, overrides] of [
    ["pr-merge's schedule", { "github.event.workflow_run.event": "schedule", "github.event.workflow_run.head_branch": "main" }],
    ["a hand-started pr-merge run", { "github.event.workflow_run.event": "workflow_dispatch" }],
    ["a branch the lanes App opens no PR from", { "github.event.workflow_run.head_branch": "feat/x" }],
    ["a fork's PR", { "github.event.workflow_run.head_repository.full_name": "fork/claude-code-plugins" }],
    ["another workflow's pull_request_target run", { "github.event.workflow_run.path": ".github/workflows/intake-reenter.yml" }],
  ]) {
    assert.equal(runs(overrides), false, label);
  }
  const text = readFileSync(new URL("../../workflows/pr-dispatch-feedback.yml", import.meta.url), "utf8");
  assert.match(text, /\n    workflows: \[[^\]]*\bPR Merge\b[^\]]*\]\n/, "PR Merge is a workflow_run upstream");
});

test("pr-dispatch-feedback.yml posts verifier notes only for a pr-verify run of main", () => {
  const gate = jobIf("pr-dispatch-feedback.yml", "post-verify-notes");
  const repo = "melodic-software/claude-code-plugins";
  const runs = (overrides = {}) =>
    evaluate(gate, {
      "github.ref": "refs/heads/main",
      "github.repository": repo,
      "github.event.workflow_run.path": ".github/workflows/pr-verify.yml",
      "github.event.workflow_run.event": "workflow_run",
      "github.event.workflow_run.head_branch": "main",
      "github.event.workflow_run.conclusion": "success",
      "github.event.workflow_run.repository.full_name": repo,
      "github.event.workflow_run.head_repository.full_name": repo,
      ...overrides,
    });
  assert.equal(runs(), true);
  assert.equal(runs({ "github.event.workflow_run.path": ".github/workflows/pr-review-hosted.yml" }), false);
  assert.equal(runs({ "github.event.workflow_run.event": "pull_request" }), false);
  assert.equal(runs({ "github.event.workflow_run.head_branch": "feat/x" }), false);
  assert.equal(runs({ "github.event.workflow_run.head_repository.full_name": "fork/repo" }), false);
  assert.equal(runs({ "github.event.workflow_run.conclusion": "skipped" }), false);
  assert.equal(runs({ "github.event.workflow_run.conclusion": "cancelled" }), false);
  for (const conclusion of ["success", "failure"]) {
    assert.equal(runs({ "github.event.workflow_run.conclusion": conclusion }), true, conclusion);
  }
});

test("pr-dispatch-feedback.yml re-runs ci-status for a completed review run of a same-repository PR only", () => {
  const gate = jobIf("pr-dispatch-feedback.yml", "rerun-ci-status");
  const repo = "melodic-software/claude-code-plugins";
  const runs = (overrides = {}) =>
    evaluate(gate, {
      "github.ref": "refs/heads/main",
      "github.repository": repo,
      "github.event.workflow_run.path": ".github/workflows/pr-review-hosted.yml",
      "github.event.workflow_run.event": "pull_request",
      "github.event.workflow_run.conclusion": "success",
      "github.event.workflow_run.repository.full_name": repo,
      "github.event.workflow_run.head_repository.full_name": repo,
      "github.event.workflow_run.head_branch": "feat/x",
      ...overrides,
    });
  assert.equal(runs(), true);
  assert.equal(runs({ "github.event.workflow_run.path": ".github/workflows/pr-review-security-hosted.yml" }), true);
  for (const conclusion of ["failure", "timed_out"]) {
    assert.equal(runs({ "github.event.workflow_run.conclusion": conclusion }), true, conclusion);
  }
  assert.equal(runs({ "github.event.workflow_run.conclusion": "skipped" }), false);
  assert.equal(runs({ "github.event.workflow_run.conclusion": "cancelled" }), false);
  assert.equal(runs({ "github.event.workflow_run.path": ".github/workflows/pr-verify.yml" }), false);
  assert.equal(runs({ "github.event.workflow_run.event": "workflow_dispatch" }), false);
  assert.equal(runs({ "github.event.workflow_run.event": "push" }), false);
  assert.equal(runs({ "github.event.workflow_run.head_repository.full_name": "fork/repo" }), false);
  assert.equal(runs({ "github.ref": "refs/heads/feat/x" }), false);
});

test("pr-dispatch-feedback.yml re-runs ci-status after a relayed review, not a pr-unblock dispatch on main", () => {
  const gate = jobIf("pr-dispatch-feedback.yml", "rerun-ci-status");
  const repo = "melodic-software/claude-code-plugins";
  const base = {
    "github.ref": "refs/heads/main",
    "github.repository": repo,
    "github.event.workflow_run.conclusion": "success",
    "github.event.workflow_run.repository.full_name": repo,
    "github.event.workflow_run.head_repository.full_name": repo,
  };
  assert.equal(
    evaluate(gate, {
      ...base,
      "github.event.workflow_run.path": ".github/workflows/pr-unblock.yml",
      "github.event.workflow_run.event": "workflow_dispatch",
      "github.event.workflow_run.head_branch": "main",
    }),
    false,
  );
  const review = (o = {}) =>
    evaluate(gate, {
      ...base,
      "github.event.workflow_run.path": ".github/workflows/pr-review-approved.yml",
      "github.event.workflow_run.event": "pull_request_review",
      "github.event.workflow_run.head_branch": "feat/x",
      ...o,
    });
  assert.equal(review(), true);
  assert.equal(review({ "github.event.workflow_run.conclusion": "skipped" }), false);
  assert.equal(review({ "github.event.workflow_run.event": "pull_request" }), false);
  assert.equal(review({ "github.event.workflow_run.head_repository.full_name": "fork/repo" }), false);
  assert.equal(review({ "github.ref": "refs/heads/feat/x" }), false);
  const text = readFileSync(new URL("../../workflows/pr-dispatch-feedback.yml", import.meta.url), "utf8");
  const upstreams = text.match(/\n    workflows: \[([^\]]*)\]\n/)[1].split(",").map((name) => name.trim());
  assert.ok(upstreams.includes("PR Review Approved"), "PR Review Approved is a workflow_run upstream");
  assert.ok(!upstreams.includes("PR Unblock"), "PR Unblock is no workflow_run upstream");
});

test("pr-dispatch-feedback.yml re-runs ci-status after a PR Verify verdict in post-verify-notes' last steps, after its label changes", () => {
  const { gate, needs } = jobGate("pr-dispatch-feedback.yml", "rerun-ci-status");
  assert.deepEqual(needs, ["lift-verify-fail"], "rerun-ci-status no longer waits on post-verify-notes, so a PR Verify run queues one runner");
  const repo = "melodic-software/claude-code-plugins";
  const verifyRun = {
    "github.ref": "refs/heads/main",
    "github.repository": repo,
    "github.event.workflow_run.path": ".github/workflows/pr-verify.yml",
    "github.event.workflow_run.event": "workflow_run",
    "github.event.workflow_run.head_branch": "main",
    "github.event.workflow_run.conclusion": "success",
    "github.event.workflow_run.repository.full_name": repo,
    "github.event.workflow_run.head_repository.full_name": repo,
  };
  assert.equal(evaluateIn(gate, verifyRun, { status: "failure" }), false, "the rerun-ci-status job takes no PR Verify run");
  const steps = verifyNotesSteps();
  assert.deepEqual(
    steps.slice(-5).map(({ name }) => name),
    ["Find the ci-status to re-run", "Scan the re-run record for credentials", "Record the re-run", "Re-run ci-status", "Log the API budget at the end"],
    "the re-run follows every notes, label and deferred-verdict step",
  );
  const gates = Object.fromEntries(steps.map(({ name, gate: g }) => [name, g]));
  const head = "a".repeat(40);
  const find = (o = {}, status) => evaluateIn(gates["Find the ci-status to re-run"], { "steps.verdict.outputs.head": head, "steps.list.outputs.reposted-head": "", ...o }, { status });
  assert.equal(find(), true);
  assert.equal(find({}, "failure"), true, "a failed notes step does not stop the re-run");
  assert.equal(find({}, "cancelled"), false);
  assert.equal(find({ "steps.verdict.outputs.head": "", "steps.list.outputs.reposted-head": head }), true, "a re-posted head");
  assert.equal(find({ "steps.verdict.outputs.head": "" }), false, "a run that uploaded no verdict");
  const reposted = { "steps.list.outputs.name": "", "steps.list.outputs.reposted-head": head, "steps.kill.outputs.proceed": "true" };
  for (const name of ["Download standards", "Set up Node", "Check the kill switch"]) {
    assert.equal(evaluate(gates[name], reposted), true, `${name} runs for the re-run of a re-posted head`);
  }
  assert.equal(evaluate(gates["Download the verdict"], reposted), false, "a re-posted head has no verdict to download");
  const rerun = (o = {}, status) =>
    evaluateIn(gates["Re-run ci-status"], { "steps.find.outcome": "success", "steps.record.outcome": "skipped", "steps.find.outputs.job-id": "1", ...o }, { status });
  assert.equal(rerun(), true);
  assert.equal(rerun({}, "failure"), true, "a failed notes step does not stop the re-run");
  assert.equal(rerun({ "steps.record.outcome": "success" }), true);
  assert.equal(rerun({ "steps.record.outcome": "failure" }), false, "no re-run without the record it uploads first");
  assert.equal(rerun({ "steps.find.outcome": "failure" }), false, "a failed decision re-runs nothing");
  assert.equal(rerun({ "steps.find.outputs.job-id": "" }), false);
  const record = (o = {}) =>
    evaluateIn(gates["Record the re-run"], { "steps.find.outcome": "success", "steps.find.outputs.record": "rerun-ci-status-1-2-x", "steps.scan-record.outputs.clean": "true", ...o }, { status: "failure" });
  assert.equal(record(), true);
  assert.equal(record({ "steps.scan-record.outputs.clean": "false" }), false);
  const find2 = stepBlock("pr-dispatch-feedback.yml", "post-verify-notes", "Find the ci-status to re-run");
  assert.ok(find2.includes("          HEAD_SHA: ${{ steps.verdict.outputs.head || steps.list.outputs.reposted-head }}"));
  assert.ok(find2.includes("          PR_NUMBER: ${{ steps.verdict.outputs.pr || steps.list.outputs.reposted-pr }}"));
  const shared = (job, name) => stepBlock("pr-dispatch-feedback.yml", job, name).filter((line) => !/^ {8}if: |^ {10}(HEAD_SHA|PR_NUMBER): /.test(line));
  for (const name of ["Find the ci-status to re-run", "Re-run ci-status"]) {
    assert.deepEqual(shared("post-verify-notes", name), shared("rerun-ci-status", name), `${name}: one script, two callers`);
  }
  const notes = jobBlock("pr-dispatch-feedback.yml", "post-verify-notes").join("\n");
  assert.match(notes, /\n {4}permissions:\n {6}contents: read\n {6}actions: write\n {6}pull-requests: write\n/, "actions: write for the re-run");
  const minutes = (job) => Number(/\n {4}timeout-minutes: ([0-9]+)\n/.exec(`\n${jobBlock("pr-dispatch-feedback.yml", job).join("\n")}\n`)?.[1]);
  assert.ok(minutes("post-verify-notes") >= minutes("rerun-ci-status") + 10, "post-verify-notes has its own time and the re-run's");
});

test("pr-review-approved.yml relays only an approval of a same-repository PR, with no permission", () => {
  const gate = jobIf("pr-review-approved.yml", "relay");
  const repo = "melodic-software/claude-code-plugins";
  const runs = (o = {}) =>
    evaluate(gate, {
      "github.repository": repo,
      "github.event.review.state": "approved",
      "github.event.pull_request.head.repo.full_name": repo,
      ...o,
    });
  assert.equal(runs(), true);
  for (const state of ["commented", "changes_requested", "dismissed"]) {
    assert.equal(runs({ "github.event.review.state": state }), false, state);
  }
  assert.equal(runs({ "github.event.pull_request.head.repo.full_name": "fork/repo" }), false);
  const text = readFileSync(new URL("../../workflows/pr-review-approved.yml", import.meta.url), "utf8");
  assert.match(text, /\non:\n  pull_request_review:\n    types: \[submitted\]\n\npermissions: \{\}\n/);
});

const UNBLOCK_FILES = ["resolve-conflicts", "address-feedback", "review-dependency", "fix-ci", "sync-shared-copies", "fix-test-scope"].map((activity) => `pr-unblock-${activity}.yml`);
const unblockOf = (job) => {
  const files = UNBLOCK_FILES.filter((file) => workflowText(read(file)).ids.includes(job));
  assert.equal(files.length, 1, `${job} is a job of exactly one pr-unblock-<activity>.yml`);
  return files[0];
};
const JOBS = [
  "address-feedback-select",
  "address-feedback-not-run",
  "address-feedback",
  "address-feedback-handoff",
  "address-feedback-subscription",
  "address-feedback-subscription-handoff",
  "address-feedback-fallback",
  "apply-feedback-patch",
  "check-adjudicator-key-credit",
  "adjudicate-feedback",
  "publish-feedback",
];

// A job whose needs include a skipped job is skipped unless its if: uses always() or !cancelled().
// https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#jobsjob_idneeds
test("pr-unblock-<activity>.yml: every address-feedback job after a model call starts its if: with !cancelled()", () => {
  const after = JOBS.filter((job) => jobGate(unblockOf(job), job).needs.some((need) => need === "address-feedback" || need === "address-feedback-subscription" || need === "address-feedback-fallback"));
  assert.deepEqual(after, ["address-feedback-handoff", "address-feedback-subscription", "address-feedback-subscription-handoff", "address-feedback-fallback", "apply-feedback-patch", "check-adjudicator-key-credit", "adjudicate-feedback", "publish-feedback"]);
  for (const job of [...after, "address-feedback", "address-feedback-not-run"]) {
    assert.match(jobGate(unblockOf(job), job).gate, /^\$\{\{ !cancelled\(\) && /, job);
  }
});

test("pr-unblock-<activity>.yml: each key call is skipped while API keys are off and runs as before otherwise, and its subscription call starts on the handoff's no-post", () => {
  for (const [key, select] of [
    ["resolve-conflicts", "resolve-conflicts-select"],
    ["address-feedback", "address-feedback-select"],
    ["review-dependency", "review-dependency-select"],
    ["fix-ci", "fix-ci-context"],
  ]) {
    const { gate, needs } = jobGate(unblockOf(key), key);
    assert.deepEqual(needs, [select], key);
    const proceed = `needs.${select}.outputs.proceed`;
    for (const [keysOff, runs] of [
      ["true", false],
      ["false", true],
      ["", true],
    ]) {
      assert.equal(evaluate(gate, { [proceed]: "true", "vars.CLAUDE_API_KEYS_DISABLED": keysOff }), runs, `${key} keys-off=${keysOff}`);
    }
    assert.equal(evaluate(gate, { [proceed]: "false", "vars.CLAUDE_API_KEYS_DISABLED": "" }), false, `${key} not proceeding`);
    const handoff = jobGate(unblockOf(`${key}-handoff`), `${key}-handoff`);
    assert.ok(handoff.needs.includes(key), `${key}-handoff needs ${key}`);
    assert.doesNotMatch(handoff.gate, new RegExp(`needs\\.${key}\\.result`), `${key}-handoff runs whatever ${key}'s result`);
    const subscription = jobGate(unblockOf(`${key}-subscription`), `${key}-subscription`);
    assert.doesNotMatch(subscription.gate, new RegExp(`needs\\.${key}\\.result`), `${key}-subscription runs whatever ${key}'s result`);
    for (const [posted, runs] of [
      ["false", true],
      ["", true],
      ["true", false],
    ]) {
      assert.equal(evaluate(subscription.gate, { [proceed]: "true", [`needs.${key}-handoff.outputs.posted`]: posted }), runs, `${key}-subscription posted=${posted}`);
    }
  }
});

test("pr-unblock-<activity>.yml: publish-feedback runs exactly when the select job proceeded or listed stale fail notes, whatever a model call reports", () => {
  const { gate, needs } = jobGate(unblockOf("publish-feedback"), "publish-feedback");
  assert.deepEqual(needs, ["address-feedback-select", "address-feedback", "address-feedback-subscription", "address-feedback-fallback", "apply-feedback-patch", "adjudicate-feedback"]);
  for (const [proceed, resolveOnly, runs] of [
    ["true", "", true],
    ["", "true", true],
    ["false", "", false],
    ["", "", false],
  ]) {
    assert.equal(
      evaluate(gate, { "needs.address-feedback-select.outputs.proceed": proceed, "needs.address-feedback-select.outputs.resolve-only": resolveOnly }),
      runs,
      JSON.stringify([proceed, resolveOnly]),
    );
  }
});

test("pr-unblock-<activity>.yml: resolve-feedback-threads starts no job on a PR no listed person opened or a relayed reply", () => {
  const { gate } = jobGate(unblockOf("resolve-feedback-threads"), "resolve-feedback-threads");
  const runs = (overrides = {}) =>
    evaluate(gate, {
      "needs.publish-feedback.result": "success",
      "needs.publish-feedback.outputs.skip-reason": "",
      "needs.address-feedback-select.outputs.person-opened": "true",
      "needs.address-feedback-select.outputs.head-sha": "a".repeat(40),
      "inputs.cleared-head": "",
      "inputs.upstream-relay": "",
      ...overrides,
    });
  assert.equal(runs(), true, "a person's PR on a review-completion round");
  const clearedOnly = { "needs.publish-feedback.result": "skipped", "inputs.cleared-head": "a".repeat(40) };
  assert.equal(runs(clearedOnly), true, "a cleared-only round at the head, with publish-feedback skipped");
  assert.equal(runs({ ...clearedOnly, "inputs.cleared-head": "b".repeat(40) }), false, "a cleared-only round whose head moved");
  assert.equal(runs({ ...clearedOnly, "needs.address-feedback-select.outputs.person-opened": "false" }), false, "a cleared-only round on a lanes App PR");
  assert.equal(runs({ ...clearedOnly, "inputs.upstream-relay": "true" }), false, "a cleared-only round marked as a relay");
  assert.equal(runs({ "needs.publish-feedback.result": "skipped" }), false, "no publish-feedback and no cleared head");
  assert.equal(runs({ "needs.publish-feedback.result": "skipped", "needs.address-feedback-select.outputs.head-sha": "" }), false, "an empty cleared head never matches an unread head");
  assert.equal(runs({ "needs.publish-feedback.outputs.skip-reason": "lane-stopped" }), true, "and on the reply script's own stop");
  assert.equal(runs({ "needs.address-feedback-select.outputs.person-opened": "false" }), false, "a lanes App PR");
  assert.equal(runs({ "needs.address-feedback-select.outputs.person-opened": "" }), false, "an unread author");
  assert.equal(runs({ "inputs.upstream-relay": "true" }), false, "a relayed person's reply");
  assert.equal(runs({ "needs.address-feedback-select.outputs.person-opened": "false", "inputs.upstream-relay": "true" }), false, "a relay on a lanes App PR");
  assert.match(read("pr-unblock-address-feedback.yml"), /\n      upstream-relay:\n        description: .+\n        required: false\n        type: string\n        default: ""\n/);
});

test("pr-unblock-<activity>.yml: a pass-only select uploads its context but never proceeds to a model", () => {
  const caller = jobBlock(unblockOf("address-feedback-select"), "address-feedback-select").join("\n");
  assert.match(caller, /^ {4}uses: \.\/\.github\/workflows\/pr-unblock-select\.yml\b/m);
  assert.match(caller, /^ {6}activity: address-feedback$/m);
  const outputs = (upload, select) =>
    Object.fromEntries(
      ["proceed", "resolve-only"].map((key) => [
        key,
        evaluateSelectAction(actionOutput("select-pr-unblock-activity", key), {
          "inputs.activity": "address-feedback",
          "steps.current.outputs.stale": "",
          "steps.upload-feedback.outcome": upload,
          "steps.slot.outputs.applies": "true",
          "steps.select-feedback.outputs.proceed": select.proceed ?? "",
          "steps.select-feedback.outputs.resolve-only": select.resolveOnly ?? "",
        }),
      ]),
    );
  assert.deepEqual(outputs("success", { proceed: "true" }), { proceed: "true", "resolve-only": "" });
  assert.deepEqual(outputs("success", { resolveOnly: "true" }), { proceed: "", "resolve-only": "true" });
  assert.deepEqual(outputs("skipped", {}), { proceed: "", "resolve-only": "" });
  const lines = readAction("select-pr-unblock-activity").split("\n");
  const scan = lines.findIndex((line) => line === "      id: scan-feedback");
  assert.equal(ifAt(lines, scan + 1, 6), "inputs.activity == 'address-feedback' && (steps.select-feedback.outputs.proceed == 'true' || steps.select-feedback.outputs.resolve-only == 'true')");
  const upload = lines.findIndex((line) => line === "      id: upload-feedback");
  assert.ok(scan > 0 && scan < upload);
  assert.equal(
    ifAt(lines, upload + 1, 6),
    "(inputs.activity == 'address-feedback' && (steps.select-feedback.outputs.proceed == 'true' || steps.select-feedback.outputs.resolve-only == 'true')) && steps.scan-feedback.outputs.clean == 'true'",
  );
});

test("pr-unblock-<activity>.yml: adjudicate-feedback runs on an INCORRECT reply from the leg that answered, whatever its patch", () => {
  const { gate } = jobGate(unblockOf("adjudicate-feedback"), "adjudicate-feedback");
  const runs = (proceed, subResult, replies, disputed = "true", other = "", fbResult = "skipped") => {
    const leg = fbResult !== "skipped" ? "fb" : subResult !== "skipped" ? "sub" : "key";
    return evaluate(gate, {
      "needs.address-feedback-select.outputs.proceed": proceed,
      "needs.address-feedback-fallback.result": fbResult,
      "needs.address-feedback-subscription.result": subResult,
      "needs.address-feedback-fallback.outputs.feedback-attempt": leg === "fb" ? replies : "",
      "needs.address-feedback-subscription.outputs.feedback-attempt": leg === "sub" ? replies : "",
      "needs.address-feedback.outputs.feedback-attempt": leg === "key" ? replies : "",
      "needs.address-feedback-fallback.outputs.feedback-disputed": leg === "fb" ? disputed : other,
      "needs.address-feedback-subscription.outputs.feedback-disputed": leg === "sub" ? disputed : other,
      "needs.address-feedback.outputs.feedback-disputed": leg === "key" ? disputed : other,
    });
  };
  assert.equal(runs("true", "skipped", "1"), true, "the key call's INCORRECT reply");
  assert.equal(runs("true", "success", "1"), true, "the subscription call's INCORRECT reply after a handoff");
  assert.equal(runs("true", "success", "1", "true", "", "success"), true, "the fallback call's INCORRECT reply after a second handoff");
  assert.equal(runs("true", "success", "1", "", "true", "success"), false, "an earlier leg's INCORRECT reply never counts once the fallback call ran");
  assert.equal(runs("true", "skipped", "1", ""), false, "replies with no INCORRECT one");
  assert.equal(runs("true", "success", "1", "", "true"), false, "the other leg's INCORRECT reply never counts");
  assert.equal(runs("true", "skipped", ""), false, "no replies");
  assert.equal(runs("false", "skipped", "1"), false, "a select job that did not proceed");
});

test("pr-unblock-<activity>.yml: adjudicate-feedback logs the API budget its prepare step spends", () => {
  const block = jobBlock(unblockOf("adjudicate-feedback"), "adjudicate-feedback").join("\n");
  assert.match(block, /\n {6}- name: Stage the disputed threads\n(?: {8}.*\n)*? {10}API_BUDGET_TOKEN: github-token\n/);
  assert.match(block, /\n {6}- name: Log the API budget at the end\n {8}if: always\(\)\n {8}continue-on-error: true\n(?: {8}.*\n)*? {8}uses: \.\/\.base\/\.github\/actions\/log-api-budget.*\n {8}with:\n {10}tokens: github-token\n/);
});

test("pr-unblock-<activity>.yml: adjudicate-feedback judges every slot prepare stages, each with the same grants", () => {
  const steps = [];
  for (const line of jobBlock(unblockOf("adjudicate-feedback"), "adjudicate-feedback")) {
    if (line.startsWith("      - ")) steps.push([]);
    steps.at(-1)?.push(line);
  }
  const field = (step, key) => step.find((line) => line.startsWith(`        ${key}: `))?.slice(`        ${key}: `.length);
  const nameOf = (step) => step[0].slice("      - name: ".length);
  const gateOf = (step) => ifAt(step, step.findIndex((line) => line.startsWith("        if: ")), 8);
  const slotOf = (step) => /\/adjudicate\/(\d+)$/.exec(step.find((line) => line.includes("SLOT_DIR:")) ?? "")?.[1];
  const judges = steps.filter((step) => /run-claude-cli@/.test(field(step, "uses") ?? ""));
  const slots = Array.from({ length: MAX_THREADS }, (_, n) => n);
  const legIds = (n) => [`judge-${n}`, `judge-${n}-subscription`, `judge-${n}-fallback`];
  assert.deepEqual(judges.map((step) => field(step, "id")), slots.flatMap(legIds));
  for (const n of slots) {
    const stage = steps.find((step) => nameOf(step) === `Stage disputed thread ${n}`);
    const [key, sub, fb] = legIds(n).map((id) => judges.find((step) => field(step, "id") === id));
    const keep = steps.find((step) => nameOf(step) === `Keep disputed thread ${n}'s verdict`);
    const counted = `fromJSON(steps.prepare.outputs.count || '0') > ${n}`;
    const any = "(steps.key.outputs.present == 'true' || steps.sub.outputs.present == 'true' || steps.fb.outputs.present == 'true')";
    assert.equal(gateOf(stage), `${any} && ${counted}`, `stage ${n}`);
    assert.equal(gateOf(key), `steps.key.outputs.present == 'true' && ${counted}`, `key leg ${n}`);
    assert.equal(gateOf(sub), `steps.sub.outputs.present == 'true' && ${counted} && steps.next-${n}.outputs.next-leg == 'subscription'`, `subscription leg ${n}`);
    assert.equal(gateOf(fb), `steps.fb.outputs.present == 'true' && ${counted} && steps.next-${n}-subscription.outputs.next-leg == 'fallback'`, `fallback leg ${n}`);
    assert.match(gateOf(keep), new RegExp(`^always\\(\\) && \\(steps\\.judge-${n}\\.outputs\\.structured-output-file != ''`), `keep ${n}`);
    assert.equal(slotOf(stage), String(n), `stage ${n} copies its own slot`);
    assert.equal(slotOf(keep), String(n), `keep ${n} writes its own slot`);
    const credentials = (step) => step.filter((line) => /^ {10}(?:api-key|subscription-token|fallback-token|fallback-ready): /.test(line)).map((line) => line.trim());
    assert.deepEqual(credentials(key), ["api-key: ${{ secrets.PR_UNBLOCK_CLAUDE_API_KEY }}"], `key leg ${n}`);
    assert.deepEqual(credentials(sub), ["subscription-token: ${{ secrets.PR_UNBLOCK_CLAUDE_CODE_OAUTH_TOKEN }}", "fallback-ready: ${{ steps.sub.outputs.fallback-ready }}"], `subscription leg ${n}`);
    assert.deepEqual(credentials(fb), ["fallback-token: ${{ secrets.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN }}"], `fallback leg ${n}`);
    for (const leg of [key, sub, fb]) {
      const id = field(leg, "id");
      const record = steps.find((step) => /report-lane-outcome@/.test(field(step, "uses") ?? "") && gateOf(step) === `always() && steps.${id}.outcome != 'skipped'`);
      assert.ok(record, `${id} has a lane record`);
      assert.ok(record.some((line) => line === "          lane-id: adjudicate-feedback"), `${id} record lane-id`);
    }
  }
  const credentialLines = /^ {10}(?:api-key|subscription-token|fallback-token|fallback-ready): .*\n/gm;
  const withOf = (step) => step.slice(step.indexOf("        with:")).join("\n");
  for (const judge of judges.slice(1)) {
    assert.equal(withOf(judge).replace(credentialLines, ""), withOf(judges[0]).replace(credentialLines, ""), "every slot's model call has the same inputs and grants");
  }
  assert.match(withOf(judges[0]), /\n {10}allowed-tools: Read\(\.\/adjudicate\/\*\*\)\n/, "Read is allowed in the slot alone");
  assert.match(withOf(judges[0]), /\n {10}tools: Read\n/, "the judge's one tool is Read");
  const denied = withOf(judges[0]).match(/\n {10}disallowed-tools: \|\n((?: {12}.*\n)+)/)?.[1].trim().split(/\n\s*/) ?? [];
  for (const rule of ["Read(./.base/**)", "Read(/${{ runner.temp }}/**)", "Glob", "Grep", "mcp__*", "Bash", "WebFetch"]) {
    assert.ok(denied.includes(rule), `the judge denies ${rule}`);
  }
});

test("pr-unblock-<activity>.yml: apply-feedback-patch runs only on a written patch with replies from the leg that answered, not after a skip or an empty patch", () => {
  const { gate } = jobGate(unblockOf("apply-feedback-patch"), "apply-feedback-patch");
  const runs = (subResult, sub, first, replies = "1", fbResult = "skipped", fb = "") =>
    evaluate(gate, {
      "needs.address-feedback-fallback.result": fbResult,
      "needs.address-feedback-subscription.result": subResult,
      "needs.address-feedback-fallback.outputs.scan-patch-state": fb,
      "needs.address-feedback-subscription.outputs.scan-patch-state": sub,
      "needs.address-feedback.outputs.scan-patch-state": first,
      "needs.address-feedback-fallback.outputs.feedback-attempt": fbResult === "skipped" ? "" : replies,
      "needs.address-feedback-subscription.outputs.feedback-attempt": fbResult === "skipped" && subResult !== "skipped" ? replies : "",
      "needs.address-feedback.outputs.feedback-attempt": fbResult === "skipped" && subResult === "skipped" ? replies : "",
    });
  assert.equal(runs("skipped", "", "written"), true, "the key call's patch, its subscription call skipped");
  assert.equal(runs("success", "written", ""), true, "the subscription call's patch after a handoff");
  assert.equal(runs("success", "", "written"), false, "the key call's patch is not taken once the subscription call ran");
  assert.equal(runs("success", "", "", "1", "success", "written"), true, "the fallback call's patch after a second handoff");
  assert.equal(runs("success", "written", "", "1", "success", ""), false, "the subscription call's patch is not taken once the fallback call ran");
  assert.equal(runs("skipped", "", "written", ""), false, "a patch with no replies");
  assert.equal(runs("skipped", "", "empty"), false);
  assert.equal(runs("skipped", "", ""), false);
});

const DEPENDENCY_JOBS = [
  "review-dependency-select",
  "review-dependency-not-run",
  "review-dependency",
  "review-dependency-handoff",
  "review-dependency-subscription",
  "review-dependency-subscription-handoff",
  "review-dependency-fallback",
  "apply-dependency-patch",
  "apply-dependency-verdict",
];

// A job whose needs include a skipped job is skipped unless its if: uses always() or !cancelled().
// https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#jobsjob_idneeds
test("pr-unblock-<activity>.yml: every review-dependency job after a model call starts its if: with !cancelled()", () => {
  const after = DEPENDENCY_JOBS.filter((job) => jobGate(unblockOf(job), job).needs.some((need) => need === "review-dependency" || need === "review-dependency-subscription" || need === "review-dependency-fallback"));
  assert.deepEqual(after, ["review-dependency-handoff", "review-dependency-subscription", "review-dependency-subscription-handoff", "review-dependency-fallback", "apply-dependency-patch", "apply-dependency-verdict"]);
  for (const job of [...after, "review-dependency", "review-dependency-not-run"]) {
    assert.match(jobGate(unblockOf(job), job).gate, /^\$\{\{ !cancelled\(\) && /, job);
  }
});

test("pr-unblock-<activity>.yml: apply-dependency-verdict runs exactly when the select job proceeded, whatever a model call reports", () => {
  const { gate, needs } = jobGate(unblockOf("apply-dependency-verdict"), "apply-dependency-verdict");
  assert.deepEqual(needs, ["review-dependency-select", "review-dependency", "review-dependency-subscription", "review-dependency-fallback", "apply-dependency-patch"]);
  for (const [proceed, runs] of [["true", true], ["false", false], ["", false]]) {
    assert.equal(evaluate(gate, { "needs.review-dependency-select.outputs.proceed": proceed }), runs, JSON.stringify(proceed));
  }
});

test("pr-unblock-<activity>.yml: review-dependency-not-run posts only when the select job decided not to proceed on a head it read", () => {
  const { gate, needs } = jobGate(unblockOf("review-dependency-not-run"), "review-dependency-not-run");
  assert.deepEqual(needs, ["review-dependency-select"]);
  const runs = (proceed, head) =>
    evaluate(gate, {
      "needs.review-dependency-select.outputs.proceed": proceed,
      "needs.review-dependency-select.outputs.head-sha": head,
    });
  assert.equal(runs("false", "a".repeat(40)), true);
  assert.equal(runs("true", "a".repeat(40)), false);
  assert.equal(runs("", ""), false, "a kill-switch stop reads no head");
  assert.equal(runs("false", ""), false);
});

test("pr-unblock-<activity>.yml: apply-dependency-patch runs only on a written patch beside a fix verdict from the leg that answered", () => {
  const { gate } = jobGate(unblockOf("apply-dependency-patch"), "apply-dependency-patch");
  const runs = (subResult, sub, first, fbResult = "skipped", fb = []) =>
    evaluate(gate, {
      "needs.review-dependency-fallback.result": fbResult,
      "needs.review-dependency-fallback.outputs.scan-patch-state": fb[0] ?? "",
      "needs.review-dependency-fallback.outputs.dependency-verdict": fb[1] ?? "",
      "needs.review-dependency-subscription.result": subResult,
      "needs.review-dependency-subscription.outputs.scan-patch-state": sub[0] ?? "",
      "needs.review-dependency-subscription.outputs.dependency-verdict": sub[1] ?? "",
      "needs.review-dependency.outputs.scan-patch-state": first[0] ?? "",
      "needs.review-dependency.outputs.dependency-verdict": first[1] ?? "",
    });
  assert.equal(runs("skipped", [], ["written", "fix"]), true, "the key call's fix, its subscription call skipped");
  assert.equal(runs("success", ["written", "fix"], []), true, "the subscription call's fix after a handoff");
  assert.equal(runs("success", [], ["written", "fix"]), false, "the key call's fix is not taken once the subscription call ran");
  assert.equal(runs("success", ["written", ""], ["written", "fix"]), false, "one leg's patch never pairs with the other's verdict");
  assert.equal(runs("success", [], [], "success", ["written", "fix"]), true, "the fallback call's fix after a second handoff");
  assert.equal(runs("success", ["written", "fix"], [], "success", []), false, "the subscription call's fix is not taken once the fallback call ran");
  for (const verdict of ["merge", "close", "escalate", ""]) assert.equal(runs("skipped", [], ["written", verdict]), false, verdict);
  assert.equal(runs("skipped", [], ["empty", "fix"]), false);
  assert.equal(runs("skipped", [], ["", "fix"]), false);
});

const CONFLICT_JOBS = [
  "resolve-conflicts-select",
  "resolve-conflicts-not-run",
  "resolve-conflicts",
  "resolve-conflicts-handoff",
  "resolve-conflicts-subscription",
  "resolve-conflicts-subscription-handoff",
  "resolve-conflicts-fallback",
  "apply-conflict-patch",
  "report-stop-status",
];

// A job whose needs include a skipped job is skipped unless its if: uses always() or !cancelled().
// https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#jobsjob_idneeds
test("pr-unblock-<activity>.yml: every resolve-conflicts job after the select job starts its if: with !cancelled()", () => {
  for (const job of CONFLICT_JOBS.slice(1)) {
    assert.match(jobGate("pr-unblock-resolve-conflicts.yml", job).gate, /^\$\{\{ !cancelled\(\) && /, job);
  }
  assert.deepEqual(jobGate(unblockOf("apply-conflict-patch"), "apply-conflict-patch").needs, ["resolve-conflicts-select", "resolve-conflicts", "resolve-conflicts-subscription", "resolve-conflicts-fallback"]);
});

test("pr-unblock-<activity>.yml: apply-conflict-patch runs on a clean merge or a conflicted one with the answering leg's patch, whatever else a model call reports", () => {
  const { gate } = jobGate(unblockOf("apply-conflict-patch"), "apply-conflict-patch");
  const runs = (state, proceed, subResult = "skipped", sub = "", first = "", fbResult = "skipped", fb = "") =>
    evaluate(gate, {
      "needs.resolve-conflicts-select.outputs.merge-state": state,
      "needs.resolve-conflicts-select.outputs.proceed": proceed,
      "needs.resolve-conflicts-fallback.result": fbResult,
      "needs.resolve-conflicts-fallback.outputs.scan-patch-state": fb,
      "needs.resolve-conflicts-subscription.result": subResult,
      "needs.resolve-conflicts-subscription.outputs.scan-patch-state": sub,
      "needs.resolve-conflicts.outputs.scan-patch-state": first,
    });
  assert.equal(runs("clean", "false"), true);
  assert.equal(runs("conflicted", "true", "skipped", "", "written"), true);
  assert.equal(runs("conflicted", "true", "skipped", "", "empty"), true);
  assert.equal(runs("conflicted", "true", "success", "written"), true);
  assert.equal(runs("conflicted", "true", "success", "", "written"), false);
  assert.equal(runs("conflicted", "true", "success", "", "", "success", "written"), true, "the fallback call's patch");
  assert.equal(runs("conflicted", "true", "success", "written", "", "success", ""), false, "not the subscription call's once the fallback call ran");
  assert.equal(runs("escalate", "false", "skipped", "", "written"), false);
  assert.equal(runs("", "", "skipped", "", "written"), false, "a kill-switch stop");
  assert.equal(runs("conflicted", "true", "skipped", "", "garbage"), false);
});

test("pr-unblock-<activity>.yml: report-stop-status posts on the commit the activity's push job pushed, else its select head", () => {
  const all = [
    ["apply-conflict-patch", "resolve-conflicts-select"],
    ["apply-feedback-patch", "address-feedback-select"],
    ["apply-dependency-patch", "review-dependency-select"],
    ["apply-dependency-pin", "review-dependency-select"],
    ["apply-dependency-relock", "review-dependency-select"],
    ["apply-cdn-pins-sync", "review-dependency-select"],
    [null, "fix-ci-context"],
    [null, "sync-shared-copies-select"],
    [null, "fix-test-scope-select"],
  ];
  for (const file of UNBLOCK_FILES) {
  const ids = workflowText(read(file)).ids;
  const activities = all.filter(([, select]) => ids.includes(select));
  assert.ok(activities.length > 0, file);
  const step = stepBlock(file, "report-stop-status", "Post the stop status");
  const at = step.indexOf("          HEAD_SHA: >-");
  assert.notEqual(at, -1, "the step folds HEAD_SHA");
  const end = step.findIndex((line, i) => i > at && !line.startsWith("            "));
  const expression = step
    .slice(at + 1, end)
    .map((line) => line.trim())
    .join(" ");
  const block = jobBlock(file, "report-stop-status");
  const needs = block.slice(block.indexOf("    needs:") + 1, block.findIndex((line) => /^ {4}if: /.test(line))).map((line) => line.replace(/^ {6}- /, ""));
  const blank = {};
  for (const [push, select] of activities) {
    blank[`needs.${select}.outputs.head-sha`] = "";
    if (push) {
      blank[`needs.${push}.outputs.pushed-commit`] = "";
      assert.ok(needs.includes(push), `report-stop-status needs ${push}`);
    }
  }
  for (const [push, select] of activities) {
    const selected = { ...blank, [`needs.${select}.outputs.head-sha`]: "before" };
    assert.equal(evaluate(expression, selected), "before", `${select} with no push`);
    if (push) {
      assert.equal(evaluate(expression, { ...selected, [`needs.${push}.outputs.pushed-commit`]: "pushed" }), "pushed", `${file}: ${push} over ${select}`);
    }
  }
  }
});

test("pr-unblock-<activity>.yml: the resolve-conflicts model calls run only when the select job found a conflicted merge", () => {
  const { gate, needs } = jobGate(unblockOf("resolve-conflicts"), "resolve-conflicts");
  assert.deepEqual(needs, ["resolve-conflicts-select"]);
  for (const [proceed, runs] of [["true", true], ["false", false], ["", false]]) {
    assert.equal(evaluate(gate, { "needs.resolve-conflicts-select.outputs.proceed": proceed, "vars.CLAUDE_API_KEYS_DISABLED": "" }), runs, JSON.stringify(proceed));
  }
});

const FIX_CI_JOBS = [
  "fix-ci-context",
  "fix-ci",
  "fix-ci-handoff",
  "fix-ci-subscription",
  "fix-ci-subscription-handoff",
  "fix-ci-fallback",
  "apply-patch",
  "fix-ci-rung-up",
  "fix-ci-rung-up-handoff",
  "fix-ci-rung-up-subscription",
  "fix-ci-rung-up-subscription-handoff",
  "fix-ci-rung-up-fallback",
  "apply-patch-rung-up",
  "fix-ci-unreported",
];
const FIX_CI_CALLS = ["fix-ci", "fix-ci-subscription", "fix-ci-fallback", "fix-ci-rung-up", "fix-ci-rung-up-subscription", "fix-ci-rung-up-fallback"];

// A job whose needs include a skipped job is skipped unless its if: uses always() or !cancelled().
// https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#jobsjob_idneeds
test("pr-unblock-<activity>.yml: every fix-ci job after a model call starts its if: with !cancelled()", () => {
  const after = FIX_CI_JOBS.filter((job) => jobGate(unblockOf(job), job).needs.some((need) => FIX_CI_CALLS.includes(need)));
  assert.deepEqual(after, [
    "fix-ci-handoff",
    "fix-ci-subscription",
    "fix-ci-subscription-handoff",
    "fix-ci-fallback",
    "apply-patch",
    "fix-ci-rung-up-handoff",
    "fix-ci-rung-up-subscription",
    "fix-ci-rung-up-subscription-handoff",
    "fix-ci-rung-up-fallback",
    "apply-patch-rung-up",
    "fix-ci-unreported",
  ]);
  for (const job of after) assert.match(jobGate(unblockOf(job), job).gate, /^\$\{\{ !cancelled\(\) && /, job);
});

test("pr-unblock-<activity>.yml: fix-ci's fallback calls and unreported post decide on base jobs alone, whatever a model call reports", () => {
  const forged = /needs\.fix-ci(?:-rung-up)?(?:-subscription|-fallback)?\.outputs\./;
  for (const job of [
    "fix-ci-handoff",
    "fix-ci-subscription",
    "fix-ci-subscription-handoff",
    "fix-ci-fallback",
    "fix-ci-rung-up-handoff",
    "fix-ci-rung-up-subscription",
    "fix-ci-rung-up-subscription-handoff",
    "fix-ci-rung-up-fallback",
    "fix-ci-unreported",
  ]) {
    assert.doesNotMatch(jobGate(unblockOf(job), job).gate, forged, job);
  }
  const sub = (posted, proceed = "true") =>
    evaluate(jobGate(unblockOf("fix-ci-subscription"), "fix-ci-subscription").gate, { "needs.fix-ci-context.outputs.proceed": proceed, "needs.fix-ci-handoff.outputs.posted": posted });
  assert.equal(sub("false"), true);
  assert.equal(sub("true"), false);
  assert.equal(sub("false", "false"), false);
  const rungUp = (result, posted) =>
    evaluate(jobGate(unblockOf("fix-ci-rung-up-subscription"), "fix-ci-rung-up-subscription").gate, {
      "needs.fix-ci-context.outputs.proceed": "true",
      "needs.fix-ci-rung-up.result": result,
      "needs.fix-ci-rung-up-handoff.outputs.posted": posted,
    });
  assert.equal(rungUp("success", "false"), true);
  assert.equal(rungUp("success", "true"), false);
  assert.equal(rungUp("skipped", ""), false, "no rung-up call, no rung-up fallback");
  for (const [proceed, runs] of [["true", true], ["false", false], ["", false]]) {
    assert.equal(evaluate(jobGate(unblockOf("fix-ci-unreported"), "fix-ci-unreported").gate, { "needs.fix-ci-context.outputs.proceed": proceed }), runs, JSON.stringify(proceed));
  }
});

test("pr-unblock-<activity>.yml: apply-patch runs on a written or empty patch, or a refused collection, from the leg that answered", () => {
  const { gate } = jobGate(unblockOf("apply-patch"), "apply-patch");
  const runs = (subResult, sub, first, fbResult = "skipped", fb = []) =>
    evaluate(gate, {
      "needs.fix-ci-fallback.result": fbResult,
      "needs.fix-ci-fallback.outputs.scan-patch-state": fb[0] ?? "",
      "needs.fix-ci-fallback.outputs.scan-collect-refused": fb[1] ?? "",
      "needs.fix-ci-subscription.result": subResult,
      "needs.fix-ci-subscription.outputs.scan-patch-state": sub[0] ?? "",
      "needs.fix-ci-subscription.outputs.scan-collect-refused": sub[1] ?? "",
      "needs.fix-ci.outputs.scan-patch-state": first[0] ?? "",
      "needs.fix-ci.outputs.scan-collect-refused": first[1] ?? "",
    });
  assert.equal(runs("skipped", [], ["written"]), true, "the key call's patch, its subscription call skipped");
  assert.equal(runs("skipped", [], ["empty"]), true, "an empty patch escalates");
  assert.equal(runs("success", ["written"], []), true, "the subscription call's patch after a handoff");
  assert.equal(runs("skipped", [], ["", "true"]), true, "a refused collection escalates");
  assert.equal(runs("success", ["", "true"], []), true, "the subscription call's refused collection");
  assert.equal(runs("success", [], ["written"]), false, "the key call's patch is not taken once the subscription call ran");
  assert.equal(runs("success", [], ["", "true"]), false, "nor its refusal");
  assert.equal(runs("success", [], [], "success", ["written"]), true, "the fallback call's patch after a second handoff");
  assert.equal(runs("success", ["written"], [], "success", []), false, "the subscription call's patch is not taken once the fallback call ran");
  assert.equal(runs("skipped", [], ["", ""]), false, "a call that left no patch and refused none");
});

function jobOutput(file, job, name) {
  const lines = jobBlock(file, job);
  const at = lines.findIndex((line) => line.startsWith(`      ${name}: `));
  assert.notEqual(at, -1, `${file}: job ${job} has output ${name}`);
  const value = lines[at].slice(`      ${name}: `.length);
  if (value !== ">-") return value;
  const end = lines.findIndex((line, i) => i > at && !line.startsWith("        "));
  return lines
    .slice(at + 1, end)
    .map((line) => line.trim())
    .join(" ");
}

test("pr-unblock-<activity>.yml: fix-ci-context hands a stale head to apply-base-merge only on a clean merge, else to the fixer as before", () => {
  const TIP = "b".repeat(40);
  const caller = jobBlock(unblockOf("fix-ci-context"), "fix-ci-context").join("\n");
  assert.match(caller, /^ {4}uses: \.\/\.github\/workflows\/pr-unblock-select\.yml\b/m);
  assert.match(caller, /^ {6}activity: fix-ci$/m);
  const outputs = (stale, state, proceed = "false", skip = "") => {
    const context = {
      "inputs.activity": "fix-ci",
      "steps.current.outputs.stale": "",
      "steps.context.outputs.stale-base-sha": stale,
      "steps.ci-prepare.outputs.merge-state": state,
      "steps.context.outputs.proceed": proceed,
      "steps.context.outputs.skip-reason": skip,
    };
    return Object.fromEntries(["proceed", "base-merge", "skip-reason"].map((name) => [name, evaluateSelectAction(actionOutput("select-pr-unblock-activity", name), context)]));
  };
  assert.deepEqual(outputs(TIP, "clean"), { proceed: "false", "base-merge": true, "skip-reason": "no-model-turn" }, "a clean merge: no model turn");
  for (const state of ["conflicted", "escalate", ""]) {
    assert.deepEqual(outputs(TIP, state), { proceed: "true", "base-merge": false, "skip-reason": "" }, `merge state ${JSON.stringify(state)}: the fixer runs`);
  }
  for (const [proceed, skip] of [["true", ""], ["false", "not-applicable"], ["false", "lane-stopped"], ["", ""]]) {
    assert.deepEqual(outputs("", "", proceed, skip), { proceed, "base-merge": false, "skip-reason": skip }, `no stale base: ${proceed}/${skip} as before`);
  }
  const pack = actionStepBlock("select-pr-unblock-activity", "Pack activity-specific outputs").join("\n");
  const baseShaLine = /^ {8}BASE_SHA: (.+)$/m.exec(pack)?.[1] ?? "";
  assert.equal(evaluate(baseShaLine, { "inputs.activity": "fix-ci", "steps.context.outputs.stale-base-sha": TIP, "steps.base-sha.outputs.sha": "" }), TIP);
  const uploadStep = actionStepBlock("select-pr-unblock-activity", "Upload the context");
  const uploadIf = ifAt(uploadStep, uploadStep.findIndex((line) => /^ {6}if: /.test(line)), 6);
  const upload = (stale, state, proceed) =>
    evaluate(uploadIf, {
      "inputs.activity": "fix-ci",
      "steps.context.outputs.stale-base-sha": stale,
      "steps.ci-prepare.outputs.merge-state": state,
      "steps.context.outputs.proceed": proceed,
      "steps.scan-ci.outputs.clean": "true",
    });
  assert.equal(upload("", "", "true"), true);
  assert.equal(upload("", "", "false"), false);
  assert.equal(upload(TIP, "conflicted", "false"), true, "the fallback round gets its context");
  assert.equal(upload(TIP, "clean", "false"), false);
});

test("pr-unblock-<activity>.yml: apply-base-merge pushes the clean merge through the merge-base row as a fix-ci commit, and only on base-merge", () => {
  const { gate, needs } = jobGate(unblockOf("apply-base-merge"), "apply-base-merge");
  assert.deepEqual(needs, ["fix-ci-context"]);
  for (const [value, runs] of [["true", true], ["false", false], ["", false]]) {
    assert.equal(evaluate(gate, { "needs.fix-ci-context.outputs.base-merge": value }), runs, JSON.stringify(value));
  }
  const block = jobBlock(unblockOf("apply-base-merge"), "apply-base-merge").join("\n");
  for (const line of ["activity: apply-patch", "patch-activity: fix-ci", "patch-prepare: merge-base", "patch-merge-state: clean"]) {
    assert.match(block, new RegExp(`^ {6}${line}$`, "m"), line);
  }
  assert.doesNotMatch(block, /^ {6}patch-state:/m, "no patch: a clean merge alone");
  assert.doesNotMatch(block, /secrets:/);
});

test("pr-unblock-<activity>.yml: address-feedback's and review-dependency's fallback calls start on base jobs alone, whatever a model call reports", () => {
  for (const [first, handoff, sub, select] of [
    ["address-feedback", "address-feedback-handoff", "address-feedback-subscription", "address-feedback-select"],
    ["review-dependency", "review-dependency-handoff", "review-dependency-subscription", "review-dependency-select"],
  ]) {
    const forged = new RegExp(`needs\\.${first}(?:-subscription)?\\.outputs\\.`);
    assert.doesNotMatch(jobGate(unblockOf(sub), sub).gate, forged, sub);
    const forgeries = [
      { "lane-class": "credit-stop", "credential-present": "true", "handed-off": "true" },
      { "lane-class": "", "credential-present": "false", "handed-off": "true" },
      { "lane-class": "", "credential-present": "true", "handed-off": "false" },
    ];
    for (const outputs of forgeries) {
      const context = (posted, proceed = "true") => ({
        ...Object.fromEntries(Object.entries(outputs).map(([name, value]) => [`needs.${first}.outputs.${name}`, value])),
        [`needs.${select}.outputs.proceed`]: proceed,
        [`needs.${handoff}.outputs.posted`]: posted,
      });
      const label = JSON.stringify(outputs);
      assert.equal(evaluate(jobGate(unblockOf(sub), sub).gate, context("true")), false, `${sub} after a posted check, ${label}`);
      assert.equal(evaluate(jobGate(unblockOf(sub), sub).gate, context("false")), true, `${sub} after no posted check, ${label}`);
      assert.equal(evaluate(jobGate(unblockOf(sub), sub).gate, context("false", "false")), false, `${sub} with no proceed, ${label}`);
    }
    assert.deepEqual(jobGate(unblockOf(sub), sub).needs, [select, first, handoff]);
    assert.doesNotMatch(jobGate(unblockOf(handoff), handoff).gate, forged, handoff);
    for (const [proceed, runs] of [["true", true], ["false", false], ["", false]]) {
      assert.equal(evaluate(jobGate(unblockOf(handoff), handoff).gate, { [`needs.${select}.outputs.proceed`]: proceed }), runs, `${handoff} ${JSON.stringify(proceed)}`);
    }
  }
});

function stepIf(file, name) {
  const step = stepsOf(read(file)).find((s) => s.name === name);
  assert.ok(step, `${file}: step ${name}`);
  const gate = ifOf(step.text, 8);
  assert.notEqual(gate, "", `${file}: step ${name} has an if:`);
  return gate;
}

function cronMinutes(file) {
  const text = readFileSync(new URL(`../../workflows/${file}`, import.meta.url), "utf8");
  const crons = [...text.matchAll(/^ {4}- cron: "([0-9,]+) \* \* \* \*"$/gm)];
  assert.equal(crons.length, 1, `${file}: one hourly cron line`);
  return crons[0][1].split(",").map(Number);
}

const DISPATCHER = "pr-unblock-dispatch.yml";

const ACTIVITY_FIRST_JOBS = [
  "resolve-conflicts-select",
  "sync-shared-copies-select",
  "fix-test-scope-select",
  "address-feedback-select",
  "fix-ci-context",
];

test("pr-unblock-<activity>.yml: a dispatcher on an older copy of its file reads no PR in any activity's first job", () => {
  const startsOf = (file) => {
    const text = read(file);
    const blocks = text.slice(text.indexOf("\njobs:\n")).split(/\n {2}(?=[a-z-]+:\n)/).slice(1);
    return blocks.filter((block) => !/^ {4}needs:/m.test(block)).map((block) => block.split(":")[0]);
  };
  assert.deepEqual(startsOf("pr-unblock-review-dependency.yml"), ["check-dispatcher-current"], "review-dependency keeps the separate job: its select job holds no actions: read for dispatcher-current.sh's run read");
  for (const job of ACTIVITY_FIRST_JOBS) assert.deepEqual(startsOf(unblockOf(job)), [job], `${job} is its file's only first job`);
  const current = workflowText(read("pr-unblock-review-dependency.yml")).job("check-dispatcher-current");
  assert.match(current, /^ {8}run: bash \.base\/\.github\/scripts\/pr-unblock\/dispatcher-current\.sh$/m);
  const wf = { job: (job) => workflowText(read(unblockOf(job))).job(job) };
  const dependency = jobGate(unblockOf("review-dependency-select"), "review-dependency-select");
  assert.deepEqual(dependency.needs, ["check-dispatcher-current"]);
  assert.match(dependency.gate, /needs\.check-dispatcher-current\.outputs\.stale != 'true'/);
  for (const job of ACTIVITY_FIRST_JOBS) {
    assert.match(wf.job(job), /^ {4}uses: \.\/\.github\/workflows\/pr-unblock-select\.yml\b/m, `${job} calls pr-unblock-select.yml`);
    assert.doesNotMatch(wf.job(job), /^ {6}check-dispatcher: false$/m, `${job} keeps dispatcher verification enabled`);
    assert.doesNotMatch(wf.job(job), /check-dispatcher-current/, `${job} reads no separate dispatcher job`);
    assert.match(wf.job(job), /^ {4}permissions:\n(?: {6}[a-z-]+: read\n)*? {6}actions: read\n/m, `${job} holds the actions: read the compare's run read needs`);
  }
  const selectWf = workflowText(read("pr-unblock-select.yml"));
  const selectSteps = selectWf.steps("select");
  const killIdx = selectSteps.findIndex((s) => s.name === "Check the kill switch");
  const runIdx = selectSteps.findIndex((s) => s.name === "Run activity selection");
  assert.ok(killIdx !== -1 && runIdx > killIdx, "pr-unblock-select.yml checks the kill switch before running selection");
  assert.equal(ifOf(selectSteps[runIdx].text, 8), "steps.kill.outputs.proceed == 'true'");
  const actionText = readAction("select-pr-unblock-activity");
  const actionSteps = actionText.split("\n    - name: ").slice(1).map((part) => ({
    name: part.split("\n", 1)[0],
    text: `    - name: ${part}`,
  }));
  const compare = actionSteps.findIndex((s) => s.name === "Compare the dispatcher file with the tip's");
  assert.equal(compare, 0, "pr-unblock-select action compares the dispatcher file first, before any PR read");
  assert.match(actionSteps[compare].text, /^ {6}run: bash \.base\/\.github\/scripts\/pr-unblock\/dispatcher-current\.sh$/m);
  const compareIf = ifOf(actionSteps[compare].text, 6);
  assert.equal(evaluate(compareIf, { "inputs.check-dispatcher": "true", "inputs.dispatcher-run-id": "" }), false, "a hand dispatch skips the compare");
  assert.equal(evaluate(compareIf, { "inputs.check-dispatcher": "true", "inputs.dispatcher-run-id": "123" }), true, "a dispatched run compares");
  assert.equal(evaluate(compareIf, { "inputs.check-dispatcher": "false", "inputs.dispatcher-run-id": "123" }), false, "review-dependency skips the in-job compare");
  for (const later of actionSteps.slice(1).filter((s) => s.name !== "Pack activity-specific outputs")) {
    const gate = ifOf(later.text, 6);
    assert.match(gate, /steps\./, `pr-unblock-select action: ${later.name} runs only on an earlier step's output`);
    assert.doesNotMatch(gate, /always\(\)|cancelled\(\)/, `pr-unblock-select action: ${later.name} does not run past a stopped step`);
  }
  assert.equal(evaluate(ifOf(actionSteps.find((s) => s.name === "Read the PR head").text, 6), { "steps.current.outputs.stale": "true", "inputs.activity": "resolve-conflicts" }), false, "a stale dispatcher skips the PR head read");
  assert.equal(evaluate(ifOf(actionSteps.find((s) => s.name === "Write the failing checks' context").text, 6), { "steps.current.outputs.stale": "true", "inputs.activity": "fix-ci" }), false, "a stale dispatcher skips fix-ci context");
});

test("pr-refine.yml: a dispatcher on an older copy of its file starts no plan step and no later job", () => {
  const file = "pr-refine.yml";
  const text = readFileSync(new URL(`../../workflows/${file}`, import.meta.url), "utf8");
  const blocks = text.slice(text.indexOf("\njobs:\n")).split(/\n {2}(?=[a-z-]+:\n)/).slice(1);
  const starts = blocks.filter((block) => !/^ {4}needs:/m.test(block)).map((block) => block.split(":")[0]);
  assert.deepEqual(starts, ["select-passes"], "every other job waits on a job");
  const select = blocks.find((block) => block.startsWith("select-passes:"));
  const compare = select.indexOf("        run: bash .base/.github/scripts/pr-unblock/dispatcher-current.sh\n");
  const planStart = select.indexOf("        id: start\n");
  assert.ok(compare !== -1 && planStart > compare, "the compare runs before the plan starts");
  assert.match(stepIf(file, "Note the start"), /steps\.current\.outputs\.stale != 'true'/);
  assert.equal(stepIf(file, "List the PR's changed files"), "steps.start.outcome == 'success'");
});

test("pr-unblock-dispatch.yml gates a hand run and every re-run, and no first push or scheduled attempt", () => {
  const gate = stepIf(DISPATCHER, "Check the trigger");
  const runs = (event, attempt, kill = "true") =>
    evaluate(gate, { "steps.kill.outputs.proceed": kill, "github.event_name": event, "github.run_attempt": attempt });
  assert.equal(runs("push", "1"), false);
  assert.equal(runs("schedule", "1"), false);
  assert.equal(runs("workflow_dispatch", "1"), true);
  assert.equal(runs("push", "2"), true);
  assert.equal(runs("schedule", "2"), true);
  assert.equal(runs("schedule", "1", "false"), false);
  const dispatches = (outcome, proceed = "", paced = "false", degraded = "false") =>
    evaluate(stepIf(DISPATCHER, "Dispatch pr-unblock for conflicting, review-tier Dependabot and failing lanes App PRs"), {
      "steps.kill.outputs.proceed": "true",
      "steps.upstream.outputs.degraded": degraded,
      "steps.gate.outcome": outcome,
      "steps.gate.outputs.proceed": proceed,
      "steps.pace.outputs.paced": paced,
    });
  assert.equal(dispatches("skipped"), true);
  assert.equal(dispatches("success", "true"), true);
  assert.equal(dispatches("success", "false"), false);
  assert.equal(dispatches("skipped", "", "true"), false);
  assert.equal(dispatches("skipped", "", ""), true, "a pacer that wrote nothing");
  assert.equal(dispatches("skipped", "", "false", "true"), false);
  assert.equal(dispatches("skipped", "", "false", ""), true, "an upstream check that wrote nothing");
});

test("pr-unblock-dispatch.yml installs the FAIL-cap reader only on a run that dispatches", () => {
  for (const name of ["Set up Python", "Install the pinned YAML reader"]) {
    const installs = (outcome, proceed = "", paced = "false") =>
      evaluate(stepIf(DISPATCHER, name), {
        "steps.kill.outputs.proceed": "true",
        "steps.upstream.outputs.degraded": "false",
        "steps.gate.outcome": outcome,
        "steps.gate.outputs.proceed": proceed,
        "steps.pace.outputs.paced": paced,
      });
    assert.equal(installs("skipped"), true, `${name}: a push or tick that dispatches`);
    assert.equal(installs("skipped", "", ""), true, `${name}: a pacer that wrote nothing`);
    assert.equal(installs("success", "true"), true, `${name}: a trusted hand run`);
    assert.equal(installs("skipped", "", "true"), false, `${name}: a paced tick`);
    assert.equal(installs("success", "false"), false, `${name}: a refused trigger`);
  }
});

test("pr-unblock-dispatch.yml ticks within 30 minutes after each lost-run reconciler tick, five after its 4 and 34", () => {
  const dispatcher = cronMinutes(DISPATCHER);
  assert.deepEqual(dispatcher, [9, 39], "the dispatcher keeps its 9 and 39 ticks");
  const reconciler = cronMinutes("maintenance-reconcile-lost-runs.yml");
  for (const minute of [4, 34]) {
    assert.ok(reconciler.includes(minute) && dispatcher.includes(minute + 5), `a dispatcher tick five minutes after the reconciler's minute ${minute}`);
  }
  for (const minute of reconciler) {
    const after = Math.min(...dispatcher.map((d) => (d - minute + 60) % 60 || 60));
    assert.ok(after <= 30, `the reconciler's minute ${minute} is followed by a dispatcher tick ${after} minutes later`);
  }
});

test("pr-unblock-dispatch.yml: only a push cancels the dispatcher run going; a tick or hand run waits", () => {
  const block = jobBlock(DISPATCHER, "dispatch");
  const at = block.findIndex((line) => line === "    concurrency:");
  assert.notEqual(at, -1, "the dispatch job sets concurrency");
  assert.equal(block[at + 1], "      group: pr-unblock-dispatch");
  const cancel = /^ {6}cancel-in-progress: (.+)$/.exec(block[at + 2]);
  assert.ok(cancel, "cancel-in-progress follows the group");
  const cancels = (event) => evaluate(cancel[1], { "github.event_name": event });
  assert.equal(cancels("push"), true);
  assert.equal(cancels("schedule"), false);
  assert.equal(cancels("workflow_dispatch"), false);
  const end = block.findIndex((line, i) => i > at && !line.startsWith("      "));
  const keys = block.slice(at + 1, end).map((line) => line.trim().split(":")[0]);
  assert.deepEqual(keys, ["group", "cancel-in-progress"], "the default single pending run");
});

const THIRD_HOPS = [
  ["pr-unblock-resolve-conflicts.yml", "resolve-conflicts"],
  ["pr-unblock-address-feedback.yml", "address-feedback"],
  ["pr-unblock-review-dependency.yml", "review-dependency"],
  ["pr-unblock-fix-ci.yml", "fix-ci"],
  ["pr-unblock-fix-ci.yml", "fix-ci-rung-up"],
  ["pr-refine.yml", "fix-docs"],
  ["work-resolve-issue.yml", "resolve-issue"],
];
test("every read-runner lane starts its fallback call only on its handoff jobs' reads, with the fallback token set", () => {
  for (const [file, first] of THIRD_HOPS) {
    const sub = `${first}-subscription`;
    const handoff = `${first}-handoff`;
    const evidence = `${sub}-handoff`;
    const fallback = `${first}-fallback`;
    const forged = new RegExp(`needs\\.${first}(?:-subscription|-fallback)?\\.outputs\\.`);
    const read = jobGate(file, evidence);
    assert.deepEqual(read.needs, [handoff, sub], evidence);
    const reads = (result, ready) =>
      evaluate(read.gate, { [`needs.${sub}.result`]: result, [`needs.${handoff}.outputs.fallback-ready`]: ready });
    assert.equal(reads("success", "true"), true, `${evidence} after the subscription call`);
    assert.equal(reads("success", "false"), false, `${evidence} with the fallback token empty`);
    assert.equal(reads("success", ""), false, `${evidence} when the presence read never ran`);
    assert.equal(reads("skipped", "true"), false, `${evidence} with no subscription call`);
    const third = jobGate(file, fallback);
    assert.doesNotMatch(third.gate, forged, fallback);
    const base =
      file === "work-resolve-issue.yml"
        ? {
            "github.event.issue_field.id": 48484079,
            "github.event.issue_field_value.option.id": 84879220,
            "needs.check-admission.outputs.proceed": "true",
            "needs.pick-slot.outputs.capped": "false",
          }
        : {};
    const starts = (handedOff, ready) =>
      evaluate(third.gate, { ...base, [`needs.${evidence}.outputs.handed-off`]: handedOff, [`needs.${handoff}.outputs.fallback-ready`]: ready });
    assert.equal(starts("true", "true"), true, fallback);
    assert.equal(starts("false", "true"), false, `${fallback} when the subscription call did not hand off`);
    assert.equal(starts("", "true"), false, `${fallback} after a failed read`);
    assert.equal(starts("true", "false"), false, `${fallback} with the fallback token empty`);
    if (file === "work-resolve-issue.yml") {
      assert.equal(
        evaluate(third.gate, { ...base, "needs.check-admission.outputs.proceed": "false", [`needs.${evidence}.outputs.handed-off`]: "true", [`needs.${handoff}.outputs.fallback-ready`]: "true" }),
        false,
        `${fallback} without admission`,
      );
    }
    const block = jobBlock(file, fallback).join("\n");
    assert.match(block, /\n {6}fallback: fallback\n/, fallback);
    assert.match(block, /\n {6}fallback-claude-code-oauth-token: \$\{\{ secrets\.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN \}\}\n/, fallback);
    assert.doesNotMatch(block, /claude-api-key|\n {6}claude-code-oauth-token:|\n {6}fallback-ready:/, `${fallback} holds the fallback token alone and is the last leg`);
    const subBlock = jobBlock(file, sub).join("\n");
    assert.match(subBlock, new RegExp(`\\n {6}fallback-ready: \\$\\{\\{ needs\\.${handoff}\\.outputs\\.fallback-ready \\}\\}\\n`), sub);
    assert.doesNotMatch(subBlock, /FALLBACK_CLAUDE_CODE_OAUTH_TOKEN/, sub);
    const handoffBlock = jobBlock(file, handoff).join("\n");
    if (UNBLOCK_FILES.includes(file)) {
      assert.match(handoffBlock, /\n {4}uses: \.\/\.github\/workflows\/pr-unblock-handoff\.yml\b/, handoff);
      assert.match(handoffBlock, /\n {6}fallback-claude-code-oauth-token: \$\{\{ secrets\.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN \}\}\n/, handoff);
      assert.doesNotMatch(handoffBlock.replace("secrets.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN", ""), /secrets\./, `${handoff} passes only the fallback token`);
      const reusable = jobBlock("pr-unblock-handoff.yml", "handoff").join("\n");
      assert.match(reusable, /\n {10}PRESENT: \$\{\{ secrets\.fallback-claude-code-oauth-token != '' \}\}\n/, handoff);
      assert.doesNotMatch(reusable.replace("secrets.fallback-claude-code-oauth-token != ''", ""), /secrets\./, `pr-unblock-handoff.yml reads only whether the token is set`);
    } else {
      assert.match(handoffBlock, /\n {10}PRESENT: \$\{\{ secrets\.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN != '' \}\}\n/, handoff);
      assert.doesNotMatch(handoffBlock.replace("secrets.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN != ''", ""), /secrets\./, `${handoff} reads only whether the token is set`);
    }
  }
});

test("pr-dispatch-feedback.yml: post-verify-notes reads the names write-verdict.mjs NAME allows, pass names included", () => {
  const step = jobBlock("pr-dispatch-feedback.yml", "post-verify-notes").join("\n").split("\n      - name: ").find((text) => text.startsWith("List the verdict"));
  assert.ok(step, "the listing step");
  const listFilter = /listed=\$\(jq -r '([^']+)' <<<"\$listing"\)/.exec(step)?.[1];
  const nameFilter = /names=\$\(jq -Rr '([^']+)' <<<"\$listed"\)/.exec(step)?.[1];
  assert.ok(listFilter && nameFilter, "the step's two filters");
  const sha = "a".repeat(40);
  const digest = "79b4cc554b80dca6";
  const taken = [
    `pr-verify-42-${sha}-fail`,
    `pr-verify-42-${sha}-fail-${digest}-i7.12`,
    `pr-verify-42-${sha}-pass`,
    `pr-verify-42-${sha}-pass-notes`,
    `pr-verify-42-${sha}-pass-${digest}`,
    `pr-verify-42-${sha}-pass-notes-${digest}`,
  ];
  const refused = [`pr-verify-42-${sha}-pass-i7`, `pr-verify-42-${sha}-pass-notes-${digest}-i7`, `pr-verify-42-${sha}-passed`, `pr-verify-42-${sha}-fail-i12.7`];
  const jq = (filter, input, ...args) => {
    const result = spawnSync("jq", [...args, filter], { input, encoding: "utf8" });
    assert.equal(result.status, 0, result.stderr);
    return result.stdout.split("\n").filter(Boolean);
  };
  const artifacts = JSON.stringify({ artifacts: [...taken, ...refused, "pr-verify-data", `pr-verify-42-${sha}-fail`.replace("fail", "skip")].map((name) => ({ name, expired: false })) });
  const listed = jq(listFilter, artifacts, "-r");
  assert.deepEqual(listed, [...taken, ...refused], "every verdict-shaped name is listed");
  assert.deepEqual(jq(nameFilter, `${listed.join("\n")}\n`, "-Rr"), taken, "and only NAME's are taken");
  for (const name of [...taken, ...refused]) {
    assert.equal(isVerdictName(name), taken.includes(name), name);
  }
});

test("pr-dispatch-feedback.yml: a newer completion at a head queues behind a pending one, never cancels it", () => {
  const text = readFileSync(new URL("../../workflows/pr-dispatch-feedback.yml", import.meta.url), "utf8");
  assert.doesNotMatch(text, /\nconcurrency:/, "no workflow-level group holds Post Verify Notes or Rerun CI Status behind an earlier run");
  const block = jobBlock("pr-dispatch-feedback.yml", "dispatch");
  const at = block.indexOf("    concurrency:");
  assert.notEqual(at, -1, "the dispatch job sets concurrency");
  const end = block.findIndex((line, i) => i > at && !line.startsWith("      "));
  const group = block.slice(at + 1, end).join("\n");
  assert.match(group, /^ {6}group: >-\n {8}pr-dispatch-feedback-\$\{\{ github\.event\.workflow_run\.path == '\.github\/workflows\/pr-verify\.yml'\n/);
  assert.match(group, /\|\| github\.event\.workflow_run\.head_sha \}\}$/m);
  assert.match(group, /^ {6}cancel-in-progress: false$/m);
  assert.match(group, /^ {6}queue: max$/m);
  for (const job of ["post-verify-notes", "rerun-ci-status"]) {
    assert.ok(!jobBlock("pr-dispatch-feedback.yml", job).includes("    concurrency:"), `${job} joins no group`);
  }
});

function stepBlock(file, job, name) {
  const block = jobBlock(file, job);
  const start = block.indexOf(`      - name: ${name}`);
  assert.notEqual(start, -1, `${file}: ${job} has a step ${name}`);
  const end = block.findIndex((line, i) => i > start && /^ {6}- name: /.test(line));
  return block.slice(start, end === -1 ? undefined : end);
}

function stepScript(step) {
  const at = step.findIndex((line) => line === "        run: |");
  assert.notEqual(at, -1, "the step has a run: | script");
  return step
    .slice(at + 1)
    .filter((line) => line.startsWith("          ") || line === "")
    .map((line) => line.slice(10))
    .join("\n");
}

const VERIFY_RUN = { none: "46196013228", fail: "46196579344" };

function verifyNotesSteps() {
  return jobBlock("pr-dispatch-feedback.yml", "post-verify-notes").join("\n").split("\n      - name: ").slice(1).map((text) => {
    const lines = `      - name: ${text}`.split("\n");
    const at = lines.findIndex((line) => /^ {8}if: /.test(line));
    return { name: lines[0].slice("      - name: ".length), lines, gate: at === -1 ? "" : ifAt(lines, at, 8).replace(/\s+# zizmor: .*$/, "") };
  });
}

function listVerdict(run, edit = (listing) => listing) {
  const step = verifyNotesSteps().find(({ name }) => name === "List the verdict");
  assert.ok(step, "post-verify-notes has a listing step");
  const dir = mkdtempSync(join(tmpdir(), "list-verdict-"));
  try {
    const fixture = join(dir, "listing.json");
    writeFileSync(fixture, JSON.stringify(edit(JSON.parse(readFileSync(new URL(`./fixtures/artifacts-${VERIFY_RUN[run]}-${run}.json`, import.meta.url), "utf8")))));
    writeFileSync(join(dir, "gh"), `#!/usr/bin/env bash\nexec cat ${JSON.stringify(fixture)}\n`, { mode: 0o755 });
    const output = join(dir, "output");
    writeFileSync(output, "");
    const result = spawnSync("bash", ["-e", "-c", stepScript(step.lines)], {
      cwd: dir,
      env: { PATH: `${dir}:${process.env.PATH}`, RUN_ID: VERIFY_RUN[run], GITHUB_REPOSITORY: "melodic-software/claude-code-plugins", GITHUB_OUTPUT: output },
      encoding: "utf8",
    });
    assert.equal(result.status, 0, result.stdout + result.stderr);
    return { stdout: result.stdout, outputs: Object.fromEntries([...readFileSync(output, "utf8").matchAll(/^([a-z-]+)=(.*)$/gm)].map((m) => [m[1], m[2]])) };
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("post-verify-notes stops after the checkout and its counted listing read on a pr-verify run that uploaded no verdict", () => {
  const { stdout, outputs } = listVerdict("none");
  assert.deepEqual(outputs, {}, "a run with no artifacts names no verdict");
  assert.match(stdout, /^::notice::run 46196013228 uploaded no verdict; nothing to post$/m);
  const steps = verifyNotesSteps();
  const at = steps.findIndex(({ name }) => name === "List the verdict");
  assert.deepEqual(steps.slice(0, at).map(({ name }) => name), ["Resolve main's tip", "Check out the default branch tip"], "only the checkout that holds the counted client comes first");
  const context = {
    "steps.list.outputs.name": "",
    "steps.list.outputs.reposted-head": "",
    "steps.kill.outputs.proceed": "",
    "steps.verdict.outputs.name": "",
    "steps.verdict.outputs.head": "",
    "steps.find.outcome": "skipped",
    "steps.find.outputs.record": "",
    "steps.find.outputs.job-id": "",
    "steps.scan-record.outputs.clean": "",
    "steps.record.outcome": "skipped",
    "steps.post.outputs.head-sha": "",
    "steps.post.outputs.pass-head-sha": "",
    "steps.deferred.outputs.suffix": "",
    "steps.scan-upload.outputs.clean": "",
    "github.event.workflow_run.conclusion": "success",
    "github.run_attempt": "2",
    "github.triggering_actor": "github-actions[bot]",
  };
  const ran = steps.slice(at + 1).filter(({ gate }) => gate === "" || evaluate(gate, context));
  assert.deepEqual(ran.map(({ name }) => name), ["Log the API budget at the end"], "standards, Node, the kill switch and its stop on a successful run all skip; the budget log still runs");
});

test("post-verify-notes names the head report-status re-posted an already-judged verdict on, from its marker, and lists no verdict", () => {
  const head = "69137e25841db0da5bdfe239fafe59d4f9de5866";
  const marked = (name, expired = false) => (listing) => ({ ...listing, total_count: 1, artifacts: [{ ...listing.artifacts[0], name, expired }] });
  const { stdout, outputs } = listVerdict("fail", marked(verifyStatusMarker(19861, head)));
  assert.deepEqual(outputs, { "reposted-pr": "19861", "reposted-head": head }, "the reader parses the name write-verdict.mjs verifyStatusMarker builds, the one report-status uploads");
  assert.match(stdout, /^::notice::run 46196579344 uploaded no verdict; nothing to post$/m);
  for (const [label, edit] of [
    ["an expired marker", marked(verifyStatusMarker(19861, head), true)],
    ["a short head", marked(verifyStatusMarker(19861, head.slice(1)))],
    ["a number with a leading zero", marked(verifyStatusMarker("019861", head))],
    ["a suffix", marked(`${verifyStatusMarker(19861, head)}-x`)],
  ]) {
    assert.deepEqual(listVerdict("fail", edit).outputs, {}, label);
  }
  const find = stepBlock("pr-dispatch-feedback.yml", "post-verify-notes", "Find the ci-status to re-run").join("\n");
  assert.match(find, /^ {10}PR_NUMBER: \$\{\{ steps\.verdict\.outputs\.pr \|\| steps\.list\.outputs\.reposted-pr \}\}$/m);
  assert.match(find, /^ {10}HEAD_SHA: \$\{\{ steps\.verdict\.outputs\.head \|\| steps\.list\.outputs\.reposted-head \}\}$/m);
});

test("post-verify-notes lists a FAIL a pr-verify run uploaded and downloads it by the listed id behind the kill switch", () => {
  const { outputs } = listVerdict("fail");
  assert.deepEqual(outputs, { name: "pr-verify-19861-69137e25841db0da5bdfe239fafe59d4f9de5866-fail-i19782", id: "15284181448" }, "the FAIL verdict, not its index artifacts");
  const steps = Object.fromEntries(verifyNotesSteps().map(({ name, gate }) => [name, gate]));
  const listed = { "steps.list.outputs.name": outputs.name, "steps.list.outputs.reposted-head": "" };
  for (const name of ["Download standards", "Set up Node", "Check the kill switch"]) {
    assert.equal(evaluate(steps[name], listed), true, name);
  }
  const stops = (proceed, conclusion, name = outputs.name) => evaluate(steps["Stop on the kill switch"], { "steps.list.outputs.name": name, "steps.kill.outputs.proceed": proceed, "github.event.workflow_run.conclusion": conclusion });
  assert.equal(stops("false", "success"), true, "the switch fails the run so the reconciler re-runs it");
  assert.equal(stops("", "success"), true, "an unreadable switch stops it too");
  assert.equal(stops("false", "failure"), false, "a pr-verify run its own kill switch stopped");
  assert.equal(stops("true", "success"), false);
  assert.equal(stops("", "success", ""), false, "a run with no verdict has nothing for the reconciler to apply");
  assert.equal(evaluate(steps["Download the verdict"], { ...listed, "steps.kill.outputs.proceed": "true" }), true);
  assert.equal(evaluate(steps["Download the verdict"], { ...listed, "steps.kill.outputs.proceed": "false" }), false);
});

test("post-verify-notes names a deferred verdict exactly as recoverDeferred reads it", () => {
  const script = stepScript(stepBlock("pr-dispatch-feedback.yml", "post-verify-notes", "Name the deferred verdict"));
  const upload = stepBlock("pr-dispatch-feedback.yml", "post-verify-notes", "Record the deferred verdict");
  const prefix = /^ {10}name: (.*)\$\{\{ steps\.deferred\.outputs\.suffix \}\}$/.exec(upload.find((line) => /^ {10}name: /.test(line)) ?? "")?.[1];
  assert.equal(prefix, "pr-feedback-deferred-", "the upload names the record by its suffix");
  const dir = mkdtempSync(join(tmpdir(), "deferred-name-"));
  try {
    for (const [fail, pass, verdict] of [["a".repeat(40), "", "fail"], ["", "b".repeat(40), "pass"]]) {
      const output = join(dir, `output-${verdict}`);
      writeFileSync(output, "");
      const run = spawnSync("bash", ["-e", "-c", script], { env: { PATH: process.env.PATH, FAIL_HEAD: fail, PASS_HEAD: pass, GITHUB_OUTPUT: output, RUNNER_TEMP: dir }, encoding: "utf8" });
      assert.equal(run.status, 0, run.stdout + run.stderr);
      const name = `${prefix}${/^suffix=(.*)$/m.exec(readFileSync(output, "utf8"))?.[1] ?? ""}`;
      const match = DEFERRED_RECORD.exec(name);
      assert.ok(match, name);
      assert.deepEqual([match[1], match[2]], [fail || pass, verdict]);
    }
    const bad = spawnSync("bash", ["-e", "-c", script], { env: { PATH: process.env.PATH, FAIL_HEAD: "x", PASS_HEAD: "", GITHUB_OUTPUT: join(dir, "bad"), RUNNER_TEMP: dir }, encoding: "utf8" });
    assert.notEqual(bad.status, 0);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

for (const [job, written] of [
  ["resolve-conflicts-select", "\ndefault-base=true\n"],
  ["address-feedback-select", "\n"],
  ["review-dependency-select", "\n"],
]) test(`pr-unblock-<activity>.yml: ${job} stops on a head outside this repository, before any sha output`, () => {
  const script = headRun(job);
  const repo = "melodic-software/claude-code-plugins";
  const sha = "a".repeat(40);
  const dir = mkdtempSync(join(tmpdir(), "pr-head-"));
  try {
    writeFileSync(join(dir, "gh"), '#!/usr/bin/env bash\nexec jq -r "$4 | . // \\"\\"" "$PR_PAYLOAD"\n', { mode: 0o755 });
    placeReader(dir);
    const read = (name, headRepo) => {
      const payload = join(dir, `${name}.json`);
      const output = join(dir, `${name}.output`);
      writeFileSync(payload, JSON.stringify({ head: { sha, repo: headRepo }, base: { ref: "main" } }));
      writeFileSync(output, "");
      const run = spawnSync("bash", ["-e", "-c", script], {
        cwd: dir,
        env: { PATH: `${dir}:${process.env.PATH}`, PR_PAYLOAD: payload, PR_NUMBER: "7", DEFAULT_BRANCH: "main", GITHUB_REPOSITORY: repo, GITHUB_OUTPUT: output, PULL_FILE: join(dir, `${name}.pull.json`) },
        encoding: "utf8",
      });
      return { status: run.status, stdout: run.stdout, written: readFileSync(output, "utf8") };
    };
    const own = read("own", { full_name: repo });
    assert.equal(own.status, 0, own.stdout);
    assert.equal(own.written, `sha=${sha}${written}`);
    if (job === "address-feedback-select") {
      assert.deepEqual(JSON.parse(readFileSync(join(dir, "own.pull.json"), "utf8")), { head: { sha, repo: { full_name: repo } }, base: { ref: "main" } });
    }
    for (const [name, headRepo] of [["fork", { full_name: "fork/claude-code-plugins" }], ["deleted-fork", null]]) {
      const refused = read(name, headRepo);
      assert.equal(refused.status, 1, name);
      assert.match(refused.stdout, /^::error::the PR's head is not in this repository$/m, name);
      assert.equal(refused.written, "", `${name} writes no output`);
    }
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("pr-unblock-<activity>.yml: address-feedback-select hands the head step's PR read to the select step", () => {
  const file = (step) => /^ {8}PULL_FILE: (.+)$/m.exec(actionStepBlock("select-pr-unblock-activity", step).join("\n"))?.[1];
  assert.match(file("Read the PR head") ?? "", /^\$\{\{ runner\.temp \}\}\/pr-head\.json$/);
  assert.equal(file("Select the review threads"), file("Read the PR head"));
  assert.match(HEAD_SCRIPT, /^ {4}printf '%s\\n' "\$pr_fields" >"\$PULL_FILE"$/m);
});

const HEAD_SCRIPT = readFileSync(new URL("./check-pr-head.sh", import.meta.url), "utf8");

function headRun(job) {
  const activity = job.replace(/-select$/, "");
  const caller = jobBlock(unblockOf(job), job).join("\n");
  assert.match(caller, /^ {4}uses: \.\/\.github\/workflows\/pr-unblock-select\.yml\b/m, `${job} calls pr-unblock-select.yml`);
  assert.match(caller, new RegExp(`^ {6}activity: ${activity}$`, "m"), `${job} passes activity ${activity}`);
  const headStep = actionStepBlock("select-pr-unblock-activity", "Read the PR head");
  assert.ok(headStep.includes('      run: bash .base/.github/scripts/pr-unblock/check-pr-head.sh "$ACTIVITY"'), `pr-unblock-select reads its head with check-pr-head.sh "$ACTIVITY"`);
  assert.ok(headStep.includes("        ACTIVITY: ${{ inputs.activity }}"), "pr-unblock-select passes inputs.activity as ACTIVITY");
  return `bash .base/.github/scripts/pr-unblock/check-pr-head.sh ${activity}`;
}

function placeReader(dir) {
  const target = join(dir, ".base/.github/scripts/pr-unblock");
  mkdirSync(target, { recursive: true });
  for (const name of ["read-pr-head.bash", "check-pr-head.sh"]) copyFileSync(new URL(`./${name}`, import.meta.url), join(target, name));
}

for (const job of ["resolve-conflicts-select", "sync-shared-copies-select", "address-feedback-select", "review-dependency-select", "fix-test-scope-select"]) {
  test(`pr-unblock-<activity>.yml: ${job} reads the PR head through the shared helper from the default branch checkout`, () => {
    const activity = headRun(job).split(" ").at(-1);
    const branch = new RegExp(`^ {2}${activity}\\)\\n([\\s\\S]*?)^ {4};;$`, "m").exec(HEAD_SCRIPT)?.[1] ?? "";
    assert.match(branch, /^ {4}read_pr_fields "\$PR_NUMBER" '[^']+' \|\| exit 1$/m, `${activity} reads through read_pr_fields`);
    assert.match(HEAD_SCRIPT, /^\. \.base\/\.github\/scripts\/pr-unblock\/read-pr-head\.bash$/m);
    assert.doesNotMatch(HEAD_SCRIPT, /^ *\{ read .*< <\(gh api/m);
  });
}

test("pr-unblock-<activity>.yml: resolve-conflicts-select classifies a failed PR read and retries only a transient one", () => {
  const script = headRun("resolve-conflicts-select");
  const repo = "melodic-software/claude-code-plugins";
  const sha = "a".repeat(40);
  const dir = mkdtempSync(join(tmpdir(), "pr-read-"));
  try {
    writeFileSync(
      join(dir, "gh"),
      `#!/usr/bin/env bash
n=$(( $(cat "$STUB_DIR/calls" 2>/dev/null || echo 0) + 1 ))
echo "$n" >"$STUB_DIR/calls"
spec=$(sed -n "\${n}p" "$STUB_DIR/script")
case $spec in
  ok) printf '%s\\n' "${sha}" main "${repo}" ;;
  empty) ;;
  *) printf '%s\\n' "\${spec#fail:}" >&2; exit 1 ;;
esac
`,
      { mode: 0o755 },
    );
    writeFileSync(join(dir, "sleep"), '#!/usr/bin/env bash\necho "$1" >>"$STUB_DIR/sleeps"\n', { mode: 0o755 });
    placeReader(dir);
    const read = (specs) => {
      for (const file of ["calls", "sleeps", "output"]) writeFileSync(join(dir, file), "");
      writeFileSync(join(dir, "script"), specs.join("\n") + "\n");
      const run = spawnSync("bash", ["-e", "-c", script], {
        cwd: dir,
        env: { PATH: `${dir}:${process.env.PATH}`, STUB_DIR: dir, PR_NUMBER: "7", DEFAULT_BRANCH: "main", GITHUB_REPOSITORY: repo, GITHUB_OUTPUT: join(dir, "output"), TMPDIR: dir },
        encoding: "utf8",
      });
      const lines = (file) => readFileSync(join(dir, file), "utf8").split("\n").filter(Boolean);
      return { status: run.status, stdout: run.stdout, calls: lines("calls").length ? Number(lines("calls")[0]) : 0, sleeps: lines("sleeps"), written: readFileSync(join(dir, "output"), "utf8") };
    };

    for (const text of ["HTTP 502: Bad Gateway", "unexpected end of JSON input", "invalid character 'b' looking for beginning of value", "error connecting to api.github.com"]) {
      const run = read([`fail:${text}`, "ok"]);
      assert.equal(run.status, 0, `${text}: ${run.stdout}`);
      assert.equal(run.calls, 2, text);
      assert.equal(run.sleeps.length, 1, text);
      assert.ok(/^(?:[0-9]|10)$/.test(run.sleeps[0]), `${text}: waited ${run.sleeps[0]}`);
      assert.match(run.stdout, /^::warning::reading #7 failed \(transient\): /m, text);
      assert.equal(run.written, `sha=${sha}\ndefault-base=true\n`, text);
    }

    const twice = read(["fail:HTTP 503: unavailable", "fail:HTTP 503: unavailable", "ok"]);
    assert.equal(twice.status, 1);
    assert.equal(twice.calls, 2, "a transient failure is read once more, not twice");
    assert.match(twice.stdout, /^::error::the PR could not be read \(transient\): HTTP 503: unavailable$/m);
    assert.equal(twice.written, "");

    const other = read(["fail:gh: Not Found (HTTP 404)\r::error::forged%", "ok"]);
    assert.equal(other.status, 1);
    assert.equal(other.calls, 1);
    assert.deepEqual(other.sleeps, []);
    assert.match(other.stdout, /^::error::the PR could not be read \(other\): gh: Not Found \(HTTP 404\) ::error::forged%25$/m);
    assert.doesNotMatch(other.stdout, /names no head SHA/);

    for (const text of ["gh: API rate limit exceeded for installation (HTTP 403)", "gh: secondary rate limit (HTTP 403)", "gh: too many requests (HTTP 429)", "'gh api x' was not sent: GitHub's core API rate limit holds until 2026-11-04T05:00:00Z"]) {
      const limited = read([`fail:${text}`, "ok"]);
      assert.equal(limited.status, 1, text);
      assert.equal(limited.calls, 1, `${text}: a rate limit is never read again`);
      assert.deepEqual(limited.sleeps, [], text);
      assert.match(limited.stdout, /^::error::the PR could not be read \(rate-limit\): /m, text);
    }

    const bare = read(["fail:"]);
    assert.equal(bare.status, 1);
    assert.match(bare.stdout, /^::error::the PR could not be read \(other\): no error text$/m);

    const empty = read(["empty"]);
    assert.equal(empty.status, 1);
    assert.equal(empty.calls, 1);
    assert.match(empty.stdout, /^::error::the PR names no head SHA$/m);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

for (const [activity, select] of [
  ["resolve-conflicts", "resolve-conflicts-select"],
  ["address-feedback", "address-feedback-select"],
  ["review-dependency", "review-dependency-select"],
  ["fix-ci", "fix-ci-context"],
]) test(`pr-unblock-<activity>.yml: ${activity}-not-run posts nothing with no head-sha output`, () => {
  const { gate } = jobGate(unblockOf(`${activity}-not-run`), `${activity}-not-run`);
  for (const proceed of ["", "false"]) {
    assert.equal(
      evaluate(gate, {
        "inputs.activity": activity,
        [`needs.${select}.outputs.proceed`]: proceed,
        [`needs.${select}.outputs.skip-reason`]: "",
        [`needs.${select}.outputs.head-sha`]: "",
      }),
      false,
      proceed,
    );
  }
});

const refineLines = () => jobBlock(DISPATCHER, "refine").filter((line) => !/^\s*#/.test(line));

test("pr-unblock-dispatch.yml starts the refine job on a ready same-repository PR's event into main from a person or the lanes App, and the listing job never on one", () => {
  const text = readFileSync(new URL(`../../workflows/${DISPATCHER}`, import.meta.url), "utf8");
  assert.match(text, /\n {2}pull_request_target: # zizmor: ignore\[dangerous-triggers\]\n {4}types: \[opened, reopened, ready_for_review, synchronize\]\n {4}branches: \[main\]\n/);
  const refine = (event, draft = false, head = "o/r", sender = { type: "User", id: 4242 }) =>
    evaluate(jobGate(DISPATCHER, "refine").gate, {
      "github.event_name": event,
      "github.event.pull_request.draft": draft,
      "github.event.pull_request.head.repo.full_name": head,
      "github.repository": "o/r",
      "github.event.sender.type": sender.type,
      "github.event.sender.id": sender.id,
      "vars.AUTOMATION_LANES_APP_SENDER_ID": "1",
    });
  assert.equal(refine("pull_request_target"), true);
  assert.equal(refine("pull_request_target", false, "o/r", { type: "Bot", id: 1 }), true, "the lanes App");
  assert.equal(refine("pull_request_target", false, "o/r", { type: "Bot", id: 337859524 }), false, "another bot, which the script would refuse");
  assert.equal(refine("pull_request_target", true), false, "a draft");
  assert.equal(refine("pull_request_target", false, "fork/r"), false, "a fork PR");
  assert.equal(refine("push"), false);
  const listing = (event) => evaluate(jobGate(DISPATCHER, "dispatch").gate, { "github.ref": "refs/heads/main", "github.event_name": event });
  assert.equal(listing("pull_request_target"), false);
  for (const event of ["push", "schedule", "workflow_dispatch"]) {
    assert.equal(listing(event), true, event);
  }
});

test("refine invariant 1: it checks out only the commit its workflow file ran from, never the PR head", () => {
  const lines = refineLines();
  const checkouts = lines.filter((line) => /^ {8}uses: actions\/checkout@/.test(line)).length;
  assert.equal(checkouts, 1, "one checkout");
  const refs = lines.filter((line) => /^\s+ref: /.test(line)).map((line) => line.trim());
  assert.deepEqual(refs, ["ref: ${{ github.workflow_sha }}"], "every ref: is the workflow commit");
  assert.ok(!lines.some((line) => /^\s+repository: /.test(line)), "no checkout of another repository");
  const body = lines.join("\n");
  assert.doesNotMatch(body, /github\.head_ref|pull_request\.head\.(?:sha|ref)|merge_commit_sha|refs\/pull\//, "no head ref or SHA");
  assert.match(body, /\n {10}persist-credentials: false\n/);
  const runs = {};
  let step = "";
  for (let at = 0; at < lines.length; at += 1) {
    step = /^ {6}- name: (.*)$/.exec(lines[at])?.[1] ?? step;
    const inline = /^ {8}run: (.*)$/.exec(lines[at]);
    if (!inline) continue;
    const script = inline[1] === "|" ? [] : [inline[1]];
    for (const line of lines.slice(at + 1)) {
      if (line !== "" && !line.startsWith("          ")) break;
      script.push(line.slice(10));
    }
    runs[step] = script.join("\n").trimEnd();
  }
  assert.deepEqual(runs, {
    "Install resolve-config's dependencies": "npm ci --ignore-scripts --omit=dev --prefix .base/.github/actions/resolve-config",
    "Dispatch pr-refine for this PR": "node .base/.github/scripts/pr-unblock/refine-event-dispatch.mjs",
    "Name the dispatched-run record": [
      'RUN_ID=$(head -n 1 "$RUN_IDS_FILE" 2>/dev/null) || RUN_ID=""',
      'if [ -z "$RUN_ID" ]; then',
      '  echo "no run dispatched"',
      "  exit 0",
      "fi",
      'if [[ ! "$RUN_ID" =~ ^[1-9][0-9]{0,14}$ || ! "$WORKFLOW_SHA" =~ ^[0-9a-f]{40}$ ]]; then',
      '  echo "::error::the run id or the workflow commit is malformed"',
      "  exit 1",
      "fi",
      `printf '{"dispatcher_run_id":%s,"workflow_sha":"%s","run_id":%s}\\n' "$GITHUB_RUN_ID" "$WORKFLOW_SHA" "$RUN_ID" \\`,
      '  >"$RUNNER_TEMP/pr-unblock-target-dispatched.json"',
      'echo "name=pr-unblock-target-dispatched-$WORKFLOW_SHA-$RUN_ID" >>"$GITHUB_OUTPUT"',
    ].join("\n"),
    "Name the second dispatched-run record": [
      'if [ -n "$(sed -n 3p "$RUN_IDS_FILE" 2>/dev/null)" ]; then',
      '  echo "::error::more runs were dispatched than the record slots hold"',
      "  exit 1",
      "fi",
      'RUN_ID=$(sed -n 2p "$RUN_IDS_FILE" 2>/dev/null) || RUN_ID=""',
      'if [ -z "$RUN_ID" ]; then',
      '  echo "no second run dispatched"',
      "  exit 0",
      "fi",
      'if [[ ! "$RUN_ID" =~ ^[1-9][0-9]{0,14}$ || ! "$WORKFLOW_SHA" =~ ^[0-9a-f]{40}$ ]]; then',
      '  echo "::error::the run id or the workflow commit is malformed"',
      "  exit 1",
      "fi",
      `printf '{"dispatcher_run_id":%s,"workflow_sha":"%s","run_id":%s}\\n' "$GITHUB_RUN_ID" "$WORKFLOW_SHA" "$RUN_ID" \\`,
      '  >"$RUNNER_TEMP/pr-unblock-target-dispatched-2.json"',
      'echo "name=pr-unblock-target-dispatched-$WORKFLOW_SHA-$RUN_ID" >>"$GITHUB_OUTPUT"',
    ].join("\n"),
  });
});

const EVENT_READ = /GITHUB_EVENT_PATH|GITHUB_HEAD_REF|GITHUB_REF_NAME/g;

function mainBody(source) {
  const start = source.search(/^export (?:async )?function main\(/m);
  if (start === -1) return null;
  const rest = source.slice(start + 1);
  const end = rest.search(/^(?:export |function |async function |const |let |if \()/m);
  return [start, end === -1 ? source.length : start + 1 + end];
}

test("refine invariant 2: refine-event-dispatch.mjs and every module it loads read no head ref or event file", () => {
  const sources = new Map();
  const imports = [];
  const queue = [new URL("./refine-event-dispatch.mjs", import.meta.url)];
  while (queue.length > 0) {
    const url = queue.pop();
    if (sources.has(url.href)) continue;
    const source = readFileSync(url, "utf8");
    sources.set(url.href, source);
    for (const match of source.matchAll(/^\s*(?:import|export)\s([^;]*?)\sfrom\s+"(\.{1,2}\/[^"]+)"/gm)) {
      imports.push({ from: url.href, names: match[1], target: new URL(match[2], url).href });
      queue.push(new URL(match[2], url));
    }
    for (const match of source.matchAll(/^\s*import\s+"(\.{1,2}\/[^"]+)"/gm)) {
      queue.push(new URL(match[1], url));
    }
    for (const match of source.matchAll(/new URL\("(\.{1,2}\/[^"]+\.mjs)", import\.meta\.url\)/g)) {
      imports.push({ from: url.href, names: "*", target: new URL(match[1], url).href });
      queue.push(new URL(match[1], url));
    }
  }
  const hrefs = [...sources.keys()];
  assert.ok(hrefs.some((href) => href.endsWith("/fix-docs-dispatch.mjs")), "the walk reaches fix-docs-dispatch.mjs");
  assert.ok(hrefs.some((href) => href.endsWith("/resolve-config.mjs")), "the walk reaches resolve-config.mjs through import(new URL(...))");
  const [entry] = hrefs;
  for (const [href, source] of sources) {
    const reads = [...source.matchAll(EVENT_READ)];
    if (reads.length === 0) continue;
    assert.notEqual(href, entry, `${href} reads event text`);
    const main = mainBody(source);
    assert.ok(main && reads.every((read) => read.index > main[0] && read.index < main[1]), `${href} reads event text outside its main`);
    for (const edge of imports.filter((entry) => entry.target === href)) {
      assert.doesNotMatch(edge.names, /\*|\bmain\b/, `${edge.from} loads ${href}'s main`);
    }
  }
});

test("refine invariant 2: no PR text reaches a step; run: holds no expression and env: only numbers and SHAs", () => {
  const lines = refineLines();
  for (let at = 0; at < lines.length; at += 1) {
    if (/^ {8}run: /.test(lines[at])) {
      const script = [lines[at]];
      for (const line of lines.slice(at + 1)) {
        if (line !== "" && !line.startsWith("          ")) break;
        script.push(line);
      }
      assert.doesNotMatch(script.join("\n"), /\$\{\{/, `run: at line ${at}`);
    }
  }
  const allowed = new Set([
    "github.event.pull_request.number",
    "github.event.sender.id",
    "github.run_attempt",
    "github.workflow_sha",
    "github.token",
    "github.workspace",
    "runner.temp",
    "vars.AUTOMATION_LANES_APP_SENDER_ID",
    "vars.CLAUDE_LANES_DISABLED",
    "vars.CLAUDE_LANES_REPO_DISABLED",
    "steps.record.outputs.name",
    "steps.record-2.outputs.name",
    "steps.standards.outputs.path",
  ]);
  const used = [...lines.join("\n").matchAll(/\$\{\{([\s\S]*?)\}\}/g)].map((match) => match[1].trim());
  assert.ok(used.includes("github.event.pull_request.number"));
  for (const expression of used) {
    assert.ok(allowed.has(expression), `expression ${expression} is not one the refine job may read`);
  }
});

test("refine invariant 3: exactly actions: write and contents: read, on the job, with no workflow-level grant", () => {
  const text = readFileSync(new URL(`../../workflows/${DISPATCHER}`, import.meta.url), "utf8");
  assert.deepEqual(text.match(/^permissions:.*$/gm), ["permissions: {}"], "the workflow grants nothing");
  const lines = refineLines();
  const at = lines.indexOf("    permissions:");
  assert.notEqual(at, -1, "the job sets permissions");
  const grants = [];
  for (const line of lines.slice(at + 1)) {
    if (!line.startsWith("      ")) break;
    grants.push(line.trim().replace(/\s*#.*$/, ""));
  }
  assert.deepEqual(grants.sort(), ["actions: write", "contents: read"]);
  assert.equal(lines.filter((line) => /^\s+permissions:/.test(line)).length, 1, "no other permissions block");
});

test("refine invariant 4: no secret and no token beyond GITHUB_TOKEN; only the listed actions run", () => {
  const lines = refineLines();
  const body = lines.join("\n");
  assert.doesNotMatch(body, /secrets\.|secrets\[|id-token|toJSON\(secrets\)/);
  const uses = lines.filter((line) => /^\s+(?:- )?uses: /.test(line)).map((line) => line.trim().replace(/^- /, "").replace(/\s*#.*$/, ""));
  const allowed = /^uses: (?:actions\/(?:checkout|upload-artifact)@v7|melodic-software\/ci-workflows\/\.github\/actions\/(?:setup-pinned-node|scan-upload|download-standards)@main|\.\/\.base\/\.github\/actions\/(?:check-kill-switch|log-api-budget))$/;
  for (const use of uses) {
    assert.match(use, allowed, `${use} is not an action the refine job may run`);
  }
  const tokens = [...body.matchAll(/^\s+([A-Z_]*TOKEN): (.*)$/gm)].map((match) => `${match[1]}: ${match[2]}`);
  assert.deepEqual(tokens, ["GITHUB_TOKEN: ${{ github.token }}", "API_BUDGET_TOKEN: github-token"]);
});

test("refine: the record is named from the workflow commit and the dispatched run id alone", () => {
  const step = stepBlock(DISPATCHER, "refine", "Name the dispatched-run record");
  const env = step.slice(step.indexOf("        env:") + 1, step.findIndex((line) => line.startsWith("        run:"))).map((line) => line.trim());
  assert.deepEqual(env, ["WORKFLOW_SHA: ${{ github.workflow_sha }}", "RUN_IDS_FILE: ${{ runner.temp }}/pr-refine-run-id"]);
  assert.ok(stepBlock(DISPATCHER, "refine", "Dispatch pr-refine for this PR").includes("          RUN_IDS_FILE: ${{ runner.temp }}/pr-refine-run-id"));
  const dir = mkdtempSync(join(tmpdir(), "refine-record-"));
  try {
    const record = (id, sha = "b".repeat(40)) => {
      writeFileSync(join(dir, "ids"), id);
      writeFileSync(join(dir, "out"), "");
      const result = spawnSync("bash", ["--noprofile", "--norc", "-e", "-c", stepScript(step)], {
        env: { PATH: process.env.PATH, WORKFLOW_SHA: sha, RUN_IDS_FILE: join(dir, "ids"), RUNNER_TEMP: dir, GITHUB_OUTPUT: join(dir, "out"), GITHUB_RUN_ID: "42" },
        encoding: "utf8",
      });
      return { status: result.status, out: readFileSync(join(dir, "out"), "utf8") };
    };
    assert.deepEqual(record("9001\n"), { status: 0, out: `name=pr-unblock-target-dispatched-${"b".repeat(40)}-9001\n` });
    assert.deepEqual(JSON.parse(readFileSync(join(dir, "pr-unblock-target-dispatched.json"), "utf8")), { dispatcher_run_id: 42, workflow_sha: "b".repeat(40), run_id: 9001 });
    assert.deepEqual(record(""), { status: 0, out: "" }, "no dispatch, no record");
    assert.equal(record("9001x\n").status, 1, "a malformed id");
    assert.equal(record("9001\n", "main").status, 1, "a malformed commit");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("refine: a record slot per possible dispatch, the second reading the second line in the same form", () => {
  const uploads = jobBlock(DISPATCHER, "refine").filter((line) => /^\s+uses: actions\/upload-artifact@/.test(line));
  assert.equal(uploads.length, 1 + REFINE_ACTIVITIES.length, "one record upload per dispatch the job can send");
  const step = stepBlock(DISPATCHER, "refine", "Name the second dispatched-run record");
  const env = step.slice(step.indexOf("        env:") + 1, step.findIndex((line) => line.startsWith("        run:"))).map((line) => line.trim());
  assert.deepEqual(env, ["WORKFLOW_SHA: ${{ github.workflow_sha }}", "RUN_IDS_FILE: ${{ runner.temp }}/pr-refine-run-id"]);
  const dir = mkdtempSync(join(tmpdir(), "refine-record-2-"));
  try {
    const record = (ids, sha = "b".repeat(40)) => {
      writeFileSync(join(dir, "ids"), ids);
      writeFileSync(join(dir, "out"), "");
      const result = spawnSync("bash", ["--noprofile", "--norc", "-e", "-c", stepScript(step)], {
        env: { PATH: process.env.PATH, WORKFLOW_SHA: sha, RUN_IDS_FILE: join(dir, "ids"), RUNNER_TEMP: dir, GITHUB_OUTPUT: join(dir, "out"), GITHUB_RUN_ID: "42" },
        encoding: "utf8",
      });
      return { status: result.status, out: readFileSync(join(dir, "out"), "utf8") };
    };
    assert.deepEqual(record("9001\n9002\n"), { status: 0, out: `name=pr-unblock-target-dispatched-${"b".repeat(40)}-9002\n` });
    assert.deepEqual(JSON.parse(readFileSync(join(dir, "pr-unblock-target-dispatched-2.json"), "utf8")), { dispatcher_run_id: 42, workflow_sha: "b".repeat(40), run_id: 9002 });
    assert.deepEqual(record("9001\n"), { status: 0, out: "" }, "one dispatch, no second record");
    assert.deepEqual(record(""), { status: 0, out: "" }, "no dispatch, no record");
    assert.equal(record("9001\n9002x\n").status, 1, "a malformed id");
    assert.equal(record("9001\n9002\n9003\n").status, 1, "more dispatches than slots");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("refine: one run per PR at a time, a newer event cancelling the run going, within a time limit", () => {
  const lines = jobBlock(DISPATCHER, "refine");
  const at = lines.indexOf("    concurrency:");
  assert.deepEqual(lines.slice(at + 1, at + 3), ["      group: pr-unblock-dispatch-refine-${{ github.event.pull_request.number }}", "      cancel-in-progress: true"]);
  assert.ok(lines.includes("    timeout-minutes: 30"));
});

test("refine: the dispatch waits out a rate-limit reset for WAIT_BUDGET_SECONDS.workResolveIssue, inside the job's timeout", () => {
  const step = stepBlock(DISPATCHER, "refine", "Dispatch pr-refine for this PR");
  assert.ok(step.includes(`          API_BUDGET_WAIT_SECONDS: "${WAIT_BUDGET_SECONDS.workResolveIssue}"`));
  const minutes = Number(/^ {4}timeout-minutes: (\d+)$/m.exec(jobBlock(DISPATCHER, "refine").join("\n"))?.[1]);
  assert.ok(minutes * 60 >= 600 + WAIT_BUDGET_SECONDS.workResolveIssue, `${minutes} min`);
});

test("the CDN pins sync runs in a digest-pinned container without a token, as the runner user that owns the result directory", () => {
  const sync = workflowText(read("pr-unblock-review-dependency.yml")).job("review-cdn-pins-sync");
  assert.match(sync, /^    permissions: \{\}$/m);
  assert.match(sync, /docker run --rm -i --user "\$\(id -u\):\$\(id -g\)" --cap-drop ALL --security-opt no-new-privileges /);
  assert.match(sync, /^          CDN_SYNC_IMAGE: node:[\d.]+-slim@sha256:[a-f0-9]{64}$/m);
  assert.match(sync, /"\$request:\/request:ro"/);
  assert.match(sync, /\[script, "sync", work\]/);
  assert.doesNotMatch(sync, /token|secrets\.|actions\/checkout|--env|-e /i);
  const patch = workflowText(read("pr-unblock-review-dependency.yml")).job("review-cdn-pins-sync-patch");
  assert.match(patch, /sha256sum/);
  assert.match(patch, /name: patch-pr-unblock-review-dependency-/);
  const apply = workflowText(read("pr-unblock-review-dependency.yml")).job("apply-cdn-pins-sync");
  assert.match(apply, /patch-prepare: cdn-pins-sync/);
  assert.match(apply, /patch-sha256: .*review-cdn-pins-sync-patch\.outputs\.pin-sha256/);
});

test("the write runner's apply-patch base holds the base CDN registry and script for a cdn-pins-sync patch, and only then", () => {
  const script = stepScript(stepBlock("pr-run-activity-write.yml", "run", "Copy the apply-patch base files"));
  const copy = (prepare, { cdn = true } = {}) => {
    const dir = mkdtempSync(join(tmpdir(), "apply-base-"));
    const base = join(dir, ".base");
    for (const sub of [".github/actions/resolve-config", ".github/scripts/lib", ".github/scripts/pr-unblock", ".github/scripts/pr-merge", "lib/cdn-pins"]) {
      mkdirSync(join(base, sub), { recursive: true });
    }
    for (const file of ["lib/retry-fetch.mjs", "lib/run-main.mjs", "lib/lane-branch.mjs", "pr-unblock/thread-scope.mjs", "pr-unblock/test-scope.mjs", "pr-unblock/dependency-classify.mjs", "pr-unblock/escalation-routes.mjs", "pr-unblock/escalation-routes.json", "pr-merge/merge-holds.mjs"]) {
      writeFileSync(join(base, ".github/scripts", file), "");
    }
    writeFileSync(join(base, ".github/actions/resolve-config/patch-rules.json"), "{}");
    if (cdn) {
      writeFileSync(join(base, "lib/cdn-pins/pins.json"), JSON.stringify({ targets: [{ path: "docs/view.md", packages: ["x"] }] }));
      writeFileSync(join(base, "lib/cdn-pins/sync.mjs"), "export function check() { return []; }\n");
    }
    const temp = join(dir, "temp");
    mkdirSync(temp);
    const result = spawnSync("bash", ["--noprofile", "--norc", "-e", "-c", script], {
      cwd: dir,
      env: { PATH: process.env.PATH, RULES: ".github/actions/resolve-config/patch-rules.json", DEST: join(temp, "apply-patch-base"), PATCH_PREPARE: prepare, MERGE_BASE_SHA: "", RUNNER_TEMP: temp, GITHUB_OUTPUT: join(dir, "out") },
      encoding: "utf8",
    });
    return { dir, dest: join(temp, "apply-patch-base"), status: result.status, stderr: result.stderr };
  };
  const dirs = [];
  try {
    const synced = copy("cdn-pins-sync");
    dirs.push(synced.dir);
    assert.equal(synced.status, 0, synced.stderr);
    assert.deepEqual([...cdnPinsFrom(synced.dest)].sort(), ["docs/view.md", "lib/cdn-pins/pins.json"]);
    assert.equal(readFileSync(join(synced.dest, "lib/cdn-pins/sync.mjs"), "utf8"), "export function check() { return []; }\n");
    const other = copy("dependency-relock");
    dirs.push(other.dir);
    assert.equal(other.status, 0, other.stderr);
    assert.equal(cdnPinsFrom(other.dest), null, "no other row reads the CDN registry");
    const absent = copy("cdn-pins-sync", { cdn: false });
    dirs.push(absent.dir);
    assert.equal(absent.status, 0, absent.stderr);
    assert.equal(cdnPinsFrom(absent.dest), null, "a base without the registry copies nothing, so the class allows nothing");
  } finally {
    for (const dir of dirs) rmSync(dir, { recursive: true, force: true });
  }
});
