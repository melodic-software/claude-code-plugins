import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

const text = readFileSync(new URL("../../workflows/intake-label-outside-actor-activity.yml", import.meta.url), "utf8");

test("the five triggers and their types, unlabeled included where the label can be removed", () => {
  const on = text.slice(text.indexOf("\non:\n"), text.indexOf("\npermissions: {}\n"));
  const triggers = [...on.matchAll(/\n {2}([a-z_]+):.*\n {4}types: \[([a-z, ]+)\]/g)].map((m) => `${m[1]} ${m[2]}`);
  assert.deepEqual(triggers, [
    "issues opened, edited, reopened, unlabeled",
    "issue_comment created, edited",
    "pull_request_review submitted, edited",
    "pull_request_review_comment created, edited",
    "pull_request_target opened, edited, synchronize, reopened, unlabeled",
  ]);
});

test("intake-label-outside-actor-activity delegates to ci-workflows reusable with explicit runner and minimal permissions", () => {
  assert.match(text, /\npermissions: \{\}\n/);
  assert.match(text, /uses: melodic-software\/ci-workflows\/\.github\/workflows\/intake-label-outside-actor-activity\.yml@main/);
  assert.match(text, /runner: ubuntu-24\.04/);
  assert.doesNotMatch(text, /fromJSON\(/);
});
