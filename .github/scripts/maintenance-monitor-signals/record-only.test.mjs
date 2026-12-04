import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { SIGNALS, familyOf, planIssues, renderBody } from "./issues.mjs";
import { loggedLines, statusLines } from "./monitor.mjs";
import { detect, holdRule, throttleFindings } from "./signals.mjs";

const CONFIG = readFileSync(new URL("../../../docs/conventions/pr-pipeline.yaml", import.meta.url), "utf8");
const configured = (pattern) => {
  const m = pattern.exec(CONFIG);
  assert.ok(m, `pr-pipeline.yaml has no match for ${pattern}`);
  return m.slice(1).map(Number);
};
const [threshold, windowHours] = configured(/\n {2}lane-holds:\n {4}threshold: (\d+)\n {4}window-hours: (\d+)\n/);
const HOLD_RULE = holdRule({ threshold, "window-hours": windowHours });
const RULES = Object.fromEntries(
  SIGNALS.map((signal) => {
    const [open, close] = configured(new RegExp(`\\n {4}${familyOf(signal)}:\\n {6}open-hours: (\\d+)\\n {6}close-hours: (\\d+)\\n`));
    return [signal, { open, close }];
  }),
);

const HOUR = 3600_000;
const LANE_HOLDS = "13 lane holds";
const THROTTLING = "3 throttling";
const runUrl = "https://github.com/o/r/actions/runs/900";
const runLink = (id) => `https://github.com/o/r/actions/runs/${id}`;
const verifyHold = (at, i) => ({ lane: "work-resolve-issue", runId: 5000 + i, url: runLink(5000 + i), item: null, reason: "fault read", at: new Date(at).toISOString() });
const stateOf = (summary, signal) => new RegExp(`^- \\*\\*${signal}\\*\\*: (.*)$`, "m").exec(summary)?.[1];

const hourly = (from, runs) => Array.from({ length: runs }, (_, n) => Date.parse(from) + n * HOUR);

function replay({ times, holds = [], failedRuns = () => [] }) {
  const existing = [];
  let episodes = {};
  return times.map((at, n) => {
    const now = new Date(at);
    const windowStart = new Date(now.getTime() - 65 * 60_000);
    const since = now.getTime() - HOLD_RULE.windowHours * HOUR;
    const laneHolds = holds.filter((h) => Date.parse(h.at) >= since && Date.parse(h.at) <= now.getTime()).sort((a, b) => Date.parse(b.at) - Date.parse(a.at));
    const findings = detect({ now, windowStart, laneHolds, holdRule: HOLD_RULE, failedRuns: failedRuns(n) });
    const plan = planIssues({ findings, existing, rules: RULES, episodes, now });
    episodes = plan.episodes;
    for (const { family } of plan.file) existing.push({ number: 900 + existing.length, state: "open", state_reason: null, body: renderBody(family, runUrl) });
    return { now, laneHolds, plan, summary: [...statusLines(plan), ...loggedLines(plan)].join("\n") };
  });
}

const burstFrom = Date.parse("2026-11-28T05:49:06Z");
const burstTo = Date.parse("2026-11-28T05:55:01Z");
const BURST = [...Array.from({ length: 22 }, (_, i) => burstFrom + Math.round((i * (burstTo - burstFrom)) / 21)), Date.parse("2026-11-28T08:54:48Z")].map(verifyHold);

test("signal 13: the #19684 burst stays on in every job summary while its holds fill the window, and files no incident", () => {
  const runs = replay({ times: hourly("2026-11-28T05:52:00Z", 28), holds: BURST });
  assert.equal(runs.at(-1).now.toISOString(), "2026-11-29T08:52:00.000Z");
  assert.deepEqual(runs.flatMap((r) => r.plan.file), [], "no run files an incident");
  const over = runs.filter((r) => r.laneHolds.length >= HOLD_RULE.threshold);
  assert.equal(over.length, 25, "from 2026-11-28T05:52Z through 2026-11-29T05:52Z the window holds the threshold");
  for (const r of over) {
    const state = stateOf(r.summary, LANE_HOLDS);
    assert.match(state, /^on\b/, r.now.toISOString());
    assert.doesNotMatch(state, /clear/, r.now.toISOString());
  }
  assert.ok(over.some((r) => /record-only/.test(stateOf(r.summary, LANE_HOLDS))), "a run with no new hold says so");
  assert.equal(stateOf(runs.at(-1).summary, LANE_HOLDS), "clear");
});

test("signal 13: pr-verify holds arriving in every hourly window past open-hours file one incident", () => {
  const { open } = RULES[LANE_HOLDS];
  const from = Date.parse("2026-11-28T05:52:00Z");
  const holds = Array.from({ length: open + 4 }, (_, k) => [5, 10, 15, 20].map((m) => from + k * HOUR - m * 60_000))
    .flat()
    .map(verifyHold);
  const runs = replay({ times: hourly("2026-11-28T05:52:00Z", open + 4), holds });
  for (const r of runs) assert.ok(r.laneHolds.length >= HOLD_RULE.threshold, r.now.toISOString());
  const filed = runs.flatMap((r, n) => r.plan.file.map((p) => [n, p.family.signal]));
  assert.deepEqual(filed, [[open, LANE_HOLDS]]);
});

test("signal 13: a late scheduled run still counts a hold that arrived after the previous run, outside its own window", () => {
  const holds = ["05:40", "05:44", "05:48", "05:50", "06:30", "06:55"].map((t, i) => verifyHold(`2026-11-28T${t}:00Z`, i));
  const times = ["05:52", "06:52", "08:05"].map((t) => Date.parse(`2026-11-28T${t}:00Z`));
  const runs = replay({ times, holds });
  assert.ok(Date.parse(holds[5].at) < Date.parse("2026-11-28T08:05:00Z") - 65 * 60_000, "the 06:55 hold is outside the 08:05 run's window");
  for (const r of runs) assert.doesNotMatch(stateOf(r.summary, LANE_HOLDS), /record-only/, r.now.toISOString());
  assert.ok((times[2] - times[0]) / HOUR >= RULES[LANE_HOLDS].open);
  assert.deepEqual(runs[2].plan.file.map((p) => p.family.signal), [LANE_HOLDS], "holds kept arriving past open-hours");
});

const spaced = (gapHours) => {
  const from = Date.parse("2026-11-28T05:32:00Z");
  return Array.from({ length: Math.ceil(26 / gapHours) }, (_, k) => verifyHold(from + k * gapHours * HOUR, k));
};

test("signal 13: a steady fault holding once every open-hours, never twice in one hour, files one incident", () => {
  const { open } = RULES[LANE_HOLDS];
  const runs = replay({ times: hourly("2026-11-28T05:52:00Z", 25), holds: spaced(open) });
  const filed = runs.flatMap((r) => r.plan.file.map((p) => p.family.signal));
  assert.deepEqual(filed, [LANE_HOLDS]);
  assert.ok(
    runs.some((r) => /record-only: .* the open timer runs on/.test(stateOf(r.summary, LANE_HOLDS))),
    "a quiet run between holds keeps the open timer",
  );
});

test("signal 13: holds further apart than open-hours stay on in the job summary but file no incident", () => {
  const { open } = RULES[LANE_HOLDS];
  const runs = replay({ times: hourly("2026-11-28T05:52:00Z", 25), holds: spaced(open + 1) });
  assert.ok(runs.some((r) => r.laneHolds.length >= HOLD_RULE.threshold), "the window reaches the threshold");
  assert.deepEqual(runs.flatMap((r) => r.plan.file), []);
});

test("signal 13: a carried arrival time that is not a time counts as none", () => {
  const now = new Date("2026-11-28T08:52:00Z");
  const laneHolds = [3, 2, 1, 0].map((i) => verifyHold(Date.parse("2026-11-28T06:00:00Z") + i * 60_000, i));
  const findings = detect({ now, windowStart: new Date(now.getTime() - 65 * 60_000), laneHolds, holdRule: HOLD_RULE });
  const episodes = { [LANE_HOLDS]: { onSince: "2026-11-28T06:52:00Z", clearSince: null, seenThrough: laneHolds[0].at, arrivedAt: "not a time" } };
  const plan = planIssues({ findings, existing: [], rules: RULES, episodes, now });
  assert.equal(plan.episodes[LANE_HOLDS].onSince, null);
  assert.match(plan.status.find((s) => s.signal === LANE_HOLDS).state, /open timer restarts/);
});

const DENY_19694 = "lane-token-denied: the broker answered 403 with reason pr-not-eligible: pull request 19636 is not open";
const deniedRun = (id, message) => ({
  id,
  url: runLink(id),
  name: "pr-merge",
  event: "schedule",
  annotations: [
    { level: "failure", message: "Process completed with exit code 1." },
    { level: "failure", message },
  ],
});

test("signal 3: the #19694 closed-PR deny in five runs in a row is logged, not filed", () => {
  const runs = replay({ times: hourly("2026-11-28T05:52:00Z", 5), failedRuns: (n) => [deniedRun(6000 + n, DENY_19694)] });
  assert.ok(runs.length > RULES[THROTTLING].open);
  for (const r of runs) {
    assert.deepEqual(r.plan.file, []);
    assert.equal(stateOf(r.summary, THROTTLING), "clear");
    assert.match(r.summary, /^- logged, not filed: Broker deny: a lane token for a pull request no longer open in the last hour \(1 occurrences across 1 runs/m);
  }
});

test("signal 3: a pr-not-eligible deny for another cause, and any other reason but workflow-modified, still fire", () => {
  const windowStart = new Date("2026-11-28T04:47:00Z");
  for (const message of [
    "lane-token-denied: the broker answered 403 with reason pr-not-eligible: pull request 19636 does not target main",
    "lane-token-denied: the broker answered 403 with reason pr-not-eligible",
    "lane-token-denied: the broker answered 403 with reason untrusted-actor: pull request 19636 is not open",
    "lane-check-denied: the broker answered 500 with reason unknown",
  ]) {
    const found = throttleFindings({ windowStart, failedRuns: [deniedRun(7000, message)] });
    assert.equal(found.length, 1, message);
    assert.equal(found[0].signal, THROTTLING, message);
    assert.equal(found[0].logOnly, undefined, message);
    assert.match(found[0].key, /^broker-deny:\d{3}-[a-z-]+$/, message);
    const plan = planIssues({ findings: found, existing: [], rules: RULES, now: new Date("2026-11-28T05:52:00Z") });
    assert.deepEqual(plan.logged, [], message);
    assert.match(plan.status.find((s) => s.signal === THROTTLING).state, /^on for /, message);
  }
});
