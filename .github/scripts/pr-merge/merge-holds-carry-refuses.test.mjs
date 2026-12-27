// test-scope: .github/scripts/pr-merge/merge-holds.mjs .github/scripts/pr-merge/hold-path-classes.json .github/scripts/lib/github-test-helpers.mjs
import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";

import { tempDir } from "../lib/github-test-helpers.mjs";
import { liftersOf, main } from "./merge-holds.mjs";

const REPO = "owner/repo";
const HUMANS = new Set([5]);
const HEAD = "0123456789abcdef0123456789abcdef01234567";
const BASE = "89abcdef0123456789abcdef0123456789abcdef";
const OLD = "fedcba9876543210fedcba9876543210fedcba98";
const MAIN = "5".repeat(40);
const TIP = "6".repeat(40);
const HELD = ".github/actions/request-lane-token/live-config.test.mjs";
const HELD_PATCH = { filename: HELD, status: "modified", patch: "@@ -1 +1 @@\n-a\n+b" };
const commitOf = (sha, ...parents) => ({
  sha,
  parents: parents.map((parent) => ({ sha: parent })),
});
const rangeOf = (...commits) => ({ commits, total_commits: commits.length });

function pushWorld(pushedFile) {
  const filePatch = { filename: pushedFile, status: "modified", patch: "+x" };
  const answers = new Map([
    [
      `/repos/${REPO}/pulls/99`,
      { head: { sha: HEAD, repo: { full_name: REPO } }, base: { ref: "main" }, changed_files: 2 },
    ],
    [
      `/repos/${REPO}/pulls/99/reviews?per_page=100&page=1`,
      [
        {
          id: 41,
          user: { login: "owner-person", id: 5, type: "User" },
          state: "APPROVED",
          commit_id: OLD,
          submitted_at: "2026-10-27T23:31:57Z",
        },
      ],
    ],
    [`/repos/${REPO}`, { default_branch: "main" }],
    [`/repos/${REPO}/git/ref/heads/main`, { object: { sha: TIP } }],
    [
      `/repos/${REPO}/compare/${TIP}...${OLD}`,
      { files: [HELD_PATCH], ...rangeOf(commitOf(OLD, MAIN)) },
    ],
    [
      `/repos/${REPO}/compare/${TIP}...${HEAD}`,
      { files: [HELD_PATCH, filePatch], ...rangeOf(commitOf(OLD, MAIN), commitOf(HEAD, OLD)) },
    ],
    [
      `/repos/${REPO}/compare/${OLD}...${HEAD}`,
      { status: "ahead", behind_by: 0, files: [filePatch], ...rangeOf(commitOf(HEAD, OLD)) },
    ],
  ]);
  return async (_method, path) => {
    if (!answers.has(path)) throw new Error(`unexpected request: ${path}`);
    return answers.get(path);
  };
}

async function runMain(files, github, envExtra) {
  const dir = tempDir("merge-holds-carry-");
  writeFileSync(join(dir, "body"), "Closes #40");
  writeFileSync(join(dir, "discussion"), "");
  writeFileSync(
    join(dir, "actors"),
    JSON.stringify({ actors: [{ kind: "human", login: "owner-person", id: 5 }] }),
  );
  writeFileSync(join(dir, "files"), files.map((f) => JSON.stringify([f])).join("\n"));
  writeFileSync(join(dir, "denied"), "[]");
  const argv = [
    "99",
    ...["body", "discussion", "files", "denied", "actors"].map((n) => join(dir, n)),
    HEAD,
  ];
  const chunks = [];
  const origWrite = process.stdout.write.bind(process.stdout);
  process.stdout.write = (chunk) => {
    chunks.push(String(chunk));
    return true;
  };
  try {
    const code = await main(argv, {
      env: { GITHUB_REPOSITORY: REPO, BASE_SHA: BASE, PATH_HOLDS: "true", ...envExtra },
      github,
    });
    return { code, out: chunks.join("") };
  } finally {
    process.stdout.write = origWrite;
  }
}

test("liftersOf refuses to carry across a configured carry-refuses glob and when unread", async () => {
  assert.deepEqual(
    await liftersOf(pushWorld("plugins/testing/scripts/map.sh"), REPO, 99, HEAD, {
      humans: HUMANS,
      holdPaths: [],
      mainTip: TIP,
      carryRefuses: ["plugins/testing/scripts/**"],
    }),
    { lifters: [] },
  );
  assert.deepEqual(
    await liftersOf(pushWorld("docs/note.md"), REPO, 99, HEAD, {
      humans: HUMANS,
      holdPaths: [],
      mainTip: TIP,
      carryRefuses: ["plugins/testing/scripts/**"],
    }),
    { lifters: ["owner-person"] },
  );
  assert.deepEqual(
    await liftersOf(pushWorld("docs/note.md"), REPO, 99, HEAD, {
      humans: HUMANS,
      holdPaths: [],
      mainTip: TIP,
      carryRefuses: null,
    }),
    { lifters: [] },
  );
});

test("main reads merge.diff-check.carry-refuses from base config and fails closed when unread or invalid", async () => {
  const cfgDir = tempDir("carry-cfg-");
  const yamlPath = join(cfgDir, "pr-pipeline.yaml");
  writeFileSync(
    yamlPath,
    'merge:\n  diff-check:\n    carry-refuses:\n      - "plugins/testing/scripts/**"\n',
  );
  const badBoolPath = join(cfgDir, "bad-bool.yaml");
  writeFileSync(badBoolPath, "merge:\n  diff-check:\n    carry-refuses: false\n");
  const badNullPath = join(cfgDir, "bad-null.json");
  writeFileSync(
    badNullPath,
    JSON.stringify({ merge: { "diff-check": { "carry-refuses": null } } }),
  );
  const emptyCfgPath = join(cfgDir, "empty.json");
  writeFileSync(emptyCfgPath, JSON.stringify({ merge: { "diff-check": {} } }));

  const refused = await runMain(
    [HELD, "plugins/testing/scripts/map.sh"],
    pushWorld("plugins/testing/scripts/map.sh"),
    {
      CARRY_REFUSES_FILE: yamlPath,
    },
  );
  assert.equal(refused.code, 1, refused.out);

  const allowed = await runMain([HELD, "docs/note.md"], pushWorld("docs/note.md"), {
    CARRY_REFUSES_FILE: yamlPath,
  });
  assert.equal(allowed.code, 0, allowed.out);
  assert.match(allowed.out, /which lifts its hold path/);

  const emptyAllowed = await runMain(
    [HELD, "plugins/testing/scripts/map.sh"],
    pushWorld("plugins/testing/scripts/map.sh"),
    {
      CARRY_REFUSES_FILE: emptyCfgPath,
    },
  );
  assert.equal(emptyAllowed.code, 0, emptyAllowed.out);

  for (const [label, file] of [
    ["missing file", join(cfgDir, "missing.yaml")],
    ["boolean carry-refuses", badBoolPath],
    ["null carry-refuses", badNullPath],
  ]) {
    const held = await runMain([HELD, "docs/note.md"], pushWorld("docs/note.md"), {
      CARRY_REFUSES_FILE: file,
    });
    assert.equal(held.code, 1, `${label}: ${held.out}`);
  }
});
