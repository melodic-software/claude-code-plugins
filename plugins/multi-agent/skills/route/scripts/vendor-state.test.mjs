import assert from "node:assert/strict";
import { spawn, spawnSync } from "node:child_process";
import {
  copyFileSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { hostname, tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

import { boardEntry, codexLeadRecords, makeFixture, rec, row } from "./lib/test-fixtures.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const STATE = join(here, "vendor-state.cjs");
const KEY = "codex:sparrow-1:1:high:coding";

const MODELS = {
  claude: {
    status: "ok",
    models: [
      {
        id: "kestrel-1",
        version: "1",
        efforts: ["medium", "high", "max"],
        default_effort: "medium",
      },
    ],
    default_model: "inherit",
    default_effort: "medium",
  },
  codex: {
    status: "ok",
    models: [
      {
        id: "sparrow-1",
        version: "1",
        efforts: ["low", "medium", "high", "xhigh"],
        default_effort: "high",
      },
    ],
    default_model: "sparrow-1",
    default_effort: "high",
  },
  gemini: {
    status: "ok",
    models: [{ id: "finch-1", version: "1" }],
    efforts: ["low", "medium", "high"],
    default_model: "finch-1",
    default_effort: "high",
  },
};

function makeTempDir(t, prefix = "vendor-state-test-") {
  const dir = mkdtempSync(join(tmpdir(), prefix));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  return dir;
}

function listFilesRecursive(dir) {
  if (!existsSync(dir)) return [];
  const out = [];
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    const full = join(dir, entry.name);
    if (entry.isDirectory()) out.push(...listFilesRecursive(full));
    else out.push(full);
  }
  return out;
}

function envWithoutPluginData(extra = {}) {
  const env = { ...process.env, ...extra };
  delete env.CLAUDE_PLUGIN_DATA;
  return env;
}

function runState(args, { env = envWithoutPluginData(), script = STATE } = {}) {
  const res = spawnSync(process.execPath, [script, ...args], { encoding: "utf8", env });
  let json = null;
  if (res.status === 0 && res.stdout.trim()) {
    json = JSON.parse(res.stdout);
  }
  return { code: res.status, stdout: res.stdout, stderr: res.stderr, json };
}

function runStateAsync(args, { env = envWithoutPluginData(), script = STATE } = {}) {
  return new Promise((resolve, reject) => {
    const child = spawn(process.execPath, [script, ...args], {
      env,
      stdio: ["ignore", "pipe", "pipe"],
    });
    let stdout = "";
    let stderr = "";
    child.stdout.on("data", (chunk) => {
      stdout += chunk.toString();
    });
    child.stderr.on("data", (chunk) => {
      stderr += chunk.toString();
    });
    child.on("error", reject);
    child.on("close", (code) => {
      let json = null;
      if (code === 0 && stdout.trim()) {
        try {
          json = JSON.parse(stdout);
        } catch {
          json = null;
        }
      }
      resolve({ code, stdout, stderr, json });
    });
  });
}

function writeSettings(dir, vendors) {
  const file = join(dir, `settings-${Math.random().toString(16).slice(2)}.json`);
  writeFileSync(file, JSON.stringify({ vendors }, null, 2));
  return file;
}

function trialSetup(t, vendors) {
  const dataDir = makeTempDir(t);
  const cfgDir = makeTempDir(t);
  return { dataDir, cfgDir, settingsPath: writeSettings(cfgDir, vendors) };
}

function recordArgs({ settingsPath, dataDir }, verdict, ...extra) {
  return [
    "record",
    "--key",
    KEY,
    "--verdict",
    verdict,
    ...extra,
    "--settings",
    settingsPath,
    "--data-dir",
    dataDir,
  ];
}

function runDecideFixture(t, options) {
  return makeFixture(t, { models: MODELS, env: envWithoutPluginData(), ...options });
}

test("D15: foreign CLAUDE_PLUGIN_DATA is refused with exit 2 and writes nothing", (t) => {
  const dir = makeTempDir(t);
  const foreignDir = join(dir, "external-agents-marketplace");
  mkdirSync(foreignDir, { recursive: true });
  const res = runState(["outcome", "--key", KEY], {
    env: { ...process.env, CLAUDE_PLUGIN_DATA: foreignDir },
  });
  assert.equal(res.code, 2);
  assert.match(res.stderr, /CLAUDE_PLUGIN_DATA|another plugin|multi-agent-/i);
  assert.deepEqual(listFilesRecursive(foreignDir), []);

  const resUnset = runState(["outcome", "--key", KEY]);
  assert.equal(resUnset.code, 2);
  assert.match(resUnset.stderr, /CLAUDE_PLUGIN_DATA/i);
});

test("D15: own CLAUDE_PLUGIN_DATA works when uninstalled; install path wins over foreign CLAUDE_PLUGIN_DATA", (t) => {
  const dir = makeTempDir(t);
  const ownDir = join(dir, "multi-agent-example");
  mkdirSync(ownDir, { recursive: true });
  const resOwn = runState(["outcome", "--key", KEY], {
    env: { ...process.env, CLAUDE_PLUGIN_DATA: ownDir },
  });
  assert.equal(resOwn.code, 0, resOwn.stderr);
  assert.equal(resOwn.json.result, "none");

  const installedScript = join(
    dir,
    "plugins",
    "cache",
    "acme-mkt",
    "multi-agent",
    "1.0.0",
    "skills",
    "route",
    "scripts",
    "vendor-state",
  );
  mkdirSync(dirname(installedScript), { recursive: true });
  copyFileSync(STATE, installedScript);

  const foreignDir = join(dir, "other-plugin-acme");
  mkdirSync(foreignDir, { recursive: true });
  const resInstalled = runState(["seen", "--vendor", "codex", "--ids", "sparrow-1"], {
    script: installedScript,
    env: { ...process.env, CLAUDE_PLUGIN_DATA: foreignDir },
  });
  assert.equal(resInstalled.code, 0, resInstalled.stderr);
  const expectedData = join(
    dir,
    "plugins",
    "data",
    "multi-agent-acme-mkt",
    "vendor-state",
    "seen",
    "codex.json",
  );
  assert.equal(existsSync(expectedData), true, `expected ${expectedData} to exist`);
  assert.deepEqual(listFilesRecursive(foreignDir), []);
});

test("AC10/AC11: record writes nothing and exits 0 with a note when trials are off, counts unset, or routing off", (t) => {
  const dataDir = makeTempDir(t);
  const cfgDir = makeTempDir(t);
  const cases = [
    { routing: true, trials: false, trials_prove: 2, trials_fail: 2 },
    { routing: true, trials: true },
    { routing: true, trials: true, trials_prove: 2, trials_fail: null },
    { routing: true, trials: true, trials_prove: null, trials_fail: 2 },
    { routing: false, trials: true, trials_prove: 2, trials_fail: 2 },
  ];
  for (const vendors of cases) {
    const settingsPath = writeSettings(cfgDir, vendors);
    const res = runState(recordArgs({ settingsPath, dataDir }, "accepted"));
    assert.equal(res.code, 0, res.stderr);
    assert.equal(res.json.recorded, false);
    assert.ok(typeof res.json.note === "string" && res.json.note.length > 0);
    assert.deepEqual(listFilesRecursive(dataDir), []);
  }
});

test("record writes one TrialResult per call, promotes to machine-neutral Outcome at threshold, and deletes trial folder", (t) => {
  const setup = trialSetup(t, { routing: true, trials: true, trials_prove: 2, trials_fail: 2 });
  const { dataDir } = setup;

  const r1 = runState(recordArgs(setup, "accepted", "--tokens", "12000"));
  assert.equal(r1.code, 0, r1.stderr);
  assert.equal(r1.json.recorded, true);
  assert.equal(r1.json.outcome, null);

  const trialFilesAfter1 = listFilesRecursive(join(dataDir, "vendor-state", "trials"));
  assert.equal(trialFilesAfter1.length, 1);
  const trialContent = JSON.parse(readFileSync(trialFilesAfter1[0], "utf8"));
  assert.equal(trialContent.verdict, "accepted");
  assert.equal(trialContent.tokens, 12000);
  assert.equal(trialContent.key.work_type, "coding");

  const oBefore = runState(["outcome", "--key", KEY, "--data-dir", dataDir]);
  assert.equal(oBefore.code, 0, oBefore.stderr);
  assert.equal(oBefore.json.result, "none");

  const r2 = runState(recordArgs(setup, "accepted"));
  assert.equal(r2.code, 0, r2.stderr);
  assert.equal(r2.json.outcome.result, "proven");

  const trialFilesAfter2 = listFilesRecursive(join(dataDir, "vendor-state", "trials"));
  assert.deepEqual(trialFilesAfter2, []);

  const outcomeFiles = listFilesRecursive(join(dataDir, "vendor-state", "outcomes"));
  assert.equal(outcomeFiles.length, 1);
  const rawOutcome = readFileSync(outcomeFiles[0], "utf8");
  assert.equal(rawOutcome.includes(dataDir), false, "Outcome must not contain absolute paths");
  assert.equal(rawOutcome.includes(hostname()), false, "Outcome must not contain host name");

  const oAfter = runState(["outcome", "--key", KEY, "--data-dir", dataDir]);
  assert.equal(oAfter.code, 0, oAfter.stderr);
  assert.equal(oAfter.json.result, "proven");
  assert.deepEqual(oAfter.json.key, {
    vendor: "codex",
    model: "sparrow-1",
    version: "1",
    effort: "high",
    work_type: "coding",
  });

  const oOtherWorkType = runState([
    "outcome",
    "--key",
    "codex:sparrow-1:1:high:web-ui",
    "--data-dir",
    dataDir,
  ]);
  assert.equal(oOtherWorkType.code, 0, oOtherWorkType.stderr);
  assert.equal(oOtherWorkType.json.result, "none");
});

test("D16: two writers crossing the prove threshold concurrently produce exactly one Outcome and no leftover trials", async (t) => {
  const setup = trialSetup(t, { routing: true, trials: true, trials_prove: 2, trials_fail: 2 });
  const { dataDir } = setup;

  const [a, b] = await Promise.all([
    runStateAsync(recordArgs(setup, "accepted")),
    runStateAsync(recordArgs(setup, "accepted")),
  ]);
  assert.ok([0, 3].includes(a.code), `unexpected exit ${a.code}: ${a.stderr}`);
  assert.ok([0, 3].includes(b.code), `unexpected exit ${b.code}: ${b.stderr}`);
  assert.ok(a.code === 0 || b.code === 0);

  const outcomeFiles = listFilesRecursive(join(dataDir, "vendor-state", "outcomes"));
  assert.equal(outcomeFiles.length, 1);
  const outcomeDoc = JSON.parse(readFileSync(outcomeFiles[0], "utf8"));
  assert.equal(outcomeDoc.result, "proven");
  assert.deepEqual(listFilesRecursive(join(dataDir, "vendor-state", "trials")), []);

  const dataDir2 = makeTempDir(t);
  const setup2 = { ...setup, dataDir: dataDir2 };
  const pre = runState(recordArgs(setup2, "accepted"));
  assert.equal(pre.code, 0, pre.stderr);
  const [c, d] = await Promise.all([
    runStateAsync(recordArgs(setup2, "accepted")),
    runStateAsync(recordArgs(setup2, "accepted")),
  ]);
  assert.ok([0, 3].includes(c.code), `unexpected exit ${c.code}: ${c.stderr}`);
  assert.ok([0, 3].includes(d.code), `unexpected exit ${d.code}: ${d.stderr}`);
  assert.ok(c.code === 0 || d.code === 0);
  assert.equal(listFilesRecursive(join(dataDir2, "vendor-state", "outcomes")).length, 1);
  assert.deepEqual(listFilesRecursive(join(dataDir2, "vendor-state", "trials")), []);
});

const CONCURRENT_WRITE_PRELOAD = `'use strict'
const fs = require('node:fs')
const path = require('node:path')
const liveDir = process.env.VENDOR_STATE_TEST_LIVE_TRIAL_DIR
const realRmSync = fs.rmSync
let injected = false
fs.rmSync = function rmSyncWithConcurrentRecord(target, options) {
  if (injected || !options || !options.recursive) return realRmSync.call(fs, target, options)
  injected = true
  let entries
  try {
    entries = fs.readdirSync(target)
  } catch (err) {
    if (err.code === 'ENOENT' && options.force) return
    throw err
  }
  for (const name of entries) fs.unlinkSync(path.join(target, name))
  fs.mkdirSync(liveDir, { recursive: true })
  fs.writeFileSync(path.join(liveDir, 'concurrent-record.json'), JSON.stringify({ verdict: 'accepted' }))
  fs.rmdirSync(target)
}
`;

test("D16: a concurrent record writing into the key trial dir mid-removal does not fail the record that wrote the Outcome", (t) => {
  const setup = trialSetup(t, { routing: true, trials: true, trials_prove: 2, trials_fail: 2 });
  const { dataDir } = setup;
  const trialsDir = join(dataDir, "vendor-state", "trials");

  const first = runState(recordArgs(setup, "accepted"));
  assert.equal(first.code, 0, first.stderr);
  const [keyDirName] = readdirSync(trialsDir);

  const preload = join(setup.cfgDir, "concurrent-write-preload.cjs");
  writeFileSync(preload, CONCURRENT_WRITE_PRELOAD);
  const env = envWithoutPluginData({
    NODE_OPTIONS: `--import ${pathToFileURL(preload).href}`,
    VENDOR_STATE_TEST_LIVE_TRIAL_DIR: join(trialsDir, keyDirName),
  });
  const second = runState(recordArgs(setup, "accepted"), { env });
  assert.equal(
    second.code,
    0,
    `record that crossed the threshold must succeed despite the concurrent write: ${second.stderr}`,
  );
  assert.equal(second.json.outcome_created, true);
  assert.equal(second.json.outcome.result, "proven");
  assert.equal(second.json.outcome.accepted, 2, "the two recorded trials are counted once each");
  assert.equal(second.json.outcome.results_counted, 2);
  assert.deepEqual(readdirSync(trialsDir), [keyDirName], "no tombstone dir is left behind");

  const later = runState(recordArgs(setup, "rejected"));
  assert.equal(later.code, 0, later.stderr);
  assert.deepEqual(later.json.recheck, { accepted: 0, rejected: 1 });
  const outcome = runState(["outcome", "--key", KEY, "--data-dir", dataDir]);
  assert.equal(outcome.json.result, "proven");
});

test("AC19: a proven pair goes back to trial when trials_fail of its last trials_prove results are rejected; a failed pair refuses (exit 3)", (t) => {
  const setup = trialSetup(t, { routing: true, trials: true, trials_prove: 3, trials_fail: 2 });
  const { dataDir } = setup;
  const rechecks = join(dataDir, "vendor-state", "rechecks");
  const record = (verdict) => runState(recordArgs(setup, verdict));
  const result = () => runState(["outcome", "--key", KEY, "--data-dir", dataDir]).json.result;

  for (let i = 0; i < 3; i++) assert.equal(record("accepted").code, 0);
  assert.equal(result(), "proven");

  const r1 = record("rejected");
  assert.equal(r1.code, 0, r1.stderr);
  assert.equal(r1.json.sent_back, false);
  for (let i = 0; i < 3; i++) assert.equal(record("accepted").json.sent_back, false);
  assert.equal(
    listFilesRecursive(rechecks).length,
    3,
    "only the newest trials_prove results are kept",
  );
  assert.equal(result(), "proven", "a rejection pushed out of the window no longer counts");

  assert.equal(record("rejected").json.sent_back, false);
  const r2 = record("rejected");
  assert.equal(r2.code, 0, r2.stderr);
  assert.equal(r2.json.sent_back, true);
  assert.deepEqual(r2.json.recheck, { accepted: 1, rejected: 2 });
  assert.equal(result(), "none");
  assert.deepEqual(listFilesRecursive(rechecks), []);

  for (let i = 0; i < 3; i++) record("accepted");
  record("rejected");
  const sentBack = runState(["send-back", "--key", KEY, "--data-dir", dataDir]);
  assert.equal(sentBack.json.deleted, true);
  assert.equal(result(), "none");
  assert.deepEqual(listFilesRecursive(rechecks), [], "send-back clears the recheck results");

  record("rejected");
  assert.equal(record("rejected").json.outcome.result, "failed");
  const afterFailed = record("accepted");
  assert.equal(afterFailed.code, 3);
  assert.match(afterFailed.stderr, /outcome already exists/i);
  assert.deepEqual(listFilesRecursive(join(dataDir, "vendor-state", "trials")), []);
});

test("a recheck window smaller than trials_fail still sends a proven pair back", (t) => {
  const setup = trialSetup(t, { routing: true, trials: true, trials_prove: 1, trials_fail: 2 });
  const record = (verdict) => runState(recordArgs(setup, verdict));
  assert.equal(record("accepted").json.outcome.result, "proven");
  assert.equal(record("rejected").json.sent_back, false);
  const second = record("rejected");
  assert.equal(second.json.sent_back, true);
  assert.deepEqual(second.json.recheck, { accepted: 0, rejected: 2 });
});

const CONCURRENT_SEND_BACK_PRELOAD = `'use strict'
const fs = require('node:fs')
const realReaddirSync = fs.readdirSync
let injected = false
fs.readdirSync = function readdirWithConcurrentSendBack(target, ...rest) {
  if (!injected && String(target).includes('rechecks')) {
    injected = true
    fs.rmSync(target, { recursive: true, force: true })
    fs.rmSync(process.env.VENDOR_STATE_TEST_OUTCOME, { force: true })
  }
  return realReaddirSync.call(fs, target, ...rest)
}
`;

test("a recheck whose pair another record sends back mid-read reports sent_back instead of crashing", (t) => {
  const setup = trialSetup(t, { routing: true, trials: true, trials_prove: 1, trials_fail: 2 });
  const { dataDir } = setup;
  assert.equal(runState(recordArgs(setup, "accepted")).json.outcome.result, "proven");
  const [outcomeFile] = listFilesRecursive(join(dataDir, "vendor-state", "outcomes"));
  const preload = join(setup.cfgDir, "concurrent-send-back-preload.cjs");
  writeFileSync(preload, CONCURRENT_SEND_BACK_PRELOAD);
  const env = envWithoutPluginData({
    NODE_OPTIONS: `--import ${pathToFileURL(preload).href}`,
    VENDOR_STATE_TEST_OUTCOME: outcomeFile,
  });
  const res = runState(recordArgs(setup, "rejected"), { env });
  assert.equal(res.code, 0, res.stderr);
  assert.equal(res.json.sent_back, true);
  assert.equal(runState(["outcome", "--key", KEY, "--data-dir", dataDir]).json.result, "none");
});

test("seen reports new model ids with one registry recheck due line and stores the union", (t) => {
  const dataDir = makeTempDir(t);

  const s1 = runState(["seen", "--vendor", "codex", "--ids", "sparrow-1", "--data-dir", dataDir]);
  assert.equal(s1.code, 0, s1.stderr);
  assert.deepEqual(s1.json.new, ["sparrow-1"]);
  assert.deepEqual(s1.json.ids, ["sparrow-1"]);
  assert.match(s1.stdout, /registry recheck due/i);

  const s2 = runState(["seen", "--vendor", "codex", "--ids", "sparrow-1", "--data-dir", dataDir]);
  assert.equal(s2.code, 0, s2.stderr);
  assert.deepEqual(s2.json.new, []);
  assert.deepEqual(s2.json.ids, ["sparrow-1"]);
  assert.doesNotMatch(s2.stdout, /registry recheck due/i);

  const s3 = runState([
    "seen",
    "--vendor",
    "codex",
    "--ids",
    "sparrow-1,sparrow-2",
    "--data-dir",
    dataDir,
  ]);
  assert.equal(s3.code, 0, s3.stderr);
  assert.deepEqual(s3.json.new, ["sparrow-2"]);
  assert.deepEqual(s3.json.ids, ["sparrow-1", "sparrow-2"]);
  assert.match(s3.stdout, /registry recheck due/i);

  const s4 = runState(["seen", "--vendor", "codex", "--ids", "sparrow-2", "--data-dir", dataDir]);
  assert.equal(s4.code, 0, s4.stderr);
  assert.deepEqual(s4.json.new, []);
  assert.deepEqual(s4.json.ids, ["sparrow-1", "sparrow-2"]);
});

test("AC9: routine vendor-decide run with trials off leaves temp data dir completely empty", (t) => {
  const dataDir = makeTempDir(t);
  const res = runDecideFixture(t, {
    registry: { version: 1, rows: [row("board-a")] },
    manifest: { boards: [boardEntry("board-a")] },
    records: [
      rec("board-a", "codex", "sparrow-1", "lead"),
      rec("board-a", "claude", "kestrel-1", "behind"),
    ],
    settings: { routing: true, trials: false },
    stateDir: dataDir,
    extraArgs: ["--task-type", "coding"],
  });
  assert.equal(res.code, 0, res.stderr);
  assert.equal(res.json.vendor, "claude");
  assert.equal(res.json.basis, "default");
  assert.deepEqual(listFilesRecursive(dataDir), []);
});

test("AC2/AC19: vendor-decide routes proven Outcome, excludes failed Outcome, and routes active trials without writing", (t) => {
  const setup = trialSetup(t, { routing: true, trials: true, trials_prove: 1, trials_fail: 2 });
  const { dataDir } = setup;

  const rProve = runState(recordArgs(setup, "accepted"));
  assert.equal(rProve.code, 0, rProve.stderr);

  const decideProven = runDecideFixture(t, {
    registry: { version: 1, rows: [row("board-a")] },
    manifest: { boards: [boardEntry("board-a")] },
    records: [],
    settings: { routing: true, trials: false },
    stateDir: dataDir,
    extraArgs: ["--task-type", "coding"],
  });
  assert.equal(decideProven.code, 0, decideProven.stderr);
  assert.equal(decideProven.json.vendor, "codex");
  assert.equal(decideProven.json.model, "sparrow-1");
  assert.equal(decideProven.json.effort, "high");
  assert.equal(decideProven.json.basis, "proven");

  const decideOtherWorkType = runDecideFixture(t, {
    registry: { version: 1, rows: [row("board-w", { workloads: ["web-ui"] })] },
    manifest: { boards: [boardEntry("board-w")] },
    records: [],
    settings: { routing: true, trials: false },
    stateDir: dataDir,
    extraArgs: ["--task-type", "web-ui"],
  });
  assert.equal(decideOtherWorkType.code, 0, decideOtherWorkType.stderr);
  assert.equal(decideOtherWorkType.json.vendor, "claude");
  assert.equal(decideOtherWorkType.json.basis, "default");

  const modelsV2 = {
    ...MODELS,
    codex: {
      status: "ok",
      models: [
        {
          id: "sparrow-1",
          version: "2",
          efforts: ["low", "medium", "high"],
          default_effort: "high",
        },
      ],
      default_model: "sparrow-1",
      default_effort: "high",
    },
  };
  const decideNewVersion = runDecideFixture(t, {
    registry: { version: 1, rows: [row("board-a")] },
    manifest: { boards: [boardEntry("board-a")] },
    records: [],
    models: modelsV2,
    settings: { routing: true, trials: false },
    stateDir: dataDir,
    extraArgs: ["--task-type", "coding"],
  });
  assert.equal(decideNewVersion.code, 0, decideNewVersion.stderr);
  assert.equal(decideNewVersion.json.vendor, "claude");
  assert.equal(decideNewVersion.json.basis, "default");

  const failDir = makeTempDir(t);
  const f1 = runState(recordArgs({ ...setup, dataDir: failDir }, "rejected"));
  assert.equal(f1.code, 0, f1.stderr);
  const f2 = runState(recordArgs({ ...setup, dataDir: failDir }, "rejected"));
  assert.equal(f2.code, 0, f2.stderr);
  assert.equal(f2.json.outcome.result, "failed");

  const decideFailedConsensus = runDecideFixture(t, {
    registry: { version: 1, rows: [row("board-a"), row("board-b")] },
    manifest: { boards: [boardEntry("board-a"), boardEntry("board-b")] },
    records: codexLeadRecords(),
    settings: { routing: true, trials: false },
    stateDir: failDir,
    extraArgs: ["--task-type", "coding"],
  });
  assert.equal(decideFailedConsensus.code, 0, decideFailedConsensus.stderr);
  assert.equal(decideFailedConsensus.json.vendor, "claude");
  assert.equal(decideFailedConsensus.json.basis, "default");
  assert.ok(decideFailedConsensus.json.notes.some((n) => /failed/i.test(n) && /codex/i.test(n)));

  const decideActiveTrialSkipFailed = runDecideFixture(t, {
    registry: { version: 1, rows: [row("board-a")] },
    manifest: { boards: [boardEntry("board-a")] },
    records: [],
    settings: { routing: true, trials: true, trials_prove: 3, trials_fail: 2 },
    stateDir: failDir,
    extraArgs: ["--task-type", "coding"],
  });
  assert.equal(decideActiveTrialSkipFailed.code, 0, decideActiveTrialSkipFailed.stderr);
  assert.equal(decideActiveTrialSkipFailed.json.vendor, "gemini");
  assert.equal(decideActiveTrialSkipFailed.json.model, "finch-1");
  assert.equal(decideActiveTrialSkipFailed.json.basis, "trial");

  const emptyStateDir = makeTempDir(t);
  const decideTrialEmpty = runDecideFixture(t, {
    registry: { version: 1, rows: [row("board-a")] },
    manifest: { boards: [boardEntry("board-a")] },
    records: [],
    settings: { routing: true, trials: true, trials_prove: 3, trials_fail: 2 },
    stateDir: emptyStateDir,
    extraArgs: ["--task-type", "coding"],
  });
  assert.equal(decideTrialEmpty.code, 0, decideTrialEmpty.stderr);
  assert.equal(decideTrialEmpty.json.vendor, "codex");
  assert.equal(decideTrialEmpty.json.basis, "trial");
  assert.deepEqual(listFilesRecursive(emptyStateDir), []);
});

test("the vendor launchers start their script from any folder and keep arguments and exit code", () => {
  for (const name of ["vendor-decide", "vendor-state"]) {
    const run = (...args) =>
      spawnSync("sh", [join(here, name), ...args], { cwd: tmpdir(), encoding: "utf8" });
    const help = run("--help");
    assert.equal(help.status, 0, help.stderr);
    assert.match(help.stdout, new RegExp(name, "u"));
    const unknown = run("no such option");
    assert.equal(unknown.status, 2);
    assert.match(unknown.stderr, /no such option/u);
  }
});
