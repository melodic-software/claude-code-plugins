import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { repoUrl } from "../../scripts/lib/github-test-helpers.mjs";
import { budgetFile } from "../../scripts/lib/pipeline-libraries.mjs";
import { FILE_ONLY_FIELDS } from "./rate-guard.mjs";

const RATE_LIMITS = budgetFile("rate-limits.json");

const SCHEMA_PATH = repoUrl("schemas/pr-pipeline/pr-pipeline.schema.json");

test("the source-control plugin's checkout defaults agree with the pinned rate guard", () => {
  assert.deepEqual(
    JSON.parse(readFileSync(new URL("./rate-limits.json", import.meta.url), "utf8")),
    JSON.parse(readFileSync(RATE_LIMITS, "utf8")),
  );
});

test("the schema states no limits.api default: the pinned rate-limits.json defines the schema's pools and fields", () => {
  const schema = JSON.parse(readFileSync(SCHEMA_PATH, "utf8"));
  const defaults = JSON.parse(readFileSync(RATE_LIMITS, "utf8"));
  const entries = schema.properties.limits.properties.api.properties;
  const pools = [schema.$defs["api-pool"], schema.$defs["api-content-pool"]];
  for (const [name, entry] of Object.entries(entries)) {
    assert.equal("default" in entry, false, name);
  }
  for (const pool of pools) {
    for (const [field, property] of Object.entries(pool.properties)) {
      assert.equal("default" in property, false, field);
    }
  }
  assert.deepEqual(new Set(Object.keys(defaults)), new Set(Object.keys(entries)));
  for (const [name, fields] of Object.entries(defaults)) {
    const allowed = [
      ...Object.keys(
        schema.$defs[name === "content-creation" ? "api-content-pool" : "api-pool"].properties,
      ),
      ...FILE_ONLY_FIELDS,
    ];
    assert.deepEqual(
      Object.keys(fields).filter((field) => !allowed.includes(field)),
      [],
      name,
    );
  }
  for (const pool of pools) {
    for (const field of FILE_ONLY_FIELDS) {
      assert.equal(
        field in pool.properties,
        false,
        `${field} is file-only, so no pool's schema names it`,
      );
    }
  }
  assert.equal(
    defaults["github-token"]["start-gate"],
    0.1,
    "start-gate stays valid in rate-limits.json",
  );
});
