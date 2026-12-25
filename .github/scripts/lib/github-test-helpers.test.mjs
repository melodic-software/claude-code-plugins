// test-scope: .github/scripts/lib/github-test-helpers.mjs
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdirSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";

import { resolveCiDepsPackageJson, tempDir } from "./github-test-helpers.mjs";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

function git(cwd, args) {
  return execFileSync("git", args, {
    cwd,
    encoding: "utf8",
    env: {
      ...process.env,
      GIT_CONFIG_GLOBAL: process.env.GIT_CONFIG_GLOBAL,
      GIT_CONFIG_NOSYSTEM: "1",
      GIT_AUTHOR_NAME: "Test",
      GIT_AUTHOR_EMAIL: "test@example.com",
      GIT_COMMITTER_NAME: "Test",
      GIT_COMMITTER_EMAIL: "test@example.com",
    },
  });
}

test("resolveCiDepsPackageJson falls back to main checkout scripts/ci-deps/node_modules from a linked worktree", () => {
  const root = tempDir("ci-deps-fallback-");
  const mainRepo = path.join(root, "main");
  const linked = path.join(root, "linked");
  mkdirSync(path.join(mainRepo, "scripts", "ci-deps", "node_modules", "yaml"), {
    recursive: true,
  });
  writeFileSync(
    path.join(mainRepo, "scripts", "ci-deps", "package.json"),
    '{"name":"ci-deps","private":true}\n',
    "utf8",
  );
  git(mainRepo, ["init", "-q", "-b", "main"]);
  git(mainRepo, ["add", "scripts/ci-deps/package.json"]);
  git(mainRepo, ["commit", "-q", "-m", "chore: seed"]);
  git(mainRepo, ["worktree", "add", "-q", "-b", "feat/linked", linked, "HEAD"]);

  try {
    const resolved = resolveCiDepsPackageJson(linked);
    assert.equal(resolved, path.join(mainRepo, "scripts", "ci-deps", "package.json"));

    mkdirSync(path.join(linked, "scripts", "ci-deps", "node_modules"), { recursive: true });
    const localResolved = resolveCiDepsPackageJson(linked);
    assert.equal(localResolved, path.join(linked, "scripts", "ci-deps", "package.json"));
  } finally {
    git(mainRepo, ["worktree", "remove", "--force", linked]);
    rmSync(root, { recursive: true, force: true });
  }
});
