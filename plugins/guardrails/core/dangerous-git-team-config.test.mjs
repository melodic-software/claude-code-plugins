// test-scope: plugins/guardrails/core/git-probes.mjs plugins/guardrails/core/dangerous-git-rules.mjs
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { after, describe, test } from "node:test";
import { evaluateDangerousGitCommand } from "./dangerous-git-policy.mjs";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const scratch = mkdtempSync(path.join(tmpdir(), "dg-team-config-"));
after(() => rmSync(scratch, { recursive: true, force: true }));

function cleanGitEnv() {
  const env = { ...process.env, GIT_CONFIG_GLOBAL: "/dev/null", GIT_CONFIG_NOSYSTEM: "1" };
  for (const key of ["GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR"]) {
    delete env[key];
  }
  return env;
}

function makeTeamRepo(name, files) {
  const dir = path.join(scratch, name);
  const env = cleanGitEnv();
  mkdirSync(dir, { recursive: true });
  execFileSync("git", ["init", "-q", "-b", "main", dir], { env });
  for (const [rel, body] of Object.entries(files)) {
    const full = path.join(dir, rel);
    mkdirSync(path.dirname(full), { recursive: true });
    writeFileSync(full, body);
  }
  execFileSync("git", ["-C", dir, "add", ...Object.keys(files)], { env });
  execFileSync(
    "git",
    [
      "-C",
      dir,
      "-c",
      "user.name=t",
      "-c",
      "user.email=t@example.invalid",
      "-c",
      "commit.gpgsign=false",
      "commit",
      "-q",
      "-m",
      "team",
    ],
    { env },
  );
  execFileSync("git", ["-C", dir, "update-ref", "refs/remotes/origin/main", "HEAD"], { env });
  execFileSync(
    "git",
    ["-C", dir, "symbolic-ref", "refs/remotes/origin/HEAD", "refs/remotes/origin/main"],
    { env },
  );
  return dir;
}

describe("guardrails team config/ dual-read", () => {
  test("honors config/guardrails.yaml unpinned_lease: block ahead of docs/conventions/", () => {
    const dir = makeTeamRepo("cfg-block", {
      "config/guardrails.yaml": "unpinned_lease: block\n",
      "docs/conventions/guardrails.yaml": "unpinned_lease: allow\n",
    });
    const res = evaluateDangerousGitCommand({
      command: "git push --force-with-lease --force-if-includes origin main",
      cwd: dir,
    });
    assert.equal(res.decision, "deny");
    assert.match(res.reason, /config\/guardrails\.yaml/);
  });

  test("partial config/guardrails.yaml does not drop docs/conventions/guardrails.yaml unpinned_lease: block", () => {
    const dir = makeTeamRepo("partial-cfg", {
      "config/guardrails.yaml": "fix_request_post: allow\n",
      "docs/conventions/guardrails.yaml": "unpinned_lease: block\n",
    });
    const res = evaluateDangerousGitCommand({
      command: "git push --force-with-lease --force-if-includes origin main",
      cwd: dir,
    });
    assert.equal(res.decision, "deny");
    assert.match(res.reason, /docs\/conventions\/guardrails\.yaml/);
  });
});
