import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { copyFileSync, mkdirSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { after, describe, test } from "node:test";
import { fileURLToPath } from "node:url";
import { repoInfo } from "./common.mjs";
import { carrierStateFor, detect, entryVerdict, wiring } from "./detection.mjs";
import { DISPATCHER, dispatcherState, isDispatcher, PRIOR_DISPATCHERS, SENTINEL } from "./dispatcher.mjs";
import { loadPlugin } from "./manifest.mjs";
import { lefthookRemotes, remoteFetched, remoteRef, remoteSnippet } from "./remote.mjs";
import { retiredLeftovers } from "./retirement.mjs";
import { tempDir } from "../test-tmp.mjs";

const here = path.dirname(fileURLToPath(import.meta.url));
const work = tempDir("git-hooks-detection-test-");
after(() => rmSync(work, { recursive: true, force: true }));

const gitEnv = {
  GIT_CONFIG_GLOBAL: path.join(work, "no-global"),
  GIT_CONFIG_NOSYSTEM: "1",
  GIT_CONFIG_COUNT: "2",
  GIT_CONFIG_KEY_0: "maintenance.auto",
  GIT_CONFIG_VALUE_0: "false",
  GIT_CONFIG_KEY_1: "gc.auto",
  GIT_CONFIG_VALUE_1: "0",
};
const baseEnv = { ...process.env, ...gitEnv };
for (const k of ["GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "CLAUDECODE", "AI_AGENT", "HUSKY", "CLAUDE_PLUGIN_DATA"]) {
  delete baseEnv[k];
}
Object.assign(process.env, gitEnv);

let counter = 0;

function git(dir, args) {
  return spawnSync("git", args, { cwd: dir, encoding: "utf8", env: baseEnv });
}

function makeRepo() {
  const dir = path.join(work, `repo${++counter}`);
  mkdirSync(dir);
  git(dir, ["init", "-q", "-b", "main"]);
  git(dir, ["config", "user.name", "t"]);
  git(dir, ["config", "user.email", "t@example.invalid"]);
  return dir;
}

const REMOTE = {
  git_url: "https://example.invalid/demo/checks-repo",
  ref: "main",
  config: "plugins/demo-checks/git-hooks/lefthook-remote.yml",
};

function makePlugin(entries, manifest = {}) {
  const root = path.join(work, `plugin${++counter}`);
  mkdirSync(path.join(root, ".claude-plugin"), { recursive: true });
  mkdirSync(path.join(root, "git-hooks"));
  mkdirSync(path.join(root, "lib", "git-hooks"), { recursive: true });
  writeFileSync(path.join(root, ".claude-plugin", "plugin.json"), JSON.stringify({ name: "demo-checks" }));
  const list = entries ?? [{ name: "word-check", event: "pre-commit", script: "word-check.sh", tools: ["grep"], rewrites: false }];
  writeFileSync(path.join(root, "git-hooks", "entries.json"), JSON.stringify({ ...manifest, entries: list }));
  for (const e of list) {
    writeFileSync(path.join(root, "git-hooks", e.script), "#!/bin/sh\nexit 0\n");
  }
  copyFileSync(path.join(here, "check-lib.sh"), path.join(root, "lib", "git-hooks", "check-lib.sh"));
  return root;
}

describe("detection, dispatcher, and remote (standalone without install.mjs)", () => {
  test("detect identifies plain, lefthook, husky, husky.net, foreign, and conflict repos", () => {
    const plain = makeRepo();
    assert.deepEqual(detect(repoInfo(plain)), { manager: "plain", evidence: [] });

    const lh = makeRepo();
    writeFileSync(path.join(lh, "lefthook.yml"), "pre-commit:\n  jobs: []\n");
    assert.equal(detect(repoInfo(lh)).manager, "lefthook");

    const huskyNet = makeRepo();
    mkdirSync(path.join(huskyNet, ".husky"));
    writeFileSync(path.join(huskyNet, ".husky", "task-runner.json"), '{"tasks":[]}');
    assert.equal(detect(repoInfo(huskyNet)).manager, "husky");
    assert.equal(detect(repoInfo(huskyNet)).variant, "husky.net");

    const conflict = makeRepo();
    writeFileSync(path.join(conflict, "lefthook.yml"), "");
    writeFileSync(path.join(conflict, ".pre-commit-config.yaml"), "repos: []\n");
    assert.equal(detect(repoInfo(conflict)).manager, "conflict");

    const customHooks = makeRepo();
    git(customHooks, ["config", "core.hooksPath", "custom-hooks"]);
    assert.equal(detect(repoInfo(customHooks)).manager, "conflict");
  });

  test("dispatcherState classifies absent, ours, prior, modified, and foreign hooks", () => {
    const dir = path.join(work, `disp-${++counter}`);
    mkdirSync(dir, { recursive: true });
    const f = (name) => path.join(dir, name);

    assert.equal(dispatcherState(f("missing")), "absent");

    writeFileSync(f("ours"), DISPATCHER);
    assert.equal(isDispatcher(DISPATCHER), true);
    assert.equal(dispatcherState(f("ours")), "ours");

    writeFileSync(f("prior"), PRIOR_DISPATCHERS[0]);
    assert.equal(dispatcherState(f("prior")), "prior");

    writeFileSync(f("modified"), `#!/bin/sh\n${SENTINEL}\necho edited\n`);
    assert.equal(dispatcherState(f("modified")), "modified");

    writeFileSync(f("foreign"), "#!/bin/sh\necho custom\n");
    assert.equal(dispatcherState(f("foreign")), "foreign");
  });

  test("lefthookRemotes parses YAML block, YAML flow, JSONC, and TOML", () => {
    const yamlBlock = remoteSnippet(REMOTE);
    assert.deepEqual(lefthookRemotes("lefthook.yml", yamlBlock), [
      { git_url: REMOTE.git_url, ref: "main", configs: [REMOTE.config] },
    ]);

    const yamlFlow = `remotes:\n  - { git_url: "${REMOTE.git_url}", ref: main, configs: ["${REMOTE.config}"] }\n`;
    assert.deepEqual(lefthookRemotes("lefthook.yaml", yamlFlow), [
      { git_url: REMOTE.git_url, ref: "main", configs: [REMOTE.config] },
    ]);

    const jsonc = `{\n  // comment\n  "remotes": [{"git_url": "${REMOTE.git_url}", "ref": "v1", "configs": ["${REMOTE.config}"]}]\n}\n`;
    assert.deepEqual(lefthookRemotes("lefthook.jsonc", jsonc), [
      { git_url: REMOTE.git_url, ref: "v1", configs: [REMOTE.config] },
    ]);

    const toml = `[[remotes]]\ngit_url = "${REMOTE.git_url}"\nref = "v2"\nconfigs = ["${REMOTE.config}"]\n`;
    assert.deepEqual(lefthookRemotes("lefthook.toml", toml), [
      { git_url: REMOTE.git_url, ref: "v2", configs: [REMOTE.config] },
    ]);
  });

  test("entryVerdict resolves remote plugins directly via detection.mjs without importing install.mjs", () => {
    const dir = makeRepo();
    const plugin = loadPlugin(makePlugin(undefined, { remote: REMOTE }));
    const entry = plugin.entries[0];
    const info = repoInfo(dir);

    writeFileSync(path.join(dir, "lefthook.yml"), remoteSnippet({ ...REMOTE, ref: "v0" }));
    assert.equal(remoteRef(info, plugin), "v0");
    assert.deepEqual(entryVerdict(info, plugin, entry, "lefthook"), {
      state: "missing",
      detail: 'lefthook remote ref is "v0", not main; set ref: main',
    });

    writeFileSync(path.join(dir, "lefthook.yml"), remoteSnippet(REMOTE));
    assert.equal(remoteRef(info, plugin), "main");
    assert.equal(remoteFetched(info, plugin), false);
    assert.deepEqual(entryVerdict(info, plugin, entry, "lefthook"), {
      state: "missing",
      detail: "lefthook remote not fetched or hook not installed; run lefthook install",
    });

    writeFileSync(path.join(info.hooksDir, "pre-commit"), "#!/bin/sh\n# generated by lefthook\n");
    const remoteCache = path.join(path.dirname(info.excludeFile), "lefthook-remotes", "checks-repo-main", REMOTE.config);
    mkdirSync(path.dirname(remoteCache), { recursive: true });
    writeFileSync(remoteCache, "pre-commit:\n  jobs: []\n");
    assert.equal(remoteFetched(info, plugin), true);
    assert.deepEqual(entryVerdict(info, plugin, entry, "lefthook"), { state: "ok" });
  });

  test("carrierStateFor + retiredLeftovers work directly without importing install.mjs", () => {
    const dir = makeRepo();
    const root = makePlugin(undefined, {
      remote: REMOTE,
      retiredEntries: [{ name: "old-check", event: "pre-commit", script: "old-check.sh", carriedBy: "word-check" }],
    });
    const plugin = loadPlugin(root);
    const info = repoInfo(dir);

    writeFileSync(path.join(dir, "lefthook.yml"), remoteSnippet(REMOTE));
    writeFileSync(path.join(info.hooksDir, "pre-commit"), "#!/bin/sh\n# generated by lefthook\n");
    const remoteCache = path.join(path.dirname(info.excludeFile), "lefthook-remotes", "checks-repo-main", REMOTE.config);
    mkdirSync(path.dirname(remoteCache), { recursive: true });
    writeFileSync(remoteCache, "pre-commit:\n  jobs: []\n");

    const stubPath = path.join(info.top, ".githooks", "demo-checks", "old-check.sh");
    mkdirSync(path.dirname(stubPath), { recursive: true });
    writeFileSync(stubPath, "#!/bin/sh\n# demo-checks old-check retired\nexit 0\n");

    const found = retiredLeftovers(info, plugin, carrierStateFor(info, plugin));
    assert.equal(found.length, 1);
    assert.equal(found[0].carriedBy, "word-check");
    assert.equal(found[0].carrierState, "ok");
  });

  test("wiring emits paired lefthook group snippet for format+lint and null decision when already wired", () => {
    const dir = makeRepo();
    const root = makePlugin([
      { name: "format", event: "pre-commit", script: "format.sh", tools: ["grep"], rewrites: true },
      { name: "lint", event: "pre-commit", script: "lint.sh", tools: ["grep"], rewrites: false },
    ]);
    const plugin = loadPlugin(root);
    const info = repoInfo(dir);
    writeFileSync(path.join(dir, "lefthook.yml"), "pre-commit:\n  jobs: []\n");

    const fmtWire = wiring(info, plugin, plugin.entries[0], "shared", "lefthook");
    assert.equal(fmtWire.wired, false);
    assert.equal(fmtWire.decision?.kind, "lefthook-config");
    assert.deepEqual(fmtWire.decision?.entries, ["format", "lint"]);
    assert.match(fmtWire.decision?.snippet ?? "", /piped: true/);

    const lintWire = wiring(info, plugin, plugin.entries[1], "shared", "lefthook");
    assert.equal(lintWire.wired, false);
    assert.equal(lintWire.decision, null);

    writeFileSync(path.join(dir, "lefthook.yml"), `${fmtWire.decision.snippet}\n`);
    assert.deepEqual(wiring(info, plugin, plugin.entries[0], "shared", "lefthook"), { wired: true, decision: null });
    assert.deepEqual(wiring(info, plugin, plugin.entries[1], "shared", "lefthook"), { wired: true, decision: null });
  });
});
