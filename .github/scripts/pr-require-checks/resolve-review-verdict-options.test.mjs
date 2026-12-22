// test-scope: .github/scripts/pr-require-checks/resolve-review-verdict-options.mjs .github/workflows/pr-require-checks.yml .github/scripts/pr-pipeline/dependabot-policy.mjs automation.json
import assert from "node:assert/strict";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { tempDir } from "../lib/github-test-helpers.mjs";
import { DEPENDABOT_ID, WEB_FLOW_ID } from "../pr-pipeline/dependabot-policy.mjs";
import { resolveReviewVerdictOptions } from "./resolve-review-verdict-options.mjs";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, "../../..");
const WORKFLOW = path.join(ROOT, ".github/workflows/pr-require-checks.yml");
const REPO = "melodic-software/claude-code-plugins";
const SHA = "c".repeat(40);
const RELEASE_BOT_ID = 11001;
const SYNC_BOT_ID = 11002;
const HUMAN_ID = 11003;

const AUTO_POLICY = {
  schemaVersion: 3,
  autoMerge: {
    ecosystems: ["npm"],
    publishers: { lodash: { tier: "auto" } },
    reviewOnly: [],
    excludeSemverMajor: true,
  },
  fastTrack: { "github-actions": [], own: [] },
};

function seedStandards({
  actors = [
    { login: "owner-user", id: HUMAN_ID, kind: "human" },
    { login: "melodic-release[bot]", id: RELEASE_BOT_ID, kind: "bot" },
    { login: "melodic-standards-sync[bot]", id: SYNC_BOT_ID, kind: "bot" },
    { login: "dependabot[bot]", id: DEPENDABOT_ID, kind: "bot" },
  ],
  policy = AUTO_POLICY,
} = {}) {
  const dir = tempDir("resolve-verdict-");
  mkdirSync(path.join(dir, "components/trusted-actors"), { recursive: true });
  writeFileSync(
    path.join(dir, "components/trusted-actors/trusted-actors.json"),
    JSON.stringify({ actors }),
  );
  if (policy !== null) {
    mkdirSync(path.join(dir, "components/dependabot-policy"), {
      recursive: true,
    });
    writeFileSync(
      path.join(dir, "components/dependabot-policy/policy.json"),
      JSON.stringify(policy),
    );
  }
  return dir;
}

function makeDependabotPayload({
  prNumber = 42,
  headRef = "dependabot/npm_and_yarn/lodash-4.17.22",
  updateType = "version-update:semver-patch",
  fromVer = "4.17.21",
  toVer = "4.17.22",
  filename = "package.json",
} = {}) {
  const commitMessage = [
    `Bump lodash from ${fromVer} to ${toVer}`,
    "",
    `Bumps lodash from ${fromVer} to ${toVer}.`,
    "",
    "---",
    "updated-dependencies:",
    "- dependency-name: lodash",
    "  dependency-type: direct:development",
    `  update-type: ${updateType}`,
    "...",
  ].join("\n");
  return {
    pr: {
      number: prNumber,
      title: `Bump lodash from ${fromVer} to ${toVer}`,
      body: `Bumps lodash from ${fromVer} to ${toVer}.`,
      user: { login: "dependabot[bot]", id: DEPENDABOT_ID },
      base: { ref: "main" },
      head: { ref: headRef, sha: SHA, repo: { full_name: REPO } },
      commits: 1,
      changed_files: 1,
    },
    commits: [
      {
        sha: SHA,
        author: { id: DEPENDABOT_ID, login: "dependabot[bot]" },
        committer: { id: WEB_FLOW_ID, login: "web-flow" },
        commit: {
          message: commitMessage,
          verification: { verified: true, reason: "valid" },
        },
      },
    ],
    files: [{ filename, status: "modified" }],
  };
}

test("resolves pull_request options without sticky verdict bot login/id and with release/sync exempt-bots", async () => {
  const standardsDir = seedStandards();
  const res = await resolveReviewVerdictOptions(
    {
      GITHUB_REPOSITORY: REPO,
      GITHUB_REF: "refs/pull/99/merge",
      EVENT_NAME: "pull_request",
      PR_NUMBER: "99",
      PR_HEAD_SHA: SHA,
      PR_HEAD_REPO: REPO,
      PR_AUTHOR: "owner-user",
      PR_CHANGED_FILES: "3",
      EVENT_BASE_REF: "main",
      BASE_DIR: ROOT,
      STANDARDS_DIR: standardsDir,
    },
    {
      gh: {
        rest(endpoint) {
          assert.equal(endpoint, `repos/${REPO}/pulls/99`);
          return { base: { ref: "main" } };
        },
      },
    },
  );
  assert.equal(res.options["verdict-bot-login"], undefined);
  assert.equal(res.options["verdict-bot-id"], undefined);
  assert.equal(res.options["base-ref"], "main");
  assert.equal(res.options["wait-budget-seconds"], 240);
  assert.equal(
    res.options["referenced-review-workflow"],
    "melodic-software/ci-workflows/.github/workflows/review-pull-request.yml@main",
  );
  assert.equal(
    res.options["referenced-verify-workflow"],
    "melodic-software/ci-workflows/.github/workflows/verify-trigger.yml@main",
  );
  assert.deepEqual(
    res.options["exempt-bots"].map((b) => b.login),
    ["melodic-release[bot]", "melodic-standards-sync[bot]"],
  );
  const releaseRule = res.options["exempt-bots"][0];
  assert.equal(releaseRule.userId, RELEASE_BOT_ID);
  assert.deepEqual(releaseRule.allowedCommitterIds, [RELEASE_BOT_ID, WEB_FLOW_ID]);
  assert.ok(releaseRule.branchFileRules["release/dependabot-fragments"]);
});

test("fails closed on retargeted pull_request base branch or fork head repo", async () => {
  const standardsDir = seedStandards();
  await assert.rejects(
    () =>
      resolveReviewVerdictOptions(
        {
          GITHUB_REPOSITORY: REPO,
          EVENT_NAME: "pull_request",
          PR_NUMBER: "99",
          PR_HEAD_SHA: SHA,
          PR_HEAD_REPO: REPO,
          PR_AUTHOR: "owner-user",
          PR_CHANGED_FILES: "1",
          EVENT_BASE_REF: "main",
          BASE_DIR: ROOT,
          STANDARDS_DIR: standardsDir,
        },
        {
          gh: {
            rest: () => ({ base: { ref: "release/v2" } }),
          },
        },
      ),
    /base branch is now 'release\/v2'/u,
  );
  await assert.rejects(
    () =>
      resolveReviewVerdictOptions(
        {
          GITHUB_REPOSITORY: REPO,
          EVENT_NAME: "pull_request",
          PR_NUMBER: "99",
          PR_HEAD_SHA: SHA,
          PR_HEAD_REPO: "attacker/claude-code-plugins",
          PR_AUTHOR: "attacker",
          PR_CHANGED_FILES: "1",
          EVENT_BASE_REF: "main",
          BASE_DIR: ROOT,
          STANDARDS_DIR: standardsDir,
        },
        { gh: { rest: () => ({ base: { ref: "main" } }) } },
      ),
    /fork PR/u,
  );
});

test("adds dependabot[bot] branchFileRules only for auto-tier PRs and excludes review-tier bumps", async () => {
  const standardsDir = seedStandards();
  const autoFixture = makeDependabotPayload();
  const autoRes = await resolveReviewVerdictOptions(
    {
      GITHUB_REPOSITORY: REPO,
      EVENT_NAME: "pull_request",
      PR_NUMBER: "42",
      PR_HEAD_SHA: SHA,
      PR_HEAD_REPO: REPO,
      PR_AUTHOR: "dependabot[bot]",
      PR_CHANGED_FILES: "1",
      EVENT_BASE_REF: "main",
      BASE_DIR: ROOT,
      STANDARDS_DIR: standardsDir,
    },
    {
      log: () => {},
      gh: {
        rest(endpoint) {
          if (endpoint === `repos/${REPO}/pulls/42`) return autoFixture.pr;
          if (endpoint.endsWith("/files?per_page=100")) return [autoFixture.files];
          if (endpoint.endsWith("/commits?per_page=100")) return [autoFixture.commits];
          throw new Error(`unexpected ${endpoint}`);
        },
      },
    },
  );
  const depRule = autoRes.options["exempt-bots"].find(
    (b) => b.login === "dependabot[bot]",
  );
  assert.ok(depRule, "auto-tier Dependabot PR adds dependabot[bot] rule");
  assert.deepEqual(depRule.fileRules, []);
  assert.deepEqual(
    depRule.branchFileRules["dependabot/npm_and_yarn/lodash-4.17.22"],
    [{ filePatterns: ["^package\\.json$"] }],
  );

  const majorFixture = makeDependabotPayload({
    updateType: "version-update:semver-major",
    fromVer: "4.17.21",
    toVer: "5.0.0",
  });
  const majorRes = await resolveReviewVerdictOptions(
    {
      GITHUB_REPOSITORY: REPO,
      EVENT_NAME: "pull_request",
      PR_NUMBER: "42",
      PR_HEAD_SHA: SHA,
      PR_HEAD_REPO: REPO,
      PR_AUTHOR: "dependabot[bot]",
      PR_CHANGED_FILES: "1",
      EVENT_BASE_REF: "main",
      BASE_DIR: ROOT,
      STANDARDS_DIR: standardsDir,
    },
    {
      log: () => {},
      gh: {
        rest(endpoint) {
          if (endpoint === `repos/${REPO}/pulls/42`) return majorFixture.pr;
          if (endpoint.endsWith("/files?per_page=100")) return [majorFixture.files];
          if (endpoint.endsWith("/commits?per_page=100")) return [majorFixture.commits];
          throw new Error(`unexpected ${endpoint}`);
        },
      },
    },
  );
  assert.equal(
    majorRes.options["exempt-bots"].find((b) => b.login === "dependabot[bot]"),
    undefined,
    "major bump is review-tier and must not be exempted",
  );
});

test("evaluates upstream dependabot[bot] entries on merge_group without touching entries behind ownPr", async () => {
  const standardsDir = seedStandards();
  const autoFixture = makeDependabotPayload({ prNumber: 10 });
  const fetched = [];
  const res = await resolveReviewVerdictOptions(
    {
      GITHUB_REPOSITORY: REPO,
      GITHUB_REF: `refs/heads/gh-readonly-queue/main/pr-20-${SHA}`,
      EVENT_NAME: "merge_group",
      EVENT_BASE_REF: "refs/heads/main",
      BASE_DIR: ROOT,
      STANDARDS_DIR: standardsDir,
    },
    {
      log: () => {},
      gh: {
        queryMergeQueue() {
          return {
            data: {
              repository: {
                mergeQueue: {
                  entries: {
                    totalCount: 4,
                    nodes: [
                      {
                        position: 1,
                        pullRequest: {
                          number: 10,
                          author: { __typename: "Bot", login: "dependabot" },
                        },
                      },
                      {
                        position: 2,
                        pullRequest: {
                          number: 15,
                          author: { __typename: "User", login: "dependabot" },
                        },
                      },
                      {
                        position: 3,
                        pullRequest: {
                          number: 20,
                          author: { __typename: "User", login: "owner-user" },
                        },
                      },
                      {
                        position: 4,
                        pullRequest: {
                          number: 30,
                          author: { __typename: "Bot", login: "dependabot" },
                        },
                      },
                    ],
                  },
                },
              },
            },
          };
        },
        rest(endpoint) {
          fetched.push(endpoint);
          if (endpoint === `repos/${REPO}/pulls/10`) return autoFixture.pr;
          if (endpoint === `repos/${REPO}/pulls/10/files?per_page=100`) {
            return [autoFixture.files];
          }
          if (endpoint === `repos/${REPO}/pulls/10/commits?per_page=100`) {
            return [autoFixture.commits];
          }
          throw new Error(`unexpected ${endpoint}`);
        },
      },
    },
  );
  assert.equal(res.options["base-ref"], "main");
  assert.ok(
    fetched.every((ep) => ep.includes("/pulls/10")),
    "must not fetch dependabot PR #30 behind ownPr #20",
  );
  const depRule = res.options["exempt-bots"].find(
    (b) => b.login === "dependabot[bot]",
  );
  assert.ok(depRule?.branchFileRules["dependabot/npm_and_yarn/lodash-4.17.22"]);
});

test("fails closed on malformed, truncated, missing, duplicate, null, or failing merge_group queue responses", async () => {
  const standardsDir = seedStandards();
  const baseEnv = {
    GITHUB_REPOSITORY: REPO,
    GITHUB_REF: `refs/heads/gh-readonly-queue/main/pr-20-${SHA}`,
    EVENT_NAME: "merge_group",
    EVENT_BASE_REF: "refs/heads/main",
    BASE_DIR: ROOT,
    STANDARDS_DIR: standardsDir,
  };
  const wrap = (entries) => ({ data: { repository: { mergeQueue: { entries } } } });
  const cases = [
    {
      name: "totalCount mismatch",
      query: () =>
        wrap({
          totalCount: 2,
          nodes: [{ position: 1, pullRequest: { number: 20, author: { __typename: "User", login: "owner-user" } } }],
        }),
      pattern: /unreadable or truncated/u,
    },
    {
      name: "own PR missing",
      query: () =>
        wrap({
          totalCount: 1,
          nodes: [{ position: 1, pullRequest: { number: 10, author: { __typename: "User", login: "owner-user" } } }],
        }),
      pattern: /does not uniquely contain #20/u,
    },
    {
      name: "own PR duplicated",
      query: () =>
        wrap({
          totalCount: 2,
          nodes: [
            { position: 1, pullRequest: { number: 20, author: { __typename: "User", login: "owner-user" } } },
            { position: 2, pullRequest: { number: 20, author: { __typename: "User", login: "owner-user" } } },
          ],
        }),
      pattern: /does not uniquely contain #20/u,
    },
    {
      name: "non-integer position",
      query: () =>
        wrap({
          totalCount: 1,
          nodes: [{ position: 1.5, pullRequest: { number: 20, author: { __typename: "User", login: "owner-user" } } }],
        }),
      pattern: /entries malformed/u,
    },
    {
      name: "null mergeQueue",
      query: () => ({ data: { repository: { mergeQueue: null } } }),
      pattern: /unreadable or truncated/u,
    },
    {
      name: "GraphQL errors array",
      query: () => ({ errors: [{ message: "boom" }] }),
      pattern: /returned errors/u,
    },
    {
      name: "throwing queryMergeQueue",
      query: () => {
        throw new Error("network down");
      },
      pattern: /network down/u,
    },
  ];
  for (const { name, query, pattern } of cases) {
    await assert.rejects(
      () => resolveReviewVerdictOptions(baseEnv, { log: () => {}, gh: { queryMergeQueue: query } }),
      pattern,
      name,
    );
  }
});

test("pr-require-checks.yml wires require-review-verdict@main after Aggregate lane results without continue-on-error", () => {
  const wf = readFileSync(WORKFLOW, "utf8");
  const ciStatus = wf.slice(wf.indexOf("\n  ci-status:\n"));
  const aggIdx = ciStatus.indexOf("- name: Aggregate lane results");
  const resolveIdx = ciStatus.indexOf("- name: Resolve review verdict options");
  const verdictIdx = ciStatus.indexOf(
    "- name: Require review pull request verdict on this head",
  );
  const logIdx = ciStatus.indexOf("- name: Log the API budget at the end");
  assert.ok(
    aggIdx > 0 && aggIdx < resolveIdx && resolveIdx < verdictIdx && verdictIdx < logIdx,
    "verdict steps must run after Aggregate lane results and before Log the API budget",
  );
  const verdictBlock = ciStatus.slice(verdictIdx, logIdx);
  assert.match(
    verdictBlock,
    /uses:\s*melodic-software\/ci-workflows\/\.github\/actions\/pr-require-checks\/require-review-verdict@main/u,
  );
  assert.doesNotMatch(verdictBlock, /continue-on-error:\s*true/u);
  assert.doesNotMatch(verdictBlock, /verdict-bot-login|verdict-bot-id/u);
});
