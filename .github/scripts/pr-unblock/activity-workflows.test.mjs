// test-scope: .github/workflows/pr-unblock.yml .github/workflows/pr-unblock-*.yml .github/lane-funding.json .github/scripts/lib/gate-expression.mjs .github/scripts/lib/workflow-text.mjs
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { test } from "node:test";

import { evaluate } from "../lib/gate-expression.mjs";
import { workflowText } from "../lib/workflow-text.mjs";
import { unblockLane as laneOf } from "./gate-source.mjs";

const SELECT = (a) => [`${a}-select`, `${a}-not-run`];
const MODEL = (call) => [call, `${call}-handoff`, `${call}-subscription`, `${call}-subscription-handoff`, `${call}-fallback`];

export const ACTIVITIES = [
  {
    activity: "resolve-conflicts",
    name: "Resolve Conflicts",
    head: "resolve-conflicts-select",
    modelCalls: ["resolve-conflicts"],
    jobs: [...SELECT("resolve-conflicts"), ...MODEL("resolve-conflicts"), "apply-conflict-patch", "check-conflict-scan-refusal"],
  },
  {
    activity: "address-feedback",
    name: "Address Feedback",
    head: "address-feedback-select",
    modelCalls: ["address-feedback"],
    jobs: [
      ...SELECT("address-feedback"),
      ...MODEL("address-feedback"),
      "apply-feedback-patch",
      "check-adjudicator-key-credit",
      "adjudicate-feedback",
      "publish-feedback",
      "resolve-feedback-threads",
    ],
    inputs: ["verify-pass-head", "verify-superseded-head", "verify-earlier-fail-heads", "upstream-relay", "cleared-head"],
  },
  {
    activity: "review-dependency",
    name: "Review Dependency",
    head: "review-dependency-select",
    modelCalls: ["review-dependency"],
    jobs: [
      "check-dispatcher-current",
      ...SELECT("review-dependency"),
      ...MODEL("review-dependency"),
      "apply-dependency-patch",
      "apply-dependency-pin",
      "review-dependency-relock",
      "review-dependency-relock-patch",
      "apply-dependency-relock",
      "review-cdn-pins-sync",
      "review-cdn-pins-sync-patch",
      "apply-cdn-pins-sync",
      "apply-dependency-verdict",
    ],
  },
  {
    activity: "fix-ci",
    name: "Fix CI",
    head: "fix-ci-context",
    modelCalls: ["fix-ci", "fix-ci-rung-up"],
    jobs: ["fix-ci-context", "fix-ci-not-run", ...MODEL("fix-ci"), "apply-patch", "apply-base-merge", ...MODEL("fix-ci-rung-up"), "apply-patch-rung-up", "fix-ci-unreported"],
  },
  {
    activity: "sync-shared-copies",
    name: "Sync Shared Copies",
    head: "sync-shared-copies-select",
    modelCalls: [],
    jobs: [...SELECT("sync-shared-copies"), "apply-shared-copies"],
  },
  {
    activity: "fix-test-scope",
    name: "Fix Test Scope",
    head: "fix-test-scope-select",
    modelCalls: [],
    jobs: [...SELECT("fix-test-scope"), "apply-test-scope"],
  },
];

export const TAILS = ["report-stop-status", "report-escalation", "upload-key-credit-markers"];

export const fileOf = (activity) => `${laneOf(activity)}.yml`;

export function transform(activity, text) {
  const lane = laneOf(activity);
  return text
    .replaceAll(` && inputs.activity == '${activity}'`, "")
    .replace(`    if: inputs.activity == '${activity}'\n`, "")
    .replace(/^( +lane: )pr-unblock$/gm, `$1${lane}`)
    .replace(/^( {4}uses: \.\/\.github\/workflows\/pr-unblock-(?:select|not-run)\.yml\b.*\n {4}with:\n)/m, `$1      lane: ${lane}\n`)
    .replace(new RegExp(`^( +(?:name|pattern): (?:feedback-replies|patch|scan-refused)-)${lane}-`, "gm"), `$1${lane}-${activity}-`);
}

const read = (file) => readFileSync(new URL(`../../workflows/${file}`, import.meta.url), "utf8");
const OLD_TEXT = read("pr-unblock.yml");
const OLD = workflowText(OLD_TEXT);
const FUNDING = JSON.parse(readFileSync(new URL("../../lane-funding.json", import.meta.url), "utf8"));

const nameOf = (block) => /^ {4}name: (.*)$/m.exec(block)?.[1];
const permissionsOf = (block) => /^ {4}permissions:(?: \{\}\n|\n(?: {6}.*\n)+)/m.exec(block)?.[0];
const needsOf = (block) => {
  const inline = /^ {4}needs: (.*)$/m.exec(block)?.[1];
  if (inline !== undefined) return inline.replace(/^\[|\]$/g, "").split(", ");
  return [.../^ {4}needs:\n((?: {6}- .*\n)+)/m.exec(block)?.[1].matchAll(/- (.*)/g) ?? []].map((m) => m[1]);
};
const valueOf = (block, key, indent) => {
  const match = new RegExp(`^ {${indent}}${key}: (?:>-\\n((?: {${indent + 2}}.*(?:\\n|$))+)|(.*)$)`, "m").exec(block);
  return match?.[1]?.replace(/\s+/g, " ").trim() ?? match?.[2];
};
const refs = (expression) => [...new Set(expression.match(/needs\.[\w-]+\.(?:result|outputs\.[\w-]+)|inputs\.[\w-]+/g) ?? [])];

function seeded(seed) {
  let s = seed;
  return (n) => {
    s = (s * 1103515245 + 12345) % 2147483648;
    return s % n;
  };
}
const OUTPUTS = ["", "x", "true", "false", "written", "empty", "fix", "clean"];
const RESULTS = ["success", "skipped", "failure"];

function sameOverContexts(activity, jobs, oldExpr, newExpr, what) {
  const pick = seeded(7923);
  const all = [...new Set([...refs(oldExpr), ...refs(newExpr)])];
  for (let i = 0; i < 400; i++) {
    const context = { "inputs.activity": activity, "inputs.pr-number": "7923" };
    for (const ref of all) {
      if (ref.startsWith("inputs.")) {
        context[ref] ??= ["", "1"][pick(2)];
        continue;
      }
      const job = ref.split(".")[1];
      const result = ref.endsWith(".result");
      if (!jobs.has(job)) context[ref] = result ? "skipped" : "";
      else context[ref] = result ? RESULTS[pick(RESULTS.length)] : OUTPUTS[pick(OUTPUTS.length)];
    }
    assert.deepEqual(evaluate(newExpr, context), evaluate(oldExpr, context), `${what} under ${JSON.stringify(context)}`);
  }
}

test("the six activity stems are the broker's list, and the table places every pr-unblock.yml job in exactly one of them", () => {
  assert.deepEqual(
    ACTIVITIES.map(({ activity }) => laneOf(activity)),
    ["pr-unblock-resolve-conflicts", "pr-unblock-address-feedback", "pr-unblock-review-dependency", "pr-unblock-fix-ci", "pr-unblock-sync-shared-copies", "pr-unblock-fix-test-scope"],
  );
  const placed = ACTIVITIES.flatMap(({ jobs }) => jobs);
  assert.equal(new Set(placed).size, placed.length);
  assert.deepEqual([...placed].sort(), OLD.ids.filter((id) => !TAILS.includes(id)).sort());
});

test("each patch the select action uploads is the one its apply job's write runner downloads, under pr-unblock.yml's lane and each activity file's", () => {
  const action = readFileSync(new URL("../../actions/select-pr-unblock-activity/action.yml", import.meta.url), "utf8");
  const download = /^ {10}name: (patch-\$\{\{ inputs\.lane \}\}-.*)$/m.exec(read("pr-run-activity-write.yml"))[1];
  const render = (template, values) => template.replace(/\$\{\{[\s\S]*?\}\}/g, (expression) => String(evaluate(expression, values)));
  for (const [activity, applyJob, earlier] of [
    ["sync-shared-copies", "apply-shared-copies", "patch-pr-unblock-sync-shared-copies-1"],
    ["fix-test-scope", "apply-test-scope", "patch-pr-unblock-fix-test-scope-1"],
    ["review-dependency", "apply-dependency-pin", "patch-pr-unblock-review-dependency-1"],
  ]) {
    const uploads = [...action.matchAll(/^ {8}name: (patch-.*)$/gm)].map((m) => m[1]).filter((n) => n.includes(`-${activity}-`));
    assert.equal(uploads.length, 1, activity);
    const upload = (lane) => render(uploads[0], { "inputs.lane": lane, "github.run_attempt": "1" });
    assert.equal(upload("pr-unblock"), earlier, `${activity}: pr-unblock.yml's name is unchanged`);
    for (const file of ["pr-unblock.yml", fileOf(activity)]) {
      const jobs = workflowText(read(file));
      const selectLane = /^ {6}lane: (.*)$/m.exec(jobs.job(`${activity}-select`))?.[1] ?? "pr-unblock";
      const apply = jobs.job(applyJob);
      const want = render(download, {
        "inputs.lane": /^ {6}lane: (.*)$/m.exec(apply)[1],
        "inputs.patch-activity": /^ {6}patch-activity: (.*)$/m.exec(apply)[1],
        "inputs.patch-attempt": "1",
      });
      assert.equal(upload(selectLane), want, `${file}: ${activity}-select uploads what ${applyJob} downloads`);
    }
  }
});

for (const { activity, name, head, modelCalls, jobs, inputs = [] } of ACTIVITIES) {
  const file = fileOf(activity);
  const text = () => {
    assert.ok(existsSync(new URL(`../../workflows/${file}`, import.meta.url)), `${file} exists`);
    return read(file);
  };
  const tails = ["report-stop-status", "report-escalation", ...(modelCalls.length ? ["upload-key-credit-markers"] : [])];
  const ids = new Set([...jobs, ...tails]);

  test(`${file}: a dispatch takes no activity, and its title, run group and inputs are the old file's for ${activity}`, () => {
    const body = text();
    assert.equal(body.split("inputs.activity").length - 1, 0);
    assert.match(body, new RegExp(`^name: PR Unblock ${name}\\n\\nrun-name: "PR Unblock ${activity} #\\$\\{\\{ inputs\\.pr-number \\}\\}"\\n`));
    const group = /^concurrency:\n {2}group: (.*)\n {2}cancel-in-progress: false\n/m.exec(body)?.[1];
    const render = (g) => g.replaceAll("${{ inputs.activity }}", activity).replaceAll("${{ inputs.pr-number }}", "7923");
    assert.equal(render(group), `pr-unblock-${activity}-7923`);
    assert.equal(render(group), render(/^ {2}group: (.*)$/m.exec(OLD_TEXT)[1]), "an old run and a new run of one activity and PR share a group");
    assert.match(body, /^permissions: \{\}$/m);
    const declared = [.../^ {6}([\w-]+):\n {8}description:/gm[Symbol.matchAll](body.slice(0, body.indexOf("\npermissions:")))].map((m) => m[1]);
    assert.deepEqual(declared, ["pr-number", "dispatcher-run-id", ...inputs]);
    for (const input of declared) {
      const block = (t) => new RegExp(`^ {6}${input}:\\n(?: {8}.*\\n)+`, "m").exec(t)?.[0];
      assert.equal(block(body), block(OLD_TEXT), input);
    }
  });

  test(`${file}: its jobs are its own activity's, each copied with only its lane and activity test changed`, () => {
    const now = workflowText(text());
    assert.deepEqual(now.ids, [...jobs, ...tails]);
    for (const id of now.ids) {
      assert.equal(nameOf(now.job(id)), nameOf(OLD.job(id)), `${id} name`);
      assert.equal(permissionsOf(now.job(id)), permissionsOf(OLD.job(id)), `${id} permissions`);
      for (const need of needsOf(now.job(id))) {
        assert.ok(ids.has(need), `${id} needs ${need} from this file`);
        assert.ok(needsOf(OLD.job(id)).includes(need), `${id} needed ${need} in pr-unblock.yml`);
      }
    }
    for (const id of jobs) assert.equal(now.job(id), transform(activity, OLD.job(id)), id);
  });

  test(`${file}: every lane is ${laneOf(activity)} or a lane this file's funding names, and every role is pr-unblock`, () => {
    const body = text();
    const funded = new Set(FUNDING.roles.flatMap((role) => role.lanes).filter((lane) => lane.workflow === file).map((lane) => lane.id));
    for (const [, lane] of body.matchAll(/^ +lane: (.*)$/gm)) assert.ok(lane === laneOf(activity) || funded.has(lane), lane);
    for (const [, role] of body.matchAll(/^ +role: (.*)$/gm)) assert.equal(role, "pr-unblock");
    const now = workflowText(body);
    for (const id of now.ids) {
      if (/^ {4}uses: \.\/\.github\/workflows\/pr-(?:run-activity-(?:read|write)|unblock-(?:select|not-run))\.yml\b/m.test(now.job(id))) {
        assert.equal(valueOf(now.job(id), "lane", 6), laneOf(activity), id);
      }
    }
  });

  test(`${file}: the stop status and escalation decide as pr-unblock.yml does for ${activity}`, () => {
    const now = workflowText(text());
    const stop = now.job("report-stop-status");
    const oldStop = OLD.job("report-stop-status");
    sameOverContexts(activity, ids, OLD.jobIf("report-stop-status"), now.jobIf("report-stop-status"), "report-stop-status if");
    for (const key of ["HEAD_SHA", "ESCALATION_REASON"]) sameOverContexts(activity, ids, valueOf(oldStop, key, 10), valueOf(stop, key, 10), key);
    assert.equal(valueOf(stop, "ACTIVITY", 10), activity);
    const escalation = now.job("report-escalation");
    const oldEscalation = OLD.job("report-escalation");
    sameOverContexts(activity, ids, OLD.jobIf("report-escalation"), now.jobIf("report-escalation"), "report-escalation if");
    for (const key of ["escalation-reason", "expected-upstream-head", "pushed-commit"]) {
      sameOverContexts(activity, ids, valueOf(oldEscalation, key, 6), valueOf(escalation, key, 6) ?? "''", key);
    }
    assert.ok(needsOf(stop).includes(head) && needsOf(escalation).includes("report-stop-status"));
  });

  test(`${file}: key-credit markers cover exactly its own model calls`, () => {
    const now = workflowText(text());
    if (!modelCalls.length) {
      assert.ok(!now.ids.includes("upload-key-credit-markers"));
      return;
    }
    const job = now.job("upload-key-credit-markers");
    assert.deepEqual(needsOf(job), modelCalls);
    sameOverContexts(activity, ids, OLD.jobIf("upload-key-credit-markers"), now.jobIf("upload-key-credit-markers"), "upload-key-credit-markers if");
    const calls = now.steps("upload-key-credit-markers").flatMap(({ text: step }) => [.../^ {10}CALLS: (.*)$/gm[Symbol.matchAll](step)].map((m) => m[1]));
    assert.deepEqual(calls, modelCalls);
  });
}
