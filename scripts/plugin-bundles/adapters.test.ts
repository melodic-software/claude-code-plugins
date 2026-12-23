// test-scope: scripts/plugin-bundles/adapters.ts scripts/plugin-bundles/ports.ts
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import process from "node:process";
import { describe, it } from "node:test";

import { createNodeFsPort, createNodeGitPort } from "./adapters.ts";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

function isolatedGitEnv(): NodeJS.ProcessEnv {
  const env: NodeJS.ProcessEnv = { ...process.env };
  for (const key of [
    "GIT_DIR",
    "GIT_WORK_TREE",
    "GIT_INDEX_FILE",
    "GIT_COMMON_DIR",
    "GIT_PREFIX",
    "GIT_OBJECT_DIRECTORY",
    "GIT_CONFIG",
  ]) {
    delete env[key];
  }
  env.GIT_CONFIG_GLOBAL = "/dev/null";
  env.GIT_CONFIG_NOSYSTEM = "1";
  return env;
}

function initTempGitRepo(): string {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "plugin-bundles-adapters-"));
  const env = isolatedGitEnv();
  execFileSync("git", ["init", "-q"], { cwd: dir, env });
  execFileSync("git", ["config", "user.name", "Test"], { cwd: dir, env });
  execFileSync("git", ["config", "user.email", "test@example.com"], { cwd: dir, env });
  execFileSync("git", ["config", "commit.gpgsign", "false"], { cwd: dir, env });
  fs.mkdirSync(path.join(dir, "plugins", "alpha"), { recursive: true });
  fs.writeFileSync(path.join(dir, ".gitignore"), ".env\n");
  fs.writeFileSync(path.join(dir, "plugins", "alpha", "keep.txt"), "tracked\n");
  fs.writeFileSync(path.join(dir, "plugins", "alpha", ".env"), "SECRET=1\n");
  execFileSync("git", ["add", ".gitignore", "plugins/alpha/keep.txt"], { cwd: dir, env });
  execFileSync("git", ["commit", "-q", "-m", "init"], { cwd: dir, env });
  return dir;
}

describe("createNodeFsPort", () => {
  it("rejects symlinked output ancestors that point outside the repository root", () => {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), "plugin-bundles-root-"));
    const external = fs.mkdtempSync(path.join(os.tmpdir(), "plugin-bundles-ext-"));
    try {
      fs.symlinkSync(external, path.join(root, ".dist"));
      const port = createNodeFsPort(root);
      assert.throws(() => port.removeDir(".dist/plugins/alpha"), /symbolic link segment/u);
      assert.throws(() => port.mkdir(".dist/plugins/alpha"), /symbolic link segment/u);
      assert.throws(
        () => port.writeFile(".dist/plugins/alpha/a.txt", new TextEncoder().encode("hi")),
        /symbolic link segment/u,
      );
    } finally {
      fs.rmSync(root, { recursive: true, force: true });
      fs.rmSync(external, { recursive: true, force: true });
    }
  });
});

describe("createNodeGitPort", () => {
  it("lists tracked files excluding ignored files, reads tree/blobs at HEAD, and throws on missing refs in listTreeAtRef", () => {
    const repo = initTempGitRepo();
    const nonRepo = fs.mkdtempSync(path.join(os.tmpdir(), "plugin-bundles-nongit-"));
    try {
      const gitPort = createNodeGitPort(repo);
      assert.equal(gitPort.isGitRepo(), true);
      assert.equal(createNodeGitPort(nonRepo).isGitRepo(), false);

      assert.deepEqual(gitPort.listTrackedFiles("plugins/alpha"), ["plugins/alpha/keep.txt"]);
      assert.equal(gitPort.refExists("HEAD"), true);
      assert.equal(gitPort.refExists("refs/heads/does-not-exist"), false);
      assert.match(gitPort.revParse("HEAD") ?? "", /^[0-9a-f]{40}$/u);
      assert.equal(gitPort.revParse("refs/heads/does-not-exist"), null);

      const tree = gitPort.listTreeAtRef("HEAD", "plugins/alpha");
      assert.equal(tree.length, 1);
      assert.equal(tree[0]?.relPath, "plugins/alpha/keep.txt");

      const blob = gitPort.readBlobAtRef("HEAD", "plugins/alpha/keep.txt");
      assert.equal(new TextDecoder().decode(blob ?? new Uint8Array()), "tracked\n");
      assert.equal(gitPort.readBlobAtRef("HEAD", "plugins/alpha/missing.txt"), null);

      const batch = gitPort.readBlobsByOid?.([tree[0]?.oid ?? "", "0".repeat(40)]);
      assert.equal(batch?.size, 1);
      assert.equal(
        new TextDecoder().decode(batch?.get(tree[0]?.oid ?? "") ?? new Uint8Array()),
        "tracked\n",
      );

      assert.throws(
        () => gitPort.listTreeAtRef("refs/heads/does-not-exist", "plugins"),
        /git ls-tree failed/u,
      );
    } finally {
      fs.rmSync(repo, { recursive: true, force: true });
      fs.rmSync(nonRepo, { recursive: true, force: true });
    }
  });
});
