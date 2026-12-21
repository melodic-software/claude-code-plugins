import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import {
  classifyDependabotPolicy,
  findProtectedPaths,
} from "./dependabot-policy.mjs";

const HERE = dirname(fileURLToPath(import.meta.url));
const CLI_PATH = join(HERE, "dependabot-policy.mjs");
const FIXTURE_21075 = JSON.parse(
  readFileSync(join(HERE, "fixtures/dependabot-pr-21075.json"), "utf8"),
);
const FIXTURE_21082 = JSON.parse(
  readFileSync(join(HERE, "fixtures/dependabot-pr-21082.json"), "utf8"),
);

const POLICY_V2 = {
  schemaVersion: 2,
  fastTrack: {
    npm: ["@anthropic-ai/claude-code"],
    "github-actions": ["anthropics/*"],
    own: ["melodic-software/*"],
  },
  autoMerge: {
    ecosystems: ["github-actions", "npm", "pip", "uv", "nuget"],
    publishers: {
      "actions/*": { tier: "auto" },
      "github/*": { tier: "auto" },
      "anthropics/*": { tier: "auto" },
    },
    reviewOnly: [
      {
        repository: "melodic-software/claude-code-plugins",
        ecosystem: "npm",
        directory: "/plugins/sql-server",
        dependency: "tedious",
      },
    ],
    excludeSemverMajor: true,
    requiredCheck: "CI Status",
  },
};

const POLICY = {
  schemaVersion: 3,
  fastTrack: {
    npm: ["@anthropic-ai/claude-code"],
    "github-actions": ["anthropics/*"],
    own: ["melodic-software/*"],
  },
  trustTiers: {
    own: {
      cooldownDays: 0,
      autoMergeUpdates: ["patch", "minor", "zero-minor"],
      majorGate: "ai-review",
      skipAiReview: true,
      ecosystems: {
        "github-actions": ["melodic-software/*"],
        npm: ["@melodic-software/*"],
        nuget: ["Melodic.*"],
      },
    },
    platform: {
      cooldownDays: 0,
      autoMergeUpdates: ["patch", "minor", "zero-minor"],
      majorGate: "ai-review",
      skipAiReview: true,
      ecosystems: {
        "github-actions": [
          "actions/*",
          "github/*",
          "dependabot/*",
          "microsoft/*",
          "azure/*",
          "anthropics/*",
          "google/*",
          "google-github-actions/*",
          "openai/*",
        ],
        npm: [
          "@azure/*",
          "@microsoft/*",
          "@playwright/*",
          "playwright",
          "typescript",
          "@types/*",
          "@anthropic-ai/*",
        ],
        pip: ["onnxruntime", "playwright", "protobuf", "pyright"],
      },
    },
    ecosystem: {
      cooldownDays: 3,
      autoMergeUpdates: ["patch", "minor", "zero-minor"],
      majorGate: "ai-review",
      skipAiReview: true,
      ecosystems: {
        "github-actions": ["astral-sh/*", "docker/*", "pulumi/*", "tailscale/*"],
        npm: ["ajv", "yaml", "zod", "mermaid", "fast-check"],
        pip: ["ruff", "uv", "pytest*"],
      },
    },
    community: {
      cooldownDays: 7,
      autoMergeUpdates: [],
      nonMajorGate: "ai-review",
      majorGate: "ai-review",
      skipAiReview: false,
    },
  },
  autoMerge: {
    ecosystems: [
      "github-actions",
      "npm",
      "pip",
      "uv",
      "nuget",
      "dotnet-sdk",
      "gomod",
      "docker",
    ],
    publishers: {
      "actions/*": { tier: "auto" },
      "github/*": { tier: "auto" },
      "anthropics/*": { tier: "auto" },
    },
    reviewOnly: [
      {
        repository: "melodic-software/claude-code-plugins",
        ecosystem: "npm",
        directory: "/.github/actions/resolve-config",
        dependency: "ajv",
      },
      {
        repository: "melodic-software/claude-code-plugins",
        ecosystem: "npm",
        directory: "/.github/actions/resolve-config",
        dependency: "yaml",
      },
      {
        repository: "melodic-software/claude-code-plugins",
        ecosystem: "npm",
        directory: "/plugins/harness-ops/skills/control-claude-code/driver",
        dependency: "@microsoft/tui-test",
      },
      {
        repository: "melodic-software/claude-code-plugins",
        ecosystem: "npm",
        directory: "/plugins/sql-server",
        dependency: "tedious",
      },
    ],
    excludeSemverMajor: true,
    requiredCheck: "CI Status",
  },
};

function fromCaptured(fixture, patch = {}) {
  const base = structuredClone(fixture);
  return {
    repository: base.repository,
    pr: base.pr,
    commits: base.commits,
    commitsTruncated: false,
    files: base.files,
    filesTruncated: false,
    policy: POLICY,
    ...patch,
  };
}

function mutateCapturedSingle(fixture, { name, from, to, updateType, headRef, files }) {
  const sample = fromCaptured(fixture);
  sample.pr.title = `chore(deps): Bump ${name} from ${from} to ${to}`;
  sample.pr.body = `Bumps [${name}](https://example.invalid/${name}) from ${from} to ${to}.\n`;
  if (headRef) sample.pr.headRef = headRef;
  if (files) sample.files = files;
  const msg = sample.commits[0].commit.message
    .replace(/^chore\(deps\): Bump uv from 0\.13\.10 to 0\.13\.11/m, `chore(deps): Bump ${name} from ${from} to ${to}`)
    .replace(/^Bumps \[uv\]\([^)]+\) from 0\.13\.10 to 0\.13\.11\.$/m, `Bumps [${name}](https://example.invalid/${name}) from ${from} to ${to}.`)
    .replace(/^- dependency-name: uv$/m, `- dependency-name: ${name}`)
    .replace(/^ {2}dependency-version: 0\.13\.11$/m, `  dependency-version: ${to}`)
    .replace(/^ {2}update-type: version-update:semver-patch$/m, `  update-type: ${updateType}`);
  sample.commits[0].commit.message = msg;
  return sample;
}

test("captured PR #21075 (grouped npm patch outside protected paths) classifies as auto", () => {
  const res = classifyDependabotPolicy(fromCaptured(FIXTURE_21075));
  assert.equal(res.isDependabot, true);
  assert.equal(res.tier, "auto");
  assert.deepEqual(res.reasons, []);
  assert.equal(res.updates.length, 1);
  assert.equal(res.updates[0].dependencyName, "mermaid");
});

test("captured PR #21082 (single pip patch in .github/) classifies as review due to protected path", () => {
  const res = classifyDependabotPolicy(fromCaptured(FIXTURE_21082));
  assert.equal(res.isDependabot, true);
  assert.equal(res.tier, "review");
  assert.ok(res.reasons.includes("protected-path:.github/requirements-relock.txt"));
});

test("multi-update grouped bump derived from captured PR #21075 classifies as auto for ecosystem packages", () => {
  const sample = fromCaptured(FIXTURE_21075);
  sample.pr.title = "chore(deps): Bump the npm-minor-patch group in /lib/cdn-pins with 2 updates";
  sample.pr.body = [
    "Bumps the npm-minor-patch group in /lib/cdn-pins with 2 updates.",
    "",
    "| Package | From | To |",
    "| --- | --- | --- |",
    "| [mermaid](https://github.com/mermaid-js/mermaid) | `12.4.0` | `12.4.1` |",
    "| [zod](https://github.com/colinhacks/zod) | `3.2.1` | `3.2.2` |",
  ].join("\n");
  sample.commits[0].commit.message = sample.commits[0].commit.message
    .replace(
      "Updates `mermaid` from 12.4.0 to 12.4.1",
      "Updates `mermaid` from 12.4.0 to 12.4.1\nUpdates `zod` from 3.2.1 to 3.2.2",
    )
    .replace(
      "  dependency-group: npm-minor-patch\n...",
      [
        "  dependency-group: npm-minor-patch",
        "- dependency-name: zod",
        "  dependency-version: 3.2.2",
        "  dependency-type: direct:production",
        "  update-type: version-update:semver-patch",
        "  dependency-group: npm-minor-patch",
        "...",
      ].join("\n"),
    );
  const res = classifyDependabotPolicy(sample);
  assert.equal(res.tier, "auto");
  assert.equal(res.updates.length, 2);
});

test("reviewOnly dependency in policy.json forces review tier", () => {
  const sample = mutateCapturedSingle(FIXTURE_21082, {
    name: "tedious",
    from: "18.0.0",
    to: "18.0.1",
    updateType: "version-update:semver-patch",
    headRef: "dependabot/npm_and_yarn/plugins/sql-server/tedious-18.0.1",
    files: [{ filename: "plugins/sql-server/package-lock.json" }],
  });
  const res = classifyDependabotPolicy(sample);
  assert.equal(res.tier, "review");
  assert.ok(res.reasons.includes("review-only:tedious"));
});

test("major bump forces review tier", () => {
  const sample = mutateCapturedSingle(FIXTURE_21082, {
    name: "mermaid",
    from: "12.4.0",
    to: "13.0.0",
    updateType: "version-update:semver-major",
    headRef: "dependabot/npm_and_yarn/lib/cdn-pins/mermaid-13.0.0",
    files: [{ filename: "lib/cdn-pins/package.json" }],
  });
  const res = classifyDependabotPolicy(sample);
  assert.equal(res.tier, "review");
  assert.ok(res.reasons.includes("update-type:version-update:semver-major:mermaid"));
});

test("0.x minor bump stays auto for own/platform/ecosystem under v3 and forces review for community or legacy v2", () => {
  const minor = mutateCapturedSingle(FIXTURE_21082, {
    name: "ruff",
    from: "0.13.10",
    to: "0.14.0",
    updateType: "version-update:semver-minor",
    headRef: "dependabot/pip/ruff-0.14.0",
    files: [{ filename: "requirements.txt" }],
  });
  const minorRes = classifyDependabotPolicy(minor);
  assert.equal(minorRes.tier, "auto");
  assert.deepEqual(minorRes.reasons, []);

  const legacyMinorRes = classifyDependabotPolicy({ ...minor, policy: POLICY_V2 });
  assert.equal(legacyMinorRes.tier, "review");
  assert.ok(legacyMinorRes.reasons.includes("minor-below-one:ruff"));

  const communityMinor = mutateCapturedSingle(FIXTURE_21082, {
    name: "unlisted-pkg",
    from: "0.1.0",
    to: "0.2.0",
    updateType: "version-update:semver-minor",
    headRef: "dependabot/pip/unlisted-pkg-0.2.0",
    files: [{ filename: "requirements.txt" }],
  });
  const communityRes = classifyDependabotPolicy(communityMinor);
  assert.equal(communityRes.tier, "review");
  assert.ok(communityRes.reasons.includes("trust-tier-review:community:unlisted-pkg"));
  assert.ok(communityRes.reasons.includes("minor-below-one:unlisted-pkg"));

  const patch = mutateCapturedSingle(FIXTURE_21082, {
    name: "ruff",
    from: "0.13.10",
    to: "0.13.11",
    updateType: "version-update:semver-patch",
    headRef: "dependabot/pip/ruff-0.13.11",
    files: [{ filename: "requirements.txt" }],
  });
  assert.equal(classifyDependabotPolicy(patch).tier, "auto");
});

test("verified github-actions non-privileged workflow and actions.lock bumps reach auto tier for platform and ecosystem", () => {
  const platformBump = mutateCapturedSingle(FIXTURE_21082, {
    name: "actions/checkout",
    from: "7.0.1",
    to: "7.0.2",
    updateType: "version-update:semver-patch",
    headRef: "dependabot/github_actions/platform-actions-1234",
    files: [
      { filename: ".github/workflows/pr-check-contract.yml" },
      { filename: ".github/workflows/actions.lock" },
      { filename: ".github/actions/setup-pinned-shfmt/action.yml" },
    ],
  });
  const platformRes = classifyDependabotPolicy(platformBump);
  assert.equal(platformRes.tier, "auto");
  assert.deepEqual(platformRes.reasons, []);
  assert.deepEqual(platformRes.protectedFiles, []);

  const ecosystemBump = mutateCapturedSingle(FIXTURE_21082, {
    name: "astral-sh/setup-uv",
    from: "10.4.2",
    to: "10.5.0",
    updateType: "version-update:semver-minor",
    headRef: "dependabot/github_actions/ecosystem-actions-5678",
    files: [
      { filename: ".github/workflows/pr-test-platforms.yml" },
      { filename: ".github/workflows/actions.lock" },
    ],
  });
  assert.equal(classifyDependabotPolicy(ecosystemBump).tier, "auto");

  const communityBump = mutateCapturedSingle(FIXTURE_21082, {
    name: "third-party/custom-action",
    from: "1.0.0",
    to: "1.0.1",
    updateType: "version-update:semver-patch",
    headRef: "dependabot/github_actions/third-party-1.0.1",
    files: [{ filename: ".github/workflows/pr-check-contract.yml" }],
  });
  const communityRes = classifyDependabotPolicy(communityBump);
  assert.equal(communityRes.tier, "review");
  assert.ok(communityRes.reasons.includes("trust-tier-review:community:third-party/custom-action"));
});

test("takeover-set actions and credentialed/gate workflows stay protected on verified github-actions PRs", () => {
  for (const path of [
    ".github/actions/request-lane-token/action.yml",
    ".github/actions/check-trusted-trigger/action.yml",
    ".github/actions/check-kill-switch/action.yml",
    ".github/actions/setup-maintenance-write/action.yml",
    ".github/actions/setup-runner-isolation/action.yml",
    ".github/workflows/pr-require-checks.yml",
    ".github/workflows/release-publish-plugins.yml",
    ".github/workflows/on-pull-request-merge.yml",
  ]) {
    const bump = mutateCapturedSingle(FIXTURE_21082, {
      name: "actions/checkout",
      from: "7.0.1",
      to: "7.0.2",
      updateType: "version-update:semver-patch",
      headRef: "dependabot/github_actions/actions-checkout-7.0.2",
      files: [{ filename: path }],
    });
    const res = classifyDependabotPolicy(bump);
    assert.equal(res.tier, "review", `expected review tier for ${path}`);
    assert.ok(res.reasons.includes(`protected-path:${path}`), `expected protected-path for ${path}`);
    assert.deepEqual(res.protectedFiles, [path]);
  }
});

test("40-hex SHA-pin github-actions bumps depend on commit YAML update-type", () => {
  const fromSha = "3d3c42e5aac5ba805825da76410c181273ba90b1";
  const toSha = "4e4d53f6bbd6cb916936eb87521d292384cb1c22";
  const withType = mutateCapturedSingle(FIXTURE_21082, {
    name: "actions/checkout",
    from: fromSha,
    to: toSha,
    updateType: "version-update:semver-patch",
    headRef: "dependabot/github_actions/actions-checkout-sha",
    files: [{ filename: ".github/workflows/pr-check-contract.yml" }],
  });
  const withTypeRes = classifyDependabotPolicy(withType);
  assert.equal(withTypeRes.tier, "auto");
  assert.deepEqual(withTypeRes.reasons, []);

  const withoutType = mutateCapturedSingle(FIXTURE_21082, {
    name: "actions/checkout",
    from: fromSha,
    to: toSha,
    updateType: "version-update:semver-patch",
    headRef: "dependabot/github_actions/actions-checkout-sha",
    files: [{ filename: ".github/workflows/pr-check-contract.yml" }],
  });
  withoutType.commits[0].commit.message = withoutType.commits[0].commit.message.replace(
    "  update-type: version-update:semver-patch\n",
    "",
  );
  const withoutTypeRes = classifyDependabotPolicy(withoutType);
  assert.equal(withoutTypeRes.tier, "review");
  assert.ok(withoutTypeRes.reasons.includes("update-type:unknown:actions/checkout"));
});

test("v3 major bump allows auto only when excludeSemverMajor is false and tier permits major", () => {
  const customPolicy = structuredClone(POLICY);
  customPolicy.autoMerge.excludeSemverMajor = false;
  customPolicy.trustTiers.own.autoMergeUpdates = ["patch", "minor", "zero-minor", "major"];

  const ownMajor = mutateCapturedSingle(FIXTURE_21082, {
    name: "@melodic-software/core",
    from: "1.2.0",
    to: "2.0.0",
    updateType: "version-update:semver-major",
    headRef: "dependabot/npm_and_yarn/melodic-core-2.0.0",
    files: [{ filename: "lib/cdn-pins/package.json" }],
  });
  ownMajor.policy = customPolicy;
  const ownRes = classifyDependabotPolicy(ownMajor);
  assert.equal(ownRes.tier, "auto");
  assert.deepEqual(ownRes.reasons, []);

  const communityMajor = mutateCapturedSingle(FIXTURE_21082, {
    name: "unlisted-pkg",
    from: "1.2.0",
    to: "2.0.0",
    updateType: "version-update:semver-major",
    headRef: "dependabot/npm_and_yarn/unlisted-pkg-2.0.0",
    files: [{ filename: "lib/cdn-pins/package.json" }],
  });
  communityMajor.policy = customPolicy;
  const commRes = classifyDependabotPolicy(communityMajor);
  assert.equal(commRes.tier, "review");
  assert.ok(commRes.reasons.includes("trust-tier-review:community:unlisted-pkg"));
  assert.ok(commRes.reasons.includes("update-type:version-update:semver-major:unlisted-pkg"));
});

test("unverified commit or non-workflow .github file still triggers protected-path on github-actions PR", () => {
  const withNonWorkflow = mutateCapturedSingle(FIXTURE_21082, {
    name: "actions/checkout",
    from: "7.0.1",
    to: "7.0.2",
    updateType: "version-update:semver-patch",
    headRef: "dependabot/github_actions/actions-checkout-7.0.2",
    files: [
      { filename: ".github/workflows/pr-require-checks.yml" },
      { filename: ".github/dependabot.yml" },
    ],
  });
  const nonWfRes = classifyDependabotPolicy(withNonWorkflow);
  assert.equal(nonWfRes.tier, "review");
  assert.ok(nonWfRes.reasons.includes("protected-path:.github/dependabot.yml"));
  assert.ok(nonWfRes.reasons.includes("non-manifest-file:.github/dependabot.yml"));

  const unverified = mutateCapturedSingle(FIXTURE_21082, {
    name: "actions/checkout",
    from: "7.0.1",
    to: "7.0.2",
    updateType: "version-update:semver-patch",
    headRef: "dependabot/github_actions/actions-checkout-7.0.2",
    files: [{ filename: ".github/workflows/pr-require-checks.yml" }],
  });
  unverified.commits[0].commit.verification = { verified: false, reason: "unsigned" };
  const unverifiedRes = classifyDependabotPolicy(unverified);
  assert.equal(unverifiedRes.tier, "review");
  assert.ok(unverifiedRes.reasons.includes("protected-path:.github/workflows/pr-require-checks.yml"));
});

test("v3 promotes @azure/identity and @playwright/cli to auto while keeping @microsoft/tui-test, ajv, yaml, tedious in reviewOnly", () => {
  const azure = mutateCapturedSingle(FIXTURE_21082, {
    name: "@azure/identity",
    from: "4.14.1",
    to: "4.15.0",
    updateType: "version-update:semver-minor",
    headRef: "dependabot/npm_and_yarn/plugins/sql-server/azure-identity-4.15.0",
    files: [
      { filename: "plugins/sql-server/package.json" },
      { filename: "plugins/sql-server/package-lock.json" },
    ],
  });
  assert.equal(classifyDependabotPolicy(azure).tier, "auto");

  const playwright = mutateCapturedSingle(FIXTURE_21082, {
    name: "@playwright/cli",
    from: "0.1.22",
    to: "0.2.0",
    updateType: "version-update:semver-minor",
    headRef: "dependabot/npm_and_yarn/playwright-cli-0.2.0",
    files: [{ filename: "package.json" }, { filename: "package-lock.json" }],
  });
  assert.equal(classifyDependabotPolicy(playwright).tier, "auto");

  const tuiTest = mutateCapturedSingle(FIXTURE_21082, {
    name: "@microsoft/tui-test",
    from: "0.0.1",
    to: "0.0.2",
    updateType: "version-update:semver-patch",
    headRef: "dependabot/npm_and_yarn/plugins/harness-ops/skills/control-claude-code/driver/tui-test",
    files: [
      { filename: "plugins/harness-ops/skills/control-claude-code/driver/package-lock.json" },
    ],
  });
  const tuiRes = classifyDependabotPolicy(tuiTest);
  assert.equal(tuiRes.tier, "review");
  assert.ok(tuiRes.reasons.includes("review-only:@microsoft/tui-test"));

  const ajv = mutateCapturedSingle(FIXTURE_21082, {
    name: "ajv",
    from: "8.17.0",
    to: "8.17.1",
    updateType: "version-update:semver-patch",
    headRef: "dependabot/npm_and_yarn/resolve-config/ajv-8.17.1",
    files: [{ filename: ".github/actions/resolve-config/package-lock.json" }],
  });
  const ajvRes = classifyDependabotPolicy(ajv);
  assert.equal(ajvRes.tier, "review");
  assert.ok(ajvRes.reasons.includes("review-only:ajv"));
  assert.ok(ajvRes.reasons.includes("protected-path:.github/actions/resolve-config/package-lock.json"));
});

test("metadata mismatch between PR title/body and commit YAML forces review tier", () => {
  const sample = fromCaptured(FIXTURE_21075);
  sample.pr.title = "chore(deps): Bump mermaid from 12.4.0 to 12.4.9 in /lib/cdn-pins";
  sample.pr.body = "Updates `mermaid` from 12.4.0 to 12.4.9\n";
  const res = classifyDependabotPolicy(sample);
  assert.equal(res.tier, "review");
  assert.ok(res.reasons.some((r) => r.startsWith("metadata-mismatch:")));
});

test("non-manifest file alongside manifest forces review tier", () => {
  const sample = fromCaptured(FIXTURE_21075);
  sample.files.push({ filename: "lib/cdn-pins/sync.mjs" });
  const res = classifyDependabotPolicy(sample);
  assert.equal(res.tier, "review");
  assert.ok(res.reasons.includes("non-manifest-file:lib/cdn-pins/sync.mjs"));
});

test("unblock commit pushed by another actor forces review tier", () => {
  const sample = fromCaptured(FIXTURE_21075);
  const prevHead = sample.pr.headSha;
  const unblockSha = "b".repeat(40);
  sample.pr.headSha = unblockSha;
  sample.commits.push({
    sha: unblockSha,
    author: { id: 99999, login: "github-actions[bot]" },
    committer: { id: 99999 },
    commit: {
      message: `fix(unblock): remediate PR #21075 after ${prevHead.slice(0, 7)}`,
      verification: { verified: false, reason: "unsigned" },
    },
  });
  const res = classifyDependabotPolicy(sample);
  assert.equal(res.tier, "review");
  assert.ok(res.reasons.some((r) => r.startsWith("unverified-or-non-dependabot-commit:")));
});

test("missing policy fails closed to review tier", () => {
  const res = classifyDependabotPolicy(
    fromCaptured(FIXTURE_21075, { policy: null, policyError: "policy-file-missing" }),
  );
  assert.equal(res.tier, "review");
  assert.ok(res.reasons.includes("policy-unreadable:policy-file-missing"));
});

test("CLI fails closed when automationConfigFile is missing or invalid JSON", () => {
  const dir = mkdtempSync(join(tmpdir(), "dep-policy-"));
  try {
    const policyPath = join(dir, "policy.json");
    const badCfgPath = join(dir, "bad.automation.json");
    writeFileSync(policyPath, JSON.stringify(POLICY));
    writeFileSync(badCfgPath, "{ not-json");

    const basePayload = fromCaptured(FIXTURE_21075);
    delete basePayload.policy;

    const missingOut = execFileSync("node", [CLI_PATH], {
      input: JSON.stringify({
        ...basePayload,
        policyFile: policyPath,
        automationConfigFile: join(dir, "missing.automation.json"),
      }),
      encoding: "utf8",
    });
    const missingDecision = JSON.parse(missingOut);
    assert.equal(missingDecision.tier, "review");
    assert.ok(
      missingDecision.reasons.includes("automation-config-unreadable:automation-config-missing"),
    );

    const invalidOut = execFileSync("node", [CLI_PATH], {
      input: JSON.stringify({
        ...basePayload,
        policyFile: policyPath,
        automationConfigFile: badCfgPath,
      }),
      encoding: "utf8",
    });
    const invalidDecision = JSON.parse(invalidOut);
    assert.equal(invalidDecision.tier, "review");
    assert.ok(
      invalidDecision.reasons.some((r) => r.startsWith("automation-config-unreadable:")),
    );
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("findProtectedPaths and CLI --check-protected match protected paths case-insensitively", () => {
  const direct = findProtectedPaths([
    { path: ".GitHub/workflows/ci.yml" },
    { path: "docs/Codeowners" },
    { path: "automation.json" },
    { path: "lib/cdn-pins/package.json" },
  ]);
  assert.deepEqual(direct, [
    ".GitHub/workflows/ci.yml",
    "docs/Codeowners",
    "automation.json",
  ]);

  const out = execFileSync("node", [CLI_PATH, "--check-protected"], {
    input: JSON.stringify([
      { path: ".GitHub/workflows/ci.yml" },
      { path: "automation.json" },
      { path: "lib/cdn-pins/package.json" },
    ]),
    encoding: "utf8",
  });
  assert.deepEqual(JSON.parse(out), {
    count: 2,
    protectedFiles: [".GitHub/workflows/ci.yml", "automation.json"],
  });
});

test("CLI accepts automationConfigFile override cleanly", () => {
  const dir = mkdtempSync(join(tmpdir(), "dep-policy-auto-"));
  try {
    const policyPath = join(dir, "policy.json");
    const cfgPath = join(dir, "automation.json");
    writeFileSync(policyPath, JSON.stringify(POLICY));
    writeFileSync(
      cfgPath,
      JSON.stringify({
        dependabot: {
          reviewOnlyDependencies: ["mermaid"],
        },
      }),
    );
    const payload = fromCaptured(FIXTURE_21075);
    delete payload.policy;
    const out = execFileSync("node", [CLI_PATH], {
      input: JSON.stringify({
        ...payload,
        policyFile: policyPath,
        automationConfigFile: cfgPath,
      }),
      encoding: "utf8",
    });
    const decision = JSON.parse(out);
    assert.equal(decision.tier, "review");
    assert.ok(decision.reasons.includes("review-only-config:mermaid"));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
