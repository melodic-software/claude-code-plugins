import assert from "node:assert/strict";
import { mkdirSync, readFileSync, symlinkSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { tempDir } from "../../../lib/test-tmp.mjs";
import { main, resolveFactoryGrant } from "./resolve-factory-grant.mjs";

const REPO_ROOT = fileURLToPath(new URL("../../../", import.meta.url));

const LIVE_CASES = [
  [
    "upstream-apply-changelog",
    "apply-changelog",
    "read",
    { contents: "read", "pull-requests": "read", issues: "read" },
  ],
  [
    "upstream-apply-changelog",
    "apply-changelog-branches",
    "mutate-branch",
    { contents: "write", "pull-requests": "read", issues: "read" },
  ],
  [
    "upstream-apply-changelog",
    "publish-changelog-intake",
    "publish-pr",
    { contents: "read", "pull-requests": "write", issues: "write" },
  ],
  [
    "upstream-apply-changelog",
    "push-native-baseline-branch",
    "mutate-branch",
    { contents: "write", "pull-requests": "read", issues: "read" },
  ],
  [
    "upstream-apply-changelog",
    "publish-native-baseline-pr",
    "publish-pr",
    { contents: "read", "pull-requests": "write", issues: "write" },
  ],
  [
    "maintenance-tidy-code-upkeep",
    "apply-upkeep-branches",
    "mutate-branch",
    { contents: "write", "pull-requests": "read", issues: "read" },
  ],
  [
    "maintenance-tidy-code-upkeep",
    "publish-upkeep-prs",
    "publish-pr",
    { contents: "read", "pull-requests": "write", issues: "write" },
  ],
  [
    "maintenance-measure-skill-edit",
    "apply-skill-edit-branch",
    "mutate-branch",
    { contents: "write", "pull-requests": "read", issues: "read" },
  ],
  [
    "maintenance-measure-skill-edit",
    "publish-skill-edit-pr",
    "publish-pr",
    { contents: "read", "pull-requests": "write", issues: "write" },
  ],
  [
    "maintenance-scan-architecture",
    "file-architecture-findings",
    "mutate-issue",
    { contents: "read", "pull-requests": "read", issues: "write" },
  ],
  [
    "post-merge-file-demotion-issues",
    "push-red-main-revert",
    "mutate-branch",
    { contents: "write", "pull-requests": "read", issues: "read" },
  ],
  [
    "post-merge-file-demotion-issues",
    "open-red-main-revert-pr",
    "publish-pr",
    { contents: "read", "pull-requests": "write", issues: "write" },
  ],
];

test("live .factory.json resolves all 12 maintenance, upstream, and post-merge activities with canonical grants", () => {
  const outDir = tempDir("factory-grant-live-");
  for (const [lane, activity, effect, grant] of LIVE_CASES) {
    assert.deepEqual(
      resolveFactoryGrant({ basePath: REPO_ROOT, lane, activity }),
      { applies: true, effect, grant },
      `${lane}/${activity}`,
    );
    const outFile = join(outDir, `${lane}-${activity}.out`);
    writeFileSync(outFile, "");
    const status = main({
      BASE_PATH: REPO_ROOT,
      LANE: lane,
      ACTIVITY: activity,
      GITHUB_OUTPUT: outFile,
    });
    assert.equal(status, 0, `${lane}/${activity}`);
    const parsed = Object.fromEntries(
      readFileSync(outFile, "utf8")
        .trim()
        .split("\n")
        .map((line) => {
          const idx = line.indexOf("=");
          return [line.slice(0, idx), line.slice(idx + 1)];
        }),
    );
    assert.deepEqual(
      parsed,
      {
        applies: "true",
        effect,
        contents: grant.contents,
        "pull-requests": grant["pull-requests"],
        issues: grant.issues,
        actions: "",
        "actions-variables": "",
      },
      `${lane}/${activity} outputs`,
    );
  }
});

test("disabled lane or activity yields applies=false without throwing", () => {
  const dir = tempDir("factory-grant-disabled-");
  writeFileSync(
    join(dir, ".factory.json"),
    JSON.stringify({
      schemaVersion: 1,
      lanes: {
        "off-lane": {
          enabled: false,
          allowedEffects: ["mutate-issue"],
          activities: { act: { enabled: true, effect: "mutate-issue" } },
        },
        "on-lane": {
          enabled: true,
          allowedEffects: ["mutate-issue"],
          activities: { act: { enabled: false, effect: "mutate-issue" } },
        },
      },
    }),
  );
  assert.deepEqual(
    resolveFactoryGrant({ basePath: dir, lane: "off-lane", activity: "act" }),
    { applies: false, effect: "", grant: null },
  );
  assert.deepEqual(
    resolveFactoryGrant({ basePath: dir, lane: "on-lane", activity: "act" }),
    { applies: false, effect: "", grant: null },
  );
  const outFile = join(dir, "disabled.out");
  writeFileSync(outFile, "");
  assert.equal(
    main({
      BASE_PATH: dir,
      LANE: "on-lane",
      ACTIVITY: "act",
      GITHUB_OUTPUT: outFile,
    }),
    0,
  );
  assert.match(readFileSync(outFile, "utf8"), /^applies=false\n/);
});

test("undefined lane, undefined activity, forbidden effect, and ceiling escalation fail closed", () => {
  const dir = tempDir("factory-grant-errors-");
  writeFileSync(
    join(dir, ".factory.json"),
    JSON.stringify({
      schemaVersion: 1,
      lanes: {
        "strict-lane": {
          enabled: true,
          allowedEffects: ["mutate-issue"],
          activities: {
            forbidden: { enabled: true, effect: "mutate-branch" },
            escalated: {
              enabled: true,
              effect: "mutate-issue",
              grant: {
                contents: "write",
                "pull-requests": "read",
                issues: "write",
              },
            },
            narrowed: {
              enabled: true,
              effect: "mutate-issue",
              grant: {
                contents: "read",
                "pull-requests": "read",
                issues: "read",
              },
            },
          },
        },
      },
    }),
  );
  assert.throws(
    () =>
      resolveFactoryGrant({
        basePath: dir,
        lane: "missing-lane",
        activity: "act",
      }),
    /not defined/,
  );
  assert.throws(
    () =>
      resolveFactoryGrant({
        basePath: dir,
        lane: "strict-lane",
        activity: "missing-activity",
      }),
    /not defined/,
  );
  assert.throws(
    () =>
      resolveFactoryGrant({
        basePath: dir,
        lane: "strict-lane",
        activity: "forbidden",
      }),
    /forbidden by lane/,
  );
  assert.throws(
    () =>
      resolveFactoryGrant({
        basePath: dir,
        lane: "strict-lane",
        activity: "escalated",
      }),
    /exceeds effect/,
  );
  assert.deepEqual(
    resolveFactoryGrant({
      basePath: dir,
      lane: "strict-lane",
      activity: "narrowed",
    }),
    {
      applies: true,
      effect: "mutate-issue",
      grant: { contents: "read", "pull-requests": "read", issues: "read" },
    },
  );
});

test("symlink escape outside base-path is refused", () => {
  const dir = tempDir("factory-grant-escape-");
  const base = join(dir, "base");
  mkdirSync(base);
  const outside = join(dir, "outside.json");
  writeFileSync(
    outside,
    JSON.stringify({
      schemaVersion: 1,
      lanes: {
        x: {
          enabled: true,
          allowedEffects: ["read"],
          activities: { y: { enabled: true, effect: "read" } },
        },
      },
    }),
  );
  symlinkSync(outside, join(base, ".factory.json"));
  assert.throws(
    () => resolveFactoryGrant({ basePath: base, lane: "x", activity: "y" }),
    /resolves outside base-path/,
  );
});
