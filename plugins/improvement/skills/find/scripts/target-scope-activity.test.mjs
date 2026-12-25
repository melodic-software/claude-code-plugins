import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import {
  measureRepoActivity,
  parseArgs,
  rankRepositories,
  UsageError,
} from "./target-scope-activity.mjs";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";
for (const name of [
  "GIT_DIR",
  "GIT_WORK_TREE",
  "GIT_COMMON_DIR",
  "GIT_INDEX_FILE",
  "GIT_OBJECT_DIRECTORY",
]) {
  delete process.env[name];
}

function findPluginRoot(startDir) {
  let cur = startDir;
  while (cur !== dirname(cur)) {
    if (existsSync(join(cur, ".claude-plugin", "plugin.json"))) return cur;
    cur = dirname(cur);
  }
  throw new Error(`Could not locate plugin root above ${startDir}`);
}

const TARGET_SCOPE_DOC = join(
  findPluginRoot(fileURLToPath(new URL(".", import.meta.url))),
  "reference/target-scope.md",
);

function git(cwd, args, extraEnv = {}) {
  const res = spawnSync(
    "git",
    [
      "-C",
      cwd,
      "-c",
      "user.name=t",
      "-c",
      "user.email=t@example.invalid",
      "-c",
      "commit.gpgsign=false",
      ...args,
    ],
    {
      encoding: "utf8",
      env: { ...process.env, GIT_CONFIG_NOSYSTEM: "1", ...extraEnv },
    },
  );
  assert.equal(res.status, 0, `git ${args.join(" ")} failed: ${res.stderr}`);
  return res.stdout.trim();
}

function makeRepoWithCommits(baseDir, name, commits, { shallow = false } = {}) {
  const work = join(baseDir, `${name}-work`);
  mkdirSync(work, { recursive: true });
  git(work, ["init", "-b", "main"]);
  for (let i = 0; i < commits.length; i += 1) {
    const c = commits[i];
    const dates = { GIT_AUTHOR_DATE: c.date, GIT_COMMITTER_DATE: c.date };
    if (c.merge) {
      git(work, ["checkout", "-b", `side-${i}`]);
      writeFileSync(join(work, `side-${i}.txt`), `side ${i}\n`);
      git(work, ["add", "."]);
      git(work, ["commit", "-m", `side ${i}`], dates);
      git(work, ["checkout", "main"]);
      git(work, ["merge", "--no-ff", `side-${i}`, "-m", `merge ${i}`], dates);
      continue;
    }
    writeFileSync(join(work, `f-${i}.txt`), `v ${i}\n`);
    git(work, ["add", "."]);
    git(work, ["commit", "-m", `commit ${i}`], dates);
  }

  const cloneDir = join(baseDir, name);
  const cloneArgs = shallow
    ? ["clone", "--depth", "1", `file://${work}`, cloneDir]
    : ["clone", `file://${work}`, cloneDir];
  const res = spawnSync("git", cloneArgs, { encoding: "utf8" });
  assert.equal(res.status, 0, `clone failed: ${res.stderr}`);
  return cloneDir;
}

test("ranks repos by 30-day non-merge commits on origin/HEAD, excludes old commits and merges, and supports --top-active", () => {
  const dir = mkdtempSync(join(tmpdir(), "target-scope-activity-"));
  try {
    const recent = new Date(Date.now() - 2 * 24 * 3600 * 1000).toISOString();
    const old = new Date(Date.now() - 90 * 24 * 3600 * 1000).toISOString();

    const low = makeRepoWithCommits(dir, "low", [{ date: old }, { date: recent }]);
    const high = makeRepoWithCommits(dir, "high", [
      { date: recent },
      { date: recent },
      { date: recent },
      { date: recent, merge: true },
    ]);
    const mid = makeRepoWithCommits(dir, "mid", [{ date: recent }, { date: recent }]);

    const preserved = rankRepositories([low, high, mid]);
    assert.deepEqual(
      preserved.ordered.map((r) => r.repo),
      [low, high, mid],
      "without --sort-by activity or --top-active, input order is preserved",
    );

    const sorted = rankRepositories([low, high, mid], { sortBy: "activity" });
    assert.equal(sorted.since, "30 days ago");
    assert.deepEqual(
      sorted.ordered.map((r) => [r.repo, r.commits_in_window]),
      [
        [high, 4],
        [mid, 2],
        [low, 1],
      ],
    );
    assert.deepEqual(sorted.gaps, []);

    const customWindow = rankRepositories([low, high], { sortBy: "activity", since: "7 days ago" });
    assert.equal(customWindow.since, "7 days ago");
    assert.deepEqual(
      customWindow.ordered.map((r) => [r.repo, r.commits_in_window]),
      [
        [high, 4],
        [low, 1],
      ],
    );

    const truncated = rankRepositories([low, high, mid], { topActive: 2 });
    assert.deepEqual(
      truncated.ordered.map((r) => r.repo),
      [high, mid],
    );
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("shallow clone and unreadable origin/HEAD fall back cleanly after ranked repos with explicit gaps", () => {
  const dir = mkdtempSync(join(tmpdir(), "target-scope-shallow-"));
  try {
    const recent = new Date(Date.now() - 24 * 3600 * 1000).toISOString();
    const shallowRepo = makeRepoWithCommits(
      dir,
      "shallow-first",
      [{ date: recent }, { date: recent }],
      { shallow: true },
    );
    const fullRepo = makeRepoWithCommits(dir, "full-second", [{ date: recent }]);
    const bareDir = join(dir, "not-a-repo");
    mkdirSync(bareDir);
    const missingDir = join(dir, "does-not-exist");

    const res = rankRepositories([shallowRepo, bareDir, missingDir, fullRepo], {
      sortBy: "activity",
    });
    assert.deepEqual(
      res.ordered.map((r) => r.repo),
      [fullRepo, shallowRepo, bareDir, missingDir],
      "ranked repo leads; unranked fallbacks keep input order after ranked repos",
    );
    assert.equal(res.ordered[0].ranked, true);
    assert.equal(res.ordered[1].ranked, false);
    assert.equal(res.ordered[2].ranked, false);
    assert.equal(res.ordered[3].ranked, false);
    assert.deepEqual(
      res.gaps.map((g) => g.code),
      ["history-shallow", "origin-head-unreadable", "repo-path-missing"],
    );
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("parseArgs and measureRepoActivity validate --top-active, --sort-by, and --ref", () => {
  assert.throws(() => parseArgs(["--top-active", "0"]), UsageError);
  assert.throws(() => parseArgs(["--top-active", "-3"]), UsageError);
  assert.throws(() => parseArgs(["--top-active", "abc"]), UsageError);
  assert.throws(() => parseArgs(["--sort-by", "name"]), UsageError);
  assert.throws(() => parseArgs(["--ref", "--output=/tmp/evil"]), UsageError);
  assert.throws(() => parseArgs(["--ref", "-n"]), UsageError);
  assert.throws(() => measureRepoActivity("/tmp", { ref: "--output=/tmp/evil" }), UsageError);

  const ok = parseArgs(["--repo", "/tmp/a", "--top-active", "5", "--ref", "origin/main", "--json"]);
  assert.equal(ok.topActive, 5);
  assert.equal(ok.sortBy, "activity");
  assert.equal(ok.ref, "origin/main");
  assert.equal(ok.json, true);
});

test("synced target-scope reference documents --top-active, --sort-by activity, and fallback gap codes", () => {
  const doc = readFileSync(TARGET_SCOPE_DOC, "utf8");
  assert.match(doc, /--top-active <N>/);
  assert.match(doc, /--sort-by activity/);
  assert.match(doc, /--is-shallow-repository/);
  assert.match(doc, /--no-merges/);
  assert.match(doc, /repo-path-missing/);
});

test("the script runs when it is started through a symlink", {
  skip: process.platform === "win32",
}, () => {
  const dir = mkdtempSync(join(tmpdir(), "target-scope-link-"));
  try {
    const link = join(dir, "link.mjs");
    symlinkSync(fileURLToPath(new URL("./target-scope-activity.mjs", import.meta.url)), link);
    const res = spawnSync(process.execPath, [link, "--help"], { encoding: "utf8" });
    assert.match(res.stdout, /^usage: target-scope-activity\.mjs/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
