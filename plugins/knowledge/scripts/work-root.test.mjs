import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, realpathSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { after, before, describe, it } from "node:test";

import { progressKey, sessionRoot, workRoot } from "./work-root.mjs";

const CLI = path.join(import.meta.dirname, "work-root.mjs");
const base = realpathSync(mkdtempSync(path.join(os.tmpdir(), "work-root-test-")));
const gitConfig = path.join(base, "gitconfig");
const inherited = Object.fromEntries(
  Object.entries(process.env).filter(
    ([name]) =>
      !["GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "CLAUDE_PLUGIN_DATA"].includes(name) &&
      !name.startsWith("GIT_CONFIG"),
  ),
);
const env = {
  ...inherited,
  GIT_CONFIG_GLOBAL: gitConfig,
  GIT_CONFIG_NOSYSTEM: "1",
  GIT_CEILING_DIRECTORIES: base,
};

const main = path.join(base, "claude-code-plugins");
const worktree = path.join(base, "api-worktree");
const outside = path.join(base, "loose");
const pluginData = path.join(base, "plugin-data");

function git(cwd, ...args) {
  execFileSync("git", ["-c", "user.name=t", "-c", "user.email=t@example.invalid", "-c", "commit.gpgsign=false", ...args], {
    cwd,
    env,
    stdio: "ignore",
  });
}

function cli(cwd, args, extraEnv = {}) {
  return spawnSync(process.execPath, [CLI, ...args], { cwd, env: { ...env, ...extraEnv }, encoding: "utf8" });
}

function baseHash(projectPath) {
  return execFileSync(
    "bash",
    ["-c", 'printf \'%s\' "$1" | { sha256sum 2>/dev/null || shasum -a 256; } | cut -c1-8', "_", projectPath],
    { encoding: "utf8" },
  ).trim();
}

before(() => {
  writeFileSync(gitConfig, "");
  mkdirSync(path.join(main, "docs", "deep"), { recursive: true });
  mkdirSync(outside);
  git(main, "init", "-q");
  git(main, "commit", "-q", "--allow-empty", "-m", "seed");
  git(main, "worktree", "add", "-q", worktree);
});

after(() => rmSync(base, { recursive: true, force: true }));

describe("work root", () => {
  it("is the main checkout's top-level from any directory inside it", () => {
    const r = cli(path.join(main, "docs", "deep"), []);
    assert.equal(r.status, 0, r.stderr);
    assert.equal(r.stdout, `${main}\n`);
  });

  it("is the linked worktree, not the main checkout, inside a worktree", () => {
    assert.equal(cli(worktree, []).stdout, `${worktree}\n`);
  });

  it("uses <CLAUDE_PLUGIN_DATA>/work outside git when CLAUDE_PLUGIN_DATA is set", () => {
    const r = cli(outside, [], { CLAUDE_PLUGIN_DATA: pluginData });
    assert.equal(r.status, 0, r.stderr);
    assert.equal(r.stdout, `${path.join(pluginData, "work")}\n`);
    assert.equal(sessionRoot(outside, { ...env, CLAUDE_PLUGIN_DATA: pluginData }), path.join(pluginData, "work"));
    assert.equal(
      workRoot({ libraryDir: "corpus/k", cwd: outside, env: { ...env, CLAUDE_PLUGIN_DATA: pluginData } }),
      path.join(pluginData, "work", "corpus", "k"),
    );
  });

  it("refuses cleanly outside git when CLAUDE_PLUGIN_DATA is unset, empty, or placeholder", () => {
    for (const value of [undefined, "", "   ", "${CLAUDE_PLUGIN_DATA}", "<plugin-data>"]) {
      const extraEnv = value === undefined ? {} : { CLAUDE_PLUGIN_DATA: value };
      const r = cli(outside, [], extraEnv);
      assert.equal(r.status, 1, String(value));
      assert.equal(r.stdout, "", String(value));
      assert.match(r.stderr, /outside a git repository.*CLAUDE_PLUGIN_DATA/, String(value));
      assert.throws(
        () => sessionRoot(outside, { ...env, ...extraEnv }),
        /outside a git repository.*CLAUDE_PLUGIN_DATA/,
        String(value),
      );
    }
  });

  it("accepts an explicit absolute --library-dir outside git without CLAUDE_PLUGIN_DATA", () => {
    const r = cli(outside, ["--library-dir", pluginData]);
    assert.equal(r.status, 0, r.stderr);
    assert.equal(r.stdout, `${pluginData}\n`);
  });

  it("treats empty, '.', and an unsubstituted user_config token as the default", () => {
    for (const value of ["", ".", "${user_config.library_dir}"]) {
      assert.equal(cli(worktree, ["--library-dir", value]).stdout, `${worktree}\n`, value);
    }
  });

  it("joins a relative library_dir to the top-level, not the working directory", () => {
    assert.equal(cli(path.join(main, "docs"), ["--library-dir", "corpus/k"]).stdout, `${path.join(main, "corpus", "k")}\n`);
  });

  it("uses an absolute library_dir as given", () => {
    assert.equal(cli(main, ["--library-dir", outside]).stdout, `${outside}\n`);
  });

  it("expands ${NAME} and %NAME% references", () => {
    assert.equal(cli(main, ["--library-dir", "${KC_DIR}/v"], { KC_DIR: outside }).stdout, `${path.join(outside, "v")}\n`);
    assert.equal(cli(main, ["--library-dir", "%KC_DIR%"], { KC_DIR: outside }).stdout, `${outside}\n`);
  });

  it("fails loud on an unset variable and prints no root", () => {
    const r = cli(main, ["--library-dir", "${KC_UNSET_DIR}"], { KC_UNSET_DIR: "" });
    assert.equal(r.status, 1);
    assert.equal(r.stdout, "");
    assert.match(r.stderr, /KC_UNSET_DIR.*unset or empty/);
  });

  const posixOnly = { skip: process.platform === "win32" };

  it("expands a leading ~ to the home directory", posixOnly, () => {
    assert.equal(workRoot({ libraryDir: "~/corpus", cwd: main, homedir: "/srv/home" }), "/srv/home/corpus");
  });

  it("rejects unknown flags and --progress-key with --library-dir", () => {
    assert.equal(cli(main, ["--nope"]).status, 2);
    assert.equal(cli(main, ["--library-dir"]).status, 2);
    assert.equal(cli(main, ["--progress-key", "--library-dir", "x"]).status, 2);
  });
});

describe("user_config tokens and the git environment", () => {
  const broken = path.join(base, "broken-git");

  before(() => {
    mkdirSync(path.join(broken, "nested"), { recursive: true });
    writeFileSync(path.join(broken, ".git"), "gitdir: missing\n");
  });

  it("falls back for a value that is exactly one unsubstituted user_config token", () => {
    assert.equal(cli(main, ["--library-dir", "${user_config.other_key}"]).stdout, `${main}\n`);
  });

  it("fails loud on an unsubstituted user_config token inside a larger value and prints no root", () => {
    for (const value of ["${user_config.library_dir}/sub", "corpus/${user_config.library_dir}"]) {
      const r = cli(main, ["--library-dir", value]);
      assert.equal(r.status, 1, value);
      assert.equal(r.stdout, "", value);
      assert.match(r.stderr, /unsubstituted/, value);
    }
  });

  it("ignores an inherited GIT_DIR and GIT_WORK_TREE that name another checkout", () => {
    const r = cli(outside, [], {
      GIT_DIR: path.join(main, ".git"),
      GIT_WORK_TREE: main,
      CLAUDE_PLUGIN_DATA: pluginData,
    });
    assert.equal(r.status, 0, r.stderr);
    assert.equal(r.stdout, `${path.join(pluginData, "work")}\n`);

    const refused = cli(outside, [], { GIT_DIR: path.join(main, ".git"), GIT_WORK_TREE: main });
    assert.equal(refused.status, 1);
    assert.equal(refused.stdout, "");
    assert.match(refused.stderr, /outside a git repository.*CLAUDE_PLUGIN_DATA/);
  });

  it("fails where a .git exists but git cannot read it, from the directory or below it", () => {
    for (const cwd of [broken, path.join(broken, "nested")]) {
      const r = cli(cwd, []);
      assert.equal(r.status, 1, cwd);
      assert.equal(r.stdout, "", cwd);
      assert.match(r.stderr, /git could not read the repository/, cwd);
    }
  });
});

describe("progress key", () => {
  it("matches the base derivation's hand-computed value for a fixed path", () => {
    assert.equal(progressKey("/srv/work/api"), "api-0b860e31");
  });

  const posixOnly = { skip: process.platform === "win32" };

  it("is byte-identical to the base derivation for the main checkout", posixOnly, () => {
    const r = cli(path.join(main, "docs"), ["--progress-key"]);
    assert.equal(r.status, 0, r.stderr);
    assert.equal(r.stdout, `claude-code-plugins-${baseHash(main)}\n`);
  });

  it("gives a linked worktree its own key", posixOnly, () => {
    const key = cli(worktree, ["--progress-key"]).stdout;
    assert.equal(key, `api-worktree-${baseHash(worktree)}\n`);
    assert.notEqual(key, cli(main, ["--progress-key"]).stdout);
  });

  it("reduces other characters in the basename to single hyphens", () => {
    assert.match(progressKey("/srv/My_Repo.v2"), /^my-repo-v2-[0-9a-f]{8}$/);
  });
});
