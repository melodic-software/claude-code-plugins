import assert from "node:assert/strict";
import { test } from "node:test";
import {
  classifyDependabotPolicy,
  DEPENDABOT_ID,
  WEB_FLOW_ID,
} from "./dependabot-policy.mjs";

const HEAD = "a".repeat(40);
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

function makeCommit({
  name = "mermaid",
  from = "12.4.0",
  to = "12.4.1",
  updateType = "version-update:semver-patch",
  sha = HEAD,
  authorId = DEPENDABOT_ID,
  committerId = WEB_FLOW_ID,
  verified = true,
  reason = "valid",
} = {}) {
  return {
    sha,
    author: { id: authorId, login: "dependabot[bot]" },
    committer: { id: committerId },
    commit: {
      message: [
        `chore(deps): Bump ${name} from ${from} to ${to}`,
        "",
        `Bumps [${name}](https://example.invalid/${name}) from ${from} to ${to}.`,
        "",
        "---",
        "updated-dependencies:",
        `- dependency-name: ${name}`,
        `  dependency-version: ${to}`,
        `  update-type: ${updateType}`,
        "...",
      ].join("\n"),
      verification: { verified, reason },
    },
  };
}

function makeInput(overrides = {}) {
  return {
    repository: "melodic-software/claude-code-plugins",
    pr: {
      authorLogin: "dependabot[bot]",
      authorId: DEPENDABOT_ID,
      title: "chore(deps): Bump mermaid from 12.4.0 to 12.4.1 in /lib/cdn-pins",
      body: "Updates `mermaid` from 12.4.0 to 12.4.1",
      headSha: HEAD,
      headRef: "dependabot/npm_and_yarn/lib/cdn-pins/mermaid-12.4.1",
    },
    commits: [makeCommit()],
    commitsTruncated: false,
    files: [
      { filename: "lib/cdn-pins/package.json" },
      { filename: "lib/cdn-pins/package-lock.json" },
    ],
    filesTruncated: false,
    policy: POLICY,
    ...overrides,
  };
}

test("auto-tier patch npm bump outside protected paths classifies as auto", () => {
  const res = classifyDependabotPolicy(makeInput());
  assert.equal(res.isDependabot, true);
  assert.equal(res.tier, "auto");
  assert.deepEqual(res.reasons, []);
});

test("protected .github/ path forces review tier", () => {
  const res = classifyDependabotPolicy(
    makeInput({
      pr: {
        authorLogin: "dependabot[bot]",
        authorId: DEPENDABOT_ID,
        title: "chore(deps): Bump uv from 0.13.10 to 0.13.11 in /.github",
        body: "",
        headSha: HEAD,
        headRef: "dependabot/pip/dot-github/uv-0.13.11",
      },
      commits: [makeCommit({ name: "uv", from: "0.13.10", to: "0.13.11" })],
      files: [{ filename: ".github/requirements-relock.txt" }],
    }),
  );
  assert.equal(res.tier, "review");
  assert.ok(res.reasons.includes("protected-path:.github/requirements-relock.txt"));
});

test("reviewOnly dependency in policy.json forces review tier", () => {
  const res = classifyDependabotPolicy(
    makeInput({
      pr: {
        authorLogin: "dependabot[bot]",
        authorId: DEPENDABOT_ID,
        title: "chore(deps): Bump tedious from 18.0.0 to 18.0.1 in /plugins/sql-server",
        body: "",
        headSha: HEAD,
        headRef: "dependabot/npm_and_yarn/plugins/sql-server/tedious-18.0.1",
      },
      commits: [makeCommit({ name: "tedious", from: "18.0.0", to: "18.0.1" })],
      files: [{ filename: "plugins/sql-server/package-lock.json" }],
    }),
  );
  assert.equal(res.tier, "review");
  assert.ok(res.reasons.includes("review-only:tedious"));
});

test("major bump forces review tier", () => {
  const res = classifyDependabotPolicy(
    makeInput({
      pr: {
        ...makeInput().pr,
        title: "chore(deps): Bump mermaid from 12.4.0 to 13.0.0 in /lib/cdn-pins",
        body: "Updates `mermaid` from 12.4.0 to 13.0.0",
      },
      commits: [
        makeCommit({
          name: "mermaid",
          from: "12.4.0",
          to: "13.0.0",
          updateType: "version-update:semver-major",
        }),
      ],
    }),
  );
  assert.equal(res.tier, "review");
  assert.ok(res.reasons.includes("update-type:version-update:semver-major:mermaid"));
});

test("unblock commit pushed by another actor forces review tier", () => {
  const res = classifyDependabotPolicy(
    makeInput({
      commits: [
        makeCommit({ sha: "b".repeat(40) }),
        {
          sha: HEAD,
          author: { id: 99999, login: "github-actions[bot]" },
          committer: { id: 99999 },
          commit: {
            message: "fix(unblock): remediate PR #21075 failures",
            verification: { verified: false, reason: "unsigned" },
          },
        },
      ],
    }),
  );
  assert.equal(res.tier, "review");
  assert.ok(res.reasons.some((r) => r.startsWith("unverified-or-non-dependabot-commit:")));
});

test("missing policy fails closed to review tier", () => {
  const res = classifyDependabotPolicy(
    makeInput({ policy: null, policyError: "policy-file-missing" }),
  );
  assert.equal(res.tier, "review");
  assert.ok(res.reasons.includes("policy-unreadable:policy-file-missing"));
});
