import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { main } from "./check-kill-switch.mjs";
import { readOutputs } from "./fixtures/read-outputs.mjs";
import { laneSettings } from "./lane-gate.mjs";
import { tempDir } from "../../../lib/test-tmp.mjs";
import { runs, value } from "../../scripts/lib/model-credential.mjs";
import { STANDARDS_FIXTURE } from "../../scripts/lib/trusted-actors.fixtures.mjs";

const { parse, stringify } = createRequire(new URL("../resolve-config/package.json", import.meta.url))("yaml");
const REPO = fileURLToPath(new URL("../../../", import.meta.url));
const CONFIG = parse(readFileSync(path.join(REPO, "docs/conventions/pr-pipeline.yaml"), "utf8"));
const SCHEMA = readFileSync(path.join(REPO, "docs/conventions/pr-pipeline/pr-pipeline.schema.json"), "utf8");
const WORKFLOWS = path.join(REPO, ".github/workflows");
const NOW = Date.parse("2026-11-26T07:41:00Z");
const DAY = 86_400_000;
const OFF = { KILL_SWITCH_VALUE: "false", REPO_KILL_SWITCH_VALUE: "false" };

const KINDS = { "pull-request": "pr-refine", scheduled: "maintenance-scan-architecture", issue: "intake-triage" };

function forge({ open = 0, runs = [] } = {}) {
  const calls = [];
  const call = async (method, url) => {
    calls.push(url);
    if (url.includes("/issues?")) return Array.from({ length: open }, (_, i) => ({ number: i + 1 }));
    if (url.includes("/actions/workflows/")) return { workflow_runs: runs.map((run, i) => ({ id: 100 + i, created_at: new Date(run.at).toISOString(), head_sha: "a".repeat(40) })) };
    const job = /\/actions\/runs\/(\d+)\/jobs/.exec(url);
    if (job) return { jobs: [{ name: "Scan", conclusion: runs[Number(job[1]) - 100].scan ?? "success" }] };
    throw new Error(`no answer for ${url}`);
  };
  return { call, calls };
}

async function runLane(lane, { block = {}, config, env = {}, fake = forge() } = {}) {
  const dir = tempDir("lane-gate-");
  try {
    const doc = structuredClone(CONFIG);
    doc.lanes[lane] = { ...doc.lanes[lane], ...block };
    mkdirSync(path.join(dir, "docs/conventions/pr-pipeline"), { recursive: true });
    writeFileSync(path.join(dir, "docs/conventions/pr-pipeline.yaml"), config ?? stringify(doc));
    writeFileSync(path.join(dir, "docs/conventions/pr-pipeline/pr-pipeline.schema.json"), SCHEMA);
    const output = path.join(dir, "output");
    writeFileSync(output, "");
    const lines = [];
    await main(
      { GITHUB_OUTPUT: output, ...OFF, LANE: lane, BASE_PATH: dir, STANDARDS_DIR: STANDARDS_FIXTURE, REPOSITORY: "o/r", EVENT_NAME: "schedule", ...env },
      { call: fake.call, now: () => NOW, log: (line) => lines.push(line) },
    );
    return { outputs: readOutputs(readFileSync(output, "utf8")), lines, calls: fake.calls };
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

for (const [kind, lane] of Object.entries(KINDS)) {
  test(`enabled: false in lanes.${lane} stops the ${kind} lane with cause lane-off before any read; the shipped block lets it go`, async () => {
    const off = await runLane(lane, { block: { enabled: false } });
    assert.deepEqual([off.outputs.proceed, off.outputs.reason, off.outputs.cause, off.outputs.enabled, off.calls], ["false", "kill-switch", "lane-off", "false", []]);
    assert.ok(off.lines.includes(`::notice title=lane-gate::lanes.${lane}.enabled is false, so the lane stops (cause lane-off)`), off.lines.join("\n"));
    assert.ok(off.lines.includes('::notice title=stop-record::{"pool":null,"cause":"lane-off","reset":null}'));
    const on = await runLane(lane, { fake: forge({ open: 2, runs: [{ at: NOW - 2 * DAY }] }), env: { DONE_JOB: lane === KINDS.scheduled ? "Scan" : "" } });
    assert.deepEqual([on.outputs.proceed, on.outputs.cause, on.outputs.enabled], ["true", "ok", "true"]);
  });
}

test("the gate run as its action runs it, with a lane, reads the block and exits 0", () => {
  const dir = tempDir("lane-gate-cli-");
  try {
    const doc = structuredClone(CONFIG);
    doc.lanes["pr-review-hosted"].enabled = false;
    mkdirSync(path.join(dir, "docs/conventions/pr-pipeline"), { recursive: true });
    writeFileSync(path.join(dir, "docs/conventions/pr-pipeline.yaml"), stringify(doc));
    writeFileSync(path.join(dir, "docs/conventions/pr-pipeline/pr-pipeline.schema.json"), SCHEMA);
    const output = path.join(dir, "output");
    writeFileSync(output, "");
    const env = { PATH: process.env.PATH, GITHUB_OUTPUT: output, ...OFF, LANE: "pr-review-hosted", BASE_PATH: dir, STANDARDS_DIR: STANDARDS_FIXTURE };
    const result = spawnSync(process.execPath, [fileURLToPath(new URL("./check-kill-switch.mjs", import.meta.url))], { env, encoding: "utf8", timeout: 30_000 });
    assert.equal(result.status, 0, result.stderr);
    assert.deepEqual([readOutputs(readFileSync(output, "utf8")).cause, result.stdout.includes("cause=lane-off")], ["lane-off", true]);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a switch that stops the lane stops it whatever the block says, and the block is never read", async () => {
  for (const env of [{ KILL_SWITCH_VALUE: "true" }, { REPO_KILL_SWITCH_VALUE: "" }]) {
    const { outputs } = await runLane(KINDS["pull-request"], { block: { enabled: true }, env });
    assert.deepEqual([outputs.proceed, outputs.cause, outputs.enabled], ["false", "switch", ""], JSON.stringify(env));
  }
});

test("a lane at its max-open stops at-cap; under it the lane proceeds with the count", async () => {
  const block = { "max-open": 2, "open-label": "source: x" };
  const at = await runLane(KINDS.issue, { block, fake: forge({ open: 2 }) });
  assert.deepEqual([at.outputs.proceed, at.outputs.cause, at.outputs.open, at.outputs["max-open"]], ["false", "at-cap", "2", "2"]);
  assert.match(at.calls[0], /\/repos\/o\/r\/issues\?state=open&labels=source%3A%20x&/);
  const under = await runLane(KINDS.issue, { block, fake: forge({ open: 1 }) });
  assert.deepEqual([under.outputs.proceed, under.outputs.open], ["true", "1"]);
  const zero = await runLane(KINDS.issue, { block: { ...block, "max-open": 0 } });
  assert.deepEqual([zero.outputs.cause, zero.calls], ["at-cap", []], "max-open 0 stops before any read");
  const failing = await runLane(KINDS.issue, { block, fake: { calls: [], call: async () => { throw new Error("HTTP 502"); } } });
  assert.equal(failing.outputs.cause, "at-cap", "an open count that cannot be read stops the lane");
});

test("an unset max-open is no cap: the lane reads no count however many items are open", async () => {
  const { outputs, calls } = await runLane(KINDS["pull-request"], { fake: forge({ open: 500 }) });
  assert.deepEqual([outputs.proceed, outputs["max-open"], outputs.open, calls], ["true", "", "", []]);
});

test("inside every-days of the last done run the lane stops not-due; a dispatch's force skips it and lane-off, never at-cap", async () => {
  const lane = KINDS.scheduled;
  const runs = [{ at: NOW - 2 * DAY, scan: "skipped" }, { at: NOW - 2 * DAY }];
  const due = await runLane(lane, { block: { "every-days": 3 }, fake: forge({ runs }), env: { DONE_JOB: "Scan" } });
  assert.deepEqual([due.outputs.proceed, due.outputs.cause], ["false", "not-due"]);
  assert.equal(JSON.parse(due.outputs["last-run"]).run, 101, "the newest run whose Scan job succeeded");
  const dispatch = { DONE_JOB: "Scan", EVENT_NAME: "workflow_dispatch", FORCE: "true" };
  assert.equal((await runLane(lane, { block: { "every-days": 3 }, fake: forge({ runs }), env: dispatch })).outputs.proceed, "true");
  assert.equal((await runLane(lane, { block: { enabled: false }, fake: forge({ runs }), env: dispatch })).outputs.proceed, "true");
  assert.equal((await runLane(lane, { block: { enabled: false }, env: { ...dispatch, EVENT_NAME: "schedule" } })).outputs.cause, "lane-off", "a schedule run never reads force");
  assert.equal((await runLane(lane, { fake: forge({ open: 5 }), env: dispatch })).outputs.cause, "at-cap");
  assert.equal((await runLane(lane, { block: { "every-days": 2 }, fake: forge({ runs }), env: { DONE_JOB: "Scan" } })).outputs.proceed, "true");
});

test("a block the gate cannot read stops the lane lane-off, as ADR 0049 has a switch it cannot read stop it", async () => {
  const cases = {
    "no block": { lane: "maintenance-unknown-lane" },
    "a config the schema rejects": { lane: KINDS.issue, block: { enabled: "no" } },
    "unparsable yaml": { lane: KINDS.issue, config: "lanes: [\n" },
    "max-open with no label": { lane: KINDS.issue, block: { "max-open": 3 } },
  };
  for (const [label, { lane, ...options }] of Object.entries(cases)) {
    const { outputs, lines } = await runLane(lane, options);
    assert.deepEqual([outputs.proceed, outputs.cause, outputs.enabled], ["false", "lane-off", ""], label);
    assert.ok(lines.some((line) => line.startsWith("::warning title=lane-gate::")), label);
  }
  assert.throws(() => laneSettings({ lanes: { a: { "max-open": 1 } } }, "a"), /open-label/);
});

test("a gate with no lane reads no block and writes no lane outputs", async () => {
  const dir = tempDir("lane-gate-");
  try {
    const output = path.join(dir, "output");
    writeFileSync(output, "");
    await main({ GITHUB_OUTPUT: output, ...OFF }, { log: () => {} });
    assert.deepEqual(readOutputs(readFileSync(output, "utf8")), { proceed: "true", reason: "ok", cause: "ok", reset: "" });
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

const workflow = (file) => parse(readFileSync(path.join(WORKFLOWS, file), "utf8"));
const killStep = (job) => job.steps.find((step) => /actions\/check-kill-switch$/.test(step.uses ?? ""));

test("the read runner's first gate reads the caller's lane block, after installing resolve-config's packages, for its pull-request and issue lanes", () => {
  const steps = workflow("pr-run-activity-read.yml").jobs["check-broker"].steps;
  const kill = killStep({ steps });
  assert.deepEqual([kill.with.lane, kill.with["standards-path"]], ["${{ inputs.lane }}", "${{ steps.standards.outputs.path }}"]);
  const install = steps.findIndex((step) => /npm ci .*--prefix \.base\/\.github\/actions\/resolve-config$/.test(step.run ?? ""));
  assert.ok(install !== -1 && install < steps.indexOf(kill) && steps[install].if === undefined, "the packages are always installed before the gate");
  const callers = new Set();
  for (const file of ["pr-refine.yml", "pr-unblock.yml", "intake-triage.yml", "work-resolve-issue.yml"]) {
    for (const job of Object.values(workflow(file).jobs)) if (job.uses === "./.github/workflows/pr-run-activity-read.yml") callers.add(job.with.lane);
  }
  assert.ok(callers.has(KINDS["pull-request"]) && callers.has(KINDS.issue), [...callers].join(", "));
  for (const lane of callers) assert.ok(Object.hasOwn(CONFIG.lanes, lane), `${lane} has a lanes block`);
});

test("a lane stop in the read runner's first gate skips its Run job as a kill-switch stop, so the run ends neutral", () => {
  const { jobs } = workflow("pr-run-activity-read.yml");
  const skip = (cause) => value(jobs["check-broker"].outputs["skip-reason"], { "steps.kill.outputs.cause": cause, "steps.broker.outputs.skip-reason": "" });
  for (const cause of ["lane-off", "at-cap", "not-due", "switch"]) {
    const reason = skip(cause);
    assert.equal(reason, cause === "switch" ? "" : "kill-switch", cause);
    assert.equal(runs(jobs.run.if, { "github.event_name": "workflow_call", "needs.check-broker.outputs.skip-reason": reason, "needs.check-broker.outputs.skip-run": "false" }), cause === "switch", cause);
  }
  assert.equal(skip("budget"), "budget");
});

test("the scheduled scan's gate reads its own lane block", () => {
  const kill = killStep(workflow("maintenance-scan-architecture.yml").jobs.gate);
  assert.equal(kill.with.lane, KINDS.scheduled);
});

const LANE_VARIABLES = { "pr-review-hosted.yml": "CLAUDE_REVIEW_DISABLED", "pr-review-security-hosted.yml": "CLAUDE_SECURITY_REVIEW_DISABLED" };

test("a hosted review lane stops when either its repository variable or its lanes block turns it off", () => {
  for (const [file, variable] of Object.entries(LANE_VARIABLES)) {
    const job = workflow(file).jobs["check-kill-switch"];
    assert.equal(killStep(job).with.lane, file.replace(/\.yml$/, ""), file);
    assert.match(job.outputs.proceed, new RegExp(`^\\$\\{\\{ steps\\.kill\\.outputs\\.proceed == 'true' && .*vars\\.${variable} != 'true' && 'true' \\|\\| 'false' \\}\\}$`), `${file}: both must let the lane through`);
  }
});

const LANE_PATHS = [".github/actions/resolve-config/", ".github/scripts/lib/github-client.mjs", "docs/conventions/pr-pipeline.yaml", "docs/conventions/pr-pipeline/pr-pipeline.schema.json"];

test("every job whose gate reads a lane block installs resolve-config's packages and downloads standards first, and checks out what it reads", () => {
  let gates = 0;
  for (const file of readdirSync(WORKFLOWS).filter((name) => name.endsWith(".yml"))) {
    for (const [id, job] of Object.entries(workflow(file).jobs ?? {})) {
      const steps = job.steps ?? [];
      const at = steps.findIndex((step) => /actions\/check-kill-switch$/.test(step.uses ?? "") && step.with?.lane);
      if (at === -1) continue;
      gates += 1;
      const before = steps.slice(0, at);
      assert.ok(before.some((step) => /npm ci .*--prefix \.base\/\.github\/actions\/resolve-config$/.test(step.run ?? "")), `${file} ${id} installs resolve-config's packages`);
      const standards = before.find((step) => /download-standards@/.test(step.uses ?? ""));
      assert.ok(standards && steps[at].with["standards-path"] === `\${{ steps.${standards.id}.outputs.path }}`, `${file} ${id} passes its standards checkout`);
      const sparse = before.find((step) => /actions\/checkout@/.test(step.uses ?? ""))?.with?.["sparse-checkout"];
      if (sparse === undefined) continue;
      const entries = sparse.split("\n").map((entry) => entry.trim().replace(/^\//, "")).filter(Boolean);
      for (const needed of LANE_PATHS) assert.ok(entries.some((entry) => needed.startsWith(entry)), `${file} ${id}: its sparse checkout lists ${needed}`);
    }
  }
  assert.equal(gates, 4, "the read runner's check-broker, the scan's gate and the two hosted review gates");
});

test("the shipped lanes keep today's behavior: every block is on, and only the scan carries a cap, its old default of 5", () => {
  const capped = {};
  for (const lane of Object.keys(CONFIG.lanes)) {
    const settings = laneSettings(CONFIG, lane);
    assert.equal(settings.enabled, true, lane);
    if (settings.maxOpen !== null) capped[lane] = [settings.maxOpen, settings.openLabel];
  }
  assert.deepEqual(capped, { "maintenance-scan-architecture": [5, "source: architecture-improve"] });
});
