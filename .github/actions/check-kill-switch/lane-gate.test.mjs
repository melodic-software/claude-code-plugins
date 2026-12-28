// test-scope: .github/automation-lanes.json scripts/ci-deps/package.json .github/workflows/*.yml scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { copyFileSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

import { REPO_ROOT } from "../../scripts/lib/github-repo-root.mjs";
import { ciDepsRequire, tempDir } from "../../scripts/lib/github-test-helpers.mjs";
import { expandOptionsJson } from "../../scripts/lib/workflow-text.mjs";
import { main } from "./check-kill-switch.mjs";
import { readOutputs } from "./fixtures/read-outputs.mjs";
import { forge, run } from "./forge.fixtures.mjs";
import { laneGate, laneSettings, stopNotice } from "./lane-gate.mjs";

const { parse } = ciDepsRequire()("yaml");
const REPO = REPO_ROOT;
const CONFIG = JSON.parse(readFileSync(path.join(REPO, ".github/automation-lanes.json"), "utf8"));
const WORKFLOWS = path.join(REPO, ".github/workflows");
const NOW = Date.parse("2026-11-26T07:41:00Z");
const DAY = 86_400_000;
const OFF = { KILL_SWITCH_VALUE: "true", REPO_KILL_SWITCH_VALUE: "true" };

const KINDS = { "pull-request": "pr-run-plugin-evals", issue: "upstream-apply-changelog" };

async function runLane(lane, { block = {}, config, env = {}, fake = forge() } = {}) {
  const dir = tempDir("lane-gate-");
  try {
    const doc = structuredClone(CONFIG);
    if (Object.keys(block).length > 0) {
      doc.lanes[lane] = { ...doc.lanes[lane], ...block };
    }
    mkdirSync(path.join(dir, ".github"), { recursive: true });
    writeFileSync(
      path.join(dir, ".github/automation-lanes.json"),
      config ?? JSON.stringify(doc, null, 2),
    );
    const output = path.join(dir, "output");
    writeFileSync(output, "");
    const lines = [];
    await main(
      {
        GITHUB_OUTPUT: output,
        ...OFF,
        LANE: lane,
        BASE_PATH: dir,
        REPOSITORY: "o/r",
        EVENT_NAME: "schedule",
        ...env,
      },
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
    assert.deepEqual(
      [off.outputs.proceed, off.outputs.reason, off.outputs.cause, off.outputs.enabled, off.calls],
      ["false", "kill-switch", "lane-off", "false", []],
    );
    assert.ok(
      off.lines.includes(
        `::notice title=lane-gate::lanes.${lane}.enabled is false, so the lane stops (cause lane-off)`,
      ),
      off.lines.join("\n"),
    );
    assert.ok(
      off.lines.includes(
        '::notice title=stop-record::{"pool":null,"cause":"lane-off","reset":null}',
      ),
    );
    const on = await runLane(lane, {
      fake: forge({ open: 2, runs: [{ at: NOW - 2 * DAY, sha: "a".repeat(40) }] }),
      env: { DONE_JOB: "" },
    });
    assert.deepEqual(
      [on.outputs.proceed, on.outputs.cause, on.outputs.enabled],
      ["true", "ok", "true"],
    );
  });
}

test("the gate run as its action runs it, with a lane, reads the block and exits 0", () => {
  const dir = tempDir("lane-gate-cli-");
  try {
    const doc = structuredClone(CONFIG);
    doc.lanes["pr-run-plugin-evals"].enabled = false;
    mkdirSync(path.join(dir, ".github"), { recursive: true });
    writeFileSync(path.join(dir, ".github/automation-lanes.json"), JSON.stringify(doc, null, 2));
    const output = path.join(dir, "output");
    writeFileSync(output, "");
    const env = {
      PATH: process.env.PATH,
      GITHUB_OUTPUT: output,
      ...OFF,
      LANE: "pr-run-plugin-evals",
      BASE_PATH: dir,
    };
    const result = spawnSync(
      process.execPath,
      [fileURLToPath(new URL("./check-kill-switch.mjs", import.meta.url))],
      { env, encoding: "utf8", timeout: 30_000 },
    );
    assert.equal(result.status, 0, result.stderr);
    assert.deepEqual(
      [readOutputs(readFileSync(output, "utf8")).cause, result.stdout.includes("cause=lane-off")],
      ["lane-off", true],
    );
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a switch that stops the lane stops it whatever the block says, and the block is never read", async () => {
  for (const env of [{ KILL_SWITCH_VALUE: "false" }, { REPO_KILL_SWITCH_VALUE: "" }]) {
    const { outputs } = await runLane(KINDS["pull-request"], { block: { enabled: true }, env });
    assert.deepEqual(
      [outputs.proceed, outputs.cause, outputs.enabled],
      ["false", "switch", ""],
      JSON.stringify(env),
    );
  }
});

test("a lane at its max-open stops at-cap; under it the lane proceeds with the count", async () => {
  const block = { "max-open": 2, "open-label": "source: x" };
  const at = await runLane(KINDS.issue, { block, fake: forge({ open: 2 }) });
  assert.deepEqual(
    [at.outputs.proceed, at.outputs.cause, at.outputs.open, at.outputs["max-open"]],
    ["false", "at-cap", "2", "2"],
  );
  assert.match(at.calls[0], /\/repos\/o\/r\/issues\?state=open&labels=source%3A%20x&/);
  const under = await runLane(KINDS.issue, { block, fake: forge({ open: 1, pulls: 5 }) });
  assert.deepEqual(
    [under.outputs.proceed, under.outputs.open],
    ["true", "1"],
    "the default open-kind counts issues only",
  );
  const zero = await runLane(KINDS.issue, { block: { ...block, "max-open": 0 } });
  assert.deepEqual(
    [zero.outputs.cause, zero.calls],
    ["at-cap", []],
    "max-open 0 stops before any read",
  );
  const failing = await runLane(KINDS.issue, {
    block,
    fake: {
      calls: [],
      call: async () => {
        throw new Error("HTTP 502");
      },
    },
  });
  assert.equal(failing.outputs.cause, "at-cap", "an open count that cannot be read stops the lane");
});

test("an unset max-open is no cap: the lane reads no count however many items are open", async () => {
  const { outputs, calls } = await runLane(KINDS["pull-request"], { fake: forge({ open: 500 }) });
  assert.deepEqual(
    [outputs.proceed, outputs["max-open"], outputs.open, calls],
    ["true", "", "", []],
  );
});

test("the scheduled scan's gate helper respects every-days, force and at-cap", async () => {
  const lane = KINDS.issue;
  const runs = [
    { at: NOW - 2 * DAY, sha: "1".repeat(40), scan: "skipped" },
    { at: NOW - 2 * DAY, sha: "2".repeat(40) },
  ];
  const due = await runLane(lane, {
    block: { "every-days": 3 },
    fake: forge({ runs }),
    env: { DONE_JOB: "Scan" },
  });
  assert.deepEqual([due.outputs.proceed, due.outputs.cause], ["false", "not-due"]);
  assert.deepEqual(
    JSON.parse(due.outputs["last-run"]),
    { at: NOW - 2 * DAY, sha: "2".repeat(40), run: run(1, runs[1]).id },
    "the newest run whose Scan job succeeded",
  );
  const dispatch = { DONE_JOB: "Scan", EVENT_NAME: "workflow_dispatch", FORCE: "true" };
  assert.equal(
    (await runLane(lane, { block: { "every-days": 3 }, fake: forge({ runs }), env: dispatch }))
      .outputs.proceed,
    "true",
  );
  assert.equal(
    (await runLane(lane, { block: { enabled: false }, fake: forge({ runs }), env: dispatch }))
      .outputs.proceed,
    "true",
  );
  assert.equal(
    (
      await runLane(lane, {
        block: { enabled: false },
        env: { ...dispatch, EVENT_NAME: "schedule" },
      })
    ).outputs.cause,
    "lane-off",
    "a schedule run never reads force",
  );
  assert.equal(
    (
      await runLane(lane, {
        block: { "max-open": 5, "open-label": "source: x" },
        fake: forge({ open: 5 }),
        env: dispatch,
      })
    ).outputs.cause,
    "at-cap",
  );
  assert.equal(
    (
      await runLane(lane, {
        block: { "every-days": 2 },
        fake: forge({ runs }),
        env: { DONE_JOB: "Scan" },
      })
    ).outputs.proceed,
    "true",
  );
});

test("a block the gate cannot read stops the lane lane-off, as the isolation ladder has a switch it cannot read stop it", async () => {
  const cases = {
    "no block": { lane: "maintenance-unknown-lane" },
    "a config with a non-boolean enabled": { lane: KINDS.issue, block: { enabled: "no" } },
    "unparsable json": { lane: KINDS.issue, config: "{ bad json" },
    "max-open with no label": { lane: KINDS.issue, block: { "max-open": 3 } },
    "an unknown open-kind": {
      lane: KINDS.issue,
      block: { "max-open": 3, "open-label": "x", "open-kind": "pulls" },
    },
  };
  for (const [label, { lane, ...options }] of Object.entries(cases)) {
    const { outputs, lines } = await runLane(lane, options);
    assert.deepEqual(
      [outputs.proceed, outputs.cause, outputs.enabled],
      ["false", "lane-off", ""],
      label,
    );
    assert.ok(
      lines.some((line) => line.startsWith("::warning title=lane-gate::")),
      label,
    );
  }
  assert.throws(() => laneSettings({ lanes: { a: { "max-open": 1 } } }, "a"), /open-label/);
});

test("a gate with no lane reads no block and writes no lane outputs", async () => {
  const dir = tempDir("lane-gate-");
  try {
    const output = path.join(dir, "output");
    writeFileSync(output, "");
    await main({ GITHUB_OUTPUT: output, ...OFF }, { log: () => {} });
    assert.deepEqual(readOutputs(readFileSync(output, "utf8")), {
      proceed: "true",
      reason: "ok",
      cause: "ok",
      reset: "",
    });
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

const parsed = new Map();
function workflow(file) {
  if (!parsed.has(file)) parsed.set(file, parse(readFileSync(path.join(WORKFLOWS, file), "utf8")));
  return parsed.get(file);
}

function* gateJobs(counts = () => true) {
  for (const file of readdirSync(WORKFLOWS).filter((name) => name.endsWith(".yml"))) {
    for (const [id, job] of Object.entries(workflow(file).jobs ?? {})) {
      const steps = job.steps ?? [];
      const at = steps.findIndex(
        (step) => /actions\/check-kill-switch$/.test(step.uses ?? "") && counts(step),
      );
      if (at !== -1) yield { file, id, steps, at };
    }
  }
}

const KILL_SWITCH_PATHS = [
  ".github/scripts/lib/github-request-core.mjs",
  ".github/scripts/lib/retry-core.mjs",
  ".github/scripts/lib/standards-github-api-client/github-request-core.mjs",
  ".github/scripts/lib/standards-github-api-client/retry-core.mjs",
];
const LANE_PATHS = [
  ".github/automation-lanes.json",
  ".github/scripts/lib/lane-config.mjs",
  ".github/scripts/lib/step-runtime.mjs",
  ".github/scripts/lib/github-client.mjs",
  ".github/scripts/lib/standards-github-api-client/github-client-core.mjs",
  ...KILL_SWITCH_PATHS,
];
const REST_CLIENT_PATHS = [
  ".github/scripts/lib/github-rest.mjs",
  ".github/actions/log-api-budget/rate-guard.mjs",
  ".github/actions/log-api-budget/rate-limits.mjs",
  ".github/actions/log-api-budget/rate-limit-classify.mjs",
];

function sparseCheckoutEntries(steps, at) {
  const before = steps.slice(0, at);
  const sparse = before.find((step) => /actions\/checkout@/.test(step.uses ?? ""))?.with?.[
    "sparse-checkout"
  ];
  if (sparse === undefined) return null;
  return sparse
    .split("\n")
    .map((entry) => entry.trim().replace(/^\//, ""))
    .filter(Boolean);
}

function assertSparseCheckoutLists({ file, id, steps, at }, paths) {
  const entries = sparseCheckoutEntries(steps, at);
  if (entries === null) return;
  for (const needed of paths) {
    assert.ok(
      entries.some((entry) => needed.startsWith(entry)),
      `${file} ${id}: its sparse checkout lists ${needed}`,
    );
  }
}

test("every job that calls actions/check-kill-switch checks out its request-core helpers", () => {
  let jobsSeen = 0;
  for (const gated of gateJobs()) {
    jobsSeen += 1;
    assertSparseCheckoutLists(gated, KILL_SWITCH_PATHS);
  }
  assert.ok(jobsSeen > 0, "expected at least one workflow job invoking actions/check-kill-switch");
});

test("checkBudget rejects loudly when github-request-core.mjs is missing instead of failing open", async () => {
  const dir = tempDir("kill-switch-missing-core-");
  try {
    const actionDir = path.join(dir, ".github/actions/check-kill-switch");
    mkdirSync(actionDir, { recursive: true });
    for (const file of [
      "check-kill-switch.mjs",
      "budget-policy.mjs",
      "projection.mjs",
      "stop-record.mjs",
    ]) {
      copyFileSync(
        fileURLToPath(new URL(`./${file}`, import.meta.url)),
        path.join(actionDir, file),
      );
    }
    const isolated = await import(
      pathToFileURL(path.join(actionDir, "check-kill-switch.mjs")).href
    );
    await assert.rejects(
      () => isolated.checkBudget({ token: "t", share: 0.1 }),
      (err) =>
        err?.code === "ERR_MODULE_NOT_FOUND" &&
        /github-request-core\.mjs/.test(String(err.message)),
    );
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("every job whose gate reads a lane block checks out what it reads", () => {
  const gates = {};
  const optionsOf = (step) => expandOptionsJson({ ...(step.with ?? {}) });
  for (const gated of gateJobs((step) => optionsOf(step).lane)) {
    const options = optionsOf(gated.steps[gated.at]);
    gates[`${gated.file} ${gated.id}`] = options.lane;
    const reads = options["done-job"] || CONFIG.lanes[options.lane]?.["max-open"] !== undefined;
    assertSparseCheckoutLists(gated, [...LANE_PATHS, ...(reads ? REST_CLIENT_PATHS : [])]);
  }
  assert.deepEqual(gates, LANE_GATES);
});

const LANE_GATES = {
  "on-claude-code-release.yml select-release": "on-claude-code-release",
  "pr-run-plugin-evals-leg.yml run-eval": "${{ inputs.lane-block }}",
  "pr-run-plugin-evals.yml compare-prepare": "pr-run-plugin-evals",
  "_upstream-apply-changelog-select.yml select-release": "upstream-apply-changelog",
};
const UNWIRED = {
  "pr-require-checks":
    "it runs no model and has no kill-switch gate: CI Status is a required check, and stopping it would block every merge",
};

test("the eval leg reads the evals lane's block on both of pr-run-plugin-evals' leg calls, and no other caller passes one", () => {
  const { jobs } = workflow("pr-run-plugin-evals.yml");
  assert.deepEqual(
    [jobs["run-eval"].with["lane-block"], jobs["run-eval-subscription"].with["lane-block"]],
    ["pr-run-plugin-evals", "pr-run-plugin-evals"],
  );
  for (const job of Object.values(workflow("_measure-skill-edit-pass.yml").jobs))
    assert.equal(job.with?.["lane-block"], undefined);
  const steps = workflow("pr-run-plugin-evals-leg.yml").jobs["run-eval"].steps;
  assert.equal(
    steps.find((step) => /npm ci .*resolve-config$/.test(step.run ?? "")),
    undefined,
    "the eval leg does not install resolve-config",
  );
  assert.equal(
    steps.find((step) => step.id === "standards").if,
    "inputs.mode == 'suite' && steps.opts.outputs.event-name == 'workflow_dispatch'",
  );
});

test("every lane with a workflow here has a gate that reads its block, or a recorded reason it has none", () => {
  const lanes = new Set([...Object.keys(CONFIG.lanes), ...Object.keys(UNWIRED)]);
  const read = new Set(Object.values(LANE_GATES).filter((lane) => !lane.includes("${{")));
  for (const lane of [...lanes].filter((id) => readdirSync(WORKFLOWS).includes(`${id}.yml`))) {
    assert.ok(
      read.has(lane) !== Object.hasOwn(UNWIRED, lane),
      `${lane}: read by a gate, or recorded unwired, never both or neither`,
    );
  }
});

test("the shipped lanes: every block is on, and parked needs-human items do not cap pr-unblock or on-mutation-tests; the scan caps per scan entry in its own gate", () => {
  const capped = {};
  for (const lane of Object.keys(CONFIG.lanes)) {
    const settings = laneSettings(CONFIG, lane);
    assert.equal(settings.enabled, true, lane);
    if (settings.maxOpen !== null)
      capped[lane] = [settings.maxOpen, settings.openLabel, settings.openKind];
  }
  assert.deepEqual(capped, {});
});

for (const lane of ["pr-run-plugin-evals"]) {
  test(`${lane} proceeds even when many needs-human items are open, and still honors an explicit max-open block`, async () => {
    const uncapped = await runLane(lane, { fake: forge({ open: 20, pulls: 20 }) });
    assert.deepEqual(
      [uncapped.outputs.proceed, uncapped.outputs.cause, uncapped.calls],
      ["true", "ok", []],
    );
    const block = { "max-open": 10, "open-label": "needs-human", "open-kind": "all" };
    const at = await runLane(lane, { block, fake: forge({ open: 9, pulls: 1 }) });
    assert.deepEqual(
      [at.outputs.proceed, at.outputs.cause, at.outputs.open],
      ["false", "at-cap", "10"],
    );
    assert.match(at.calls[0], /\/repos\/o\/r\/issues\?state=open&labels=needs-human&/);
    const pullsOnly = await runLane(lane, { block, fake: forge({ open: 0, pulls: 10 }) });
    assert.deepEqual(
      [pullsOnly.outputs.proceed, pullsOnly.outputs.cause, pullsOnly.outputs.open],
      ["false", "at-cap", "10"],
      "escalated pull requests alone reach an explicit cap",
    );
    const under = await runLane(lane, { block, fake: forge({ open: 8, pulls: 1 }) });
    assert.deepEqual(
      [under.outputs.proceed, under.outputs.cause, under.outputs.open],
      ["true", "ok", "9"],
    );
  });
}

test("a lane's own block stops only that lane", async () => {
  const withBlocks = (blocks) => {
    const doc = structuredClone(CONFIG);
    for (const [lane, block] of Object.entries(blocks))
      doc.lanes[lane] = { ...(doc.lanes[lane] ?? { enabled: true }), ...block };
    return JSON.stringify(doc, null, 2);
  };
  const quiet = () => forge({ open: 0 });
  const memberOff = withBlocks({
    "pr-run-plugin-evals": { enabled: false },
    "upstream-apply-changelog": { enabled: true },
  });
  const member = await runLane("pr-run-plugin-evals", { config: memberOff, fake: quiet() });
  assert.ok(
    member.lines.includes(
      "::notice title=lane-gate::lanes.pr-run-plugin-evals.enabled is false, so the lane stops (cause lane-off)",
    ),
    member.lines.join("\n"),
  );
  assert.deepEqual(
    [member.outputs.proceed, member.outputs.cause, member.outputs.enabled, member.calls],
    ["false", "lane-off", "false", []],
  );
  assert.equal(
    (await runLane("upstream-apply-changelog", { config: memberOff, fake: quiet() })).outputs.cause,
    "ok",
  );
});

test("a gate counting open-kind all holds pull-requests read, since the issues listing returns a pull request only to a token that may read it", () => {
  const lanesOf = { "${{ inputs.lane-block }}": ["pr-run-plugin-evals"] };
  const needing = [];
  for (const [at, lane] of Object.entries(LANE_GATES)) {
    if (!(lanesOf[lane] ?? [lane]).some((id) => CONFIG.lanes[id]?.["open-kind"] === "all"))
      continue;
    const [file, id] = at.split(" ");
    needing.push(at);
    assert.ok(
      ["read", "write"].includes(workflow(file).jobs[id].permissions?.["pull-requests"]),
      `${at} holds pull-requests read`,
    );
  }
  assert.deepEqual(needing, []);
});

test("laneGate stops a scheduled lane on a recorded failed head SHA until main advances or workflow_dispatch overrides", async () => {
  const sha1 = "a".repeat(40);
  const sha2 = "b".repeat(40);
  const sha3 = "d".repeat(40);
  const mainRun = { head_branch: "main", repository_id: 1, head_repository_id: 1 };
  const byName = new Map([
    [
      `on-scan-architecture-failed-${sha1}`,
      [
        { expired: true, workflow_run: mainRun },
        { expired: false, workflow_run: { ...mainRun, head_branch: "feat/x" } },
        { expired: false, workflow_run: mainRun },
      ],
    ],
    [
      `on-scan-architecture-failed-${sha3}`,
      [
        { expired: true, workflow_run: mainRun },
        { expired: false, workflow_run: { ...mainRun, head_branch: "feat/x" } },
      ],
    ],
    [
      `on-mutation-tests-failed-${sha2}`,
      [{ expired: false, workflow_run: { ...mainRun, head_repository_id: 9 } }],
    ],
  ]);
  const baseFake = forge({ open: 0, runs: [{ at: NOW - 2 * DAY, sha: "c".repeat(40) }] });
  const call = async (method, url) => {
    if (url.includes("/actions/artifacts?")) {
      const name = decodeURIComponent(/[?&]name=([^&]+)/.exec(url)[1]);
      const artifacts = byName.get(name) ?? [];
      return { total_count: artifacts.length, artifacts };
    }
    return baseFake.call(method, url);
  };

  const settings = laneSettings(
    { lanes: { "on-scan-architecture": { enabled: true, "every-days": 1 } } },
    "on-scan-architecture",
  );
  const gate = (overrides) =>
    laneGate({
      settings,
      force: false,
      call,
      repository: "o/r",
      workflow: "on-scan-architecture.yml",
      doneJob: "Scan",
      now: NOW,
      ...overrides,
    });
  const blocked = await gate({ failedHeadSha: sha1 });
  assert.equal(blocked.cause, "not-due");
  assert.equal(blocked.failedSha, sha1);
  assert.match(
    stopNotice(blocked.cause, "on-scan-architecture", settings, blocked),
    /already failed on a{40}; scheduled runs skip this head until main advances or manual workflow_dispatch overrides/,
  );

  const ignored = await gate({ failedHeadSha: sha3 });
  assert.equal(ignored.cause, null);

  const forkOnly = await gate({
    settings: laneSettings(
      { lanes: { "on-mutation-tests": { enabled: true } } },
      "on-mutation-tests",
    ),
    workflow: "on-mutation-tests.yml",
    doneJob: "Audit Complete",
    failedHeadSha: sha2,
  });
  assert.equal(forkOnly.cause, null);

  const moved = await gate({ failedHeadSha: sha2 });
  assert.equal(moved.cause, null);

  const manual = await gate({ failedHeadSha: "" });
  assert.equal(manual.cause, null);

  const forced = await gate({ force: true, failedHeadSha: sha1 });
  assert.equal(forced.cause, null);
});
