// test-scope: .github/actions/resolve-config/** .github/workflows/*.yml docs/conventions/pr-pipeline.yaml docs/conventions/pr-pipeline/pr-pipeline.schema.json .github/scripts/maintenance-scan-architecture/fixtures/* .github/scripts/lib/fixtures/standards/**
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
import { forge, run } from "../../scripts/maintenance-scan-architecture/forge.fixtures.mjs";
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
    const on = await runLane(lane, { fake: forge({ open: 2, runs: [{ at: NOW - 2 * DAY, sha: "a".repeat(40) }] }), env: { DONE_JOB: lane === KINDS.scheduled ? "Scan" : "" } });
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
  const under = await runLane(KINDS.issue, { block, fake: forge({ open: 1, pulls: 5 }) });
  assert.deepEqual([under.outputs.proceed, under.outputs.open], ["true", "1"], "the default open-kind counts issues only");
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
  const runs = [{ at: NOW - 2 * DAY, sha: "1".repeat(40), scan: "skipped" }, { at: NOW - 2 * DAY, sha: "2".repeat(40) }];
  const due = await runLane(lane, { block: { "every-days": 3 }, fake: forge({ runs }), env: { DONE_JOB: "Scan" } });
  assert.deepEqual([due.outputs.proceed, due.outputs.cause], ["false", "not-due"]);
  assert.deepEqual(JSON.parse(due.outputs["last-run"]), { at: NOW - 2 * DAY, sha: "2".repeat(40), run: run(1, runs[1]).id }, "the newest run whose Scan job succeeded");
  const dispatch = { DONE_JOB: "Scan", EVENT_NAME: "workflow_dispatch", FORCE: "true" };
  assert.equal((await runLane(lane, { block: { "every-days": 3 }, fake: forge({ runs }), env: dispatch })).outputs.proceed, "true");
  assert.equal((await runLane(lane, { block: { enabled: false }, fake: forge({ runs }), env: dispatch })).outputs.proceed, "true");
  assert.equal((await runLane(lane, { block: { enabled: false }, env: { ...dispatch, EVENT_NAME: "schedule" } })).outputs.cause, "lane-off", "a schedule run never reads force");
  assert.equal((await runLane(lane, { block: { "max-open": 5, "open-label": "source: x" }, fake: forge({ open: 5 }), env: dispatch })).outputs.cause, "at-cap");
  assert.equal((await runLane(lane, { block: { "every-days": 2 }, fake: forge({ runs }), env: { DONE_JOB: "Scan" } })).outputs.proceed, "true");
});

test("a block the gate cannot read stops the lane lane-off, as ADR 0049 has a switch it cannot read stop it", async () => {
  const cases = {
    "no block": { lane: "maintenance-unknown-lane" },
    "a config the schema rejects": { lane: KINDS.issue, block: { enabled: "no" } },
    "unparsable yaml": { lane: KINDS.issue, config: "lanes: [\n" },
    "max-open with no label": { lane: KINDS.issue, block: { "max-open": 3 } },
    "an unknown open-kind": { lane: KINDS.issue, block: { "max-open": 3, "open-label": "x", "open-kind": "pulls" } },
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
const REST_CLIENT_PATHS = [".github/scripts/lib/github-rest.mjs", ".github/actions/log-api-budget/rate-guard.mjs"];

test("every job whose gate reads a lane block installs resolve-config's packages and downloads standards first, and checks out what it reads", () => {
  const gates = {};
  for (const file of readdirSync(WORKFLOWS).filter((name) => name.endsWith(".yml"))) {
    for (const [id, job] of Object.entries(workflow(file).jobs ?? {})) {
      const steps = job.steps ?? [];
      const at = steps.findIndex((step) => /actions\/check-kill-switch$/.test(step.uses ?? "") && step.with?.lane);
      if (at === -1) continue;
      gates[`${file} ${id}`] = steps[at].with.lane;
      const before = steps.slice(0, at);
      assert.ok(before.some((step) => /npm ci .*--prefix \.base\/\.github\/actions\/resolve-config$/.test(step.run ?? "")), `${file} ${id} installs resolve-config's packages`);
      const standards = before.find((step) => /download-standards@/.test(step.uses ?? ""));
      assert.ok(standards && steps[at].with["standards-path"] === `\${{ steps.${standards.id}.outputs.path }}`, `${file} ${id} passes its standards checkout`);
      const sparse = before.find((step) => /actions\/checkout@/.test(step.uses ?? ""))?.with?.["sparse-checkout"];
      if (sparse === undefined) continue;
      const entries = sparse.split("\n").map((entry) => entry.trim().replace(/^\//, "")).filter(Boolean);
      const reads = steps[at].with["done-job"] || CONFIG.lanes[steps[at].with.lane]?.["max-open"] !== undefined;
      for (const needed of [...LANE_PATHS, ...(reads ? REST_CLIENT_PATHS : [])]) assert.ok(entries.some((entry) => needed.startsWith(entry)), `${file} ${id}: its sparse checkout lists ${needed}`);
    }
  }
  assert.deepEqual(gates, LANE_GATES);
});

const LANE_GATES = {
  "maintenance-audit-lane-runs.yml collect": "maintenance-audit-lane-runs",
  "maintenance-measure-skill-edit.yml check-inputs": "maintenance-measure-skill-edit",
  "maintenance-scan-architecture.yml gate": "maintenance-scan-architecture",
  "maintenance-tidy-code-upkeep.yml select-areas": "maintenance-tidy-code-upkeep",
  "post-merge-test-mutation.yml check-range": "post-merge-test-mutation",
  "pr-merge.yml dispatch-post-merge-runs": "pr-merge",
  "pr-merge.yml enable-auto-merge": "pr-merge",
  "pr-merge.yml merge": "pr-merge",
  "pr-rate-merge-risk-leg.yml rate": "pr-rate-merge-risk",
  "pr-review-hosted.yml check-kill-switch": "pr-review-hosted",
  "pr-review-main.yml check-trigger": "pr-review-main",
  "pr-review-security-hosted.yml check-kill-switch": "pr-review-security-hosted",
  "pr-run-activity-read.yml check-broker": "${{ inputs.lane }}",
  "pr-run-plugin-evals-leg.yml run-eval": "${{ inputs.lane-block }}",
  "pr-run-plugin-evals.yml check-trigger": "pr-run-plugin-evals",
  "pr-run-plugin-evals.yml compare-prepare": "pr-run-plugin-evals",
  "pr-verify.yml check-intent": "pr-verify",
  "pr-verify.yml check-intent-fallback": "pr-verify",
  "pr-verify.yml check-intent-subscription": "pr-verify",
  "upstream-apply-changelog.yml select-release": "upstream-apply-changelog",
  "work-prototype-issue.yml gate": "work-prototype-issue",
  "work-unblock.yml label-unblocked": "work-unblock",
  "work-unblock.yml publish-lane-level": "work-unblock",
};
const PR_UNBLOCK_MODEL_LANES = ["pr-unblock-resolve-conflicts", "pr-unblock-address-feedback", "pr-unblock-review-dependency", "pr-unblock-fix-ci"];
const PR_UNBLOCK_SCRIPT_LANES = ["pr-unblock-sync-shared-copies", "pr-unblock-fix-test-scope"];
const PR_UNBLOCK_LANES = [...PR_UNBLOCK_MODEL_LANES, ...PR_UNBLOCK_SCRIPT_LANES];
const READ_RUNNER_LANES = ["intake-triage", "pr-refine", "pr-unblock", ...PR_UNBLOCK_MODEL_LANES, "work-resolve-issue"];
const UNWIRED = {
  ...Object.fromEntries(PR_UNBLOCK_SCRIPT_LANES.map((lane) => [lane, "it runs no model and calls no read runner: its select job reads only the global lane switches, as pr-unblock.yml's run of the same activity does"])),
  "pr-require-checks": "it runs no model and has no kill-switch gate: CI Status is a required check, and stopping it would block every merge",
};

test("the eval leg reads the evals lane's block on both of pr-run-plugin-evals' leg calls, and no other caller passes one", () => {
  const { jobs } = workflow("pr-run-plugin-evals.yml");
  assert.deepEqual([jobs["run-eval"].with["lane-block"], jobs["run-eval-subscription"].with["lane-block"]], ["pr-run-plugin-evals", "pr-run-plugin-evals"]);
  for (const job of Object.values(workflow("maintenance-measure-skill-edit-pass.yml").jobs)) assert.equal(job.with?.["lane-block"], undefined);
  const steps = workflow("pr-run-plugin-evals-leg.yml").jobs["run-eval"].steps;
  const install = steps.find((step) => /npm ci .*resolve-config$/.test(step.run ?? ""));
  assert.equal(install.if, "inputs.lane-block != ''", "a caller with no block installs nothing more");
  assert.match(steps.find((step) => step.id === "standards").if, /\|\| inputs\.lane-block != ''$/);
});

test("every lane with a workflow here has a gate that reads its block, or a recorded reason it has none", () => {
  const rules = JSON.parse(readFileSync(path.join(REPO, ".github/actions/resolve-config/lane-rules.json"), "utf8"));
  const read = new Set([...Object.values(LANE_GATES).filter((lane) => !lane.includes("${{")), ...READ_RUNNER_LANES]);
  for (const lane of Object.keys(rules).filter((id) => readdirSync(WORKFLOWS).includes(`${id}.yml`))) {
    assert.ok(read.has(lane) !== Object.hasOwn(UNWIRED, lane), `${lane}: read by a gate, or recorded unwired, never both or neither`);
  }
});

test("the shipped lanes: every block is on, and the merge-started model lanes cap at wip.held-cap; the scan caps per scan entry in its own gate", () => {
  const capped = {};
  for (const lane of Object.keys(CONFIG.lanes)) {
    const settings = laneSettings(CONFIG, lane);
    assert.equal(settings.enabled, true, lane);
    if (settings.maxOpen !== null) capped[lane] = [settings.maxOpen, settings.openLabel, settings.openKind];
  }
  const held = [CONFIG.wip["held-cap"], "needs-human", "all"];
  assert.deepEqual(capped, Object.fromEntries(["pr-unblock", ...PR_UNBLOCK_LANES, "post-merge-test-mutation"].map((lane) => [lane, held])));
});

for (const lane of ["pr-unblock", "pr-unblock-fix-ci", "post-merge-test-mutation"]) {
  test(`${lane} stops at-cap once its open-label count of issues and pull requests reaches its shipped max-open, and runs under it`, async () => {
    const cap = CONFIG.lanes[lane]["max-open"];
    const at = await runLane(lane, { fake: forge({ open: cap - 1, pulls: 1 }) });
    assert.deepEqual([at.outputs.proceed, at.outputs.cause, at.outputs.open], ["false", "at-cap", String(cap)]);
    assert.match(at.calls[0], /\/repos\/o\/r\/issues\?state=open&labels=needs-human&/);
    const pullsOnly = await runLane(lane, { fake: forge({ open: 0, pulls: cap }) });
    assert.deepEqual([pullsOnly.outputs.proceed, pullsOnly.outputs.cause, pullsOnly.outputs.open], ["false", "at-cap", String(cap)], "escalated pull requests alone reach the cap");
    const under = await runLane(lane, { fake: forge({ open: cap - 2, pulls: 1 }) });
    assert.deepEqual([under.outputs.proceed, under.outputs.cause, under.outputs.open], ["true", "ok", String(cap - 1)]);
  });
}

test("lanes.pr-unblock.enabled false stops each pr-unblock-<activity> lane lane-off and names the family block; it stops no other lane, and a member's own block stops only that member", async () => {
  const withBlocks = (blocks) => {
    const doc = structuredClone(CONFIG);
    for (const [lane, block] of Object.entries(blocks)) doc.lanes[lane] = { ...doc.lanes[lane], ...block };
    return stringify(doc);
  };
  const quiet = () => forge({ open: 0 });
  const familyOff = withBlocks({ "pr-unblock": { enabled: false }, "pr-unblock-fix-ci": { enabled: true } });
  for (const lane of PR_UNBLOCK_LANES) {
    const off = await runLane(lane, { config: familyOff, fake: quiet() });
    assert.deepEqual([off.outputs.proceed, off.outputs.cause, off.outputs.enabled, off.calls], ["false", "lane-off", "false", []], lane);
    assert.ok(off.lines.includes("::notice title=lane-gate::lanes.pr-unblock.enabled is false, so the lane stops (cause lane-off)"), off.lines.join("\n"));
  }
  for (const lane of ["pr-refine", "pr-merge", "intake-triage"]) {
    assert.deepEqual((await runLane(lane, { config: familyOff, fake: quiet() })).outputs.cause, "ok", lane);
  }
  const on = await runLane("pr-unblock-fix-ci", { config: withBlocks({ "pr-unblock": { enabled: true }, "pr-unblock-fix-ci": { enabled: true } }), fake: quiet() });
  assert.deepEqual([on.outputs.proceed, on.outputs.cause, on.outputs.enabled], ["true", "ok", "true"]);
  const memberOff = withBlocks({ "pr-unblock-fix-ci": { enabled: false } });
  const member = await runLane("pr-unblock-fix-ci", { config: memberOff, fake: quiet() });
  assert.ok(member.lines.includes("::notice title=lane-gate::lanes.pr-unblock-fix-ci.enabled is false, so the lane stops (cause lane-off)"), member.lines.join("\n"));
  for (const lane of ["pr-unblock", "pr-unblock-resolve-conflicts"]) {
    assert.equal((await runLane(lane, { config: memberOff, fake: quiet() })).outputs.cause, "ok", lane);
  }
});

test("the mutation lane's cap is read before its first model step: every model job needs Check Range to proceed", () => {
  const { jobs } = workflow("post-merge-test-mutation.yml");
  assert.equal(killStep(jobs["check-range"]).with.lane, "post-merge-test-mutation");
  const range = jobs["check-range"].steps.find((step) => step.id === "range");
  assert.equal(range.if, "steps.kill.outputs.proceed == 'true'", "proceed is written only past the gate");
  for (const id of ["check-key-credit", "generate", "generate-subscription", "generate-fallback", "run-mutants"]) {
    assert.match(jobs[id].if, /needs\.check-range\.outputs\.proceed == 'true'/, id);
  }
  for (const id of ["triage", "triage-subscription", "triage-fallback"]) assert.ok([jobs[id].needs].flat().includes("run-mutants"), id);
});

test("each pr-unblock model lane's cap is read before its first model step: each read-runner call in its workflow passes its own lane to the gate", () => {
  for (const lane of ["pr-unblock", ...PR_UNBLOCK_MODEL_LANES]) {
    const calls = Object.entries(workflow(`${lane}.yml`).jobs).filter(([, job]) => job.uses === "./.github/workflows/pr-run-activity-read.yml");
    assert.ok(calls.length > 0, lane);
    for (const [id, job] of calls) assert.equal(job.with.lane, lane, `${lane} ${id}`);
  }
});

test("a gate counting open-kind all holds pull-requests read, since the issues listing returns a pull request only to a token that may read it", () => {
  const lanesOf = { "${{ inputs.lane }}": READ_RUNNER_LANES, "${{ inputs.lane-block }}": ["pr-run-plugin-evals"] };
  const needing = [];
  for (const [at, lane] of Object.entries(LANE_GATES)) {
    if (!(lanesOf[lane] ?? [lane]).some((id) => CONFIG.lanes[id]?.["open-kind"] === "all")) continue;
    const [file, id] = at.split(" ");
    needing.push(at);
    assert.ok(["read", "write"].includes(workflow(file).jobs[id].permissions?.["pull-requests"]), `${at} holds pull-requests read`);
  }
  assert.deepEqual(needing, ["post-merge-test-mutation.yml check-range", "pr-run-activity-read.yml check-broker"]);
});
