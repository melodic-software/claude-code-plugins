// test-scope: .github/capabilities/plugin-release/dist-git-adapter.ts .github/capabilities/plugin-release/dist-publisher.ts
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import process from "node:process";
import { describe, it } from "node:test";

import {
  buildTransientAuthEnv,
  createDistGitPublishPort,
  fetchDistCommit,
  redactSecret,
} from "./dist-git-adapter.ts";
import {
  buildAppendOnlyPushArgs,
  DEFAULT_DIST_AUTHOR_EMAIL,
  DEFAULT_DIST_AUTHOR_NAME,
  publishDistRelease,
} from "./dist-publisher.ts";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const isolatedGitEnv = (): NodeJS.ProcessEnv => {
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
};

const setupBareAndWorkRepo = (): {
  readonly bare: string;
  readonly work: string;
  readonly env: NodeJS.ProcessEnv;
} => {
  const env = isolatedGitEnv();
  const root = fs.mkdtempSync(path.join(os.tmpdir(), "dist-git-adapter-"));
  const bare = path.join(root, "origin.git");
  const work = path.join(root, "work");
  execFileSync("git", ["init", "-q", "--bare", "-b", "main", bare], { env });
  execFileSync("git", ["clone", "-q", bare, work], { env });
  execFileSync("git", ["config", "user.name", "Test"], { cwd: work, env });
  execFileSync("git", ["config", "user.email", "test@example.com"], { cwd: work, env });
  execFileSync("git", ["config", "commit.gpgsign", "false"], { cwd: work, env });
  fs.writeFileSync(path.join(work, "README.md"), "main branch\n");
  execFileSync("git", ["add", "README.md"], { cwd: work, env });
  execFileSync("git", ["commit", "-q", "-m", "initial"], { cwd: work, env });
  execFileSync("git", ["push", "-q", "origin", "HEAD:refs/heads/main"], { cwd: work, env });
  return { bare, work, env };
};

describe("buildTransientAuthEnv and redactSecret", () => {
  it("injects transient git extraheader via GIT_CONFIG_COUNT without mutating .git/config and redacts secrets", () => {
    const token = "ghs_test_secret_token_value";
    const env = buildTransientAuthEnv({}, token);
    assert.equal(env.GIT_TERMINAL_PROMPT, "0");
    assert.equal(env.GIT_CONFIG_COUNT, "1");
    assert.equal(env.GIT_CONFIG_KEY_0, "http.https://github.com/.extraheader");
    assert.match(env.GIT_CONFIG_VALUE_0 ?? "", /^AUTHORIZATION: basic /u);

    const encoded = Buffer.from(`x-access-token:${token}`, "utf8").toString("base64");
    const redacted = redactSecret(`fatal: failed with ${token} and ${encoded}`, token);
    assert.equal(redacted.includes(token), false);
    assert.equal(redacted.includes(encoded), false);
  });
});

describe("createDistGitPublishPort", () => {
  it("bootstraps refs/heads/dist, appends a second commit, preserves exec bits, leaves main untouched, and refuses non-fast-forward", () => {
    const { bare, work, env } = setupBareAndWorkRepo();
    const rootDir = path.dirname(bare);
    try {
      const distAlpha = path.join(work, ".dist", "plugins", "alpha");
      fs.mkdirSync(path.join(distAlpha, ".claude-plugin"), { recursive: true });
      fs.mkdirSync(path.join(distAlpha, "hooks"), { recursive: true });
      fs.writeFileSync(
        path.join(distAlpha, ".claude-plugin", "plugin.json"),
        '{\n  "name": "alpha",\n  "version": "1.0.0"\n}\n',
      );
      fs.writeFileSync(
        path.join(distAlpha, "CHANGELOG.md"),
        "# Changelog\n\n## [1.0.0] - 2026-12-01\n\n- Initial.\n",
      );
      const hookPath = path.join(distAlpha, "hooks", "run.sh");
      fs.writeFileSync(hookPath, "#!/usr/bin/env bash\necho ok\n");
      fs.chmodSync(hookPath, 0o755);

      const mainHeadBefore = execFileSync("git", ["rev-parse", "HEAD"], {
        cwd: work,
        env,
        encoding: "utf8",
      }).trim();

      const port = createDistGitPublishPort({ repoRoot: work, env });
      assert.equal(port.getRemoteRefSha("origin", "dist"), null);

      const first = publishDistRelease(port, {
        distDir: ".dist",
        date: "2026-12-23",
        allowBootstrap: true,
        releases: [],
      });
      assert.equal(first.priorDistSha, null);
      assert.equal(port.getRemoteRefSha("origin", "dist"), first.distSha);

      const authorLine = execFileSync("git", ["show", "-s", "--format=%an <%ae>", first.distSha], {
        cwd: bare,
        env,
        encoding: "utf8",
      }).trim();
      assert.equal(authorLine, `${DEFAULT_DIST_AUTHOR_NAME} <${DEFAULT_DIST_AUTHOR_EMAIL}>`);

      const hookTreeEntry = execFileSync(
        "git",
        ["ls-tree", first.distSha, "plugins/alpha/hooks/run.sh"],
        { cwd: bare, env, encoding: "utf8" },
      ).trim();
      assert.match(hookTreeEntry, /^100755 blob /u);

      const second = publishDistRelease(port, {
        distDir: ".dist",
        date: "2026-12-23",
        releases: [
          {
            plugin: "alpha",
            oldVersion: "1.0.0",
            newVersion: "1.0.1",
            changelogBody: "### Changed\n\n- Auto-patch.",
          },
        ],
      });
      assert.equal(second.priorDistSha, first.distSha);
      assert.notEqual(second.distSha, first.distSha);

      const count = execFileSync("git", ["rev-list", "--count", "refs/heads/dist"], {
        cwd: bare,
        env,
        encoding: "utf8",
      }).trim();
      assert.equal(count, "2");

      const parentOfSecond = execFileSync("git", ["rev-parse", `${second.distSha}^`], {
        cwd: bare,
        env,
        encoding: "utf8",
      }).trim();
      assert.equal(parentOfSecond, first.distSha);

      const mainHeadAfter = execFileSync("git", ["rev-parse", "HEAD"], {
        cwd: work,
        env,
        encoding: "utf8",
      }).trim();
      assert.equal(mainHeadAfter, mainHeadBefore);

      const divergingSha = port.commitDistTree({
        sourceDir: ".dist",
        branch: "dist",
        parentSha: first.distSha,
        message: "diverging",
        authorName: DEFAULT_DIST_AUTHOR_NAME,
        authorEmail: DEFAULT_DIST_AUTHOR_EMAIL,
      });
      assert.throws(
        () =>
          port.pushFastForward({
            remote: "origin",
            branch: "dist",
            commitSha: divergingSha,
            expectedRemoteSha: first.distSha,
            pushArgs: buildAppendOnlyPushArgs("origin", divergingSha),
          }),
        /Append-only git push to dist failed/u,
      );

      fetchDistCommit({ repoRoot: work, env }, "origin", first.distSha, second.distSha);
      assert.throws(
        () => fetchDistCommit({ repoRoot: work, env }, "origin", mainHeadBefore, second.distSha),
        /not an ancestor of dist tip/u,
      );

      const outsideTarget = path.join(rootDir, "outside-dangling.txt");
      fs.symlinkSync(outsideTarget, path.join(work, "dangling-link"));
      assert.throws(
        () => port.writeTextFile("dangling-link", "blocked"),
        /Refusing symlink segment/u,
      );
      assert.equal(fs.existsSync(outsideTarget), false);
    } finally {
      fs.rmSync(rootDir, { recursive: true, force: true });
    }
  });
});
