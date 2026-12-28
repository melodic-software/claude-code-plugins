import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdirSync, readFileSync, realpathSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { describe, test } from "node:test";

import { OptionsError } from "../lib/plugin-options.mjs";
import { operatorUserConfig } from "../scripts/lib/config.mjs";
import { HOLD_RULE, review, run, status, timeLimitLine } from "../scripts/lib/runner.mjs";
import {
  agyOpts,
  assertNoBypass,
  clean,
  cli,
  cliArgs,
  cliEnv,
  fakeAgy,
  fakeLauncher,
  gitRepo,
  launched,
  operatorSettings,
  scratch,
  withoutInstalledCLIs,
  withoutLimit,
  world,
} from "./support/world.mjs";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const readOnly = "schema: 1\nantigravity:\n  uses:\n    task:\n      mode: read-only\n";

describe("write fences and extra writable directories", () => {
  const agy = (w, extra) => agyOpts(w, { use: "task", mode: "write", prompt: "fix it", ...extra });
  const dirs = (w, ...names) =>
    names.map((name) => {
      const dir = join(dirname(w.cwd), name);
      mkdirSync(dir, { recursive: true });
      return realpathSync.native(dir);
    });
  const folderOf = (w, job) => join(w.dataDir, "jobs", "no-repo", job.id);
  const settingsOf = (w, job) =>
    JSON.parse(readFileSync(join(folderOf(w, job), "settings.json"), "utf8"));
  // Settings and mode values the runner writes for the default fence, from
  // https://antigravity.google/docs/cli/modes and https://antigravity.google/docs/sandbox#cli-configuration.
  const HARD_FENCE = {
    enableTerminalSandbox: true,
    toolPermission: "proceed-in-sandbox",
    allowNonWorkspaceAccess: false,
  };
  const granted = (w, extra) =>
    agy(w, {
      operatorSettings: operatorSettings({ antigravity_unsandboxed_enabled: true }),
      ...extra,
    });
  const AUTO_FALLBACK =
    "warning: --mode auto is not available for this account; continuing in the default mode.\n";
  function refusedBeforeStart(w, got, pattern) {
    assert.equal(got.code, 2, got.stdout);
    assert.match(got.stdout, pattern);
    assert.deepEqual(w.calls(), [], "the CLI is never started");
  }

  const ok = { envelope: { status: "SUCCESS", response: "done" } };
  async function assertWriteRefused(w, options, reason) {
    const opts = agyOpts(w, {
      use: "task",
      prompt: "fix it",
      operatorSettings: operatorSettings(options),
    });
    refusedBeforeStart(w, await run(opts), reason);
    const read = await run({ ...opts, mode: "read-only" });
    assert.equal(read.code, 0, read.stdout);
    assert.equal(read.job.mode, "read-only");
  }

  test("a team mode typo over operator read-only refuses writes before launch", async () => {
    await assertWriteRefused(
      world(ok, { team: readOnly.replace("read-only", "readonly") }),
      { antigravity_uses_task_mode: "read-only" },
      /team.*antigravity\.uses\.task\.mode/,
    );
  });

  test("malformed team YAML refuses default writes but allows read-only runs", async () => {
    await assertWriteRefused(world(ok, { team: "schema: 1\nantigravity: [\n" }), {}, /team/);
  });

  const scalarTask = "schema: 1\nantigravity:\n  uses:\n    task: read-only\n";
  test("a scalar team task over operator read-only refuses writes", async () => {
    await assertWriteRefused(
      world(ok, { team: scalarTask }),
      { antigravity_uses_task_mode: "read-only" },
      /team.*antigravity\.uses\.task/,
    );
  });

  test("a scalar local task refuses writes", async () => {
    await assertWriteRefused(
      world(ok, { local: scalarTask }),
      {},
      /local.*antigravity\.uses\.task/,
    );
  });

  test("an unknown mod key under task refuses writes", async () => {
    const team = readOnly.replace("mode:", "mod:");
    await assertWriteRefused(world(ok, { team }), {}, /team.*antigravity\.uses\.task/);
  });

  test("malformed automation.json refuses writes even with a fallback convention home", async () => {
    const w = world(ok);
    gitRepo(w.cwd, { "automation.json": '{"conventions":{"home":' });
    await assertWriteRefused(w, {}, /convention home|automation\.json/);
  });

  test("--add-dir cannot contain the selected PATH executable", async () => {
    const w = world({ stdout: clean, final: "done" });
    const [tools, sibling] = dirs(w, "tools", "tools-other");
    const bin = join(tools, "bin");
    fakeLauncher(bin, "codex");
    const env = { ...withoutInstalledCLIs(w), PATH: bin, Path: bin };
    const opts = { ...w.opts, use: "task", prompt: "fix it", binary: undefined, env };
    refusedBeforeStart(w, await run({ ...opts, addDirs: [tools] }), /--add-dir.*executable/);
    const allowed = await run({ ...opts, addDirs: [sibling] });
    assert.equal(allowed.code, 0, allowed.stdout);
  });

  test("--add-dir cannot overlap a provider candidate directory even before install", async () => {
    const w = world(ok);
    const env = withoutInstalledCLIs(w);
    const candidate = join(w.dataDir, process.platform === "win32" ? "agy" : ".local", "bin");
    const opts = agy(w, { env });
    const missing = await run({ ...opts, binary: undefined, addDirs: [w.dataDir] });
    refusedBeforeStart(w, missing, /--add-dir.*candidate/);
    const child = join(candidate, "child");
    mkdirSync(child, { recursive: true });
    refusedBeforeStart(w, await run({ ...opts, addDirs: [child] }), /--add-dir.*candidate/);
  });

  test("a workspace executable is refused before the login probe", async () => {
    const w = world({ stdout: clean, final: "done" });
    const chosen = fakeLauncher(w.cwd, "codex");
    const opts = {
      ...w.opts,
      use: "task",
      prompt: "fix it",
      binary: undefined,
      operatorSettings: operatorSettings({ codex_binary_path: chosen }),
    };
    refusedBeforeStart(w, await run(opts), /workspace.*executable/);
  });

  test("an unresolved executable refuses writes before the login probe", async () => {
    const w = world();
    const binary = { path: join(w.dataDir, "no-such-cli"), args: [], shell: false };
    const got = await run({ ...w.opts, binary, use: "task", prompt: "fix it" });
    refusedBeforeStart(w, got, /cannot verify.*executable/);
  });

  for (const inside of ["link", "target"]) {
    test(`a workspace executable is refused when the ${inside} is writable`, {
      skip: process.platform === "win32",
    }, async () => {
      const w = world(ok);
      const target = fakeLauncher(inside === "target" ? w.cwd : w.dataDir, "agy", fakeAgy);
      const link = join(inside === "link" ? w.cwd : w.dataDir, "agy");
      symlinkSync(target, link);
      const opts = agy(w, {
        binary: undefined,
        operatorSettings: operatorSettings({ antigravity_binary_path: link }),
      });
      refusedBeforeStart(w, await run(opts), /workspace.*executable/);
    });
  }

  test("write runs announce repo-local agent configuration once before launch", async () => {
    const w = world(ok);
    gitRepo(w.cwd, { ".agents/config.json": "{}" });
    const notices = [];
    const opts = agy(w, {
      cwd: join(w.cwd, "docs"),
      warn: (line) => notices.push([line, w.calls().length]),
    });
    const got = await run(opts);
    assert.equal(got.code, 0, got.stdout);
    assert.equal(notices.length, 1);
    assert.match(notices[0][0], /^notice: .*\.agents\//);
    assert.equal(notices[0][1], 0);
    assert.match(got.job.notices.join("\n"), /\.agents\//);
    assert.doesNotMatch(got.stderr, /\.agents\//);
    const read = await run({ ...opts, mode: "read-only" });
    assert.equal(read.code, 0, read.stdout);
    assert.equal(notices.length, 1);
  });

  test("write runs announce repo-local config between the working directory and Git root", async () => {
    const w = world({ stdout: clean, final: "done" });
    gitRepo(w.cwd, { "docs/.codex/config.toml": "" });
    const cwd = join(w.cwd, "docs", "conventions");
    const got = await run({ ...w.opts, cwd, use: "task", prompt: "fix it" });
    assert.equal(got.code, 0, got.stdout);
    assert.match(got.job.notices.join("\n"), /\.codex\//);
  });

  test("codex passes each --add-dir as its own --add-dir argument, records them, and status prints them with the fence", async () => {
    const w = world({ stdout: clean, final: "done" });
    const [a, b] = dirs(w, "shared-a", "shared-b");
    const { job } = await run({ ...w.opts, use: "task", addDirs: [a, b], prompt: "fix it" });
    const final = join(folderOf(w, job), "final.txt");
    assert.deepEqual(cliArgs(job), [
      "exec",
      "--json",
      "-o",
      final,
      "--sandbox",
      "workspace-write",
      "-c",
      'approval_policy="never"',
      "--add-dir",
      a,
      "--add-dir",
      b,
      "-",
    ]);
    assert.deepEqual(job.add_dirs, [a, b]);
    assert.equal(job.fence, "sandbox");
    const shown = status({ ...w.opts, jobId: job.id }).stdout;
    assert.match(shown, /^fence: sandbox$/m);
    assert.ok(shown.split("\n").includes(`add_dirs: ${a}, ${b}`), shown);
    assertNoBypass(job.argv);
  });

  test("a run without --add-dir records no added directories and passes no --add-dir", async () => {
    const w = world({ stdout: clean, final: "done" });
    const { job } = await run({ ...w.opts, use: "task", prompt: "fix it" });
    assert.ok(!cliArgs(job).includes("--add-dir"));
    assert.equal(Object.hasOwn(job, "add_dirs"), false);
    assert.match(status({ ...w.opts, jobId: job.id }).stdout, /^add_dirs: $/m);
  });

  test("--add-dir is refused for a relative path, a missing path and a file", async () => {
    const w = world({ stdout: clean, final: "done" });
    const file = join(dirname(w.cwd), "not-a-dir.txt");
    writeFileSync(file, "x\n");
    refusedBeforeStart(
      w,
      await run({ ...w.opts, use: "task", addDirs: ["shared"], prompt: "x" }),
      /^codex: refused: --add-dir "shared" is not an absolute path/,
    );
    refusedBeforeStart(
      w,
      await run({
        ...w.opts,
        use: "task",
        addDirs: [join(dirname(w.cwd), "missing")],
        prompt: "x",
      }),
      /is not an existing directory/,
    );
    refusedBeforeStart(
      w,
      await run({ ...w.opts, use: "task", addDirs: [file], prompt: "x" }),
      /is not an existing directory/,
    );
  });

  test("--add-dir is refused on a read-only run, whether asked for or set by the use's ceiling", async () => {
    const w = world({ stdout: clean, final: "done" });
    const [a] = dirs(w, "shared");
    refusedBeforeStart(
      w,
      await run({ ...w.opts, use: "investigate", addDirs: [a], prompt: "x" }),
      /^codex: refused: --add-dir needs a write run, and this run is read-only\n/,
    );
    refusedBeforeStart(
      w,
      await run({ ...w.opts, use: "task", mode: "read-only", addDirs: [a], prompt: "x" }),
      /needs a write run/,
    );
    const limited = world({}, { team: readOnly });
    const lowered = await run(agy(limited, { addDirs: [a] }));
    refusedBeforeStart(
      limited,
      lowered,
      /^antigravity: refused: --add-dir needs a write run, and this run is read-only because antigravity\.uses\.task\.mode is read-only/,
    );
  });

  test("--add-dir is refused on a review, and on a resumed codex thread", async () => {
    const w = world({ stdout: clean, final: "done" });
    const [a] = dirs(w, "shared");
    gitRepo(w.cwd);
    const got = await review({ ...w.opts, base: "main", addDirs: [a] });
    assert.equal(got.code, 2);
    assert.equal(
      got.stdout,
      "codex: failed (a review is read-only and takes no --add-dir or --unsandboxed)\n",
    );
    await run({ ...w.opts, use: "task", prompt: "one" });
    const before = w.calls().length;
    const resumed = await run({ ...w.opts, use: "task", last: true, addDirs: [a], prompt: "two" });
    assert.equal(resumed.code, 2);
    assert.match(
      resumed.stdout,
      /^codex: refused: codex takes --add-dir on run only, and this is a resume/,
    );
    assert.equal(w.calls().length, before);
  });

  test("codex declares no --unsandboxed opt-in, so asking for one is refused", async () => {
    const w = world({ stdout: clean, final: "done" });
    refusedBeforeStart(
      w,
      await run({ ...w.opts, use: "task", unsandboxed: "auto", prompt: "x" }),
      /^codex: refused: codex has no --unsandboxed "auto"\n/,
    );
  });

  test("an unconfigured task uses the shipped agy write sandbox by default", async () => {
    const w = world({
      envelope: { status: "SUCCESS", response: "done", conversation_id: "conv-1" },
    });
    const [a] = dirs(w, "shared");
    const { job } = await run(
      agyOpts(w, { providersRoot: undefined, use: "task", prompt: "fix it", addDirs: [a] }),
    );
    assert.equal(job.mode, "write");
    assert.deepEqual(cliArgs(job).map(withoutLimit), [
      "--mode",
      "accept-edits",
      "--output-format",
      "json",
      "--disable-slash-commands",
      "--settings",
      join(folderOf(w, job), "settings.json"),
      "--add-dir",
      a,
      "--model",
      "m1",
      `-p=${HOLD_RULE}\n\nfix it`,
    ]);
    assert.deepEqual(settingsOf(w, job), HARD_FENCE);
    assert.equal(job.fence, "sandbox");
    assert.deepEqual(job.add_dirs, [a]);
    assert.match(status({ ...w.opts, jobId: job.id }).stdout, /^fence: sandbox$/m);
    assert.ok(
      !job.argv.some((arg) => /dangerously|^auto$|--log-file/.test(arg)),
      job.argv.join(" "),
    );
  });

  test("a resumed antigravity write run keeps the fence and takes --add-dir", async () => {
    const w = world({
      envelope: { status: "SUCCESS", response: "done", conversation_id: "conv-1" },
    });
    const [a] = dirs(w, "shared");
    await run(agy(w));
    const { job } = await run(agy(w, { last: true, addDirs: [a] }));
    assert.deepEqual(cliArgs(job).slice(0, 4), [
      "--conversation",
      "conv-1",
      "--mode",
      "accept-edits",
    ]);
    assert.ok(cliArgs(job).join(" ").includes(`--add-dir ${a}`));
  });

  test("an outside-the-sandbox request the fenced run cannot prompt for is recorded blocked-by-mode", async () => {
    const refusal =
      'jetski: no output produced — a tool required the "command" permission that headless mode cannot prompt for\n';
    const w = world({ envelope: { status: "SUCCESS", response: "" }, stderr: refusal });
    const got = await run(agy(w));
    assert.equal(got.job.status, "blocked-by-mode");
    assert.equal(got.job.fence, "sandbox");
    assert.equal(got.code, 3);
    assert.match(
      got.stdout,
      /^antigravity: blocked-by-mode \(.*1 command blocked by write mode: permission that headless mode cannot prompt for\)\n/,
    );
  });

  test("--unsandboxed auto restores --mode auto with workspace-only settings, records the fence, and passes agy a per-run log file", async () => {
    const w = world({ envelope: { status: "SUCCESS", response: "done" } });
    const { job } = await run(granted(w, { unsandboxed: "auto" }));
    const folder = folderOf(w, job);
    assert.deepEqual(cliArgs(job).map(withoutLimit), [
      "--mode",
      "auto",
      "--output-format",
      "json",
      "--disable-slash-commands",
      "--settings",
      join(folder, "settings.json"),
      "--log-file",
      join(folder, "cli.log"),
      "--model",
      "m1",
      `-p=${HOLD_RULE}\n\nfix it`,
    ]);
    assert.deepEqual(settingsOf(w, job), { allowNonWorkspaceAccess: false });
    assert.equal(job.fence, "unsandboxed auto");
    assert.match(status({ ...w.opts, jobId: job.id }).stdout, /^fence: unsandboxed auto$/m);
  });

  test("--unsandboxed is refused on a read-only run and for a name the provider does not declare", async () => {
    const w = world({ envelope: { status: "SUCCESS", response: "done" } });
    refusedBeforeStart(
      w,
      await run(granted(w, { use: "investigate", mode: undefined, unsandboxed: "auto" })),
      /^antigravity: refused: --unsandboxed needs a write run, and this run is read-only\n/,
    );
    refusedBeforeStart(
      w,
      await run(granted(w, { unsandboxed: "full" })),
      /^antigravity: refused: antigravity has no --unsandboxed "full"; it takes auto\n/,
    );
  });

  test("the auto-mode warning is a fallback notice only when agy's log for the run never applied auto mode", async () => {
    const applied = world({
      envelope: { status: "SUCCESS", response: "done" },
      stderr: AUTO_FALLBACK,
      log: "printmode.go:903 --mode auto is unavailable (rollout flag off)\nsilent auth succeeded\nSetCycleMode called: auto\n",
    });
    const ok = await run(granted(applied, { unsandboxed: "auto" }));
    assert.equal(ok.job.status, "ok");
    assert.deepEqual(ok.job.notices, [
      'the CLI warned "--mode auto is not available", but its log shows the mode was applied ("SetCycleMode called: auto")',
    ]);

    const fellBack = world({
      envelope: { status: "SUCCESS", response: "done" },
      stderr: AUTO_FALLBACK,
      log: "printmode.go:903 --mode auto is unavailable (rollout flag off)\n",
    });
    const fallback = await run(granted(fellBack, { unsandboxed: "auto" }));
    assert.equal(fallback.job.status, "ok", "a notice-level warning never changes the status");
    assert.deepEqual(fallback.job.notices, ["the CLI warned: --mode auto is not available"]);
    assert.match(fallback.stderr, /^notice: the CLI warned: --mode auto is not available$/m);
  });

  test("the auto-mode warning is no notice on the default fence, which never asks for auto", async () => {
    const w = world({ envelope: { status: "SUCCESS", response: "done" }, stderr: AUTO_FALLBACK });
    assert.deepEqual((await run(agy(w))).job.notices, []);
  });

  test("the command collects every --add-dir, refusing the first bad one before anything starts", () => {
    const env = cliEnv();
    const got = cli(
      ["run", "codex", "--use", "task", "--add-dir", scratch, "--add-dir", "relative/dir"],
      { env, cwd: scratch, input: "fix it" },
    );
    assert.equal(got.status, 2);
    assert.equal(got.stdout, 'codex: refused: --add-dir "relative/dir" is not an absolute path\n');
    const onReview = cli(["review", "codex", "--base", "main", "--add-dir", scratch], {
      env,
      cwd: scratch,
    });
    assert.equal(onReview.status, 2);
    assert.equal(onReview.stdout, "codex: failed (review: unknown option --add-dir)\n");
  });
});

describe("the antigravity_uses_task_mode userConfig option", () => {
  const ok = { envelope: { status: "SUCCESS", response: "done", conversation_id: "conv-1" } };
  test("the operator can lower task mode to read-only", async () => {
    const { job } = await run(
      agyOpts(world(ok), {
        use: "task",
        mode: "write",
        prompt: "fix it",
        operatorSettings: operatorSettings({ antigravity_uses_task_mode: "read-only" }),
      }),
    );
    assert.equal(job.mode, "read-only");
    assert.match(job.notices.join("\n"), /antigravity\.uses\.task\.mode is read-only/);
  });

  test("a personal file setting read-only wins over the operator mode", async () => {
    const { job } = await run(
      agyOpts(world(ok, { local: readOnly }), {
        use: "task",
        prompt: "fix it",
        operatorSettings: operatorSettings({ antigravity_uses_task_mode: "write" }),
      }),
    );
    assert.equal(job.mode, "read-only");
  });
});

describe("invalid operator settings", () => {
  test("an empty Codex investigate mode blocks a team write without restricting tasks", async () => {
    const w = world(
      { stdout: clean, final: "done" },
      { team: "schema: 1\ncodex:\n  uses:\n    investigate:\n      mode: write\n" },
    );
    const opts = {
      ...w.opts,
      operatorSettings: operatorSettings({ codex_uses_investigate_mode: "" }),
      prompt: "inspect",
    };
    const blocked = await run({ ...opts, use: "investigate" });
    assert.equal(blocked.code, 2, blocked.stdout);
    assert.match(blocked.stdout, /codex_uses_investigate_mode/);
    assert.deepEqual(w.calls(), []);
    const task = await run({ ...opts, use: "task" });
    assert.equal(task.job.mode, "write");
  });

  const unreadable = () => {
    throw new OptionsError("managed settings directory managed-settings.d cannot be read (EACCES)");
  };

  test("an unreadable managed-settings directory leaves options unset and blocks writes", () => {
    const got = operatorUserConfig({ ...operatorSettings({}), managed: unreadable });
    assert.deepEqual(got.userConfig, {});
    assert.match(got.problem, /EACCES.*userConfig layer is not read/);
    assert.match(got.writeProblem, /managed-settings\.d.*EACCES/);
  });

  test("both CLIs refuse writes but allow read-only runs when managed settings cannot be listed", async () => {
    for (const product of ["antigravity", "codex"]) {
      const w = world({
        envelope: { status: "SUCCESS", response: "done" },
        stdout: clean,
        final: "done",
      });
      const opts = {
        ...(product === "antigravity" ? agyOpts(w) : w.opts),
        operatorSettings: { ...operatorSettings({}), managed: unreadable },
        use: "task",
        prompt: "inspect",
      };
      const write = await run({ ...opts, mode: "write" });
      assert.equal(write.code, 2, write.stdout);
      assert.match(write.stdout, /managed-settings\.d.*EACCES/);
      assert.deepEqual(w.calls(), []);
      const read = await run({ ...opts, mode: "read-only" });
      assert.equal(read.code, 0, read.stdout);
      assert.equal(read.job.mode, "read-only");
      assert.match(read.stderr, /EACCES/);
    }
  });
});

describe("requests refused before a CLI starts", () => {
  test("a command named after an Object member is an unknown command", () => {
    const got = cli(["constructor"], { cwd: scratch });
    assert.equal(got.status, 2);
    assert.match(got.stderr, /^external-agents: constructor: unknown command\n/);
  });

  test("a diff-file review whose git diff fails is failed", async () => {
    const w = world({ envelope: { status: "SUCCESS", response: "No findings." } });
    gitRepo(w.cwd, { "a.txt": "two\n" });
    const blob = execFileSync("git", ["-C", w.cwd, "rev-parse", "HEAD:a.txt"], {
      encoding: "utf8",
    }).trim();
    rmSync(join(w.cwd, ".git", "objects", blob.slice(0, 2), blob.slice(2)), { force: true });
    rmSync(join(w.cwd, "a.txt"));
    const got = await review(agyOpts(w, { base: "main" }));
    assert.match(got.stdout, /^antigravity: failed \(git diff against main failed/);
    assert.equal(got.code, 1);
    assert.equal(launched(w, "--output-format").length, 0);
  });
});

describe("the time limit in the prompt", () => {
  const limitOf = (w) => launched(w)[0].stdin.split("\n\n").at(-1);
  const now = () => Date.UTC(2026, 11, 22, 10, 0, 0);

  test("a prompt ends with the configured limit and its deadline", async () => {
    const w = world(
      { stdout: clean, final: "done" },
      { local: "schema: 1\ncodex:\n  timeout_seconds: 600\n" },
    );
    await run({ ...w.opts, use: "task", prompt: "fix it", now });
    assert.match(
      limitOf(w),
      /^Time limit: this run is stopped 10 minutes after it starts, at 2026-12-22T10:10Z\. .*what is left\.$/,
    );
  });

  test("the limit follows the bundled default and names a short one in seconds", () => {
    assert.match(timeLimitLine(1800, now()), /30 minutes after it starts, at 2026-12-22T10:30Z/);
    assert.match(timeLimitLine(90, now()), /90 seconds after it starts/);
    assert.match(timeLimitLine(Number.MAX_SAFE_INTEGER, now()), /at 2027-01-16T/);
  });
});
