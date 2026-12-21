import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { chmodSync, mkdtempSync, readFileSync, rmSync, unlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import process from "node:process";
import { test } from "node:test";

import { revertMarker } from "./red-main.mjs";
import {
  computeRevertTree,
  escalateRevertFailure,
  findExistingRevertPr,
  formatCliError,
  openRevertPr,
  pushRevertBranch,
} from "./revert.mjs";

const REPO = "melodic-software/claude-code-plugins";
const LANES = "melodic-automation-lanes[bot]";
const SHA_A = "a".repeat(40);
const SHA_H = "f".repeat(40);
const CAPTURED = JSON.parse(readFileSync(new URL("./fixtures/github-pr-and-issue.json", import.meta.url), "utf8"));

const samplePr = (overrides = {}) => ({
  ...structuredClone(CAPTURED.pullRequest),
  state: "open",
  ...overrides,
});

const sampleIssue = (overrides = {}) => ({
  ...structuredClone(CAPTURED.issue),
  state: "open",
  ...overrides,
});

function makeRepo(t) {
  const dir = mkdtempSync(join(tmpdir(), "red-main-revert-repo-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const gitConfig = join(dir, ".gitconfig");
  writeFileSync(gitConfig, "");
  const env = {
    ...process.env,
    GIT_CONFIG_GLOBAL: gitConfig,
    GIT_CONFIG_NOSYSTEM: "1",
    GIT_AUTHOR_NAME: "Test",
    GIT_AUTHOR_EMAIL: "test@example.test",
    GIT_COMMITTER_NAME: "Test",
    GIT_COMMITTER_EMAIL: "test@example.test",
  };
  const git = (...args) =>
    execFileSync("git", ["-C", dir, "-c", "commit.gpgsign=false", "-c", "core.hooksPath=/dev/null", ...args], {
      env,
      encoding: "utf8",
    }).trim();
  git("init", "-b", "main");
  writeFileSync(join(dir, "keep.txt"), "v1\n");
  writeFileSync(join(dir, "tool.sh"), "#!/bin/sh\necho v1\n");
  chmodSync(join(dir, "tool.sh"), 0o755);
  writeFileSync(join(dir, "removed.txt"), "present\n");
  git("add", ".");
  git("commit", "-m", "base");
  return { dir, git };
}

test("computeRevertTree computes clean revert changes for modified, added, deleted, and executable files", (t) => {
  const { dir, git } = makeRepo(t);
  writeFileSync(join(dir, "keep.txt"), "v2-broken\n");
  writeFileSync(join(dir, "added.txt"), "oops\n");
  unlinkSync(join(dir, "removed.txt"));
  git("add", "-A");
  git("commit", "-m", "feat: break main (#101)");
  const culpritSha = git("rev-parse", "HEAD");

  writeFileSync(join(dir, "unrelated.txt"), "ok\n");
  git("add", "unrelated.txt");
  git("commit", "-m", "docs: unrelated (#102)");

  const result = computeRevertTree(dir, culpritSha);
  assert.equal(result.ok, true);
  assert.match(result.baseSha, /^[0-9a-f]{40}$/);
  assert.match(result.baseTree, /^[0-9a-f]{40}$/);
  assert.match(result.revertTree, /^[0-9a-f]{40}$/);
  const byPath = new Map(result.changes.map((c) => [c.path, c]));
  assert.equal(byPath.get("keep.txt").content.toString("utf8"), "v1\n");
  assert.equal(byPath.get("added.txt").content, null);
  assert.equal(byPath.get("removed.txt").content.toString("utf8"), "present\n");
  assert.equal(byPath.has("unrelated.txt"), false);
});

test("computeRevertTree reports ok:false cleanly when reverting conflicts with HEAD", (t) => {
  const { dir, git } = makeRepo(t);
  writeFileSync(join(dir, "keep.txt"), "v2\n");
  git("add", "keep.txt");
  git("commit", "-m", "feat: change keep (#101)");
  const culpritSha = git("rev-parse", "HEAD");

  writeFileSync(join(dir, "keep.txt"), "v3-conflicting\n");
  git("add", "keep.txt");
  git("commit", "-m", "feat: overwrite keep (#102)");

  const result = computeRevertTree(dir, culpritSha);
  assert.equal(result.ok, false);
  assert.match(result.reason, /conflict|does not apply/i);
});

test("pushRevertBranch creates a signed Git Data API commit and reuses an identical existing branch", async (t) => {
  const { dir, git } = makeRepo(t);
  writeFileSync(join(dir, "keep.txt"), "v2-broken\n");
  git("add", "keep.txt");
  git("commit", "-m", "feat: break (#101)");
  const culpritSha = git("rev-parse", "HEAD");
  const expected = computeRevertTree(dir, culpritSha);

  const calls = [];
  const makeGitApi = ({ existingSha = null, existingTree = null } = {}) => ({
    readBranch: async (branch) => {
      calls.push(["readBranch", branch]);
      if (!existingSha) throw Object.assign(new Error("GET git/ref/heads/... returned 404"), { status: 404 });
      return existingSha;
    },
    getCommit: async (sha) => {
      calls.push(["getCommit", sha]);
      return { sha, tree: { sha: existingTree } };
    },
    createBlob: async (b64) => {
      calls.push(["createBlob", Buffer.from(b64, "base64").toString("utf8")]);
      return "1".repeat(40);
    },
    createTree: async (baseTree, entries) => {
      calls.push(["createTree", baseTree, entries]);
      return expected.revertTree;
    },
    createCommit: async (message, tree, parents) => {
      calls.push(["createCommit", message, tree, parents]);
      return "2".repeat(40);
    },
    createRef: async (ref, sha) => {
      calls.push(["createRef", ref, sha]);
    },
  });

  const pushed = await pushRevertBranch({
    branch: `red-main-revert/${culpritSha.slice(0, 12)}`,
    culpritSha,
    basePath: dir,
    message: "revert: feat: break",
    gitApi: makeGitApi(),
  });
  assert.equal(pushed.status, "pushed");
  assert.equal(pushed.headSha, "2".repeat(40));
  assert.ok(calls.some((c) => c[0] === "createCommit" && c[2] === expected.revertTree && c[3][0] === expected.baseSha));
  assert.ok(calls.some((c) => c[0] === "createRef" && c[1] === `refs/heads/red-main-revert/${culpritSha.slice(0, 12)}`));

  calls.length = 0;
  const reused = await pushRevertBranch({
    branch: `red-main-revert/${culpritSha.slice(0, 12)}`,
    culpritSha,
    basePath: dir,
    message: "revert: feat: break",
    gitApi: makeGitApi({ existingSha: "3".repeat(40), existingTree: expected.revertTree }),
  });
  assert.equal(reused.status, "reused");
  assert.equal(reused.headSha, "3".repeat(40));
  assert.equal(calls.some((c) => c[0] === "createRef" || c[0] === "createCommit"), false);

  await assert.rejects(
    pushRevertBranch({
      branch: `red-main-revert/${culpritSha.slice(0, 12)}`,
      culpritSha,
      basePath: dir,
      message: "revert: feat: break",
      gitApi: makeGitApi({ existingSha: "4".repeat(40), existingTree: "9".repeat(40) }),
    }),
    /already exists with a different tree/i,
  );
});

test("openRevertPr creates PR with captured-shape responses, reconciles partial failures, and is idempotent when complete", async () => {
  const branch = `red-main-revert/${SHA_A.slice(0, 12)}`;
  const writes = [];
  const existingPrs = [];
  const existingIssues = [];
  const culpritComments = [];
  const handleGet = (path) => {
    if (path.includes("/pulls?state=all&head=")) return existingPrs;
    if (path.includes("labels=auto-revert")) return existingPrs.map((p) => ({ ...p, pull_request: {} }));
    if (path.includes("/issues/101/comments")) return culpritComments;
    if (path.startsWith("/search/issues?q=")) {
      const decoded = decodeURIComponent(path);
      assert.match(decoded, /is:issue/);
      assert.match(decoded, /author:app\/melodic-automation-lanes/);
      assert.match(decoded, new RegExp(SHA_A));
      return { items: existingIssues };
    }
    throw new Error(`unexpected GET ${path}`);
  };
  const call = async (method, path, body) => {
    if (method === "GET") return handleGet(path);
    writes.push({ method, path, body });
    if (path === `/repos/${REPO}/pulls`) {
      const pr = samplePr({
        number: 700,
        html_url: `https://github.com/${REPO}/pull/700`,
        title: body.title,
        body: body.body,
        labels: [],
        head: { ref: body.head, sha: SHA_H },
      });
      existingPrs.push(pr);
      return pr;
    }
    if (path === `/repos/${REPO}/issues/700/labels`) {
      existingPrs[0].labels.push(...body.labels.map((name) => ({ name })));
      return existingPrs[0].labels;
    }
    if (path === `/repos/${REPO}/issues`) {
      const issue = sampleIssue({
        number: 701,
        html_url: `https://github.com/${REPO}/issues/701`,
        title: body.title,
        body: body.body,
        user: { login: LANES },
      });
      existingIssues.push(issue);
      return issue;
    }
    if (path === `/repos/${REPO}/issues/101/comments`) {
      culpritComments.push({ user: { login: LANES }, body: body.body });
      return { id: 1 };
    }
    return {};
  };

  const first = await openRevertPr({
    call,
    repo: REPO,
    branch,
    culpritSha: SHA_A,
    culpritNumber: 101,
    title: "revert: fix(x): y",
    body: `## Summary\n\n${revertMarker(SHA_A)}\n\nRefs: #42`,
    runUrl: "https://example.test/runs/500",
    reinstateTitle: "Reinstate #101 after its red-main revert",
    agentIdentity: LANES,
  });
  assert.equal(first.status, "opened");
  assert.equal(first.prNumber, 700);
  assert.deepEqual(
    writes.map((w) => `${w.method} ${w.path}`),
    [
      `POST /repos/${REPO}/pulls`,
      `POST /repos/${REPO}/issues/700/labels`,
      `POST /repos/${REPO}/issues/101/comments`,
      `POST /repos/${REPO}/issues`,
    ],
  );
  assert.deepEqual(writes[1].body, { labels: ["auto-revert"] });

  const found = await findExistingRevertPr(call, REPO, { culpritSha: SHA_A, branch, agentIdentity: LANES });
  assert.equal(found?.number, 700);

  writes.length = 0;
  const second = await openRevertPr({
    call,
    repo: REPO,
    branch,
    culpritSha: SHA_A,
    culpritNumber: 101,
    title: "revert: fix(x): y",
    body: `## Summary\n\n${revertMarker(SHA_A)}\n\nRefs: #42`,
    runUrl: "https://example.test/runs/500",
    reinstateTitle: "Reinstate #101 after its red-main revert",
    agentIdentity: LANES,
  });
  assert.equal(second.status, "existing");
  assert.equal(second.prNumber, 700);
  assert.deepEqual(writes, [], "fully reconciled existing PR triggers zero writes");

  existingPrs[0].labels = [];
  culpritComments.length = 0;
  culpritComments.push({ user: { login: "outside-contributor" }, body: `<!-- red-main-revert-notice culprit=${SHA_A} -->` });
  existingIssues.length = 0;
  existingIssues.push(sampleIssue({ number: 702, user: { login: "outside-contributor" }, body: `<!-- red-main-reinstate culprit=${SHA_A} -->` }));
  writes.length = 0;
  const repaired = await openRevertPr({
    call,
    repo: REPO,
    branch,
    culpritSha: SHA_A,
    culpritNumber: 101,
    title: "revert: fix(x): y",
    body: `## Summary\n\n${revertMarker(SHA_A)}\n\nRefs: #42`,
    runUrl: "https://example.test/runs/500",
    reinstateTitle: "Reinstate #101 after its red-main revert",
    agentIdentity: LANES,
  });
  assert.equal(repaired.status, "existing");
  assert.deepEqual(
    writes.map((w) => `${w.method} ${w.path}`),
    [
      `POST /repos/${REPO}/issues/700/labels`,
      `POST /repos/${REPO}/issues/101/comments`,
      `POST /repos/${REPO}/issues`,
    ],
  );
});

test("findExistingRevertPr ignores spoofed non-bot auto-revert PRs and only matches trusted branch or agentIdentity PRs", async () => {
  const branch = `red-main-revert/${SHA_A.slice(0, 12)}`;
  const spoofed = samplePr({
    number: 999,
    user: { login: "outside-contributor" },
    head: { ref: "spoof-branch", sha: SHA_H },
    body: `Spoof\n${revertMarker(SHA_A)}`,
    pull_request: {},
  });
  const callSpoofed = async (method, path) => {
    if (path.includes("/pulls?state=all&head=")) return [];
    if (path.includes("labels=auto-revert")) return [spoofed];
    throw new Error(`unexpected ${method} ${path}`);
  };
  assert.equal(await findExistingRevertPr(callSpoofed, REPO, { culpritSha: SHA_A, branch, agentIdentity: LANES }), null);

  const botPr = samplePr({
    number: 705,
    user: { login: LANES },
    head: { ref: "other-bot-branch", sha: SHA_H },
    body: `Bot revert\n${revertMarker(SHA_A)}`,
    pull_request: {},
  });
  const callTrusted = async (method, path) => {
    if (path.includes("/pulls?state=all&head=")) return [];
    if (path.includes("labels=auto-revert")) return [spoofed, botPr];
    throw new Error(`unexpected ${method} ${path}`);
  };
  const matched = await findExistingRevertPr(callTrusted, REPO, { culpritSha: SHA_A, branch, agentIdentity: LANES });
  assert.equal(matched?.number, 705);
});

test("pushRevertBranch and openRevertPr reject invalid culpritSha or non-canonical branch names before API calls", async (t) => {
  const { dir } = makeRepo(t);
  let called = false;
  const failApi = {
    readBranch: async () => {
      called = true;
      return null;
    },
  };
  await assert.rejects(
    pushRevertBranch({ branch: "main", culpritSha: SHA_A, basePath: dir, message: "revert", gitApi: failApi }),
    /must equal red-main-revert\//,
  );
  await assert.rejects(
    pushRevertBranch({ branch: "red-main-revert/notasha", culpritSha: "notasha", basePath: dir, message: "revert", gitApi: failApi }),
    /40-hex/,
  );
  await assert.rejects(
    openRevertPr({
      call: async () => {
        called = true;
        return [];
      },
      repo: REPO,
      branch: "main",
      culpritSha: SHA_A,
      title: "revert",
      body: "body",
      runUrl: "https://example.test/runs/500",
    }),
    /must equal red-main-revert\//,
  );
  assert.equal(called, false);
});

test("openRevertPr escalates on a closed unmerged revert PR and reuses a merged revert PR", async () => {
  const branch = `red-main-revert/${SHA_A.slice(0, 12)}`;
  const writes = [];
  const closedUnmerged = samplePr({
    number: 710,
    state: "closed",
    merged_at: null,
    head: { ref: branch, sha: SHA_H },
    user: { login: LANES },
  });
  await assert.rejects(
    openRevertPr({
      call: async (method, path) => {
        if (method !== "GET") writes.push({ method, path });
        if (path.includes("/pulls?state=all&head=")) return [closedUnmerged];
        if (path.includes("labels=auto-revert")) return [];
        throw new Error(`unexpected ${method} ${path}`);
      },
      repo: REPO,
      branch,
      culpritSha: SHA_A,
      title: "revert: fix(x): y",
      body: `## Summary\n\n${revertMarker(SHA_A)}`,
      runUrl: "https://example.test/runs/500",
      agentIdentity: LANES,
    }),
    /closed without merging/,
  );
  assert.deepEqual(writes, []);

  const closedMerged = samplePr({
    number: 711,
    state: "closed",
    merged_at: "2026-10-20T11:00:00Z",
    labels: [{ name: "auto-revert" }],
    head: { ref: branch, sha: SHA_H },
    user: { login: LANES },
  });
  const reused = await openRevertPr({
    call: async (method, path) => {
      if (method !== "GET") writes.push({ method, path });
      if (path.includes("/pulls?state=all&head=")) return [closedUnmerged, closedMerged];
      if (path.includes("/issues/101/comments")) return [{ user: { login: LANES }, body: `<!-- red-main-revert-notice culprit=${SHA_A} -->` }];
      if (path.startsWith("/search/issues?q=")) {
        return { items: [sampleIssue({ user: { login: LANES }, body: `<!-- red-main-reinstate culprit=${SHA_A} -->` })] };
      }
      throw new Error(`unexpected ${method} ${path}`);
    },
    repo: REPO,
    branch,
    culpritSha: SHA_A,
    culpritNumber: 101,
    title: "revert: fix(x): y",
    body: `## Summary\n\n${revertMarker(SHA_A)}`,
    runUrl: "https://example.test/runs/500",
    reinstateTitle: "Reinstate #101 after its red-main revert",
    agentIdentity: LANES,
  });
  assert.equal(reused.status, "existing");
  assert.equal(reused.prNumber, 711);
  assert.deepEqual(writes, []);
});

test("escalateRevertFailure posts a structured escalation comment on the log issue", async () => {
  const writes = [];
  const call = async (method, path, body) => {
    writes.push({ method, path, body });
    return { id: 55 };
  };
  await escalateRevertFailure({
    call,
    repo: REPO,
    logNumber: 77,
    culprit: { sha: SHA_A, number: 101 },
    revert: { branch: `red-main-revert/${SHA_A.slice(0, 12)}` },
    run: { id: 500, attempt: 2, url: "https://example.test/runs/500" },
    stage: "publish",
    error: "HTTP 403 forbidden",
  });
  assert.equal(writes.length, 1);
  assert.equal(writes[0].path, `/repos/${REPO}/issues/77/comments`);
  assert.match(writes[0].body.body, new RegExp(`<!-- red-main-revert-failed culprit=${SHA_A} stage=publish -->`));
  assert.match(writes[0].body.body, /HTTP 403 forbidden/);
});

test("formatCliError appends detail once when absent from message and avoids duplicating it", () => {
  const withDupDetail = Object.assign(
    new Error("POST /repos/o/r/pulls failed [status=422 validation failed]"),
    { detail: "status=422 validation failed" },
  );
  assert.equal(
    formatCliError(withDupDetail),
    "::error::POST /repos/o/r/pulls failed [status=422 validation failed]",
  );

  const withSeparateDetail = Object.assign(new Error("POST /repos/o/r/pulls failed"), {
    detail: "status=502\nbad gateway",
  });
  assert.equal(
    formatCliError(withSeparateDetail),
    "::error::POST /repos/o/r/pulls failed [status=502 bad gateway]",
  );

  const withMultilineDupDetail = Object.assign(
    new Error("POST /repos/o/r/pulls failed\nstatus=422\nvalidation failed"),
    { detail: "status=422\nvalidation failed" },
  );
  assert.equal(
    formatCliError(withMultilineDupDetail),
    "::error::POST /repos/o/r/pulls failed status=422 validation failed",
  );

  assert.equal(formatCliError(new Error("line 1\nline 2")), "::error::line 1 line 2");
});
