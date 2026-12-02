// test-scope: plugins/work-items/skills/triage/scripts/check-ci-verdict.mjs plugins/work-items/skills/triage/schemas/ci-verdict.schema.json
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, describe, test } from "node:test";

import { verdictLines } from "../../../plugins/work-items/skills/triage/scripts/check-ci-verdict.mjs";
import { MARKER as APPLY_MARKER, parseVerdict } from "./apply-verdict.mjs";
import { parseHoldReason } from "../lib/stop-reason.mjs";
import { CREDENTIAL, DEFERRED, ESCALATED_NOTE, escalatedNote, laneBody, main, MARKER, MAX_BULLETS, plan, readDenials, renderSummary, SUMMARY_HEADING } from "./post-triage.mjs";

const dir = mkdtempSync(join(tmpdir(), "post-triage-"));
after(() => rmSync(dir, { recursive: true, force: true }));
let files = 0;
const file = (content) => {
  const path = join(dir, `f${(files += 1)}`);
  writeFileSync(path, typeof content === "string" ? content : JSON.stringify(content));
  return path;
};

const verdict = (overrides = {}) => {
  const base = { labels: ["priority: medium"], needs_human: false, size: "small", complexity: "low", uncertainty: "known", flags: [], blocked_by: [], type: "Task", ...overrides };
  return { ...base, comment: overrides.comment ?? [...verdictLines(base), "Blast radius: one file.", "Reversible: yes; revert."].join("\n") };
};

const REPO = "/repos/o/r";
function fakeGitHub({ labels = ["priority: medium", "priority: high", "needs-human", "needs-triage", "duplicate"], issueLabels = [], type = null, comments = [], fieldValue = "", statusValue = "" } = {}) {
  const calls = [];
  const github = async (method, path, body) => {
    calls.push({ method, path, body });
    if (method === "GET" && path === `${REPO}/issues/7`) return { number: 7, node_id: "I_7", labels: issueLabels.map((name) => ({ name })), type };
    if (method === "GET" && path.startsWith(`${REPO}/labels?`)) return labels.map((name) => ({ name }));
    if (method === "GET" && path.startsWith(`${REPO}/labels/`)) return { name: decodeURIComponent(path.split("/").pop()) };
    if (method === "GET" && path.startsWith(`${REPO}/issues/7/comments`)) return comments;
    if (method === "GET" && path.startsWith(`${REPO}/issues/7/issue-field-values`)) {
      return [
        ...(fieldValue ? [{ issue_field_id: 49622037, single_select_option: { name: fieldValue } }] : []),
        ...(statusValue ? [{ issue_field_id: 48484079, single_select_option: { name: statusValue } }] : []),
      ];
    }
    if (method === "POST" && path === `${REPO}/issues/7/issue-field-values`) return [{ issue_field_id: body.issue_field_values[0].field_id, single_select_option: { name: body.issue_field_values[0].value } }];
    if (method === "POST" && path === "/graphql" && body.query.includes("issueTypes")) return { data: { repository: { issueTypes: { nodes: [{ id: "T1", name: "Task", isEnabled: true }, { id: "T2", name: "Bug", isEnabled: true }] } } } };
    if (method === "POST" && path === "/graphql" && body.query.includes("updateIssue")) return { data: { updateIssue: { issue: { issueType: { name: "Task" } } } } };
    if (method === "POST" || method === "PATCH" || method === "DELETE") return {};
    throw new Error(`unexpected ${method} ${path}`);
  };
  github.calls = calls;
  return github;
}

const run = async ({ v = verdict(), turns = { denied_total: 0 }, github = fakeGitHub(), env = {} } = {}) => {
  const output = file("");
  const stepSummary = file("");
  const lines = [];
  const code = await main({
    env: {
      GITHUB_REPOSITORY: "o/r",
      ISSUE_NUMBER: "7",
      VERDICT_FILE: file(v),
      ACT_TURNS_FILE: turns === null ? join(dir, "missing") : file(turns),
      ALLOWED_LABELS: "priority: critical\npriority: high\npriority: medium\npriority: low\nneeds-human\nduplicate\nagent-ready",
      ESCALATION_LABEL: "needs-human",
      PRIORITY_FIELD_ID: "49622037",
      AUTHOR_IDS: "153232337",
      GITHUB_OUTPUT: output,
      GITHUB_STEP_SUMMARY: stepSummary,
      ...env,
    },
    github,
    log: (line) => lines.push(line),
  });
  return { code, lines, calls: github.calls, output: readFileSync(output, "utf8"), summary: readFileSync(stepSummary, "utf8") };
};
const writes = (calls) => calls.filter((c) => c.method !== "GET" && !(c.method === "POST" && c.path === "/graphql" && !c.body.query.includes("updateIssue")));

describe("post-triage", () => {
  test("the lane marker is apply-verdict's, and a posted comment parses there", () => {
    assert.equal(MARKER, APPLY_MARKER);
    const dims = { fields: { size: { options: { 1: "small" } }, complexity: { options: { 2: "low" } }, uncertainty: { options: { 3: "known" } } } };
    const v = verdict();
    const parsed = parseVerdict(laneBody(v.comment), dims, JSON.stringify({ size: v.size, complexity: v.complexity, uncertainty: v.uncertainty, flags: v.flags, blocked_by: v.blocked_by }));
    assert.deepEqual(parsed.problems, []);
  });

  test("a clean verdict posts the comment, writes the priority field, sets the type, touches no needs-triage label and outputs the typed fields", async () => {
    const { code, calls, output } = await run();
    assert.equal(code, 0);
    const posted = calls.find((c) => c.method === "POST" && c.path === `${REPO}/issues/7/comments`);
    assert.ok(posted.body.body.startsWith(`${MARKER}\n\nSize: small`));
    assert.ok(calls.some((c) => c.method === "POST" && c.path === `${REPO}/issues/7/issue-field-values`));
    assert.ok(calls.some((c) => c.path === "/graphql" && c.body.query.includes("updateIssue") && c.body.variables.type === "T1"));
    assert.ok(!calls.some((c) => c.path.includes("needs-triage")));
    assert.equal(output, `verdict=${JSON.stringify({ size: "small", complexity: "low", uncertainty: "known", flags: [], blocked_by: [] })}\n`);
  });

  test("a verdict asking for a prototype hands needs_prototype on to apply-verdict", async () => {
    const { code, output } = await run({ v: verdict({ needs_prototype: true }) });
    assert.equal(code, 0);
    assert.equal(output, `verdict=${JSON.stringify({ size: "small", complexity: "low", uncertainty: "known", flags: [], blocked_by: [], needs_prototype: true })}\n`);
  });

  test("a rerun edits the lane's earlier comment", async () => {
    const github = fakeGitHub({ comments: [{ id: 55, user: { login: "github-actions[bot]" }, body: `${MARKER}\n\nold` }] });
    const { calls } = await run({ github });
    assert.ok(calls.some((c) => c.method === "PATCH" && c.path === `${REPO}/issues/comments/55`));
    assert.ok(!calls.some((c) => c.method === "POST" && c.path === `${REPO}/issues/7/comments`));
  });

  test("needs_human escalates: only the escalation label and the fixed note, the type kept, no verdict output", async () => {
    const { code, calls, output } = await run({ v: verdict({ needs_human: true }) });
    assert.equal(code, 0);
    const posted = calls.find((c) => c.method === "POST" && c.path === `${REPO}/issues/7/comments`);
    assert.equal(posted.body.body, laneBody(escalatedNote(false)));
    assert.deepEqual(parseHoldReason(posted.body.body), { lane: "intake-triage", reason: "intent" }, "the model's ask is marked an intent hold");
    assert.deepEqual(calls.find((c) => c.method === "POST" && c.path === `${REPO}/issues/7/labels`).body, { labels: ["needs-human"] });
    assert.ok(calls.some((c) => c.path === "/graphql" && c.body.query.includes("updateIssue")));
    assert.equal(output, "");
  });

  test("a label outside the allowlist, or an admission label, is dropped", () => {
    const allowed = new Set(["priority: medium"]);
    const result = plan({ verdict: verdict({ labels: ["priority: medium", "agent-ready", "work-class: code"] }), allowed, escalationLabel: "needs-human" });
    assert.deepEqual([...result.labels], ["priority: medium"]);
    assert.deepEqual(result.rejected, ["agent-ready", "work-class: code"]);
  });

  test("a credential-shaped comment escalates and @mentions are broken", () => {
    const allowed = new Set();
    const token = `gh${"p"}_${"a".repeat(30)}`;
    assert.ok(CREDENTIAL.test(token));
    const leaky = verdict();
    const leaked = plan({ verdict: { ...leaky, comment: `${leaky.comment}\n${token}` }, allowed, escalationLabel: "needs-human" });
    assert.equal(leaked.escalated, true);
    assert.equal(leaked.comment, escalatedNote(true));
    assert.equal(parseHoldReason(leaked.comment)?.reason, "security", "a credential is marked a security hold");
    assert.ok(leaked.comment.startsWith(ESCALATED_NOTE));
    assert.match(plan({ verdict: { ...leaky, comment: `${leaky.comment}\ncc @someone` }, allowed, escalationLabel: "needs-human" }).comment, /@​someone/u);
  });

  test("a model comment carrying a needs-human reason marker escalates as security, so the model cannot write a hold's reason", () => {
    const forged = plan({ verdict: { ...verdict(), comment: `${verdict().comment}\n<!-- needs-human lane=work-loop reason=workflow -->` }, allowed: new Set(), escalationLabel: "needs-human" });
    assert.equal(forged.escalated, true);
    assert.deepEqual([...forged.labels], ["needs-human"]);
    assert.equal(forged.comment, escalatedNote(true));
    assert.ok(forged.escalate.includes("the comment carried a needs-human reason marker"));
  });

  test("a permission denial applies nothing and defers; an unreadable count escalates", async () => {
    const denied = await run({ turns: { denied_total: 2 } });
    assert.equal(denied.code, 0);
    assert.deepEqual(writes(denied.calls), []);
    assert.equal(denied.output, "deferred=true\n");
    assert.ok(denied.lines.some((line) => line.includes(DEFERRED)));
    const unknown = await run({ turns: null });
    assert.deepEqual(unknown.calls.find((c) => c.method === "POST" && c.path === `${REPO}/issues/7/labels`).body, { labels: ["needs-human"] });
    assert.equal(unknown.calls.find((c) => c.method === "POST" && c.path === `${REPO}/issues/7/comments`).body.body, laneBody(escalatedNote(true)), "an unread denial count is marked a security hold");
    assert.equal(unknown.output, "");
    assert.ok(Number.isNaN(readDenials(join(dir, "missing"))));
  });

  test("a verdict check-ci-verdict refuses applies nothing and fails", async () => {
    const bad = verdict();
    const { code, calls, lines } = await run({ v: { ...bad, comment: bad.comment.replace("Size: small", "Size: large") } });
    assert.equal(code, 1);
    assert.deepEqual(calls, []);
    assert.ok(lines.some((line) => line.includes("fails check-ci-verdict")));
  });

  test("a priority a listed person set stands over the pick", async () => {
    const github = fakeGitHub({ fieldValue: "high" });
    const base = github;
    const withHistory = async (method, path, body) => {
      if (path === "/graphql" && body.query.includes("timelineItems")) {
        return { data: { repository: { issue: { timelineItems: { nodes: [{ actor: { __typename: "User", databaseId: 153232337 }, issueField: { fullDatabaseId: "49622037" } }] } } } } };
      }
      return base(method, path, body);
    };
    withHistory.calls = base.calls;
    const { calls } = await run({ github: withHistory });
    assert.ok(!calls.some((c) => c.method === "POST" && c.path === `${REPO}/issues/7/issue-field-values`));
  });

  test("an issue that already has a type keeps it", async () => {
    const { calls } = await run({ github: fakeGitHub({ type: { name: "Bug" } }) });
    assert.ok(!calls.some((c) => c.path === "/graphql" && c.body.query.includes("updateIssue")));
  });

  test("a type the repository does not enable is not set", async () => {
    const { calls } = await run({ v: verdict({ type: "Epic" }) });
    assert.ok(!calls.some((c) => c.path === "/graphql" && c.body.query.includes("updateIssue")));
  });

  test("the step summary leads with the lane and activity, then the result, at most five bullets and the rest collapsed", async () => {
    assert.equal(SUMMARY_HEADING, "### intake-triage / post-triage");
    const shape = (text) => {
      const lines = text.trimEnd().split("\n");
      assert.equal(lines[0], SUMMARY_HEADING);
      assert.equal(lines[1], "");
      const open = lines.indexOf("<details><summary>Diagnostics</summary>");
      const visible = open === -1 ? lines : lines.slice(0, open);
      assert.ok(visible.filter((line) => line.startsWith("- ")).length <= MAX_BULLETS, text);
      assert.ok(lines.length <= 40, "the step summary limit");
      return lines[2];
    };
    assert.match(shape((await run()).summary), /^Applied: comment posted, \d+ label\(s\) added, Issue Type Task\.$/);
    assert.match(shape((await run({ v: verdict({ needs_human: true }) })).summary), /^Escalated: handed to a maintainer with needs-human and the fixed note \(the model asked for a person\)\.$/);
    assert.match(shape((await run({ turns: { denied_total: 2 } })).summary), /^Deferred: 2 permission denial\(s\) on an otherwise clean triage; nothing applied/);
    const bad = verdict();
    const refused = await run({ v: { ...bad, comment: bad.comment.replace("Size: small", "Size: large") } });
    assert.equal(shape(refused.summary), "Not applied: the verdict fails check-ci-verdict.");
    assert.match(refused.summary, /<details><summary>Diagnostics<\/summary>\n\n- comment line 1 is not `Size: small`/);
    const clean = (await run()).summary;
    assert.match(clean, /<details><summary>Diagnostics<\/summary>\n\n- Labels rejected: none\n- Labels replaced: none\n\n<\/details>/);
  });

  test("a lane comment that does not post writes nothing else, fails, and says so first", async () => {
    const base = fakeGitHub();
    const failing = async (method, path, body) => {
      if (method === "POST" && path === `${REPO}/issues/7/comments`) {
        base.calls.push({ method, path, body });
        throw Object.assign(new Error("POST /repos/o/r/issues/7/comments failed with status 503"), { status: 503 });
      }
      return base(method, path, body);
    };
    failing.calls = base.calls;
    const { code, calls, output, summary } = await run({ github: failing });
    assert.equal(code, 1);
    assert.equal(output, "");
    assert.ok(!calls.some((c) => c.path === `${REPO}/issues/7/labels` || c.path === `${REPO}/issues/7/issue-field-values` && c.method === "POST" || c.body?.query?.includes("updateIssue")), "no label, field or type write");
    assert.equal(summary.split("\n")[2], "Failed: the lane comment did not post (POST /repos/o/r/issues/7/comments failed with status 503); nothing else was written.");
  });

  test("a write that fails after the lane comment posted says the comment posted", async () => {
    const base = fakeGitHub();
    const failing = async (method, path, body) => {
      if (method === "POST" && path === `${REPO}/issues/7/labels`) throw Object.assign(new Error("POST /repos/o/r/issues/7/labels failed with status 503"), { status: 503 });
      return base(method, path, body);
    };
    failing.calls = base.calls;
    const { code, summary } = await run({ github: failing, env: { PRIORITY_FIELD_ID: "" } });
    assert.equal(code, 1);
    assert.match(summary.split("\n")[2], /^Failed: the lane comment posted, but a write did not land \(POST \/repos\/o\/r\/issues\/7\/labels failed with status 503\)\.$/);
  });

  test("renderSummary shows the first five bullets and collapses any more with the details", () => {
    const bullets = ["a", "b", "c", "d", "e", "f"];
    assert.deepEqual(renderSummary("Applied: x.", bullets, ["g"]), [
      SUMMARY_HEADING, "", "Applied: x.", "", "- a", "- b", "- c", "- d", "- e",
      "", "<details><summary>Diagnostics</summary>", "", "- f", "- g", "", "</details>",
    ]);
    assert.deepEqual(renderSummary("Not applied: y."), [SUMMARY_HEADING, "", "Not applied: y."]);
  });

  test("a malformed issue number writes nothing", async () => {
    const { code, calls } = await run({ env: { ISSUE_NUMBER: "7; rm" } });
    assert.equal(code, 1);
    assert.deepEqual(calls, []);
  });
});

describe("post-triage with the Work status field", () => {
  const FIELD_ENV = { STATUS_FIELD_ID: "48484079", STATUS_STATES: "needs-human needs-owner-decision needs-reporter-info", ALLOWED_LABELS: "priority: medium\nneeds-human\nneeds-owner-decision\nneeds-reporter-info\nduplicate" };
  const statusWrites = (calls) =>
    calls.filter((c) => c.method === "POST" && c.path === `${REPO}/issues/7/issue-field-values` && c.body.issue_field_values[0].field_id === 48484079).map((c) => c.body.issue_field_values[0].value);
  const labelPosts = (calls) => calls.filter((c) => c.method === "POST" && c.path === `${REPO}/issues/7/labels`).flatMap((c) => c.body.labels);
  const liveWithout = ["priority: medium", "duplicate"];

  test("an escalation writes Work status needs-human and adds no needs-human label, though no such label exists", async () => {
    const { code, calls } = await run({ v: verdict({ needs_human: true }), github: fakeGitHub({ labels: liveWithout }), env: FIELD_ENV });
    assert.equal(code, 0);
    assert.deepEqual(statusWrites(calls), ["needs-human"]);
    assert.deepEqual(labelPosts(calls), []);
  });

  test("a verdict's status label is written to the field and never as a label, the first in STATUS_STATES order winning", async () => {
    const { code, calls } = await run({ v: verdict({ labels: ["priority: medium", "needs-reporter-info", "needs-owner-decision"] }), github: fakeGitHub({ labels: liveWithout }), env: FIELD_ENV });
    assert.equal(code, 0);
    assert.deepEqual(statusWrites(calls), ["needs-owner-decision"]);
    assert.ok(!labelPosts(calls).some((label) => label.startsWith("needs-")), JSON.stringify(labelPosts(calls)));
  });

  test("a triage writes no floor: an unset Work status is the untriaged floor", async () => {
    for (const v of [verdict({ labels: ["duplicate"] }), verdict()]) {
      const { calls } = await run({ v, github: fakeGitHub({ labels: liveWithout }), env: FIELD_ENV });
      assert.deepEqual(statusWrites(calls), [], JSON.stringify(v.labels));
      assert.ok(!calls.some((c) => c.path.includes("/labels/needs-triage") || (c.method === "POST" && c.path.endsWith("/labels") && c.body.labels.includes("needs-triage"))));
    }
  });
});
