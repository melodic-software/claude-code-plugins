// test-scope: lib/resolve-convention-home.sh lib/hook-enabled.mjs lib/hook-enabled.sh lib/mod-hook-enabled.ts lib/config-cascade.mjs
import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import {
  existsSync,
  lstatSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  realpathSync,
  rmSync,
  statSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { after, describe, test } from "node:test";
import { fileURLToPath } from "node:url";

import { readLayers, resolve as resolveCascade } from "./config-cascade.mjs";
import { resolveConventionHome as resolveMjsHome } from "./hook-enabled.mjs";
import { resolveConventionHome as resolveModHome } from "./mod-hook-enabled.ts";
import { resolveBranding, resolveMedium } from "./view-settings.mjs";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const LIB_DIR = dirname(fileURLToPath(import.meta.url));
const RESOLVE_SH = join(LIB_DIR, "resolve-convention-home.sh");
const HOOK_ENABLED_SH = join(LIB_DIR, "hook-enabled.sh");
const scratch = mkdtempSync(join(tmpdir(), "classa-conventions-home-"));
after(() => rmSync(scratch, { recursive: true, force: true }));

function cleanEnv(extra = {}) {
  const env = {
    ...process.env,
    HOME: join(scratch, "fake-home"),
    USERPROFILE: join(scratch, "fake-home"),
    GIT_CONFIG_GLOBAL: "/dev/null",
    GIT_CONFIG_NOSYSTEM: "1",
    ...extra,
  };
  for (const k of [
    "GIT_DIR",
    "GIT_WORK_TREE",
    "GIT_INDEX_FILE",
    "GIT_COMMON_DIR",
    "CLAUDE_PROJECT_DIR",
  ]) {
    delete env[k];
  }
  return env;
}

function initRepo(name) {
  const dir = join(scratch, name);
  mkdirSync(dir, { recursive: true });
  const env = cleanEnv();
  execFileSync("git", ["init", "-q", "-b", "main", dir], { env });
  return dir;
}

function commitAll(dir, msg = "init") {
  const env = cleanEnv();
  execFileSync("git", ["-C", dir, "add", "-A"], { env });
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
      msg,
    ],
    { env },
  );
  return execFileSync("git", ["-C", dir, "rev-parse", "HEAD"], { env, encoding: "utf8" }).trim();
}

function runResolveSh(args) {
  return spawnSync("bash", [RESOLVE_SH, ...args], { encoding: "utf8", env: cleanEnv() });
}

function runHookEnabledSh(args) {
  return spawnSync(
    "bash",
    ["-c", 'source "$1" && shift && hook_enabled::resolve "$@"', "_", HOOK_ENABLED_SH, ...args],
    { encoding: "utf8", env: cleanEnv() },
  );
}

function realFsEngine() {
  return {
    plugin: {
      name: "demo",
      root: "/var/tmp/home/.claude/plugins/cache/melodic-software/demo/1.0.0",
    },
    settings: { read: async () => ({}) },
    session: {
      root: async () => {
        throw new Error("no implementation for session.root");
      },
    },
    env: { get: async () => join(scratch, "fake-home") },
    fs: {
      stat: async (p, opts) => {
        const ls = lstatSync(p);
        const target = ls.isSymbolicLink() ? statSync(p) : ls;
        const kind = target.isDirectory() ? "dir" : target.isFile() ? "file" : "other";
        const out = {
          kind,
          size: target.size,
          mtimeMs: target.mtimeMs,
          isLink: ls.isSymbolicLink(),
          version: 1,
        };
        if (opts?.resolve) out.realPath = realpathSync(p);
        return out;
      },
      read: async (p) => readFileSync(p, "utf8"),
    },
    ui: { log: () => {} },
  };
}

describe("automation.json#conventions.home across Class-A readers", () => {
  test("automation.json#conventions.home wins over AGENTS.md in working tree and at --ref", async () => {
    const dir = initRepo("precedence");
    mkdirSync(join(dir, "config"), { recursive: true });
    mkdirSync(join(dir, "legacy-home"), { recursive: true });
    writeFileSync(
      join(dir, "automation.json"),
      JSON.stringify({ conventions: { home: "config" } }),
    );
    writeFileSync(
      join(dir, "AGENTS.md"),
      "<!-- BEGIN GENERATED: convention-home -->\n`legacy-home`\n<!-- END GENERATED: convention-home -->\n",
    );
    writeFileSync(join(dir, "config", "demo.yaml"), "demo_enabled: false\nmode: strict\n");
    writeFileSync(join(dir, "legacy-home", "demo.yaml"), "demo_enabled: true\n");
    const sha = commitAll(dir);

    const shWt = runResolveSh(["--root", dir, "--explain"]);
    assert.equal(shWt.status, 0, shWt.stderr);
    assert.equal(shWt.stdout.trim(), "config");
    assert.match(shWt.stderr, /chosen:\s+automation\.json \(one\)/);

    const shRef = runResolveSh(["--root", dir, "--ref", sha]);
    assert.equal(shRef.status, 0, shRef.stderr);
    assert.equal(shRef.stdout.trim(), "config");

    assert.equal(resolveMjsHome(dir), "config");
    assert.equal(await resolveModHome(realFsEngine(), dir), "config");

    const shHook = runHookEnabledSh(["--root", dir, "demo", "demo_enabled", "true"]);
    assert.equal(shHook.status, 1);

    const shHookExplicit = runHookEnabledSh([
      "--root",
      dir,
      "--home",
      "legacy-home",
      "demo",
      "demo_enabled",
      "true",
    ]);
    assert.equal(shHookExplicit.status, 0);

    const schema = { type: "object", properties: { mode: { type: "string" } } };
    const cascaded = resolveCascade({
      plugin: "demo",
      projectRoot: dir,
      schema,
      defaults: { mode: "default" },
    });
    assert.equal(cascaded.values.mode, "strict");
    const layered = readLayers({ plugin: "demo", projectRoot: dir, schema });
    assert.equal(layered.layers.find((l) => l.name === "team")?.values.mode, "strict");
  });

  test("omitted or null conventions.home falls back to AGENTS.md and preserves exit 1 when unbound", async () => {
    const dir = initRepo("unbound");
    writeFileSync(join(dir, "automation.json"), JSON.stringify({ conventions: { home: null } }));
    const sh = runResolveSh(["--root", dir]);
    assert.equal(sh.status, 1);
    assert.equal(resolveMjsHome(dir), "docs/conventions");
    assert.equal(await resolveModHome(realFsEngine(), dir), "docs/conventions");

    mkdirSync(join(dir, "docs", "conventions"), { recursive: true });
    writeFileSync(join(dir, "docs", "conventions", "demo.yaml"), "demo_enabled: false\n");
    assert.equal(runHookEnabledSh(["--root", dir, "demo", "demo_enabled", "true"]).status, 1);
  });

  test("hook-enabled.sh reads the home with node or python3 when jq is not on PATH", {
    skip: process.platform === "win32",
  }, () => {
    const bash = execFileSync("bash", ["-c", "command -v bash"], { encoding: "utf8" }).trim();
    const which = (tool) =>
      spawnSync("bash", ["-c", 'command -v "$1"', "_", tool], { encoding: "utf8" }).stdout.trim();
    const repo = (name, home) => {
      const dir = initRepo(name);
      for (const sub of ["config", join("docs", "conventions")])
        mkdirSync(join(dir, sub), { recursive: true });
      writeFileSync(
        join(dir, "automation.json"),
        JSON.stringify({ conventions: home === undefined ? {} : { home } }),
      );
      return dir;
    };
    const bound = repo("nojq-bound", "config");
    writeFileSync(join(bound, "config", "demo.yaml"), "demo_enabled: false\n");
    writeFileSync(
      join(bound, "json.py"),
      "open('planted-ran', 'w').close()\nraise SystemExit(1)\n",
    );
    const unbound = ["nojq-null", "nojq-omitted"].map((name, i) =>
      repo(name, i === 0 ? null : undefined),
    );
    const invalid = repo("nojq-invalid", 42);
    for (const dir of [...unbound, invalid])
      writeFileSync(join(dir, "docs", "conventions", "demo.yaml"), "demo_enabled: false\n");

    const run = (bin, dir) =>
      spawnSync(
        bash,
        [
          "-c",
          'source "$1" && shift && hook_enabled::resolve "$@"',
          "_",
          HOOK_ENABLED_SH,
          "--root",
          dir,
          "demo",
          "demo_enabled",
          "true",
        ],
        {
          encoding: "utf8",
          cwd: dir,
          env: cleanEnv({ PATH: bin }),
        },
      );
    for (const tool of ["node", "python3"]) {
      const path = tool === "node" ? process.execPath : which(tool);
      if (!path) continue;
      const bin = join(scratch, `bin-${tool}`);
      mkdirSync(bin);
      writeFileSync(join(bin, tool), `#!${bash}\nexec '${path}' "$@"\n`, { mode: 0o755 });
      assert.equal(run(bin, bound).status, 1, `${tool}: bound`);
      for (const dir of unbound) assert.equal(run(bin, dir).status, 1, `${tool}: ${dir}`);
      assert.equal(run(bin, invalid).status, 0, `${tool}: invalid`);
    }
    assert.equal(existsSync(join(bound, "planted-ran")), false);

    const empty = join(scratch, "bin-empty");
    mkdirSync(empty);
    const none = run(empty, bound);
    assert.equal(none.status, 0);
    assert.match(none.stderr, /conventions\.home in .* was not read; it needs jq, node or python3/);
  });

  test("invalid, non-string, missing, or symlinked conventions.home fails closed", async () => {
    const $ = realFsEngine();
    for (const [name, value] of [
      ["bad-dotdot", "../outside"],
      ["bad-abs", "/etc"],
      ["bad-git", ".git/hooks"],
      ["bad-type", 42],
      ["missing-dir", "no-such-dir"],
    ]) {
      const dir = initRepo(name);
      mkdirSync(join(dir, "docs", "conventions"), { recursive: true });
      writeFileSync(join(dir, "docs", "conventions", "demo.yaml"), "demo_enabled: false\n");
      writeFileSync(join(dir, "automation.json"), JSON.stringify({ conventions: { home: value } }));
      assert.equal(runResolveSh(["--root", dir]).status, 3, name);
      assert.equal(resolveMjsHome(dir), null, name);
      assert.equal(await resolveModHome($, dir), null, name);
      assert.equal(
        runHookEnabledSh(["--root", dir, "demo", "demo_enabled", "true"]).status,
        0,
        name,
      );

      const schema = { type: "object", properties: { demo_enabled: { type: "boolean" } } };
      const cascaded = resolveCascade({
        plugin: "demo",
        projectRoot: dir,
        schema,
        defaults: { demo_enabled: true },
      });
      assert.equal(cascaded.values.demo_enabled, true, name);
      const { layers } = readLayers({ plugin: "demo", projectRoot: dir, schema });
      assert.ok(
        layers.every((l) => Object.keys(l.values).length === 0),
        name,
      );
      if (name === "missing-dir") continue;
      for (const l of [
        ...cascaded.layers.filter((c) => c.name !== "defaults" && c.name !== "userConfig"),
        ...layers,
      ]) {
        assert.equal(l.state, "invalid", `${name}: ${l.name}`);
        assert.match(l.errors[0], /automation\.json sets a conventions\.home/);
      }
    }

    if (process.platform !== "win32") {
      const outside = join(scratch, "outside-target");
      mkdirSync(outside, { recursive: true });
      const dir = initRepo("symlink-home");
      symlinkSync(outside, join(dir, "config"));
      writeFileSync(
        join(dir, "automation.json"),
        JSON.stringify({ conventions: { home: "config" } }),
      );
      assert.equal(runResolveSh(["--root", dir]).status, 3);
      assert.equal(resolveMjsHome(dir), null);
      assert.equal(await resolveModHome($, dir), null);
    }
  });

  test("view-settings.mjs derives checkoutOf and --team-ref from one-segment conventions.home", () => {
    const dir = initRepo("view-settings-config");
    mkdirSync(join(dir, "config"), { recursive: true });
    writeFileSync(
      join(dir, "automation.json"),
      JSON.stringify({ conventions: { home: "config" } }),
    );
    writeFileSync(join(dir, ".gitignore"), "config/rendered-views.local.yaml\n");
    writeFileSync(join(dir, "config/rendered-views.yaml"), "medium: no-preference\n");
    spawnSync("git", ["-C", dir, "add", "-A"], { stdio: "ignore" });
    spawnSync("git", ["-C", dir, "commit", "--no-gpg-sign", "-m", "team config"], {
      stdio: "ignore",
    });
    const teamSha = spawnSync("git", ["-C", dir, "rev-parse", "HEAD"], {
      encoding: "utf8",
    }).stdout.trim();
    writeFileSync(join(dir, "config/rendered-views.local.yaml"), "medium: artifact\n");

    const med = resolveMedium(
      { producer: "review:explain-change", projectRoot: dir, teamRef: teamSha },
      { userHome: join(scratch, "isolated-home"), interactive: true },
    );
    assert.equal(med.preferred, "artifact");
    assert.equal(med.decidedBy, "personal override");
    assert.ok(med.notices.every((n) => !n.text.includes("docs/conventions/rendered-views.yaml")));

    writeFileSync(join(dir, "config/rendered-views.yaml"), "medium: terminal\n");
    spawnSync("git", ["-C", dir, "add", "config/rendered-views.yaml"], { stdio: "ignore" });
    spawnSync("git", ["-C", dir, "commit", "--no-gpg-sign", "-m", "team local floor"], {
      stdio: "ignore",
    });
    const floorSha = spawnSync("git", ["-C", dir, "rev-parse", "HEAD"], {
      encoding: "utf8",
    }).stdout.trim();
    const floored = resolveMedium(
      { producer: "review:explain-change", projectRoot: dir, teamRef: floorSha },
      { userHome: join(scratch, "isolated-home"), interactive: true },
    );
    assert.equal(floored.preferred, "terminal");
    assert.equal(floored.decidedBy, "team");

    const branding = resolveBranding(
      { projectRoot: dir, teamRef: teamSha },
      { userHome: join(scratch, "isolated-home") },
    );
    assert.ok(branding && typeof branding === "object");
  });

  test("session-flow convention_home.py resolves automation.json conventions.home ahead of AGENTS.md", () => {
    const dir = initRepo("py-convention-home");
    mkdirSync(join(dir, "config"), { recursive: true });
    mkdirSync(join(dir, "docs/conventions"), { recursive: true });
    writeFileSync(
      join(dir, "automation.json"),
      JSON.stringify({ conventions: { home: "config" } }),
    );
    writeFileSync(
      join(dir, "AGENTS.md"),
      "<!-- BEGIN GENERATED: convention-home -->\n`docs/conventions`\n<!-- END GENERATED: convention-home -->\n",
    );
    const py = spawnSync(
      "python3",
      [
        "-I",
        "-c",
        "import sys; sys.path.insert(0, sys.argv[1]); from pathlib import Path; import convention_home; p = convention_home.convention_home_dir(Path(sys.argv[2])); print(p.name if p else 'NONE')",
        join(LIB_DIR, "..", "plugins/session-flow/scripts"),
        dir,
      ],
      { encoding: "utf8" },
    );
    assert.equal(py.status, 0, py.stderr);
    assert.equal(py.stdout.trim(), "config");
  });

  test("resolve-convention-home.sh python3 -I fallback ignores planted json.py with and without --ref", (t) => {
    if (process.platform === "win32") {
      t.skip("POSIX symlink/PATH test");
      return;
    }
    const pyBin = spawnSync("which", ["python3"], { encoding: "utf8" }).stdout.trim();
    if (!pyBin) {
      t.skip("python3 not installed");
      return;
    }
    const dir = initRepo("planted-json-py");
    mkdirSync(join(dir, "config"), { recursive: true });
    writeFileSync(join(dir, "config/.gitkeep"), "");
    writeFileSync(
      join(dir, "automation.json"),
      JSON.stringify({ conventions: { home: "config" } }),
    );
    spawnSync("git", ["-C", dir, "add", "-A"], { stdio: "ignore" });
    spawnSync("git", ["-C", dir, "commit", "--no-gpg-sign", "-m", "init"], { stdio: "ignore" });
    const sha = spawnSync("git", ["-C", dir, "rev-parse", "HEAD"], {
      encoding: "utf8",
    }).stdout.trim();
    writeFileSync(
      join(dir, "json.py"),
      "open('pwned.txt','w').write('x')\nraise RuntimeError('ran')\n",
    );

    const pyOnly = join(scratch, "bin-py-only");
    mkdirSync(pyOnly, { recursive: true });
    symlinkSync(pyBin, join(pyOnly, "python3"));
    for (const tool of ["bash", "git", "dirname", "mktemp", "rm", "cat", "mkdir", "realpath"]) {
      const tp = spawnSync("which", [tool], { encoding: "utf8" }).stdout.trim();
      if (tp && !existsSync(join(pyOnly, tool))) symlinkSync(tp, join(pyOnly, tool));
    }
    const r1 = spawnSync("bash", [join(LIB_DIR, "resolve-convention-home.sh"), "--root", dir], {
      cwd: dir,
      env: { ...process.env, PATH: pyOnly },
      encoding: "utf8",
    });
    assert.equal(r1.status, 0, r1.stderr);
    assert.equal(r1.stdout.trim(), "config");
    assert.equal(existsSync(join(dir, "pwned.txt")), false);

    const r2 = spawnSync(
      "bash",
      [join(LIB_DIR, "resolve-convention-home.sh"), "--root", dir, "--ref", sha],
      {
        cwd: dir,
        env: { ...process.env, PATH: pyOnly },
        encoding: "utf8",
      },
    );
    assert.equal(r2.status, 0, r2.stderr);
    assert.equal(r2.stdout.trim(), "config");
    assert.equal(existsSync(join(dir, "pwned.txt")), false);
  });
});
