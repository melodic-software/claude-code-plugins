// test-scope: .github/scripts/pr-require-checks/resolve-review-verdict-options.mjs .github/scripts/pr-require-checks/merge-group-exit.mjs .github/standards-sync-review-exempt.json .github/workflows/pr-require-checks.yml .github/workflows/on-pull-request-review.yml .github/scripts/pr-pipeline/dependabot-policy.mjs automation.json scripts/ci-deps/package.json scripts/plugin-bundles/package.json shared-files.json shared-files.mjs .github/scripts/lib/pipeline-libraries.mjs
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdirSync, readFileSync, symlinkSync, writeFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { ciDepsRequire, tempDir } from "../lib/github-test-helpers.mjs";
import { DEPENDABOT_ID, WEB_FLOW_ID } from "../pr-pipeline/dependabot-policy.mjs";
import { PULL_REQUEST_ANSWERS } from "./pull-request-answers.fixture.mjs";
import { resolveReviewVerdictOptions } from "./resolve-review-verdict-options.mjs";

const { parse } = ciDepsRequire()("yaml");
const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, "../../..");
const WORKFLOW = path.join(ROOT, ".github/workflows/pr-require-checks.yml");
const REVIEW_RESOLVER =
  "melodic-software/ci-workflows/.github/workflows/pr-review-resolve-trigger.yml@main";
const REPO = "melodic-software/claude-code-plugins";
const SHA = "c".repeat(40);
const EMPTY_QUEUE = {
  data: { repository: { mergeQueue: { entries: { totalCount: 0, nodes: [] } } } },
};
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

test("manual review dispatch uses the resolver for verification and trace propagation", () => {
  const caller = path.join(ROOT, ".github/workflows/on-pull-request-review.yml");
  const { jobs } = parse(readFileSync(caller, "utf8"));
  const resolver = jobs["resolve-review-trigger"];
  const review = jobs["review-pull-request"];
  assert.equal(jobs["verify-trigger"], undefined);
  assert.equal(resolver.uses, REVIEW_RESOLVER);
  assert.equal(resolver.needs, undefined);
  assert.equal(resolver.with["verify-proceed"], undefined);
  assert.deepEqual(resolver.permissions, { actions: "read", "pull-requests": "read" });
  assert.deepEqual(review.needs, ["resolve-review-trigger"]);
  assert.match(review.with["options-json"], /needs\.resolve-review-trigger\.outputs\.traceparent/u);
});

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
  assert.equal(res.options["referenced-verify-workflow"], REVIEW_RESOLVER);
  assert.deepEqual(
    res.options["exempt-bots"].map((b) => b.login),
    ["melodic-release[bot]", "melodic-standards-sync[bot]"],
  );
  const releaseRule = res.options["exempt-bots"][0];
  assert.equal(releaseRule.userId, RELEASE_BOT_ID);
  assert.equal(releaseRule.branchPrefix, "release/");
  assert.deepEqual(releaseRule.allowedCommitterIds, [RELEASE_BOT_ID, WEB_FLOW_ID]);
  assert.ok(releaseRule.requireVerifiedCommits);
  assert.ok(releaseRule.branchFileRules["release/dependabot-fragments"]);

  const syncRule = res.options["exempt-bots"][1];
  assert.equal(syncRule.userId, SYNC_BOT_ID);
  assert.equal(syncRule.branchExact, "chore/standards-sync");
  assert.deepEqual(syncRule.allowedCommitterIds, [SYNC_BOT_ID, WEB_FLOW_ID]);
  assert.ok(syncRule.requireVerifiedCommits);
});

function matchesBotFileRules(botRule, headRef, files) {
  const fileRules = botRule.branchFileRules?.[headRef] ?? botRule.fileRules;
  if (!Array.isArray(fileRules) || fileRules.length === 0) return false;
  return files.every((file) =>
    fileRules.some((rule) => {
      const statuses = rule.statuses;
      if (Array.isArray(statuses) && statuses.length > 0 && !statuses.includes(file.status)) {
        return false;
      }
      return (rule.filePatterns ?? []).some((pat) => new RegExp(pat, "u").test(file.filename));
    }),
  );
}

test("emitted release and standards-sync bot fileRules accept valid lists and reject widened paths or statuses", async () => {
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
      PR_CHANGED_FILES: "1",
      EVENT_BASE_REF: "main",
      BASE_DIR: ROOT,
      STANDARDS_DIR: standardsDir,
    },
    { gh: { rest: () => ({ base: { ref: "main" } }) } },
  );
  const releaseRule = res.options["exempt-bots"].find((b) => b.login === "melodic-release[bot]");
  const syncRule = res.options["exempt-bots"].find(
    (b) => b.login === "melodic-standards-sync[bot]",
  );

  assert.ok(
    matchesBotFileRules(releaseRule, "release/plugins", [
      { filename: "plugins/review/.claude-plugin/plugin.json", status: "modified" },
      { filename: "plugins/review/CHANGELOG.md", status: "modified" },
      { filename: "docs/contracts/example/CHANGELOG.md", status: "modified" },
      { filename: "docs/conventions/pr-pipeline/CHANGELOG.md", status: "modified" },
      { filename: ".claude-plugin/marketplace.json", status: "modified" },
      { filename: ".changes/review/fix-1.md", status: "removed" },
    ]),
    "release/plugins admits valid release manifests, changelogs, marketplace, and removed fragments",
  );
  assert.ok(
    matchesBotFileRules(releaseRule, "release/dependabot-fragments", [
      { filename: ".changes/ai-briefing/dependabot-12345-deadbeef.md", status: "added" },
    ]),
    "release/dependabot-fragments admits added dependabot fragments",
  );

  const rejectedRelease = [
    [
      "release/plugins",
      [{ filename: "plugins/user-interface/hooks/run.sh", status: "modified" }],
      "plugin hook script",
    ],
    [
      "release/plugins",
      [{ filename: ".github/actions/custom/action.yml", status: "modified" }],
      "github action",
    ],
    [
      "release/plugins",
      [{ filename: ".changes/review/fix-1.md", status: "modified" }],
      "modified .changes fragment",
    ],
    [
      "release/plugins",
      [{ filename: ".changes/ai-briefing/dependabot-12345-deadbeef.md", status: "added" }],
      "added fragment on release/plugins",
    ],
    [
      "release/dependabot-fragments",
      [{ filename: ".changes/ai-briefing/manual-note.md", status: "added" }],
      "hand-named fragment",
    ],
    [
      "release/dependabot-fragments",
      [{ filename: ".changes/ai-briefing/dependabot-12345-deadbeef.md", status: "modified" }],
      "modified dependabot fragment",
    ],
  ];
  for (const [branch, files, label] of rejectedRelease) {
    assert.ok(!matchesBotFileRules(releaseRule, branch, files), `release bot must reject ${label}`);
  }

  assert.ok(
    matchesBotFileRules(syncRule, "chore/standards-sync", [
      { filename: ".github/workflows/actions.lock", status: "modified" },
      { filename: ".github/workflows/maintenance-scan-codeql.yml", status: "modified" },
      { filename: ".github/workflows/pr-automerge-dependabot.yml", status: "modified" },
      { filename: ".github/workflows/pr-automerge-dependabot-hosted.yml", status: "modified" },
      { filename: ".github/standards/manifest.json", status: "modified" },
      { filename: "docs/conventions/pr-pipeline.yaml", status: "modified" },
      { filename: ".editorconfig", status: "modified" },
      { filename: "ruff.toml", status: "modified" },
    ]),
    "standards-sync admits allowlisted standards-managed files",
  );

  const rejectedSync = [
    [{ filename: ".github/actions/custom/action.yml", status: "modified" }, "github action"],
    [{ filename: "plugins/user-interface/hooks/run.sh", status: "modified" }, "plugin hook script"],
    [
      { filename: ".github/workflows/pr-require-checks.yml", status: "modified" },
      "pr-require-checks workflow",
    ],
    [{ filename: ".changes/ai-briefing/manual-note.md", status: "added" }, "hand-named fragment"],
  ];
  for (const [file, label] of rejectedSync) {
    assert.ok(
      !matchesBotFileRules(syncRule, "chore/standards-sync", [file]),
      `standards-sync must reject ${label}`,
    );
  }
});

const EXEMPTIONS = ".github/standards-sync-review-exempt.json";

function baseCheckoutWith(exemptions) {
  const dir = tempDir("resolve-verdict-base-");
  mkdirSync(path.join(dir, ".github"));
  symlinkSync(path.join(ROOT, ".github/scripts"), path.join(dir, ".github/scripts"));
  if (exemptions !== undefined) writeFileSync(path.join(dir, EXEMPTIONS), exemptions);
  return dir;
}

async function standardsSyncVerdict({ filenames, authorId = SYNC_BOT_ID, baseDir = ROOT }) {
  const lines = [];
  const { options } = await resolveReviewVerdictOptions(
    {
      GITHUB_REPOSITORY: REPO,
      EVENT_NAME: "pull_request",
      PR_NUMBER: "99",
      PR_HEAD_SHA: SHA,
      PR_HEAD_REPO: REPO,
      PR_CHANGED_FILES: String(filenames.length),
      EVENT_BASE_REF: "main",
      BASE_DIR: baseDir,
      STANDARDS_DIR: seedStandards(),
    },
    { log: (line) => lines.push(line), gh: { rest: () => ({ base: { ref: "main" } }) } },
  );
  const headRef = "chore/standards-sync";
  const exempt = options["exempt-bots"].some(
    (rule) =>
      rule.userId === authorId &&
      rule.branchExact === headRef &&
      matchesBotFileRules(
        rule,
        headRef,
        filenames.map((filename) => ({ filename, status: "modified" })),
      ),
  );
  return { needed: !exempt, log: lines.join("\n") };
}

const EXEMPT_FILES = [".github/workflows/actions.lock", "docs/adr/0001-example.md"];

test("a standards sync pull request needs no verdict only when the sync App wrote it and every file is exempt", async () => {
  assert.deepEqual(await standardsSyncVerdict({ filenames: EXEMPT_FILES }), {
    needed: false,
    log: "",
  });
  for (const filename of [
    ".github/workflows/pr-check-contract.yml",
    ".github/workflows/on-pull-request-review.yml",
    EXEMPTIONS,
  ]) {
    const { needed } = await standardsSyncVerdict({ filenames: [...EXEMPT_FILES, filename] });
    assert.equal(needed, true, filename);
  }
  const { needed } = await standardsSyncVerdict({ filenames: EXEMPT_FILES, authorId: HUMAN_ID });
  assert.equal(needed, true, "a person's pull request on chore/standards-sync");
});

test("without a readable exemptions file on the base branch, every standards sync pull request needs the verdict", async () => {
  for (const [exemptions, reason] of [
    [undefined, "the file is missing"],
    ["{", "JSON"],
    ['{\n  "exemptPathsPattern": docs%\r\n}', "docs%25%0D%0A}"],
    ["null", "no exemptPathsPattern"],
    ["{}", "no exemptPathsPattern"],
    ['{"exemptPathsPattern":""}', "no exemptPathsPattern"],
    ['{"exemptPathsPattern":[".*"]}', "no exemptPathsPattern"],
    ['{"exemptPathsPattern":"("}', "Invalid regular expression"],
    ['{"exemptPathsPattern":".*)|(?:x"}', "Invalid regular expression"],
  ]) {
    const { needed, log } = await standardsSyncVerdict({
      filenames: EXEMPT_FILES,
      baseDir: baseCheckoutWith(exemptions),
    });
    assert.equal(needed, true, exemptions);
    assert.match(
      log,
      /^::warning file=\.github\/standards-sync-review-exempt\.json::[^\r\n]* Fix: [^\r\n]* Not a fix: [^\r\n]*$/,
    );
    assert.ok(log.includes(reason), `${exemptions}: ${log}`);
  }
});

test("the gate reads the exemptions file from main's tip, never from the pull request", () => {
  const { steps } = parse(readFileSync(WORKFLOW, "utf8")).jobs["ci-status"];
  const checkout = steps.find((step) => step.with?.path === ".base").with;
  assert.equal(checkout.ref, `\${{ steps.tip.outputs.sha }}`);
  assert.ok(
    checkout["sparse-checkout"].split("\n").includes("/.github"),
    checkout["sparse-checkout"],
  );
  assert.equal(
    steps.find((step) => step.id === "verdict_options").env.BASE_DIR,
    `\${{ github.workspace }}/.base`,
  );
});

test("the exemptions file matches whole paths", async () => {
  const baseDir = baseCheckoutWith(JSON.stringify({ exemptPathsPattern: "a\\.md|b\\.md" }));
  assert.equal(
    (await standardsSyncVerdict({ filenames: ["a.md", "b.md"], baseDir })).needed,
    false,
  );
  assert.equal((await standardsSyncVerdict({ filenames: ["docs/b.md"], baseDir })).needed, true);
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
  const depRule = autoRes.options["exempt-bots"].find((b) => b.login === "dependabot[bot]");
  assert.ok(depRule, "auto-tier Dependabot PR adds dependabot[bot] rule");
  assert.deepEqual(depRule.fileRules, []);
  assert.deepEqual(depRule.branchFileRules["dependabot/npm_and_yarn/lodash-4.17.22"], [
    { filePatterns: ["^package\\.json$"] },
  ]);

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
  const depRule = res.options["exempt-bots"].find((b) => b.login === "dependabot[bot]");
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
          nodes: [
            {
              position: 1,
              pullRequest: { number: 20, author: { __typename: "User", login: "owner-user" } },
            },
          ],
        }),
      pattern: /unreadable or truncated/u,
    },
    {
      name: "own PR missing",
      query: () =>
        wrap({
          totalCount: 1,
          nodes: [
            {
              position: 1,
              pullRequest: { number: 10, author: { __typename: "User", login: "owner-user" } },
            },
          ],
        }),
      pattern: /does not uniquely contain #20/u,
    },
    {
      name: "own PR duplicated",
      query: () =>
        wrap({
          totalCount: 2,
          nodes: [
            {
              position: 1,
              pullRequest: { number: 20, author: { __typename: "User", login: "owner-user" } },
            },
            {
              position: 2,
              pullRequest: { number: 20, author: { __typename: "User", login: "owner-user" } },
            },
          ],
        }),
      pattern: /does not uniquely contain #20/u,
    },
    {
      name: "non-integer position",
      query: () =>
        wrap({
          totalCount: 1,
          nodes: [
            {
              position: 1.5,
              pullRequest: { number: 20, author: { __typename: "User", login: "owner-user" } },
            },
          ],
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
      () =>
        resolveReviewVerdictOptions(baseEnv, {
          log: () => {},
          gh: { queryMergeQueue: query, queryPullRequestState: () => PULL_REQUEST_ANSWERS.queued },
        }),
      pattern,
      name,
    );
  }
});

test("a merge group without its own queue entry needs a verdict until GitHub says that the entry is gone", async () => {
  const resolve = (queryPullRequestState) =>
    resolveReviewVerdictOptions(
      {
        GITHUB_REPOSITORY: REPO,
        GITHUB_REF: `refs/heads/gh-readonly-queue/main/pr-20-${SHA}`,
        EVENT_NAME: "merge_group",
        BASE_DIR: ROOT,
        STANDARDS_DIR: seedStandards(),
      },
      {
        log: () => {},
        gh: {
          queryMergeQueue: () => EMPTY_QUEUE,
          queryPullRequestState,
        },
      },
    );
  const merged = await resolve(() => PULL_REQUEST_ANSWERS.merged);
  assert.equal(merged.mergeGroupExit, "#20 is already merged");
  assert.equal(merged.optionsJson, "");
  const removed = await resolve(() => PULL_REQUEST_ANSWERS.removed);
  assert.equal(removed.mergeGroupExit, "#20 is no longer in the merge queue");
  await assert.rejects(
    () => resolve(() => PULL_REQUEST_ANSWERS.queued),
    /does not uniquely contain #20/u,
  );
  await assert.rejects(
    () => resolve(() => PULL_REQUEST_ANSWERS.unknown),
    /does not uniquely contain #20/u,
  );
});

test("the step writes the output that skips the verdict step when the group is gone", () => {
  const dir = tempDir("verdict-step-");
  const outputs = path.join(dir, "outputs");
  writeFileSync(
    path.join(dir, "gh"),
    `#!/usr/bin/env bash
case "$*" in
*isInMergeQueue*) printf '%s' '${JSON.stringify(PULL_REQUEST_ANSWERS.merged)}' ;;
*) printf '%s' '${JSON.stringify(EMPTY_QUEUE)}' ;;
esac
`,
    { mode: 0o755 },
  );
  execFileSync(process.execPath, [path.join(HERE, "resolve-review-verdict-options.mjs")], {
    env: {
      PATH: `${dir}${path.delimiter}${process.env.PATH}`,
      GITHUB_REPOSITORY: REPO,
      GITHUB_REF: `refs/heads/gh-readonly-queue/main/pr-20-${SHA}`,
      GITHUB_OUTPUT: outputs,
      EVENT_NAME: "merge_group",
      BASE_DIR: ROOT,
      STANDARDS_DIR: seedStandards(),
    },
  });
  assert.equal(
    readFileSync(outputs, "utf8"),
    "merge-group-exit=#20 is already merged\noptions-json=\n",
  );
});

test("pr-require-checks.yml wires require-review-verdict@main after Aggregate lane results without continue-on-error", () => {
  const wf = readFileSync(WORKFLOW, "utf8");
  const ciStatus = wf.slice(wf.indexOf("\n  ci-status:\n"));
  const standardsIdx = ciStatus.indexOf("- name: Check out the run's standards commit");
  const holdOptsIdx = ciStatus.indexOf("- name: Resolve merge-group hold options");
  const aggIdx = ciStatus.indexOf("- name: Aggregate lane results");
  const resolveIdx = ciStatus.indexOf("- name: Resolve review verdict options");
  const verdictIdx = ciStatus.indexOf("- name: Require review pull request verdict on this head");
  const logIdx = ciStatus.indexOf("- name: Log the API budget at the end");
  assert.ok(
    standardsIdx > 0 &&
      standardsIdx < holdOptsIdx &&
      holdOptsIdx < aggIdx &&
      aggIdx < resolveIdx &&
      resolveIdx < verdictIdx &&
      verdictIdx < logIdx,
    "standards checkout and verdict steps must be ordered properly in ci-status",
  );

  const standardsBlock = ciStatus.slice(standardsIdx, holdOptsIdx);
  assert.match(
    standardsBlock,
    /if:\s*\$\{\{\s*!cancelled\(\)\s*&&\s*\(github\.event_name == 'merge_group'\s*\|\|\s*\(github\.event_name == 'pull_request'\s*&&\s*github\.event\.pull_request\.draft != true\)\)\s*\}\}/u,
  );
  assert.doesNotMatch(standardsBlock, /continue-on-error:\s*true/u);

  const resolveBlock = ciStatus.slice(resolveIdx, verdictIdx);
  assert.match(resolveBlock, /id:\s*verdict_options/u);
  assert.match(
    resolveBlock,
    /if:\s*\$\{\{\s*!cancelled\(\)\s*&&\s*\(github\.event_name == 'pull_request'\s*\|\|\s*github\.event_name == 'merge_group'\)\s*&&\s*github\.event\.pull_request\.draft != true\s*\}\}/u,
  );
  assert.match(resolveBlock, /EVENT_BASE_REF:/u);
  assert.match(resolveBlock, /STANDARDS_DIR:/u);
  assert.match(resolveBlock, /resolve-review-verdict-options\.mjs/u);
  assert.doesNotMatch(resolveBlock, /continue-on-error:\s*true/u);

  const verdictBlock = ciStatus.slice(verdictIdx, logIdx);
  assert.match(
    verdictBlock,
    /if:\s*\$\{\{\s*!cancelled\(\)\s*&&\s*steps\.verdict_options\.outcome == 'success'\s*&&\s*steps\.verdict_options\.outputs\.merge-group-exit == ''\s*\}\}/u,
  );
  assert.match(
    verdictBlock,
    /uses:\s*melodic-software\/ci-workflows\/\.github\/actions\/pr-require-checks\/require-review-verdict@main/u,
  );
  assert.match(
    verdictBlock,
    /options-json:\s*\$\{\{\s*steps\.verdict_options\.outputs\.options-json\s*\}\}/u,
  );
  assert.doesNotMatch(verdictBlock, /continue-on-error:\s*true/u);
  assert.doesNotMatch(verdictBlock, /verdict-bot-login|verdict-bot-id/u);
});
