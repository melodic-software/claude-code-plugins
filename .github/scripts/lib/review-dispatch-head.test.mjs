import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

const WORKFLOW = new URL("../../workflows/on-pull-request-review.yml", import.meta.url);
const text = readFileSync(WORKFLOW, "utf8");

test("on-pull-request-review delegates trigger and dispatch head checks to ci-workflows resolve-pr-review-trigger", () => {
  assert.match(
    text,
    /uses: melodic-software\/ci-workflows\/\.github\/actions\/resolve-pr-review-trigger@main/,
  );
  assert.match(
    text,
    /uses: melodic-software\/ci-workflows\/\.github\/actions\/report-api-budget@main/,
  );
  assert.match(text, /needs\.resolve-trigger\.outputs\.proceed == 'true'/);
  assert.match(text, /!cancelled\(\)/);
  assert.match(text, /github\.event\.pull_request\.base\.ref == github\.event\.repository\.default_branch/);
  assert.doesNotMatch(text, /49699333|337859524|magic-id: allow/);
  assert.doesNotMatch(text, /run: \|/);
});
