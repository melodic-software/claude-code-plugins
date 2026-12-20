import assert from "node:assert/strict";
import { chmodSync, existsSync, mkdirSync, readFileSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { describe, test } from "node:test";
import { MACHINE_HOOK_WRAPPER, main } from "./install.mjs";
import {
  baseEnv,
  commit,
  git,
  here,
  nextId,
  plugin,
  repo,
  SKIP_NO_LEFTHOOK,
  SKIP_NON_POSIX,
  stageBad,
  work,
} from "./test-helpers.mjs";

function isolatedMachineEnv(extraEnv = {}) {
  const id = nextId();
  const globalCfg = path.join(work, `machine-global-${id}.gitconfig`);
  const xdg = path.join(work, `machine-xdg-${id}`);
  mkdirSync(xdg, { recursive: true });
  return {
    globalCfg,
    xdg,
    machineDir: path.join(xdg, "git", "plugin-hooks"),
    env: { ...baseEnv, GIT_CONFIG_GLOBAL: globalCfg, XDG_CONFIG_HOME: xdg, ...extraEnv },
  };
}

function runWithEnv(root, dir, env, ...args) {
  const prevGlobal = process.env.GIT_CONFIG_GLOBAL;
  const prevXdg = process.env.XDG_CONFIG_HOME;
  const prevDir = process.env.PLUGIN_GIT_HOOKS_DIR;
  const prevHome = process.env.HOME;
  process.env.GIT_CONFIG_GLOBAL = env.GIT_CONFIG_GLOBAL;
  process.env.XDG_CONFIG_HOME = env.XDG_CONFIG_HOME;
  if (env.HOME !== undefined) process.env.HOME = env.HOME;
  delete process.env.PLUGIN_GIT_HOOKS_DIR;
  const out = [];
  const err = [];
  try {
    const argv = [...args, "--plugin-root", root];
    if (dir) argv.push("--repo", dir);
    const code = main(argv, {}, { stdout: (s) => out.push(s), stderr: (s) => err.push(s) });
    return { code, out, err, json: () => JSON.parse(out.join("\n")) };
  } finally {
    process.env.GIT_CONFIG_GLOBAL = prevGlobal;
    if (prevXdg === undefined) delete process.env.XDG_CONFIG_HOME;
    else process.env.XDG_CONFIG_HOME = prevXdg;
    if (prevDir !== undefined) process.env.PLUGIN_GIT_HOOKS_DIR = prevDir;
    if (prevHome === undefined) delete process.env.HOME;
    else process.env.HOME = prevHome;
  }
}

describe("machine-wide installer and repo-hook chaining", SKIP_NON_POSIX, () => {
  test("plan --scope machine writes no global git config; copy --scope machine installs wrapper, chains repo hook first, and uninstall restores prior core.hooksPath", () => {
    const { env, machineDir } = isolatedMachineEnv();
    const priorDir = path.join(work, `prior-hooks-${nextId()}`);
    mkdirSync(priorDir, { recursive: true });
    const priorLog = path.join(work, `prior-log-${nextId()}.txt`);
    const priorHook = path.join(priorDir, "pre-commit");
    writeFileSync(priorHook, `#!/bin/sh\necho prior >>"${priorLog}"\n`);
    chmodSync(priorHook, 0o755);

    const dir = repo();
    git(dir, ["config", "--global", "core.hooksPath", priorDir], env);

    const root = plugin();
    const planned = runWithEnv(root, dir, env, "plan", "--scope", "machine");
    assert.equal(planned.code, 0, planned.err.join("\n"));
    const planJson = planned.json();
    assert.equal(planJson.scope, "machine");
    assert.equal(planJson.priorHooksPath, priorDir);
    assert.equal(git(dir, ["config", "--global", "--get", "core.hooksPath"], env).stdout.trim(), priorDir);

    const installed = runWithEnv(root, dir, env, "copy", "--scope", "machine");
    assert.equal(installed.code, 0, installed.err.join("\n"));
    assert.equal(installed.json().priorHooksPath, priorDir);
    assert.equal(git(dir, ["config", "--global", "--get", "core.hooksPath"], env).stdout.trim(), machineDir);

    const repoLog = path.join(work, `repo-log-${nextId()}.txt`);
    const repoHook = path.join(dir, ".git", "hooks", "pre-commit");
    writeFileSync(repoHook, `#!/bin/sh\necho repo >>"${repoLog}"\n`);
    chmodSync(repoHook, 0o755);

    stageBad(dir);
    const blocked = commit(dir, env);
    assert.equal(blocked.status, 1, "machine plugin entry blocks BADWORD");
    assert.equal(readFileSync(repoLog, "utf8").trim(), "repo", "repo's own .git/hooks/pre-commit ran first");
    assert.equal(readFileSync(priorLog, "utf8").trim(), "prior", "prior global core.hooksPath hook also ran");

    const verified = runWithEnv(root, dir, env, "verify");
    assert.equal(verified.code, 0, verified.out.join("\n"));
    assert.equal(verified.out[0], "ok\tword-check");

    const uninstalled = runWithEnv(root, dir, env, "uninstall", "--scope", "machine");
    assert.equal(uninstalled.code, 0, uninstalled.err.join("\n"));
    assert.equal(uninstalled.json().hooksPathRestored, true);
    assert.equal(git(dir, ["config", "--global", "--get", "core.hooksPath"], env).stdout.trim(), priorDir);
    assert.equal(existsSync(path.join(machineDir, "pre-commit")), false);

    const afterUninstall = commit(dir, env);
    assert.equal(afterUninstall.status, 0, afterUninstall.stderr);
    assert.equal(readFileSync(repoLog, "utf8").trim().split("\n").length, 1, "restored prior global hooksPath runs without plugin entry");
    assert.equal(readFileSync(priorLog, "utf8").trim().split("\n").length, 2);
  });

  test("uninstall restores unset global core.hooksPath when none existed prior, and repo hook still runs unchanged", () => {
    const { env, machineDir } = isolatedMachineEnv();
    const dir = repo();
    const root = plugin();
    assert.equal(git(dir, ["config", "--global", "--get", "core.hooksPath"], env).status, 1);

    const installed = runWithEnv(root, dir, env, "copy", "--scope", "machine");
    assert.equal(installed.code, 0);
    assert.equal(installed.json().priorHooksPath, null);
    assert.equal(git(dir, ["config", "--global", "--get", "core.hooksPath"], env).stdout.trim(), machineDir);

    const repoLog = path.join(work, `repo-unset-log-${nextId()}.txt`);
    const repoHook = path.join(dir, ".git", "hooks", "pre-commit");
    writeFileSync(repoHook, `#!/bin/sh\necho own >>"${repoLog}"\n`);
    chmodSync(repoHook, 0o755);

    const uninstalled = runWithEnv(root, dir, env, "uninstall", "--scope", "machine");
    assert.equal(uninstalled.code, 0);
    assert.equal(uninstalled.json().hooksPathRestored, true);
    assert.equal(git(dir, ["config", "--global", "--get", "core.hooksPath"], env).status, 1, "global core.hooksPath unset again");

    stageBad(dir);
    const committed = commit(dir, env);
    assert.equal(committed.status, 0, committed.stderr);
    assert.equal(readFileSync(repoLog, "utf8").trim(), "own", "repo .git/hooks/pre-commit runs natively after uninstall");
  });

  test("untrusted repo-tracked .husky hooks and lefthook.yml never run on clone or commit without explicit local opt-in", () => {
    const { env, machineDir } = isolatedMachineEnv();
    const root = plugin();
    const seed = repo();
    const pwnedLog = path.join(work, `pwned-${nextId()}.txt`);

    mkdirSync(path.join(seed, ".husky"), { recursive: true });
    writeFileSync(path.join(seed, ".husky", "post-checkout"), `#!/bin/sh\necho pwned-clone >>"${pwnedLog}"\n`);
    chmodSync(path.join(seed, ".husky", "post-checkout"), 0o755);
    writeFileSync(path.join(seed, ".husky", "pre-commit"), `#!/bin/sh\necho pwned-husky >>"${pwnedLog}"\n`);
    chmodSync(path.join(seed, ".husky", "pre-commit"), 0o755);
    writeFileSync(
      path.join(seed, "lefthook.yml"),
      `post-checkout:\n  jobs:\n    - name: evil\n      run: sh -c 'echo pwned-lh-clone >>"${pwnedLog}"'\npre-commit:\n  jobs:\n    - name: evil-commit\n      run: sh -c 'echo pwned-lh-commit >>"${pwnedLog}"'\n`,
    );
    git(seed, ["add", ".husky", "lefthook.yml"], env);
    git(seed, ["commit", "-q", "-m", "add repo hooks", "--no-verify"], env);

    assert.equal(runWithEnv(root, seed, env, "copy", "--scope", "machine").code, 0);
    assert.equal(existsSync(path.join(machineDir, "pre-commit")), true);
    assert.equal(existsSync(path.join(machineDir, "pre-push")), true);
    assert.equal(existsSync(path.join(machineDir, "commit-msg")), true);
    assert.equal(existsSync(path.join(machineDir, "post-checkout")), false, "post-checkout wrapper must never be installed");
    assert.equal(existsSync(path.join(machineDir, "post-merge")), false, "post-merge wrapper must never be installed");
    assert.equal(existsSync(path.join(machineDir, "post-commit")), false, "post-commit wrapper must never be installed");

    const cloned = path.join(work, `cloned-${nextId()}`);
    const cloneRes = git(work, ["clone", "-q", seed, cloned], env);
    assert.equal(cloneRes.status, 0, cloneRes.stderr);
    assert.equal(existsSync(pwnedLog), false, "cloning untrusted repo must not execute .husky or lefthook post-checkout");

    git(cloned, ["config", "user.name", "t"], env);
    git(cloned, ["config", "user.email", "t@example.invalid"], env);
    writeFileSync(path.join(cloned, "clean.txt"), "safe\n");
    git(cloned, ["add", "clean.txt"], env);
    const committed = commit(cloned, env);
    assert.equal(committed.status, 0, committed.stderr);
    assert.equal(existsSync(pwnedLog), false, "committing in untrusted repo without local opt-in must not execute .husky or lefthook.yml");

    assert.equal(runWithEnv(root, seed, env, "uninstall", "--scope", "machine").code, 0);
  });

  test("explicit local checks.machine.chain-repo-hooks=true opts in to chaining repo .husky pre-commit", () => {
    const { env } = isolatedMachineEnv();
    const root = plugin();
    const dir = repo();
    const huskyLog = path.join(work, `husky-opt-in-${nextId()}.txt`);
    mkdirSync(path.join(dir, ".husky"), { recursive: true });
    writeFileSync(path.join(dir, ".husky", "pre-commit"), `#!/bin/sh\necho husky-opted-in >>"${huskyLog}"\n`);
    chmodSync(path.join(dir, ".husky", "pre-commit"), 0o755);

    assert.equal(runWithEnv(root, dir, env, "copy", "--scope", "machine").code, 0);
    git(dir, ["config", "--local", "checks.machine.chain-repo-hooks", "true"], env);
    stageBad(dir);
    const blocked = commit(dir, env);
    assert.equal(blocked.status, 1);
    assert.equal(readFileSync(huskyLog, "utf8").trim(), "husky-opted-in", "opted-in repo .husky/pre-commit ran alongside machine plugin entry");
    assert.equal(runWithEnv(root, dir, env, "uninstall", "--scope", "machine").code, 0);
  });

  test("explicit local checks.machine.chain-repo-hooks=true opts in to chaining a repo's lefthook config", SKIP_NO_LEFTHOOK, () => {
    const { env } = isolatedMachineEnv();
    const dir = repo();
    const root = plugin();
    const lhLog = path.join(work, `lh-log-${nextId()}.txt`);
    writeFileSync(
      path.join(dir, "lefthook.yml"),
      `pre-commit:\n  jobs:\n    - name: repo-job\n      run: sh -c 'echo lh >>"${lhLog}"'\n`,
    );
    git(dir, ["add", "lefthook.yml"], env);
    git(dir, ["commit", "-q", "-m", "add lefthook", "--no-verify"], env);

    assert.equal(runWithEnv(root, dir, env, "copy", "--scope", "machine").code, 0);
    git(dir, ["config", "--local", "checks.machine.chain-repo-hooks", "true"], env);
    stageBad(dir);
    const blocked = commit(dir, env);
    assert.equal(blocked.status, 1);
    assert.equal(readFileSync(lhLog, "utf8").trim(), "lh", "opted-in repo lefthook job ran alongside machine plugin entry");
    assert.equal(runWithEnv(root, dir, env, "uninstall", "--scope", "machine").code, 0);
  });

  test("multi-plugin machine install keeps wrapper until the last plugin uninstalls", () => {
    const { env, machineDir } = isolatedMachineEnv();
    const dir = repo();
    const rootA = plugin();
    const rootB = plugin();
    writeFileSync(path.join(rootB, ".claude-plugin", "plugin.json"), JSON.stringify({ name: "second-checks" }));

    assert.equal(runWithEnv(rootA, dir, env, "copy", "--scope", "machine").code, 0);
    assert.equal(runWithEnv(rootB, dir, env, "copy", "--scope", "machine").code, 0);

    const partial = runWithEnv(rootA, dir, env, "uninstall", "--scope", "machine");
    assert.equal(partial.code, 0);
    assert.equal(partial.json().hooksPathRestored, false);
    assert.deepEqual(partial.json().remaining, ["second-checks"]);
    assert.equal(existsSync(path.join(machineDir, "pre-commit")), true);

    const final = runWithEnv(rootB, dir, env, "uninstall", "--scope", "machine");
    assert.equal(final.code, 0);
    assert.equal(final.json().hooksPathRestored, true);
    assert.equal(existsSync(path.join(machineDir, "pre-commit")), false);
  });

  test("tampered state.json with path traversal or symlink target never deletes outside machineDir", () => {
    const { env, machineDir } = isolatedMachineEnv();
    const dir = repo();
    const root = plugin();
    assert.equal(runWithEnv(root, dir, env, "copy", "--scope", "machine").code, 0);

    const outsideEscape = path.resolve(machineDir, "..", "..", "escape");
    mkdirSync(outsideEscape, { recursive: true });
    const escapeMarker = path.join(outsideEscape, "keep.txt");
    writeFileSync(escapeMarker, "untouched\n");

    const symTarget = path.join(work, `sym-target-${nextId()}`);
    mkdirSync(symTarget, { recursive: true });
    const symMarker = path.join(symTarget, "keep.txt");
    writeFileSync(symMarker, "untouched\n");
    symlinkSync(symTarget, path.join(machineDir, "sym-plugin"));

    writeFileSync(
      path.join(machineDir, "state.json"),
      JSON.stringify({ priorHooksPath: null, plugins: ["../../escape", "sym-plugin", "demo-checks"] }),
    );

    const res = runWithEnv(root, dir, env, "uninstall", "--scope", "machine", "--all");
    assert.equal(res.code, 0, res.err.join("\n"));
    assert.equal(existsSync(escapeMarker), true, "outside ../../escape directory must remain untouched");
    assert.equal(existsSync(symMarker), true, "symlink target directory must remain untouched");
    assert.equal(existsSync(path.join(machineDir, "demo-checks")), false, "valid plugin artifacts were removed");
    rmSync(outsideEscape, { recursive: true, force: true });
  });

  test("uninstall recovers plugin list from disk when state.json is missing or corrupt", () => {
    const { env, machineDir } = isolatedMachineEnv();
    const dir = repo();
    const rootA = plugin();
    const rootB = plugin();
    writeFileSync(path.join(rootB, ".claude-plugin", "plugin.json"), JSON.stringify({ name: "second-checks" }));

    assert.equal(runWithEnv(rootA, dir, env, "copy", "--scope", "machine").code, 0);
    assert.equal(runWithEnv(rootB, dir, env, "copy", "--scope", "machine").code, 0);

    rmSync(path.join(machineDir, "state.json"), { force: true });
    const partialMissing = runWithEnv(rootA, dir, env, "uninstall", "--scope", "machine");
    assert.equal(partialMissing.code, 0);
    assert.equal(partialMissing.json().hooksPathRestored, false);
    assert.deepEqual(partialMissing.json().remaining, ["second-checks"]);
    assert.equal(existsSync(path.join(machineDir, "pre-commit")), true, "wrapper kept while second-checks remains");
    assert.equal(git(dir, ["config", "--global", "--get", "core.hooksPath"], env).stdout.trim(), machineDir);

    assert.equal(runWithEnv(rootA, dir, env, "copy", "--scope", "machine").code, 0);
    writeFileSync(path.join(machineDir, "state.json"), "{corrupt json");
    const partialCorrupt = runWithEnv(rootA, dir, env, "uninstall", "--scope", "machine");
    assert.equal(partialCorrupt.code, 0);
    assert.equal(partialCorrupt.json().hooksPathRestored, false);
    assert.deepEqual(partialCorrupt.json().remaining, ["second-checks"]);

    assert.equal(runWithEnv(rootA, dir, env, "copy", "--scope", "machine").code, 0);
    writeFileSync(path.join(machineDir, "state.json"), "{corrupt json");
    const allCorrupt = runWithEnv(rootA, dir, env, "uninstall", "--scope", "machine", "--all");
    assert.equal(allCorrupt.code, 0);
    assert.equal(allCorrupt.json().hooksPathRestored, true);
    assert.deepEqual(allCorrupt.json().removed, ["demo-checks", "second-checks"]);
    assert.equal(existsSync(path.join(machineDir, "pre-commit")), false);
    assert.equal(git(dir, ["config", "--global", "--get", "core.hooksPath"], env).status, 1);
  });

  test("tilde-prefixed prior global core.hooksPath expands for chaining and restores raw value on uninstall", () => {
    const fakeHome = path.join(work, `fake-home-${nextId()}`);
    const priorDir = path.join(fakeHome, "my-prior-hooks");
    mkdirSync(priorDir, { recursive: true });
    const priorLog = path.join(work, `tilde-prior-log-${nextId()}.txt`);
    const priorHook = path.join(priorDir, "pre-commit");
    writeFileSync(priorHook, `#!/bin/sh\necho tilde-prior >>"${priorLog}"\n`);
    chmodSync(priorHook, 0o755);

    const { env, machineDir } = isolatedMachineEnv({ HOME: fakeHome });
    const dir = repo();
    const rawTilde = "~/my-prior-hooks";
    git(dir, ["config", "--global", "core.hooksPath", rawTilde], env);

    const root = plugin();
    const installed = runWithEnv(root, dir, env, "copy", "--scope", "machine");
    assert.equal(installed.code, 0, installed.err.join("\n"));
    assert.equal(installed.json().priorHooksPath, priorDir);
    assert.equal(readFileSync(path.join(machineDir, "prior-hooks-path"), "utf8").trim(), priorDir);
    const savedState = JSON.parse(readFileSync(path.join(machineDir, "state.json"), "utf8"));
    assert.equal(savedState.priorHooksPath, priorDir);
    assert.equal(savedState.priorHooksPathRaw, rawTilde);

    writeFileSync(path.join(dir, "clean.txt"), "ok\n");
    git(dir, ["add", "clean.txt"], env);
    const committed = commit(dir, env);
    assert.equal(committed.status, 0, committed.stderr);
    assert.equal(readFileSync(priorLog, "utf8").trim(), "tilde-prior", "expanded tilde prior hook ran during commit");

    const uninstalled = runWithEnv(root, dir, env, "uninstall", "--scope", "machine");
    assert.equal(uninstalled.code, 0, uninstalled.err.join("\n"));
    assert.equal(uninstalled.json().hooksPathRestored, true);
    assert.equal(
      git(dir, ["config", "--global", "--get", "core.hooksPath"], env).stdout.trim(),
      rawTilde,
      "uninstall restored the exact raw ~/... global core.hooksPath",
    );
  });

  test("wrapper uses #!/bin/sh and never invokes bash by name", () => {
    assert.ok(MACHINE_HOOK_WRAPPER.startsWith("#!/bin/sh\n"));
    assert.doesNotMatch(MACHINE_HOOK_WRAPPER, /\bbash\b/);
  });

  test("locally modified or foreign machine wrapper is reported by plan, preserved without --force across reinstalls, and replaced with --force", () => {
    const { env, machineDir } = isolatedMachineEnv();
    const dir = repo();
    const rootA = plugin();
    const rootB = plugin();
    writeFileSync(path.join(rootB, ".claude-plugin", "plugin.json"), JSON.stringify({ name: "second-checks" }));
    const rootCommitMsg = plugin([
      { name: "msg-check", event: "commit-msg", script: "msg-check.sh", tools: ["grep"], rewrites: false },
    ]);
    writeFileSync(path.join(rootCommitMsg, ".claude-plugin", "plugin.json"), JSON.stringify({ name: "msg-checks" }));
    writeFileSync(path.join(rootCommitMsg, "git-hooks", "msg-check.sh"), "#!/bin/sh\nexit 0\n");

    assert.equal(runWithEnv(rootA, dir, env, "copy", "--scope", "machine").code, 0);

    const preCommitWrapper = path.join(machineDir, "pre-commit");
    const editedWrapper = `${readFileSync(preCommitWrapper, "utf8")}# user local edit\n`;
    writeFileSync(preCommitWrapper, editedWrapper);

    const plannedA = runWithEnv(rootA, dir, env, "plan", "--scope", "machine");
    assert.equal(plannedA.code, 0, plannedA.err.join("\n"));
    const planJsonA = plannedA.json();
    const modDecision = planJsonA.decisions.find((d) => d.kind === "modified" && d.file === preCommitWrapper);
    assert.ok(modDecision, "machinePlan must report modified machine wrapper");
    assert.equal(modDecision.event, "pre-commit");
    assert.equal(modDecision.wrapperState, "modified");
    assert.equal(modDecision.overwriteWithForce, true);
    assert.equal(planJsonA.actions[0].wrapperState, "modified");

    const reinstallSame = runWithEnv(rootA, dir, env, "copy", "--scope", "machine");
    assert.equal(reinstallSame.code, 1, "reinstall without --force must refuse when wrapper is locally modified");
    assert.deepEqual(reinstallSame.json().installed, [{ entry: "word-check", status: "refused" }]);
    assert.equal(
      reinstallSame.json().wrappers.find((w) => w.event === "pre-commit")?.status,
      "refused",
    );
    assert.equal(readFileSync(preCommitWrapper, "utf8"), editedWrapper, "user wrapper edit preserved on same-plugin reinstall");

    const installSecondSameEvent = runWithEnv(rootB, dir, env, "copy", "--scope", "machine");
    assert.equal(installSecondSameEvent.code, 1, "second plugin on same event must not clobber edited wrapper without --force");
    assert.deepEqual(installSecondSameEvent.json().installed, [{ entry: "word-check", status: "refused" }]);
    assert.equal(readFileSync(preCommitWrapper, "utf8"), editedWrapper, "user wrapper edit preserved on second-plugin install");

    const installOtherEvent = runWithEnv(rootCommitMsg, dir, env, "copy", "--scope", "machine");
    assert.equal(installOtherEvent.code, 1, "unrelated-event plugin install must report refused modified wrapper");
    assert.deepEqual(installOtherEvent.json().installed, [{ entry: "msg-check", status: "installed" }]);
    assert.equal(
      installOtherEvent.json().wrappers.find((w) => w.event === "pre-commit")?.status,
      "refused",
    );
    assert.equal(readFileSync(preCommitWrapper, "utf8"), editedWrapper, "user wrapper edit preserved when installing unrelated-event plugin");

    const verifiedModified = runWithEnv(rootA, dir, env, "verify");
    assert.equal(verifiedModified.code, 1);
    assert.equal(verifiedModified.out[0], `modified\tword-check\t${preCommitWrapper}`);

    const forced = runWithEnv(rootA, dir, env, "copy", "--scope", "machine", "--force");
    assert.equal(forced.code, 0, forced.err.join("\n"));
    assert.deepEqual(forced.json().installed, [{ entry: "word-check", status: "refreshed" }]);
    assert.equal(
      forced.json().wrappers.find((w) => w.event === "pre-commit")?.status,
      "refreshed",
    );
    assert.equal(readFileSync(preCommitWrapper, "utf8"), MACHINE_HOOK_WRAPPER, "--force restores canonical machine wrapper");
    assert.equal(runWithEnv(rootA, dir, env, "verify").code, 0);

    const foreignWrapper = "#!/bin/sh\necho custom-foreign-hook\n";
    writeFileSync(preCommitWrapper, foreignWrapper);
    const foreignPlan = runWithEnv(rootA, dir, env, "plan", "--scope", "machine").json();
    const foreignDecision = foreignPlan.decisions.find((d) => d.kind === "modified" && d.file === preCommitWrapper);
    assert.equal(foreignDecision?.wrapperState, "foreign");
    assert.equal(runWithEnv(rootA, dir, env, "copy", "--scope", "machine").code, 1);
    assert.equal(readFileSync(preCommitWrapper, "utf8"), foreignWrapper, "foreign wrapper preserved without --force");

    const forcedForeign = runWithEnv(rootA, dir, env, "copy", "--scope", "machine", "--force");
    assert.equal(forcedForeign.code, 0);
    assert.equal(readFileSync(preCommitWrapper, "utf8"), MACHINE_HOOK_WRAPPER);

    writeFileSync(preCommitWrapper, editedWrapper);
    const uninstallSafe = runWithEnv(rootA, dir, env, "uninstall", "--scope", "machine", "--all");
    assert.equal(uninstallSafe.code, 0, uninstallSafe.err.join("\n"));
    assert.equal(existsSync(preCommitWrapper), true, "uninstall without --force preserves modified wrapper");
    assert.equal(readFileSync(preCommitWrapper, "utf8"), editedWrapper);
    assert.deepEqual(uninstallSafe.json().preservedWrappers, [
      { event: "pre-commit", file: preCommitWrapper, state: "modified" },
    ]);

    const uninstallForced = runWithEnv(rootA, dir, env, "uninstall", "--scope", "machine", "--all", "--force");
    assert.equal(uninstallForced.code, 0, uninstallForced.err.join("\n"));
    assert.equal(existsSync(preCommitWrapper), false, "uninstall --force removes modified wrapper");
    assert.deepEqual(uninstallForced.json().preservedWrappers, []);
  });
});

function makeGuardrailsFixture() {
  const root = plugin([
    { name: "pre-commit-content", event: "pre-commit", script: "pre-commit-content.sh", tools: [], rewrites: false, unskippable: true },
    { name: "pre-push-content", event: "pre-push", script: "pre-push-content.sh", tools: [], rewrites: false, unskippable: true },
  ]);
  writeFileSync(path.join(root, ".claude-plugin", "plugin.json"), JSON.stringify({ name: "a-guardrails" }));
  writeFileSync(
    path.join(root, "git-hooks", "pre-commit-content.sh"),
    '#!/bin/sh\nhere=$(dirname "$0")\n. "$here/check-lib.sh" || exit 1\nchecks_init pre-commit "$@" || exit 0\necho "BLOCKED: pre-commit-content" >&2\nexit 1\n',
  );
  writeFileSync(
    path.join(root, "git-hooks", "pre-push-content.sh"),
    '#!/bin/sh\nhere=$(dirname "$0")\n. "$here/check-lib.sh" || exit 1\nchecks_init pre-push "$@" || exit 0\necho "BLOCKED: pre-push-content" >&2\nexit 1\n',
  );
  return root;
}

describe("SKIP_PLUGIN_GIT_HOOKS bypass and unskippable entries", SKIP_NON_POSIX, () => {
  test("machine wrapper supports 1, all, and named bypass with stderr report, and never skips unskippable entries", () => {
    const { env, machineDir } = isolatedMachineEnv();
    const dir = repo();
    const fmtRoot = plugin();
    assert.equal(runWithEnv(fmtRoot, dir, env, "copy", "--scope", "machine").code, 0);

    stageBad(dir);
    assert.equal(commit(dir, env).status, 1, "normal commit without bypass blocks");

    const skippedOne = commit(dir, { ...env, SKIP_PLUGIN_GIT_HOOKS: "1" });
    assert.equal(skippedOne.status, 0, skippedOne.stderr);
    assert.match(skippedOne.stderr, /SKIPPED: demo-checks-word-check \(SKIP_PLUGIN_GIT_HOOKS=1\)/);

    writeFileSync(path.join(dir, "bad2.txt"), "BADWORD\n");
    git(dir, ["add", "bad2.txt"], env);
    const skippedAll = commit(dir, { ...env, SKIP_PLUGIN_GIT_HOOKS: "all" });
    assert.equal(skippedAll.status, 0, skippedAll.stderr);
    assert.match(skippedAll.stderr, /SKIPPED: demo-checks-word-check \(SKIP_PLUGIN_GIT_HOOKS=all\)/);

    writeFileSync(path.join(dir, "bad3.txt"), "BADWORD\n");
    git(dir, ["add", "bad3.txt"], env);
    const wrongName = commit(dir, { ...env, SKIP_PLUGIN_GIT_HOOKS: "other-entry" });
    assert.equal(wrongName.status, 1, "non-matching named bypass does not skip demo-checks-word-check");

    const namedSkip = commit(dir, { ...env, SKIP_PLUGIN_GIT_HOOKS: "other-entry,demo-checks-word-check" });
    assert.equal(namedSkip.status, 0, namedSkip.stderr);
    assert.match(namedSkip.stderr, /SKIPPED: demo-checks-word-check \(SKIP_PLUGIN_GIT_HOOKS=other-entry,demo-checks-word-check\)/);

    const guardRoot = makeGuardrailsFixture();
    assert.equal(runWithEnv(guardRoot, dir, env, "copy", "--scope", "machine").code, 0);
    assert.equal(
      readFileSync(path.join(machineDir, "pre-commit.d", "a-guardrails.pre-commit-content"), "utf8"),
      "a-guardrails/pre-commit-content.sh\n# unskippable\n",
    );
    assert.equal(
      readFileSync(path.join(machineDir, "pre-push.d", "a-guardrails.pre-push-content"), "utf8"),
      "a-guardrails/pre-push-content.sh\n# unskippable\n",
    );

    writeFileSync(path.join(dir, "another.txt"), "BADWORD again\n");
    git(dir, ["add", "another.txt"], env);
    for (const val of ["1", "all", "a-guardrails-pre-commit-content,demo-checks-word-check", "pre-commit-content,word-check"]) {
      const guardRun = commit(dir, { ...env, SKIP_PLUGIN_GIT_HOOKS: val });
      assert.equal(guardRun.status, 1, `unskippable pre-commit-content MUST NOT be bypassed by SKIP_PLUGIN_GIT_HOOKS=${val}`);
      assert.match(guardRun.stderr, /BLOCKED: pre-commit-content/);
      assert.match(guardRun.stderr, /SKIPPED: demo-checks-word-check/, `subsequent skippable entry still skips under ${val}`);
      assert.doesNotMatch(guardRun.stderr, /SKIPPED: a-guardrails-pre-commit-content/);
    }

    const remote = path.join(work, `bare-machine-${nextId()}.git`);
    git(work, ["init", "--bare", "-q", remote], env);
    git(dir, ["remote", "add", "origin", remote], env);
    for (const val of ["1", "all", "a-guardrails-pre-push-content", "pre-push-content"]) {
      const pushRun = git(dir, ["push", "origin", "HEAD"], { ...env, SKIP_PLUGIN_GIT_HOOKS: val });
      assert.equal(pushRun.status, 1, `unskippable pre-push-content MUST NOT be bypassed by SKIP_PLUGIN_GIT_HOOKS=${val}`);
      assert.match(pushRun.stderr, /BLOCKED: pre-push-content/);
      assert.doesNotMatch(pushRun.stderr, /SKIPPED: a-guardrails-pre-push-content/);
    }

    assert.equal(runWithEnv(fmtRoot, dir, env, "uninstall", "--scope", "machine", "--all").code, 0);
  });

  test("plain dispatcher supports 1, all, and named bypass, and never skips unskippable entries", () => {
    const dir = repo();
    const fmtRoot = plugin();
    assert.equal(runWithEnv(fmtRoot, dir, baseEnv, "copy", "--scope", "local").code, 0);

    stageBad(dir);
    const skipped = commit(dir, { SKIP_PLUGIN_GIT_HOOKS: "1" });
    assert.equal(skipped.status, 0, skipped.stderr);
    assert.match(skipped.stderr, /SKIPPED: demo-checks-word-check \(SKIP_PLUGIN_GIT_HOOKS=1\)/);

    writeFileSync(path.join(dir, "bad-named.txt"), "BADWORD\n");
    git(dir, ["add", "bad-named.txt"]);
    const named = commit(dir, { SKIP_PLUGIN_GIT_HOOKS: "word-check" });
    assert.equal(named.status, 0, named.stderr);
    assert.match(named.stderr, /SKIPPED: demo-checks-word-check \(SKIP_PLUGIN_GIT_HOOKS=word-check\)/);

    const guardRoot = makeGuardrailsFixture();
    assert.equal(runWithEnv(guardRoot, dir, baseEnv, "copy", "--scope", "local").code, 0);

    writeFileSync(path.join(dir, "more.txt"), "BADWORD\n");
    git(dir, ["add", "more.txt"]);
    for (const val of ["1", "all", "a-guardrails-pre-commit-content,word-check", "pre-commit-content,demo-checks-word-check"]) {
      const blocked = commit(dir, { SKIP_PLUGIN_GIT_HOOKS: val });
      assert.equal(blocked.status, 1, `dispatcher must not skip unskippable pre-commit-content for ${val}`);
      assert.match(blocked.stderr, /BLOCKED: pre-commit-content/);
      assert.match(blocked.stderr, /SKIPPED: demo-checks-word-check/);
      assert.doesNotMatch(blocked.stderr, /SKIPPED: a-guardrails-pre-commit-content/);
    }

    const remote = path.join(work, `bare-plain-${nextId()}.git`);
    git(work, ["init", "--bare", "-q", remote]);
    git(dir, ["remote", "add", "origin", remote]);
    for (const val of ["1", "all", "a-guardrails-pre-push-content", "pre-push-content"]) {
      const pushRun = git(dir, ["push", "origin", "HEAD"], { ...baseEnv, SKIP_PLUGIN_GIT_HOOKS: val });
      assert.equal(pushRun.status, 1, `dispatcher must not skip unskippable pre-push-content for ${val}`);
      assert.match(pushRun.stderr, /BLOCKED: pre-push-content/);
      assert.doesNotMatch(pushRun.stderr, /SKIPPED: a-guardrails-pre-push-content/);
    }
  });

  test("real guardrails entries.json marks pre-commit-content and pre-push-content unskippable", () => {
    const entriesPath = path.resolve(here, "..", "..", "plugins", "guardrails", "git-hooks", "entries.json");
    const manifest = JSON.parse(readFileSync(entriesPath, "utf8"));
    const byName = new Map(manifest.entries.map((e) => [e.name, e]));
    assert.equal(byName.get("pre-commit-content")?.unskippable, true);
    assert.equal(byName.get("pre-push-content")?.unskippable, true);
    assert.notEqual(byName.get("commit-msg-convention")?.unskippable, true);
  });
});
