// test-scope: plugins/source-control/skills/babysit-prs/scripts/*.py plugins/source-control/lib/yaml-subset.awk plugins/source-control/lib/parse-concern-value.sh
// test-scope: lib/merge-readiness.sh lib/parse-concern-value.sh .github/workflows/pr-require-checks.yml .github/actions/pr-require-checks/select-tests/action.yml .github/capabilities/pr-checks/read-queue-rules.ts scripts/ci-hold-merge-group.sh plugins/source-control/.claude-plugin/plugin.json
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
const POLICY_DIR = join(ROOT, "plugins/source-control/skills/babysit-prs/scripts");
const UNREADABLE = "merge:\n  rung: [C2\n";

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
const fallback = (value) => ({ absent: value, "a non-boolean string": value, 'quoted "tRuE"': value, "an unreadable file": value });
const EXPECTED = {
  "merge.untrusted-removal-bot-hold": { ...on, ...fallback(true) },
  "merge.pin-hold": { ...on, ...fallback(false) },
  "merge.verify-approval-lift": { ...on, ...fallback(false) },
  "merge.diff-check.path-holds": { ...on, ...fallback(false) },
  "merge.diff-check.high-path-floor": { ...on, ...fallback(false) },
  "merge.lane-source-hold": { ...on, ...fallback(true) },
  "merge.escalation-freeze-on-comment": { ...on, ...fallback(false) },
  "merge.escalation-trusted-push": { ...on, ...fallback(false) },
  "merge.vouch-provenance-hold": { ...on, ...fallback(false) },
};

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

function workflowAnswer(key, text) {
  const dir = tempDir("hold-switches-");
  writeFileSync(join(dir, "pr-pipeline.yaml"), text);
  const json = spawnSync("yq", ["-o=json", "-I=0", ".", join(dir, "pr-pipeline.yaml")], { encoding: "utf8" });
  const config = join(dir, "pr-pipeline.json");
  if (json.status === 0) {
    writeFileSync(config, json.stdout);
  }
  return JSON.parse(run(process.execPath, [MODULE, "switches", config]))[key];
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
  return JSON.parse(run("python3", ["-c", PYTHON, POLICY_DIR, JSON.stringify(texts), JSON.stringify(PYTHON_FIELDS)]));
}

const SHELL = `. "$1" && jq -rn --arg c "$2" "$MG_SWITCH_JQ"' {c: $c} | switch("verify-approval-lift"; false)'`;
const shellAnswer = (text) => JSON.parse(run("bash", ["-c", SHELL, "bash", join(ROOT, "lib/merge-readiness.sh"), text]).trim());

test("the expected table names every merge.* hold switch merge-holds.mjs decides", () => {
  assert.deepEqual(Object.keys(EXPECTED).sort(), Object.keys(HOLD_SWITCHES).sort());
});

test("every gate reads each hold switch the same way for true, false, absent, a non-boolean string and an unreadable file", () => {
  const rows = Object.entries(EXPECTED).flatMap(([key, byCase]) =>
    Object.entries(byCase).map(([name, expected]) => ({ key, name, expected, text: configText(key, CASES[name]) })),
  );
  const python = pythonAnswers(rows.map(({ text }) => text));
  for (const [key, value] of Object.entries(python.table)) {
    assert.equal(value, HOLD_SWITCHES[key], `babysit_merge_policy.py HOLD_SWITCHES ${key} matches merge-holds.mjs`);
  }
  rows.forEach(({ key, name, expected, text }, index) => {
    const label = `${key} ${name}`;
    assert.equal(workflowAnswer(key, text), expected, `merge-holds.mjs (workflow, enable-auto-merge, report-outcome): ${label}`);
    if (key in PYTHON_FIELDS) {
      assert.equal(python.answers[index][key], expected, `babysit_merge_policy.py read_config_at: ${label}`);
    }
    if (key === "merge.verify-approval-lift") {
      assert.equal(shellAnswer(text), expected, `merge-readiness.sh: ${label}`);
    }
  });
  assert.equal(python.pinHoldsUnread, EXPECTED["merge.pin-hold"]["an unreadable file"], "babysit_merge_policy.py pin_holds with the default branch's config unreadable");
  assert.equal(
    python.vouchHoldsUnread,
    EXPECTED["merge.vouch-provenance-hold"]["an unreadable file"],
    "babysit_merge_policy.py vouch_provenance_holds with the default branch's config unreadable",
  );
});

test("pr-require-checks.yml, read-queue-rules.ts, and ci-hold-merge-group.sh read hold switches only through merge-holds.mjs switches, by keys HOLD_SWITCHES has", () => {
  const files = [
    ".github/workflows/pr-require-checks.yml",
    ".github/actions/pr-require-checks/select-tests/action.yml",
    ".github/capabilities/pr-checks/read-queue-rules.ts",
    "scripts/ci-hold-merge-group.sh",
  ];
  const lines = files.flatMap((file) =>
    readFileSync(join(ROOT, file), "utf8")
      .split("\n")
      .map((line, index) => ({ file, index: index + 1, line })),
  );
  const leaves = Object.keys(HOLD_SWITCHES).map((key) => key.split(".").at(-1));
  const yqReads = lines.flatMap(({ file, index, line }) =>
    /\byq\b/.test(line) && !line.trimStart().startsWith("#") && leaves.some((leaf) => line.includes(leaf)) ? [`${file}:${index}: ${line.trim()}`] : [],
  );
  assert.deepEqual(yqReads, [], "no yq expression reads a merge.* hold switch");
  const lookups = lines.flatMap(({ file, index, line }) =>
    [...line.matchAll(/(?:\."|\["?)(merge\.[^"\]]+)"/g)].map(([, key]) => ({ key, at: `${file}:${index}` })),
  );
  for (const { key, at } of lookups) {
    assert.ok(key in HOLD_SWITCHES, `${at} looks up ${key}, which HOLD_SWITCHES does not have`);
  }
  assert.deepEqual(
    [...new Set(lookups.map(({ key }) => key))].sort(),
    ["merge.pin-hold", "merge.untrusted-removal-bot-hold"],
    "the queue rules and the merge-group untrusted-provenance step take their switches from switches",
  );
  assert.equal(lookups.filter(({ key }) => key === "merge.pin-hold").length, 1, "merge.pin-hold is looked up in the queue rules step");
});
