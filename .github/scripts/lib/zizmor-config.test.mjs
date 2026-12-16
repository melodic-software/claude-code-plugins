// test-scope: .github/zizmor.yaml .github/workflows/*.yml
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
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

function assertTriggerPin(entry) {
  const match = /^([a-zA-Z0-9._-]+\.yml):(\d+)$/.exec(entry);
  assert.ok(match, `expected file.yml:LINE format, got: ${entry}`);
  const [, fileName, rawLine] = match;
  const lineNumber = Number.parseInt(rawLine, 10);
  const lines = readFileSync(join(WORKFLOWS_DIR, fileName), "utf8").split("\n");
  const targetLine = lines[lineNumber - 1] ?? "";
  assert.match(
    targetLine,
    DANGEROUS_TRIGGER_KEY,
    `${entry} points to ${JSON.stringify(targetLine)} instead of a dangerous trigger key`,
  );
  const onIndex = lines.findIndex((line) => /^on:\s*$/.test(line));
  const jobsIndex = lines.findIndex((line) => /^jobs:\s*$/.test(line));
  assert.ok(onIndex >= 0 && lineNumber - 1 > onIndex, `${entry} must be inside on:`);
  assert.ok(jobsIndex < 0 || lineNumber - 1 < jobsIndex, `${entry} must precede jobs:`);
}

test("every dangerous-triggers ignore in .github/zizmor.yaml pins an exact trigger key line", () => {
  const entries = parseDangerousTriggerIgnores(readFileSync(ZIZMOR_CONFIG_PATH, "utf8"));
  assert.ok(entries.length > 0, "expected at least one dangerous-triggers ignore entry");
  assert.equal(new Set(entries).size, entries.length, "duplicate entries in .github/zizmor.yaml");
  for (const entry of entries) {
    assertTriggerPin(entry);
  }
});
