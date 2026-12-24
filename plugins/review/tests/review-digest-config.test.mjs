import { strict as assert } from "node:assert";
import { execFileSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { after, describe, test } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const PLUGIN = join(dirname(fileURLToPath(import.meta.url)), "..");
const { CONFIG_PATHS, resolveDigestConfig } = await import(
  pathToFileURL(join(PLUGIN, "lib/review-digest.mjs")).href
);

const scratch = mkdtempSync(join(tmpdir(), "review-digest-config-"));
after(() => rmSync(scratch, { recursive: true, force: true }));

function cleanGitEnv() {
  const env = { ...process.env, GIT_CONFIG_GLOBAL: "/dev/null", GIT_CONFIG_NOSYSTEM: "1" };
  for (const key of ["GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR"]) {
    delete env[key];
  }
  return env;
}

function withProjectDir(dir, fn) {
  const prev = process.env.CLAUDE_PROJECT_DIR;
  process.env.CLAUDE_PROJECT_DIR = dir;
  try {
    return fn();
  } finally {
    if (prev === undefined) delete process.env.CLAUDE_PROJECT_DIR;
    else process.env.CLAUDE_PROJECT_DIR = prev;
  }
}

function makeRepo(name) {
  const repo = join(scratch, name);
  mkdirSync(repo, { recursive: true });
  const env = cleanGitEnv();
  const git = (...args) =>
    execFileSync(
      "git",
      [
        "-C",
        repo,
        "-c",
        "user.name=t",
        "-c",
        "user.email=t@example.invalid",
        "-c",
        "commit.gpgsign=false",
        ...args,
      ],
      { encoding: "utf8", env },
    ).trim();
  git("init", "-q", "-b", "main");
  writeFileSync(join(repo, ".gitignore"), "docs/conventions/*.local.yaml\nconfig/*.local.yaml\n");
  git("add", ".gitignore");
  git("commit", "-q", "-m", "init");
  return { repo, git };
}

describe("review-digest config/ dual-read", () => {
  test("CONFIG_PATHS protects both config/ and docs/conventions/ digest and rendered-views paths", () => {
    for (const rel of [
      "config/review-digest.yaml",
      "config/review-digest.local.yaml",
      "config/rendered-views.yaml",
      "config/rendered-views.local.yaml",
      "docs/conventions/review-digest.yaml",
      "docs/conventions/review-digest.local.yaml",
    ]) {
      assert.ok(CONFIG_PATHS.includes(rel), `expected ${rel} in CONFIG_PATHS`);
    }
  });

  test("config/review-digest.yaml and config/review-digest.local.yaml take precedence over docs/conventions/", () => {
    const { repo, git } = makeRepo("both");
    mkdirSync(join(repo, "docs/conventions"), { recursive: true });
    mkdirSync(join(repo, "config"), { recursive: true });
    writeFileSync(
      join(repo, "docs/conventions/review-digest.yaml"),
      'max_files: 2\ndigest_policy: "off"\n',
    );
    writeFileSync(join(repo, "config/review-digest.yaml"), 'max_files: 7\ndigest_policy: "off"\n');
    git("add", "docs/conventions/review-digest.yaml", "config/review-digest.yaml");
    git("commit", "-q", "-m", "both team configs");
    const baseOid = git("rev-parse", "HEAD");

    const fromTeam = withProjectDir(repo, () => resolveDigestConfig(baseOid));
    assert.equal(fromTeam.config.max_files.value, 7);
    assert.equal(fromTeam.config.max_files.source, `team ${baseOid}:config/review-digest.yaml`);

    writeFileSync(join(repo, "config/review-digest.local.yaml"), 'digest_policy: "offer"\n');
    const fromLocal = withProjectDir(repo, () => resolveDigestConfig(baseOid));
    assert.equal(fromLocal.config.digest_policy.value, "offer");
    assert.match(fromLocal.config.digest_policy.source, /config\/review-digest\.local\.yaml$/);
    assert.deepEqual(fromLocal.warnings, []);
  });

  test("falls back to docs/conventions/review-digest.yaml when config/ is absent", () => {
    const { repo, git } = makeRepo("legacy");
    mkdirSync(join(repo, "docs/conventions"), { recursive: true });
    writeFileSync(
      join(repo, "docs/conventions/review-digest.yaml"),
      'max_files: 3\ndigest_policy: "offer"\n',
    );
    git("add", "docs/conventions/review-digest.yaml");
    git("commit", "-q", "-m", "legacy team config");
    const baseOid = git("rev-parse", "HEAD");

    const resolved = withProjectDir(repo, () => resolveDigestConfig(baseOid));
    assert.equal(resolved.config.max_files.value, 3);
    assert.equal(
      resolved.config.max_files.source,
      `team ${baseOid}:docs/conventions/review-digest.yaml`,
    );
  });

  test("falls back to untracked docs/conventions/ personal override when config/ personal override is tracked", () => {
    const { repo, git } = makeRepo("tracked-local");
    mkdirSync(join(repo, "docs/conventions"), { recursive: true });
    mkdirSync(join(repo, "config"), { recursive: true });
    writeFileSync(join(repo, "config/review-digest.yaml"), 'max_files: 6\ndigest_policy: "off"\n');
    writeFileSync(join(repo, "config/review-digest.local.yaml"), 'digest_policy: "off"\n');
    git("add", "-f", "config/review-digest.yaml", "config/review-digest.local.yaml");
    git("commit", "-q", "-m", "tracked config local");
    const baseOid = git("rev-parse", "HEAD");
    writeFileSync(join(repo, "docs/conventions/review-digest.local.yaml"), 'digest_policy: "offer"\n');

    const resolved = withProjectDir(repo, () => resolveDigestConfig(baseOid));
    assert.equal(resolved.config.digest_policy.value, "offer");
    assert.match(resolved.config.digest_policy.source, /docs\/conventions\/review-digest\.local\.yaml$/);
  });
});
