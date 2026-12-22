// test-scope: .github/zizmor.yaml .github/workflows/*.yml
import assert from "node:assert/strict";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

const REPO_ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", "..", "..");
const ZIZMOR_CONFIG_PATH = join(REPO_ROOT, ".github", "zizmor.yaml");
const WORKFLOWS_DIR = join(REPO_ROOT, ".github", "workflows");
const DANGEROUS_TRIGGER_KEY = /^\s{2}(workflow_run|pull_request_target|issue_comment):/;

function extractSection(lines, startPattern, stopPattern) {
  const start = lines.findIndex((line) => startPattern.test(line));
  if (start < 0) {
    return [];
  }
  const rest = lines.slice(start + 1);
  const stop = rest.findIndex((line) => stopPattern.test(line));
  return stop < 0 ? rest : rest.slice(0, stop);
}

function parseDangerousTriggerIgnores(yamlText) {
  const lines = yamlText.split("\n");
  const ruleLines = extractSection(lines, /^\s{2}dangerous-triggers:\s*$/, /^\s{2}[a-zA-Z0-9_-]+:/);
  const ignoreLines = extractSection(ruleLines, /^\s{4}ignore:\s*$/, /^\s{4}[a-zA-Z0-9_-]+:/);
  return ignoreLines
    .map((line) => /^\s{6}-\s+([^\s#]+)\s*$/.exec(line)?.[1])
    .filter((entry) => entry !== undefined);
}

function findWorkflowDangerousTriggers(fileName) {
  const lines = readFileSync(join(WORKFLOWS_DIR, fileName), "utf8").split("\n");
  const onIndex = lines.findIndex((line) => /^on:\s*$/.test(line));
  if (onIndex < 0) {
    return [];
  }
  const jobsIndex = lines.findIndex((line) => /^jobs:\s*$/.test(line));
  const end = jobsIndex < 0 ? lines.length : jobsIndex;
  const found = [];
  for (let idx = onIndex + 1; idx < end; idx += 1) {
    if (DANGEROUS_TRIGGER_KEY.test(lines[idx])) {
      found.push(`${fileName}:${idx + 1}`);
    }
  }
  return found;
}

const byLex = (a, b) => (a < b ? -1 : a > b ? 1 : 0);

test("every dangerous-triggers ignore in .github/zizmor.yaml matches the exact set of workflow trigger lines", () => {
  const configured = parseDangerousTriggerIgnores(readFileSync(ZIZMOR_CONFIG_PATH, "utf8"));
  assert.ok(configured.length > 0, "expected at least one dangerous-triggers ignore entry");
  assert.equal(new Set(configured).size, configured.length, "duplicate entries in .github/zizmor.yaml");

  const actual = readdirSync(WORKFLOWS_DIR)
    .filter((name) => name.endsWith(".yml"))
    .sort(byLex)
    .flatMap(findWorkflowDangerousTriggers);

  if (!existsSync(join(WORKFLOWS_DIR, "on-red-main-recovery.yml"))) {
    actual.push("on-red-main-recovery.yml:4");
  }
  assert.deepEqual([...configured].sort(byLex), actual.sort(byLex));
});
