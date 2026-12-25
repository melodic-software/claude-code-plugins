// test-scope: docs/conventions/pr-pipeline/pr-pipeline.schema.json plugins/source-control/skills/babysit-prs/scripts/*.py plugins/source-control/lib/yaml-subset.awk plugins/source-control/lib/parse-concern-value.sh scripts/plugin-bundles.d/contracts.txt scripts/plugin-bundles/package.json
// test-scope: lib/merge-readiness.sh lib/parse-concern-value.sh .github/workflows/pr-require-checks.yml .github/actions/log-api-budget/rate-limits.json .github/actions/pr-require-checks/select-tests/action.yml .github/capabilities/pr-checks/read-queue-rules.ts .github/scripts/pr-require-checks/resolve-queue-hold-options.mjs plugins/source-control/.claude-plugin/plugin.json
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { REPO_ROOT } from "../lib/github-repo-root.mjs";
import { tempDir } from "../lib/github-test-helpers.mjs";
import { HOLD_SWITCHES } from "./merge-holds.mjs";

const ROOT = REPO_ROOT;
const MODULE = fileURLToPath(new URL("./merge-holds.mjs", import.meta.url));
const SCHEMA_PATH = join(ROOT, "docs/conventions/pr-pipeline/pr-pipeline.schema.json");
const MERGE_READINESS_PATH = join(ROOT, "lib/merge-readiness.sh");
function resolvePolicyDir() {
  const res = spawnSync(
    "bash",
    [
      join(ROOT, "scripts/ensure-assembled-plugins.sh"),
      "--resolve",
      "plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy.py",
    ],
    {
      cwd: ROOT,
      encoding: "utf8",
    },
  );
  if (res.status !== 0 || !res.stdout.trim()) {
    throw new Error(
      `ensure-assembled-plugins.sh failed (status ${res.status}): ${res.stderr?.trim() || "empty output"}`,
    );
  }
  return join(res.stdout.trim(), "..");
}
const POLICY_DIR = resolvePolicyDir();
const UNREADABLE = "merge:\n  rung: [C2\n";

const NON_HOLD_SWITCH_BOOLEANS = new Set(["merge.report-only", "merge.require-verifier-verdict"]);

function collectSchemaBooleans(props, prefix, defaults) {
  for (const [name, entry] of Object.entries(props)) {
    if (!entry || typeof entry !== "object") {
      continue;
    }
    const key = `${prefix}.${name}`;
    if (entry.type === "boolean") {
      if (entry.deprecated || NON_HOLD_SWITCH_BOOLEANS.has(key)) {
        continue;
      }
      assert.equal(
        typeof entry.default,
        "boolean",
        `pr-pipeline.schema.json ${key} must declare a boolean default`,
      );
      defaults[key] = entry.default;
    } else if (
      entry.type === "object" &&
      entry.properties &&
      typeof entry.properties === "object"
    ) {
      collectSchemaBooleans(entry.properties, key, defaults);
    }
  }
}

function schemaHoldSwitchDefaults(schema) {
  const mergeProps = schema?.$defs?.merge?.properties;
  assert.ok(
    mergeProps && typeof mergeProps === "object",
    "pr-pipeline.schema.json must define $defs.merge.properties",
  );
  const defaults = {};
  collectSchemaBooleans(mergeProps, "merge", defaults);
  assert.ok(
    Object.keys(defaults).length > 0,
    "pr-pipeline.schema.json must define at least one merge.* hold switch",
  );
  return defaults;
}

const byName = (a, b) => a.localeCompare(b);

function assertHoldSwitchParity(schemaDefaults, jsTable, pyTable, shVerifyApprovalLiftDefault) {
  const schemaKeys = Object.keys(schemaDefaults).sort(byName);
  assert.deepEqual(
    Object.keys(jsTable).sort(byName),
    schemaKeys,
    "HOLD_SWITCHES keys must match pr-pipeline.schema.json",
  );
  assert.deepEqual(
    Object.keys(pyTable).sort(byName),
    schemaKeys,
    "babysit_merge_policy.py HOLD_SWITCHES keys must match pr-pipeline.schema.json",
  );
  for (const [key, schemaDefault] of Object.entries(schemaDefaults)) {
    assert.equal(
      jsTable[key],
      schemaDefault,
      `merge-holds.mjs HOLD_SWITCHES[${key}] differs from pr-pipeline.schema.json default`,
    );
    assert.equal(
      pyTable[key],
      schemaDefault,
      `babysit_merge_policy.py HOLD_SWITCHES[${key}] differs from pr-pipeline.schema.json default`,
    );
  }
  assert.equal(
    shVerifyApprovalLiftDefault,
    schemaDefaults["merge.verify-approval-lift"],
    "lib/merge-readiness.sh MG_VERIFY_APPROVAL_LIFT_DEFAULT differs from pr-pipeline.schema.json default for merge.verify-approval-lift",
  );
}

const LIVE_SCHEMA = JSON.parse(readFileSync(SCHEMA_PATH, "utf8"));
const SCHEMA_DEFAULTS = schemaHoldSwitchDefaults(LIVE_SCHEMA);

const CASES = {
  true: "true",
  "YAML True": "True",
  'quoted "true"': '"true"',
  'quoted "True"': '"True"',
  'quoted "TRUE"': '"TRUE"',
  false: "false",
  'quoted "False"': '"False"',
  'quoted "FALSE"': '"FALSE"',
  absent: null,
  "a non-boolean string": "maybe",
  'quoted "tRuE"': '"tRuE"',
  "an unreadable file": UNREADABLE,
};
const on = {
  true: true,
  "YAML True": true,
  'quoted "true"': true,
  'quoted "True"': true,
  'quoted "TRUE"': true,
  false: false,
  'quoted "False"': false,
  'quoted "FALSE"': false,
};
const fallback = (value) => ({
  absent: value,
  "a non-boolean string": value,
  'quoted "tRuE"': value,
  "an unreadable file": value,
});
const EXPECTED = Object.fromEntries(
  Object.entries(SCHEMA_DEFAULTS).map(([key, defaultValue]) => [
    key,
    { ...on, ...fallback(defaultValue) },
  ]),
);

function configText(key, value) {
  if (value === UNREADABLE) {
    return UNREADABLE;
  }
  if (value === null) {
    return "merge:\n  rung: off\n";
  }
  const parts = key.split(".");
  return `${parts.map((part, depth) => `${"  ".repeat(depth)}${part}:${depth === parts.length - 1 ? ` ${value}` : ""}`).join("\n")}\n`;
}

const run = (command, args, input) => {
  const result = spawnSync(command, args, { encoding: "utf8", input });
  assert.equal(result.status, 0, `${command} ${args.join(" ")}: ${result.stderr}`);
  return result.stdout;
};

const switchesByText = new Map();
function workflowSwitches(text) {
  if (switchesByText.has(text)) {
    return switchesByText.get(text);
  }
  const dir = tempDir("hold-switches-");
  writeFileSync(join(dir, "pr-pipeline.yaml"), text);
  const json = spawnSync("yq", ["-o=json", "-I=0", ".", join(dir, "pr-pipeline.yaml")], {
    encoding: "utf8",
  });
  const config = join(dir, "pr-pipeline.json");
  if (json.status === 0) {
    writeFileSync(config, json.stdout);
  }
  const switches = JSON.parse(run(process.execPath, [MODULE, "switches", config]));
  switchesByText.set(text, switches);
  return switches;
}

const PYTHON_FIELDS = {
  "merge.pin-hold": "pin_hold",
  "merge.diff-check.path-holds": "path_holds",
  "merge.diff-check.high-path-floor": "high_path_floor",
  "merge.vouch-provenance-hold": "vouch_provenance_hold",
};
const PYTHON = `
import json, sys
sys.path.insert(0, sys.argv[1])
import babysit_merge_policy as p
texts = json.loads(sys.argv[2])
fields = json.loads(sys.argv[3])
def answer(text):
    config = p.read_config_at("o/r", "a" * 40, lambda path, sha: text if path == p.CONFIG_PATH else None)
    return {key: getattr(config, field) for key, field in fields.items()}
def unread(repo, branch=None):
    raise p.PolicyReadError("unreadable")
p._default_branch_config = unread
print(json.dumps({"answers": [answer(t) for t in texts], "table": p.HOLD_SWITCHES, "pinHoldsUnread": p.pin_holds("o/r"), "vouchHoldsUnread": p.vouch_provenance_holds("o/r")}))
`;

function pythonAnswers(texts) {
  return JSON.parse(
    run("python3", [
      "-c",
      PYTHON,
      POLICY_DIR,
      JSON.stringify(texts),
      JSON.stringify(PYTHON_FIELDS),
    ]),
  );
}

const SHELL_DEFAULT = `. "$1" && printf '%s' "$MG_VERIFY_APPROVAL_LIFT_DEFAULT"`;
const shellVerifyApprovalLiftDefault = () =>
  JSON.parse(run("bash", ["-c", SHELL_DEFAULT, "bash", MERGE_READINESS_PATH]).trim());
const SHELL = `. "$1" && jq -rn --arg c "$2" --argjson lift_default "$MG_VERIFY_APPROVAL_LIFT_DEFAULT" "$MG_SWITCH_JQ"' {c: $c} | switch("verify-approval-lift"; $lift_default)'`;
const shellAnswer = (text) =>
  JSON.parse(run("bash", ["-c", SHELL, "bash", MERGE_READINESS_PATH, text]).trim());

test("pr-pipeline.schema.json defaults match merge-holds.mjs, babysit_merge_policy_types.py, and lib/merge-readiness.sh", () => {
  const python = pythonAnswers([]);
  const shDefault = shellVerifyApprovalLiftDefault();
  assertHoldSwitchParity(SCHEMA_DEFAULTS, HOLD_SWITCHES, python.table, shDefault);
  const shSource = readFileSync(MERGE_READINESS_PATH, "utf8");
  assert.match(
    shSource,
    /switch\("verify-approval-lift"; \$lift_default\)/,
    "lib/merge-readiness.sh must read verify-approval-lift default from MG_VERIFY_APPROVAL_LIFT_DEFAULT",
  );
});

test("every gate reads each hold switch the same way for true, false, absent, a non-boolean string and an unreadable file", () => {
  const rows = Object.entries(EXPECTED).flatMap(([key, byCase]) =>
    Object.entries(byCase).map(([name, expected]) => ({
      key,
      name,
      expected,
      text: configText(key, CASES[name]),
    })),
  );
  const python = pythonAnswers(rows.map(({ text }) => text));
  for (const [key, value] of Object.entries(python.table)) {
    assert.equal(
      value,
      HOLD_SWITCHES[key],
      `babysit_merge_policy.py HOLD_SWITCHES ${key} matches merge-holds.mjs`,
    );
  }
  rows.forEach(({ key, name, expected, text }, index) => {
    const label = `${key} ${name}`;
    assert.equal(
      workflowSwitches(text)[key],
      expected,
      `merge-holds.mjs (workflow, enable-auto-merge, report-outcome): ${label}`,
    );
    if (key in PYTHON_FIELDS) {
      assert.equal(
        python.answers[index][key],
        expected,
        `babysit_merge_policy.py read_config_at: ${label}`,
      );
    }
    if (key === "merge.verify-approval-lift") {
      assert.equal(shellAnswer(text), expected, `merge-readiness.sh: ${label}`);
    }
  });
  assert.equal(
    python.pinHoldsUnread,
    EXPECTED["merge.pin-hold"]["an unreadable file"],
    "babysit_merge_policy.py pin_holds with the default branch's config unreadable",
  );
  assert.equal(
    python.vouchHoldsUnread,
    EXPECTED["merge.vouch-provenance-hold"]["an unreadable file"],
    "babysit_merge_policy.py vouch_provenance_holds with the default branch's config unreadable",
  );
});

test("pr-require-checks.yml, read-queue-rules.ts, and resolve-queue-hold-options.mjs read hold switches only through merge-holds.mjs switches, by keys HOLD_SWITCHES has", () => {
  const files = [
    ".github/workflows/pr-require-checks.yml",
    ".github/actions/pr-require-checks/select-tests/action.yml",
    ".github/capabilities/pr-checks/read-queue-rules.ts",
    ".github/scripts/pr-require-checks/resolve-queue-hold-options.mjs",
  ];
  const lines = files.flatMap((file) =>
    readFileSync(join(ROOT, file), "utf8")
      .split("\n")
      .map((line, index) => ({ file, index: index + 1, line })),
  );
  const leaves = Object.keys(HOLD_SWITCHES).map((key) => key.split(".").at(-1));
  const yqReads = lines.flatMap(({ file, index, line }) =>
    /\byq\b/.test(line) &&
    !line.trimStart().startsWith("#") &&
    leaves.some((leaf) => line.includes(leaf))
      ? [`${file}:${index}: ${line.trim()}`]
      : [],
  );
  assert.deepEqual(yqReads, [], "no yq expression reads a merge.* hold switch");
  const lookups = lines.flatMap(({ file, index, line }) =>
    [...line.matchAll(/(?:\."|\["?)(merge\.[^"\]]+)"/g)].map(([, key]) => ({
      key,
      at: `${file}:${index}`,
    })),
  );
  for (const { key, at } of lookups) {
    assert.ok(key in HOLD_SWITCHES, `${at} looks up ${key}, which HOLD_SWITCHES does not have`);
  }
  assert.deepEqual(
    [...new Set(lookups.map(({ key }) => key))].sort(),
    ["merge.pin-hold", "merge.untrusted-removal-bot-hold"],
    "the queue rules and the merge-group untrusted-provenance step take their switches from switches",
  );
  assert.equal(
    lookups.filter(({ key }) => key === "merge.pin-hold").length,
    1,
    "merge.pin-hold is looked up in the queue rules step",
  );
});
