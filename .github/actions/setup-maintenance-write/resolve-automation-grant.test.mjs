import assert from "node:assert/strict";
import { existsSync, mkdirSync, readFileSync, symlinkSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

import {
  DEFAULT_CONFIG_PATH,
  DEFAULT_GRANTS_BY_EFFECT,
  main,
  parseMaintenanceOptions,
  resolveAutomationGrant,
} from "./resolve-automation-grant.mjs";

function findRepoRoot(startDir) {
  let dir = startDir;
  while (!existsSync(join(dir, "automation.json"))) {
    const parent = dirname(dir);
    if (parent === dir) {
      throw new Error("repo root not found");
    }
    dir = parent;
  }
  return dir;
}

const REPO_ROOT = findRepoRoot(dirname(fileURLToPath(import.meta.url)));
const { tempDir } = await import(
  pathToFileURL(join(REPO_ROOT, "lib/test-tmp.mjs")).href
);

const BESPOKE_CAPABILITIES = {
  "upstream-apply-changelog": {
    enabled: true,
    allowedEffects: ["issue-write"],
    activities: {
      "publish-changelog-intake": { enabled: true, effect: "issue-write" },
    },
  },
  "measure-skill-edit": {
    enabled: true,
    allowedEffects: ["branch-push", "pull-request-write"],
    activities: {
      "apply-skill-edit-branch": { enabled: true, effect: "branch-push" },
      "publish-skill-edit-pr": { enabled: true, effect: "pull-request-write" },
    },
  },
  "file-demotion-issues": {
    enabled: true,
    allowedEffects: ["branch-push", "pull-request-write"],
    activities: {
      "push-red-main-revert": { enabled: true, effect: "branch-push" },
      "open-red-main-revert-pr": {
        enabled: true,
        effect: "pull-request-write",
      },
    },
  },
};

const BESPOKE_CASES = [
  [
    "upstream-apply-changelog",
    "publish-changelog-intake",
    "issue-write",
    { contents: "read", "pull-requests": "read", issues: "write" },
  ],
  [
    "measure-skill-edit",
    "apply-skill-edit-branch",
    "branch-push",
    { contents: "write", "pull-requests": "read", issues: "read" },
  ],
  [
    "measure-skill-edit",
    "publish-skill-edit-pr",
    "pull-request-write",
    { contents: "read", "pull-requests": "write", issues: "write" },
  ],
  [
    "file-demotion-issues",
    "push-red-main-revert",
    "branch-push",
    { contents: "write", "pull-requests": "read", issues: "read" },
  ],
  [
    "file-demotion-issues",
    "open-red-main-revert-pr",
    "pull-request-write",
    { contents: "read", "pull-requests": "write", issues: "write" },
  ],
];

test("DEFAULT_CONFIG_PATH is automation.json and covers every canonical broker effect", () => {
  assert.equal(DEFAULT_CONFIG_PATH, "automation.json");
  assert.deepEqual(Object.keys(DEFAULT_GRANTS_BY_EFFECT), [
    "read-only",
    "comment",
    "label",
    "issue-write",
    "branch-push",
    "pull-request-write",
    "merge-queue",
  ]);
  assert.deepEqual(DEFAULT_GRANTS_BY_EFFECT["merge-queue"], {
    contents: "write",
    "pull-requests": "write",
    issues: "write",
    actions: "read",
  });
});

test("automation.json capabilities resolve all 8 bespoke write activities with canonical grants", () => {
  const dir = tempDir("automation-grant-bespoke-");
  writeFileSync(
    join(dir, "automation.json"),
    JSON.stringify({ schemaVersion: 1, capabilities: BESPOKE_CAPABILITIES }),
  );
  const outDir = tempDir("automation-grant-out-");
  for (const [lane, activity, effect, grant] of BESPOKE_CASES) {
    assert.deepEqual(
      resolveAutomationGrant({ basePath: dir, lane, activity }),
      { applies: true, effect, grant },
      `${lane}/${activity}`,
    );
    const outFile = join(outDir, `${lane}-${activity}.out`);
    writeFileSync(outFile, "");
    const status = main({
      BASE_PATH: dir,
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

test("every canonical allowedEffect resolves expected GITHUB_OUTPUT permissions including merge-queue actions: read", () => {
  const dir = tempDir("automation-grant-effects-");
  const allEffects = Object.keys(DEFAULT_GRANTS_BY_EFFECT);
  writeFileSync(
    join(dir, "automation.json"),
    JSON.stringify({
      schemaVersion: 1,
      capabilities: {
        "all-effects": {
          enabled: true,
          allowedEffects: allEffects,
          activities: Object.fromEntries(
            allEffects.map((effect) => [effect, { enabled: true, effect }]),
          ),
        },
      },
    }),
  );
  assert.ok(allEffects.length > 0);
  for (const effect of allEffects) {
    const outFile = join(dir, `${effect}.out`);
    writeFileSync(outFile, "");
    assert.equal(
      main({
        BASE_PATH: dir,
        LANE: "all-effects",
        ACTIVITY: effect,
        GITHUB_OUTPUT: outFile,
      }),
      0,
    );
    const parsed = Object.fromEntries(
      readFileSync(outFile, "utf8")
        .trim()
        .split("\n")
        .map((line) => {
          const idx = line.indexOf("=");
          return [line.slice(0, idx), line.slice(idx + 1)];
        }),
    );
    assert.equal(parsed.effect, effect);
    assert.equal(parsed.actions, effect === "merge-queue" ? "read" : "");
  }
});

test("disabled capability, activity, or stage yields applies=false without throwing", () => {
  const dir = tempDir("automation-grant-disabled-");
  writeFileSync(
    join(dir, "automation.json"),
    JSON.stringify({
      schemaVersion: 1,
      stages: {
        "stage-off": { enabled: false },
        "mode-off": { mode: "off" },
      },
      capabilities: {
        "off-cap": {
          enabled: false,
          allowedEffects: ["issue-write"],
          activities: { act: { enabled: true, effect: "issue-write" } },
        },
        "on-cap": {
          enabled: true,
          allowedEffects: ["issue-write"],
          activities: {
            act: { enabled: false, effect: "issue-write" },
            "stage-off": { enabled: true, effect: "issue-write" },
            "mode-off": { enabled: true, effect: "issue-write" },
          },
        },
      },
    }),
  );
  assert.deepEqual(
    resolveAutomationGrant({ basePath: dir, lane: "off-cap", activity: "act" }),
    { applies: false, effect: "", grant: null },
  );
  assert.deepEqual(
    resolveAutomationGrant({ basePath: dir, lane: "on-cap", activity: "act" }),
    { applies: false, effect: "", grant: null },
  );
  assert.deepEqual(
    resolveAutomationGrant({
      basePath: dir,
      lane: "on-cap",
      activity: "stage-off",
    }),
    { applies: false, effect: "", grant: null },
  );
  assert.deepEqual(
    resolveAutomationGrant({
      basePath: dir,
      lane: "on-cap",
      activity: "mode-off",
    }),
    { applies: false, effect: "", grant: null },
  );
  const outFile = join(dir, "disabled.out");
  writeFileSync(outFile, "");
  assert.equal(
    main({
      BASE_PATH: dir,
      LANE: "on-cap",
      ACTIVITY: "act",
      GITHUB_OUTPUT: outFile,
    }),
    0,
  );
  assert.match(readFileSync(outFile, "utf8"), /^applies=false\n/);
});

test("undefined capability, undefined activity, forbidden effect, and ceiling escalation fail closed", () => {
  const dir = tempDir("automation-grant-errors-");
  writeFileSync(
    join(dir, "automation.json"),
    JSON.stringify({
      schemaVersion: 1,
      capabilities: {
        "strict-cap": {
          enabled: true,
          allowedEffects: ["issue-write"],
          activities: {
            forbidden: { enabled: true, effect: "branch-push" },
            escalated: {
              enabled: true,
              effect: "issue-write",
              grant: {
                contents: "write",
                "pull-requests": "read",
                issues: "write",
              },
            },
            narrowed: {
              enabled: true,
              effect: "issue-write",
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
      resolveAutomationGrant({
        basePath: dir,
        lane: "missing-cap",
        activity: "act",
      }),
    /not defined/,
  );
  assert.throws(
    () =>
      resolveAutomationGrant({
        basePath: dir,
        lane: "strict-cap",
        activity: "missing-activity",
      }),
    /not defined/,
  );
  assert.throws(
    () =>
      resolveAutomationGrant({
        basePath: dir,
        lane: "strict-cap",
        activity: "forbidden",
      }),
    /forbidden by capability/,
  );
  assert.throws(
    () =>
      resolveAutomationGrant({
        basePath: dir,
        lane: "strict-cap",
        activity: "escalated",
      }),
    /exceeds effect/,
  );
  assert.deepEqual(
    resolveAutomationGrant({
      basePath: dir,
      lane: "strict-cap",
      activity: "narrowed",
    }),
    {
      applies: true,
      effect: "issue-write",
      grant: { contents: "read", "pull-requests": "read", issues: "read" },
    },
  );
});

test("symlink escape outside base-path is refused", () => {
  const dir = tempDir("automation-grant-escape-");
  const base = join(dir, "base");
  mkdirSync(base);
  const outside = join(dir, "outside.json");
  writeFileSync(
    outside,
    JSON.stringify({
      schemaVersion: 1,
      capabilities: {
        x: {
          enabled: true,
          allowedEffects: ["read-only"],
          activities: { y: { enabled: true, effect: "read-only" } },
        },
      },
    }),
  );
  symlinkSync(outside, join(base, "automation.json"));
  assert.throws(
    () => resolveAutomationGrant({ basePath: base, lane: "x", activity: "y" }),
    /resolves outside base-path/,
  );
});

test("shipped repository automation.json resolves all 8 bespoke write activities", () => {
  for (const [lane, activity, effect, grant] of BESPOKE_CASES) {
    assert.deepEqual(
      resolveAutomationGrant({ basePath: REPO_ROOT, lane, activity }),
      { applies: true, effect, grant },
      `repo automation.json ${lane}/${activity}`,
    );
  }
});

test("canonical stage names disable mapped capability activities", () => {
  const dir = tempDir("automation-grant-stage-map-");
  writeFileSync(
    join(dir, "automation.json"),
    JSON.stringify({
      schemaVersion: 1,
      stages: {
        exploration: { enabled: false },
        "pull-request-unblocking": { enabled: false },
        "code-simplification": { enabled: false },
        "code-tidying": { enabled: false },
        specVerify: { mode: "off" },
        mutationTesting: { enabled: false },
      },
      capabilities: {
        explore: {
          enabled: true,
          allowedEffects: ["comment"],
          activities: { explore: { enabled: true, effect: "comment" } },
        },
        "unblock-pull-request": {
          enabled: true,
          allowedEffects: ["branch-push"],
          activities: { unblock: { enabled: true, effect: "branch-push" } },
        },
        "simplify-code": {
          enabled: true,
          allowedEffects: ["branch-push"],
          activities: { simplify: { enabled: true, effect: "branch-push" } },
        },
        "tidy-code": {
          enabled: true,
          allowedEffects: ["branch-push"],
          activities: { tidy: { enabled: true, effect: "branch-push" } },
        },
        "review-pull-request": {
          enabled: true,
          allowedEffects: ["read-only"],
          activities: {
            "spec-verify": { enabled: true, effect: "read-only" },
          },
        },
        "run-mutation-tests": {
          enabled: true,
          allowedEffects: ["issue-write"],
          activities: {
            "run-mutation-tests": { enabled: true, effect: "issue-write" },
          },
        },
      },
    }),
  );
  for (const [lane, activity] of [
    ["explore", "explore"],
    ["unblock-pull-request", "unblock"],
    ["simplify-code", "simplify"],
    ["tidy-code", "tidy"],
    ["review-pull-request", "spec-verify"],
    ["run-mutation-tests", "run-mutation-tests"],
  ]) {
    assert.deepEqual(
      resolveAutomationGrant({ basePath: dir, lane, activity }),
      { applies: false, effect: "", grant: null },
      `${lane}/${activity}`,
    );
  }
});

test("parseMaintenanceOptions and main expand options-json with defaults and fail closed on invalid input", () => {
  const defaults = parseMaintenanceOptions("{}", "/tmp/runner");
  assert.equal(defaults["config-path"], "automation.json");
  assert.equal(defaults["artifact-dir"], "/tmp/runner/plan");
  assert.equal(defaults["verify-max-bytes"], "1048576");
  assert.equal(defaults["optional-file-2"], "false");
  assert.equal(defaults["mint-token"], "true");

  assert.throws(() => parseMaintenanceOptions("not-json"), /valid JSON/);
  assert.throws(() => parseMaintenanceOptions("[]"), /JSON object/);
  assert.throws(() => parseMaintenanceOptions(JSON.stringify({ unknown: "x" })), /unsupported key/);
  assert.throws(() => parseMaintenanceOptions(JSON.stringify({ release: "1.0.0\ninjected=1" })), /newlines/);
  assert.throws(() => parseMaintenanceOptions(JSON.stringify({ "mint-token": "maybe" })), /must be "true" or "false"/);

  const dir = tempDir("automation-grant-opts-");
  writeFileSync(
    join(dir, "custom.json"),
    JSON.stringify({ schemaVersion: 1, capabilities: BESPOKE_CAPABILITIES }),
  );
  const outFile = join(dir, "out");
  writeFileSync(outFile, "");
  assert.equal(
    main({
      BASE_PATH: dir,
      LANE: "measure-skill-edit",
      ACTIVITY: "publish-skill-edit-pr",
      RUNNER_TEMP: "/tmp/rt",
      OPTIONS_JSON: JSON.stringify({
        "config-path": "custom.json",
        "artifact-id": "42",
        "artifact-dir": "/tmp/rt/win",
        "mint-token": false,
      }),
      GITHUB_OUTPUT: outFile,
    }),
    0,
  );
  const parsed = Object.fromEntries(
    readFileSync(outFile, "utf8")
      .trim()
      .split("\n")
      .map((line) => {
        const idx = line.indexOf("=");
        return [line.slice(0, idx), line.slice(idx + 1)];
      }),
  );
  assert.equal(parsed.applies, "true");
  assert.equal(parsed.effect, "pull-request-write");
  assert.equal(parsed["artifact-id"], "42");
  assert.equal(parsed["artifact-dir"], "/tmp/rt/win");
  assert.equal(parsed["mint-token"], "false");
  assert.equal(parsed["verify-max-bytes"], "1048576");
});

test("main writes every output in order, for an applied and for a disabled grant with options", () => {
  const dir = tempDir("automation-grant-order-");
  const capabilities = structuredClone(BESPOKE_CAPABILITIES);
  capabilities["file-demotion-issues"].enabled = false;
  writeFileSync(join(dir, "automation.json"), JSON.stringify({ schemaVersion: 1, capabilities }));
  const written = (LANE, ACTIVITY) => {
    const outFile = join(dir, `${LANE}.out`);
    main({ BASE_PATH: dir, LANE, ACTIVITY, RUNNER_TEMP: "/rt", OPTIONS_JSON: '{"release":"1.2.3"}', GITHUB_OUTPUT: outFile });
    return readFileSync(outFile, "utf8");
  };
  const options =
    "broker-url=\nbroker-audience=\nrelease=1.2.3\nartifact-id=\nartifact-dir=/rt/plan\nverify-file-1=\nverify-sha256-1=\n" +
    "verify-file-2=\nverify-sha256-2=\noptional-file-2=false\nverify-max-bytes=1048576\ncheckout-edit-sha=\nmint-token=true\n";
  assert.equal(
    written("measure-skill-edit", "publish-skill-edit-pr"),
    `applies=true\neffect=pull-request-write\ncontents=read\npull-requests=write\nissues=write\nactions=\nactions-variables=\n${options}`,
  );
  assert.equal(
    written("file-demotion-issues", "push-red-main-revert"),
    `applies=false\neffect=\ncontents=\npull-requests=\nissues=\nactions=\nactions-variables=\n${options}`,
  );
});
