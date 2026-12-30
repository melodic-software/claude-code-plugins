import assert from "node:assert/strict";
import { spawn, spawnSync } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { fileURLToPath, pathToFileURL } from "node:url";

import {
  needsStdin,
  optionGateOpen,
  parseLaunchArgs,
  payloadSessionId,
  settingsMention,
  stdinGateOpen,
  stdinIdleMs,
  stdinStallOpen,
  userSettingsFile,
} from "./exec-bash.mjs";
import installPathCases from "./plugin-install-path.fixtures.mjs";
import { tempDir } from "./test-tmp.mjs";

assert.match(
  parseLaunchArgs(["--skip-unless-stdin-contains", ""]).error,
  /^usage: --skip-unless-stdin-contains /,
);
assert.match(
  parseLaunchArgs(["--skip-unless-stdin-contains", "x"]).error,
  /^usage: node exec-bash\.mjs /,
);

const scan = parseLaunchArgs([
  "--require-true",
  "TEST_GUARDS_ENABLED",
  "--skip-unless-stdin-contains",
  "bashEditDiff",
  "/hooks/example-gate.sh",
]);
assert.equal(scan.script, "/hooks/example-gate.sh");
assert.equal(needsStdin(scan.gates), true);
assert.equal(optionGateOpen(scan.gates, {}), false);
assert.equal(
  optionGateOpen(scan.gates, { CLAUDE_PLUGIN_OPTION_TEST_GUARDS_ENABLED: "true" }),
  true,
);

assert.equal(stdinGateOpen(scan.gates, Buffer.from('{"tool_response":{"bashEditDiff":{}}}')), true);
assert.equal(stdinGateOpen(scan.gates, Buffer.from('{"tool_response":{"stdout":"ok"}}')), false);
assert.equal(stdinGateOpen(scan.gates, Buffer.alloc(0)), false);

assert.match(
  parseLaunchArgs(["--skip-unless-batch-writes", "("]).error,
  /^usage: --skip-unless-batch-writes /,
);
assert.match(
  parseLaunchArgs(["--skip-unless-batch-writes", ""]).error,
  /^usage: --skip-unless-batch-writes /,
);

const docsSample = readFileSync(
  fileURLToPath(new URL("./fixtures/posttoolbatch-docs-sample.json", import.meta.url)),
);
const sample = JSON.parse(docsSample.toString("utf8"));
const batch = (...calls) =>
  Buffer.from(
    JSON.stringify({
      ...sample,
      tool_calls: calls.map(([tool_name, file_path]) => ({
        ...sample.tool_calls[0],
        tool_name,
        tool_input: { file_path },
      })),
    }),
  );
const pyGate = parseLaunchArgs(["--skip-unless-batch-writes", "\\.pyi?$", "x.sh"]).gates;
const anyGate = parseLaunchArgs(["--skip-unless-batch-writes", "^", "x.sh"]).gates;
assert.equal(
  stdinGateOpen(pyGate, docsSample),
  false,
  "the hooks reference's PostToolBatch example, two Reads of .py files, starts nothing",
);
assert.equal(
  stdinGateOpen(anyGate, docsSample),
  false,
  "the hooks reference's read-only example starts nothing for an any-file gate",
);
for (const tool of ["Write", "Edit", "MultiEdit"]) {
  const edited = {
    ...sample,
    tool_calls: sample.tool_calls.map((call, i) => (i === 1 ? { ...call, tool_name: tool } : call)),
  };
  assert.equal(
    stdinGateOpen(pyGate, Buffer.from(JSON.stringify(edited))),
    true,
    `the hooks reference's example with its second call made a ${tool} opens the gate`,
  );
}
const readOnly = batch(
  ["Read", "a.py"],
  ["Read", "b.ts"],
  ["Read", "c.md"],
  ["Grep", "d.py"],
  ["Glob", "e.py"],
);
assert.equal(needsStdin(pyGate), true);
assert.equal(
  stdinStallOpen(pyGate),
  false,
  "a stalled payload skips, as --skip-unless-stdin-contains does",
);
assert.equal(stdinGateOpen(pyGate, readOnly), false, "reads of a .py file start nothing");
assert.equal(
  stdinGateOpen(anyGate, readOnly),
  false,
  "a read-only batch starts nothing even for an any-file gate",
);
for (const tool of ["Write", "Edit", "MultiEdit"]) {
  assert.equal(
    stdinGateOpen(pyGate, batch(["Read", "a.md"], [tool, "src/m.py"])),
    true,
    `${tool} of a .py file`,
  );
}
assert.equal(stdinGateOpen(pyGate, batch(["Edit", "stubs/m.pyi"])), true, "an Edit of a .pyi file");
assert.equal(
  stdinGateOpen(pyGate, batch(["Edit", "m.PY"])),
  false,
  "the scripts' jq test is case-sensitive",
);
assert.equal(
  stdinGateOpen(pyGate, batch(["Edit", "m.py.bak"])),
  false,
  "an Edit of a .py.bak file",
);
assert.equal(
  stdinGateOpen(pyGate, batch(["NotebookEdit", "n.py"])),
  false,
  "the scripts read no NotebookEdit",
);
assert.equal(
  stdinGateOpen(anyGate, batch(["Write", "notes.txt"])),
  true,
  "an any-file gate opens on any write",
);
assert.equal(
  stdinGateOpen(anyGate, batch(["Write", ""])),
  true,
  "jq's strings filter keeps an empty path",
);
assert.equal(
  stdinGateOpen(
    pyGate,
    Buffer.from('{"tool_calls":{"a":{"tool_name":"Edit","tool_input":{"file_path":"m.py"}}}}'),
  ),
  true,
  "jq's .[]? walks an object's values",
);
assert.equal(
  stdinGateOpen(pyGate, Buffer.from('{"tool_calls":"Edit m.py"}')),
  false,
  "tool_calls that is a string holds no call",
);
assert.equal(
  stdinGateOpen(pyGate, Buffer.from('{"tool_calls":[{"tool_name":"Edit","tool_input":"m.py"}]}')),
  false,
  "a string tool_input holds no file_path",
);
assert.equal(
  stdinGateOpen(
    pyGate,
    Buffer.from('{"tool_calls":[{"tool_name":"Edit","tool_input":{"file_path":"m.py\\n"}}]}'),
  ),
  true,
  "jq's $ matches before a final newline, so the gate opens there too",
);
assert.equal(
  stdinGateOpen(pyGate, Buffer.from("not json .py")),
  true,
  "an unparsable payload is left to the script",
);

assert.equal(stdinIdleMs({}), 2000);
assert.equal(stdinIdleMs({ CLAUDE_PLUGIN_OPTION_STDIN_READ_TIMEOUT: "0.5" }), 500);
assert.equal(stdinIdleMs({ CLAUDE_PLUGIN_OPTION_STDIN_READ_TIMEOUT: "5" }), 5000);
for (const bad of ["0", "0.0", "-1", "abc", "1e3", "", "0.000001"]) {
  assert.equal(stdinIdleMs({ CLAUDE_PLUGIN_OPTION_STDIN_READ_TIMEOUT: bad }), 2000, bad);
}

const launcher = fileURLToPath(new URL("./exec-bash.mjs", import.meta.url));
const root = tempDir("exec-bash-gates-");
const stub = path.join(root, "win32-stub.mjs");
writeFileSync(stub, 'Object.defineProperty(process, "platform", { value: "win32" });\n');

function runNoBash(args, extraEnv = {}, input = "") {
  return spawnSync(
    process.execPath,
    ["--import", pathToFileURL(stub).href, launcher, ...args, "x.sh"],
    {
      env: { SystemRoot: process.env.SystemRoot, PATH: "", ...extraEnv },
      input,
      encoding: "utf8",
    },
  );
}
function assertSkipped(run, label) {
  assert.equal(run.status, 0, `${label}: ${run.stderr}`);
  assert.equal(run.stderr, "", label);
  assert.equal(run.stdout, "", label);
}
function assertReachedBash(run, label) {
  assert.equal(run.status, 1, label);
  assert.match(run.stderr, /no bash found/, label);
}

const editMd = JSON.stringify({
  hook_event_name: "PostToolUse",
  tool_name: "Edit",
  tool_input: { file_path: "a.md" },
});

for (const args of [
  ["--run-if-any-set", "a,b"],
  ["--run-if-any-set", "A,,B"],
  ["--skip-unless-stdin-contains", ""],
]) {
  const run = runNoBash(args, {}, editMd);
  assert.equal(run.status, 1, JSON.stringify(args));
  assert.equal(run.stdout, "", JSON.stringify(args));
  assert.equal(run.stderr.split("\n").length, 2, run.stderr);
  assert.ok(run.stderr.length < 240, run.stderr);
  assert.match(
    run.stderr,
    /^exec-bash: the launcher itself was called wrongly, so no hook ran: usage: --(run-if-any-set|skip-)/,
  );
}

const flag = ["--skip-unless-stdin-contains", "bashEditDiff"];
assertSkipped(
  runNoBash(flag, {}, '{"tool_name":"Bash","tool_response":{"stdout":"x"}}'),
  "no diff",
);
assertSkipped(runNoBash(flag, {}, ""), "empty stdin");
assertReachedBash(
  runNoBash(flag, {}, '{"tool_response":{"bashEditDiff":{"changedFiles":[]}}}'),
  "diff",
);

function runOpen(args, extraEnv, { writeAfterMs = null, payload = "" } = {}) {
  return new Promise((resolve) => {
    const started = Date.now();
    const child = spawn(
      process.execPath,
      ["--import", pathToFileURL(stub).href, launcher, ...args],
      {
        env: { SystemRoot: process.env.SystemRoot, PATH: "", ...extraEnv },
      },
    );
    let stderr = "";
    child.stderr.on("data", (d) => {
      stderr += d;
    });
    child.stdin.on("error", () => {});
    if (writeAfterMs !== null) setTimeout(() => child.stdin.end(payload), writeAfterMs);
    child.on("exit", (code) => {
      child.stdin.destroy();
      resolve({ code, stderr, ms: Date.now() - started });
    });
  });
}

const gated = await runOpen(["--require-true", "TEST_GUARDS_ENABLED", ...flag, "x.sh"], {
  CLAUDE_PLUGIN_OPTION_STDIN_READ_TIMEOUT: "30",
});
assert.equal(gated.code, 0, gated.stderr);
assert.ok(gated.ms < 10000, `closed gate waited on stdin for ${gated.ms} ms`);

const stalled = await runOpen([...flag, "x.sh"], {
  CLAUDE_PLUGIN_OPTION_STDIN_READ_TIMEOUT: "0.3",
});
assert.equal(stalled.code, 0, stalled.stderr);
assert.equal(stalled.stderr, "");

const late = await runOpen(
  [...flag, "x.sh"],
  { CLAUDE_PLUGIN_OPTION_STDIN_READ_TIMEOUT: "5" },
  {
    writeAfterMs: 300,
    payload: '{"bashEditDiff":{}}',
  },
);
assertReachedBash({ status: late.code, stderr: late.stderr }, "payload inside the bound");

const echoScript = path.join(root, "echo-stdin.sh");
writeFileSync(echoScript, "cat\n");
function runBash(args, input, extraEnv = {}) {
  return spawnSync(process.execPath, [launcher, ...args, echoScript], {
    env: { ...process.env, ...extraEnv },
    input,
  });
}
const big = Buffer.from(`{"tool_response":{"bashEditDiff":{"x":"${"y".repeat(200 * 1024)}"}}}`);
const unicode = Buffer.from('{"tool_response":{"bashEditDiff":{"path":"tëst-ü-日本.test.ts"}}}');
const crlf = Buffer.from('{"tool_response":\r\n{"bashEditDiff":{"a":"b\r\n"}}}\r\n');
for (const [label, payload] of [
  ["over 64 KB", big],
  ["non-ASCII", unicode],
  ["CRLF", crlf],
]) {
  const run = runBash(flag, payload);
  assert.equal(run.status, 0, `${label}: ${run.stderr}`);
  assert.ok(
    Buffer.compare(run.stdout, payload) === 0,
    `${label}: payload changed on the way to the script`,
  );
}
const written = Buffer.from(
  `{"tool_calls":[{"tool_name":"Read","tool_input":{"file_path":"r.md"},"tool_response":"${"y".repeat(200 * 1024)}"},\r\n{"tool_name":"Edit","tool_input":{"file_path":"tëst-日本.py"}}]}\r\n`,
);
const writtenRun = runBash(["--skip-unless-batch-writes", "\\.pyi?$"], written);
assert.equal(writtenRun.status, 0, writtenRun.stderr);
assert.ok(
  Buffer.compare(writtenRun.stdout, written) === 0,
  "--skip-unless-batch-writes: payload changed on the way to the script",
);
assert.equal(
  runBash(["--skip-unless-batch-writes", "\\.pyi?$"], batch(["Read", "a.py"])).stdout.length,
  0,
  "a read-only batch never reaches the script",
);

function dripRun(args, chunks, gapMs, extraEnv) {
  return new Promise((resolve) => {
    const child = spawn(process.execPath, [launcher, ...args, echoScript], {
      env: { ...process.env, ...extraEnv },
    });
    const out = [];
    child.stdout.on("data", (d) => out.push(d));
    child.stdin.on("error", () => {});
    let i = 0;
    const next = () => {
      if (i === chunks.length) return child.stdin.end();
      child.stdin.write(chunks[i]);
      i += 1;
      setTimeout(next, gapMs);
    };
    next();
    child.on("close", (code) => resolve({ code, stdout: Buffer.concat(out) }));
  });
}
const drip = ['{"tool_response":', '{"bashEd', 'itDiff":{', '"a":1}}}'];
const dripped = await dripRun(flag, drip, 150, { CLAUDE_PLUGIN_OPTION_STDIN_READ_TIMEOUT: "1" });
assert.equal(dripped.code, 0);
assert.equal(dripped.stdout.toString(), drip.join(""));

const delayed = await new Promise((resolve) => {
  const child = spawn(process.execPath, [launcher, echoScript], {
    env: { ...process.env, CLAUDE_PLUGIN_OPTION_STDIN_READ_TIMEOUT: "0.2" },
  });
  const out = [];
  child.stdout.on("data", (d) => out.push(d));
  setTimeout(() => child.stdin.end("late payload"), 800);
  child.on("close", (code) => resolve({ code, stdout: Buffer.concat(out).toString() }));
});
assert.equal(delayed.code, 0);
assert.equal(delayed.stdout, "late payload");

const LANE = [
  "--run-if-any-set",
  "LANE_STOP_GATE_ARM_ID,LANE_STOP_GATE_ENABLED",
  "--run-if-settings-mention",
  "lane_stop_gate",
];
for (const bad of ["", "A,,B", "lane_stop_gate_arm_id", "-A"]) {
  assert.match(
    parseLaunchArgs(["--run-if-any-set", bad, "x.sh"]).error ?? "",
    /^usage: --run-if-any-set /,
    bad,
  );
}
assert.match(
  parseLaunchArgs(["--run-if-settings-mention", "", "x.sh"]).error ?? "",
  /^usage: --run-if-settings-mention /,
);
assert.match(
  parseLaunchArgs(["--skip-unless-marker", "", "x.sh"]).error ?? "",
  /^usage: --skip-unless-marker /,
);
assert.match(parseLaunchArgs(["--marker-root"]).error ?? "", /^usage: --marker-root /);
assert.match(
  parseLaunchArgs(["--marker-root", "--skip-unless-marker", "m", "x.sh"]).error ?? "",
  /^usage: --marker-root /,
);
assert.equal(
  parseLaunchArgs(["--marker-root", "", "--skip-unless-marker", "m", "x.sh"]).script,
  "x.sh",
);

const OWNER = 1000;
function fakeFs(files = {}, dirs = [], { links = [], owners = {} } = {}) {
  const all = new Map(Object.entries(files));
  return {
    isFile: (p) => all.has(p),
    isDir: (p) => dirs.includes(p),
    lstat: (p) =>
      dirs.includes(p) ? { isDirectory: () => !links.includes(p), uid: owners[p] ?? OWNER } : null,
    read: (p) => (all.has(p) ? Buffer.from(all.get(p)) : null),
    list: (dir) =>
      [...all.keys()].filter((p) => p.startsWith(`${dir}/`)).map((p) => p.slice(dir.length + 1)),
  };
}
const laneGates = parseLaunchArgs([...LANE, "x.sh"]).gates;
assert.equal(needsStdin(laneGates), false);
const CACHE_SCRIPT = "/srv/u/.claude/plugins/cache/m/autonomy/1.0.0/hooks/lane-stop-gate.sh";
const laneOpen = (env, files = {}, extra = {}) =>
  optionGateOpen(laneGates, env, {
    script: CACHE_SCRIPT,
    platform: "linux",
    fs: fakeFs(files),
    ...extra,
  });

for (const c of installPathCases) {
  assert.equal(userSettingsFile(c.path), c.settingsFile, `install-path fixture: ${c.name}`);
}

assert.equal(laneOpen({}), false, "idle");
assert.equal(
  laneOpen({ CLAUDE_PLUGIN_OPTION_LANE_STOP_GATE_ARM_ID: "" }),
  false,
  "an empty value is unset, as -n reads it",
);
assert.equal(
  laneOpen({ CLAUDE_PLUGIN_OPTION_LANE_STOP_GATE_ARM_ID: "arm-0123456789" }),
  true,
  "ARM_ID only",
);
assert.equal(
  laneOpen({ CLAUDE_PLUGIN_OPTION_LANE_STOP_GATE_ENABLED: "true" }),
  true,
  "ENABLED only",
);
assert.equal(
  laneOpen({ CLAUDE_PLUGIN_OPTION_LANE_STOP_GATE_ENABLED: "false" }),
  true,
  "ENABLED set to anything",
);
const userMention = {
  "/srv/u/.claude/settings.json":
    '{"pluginConfigs":{"autonomy@m":{"options":{"lane_stop_gate_enabled":true}}}}',
};
assert.equal(laneOpen({}, userMention), true, "user settings mention");
assert.equal(
  laneOpen({}, { "/srv/u/.claude/settings.json": '{"theme":"dark"}' }),
  false,
  "user settings without it",
);
assert.equal(
  laneOpen({}, userMention, {
    script: "/src/claude-code-plugins/plugins/autonomy/hooks/lane-stop-gate.sh",
  }),
  false,
  "a directory-marketplace load reads no user settings, as the script does not",
);
for (const managed of [
  "/etc/claude-code/managed-settings.json",
  "/etc/claude-code/managed-settings.d/10-lanes.json",
  "/Library/Application Support/ClaudeCode/managed-settings.json",
  "C:/Program Files/ClaudeCode/managed-settings.d/lanes.json",
]) {
  assert.equal(laneOpen({}, { [managed]: '{"lane_stop_gate_enabled":true}' }), true, managed);
}
assert.equal(
  laneOpen({}, { "/etc/claude-code/managed-settings.d/.hidden.json": "lane_stop_gate" }),
  false,
);

const gitBash = "C:\\Program Files\\Git\\bin\\bash.exe";
const winEnv = { ProgramFiles: "C:\\Program Files" };
assert.equal(
  settingsMention("lane_stop_gate", {
    env: winEnv,
    platform: "win32",
    fs: fakeFs({
      [gitBash]: "",
      "C:\\Program Files\\Git/etc/claude-code/managed-settings.json": "lane_stop_gate",
    }),
  }),
  true,
);
const anded = parseLaunchArgs(["--require-true", "X", ...LANE, "x.sh"]).gates;
assert.equal(
  optionGateOpen(
    anded,
    { CLAUDE_PLUGIN_OPTION_LANE_STOP_GATE_ARM_ID: "arm-0123456789" },
    { fs: fakeFs() },
  ),
  false,
);

const MON = "guard-launch-monitor";
const markerGates = parseLaunchArgs([
  "--marker-root",
  "/data",
  "--skip-unless-marker",
  MON,
  "x.sh",
]).gates;
assert.equal(needsStdin(markerGates), true);
const DIR = `/data/${MON}`;
const TMP_DIR = `/case-tmp/disk-hygiene-${MON}`;
const markerOpen = (
  payload,
  files = {},
  dirs = [DIR],
  { gates = markerGates, meta = {}, user = { uid: OWNER } } = {},
) =>
  stdinGateOpen(gates, Buffer.from(payload), {
    env: { TMPDIR: "/case-tmp" },
    platform: "linux",
    ...user,
    fs: fakeFs(files, dirs, meta),
  });
const stop1 = '{"session_id":"sess-1","hook_event_name":"Stop"}';

assert.equal(payloadSessionId(Buffer.from(stop1)), "sess-1");
assert.equal(
  payloadSessionId(Buffer.from('{"hook_event_name":"Stop","session_id":"sess-2"}')),
  "sess-2",
);
assert.equal(markerOpen(stop1), false, "a marker tree with no marker for this session skips");
assert.equal(
  markerOpen(stop1, { [`${DIR}/sess-1.launched`]: "" }),
  true,
  "a recorded session runs",
);
assert.equal(
  markerOpen(stop1, { [`${TMP_DIR}/sess-1.launched`]: "" }),
  true,
  "a marker in the tmp fallback runs",
);
assert.equal(
  markerOpen(stop1, { [`${DIR}/sess-9.launched`]: "" }),
  false,
  "another session's marker does not count",
);
assert.equal(markerOpen(stop1, {}, []), true, "no candidate directory runs");
assert.equal(markerOpen('{"hook_event_name":"Stop","cwd":"/tmp"}'), true, "no session id runs");
assert.equal(markerOpen("not json at all"), true, "a payload that does not parse runs");
assert.equal(markerOpen(""), true, "an empty payload runs");
assert.equal(
  markerOpen('{"hook_event_name":"Stop","session_id":"sess-2"}'),
  false,
  "a reordered payload keys on its id",
);
assert.equal(
  markerOpen('{"hook_event_name":"Stop","session_id":"sess-2"}', {
    [`${DIR}/sess-2.launched`]: "",
  }),
  true,
);
assert.equal(
  markerOpen('{"session_id":"a/b"}', { [`${DIR}/a_b.launched`]: "" }),
  true,
  "unsafe bytes fold to _",
);
assert.equal(markerOpen('{"session_id":"s\u00e9ss"}'), true, "a non-ASCII id runs");
for (const root of ["", "${CLAUDE_PLUGIN_DATA}"]) {
  const gates = parseLaunchArgs(["--marker-root", root, "--skip-unless-marker", MON, "x.sh"]).gates;
  const label = `marker root ${JSON.stringify(root)}`;
  assert.equal(
    markerOpen(stop1, {}, [TMP_DIR], { gates }),
    false,
    `${label}: the script's tmp candidate alone skips`,
  );
  assert.equal(
    markerOpen(stop1, { [`${TMP_DIR}/sess-1.launched`]: "" }, [TMP_DIR], { gates }),
    true,
    `${label}: its marker runs`,
  );
  assert.equal(markerOpen(stop1, {}, [], { gates }), true, `${label}: no tmp directory runs`);
  const link = { links: [TMP_DIR] };
  assert.equal(
    markerOpen(stop1, {}, [TMP_DIR], { gates, meta: link }),
    true,
    `${label}: a symlinked tmp candidate runs`,
  );
  const foreign = { owners: { [TMP_DIR]: OWNER + 1 } };
  assert.equal(
    markerOpen(stop1, {}, [TMP_DIR], { gates, meta: foreign }),
    true,
    `${label}: a foreign-owned tmp candidate runs`,
  );
  assert.equal(
    markerOpen(stop1, {}, [TMP_DIR], { gates, meta: foreign, user: { uid: undefined } }),
    false,
    `${label}: no uid: the tmp candidate skips`,
  );
}
assert.equal(
  markerOpen(stop1, {}, [DIR], { meta: { owners: { [DIR]: OWNER + 1 } } }),
  false,
  "a data-root directory skips whoever owns it",
);
assert.equal(
  markerOpen(stop1, {}, [TMP_DIR]),
  false,
  "a missing marker-root directory beside the tmp candidate skips",
);
const winTmpDir = `C:/t/disk-hygiene-${MON}`;
for (const env of [{ TMPDIR: "C:/t" }, { TEMP: "C:/t" }]) {
  assert.equal(
    stdinGateOpen(markerGates, Buffer.from(stop1), {
      env,
      platform: "win32",
      fs: fakeFs({}, [winTmpDir]),
    }),
    true,
    `win32 ${Object.keys(env)[0]}`,
  );
}

const TOKEN = "1790000000-4242-17\n";
const seenPair = (dir, launched = TOKEN, seen = TOKEN) => ({
  [`${dir}/sess-1.launched`]: launched,
  [`${dir}/sess-1.seen`]: seen,
});
assert.equal(markerOpen(stop1, seenPair(DIR)), false, "a seen launch skips");
assert.equal(
  markerOpen(stop1, seenPair(DIR, TOKEN, "1790000061-4243-18\n")),
  true,
  "a launch since .seen runs",
);
assert.equal(
  markerOpen(stop1, { [`${DIR}/sess-1.launched`]: TOKEN }),
  true,
  "a missing .seen runs",
);
assert.equal(
  markerOpen(stop1, { [`${DIR}/sess-1.launched`]: TOKEN }, [DIR, `${DIR}/sess-1.seen`]),
  true,
  "a .seen that is no file runs",
);
assert.equal(markerOpen(stop1, seenPair(DIR, "", "")), true, "an empty .launched runs");
for (const bad of ["garbage\n", "1-2\n", "1-2-3\nx", "1-2-3\n\n", " 1-2-3\n", "1-2-3\r\n"]) {
  assert.equal(
    markerOpen(stop1, seenPair(DIR, bad, bad)),
    true,
    `a malformed .launched runs: ${JSON.stringify(bad)}`,
  );
}
assert.equal(
  markerOpen(stop1, seenPair(DIR, "1-2-3", "1-2-3")),
  false,
  "a token with no final newline still compares",
);
assert.equal(
  markerOpen(stop1, seenPair(DIR, TOKEN, TOKEN.trim())),
  true,
  ".seen must repeat the bytes",
);
const unreadable = (which) =>
  stdinGateOpen(markerGates, Buffer.from(stop1), {
    env: { TMPDIR: "/case-tmp" },
    platform: "linux",
    uid: OWNER,
    fs: {
      ...fakeFs(seenPair(DIR), [DIR]),
      read: (p) => (p.endsWith(which) ? null : Buffer.from(TOKEN)),
    },
  });
assert.equal(unreadable(".launched"), true, "an unreadable .launched runs");
assert.equal(unreadable(".seen"), true, "an unreadable .seen runs");
assert.equal(
  markerOpen(stop1, { ...seenPair(DIR), [`${TMP_DIR}/sess-1.launched`]: TOKEN }, [DIR, TMP_DIR]),
  true,
  "an unseen launch in an owned tmp candidate runs beside a seen one",
);
assert.equal(
  markerOpen(stop1, { ...seenPair(DIR), ...seenPair(TMP_DIR) }, [DIR, TMP_DIR]),
  false,
  "seen in every candidate skips",
);
const tmpOnlyGates = parseLaunchArgs([
  "--marker-root",
  "",
  "--skip-unless-marker",
  MON,
  "x.sh",
]).gates;
assert.equal(
  markerOpen(stop1, seenPair(TMP_DIR), [TMP_DIR], { gates: tmpOnlyGates }),
  false,
  "a seen launch in an owned tmp candidate skips",
);
assert.equal(
  markerOpen(stop1, seenPair(TMP_DIR), [TMP_DIR], {
    gates: tmpOnlyGates,
    meta: { links: [TMP_DIR] },
  }),
  true,
  "a seen pair in a symlinked tmp candidate runs",
);
const winGates = parseLaunchArgs([
  "--marker-root",
  "C:/data",
  "--skip-unless-marker",
  MON,
  "x.sh",
]).gates;
const winRootDir = `C:/data/${MON}`;
const winOpen = (files, dirs) =>
  stdinGateOpen(winGates, Buffer.from(stop1), {
    env: { TMPDIR: "C:/t" },
    platform: "win32",
    fs: fakeFs(files, dirs),
  });
assert.equal(
  winOpen(seenPair(winRootDir), [winRootDir]),
  false,
  "win32: a seen launch under the marker root skips",
);
assert.equal(
  winOpen({ ...seenPair(winRootDir), ...seenPair(winTmpDir) }, [winRootDir, winTmpDir]),
  true,
  "win32: a launch in a tmp candidate runs, seen or not",
);

assert.equal(stdinStallOpen(markerGates), true);
assert.equal(stdinStallOpen(scan.gates), false);
assert.equal(stdinStallOpen([...markerGates, ...scan.gates]), false);

const ranScript = path.join(root, "ran.sh");
writeFileSync(ranScript, 'cat >"$1"\n');
const sentinel = path.join(root, "ran.txt");
const cleanEnv = Object.fromEntries(
  Object.entries(process.env).filter(
    ([k]) => !k.startsWith("CLAUDE_PLUGIN_OPTION_LANE_STOP_GATE_"),
  ),
);
function liveRun(args, script, input, extraEnv = {}) {
  rmSync(sentinel, { force: true });
  const run = spawnSync(process.execPath, [launcher, ...args, script, sentinel], {
    env: { ...cleanEnv, ...extraEnv },
    input,
    encoding: "utf8",
  });
  assert.equal(run.status, 0, run.stderr);
  assert.equal(run.stderr, "");
  return existsSync(sentinel) ? readFileSync(sentinel, "utf8") : null;
}

const laneHooks = path.join(root, "cfg", "plugins", "cache", "m", "autonomy", "1.0.0", "hooks");
mkdirSync(laneHooks, { recursive: true });
const laneScript = path.join(laneHooks, "ran.sh").replaceAll("\\", "/");
writeFileSync(laneScript, 'cat >"$1"\n');
const lanePayload = '{"session_id":"live","hook_event_name":"Stop"}';
if (!settingsMention("lane_stop_gate", { script: laneScript })) {
  assert.equal(liveRun(LANE, laneScript, lanePayload), null, "idle: no bash child");
}
assert.equal(
  liveRun(LANE, laneScript, lanePayload, {
    CLAUDE_PLUGIN_OPTION_LANE_STOP_GATE_ARM_ID: "arm-0123456789",
  }),
  lanePayload,
);
assert.equal(
  liveRun(LANE, laneScript, lanePayload, { CLAUDE_PLUGIN_OPTION_LANE_STOP_GATE_ENABLED: "true" }),
  lanePayload,
);
writeFileSync(
  path.join(root, "cfg", "settings.json"),
  '{"pluginConfigs":{"autonomy@m":{"options":{"lane_stop_gate_enabled":true}}}}',
);
assert.equal(liveRun(LANE, laneScript, lanePayload), lanePayload, "user settings mention");

const markerRoot = path.join(root, "data");
const liveTmp = path.join(root, "tmp");
mkdirSync(path.join(markerRoot, MON), { recursive: true });
mkdirSync(liveTmp);
const session = `live-${process.pid}`;
const markerArgs = ["--marker-root", markerRoot, "--skip-unless-marker", MON];
const markerEnv = { TMPDIR: liveTmp, TEMP: liveTmp, TMP: liveTmp };
const stopPayload = `{"session_id":"${session}","hook_event_name":"Stop"}`;
assert.equal(
  liveRun(markerArgs, ranScript, stopPayload, markerEnv),
  null,
  "no marker: no bash child",
);
assert.equal(
  liveRun(markerArgs, ranScript, '{"hook_event_name":"Stop"}', markerEnv),
  '{"hook_event_name":"Stop"}',
);
writeFileSync(path.join(markerRoot, MON, `${session}.launched`), "");
assert.equal(liveRun(markerArgs, ranScript, stopPayload, markerEnv), stopPayload, "marker present");
writeFileSync(path.join(markerRoot, MON, `${session}.launched`), TOKEN);
writeFileSync(path.join(markerRoot, MON, `${session}.seen`), TOKEN);
assert.equal(
  liveRun(markerArgs, ranScript, stopPayload, markerEnv),
  null,
  "a seen launch: no bash child",
);
writeFileSync(path.join(markerRoot, MON, `${session}.launched`), "1790000061-4243-18\n");
assert.equal(
  liveRun(markerArgs, ranScript, stopPayload, markerEnv),
  stopPayload,
  "a launch since .seen runs",
);
rmSync(path.join(markerRoot, MON), { recursive: true });
assert.equal(
  liveRun(markerArgs, ranScript, stopPayload, markerEnv),
  stopPayload,
  "no marker directory",
);
mkdirSync(path.join(markerRoot, MON));

if (process.platform !== "win32") {
  const tmpOnly = ["--marker-root", "", "--skip-unless-marker", MON];
  const tmpCandidate = path.join(liveTmp, `disk-hygiene-${MON}`);
  mkdirSync(tmpCandidate);
  assert.equal(
    liveRun(tmpOnly, ranScript, stopPayload, markerEnv),
    null,
    "an owned tmp candidate skips",
  );
  rmSync(tmpCandidate, { recursive: true });
  const planted = path.join(root, "planted");
  mkdirSync(planted);
  symlinkSync(planted, tmpCandidate);
  assert.equal(
    liveRun(tmpOnly, ranScript, stopPayload, markerEnv),
    stopPayload,
    "a symlinked tmp candidate runs",
  );
  rmSync(tmpCandidate);
}

const partial = `{"session_id":"${session}"`;
const stalledRun = await new Promise((resolve) => {
  rmSync(sentinel, { force: true });
  const child = spawn(process.execPath, [launcher, ...markerArgs, ranScript, sentinel], {
    env: { ...cleanEnv, ...markerEnv, CLAUDE_PLUGIN_OPTION_STDIN_READ_TIMEOUT: "0.3" },
  });
  child.stdin.on("error", () => {});
  child.stdin.write(partial);
  child.on("exit", (code) => {
    child.stdin.destroy();
    resolve(code);
  });
});
assert.equal(stalledRun, 0);
assert.equal(readFileSync(sentinel, "utf8"), partial, "a stall runs the script with what arrived");

process.stdout.write(
  "exec-bash gates: option list, stdin predicate, lane-stop any-of gate, launch marker, stall, and byte-for-byte delivery passed.\n",
);
