#!/usr/bin/env node
"use strict";

const crypto = require("node:crypto");
const fs = require("node:fs");
const path = require("node:path");

const PLUGIN_ROOT = path.resolve(__dirname, "..", "..", "..");
const WORK_TYPES = new Set(["coding", "web-ui", "knowledge", "image"]);
const VERDICTS = new Set(["accepted", "rejected"]);
const ID_RE = /^[a-z0-9][a-z0-9-]*$/;

function die(msg, code = 2) {
  process.stderr.write(`vendor-state: ${msg}\n`);
  process.exit(code);
}

function usage() {
  process.stdout.write(
    [
      "Usage:",
      "  vendor-state record --key <vendor:model:version:effort:work_type> --verdict <accepted|rejected>",
      "                      [--tokens <n>] [--settings <file>] [--data-dir <dir>] [--now <ISO>]",
      "  vendor-state outcome --key <vendor:model:version:effort:work_type> [--data-dir <dir>]",
      "  vendor-state send-back --key <vendor:model:version:effort:work_type> [--data-dir <dir>]",
      "  vendor-state seen --vendor <vendor> --ids <comma-list> [--data-dir <dir>]",
      "",
    ].join("\n"),
  );
}

function installedDataDir(root) {
  const resolved = path.resolve(root);
  const parts = resolved.split(path.sep);
  const cache = parts.lastIndexOf("cache");
  if (cache < 1 || parts[cache - 1] !== "plugins" || parts.length !== cache + 4) return null;
  const [marketplace, plugin] = parts.slice(cache + 1);
  if (plugin !== "multi-agent") return null;
  return path.join(
    parts.slice(0, cache).join(path.sep),
    "data",
    `${plugin}@${marketplace}`.replace(/[^A-Za-z0-9_-]/g, "-"),
  );
}

function resolveDataDir(explicitDir, env = process.env, root = PLUGIN_ROOT) {
  if (explicitDir) return { dataDir: path.resolve(explicitDir), notice: null };
  const given = env.CLAUDE_PLUGIN_DATA;
  const own = Boolean(given && /^multi-agent-/.test(path.win32.basename(given)));
  const foreign =
    given && !own
      ? `CLAUDE_PLUGIN_DATA ${JSON.stringify(given)} belongs to another plugin, so it is not used`
      : null;
  const installed = installedDataDir(root);
  if (installed) return { dataDir: installed, notice: foreign };
  if (own) return { dataDir: path.resolve(given), notice: null };
  die(
    `${foreign ?? "CLAUDE_PLUGIN_DATA is not set"} and this copy is not an installed plugin, so there is nowhere to keep vendor state`,
    2,
  );
}

function readPairKey(raw) {
  if (typeof raw !== "string" || raw.trim().length === 0) die("--key is required");
  if (!raw.trim().startsWith("{")) {
    const parts = raw.split(":");
    if (parts.length !== 5) die("--key must be vendor:model:version:effort:work_type");
    const [vendor, model, version, effort, work_type] = parts;
    return { vendor, model, version, effort, work_type };
  }
  let obj;
  try {
    obj = JSON.parse(raw);
  } catch (err) {
    die(`invalid JSON --key: ${err.message}`);
  }
  if (!obj || typeof obj !== "object" || Array.isArray(obj)) die("--key JSON must be an object");
  return obj;
}

const trimmed = (value) => (typeof value === "string" ? value.trim() : "");

function parsePairKey(raw) {
  const obj = readPairKey(raw);
  const key = {
    vendor: trimmed(obj.vendor).toLowerCase(),
    model: trimmed(obj.model),
    version: trimmed(obj.version),
    effort: trimmed(obj.effort).toLowerCase(),
    work_type: trimmed(obj.work_type).toLowerCase(),
  };
  if (!ID_RE.test(key.vendor)) die(`invalid vendor in --key: '${key.vendor}'`);
  for (const name of ["model", "version", "effort"]) {
    if (!key[name]) die(`${name} in --key must be non-empty`);
  }
  if (!WORK_TYPES.has(key.work_type)) {
    die(`work_type in --key must be one of ${[...WORK_TYPES].join(", ")}`);
  }
  return key;
}

function slugPart(s) {
  const cleaned = String(s)
    .toLowerCase()
    .replace(/[^a-z0-9-]+/g, "-")
    .replace(/^-+|-+$/g, "")
    .slice(0, 24);
  return cleaned || "x";
}

function encodePairKey(key) {
  const canonical = JSON.stringify([key.vendor, key.model, key.version, key.effort, key.work_type]);
  const hash = crypto.createHash("sha256").update(canonical).digest("hex").slice(0, 12);
  return [
    slugPart(key.vendor),
    slugPart(key.model),
    slugPart(key.version),
    slugPart(key.effort),
    slugPart(key.work_type),
    hash,
  ].join("__");
}

const isObject = (value) => Boolean(value) && typeof value === "object" && !Array.isArray(value);

function readSettingsDoc(filePath) {
  let raw;
  try {
    raw = JSON.parse(fs.readFileSync(filePath, "utf8"));
  } catch (err) {
    die(`cannot read settings (${filePath}): ${err.message}`);
  }
  if (!isObject(raw)) die("settings must be a JSON object");
  return isObject(raw.vendors) ? raw.vendors : raw;
}

const SETTING_RULES = {
  routing: [(value) => typeof value === "boolean", "a boolean"],
  trials: [(value) => typeof value === "boolean", "a boolean"],
  trials_prove: [(value) => Number.isInteger(value) && value >= 1, "an integer >= 1"],
  trials_fail: [(value) => Number.isInteger(value) && value >= 2, "an integer >= 2"],
};

function loadSettings(filePath) {
  const out = { routing: true, trials: false, trials_prove: null, trials_fail: null };
  if (!filePath) return out;
  const doc = readSettingsDoc(filePath);
  for (const [name, [isValid, expected]] of Object.entries(SETTING_RULES)) {
    const value = doc[name] ?? null;
    if (value === null) continue;
    if (!isValid(value)) die(`settings.${name} must be ${expected}`);
    out[name] = value;
  }
  return out;
}

function writeExclusiveJson(filePath, doc) {
  const payload = `${JSON.stringify(doc, null, 2)}\n`;
  let fd;
  try {
    fd = fs.openSync(
      filePath,
      fs.constants.O_CREAT | fs.constants.O_EXCL | fs.constants.O_WRONLY,
      0o600,
    );
  } catch (err) {
    if (err && err.code === "EEXIST") return false;
    throw err;
  }
  try {
    fs.writeFileSync(fd, payload, "utf8");
    fs.fsyncSync(fd);
  } finally {
    fs.closeSync(fd);
  }
  return true;
}

function readJsonRetry(filePath) {
  for (let attempt = 0; attempt < 25; attempt++) {
    try {
      const raw = fs.readFileSync(filePath, "utf8");
      if (raw.trim()) return JSON.parse(raw);
    } catch {}
    Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 5);
  }
  return null;
}

function removeTrialDir(dir) {
  const tombstone = `${dir}.${process.pid}-${crypto.randomBytes(6).toString("hex")}.removing`;
  for (let attempt = 0; ; attempt++) {
    try {
      fs.renameSync(dir, tombstone);
      break;
    } catch (err) {
      if (err && err.code === "ENOENT") return;
      if (!err || !["EPERM", "EACCES", "EBUSY"].includes(err.code) || attempt >= 50) throw err;
      Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 10);
    }
  }
  fs.rmSync(tombstone, { recursive: true, force: true });
}

function parseFlags(argv, allowed) {
  const opts = {};
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === "-h" || a === "--help") {
      usage();
      process.exit(0);
    }
    if (!allowed.has(a)) die(`unknown argument: ${a}`);
    if (i + 1 >= argv.length) die(`${a} requires a value`);
    opts[a.slice(2)] = argv[++i];
  }
  return opts;
}

function statePaths(dataDir) {
  const stateRoot = path.join(dataDir, "vendor-state");
  return {
    stateRoot,
    outcomesDir: path.join(stateRoot, "outcomes"),
    rechecksDir: path.join(stateRoot, "rechecks"),
    trialsDir: path.join(stateRoot, "trials"),
    seenDir: path.join(stateRoot, "seen"),
  };
}

const printJson = (doc) => process.stdout.write(`${JSON.stringify(doc, null, 2)}\n`);

function parseTokens(raw) {
  if (raw === undefined) return {};
  const tokens = Number(raw);
  if (!Number.isFinite(tokens) || tokens < 0) die("--tokens must be a non-negative number");
  return { tokens };
}

function notRecorded(settings) {
  if (!settings.routing) {
    return { status: "routing-off", note: "routing is off; trials paused and nothing written" };
  }
  if (!settings.trials) {
    return { status: "inactive", note: "trials switch is off; nothing written" };
  }
  if (settings.trials_prove === null || settings.trials_fail === null) {
    const note =
      "trials_prove and trials_fail must both be set; trials inactive and nothing written";
    return { status: "inactive", note };
  }
  return null;
}

function closedBy(err, outcomePath) {
  return err?.code === "ENOENT" && fs.existsSync(outcomePath);
}

function writeTrial({ keyTrialDir, outcomePath, rawKey }, trialDoc) {
  const refuse = () => {
    removeTrialDir(keyTrialDir);
    die(`outcome already exists for ${rawKey}`, 3);
  };
  fs.mkdirSync(keyTrialDir, { recursive: true });
  const trialName = `${Date.now()}-${process.pid}-${crypto.randomBytes(6).toString("hex")}.json`;
  try {
    writeExclusiveJson(path.join(keyTrialDir, trialName), trialDoc);
  } catch (err) {
    if (closedBy(err, outcomePath)) refuse();
    throw err;
  }
  if (fs.existsSync(outcomePath)) refuse();
}

function countTrials(keyTrialDir) {
  const counts = { accepted: 0, rejected: 0 };
  for (const name of fs.readdirSync(keyTrialDir).filter((f) => f.endsWith(".json"))) {
    try {
      const { verdict } = JSON.parse(fs.readFileSync(path.join(keyTrialDir, name), "utf8"));
      if (VERDICTS.has(verdict)) counts[verdict]++;
    } catch {}
  }
  return counts;
}

function printExistingOutcome({ keyTrialDir, outcomePath }) {
  removeTrialDir(keyTrialDir);
  printJson({ recorded: true, outcome_created: false, outcome: readJsonRetry(outcomePath) });
}

function settleTrials(target, trialDoc, settings) {
  const { keyTrialDir, outcomePath } = target;
  let counts;
  try {
    counts = countTrials(keyTrialDir);
  } catch (err) {
    if (!closedBy(err, outcomePath)) throw err;
    printExistingOutcome(target);
    return;
  }
  const { accepted, rejected } = counts;
  const proveHit = accepted >= settings.trials_prove;
  const failHit = rejected >= settings.trials_fail;
  if (!proveHit && !failHit) {
    if (fs.existsSync(outcomePath)) printExistingOutcome(target);
    else printJson({ recorded: true, accepted, rejected, outcome: null });
    return;
  }
  const isFailed = failHit && (trialDoc.verdict === "rejected" || !proveHit);
  const outcomeDoc = {
    key: trialDoc.key,
    result: isFailed ? "failed" : "proven",
    at: trialDoc.at,
    results_counted: accepted + rejected,
    accepted,
    rejected,
  };
  fs.mkdirSync(path.dirname(outcomePath), { recursive: true });
  const created = writeExclusiveJson(outcomePath, outcomeDoc);
  removeTrialDir(keyTrialDir);
  const outcome = created ? outcomeDoc : readJsonRetry(outcomePath);
  printJson({ recorded: true, outcome_created: created, outcome });
}

function cmdRecord(argv) {
  const opts = parseFlags(
    argv,
    new Set(["--key", "--verdict", "--tokens", "--settings", "--data-dir", "--now"]),
  );
  const key = parsePairKey(opts.key);
  if (!opts.verdict || !VERDICTS.has(opts.verdict)) {
    die("--verdict must be accepted or rejected");
  }
  const tokens = parseTokens(opts.tokens);
  const { dataDir, notice } = resolveDataDir(opts["data-dir"]);
  if (notice) process.stderr.write(`vendor-state: notice: ${notice}\n`);

  const settings = loadSettings(opts.settings);
  const skipped = notRecorded(settings);
  if (skipped) {
    printJson({ recorded: false, ...skipped });
    return;
  }

  const encoded = encodePairKey(key);
  const paths = statePaths(dataDir);
  const outcomePath = path.join(paths.outcomesDir, `${encoded}.json`);
  const at = opts.now || new Date().toISOString();
  const trialDoc = { key, verdict: opts.verdict, at, ...tokens };

  if (fs.existsSync(outcomePath)) {
    const existing = readJsonRetry(outcomePath);
    if (existing?.result !== "proven") die(`outcome already exists for ${opts.key}`, 3);
    recheckProven(path.join(paths.rechecksDir, encoded), outcomePath, existing, trialDoc, settings);
    return;
  }

  const target = {
    keyTrialDir: path.join(paths.trialsDir, encoded),
    outcomePath,
    rawKey: opts.key,
  };
  writeTrial(target, trialDoc);
  settleTrials(target, trialDoc, settings);
}

function recheckProven(dir, outcomePath, outcome, doc, settings) {
  const windowSize = Math.max(settings.trials_prove, settings.trials_fail);
  const report = (fields) =>
    process.stdout.write(`${JSON.stringify({ recorded: true, ...fields }, null, 2)}
`);
  let accepted = 0;
  let rejected = 0;
  try {
    fs.mkdirSync(dir, { recursive: true });
    writeExclusiveJson(
      path.join(dir, `${Date.now()}-${process.pid}-${crypto.randomBytes(6).toString("hex")}.json`),
      doc,
    );
    const names = fs
      .readdirSync(dir)
      .filter((f) => f.endsWith(".json"))
      .sort();
    for (const name of names.slice(0, -windowSize))
      fs.rmSync(path.join(dir, name), { force: true });
    for (const name of names.slice(-windowSize)) {
      const rec = readJsonRetry(path.join(dir, name));
      if (rec && rec.verdict === "accepted") accepted++;
      else if (rec && rec.verdict === "rejected") rejected++;
    }
  } catch (err) {
    if (err && err.code === "ENOENT" && !fs.existsSync(outcomePath)) {
      report({ recheck: null, sent_back: true, outcome: null });
      return;
    }
    throw err;
  }
  const sentBack = rejected >= settings.trials_fail;
  if (sentBack) {
    fs.rmSync(outcomePath, { force: true });
    removeTrialDir(dir);
  }
  report({
    recheck: { accepted, rejected },
    sent_back: sentBack,
    outcome: sentBack ? null : outcome,
  });
}

function cmdOutcome(argv) {
  const opts = parseFlags(argv, new Set(["--key", "--data-dir"]));
  const key = parsePairKey(opts.key);
  const { dataDir, notice } = resolveDataDir(opts["data-dir"]);
  if (notice) process.stderr.write(`vendor-state: notice: ${notice}\n`);

  const encoded = encodePairKey(key);
  const outcomePath = path.join(statePaths(dataDir).outcomesDir, `${encoded}.json`);
  if (!fs.existsSync(outcomePath)) {
    process.stdout.write(`${JSON.stringify({ result: "none" }, null, 2)}\n`);
    return;
  }
  const doc = JSON.parse(fs.readFileSync(outcomePath, "utf8"));
  process.stdout.write(`${JSON.stringify(doc, null, 2)}\n`);
}

function cmdSendBack(argv) {
  const opts = parseFlags(argv, new Set(["--key", "--data-dir"]));
  const key = parsePairKey(opts.key);
  const { dataDir, notice } = resolveDataDir(opts["data-dir"]);
  if (notice) process.stderr.write(`vendor-state: notice: ${notice}\n`);

  const encoded = encodePairKey(key);
  const outcomePath = path.join(statePaths(dataDir).outcomesDir, `${encoded}.json`);
  let deleted = false;
  if (fs.existsSync(outcomePath)) {
    fs.rmSync(outcomePath, { force: true });
    deleted = true;
  }
  removeTrialDir(path.join(statePaths(dataDir).rechecksDir, encoded));
  process.stdout.write(`${JSON.stringify({ deleted, key }, null, 2)}\n`);
}

function cmdSeen(argv) {
  const opts = parseFlags(argv, new Set(["--vendor", "--ids", "--data-dir"]));
  const vendor = typeof opts.vendor === "string" ? opts.vendor.trim().toLowerCase() : "";
  if (!ID_RE.test(vendor)) die("--vendor must match ^[a-z0-9][a-z0-9-]*$");
  if (!("ids" in opts)) die("--ids is required");
  const { dataDir, notice } = resolveDataDir(opts["data-dir"]);
  if (notice) process.stderr.write(`vendor-state: notice: ${notice}\n`);

  const incoming = [];
  const incomingSeen = new Set();
  for (const part of opts.ids.split(",")) {
    const id = part.trim();
    if (!id || incomingSeen.has(id)) continue;
    incomingSeen.add(id);
    incoming.push(id);
  }

  const paths = statePaths(dataDir);
  const seenPath = path.join(paths.seenDir, `${vendor}.json`);
  let storedIds = [];
  if (fs.existsSync(seenPath)) {
    try {
      const existing = JSON.parse(fs.readFileSync(seenPath, "utf8"));
      if (existing && Array.isArray(existing.ids)) {
        storedIds = existing.ids.filter((x) => typeof x === "string" && x.length > 0);
      }
    } catch {
      storedIds = [];
    }
  }

  const storedSet = new Set(storedIds);
  const newIds = incoming.filter((id) => !storedSet.has(id));
  const union = [...storedIds, ...newIds];

  fs.mkdirSync(paths.seenDir, { recursive: true });
  const tmpPath = path.join(
    paths.seenDir,
    `${vendor}.${process.pid}.${crypto.randomBytes(6).toString("hex")}.tmp`,
  );
  fs.writeFileSync(tmpPath, `${JSON.stringify({ vendor, ids: union }, null, 2)}\n`, "utf8");
  fs.renameSync(tmpPath, seenPath);

  const note = newIds.length > 0 ? `registry recheck due (${vendor}: ${newIds.join(", ")})` : null;
  process.stdout.write(`${JSON.stringify({ vendor, new: newIds, ids: union, note }, null, 2)}\n`);
}

function main() {
  const argv = process.argv.slice(2);
  if (argv.length === 0 || argv[0] === "-h" || argv[0] === "--help") {
    usage();
    process.exit(argv.length === 0 ? 2 : 0);
  }
  const [cmd, ...rest] = argv;
  switch (cmd) {
    case "record":
      cmdRecord(rest);
      break;
    case "outcome":
      cmdOutcome(rest);
      break;
    case "send-back":
      cmdSendBack(rest);
      break;
    case "seen":
      cmdSeen(rest);
      break;
    default:
      die(`unknown command: ${cmd}`);
  }
}

main();
