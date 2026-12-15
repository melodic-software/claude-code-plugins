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

const POLICY = {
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
      {
        repository: "melodic-software/claude-code-plugins",
        ecosystem: "npm",
        directory: "/",
        dependency: "@playwright/cli",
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

test("multi-update grouped bump derived from captured PR #21075 classifies as auto", () => {
  const sample = fromCaptured(FIXTURE_21075);
  sample.pr.title = "chore(deps): Bump the npm-minor-patch group in /lib/cdn-pins with 2 updates";
  sample.pr.body = [
    "Bumps the npm-minor-patch group in /lib/cdn-pins with 2 updates.",
    "",
    "| Package | From | To |",
    "| --- | --- | --- |",
    "| [mermaid](https://github.com/mermaid-js/mermaid) | `12.4.0` | `12.4.1` |",
    "| [dompurify](https://github.com/cure53/DOMPurify) | `3.2.1` | `3.2.2` |",
  ].join("\n");
  sample.commits[0].commit.message = sample.commits[0].commit.message
    .replace(
      "Updates `mermaid` from 12.4.0 to 12.4.1",
      "Updates `mermaid` from 12.4.0 to 12.4.1\nUpdates `dompurify` from 3.2.1 to 3.2.2",
    )
    .replace(
      "  dependency-group: npm-minor-patch\n...",
      [
        "  dependency-group: npm-minor-patch",
        "- dependency-name: dompurify",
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

test("0.x minor bump forces review tier while 0.x patch stays auto", () => {
  const minor = mutateCapturedSingle(FIXTURE_21082, {
    name: "ruff",
    from: "0.13.10",
    to: "0.14.0",
    updateType: "version-update:semver-minor",
    headRef: "dependabot/pip/ruff-0.14.0",
    files: [{ filename: "requirements.txt" }],
  });
  const minorRes = classifyDependabotPolicy(minor);
  assert.equal(minorRes.tier, "review");
  assert.ok(minorRes.reasons.includes("minor-below-one:ruff"));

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

test("CLI fails closed when factoryConfigFile is missing or invalid JSON", () => {
  const dir = mkdtempSync(join(tmpdir(), "dep-policy-"));
  try {
    const policyPath = join(dir, "policy.json");
    const badCfgPath = join(dir, "bad.factory.json");
    writeFileSync(policyPath, JSON.stringify(POLICY));
    writeFileSync(badCfgPath, "{ not-json");

    const basePayload = fromCaptured(FIXTURE_21075);
    delete basePayload.policy;

    const missingOut = execFileSync("node", [CLI_PATH], {
      input: JSON.stringify({
        ...basePayload,
        policyFile: policyPath,
        factoryConfigFile: join(dir, "missing.factory.json"),
      }),
      encoding: "utf8",
    });
    const missingDecision = JSON.parse(missingOut);
    assert.equal(missingDecision.tier, "review");
    assert.ok(
      missingDecision.reasons.includes("factory-config-unreadable:factory-config-missing"),
    );

    const invalidOut = execFileSync("node", [CLI_PATH], {
      input: JSON.stringify({
        ...basePayload,
        policyFile: policyPath,
        factoryConfigFile: badCfgPath,
      }),
      encoding: "utf8",
    });
    const invalidDecision = JSON.parse(invalidOut);
    assert.equal(invalidDecision.tier, "review");
    assert.ok(
      invalidDecision.reasons.some((r) => r.startsWith("factory-config-unreadable:")),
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
    { path: ".factory.json" },
    { path: "lib/cdn-pins/package.json" },
  ]);
  assert.deepEqual(direct, [
    ".GitHub/workflows/ci.yml",
    "docs/Codeowners",
    "automation.json",
    ".factory.json",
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
