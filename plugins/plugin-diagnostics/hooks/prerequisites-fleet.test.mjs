import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  chmodSync,
  copyFileSync,
  existsSync,
  mkdirSync,
  readFileSync,
  writeFileSync,
} from "node:fs";
import path from "node:path";
import process from "node:process";
import { describe, test } from "node:test";
import { fileURLToPath } from "node:url";

import { tempDir } from "#lib/test-tmp.mjs";

import { main, planProbes } from "./prerequisites-fleet.mjs";

const here = path.dirname(fileURLToPath(import.meta.url));
const lib = path.join(here, "..", "lib");
const checkerFiles = ["prerequisites.mjs", "prerequisites-manifest.mjs"];
const copyChecker = (root) => {
  for (const file of checkerFiles) copyFileSync(path.join(lib, file), path.join(root, "lib", file));
};
const posix = process.platform !== "win32";

function fleet({ plugins, enabled, pluginConfigs = {} }) {
  const config = tempDir("prereq-fleet-");
  const rootOf = (name, version = "1.0.0") =>
    path.join(config, "plugins", "cache", "mkt", name, version);
  const installed = {};
  for (const p of plugins) {
    const root = rootOf(p.name);
    mkdirSync(path.join(root, ".claude-plugin"), { recursive: true });
    mkdirSync(path.join(root, "lib"));
    copyChecker(root);
    writeFileSync(
      path.join(root, ".claude-plugin", "plugin.json"),
      JSON.stringify({ name: p.name, userConfig: p.userConfig ?? {} }),
    );
    const manifest = {
      ...(p.sessionProbe && { session_probe: p.sessionProbe }),
      requires: [
        {
          id: `${p.name}-tool`,
          kind: "cli",
          need: "required",
          for: ["hook:run.sh"],
          detect: { any: [`${p.name}-absent-tool-x9`] },
          degrade: `Without it the ${p.name} hook skips.`,
          install: { docs: "https://example.com/install" },
          check: `/${p.name}:check`,
        },
      ],
    };
    writeFileSync(path.join(root, "prerequisites.json"), JSON.stringify(manifest));
    installed[`${p.name}@mkt`] = [{ scope: "user", installPath: root }];
  }
  mkdirSync(path.join(config, "plugins"), { recursive: true });
  writeFileSync(
    path.join(config, "plugins", "installed_plugins.json"),
    JSON.stringify({ plugins: installed }),
  );
  const enabledPlugins = Object.fromEntries(
    (enabled ?? plugins.map((p) => p.name)).map((n) => [`${n}@mkt`, true]),
  );
  writeFileSync(
    path.join(config, "settings.json"),
    JSON.stringify({ enabledPlugins, pluginConfigs }),
  );
  const ownRoot = rootOf("plugin-diagnostics");
  mkdirSync(ownRoot, { recursive: true });
  const bin = path.join(config, "bin");
  mkdirSync(bin);
  writeFileSync(path.join(bin, "claude"), `#!/bin/sh\n: >"${path.join(config, "claude-ran")}"\n`);
  chmodSync(path.join(bin, "claude"), 0o755);
  const run = (session = "s1", env = {}, managed = []) =>
    main({
      env: { PATH: bin, HOME: config, ...env },
      input: JSON.stringify({ session_id: session, hook_event_name: "SessionStart" }),
      ownRoot,
      managed,
    });
  return { config, rootOf, run };
}

const gated = (name) => ({
  name,
  sessionProbe: { run_if_unset_or_true: "DEMO_ENABLED" },
  userConfig: { demo_enabled: { type: "boolean", default: true } },
});

describe("prerequisites-fleet", {
  skip: !posix && "the claude stub is a POSIX shell script",
}, () => {
  test("two enabled plugins' notices print as one message, and no claude process starts", async () => {
    const f = fleet({ plugins: [gated("alpha"), { name: "beta", sessionProbe: {} }] });
    const message = await f.run();
    assert.match(message, /^alpha: alpha-tool not on the hook PATH/);
    const beta = f.rootOf("beta");
    const cmd = `node "${beta}/lib/prerequisites.mjs" check "${beta}"`;
    assert.ok(
      message.endsWith(
        `\nbeta: beta-tool not on the hook PATH. Without it the beta hook skips. Install (docs: https://example.com/install). Hooks read Claude Code's PATH, not your shell profile. No further notice this session; diagnose with: ${cmd}`,
      ),
      message,
    );
    assert.equal(existsSync(path.join(f.config, "claude-ran")), false);
  });

  test("a notice's command, run as printed, reports the missing tool as FAIL", async () => {
    const f = fleet({ plugins: [{ name: "beta", sessionProbe: {} }] });
    const r = spawnSync("bash", ["-c", (await f.run()).split("diagnose with: ")[1]], {
      encoding: "utf8",
    });
    assert.equal(r.status, 1, r.stderr);
    assert.match(r.stdout, /^FAIL {2}beta-tool \(cli, required\): /m);
  });

  test("a plugin that does not declare session_probe is not probed", async () => {
    const f = fleet({ plugins: [{ name: "alpha" }] });
    assert.equal(await f.run(), "");
  });

  test("a plugin that is installed but not enabled is not probed", async () => {
    const f = fleet({ plugins: [gated("alpha")], enabled: [] });
    assert.equal(await f.run(), "");
  });

  for (const [label, value] of [
    ["a JSON boolean", false],
    ["a string", "false"],
  ]) {
    test(`a kill switch set to false as ${label} in pluginConfigs skips the plugin`, async () => {
      const f = fleet({
        plugins: [gated("alpha"), gated("beta")],
        pluginConfigs: { "alpha@mkt": { options: { demo_enabled: value } } },
      });
      const message = await f.run();
      assert.doesNotMatch(message, /alpha:/);
      assert.match(message, /^beta: /);
    });
  }

  test("a kill switch set to true runs the probe", async () => {
    const f = fleet({
      plugins: [gated("alpha")],
      pluginConfigs: { "alpha@mkt": { options: { demo_enabled: true } } },
    });
    assert.match(await f.run(), /^alpha: /);
  });

  test("an unset kill switch whose declared default is false skips the plugin", async () => {
    const off = {
      ...gated("alpha"),
      userConfig: { demo_enabled: { type: "boolean", default: false } },
    };
    const f = fleet({ plugins: [off] });
    assert.equal(await f.run(), "");
  });

  test("the latch lands in the probed plugin's own data directory, so the session hears it once", async () => {
    const f = fleet({ plugins: [gated("alpha")] });
    assert.match(await f.run("s7"), /^alpha: /);
    const marker = path.join(
      f.config,
      "plugins",
      "data",
      "alpha-mkt",
      "skip-notices",
      "alpha-alpha-tool.s7.user",
    );
    assert.ok(existsSync(marker), marker);
    assert.equal(await f.run("s7"), "");
    assert.match(await f.run("s8"), /^alpha: /);
  });

  test("the install record of the current project wins over another project's and over the user record", async () => {
    const f = fleet({ plugins: [gated("alpha")] });
    const current = f.rootOf("alpha");
    const other = f.rootOf("alpha", "0.9.0");
    mkdirSync(path.join(other, "lib"), { recursive: true });
    copyChecker(other);
    writeFileSync(path.join(other, "prerequisites.json"), JSON.stringify({ requires: [] }));
    const projA = tempDir("prereq-fleet-a-");
    const projB = tempDir("prereq-fleet-b-");
    const records = [
      { scope: "user", installPath: other },
      { scope: "local", projectPath: projA, installPath: current },
      { scope: "local", projectPath: projB, installPath: other },
    ];
    writeFileSync(
      path.join(f.config, "plugins", "installed_plugins.json"),
      JSON.stringify({ plugins: { "alpha@mkt": records } }),
    );
    assert.match(await f.run("p1", { CLAUDE_PROJECT_DIR: projA }), /^alpha: /);
    assert.equal(await f.run("p2", { CLAUDE_PROJECT_DIR: projB }), "");
  });

  test("a plugin a managed policy disables is not probed, and an unreadable managed file probes nothing", async () => {
    const f = fleet({ plugins: [gated("alpha"), gated("beta")] });
    const dir = tempDir("prereq-fleet-managed-");
    const policy = path.join(dir, "managed-settings.json");
    writeFileSync(policy, JSON.stringify({ enabledPlugins: { "alpha@mkt": false } }));
    const message = await f.run("m1", {}, [policy]);
    assert.doesNotMatch(message, /alpha:/);
    assert.match(message, /^beta: /);
    writeFileSync(policy, "{ not json");
    assert.equal(await f.run("m2", {}, [policy]), "");
  });

  test("the hook prints one systemMessage document and exits 0", () => {
    const f = fleet({ plugins: [gated("alpha")] });
    const r = spawnSync(process.execPath, [path.join(here, "prerequisites-fleet.mjs")], {
      input: JSON.stringify({ session_id: "cli-1" }),
      env: { PATH: path.join(f.config, "bin"), HOME: f.config, CLAUDE_CONFIG_DIR: f.config },
      encoding: "utf8",
    });
    assert.equal(r.status, 0);
    const lines = r.stdout.trim().split("\n");
    assert.equal(lines.length, 1);
    assert.match(JSON.parse(lines[0]).systemMessage, /^alpha: alpha-tool not on the hook PATH/);
  });

  test("hooks.json runs both session-start notices synchronously, so the user sees them", () => {
    const hooks = JSON.parse(readFileSync(path.join(here, "hooks.json"), "utf8")).hooks
      .SessionStart;
    const nodeNotice = hooks
      .flatMap((entry) => entry.hooks)
      .find((h) => h.command.includes("node-notice"));
    const prereqFleet = hooks
      .flatMap((entry) => entry.hooks)
      .find((h) => h.command.includes("prerequisites-fleet.mjs"));
    assert.ok(nodeNotice && prereqFleet);
    assert.equal(Boolean(nodeNotice.async), false);
    assert.equal(Boolean(prereqFleet.async), false);
  });

  test("forwards CLAUDE_PLUGIN_OPTION_GIT_HOOKS_AUTO_REFRESH=true only when configured true for a plugin", async () => {
    const f = fleet({
      plugins: [
        {
          ...gated("alpha"),
          userConfig: {
            demo_enabled: { type: "boolean", default: true },
            git_hooks_auto_refresh: { type: "boolean", default: false },
          },
        },
        {
          ...gated("beta"),
          userConfig: {
            demo_enabled: { type: "boolean", default: true },
            git_hooks_auto_refresh: { type: "boolean", default: false },
          },
        },
      ],
      pluginConfigs: { "alpha@mkt": { options: { git_hooks_auto_refresh: true } } },
    });
    const alphaRoot = f.rootOf("alpha");
    const betaRoot = f.rootOf("beta");
    const planned = planProbes([alphaRoot, betaRoot], f.config, [], {
      PATH: path.join(f.config, "bin"),
      HOME: f.config,
    });
    assert.equal(
      planned.find((p) => p.root === alphaRoot).env.CLAUDE_PLUGIN_OPTION_GIT_HOOKS_AUTO_REFRESH,
      "true",
    );
    assert.equal(
      planned.find((p) => p.root === betaRoot).env.CLAUDE_PLUGIN_OPTION_GIT_HOOKS_AUTO_REFRESH,
      undefined,
    );
  });

  test("a crashing prerequisite probe emits a diagnostic notice instead of resolving silently", async () => {
    const f = fleet({ plugins: [{ name: "broken", sessionProbe: {} }] });
    const brokenRoot = f.rootOf("broken");
    writeFileSync(
      path.join(brokenRoot, "lib", "prerequisites.mjs"),
      'process.stderr.write("boom syntax\\n"); process.exit(2);\n',
    );
    const message = await f.run("crash-1");
    assert.match(
      message,
      /plugin-diagnostics: prerequisite probe for broken exited 2: boom syntax\./,
    );
  });

  test("a crash notice names the error, not the path and source line Node prints first", async () => {
    const f = fleet({ plugins: [{ name: "thrower", sessionProbe: {} }] });
    const nodeCrash = [
      `file:///${"long-cache-path/".repeat(40)}prerequisites.mjs:12`,
      `  throw new TypeError("boom"); // ${"x".repeat(200)}`,
      "        ^",
      "",
      "TypeError: boom",
      "    at main (prerequisites.mjs:12:9)",
    ].join("\n");
    writeFileSync(
      path.join(f.rootOf("thrower"), "lib", "prerequisites.mjs"),
      `process.stderr.write(${JSON.stringify(nodeCrash)}); process.exitCode = 1;\n`,
    );
    const message = await f.run("crash-2");
    assert.match(message, /probe for thrower exited 1: TypeError: boom\./);
    assert.doesNotMatch(message, /long-cache-path/);
  });

  for (const [label, chunks, detail] of [
    [
      "an error line after more stderr than the capture holds",
      [`${"noise ".repeat(20)}\n`.repeat(100), "TypeError: late\n"],
      "TypeError: late",
    ],
    [
      "an error line split across chunks",
      ["warming up\nTypeEr", "ror: spl", "it here\n    at main\n"],
      "TypeError: split here",
    ],
    [
      "an error line before more stack than the capture holds",
      ["RangeError: early\n", "    at frame (file.mjs:1:1)\n".repeat(400)],
      "RangeError: early",
    ],
  ]) {
    test(`a crash notice names ${label}`, async () => {
      const f = fleet({ plugins: [{ name: "chunky", sessionProbe: {} }] });
      writeFileSync(
        path.join(f.rootOf("chunky"), "lib", "prerequisites.mjs"),
        `for (const chunk of ${JSON.stringify(chunks)}) {
          await new Promise((done) => process.stderr.write(chunk, done));
          await new Promise((done) => setTimeout(done, 50));
        }
        process.exitCode = 1;\n`,
      );
      assert.equal(
        await f.run("chunks"),
        `plugin-diagnostics: prerequisite probe for chunky exited 1: ${detail}.`,
      );
    });
  }

  test("stderr with no error line is reported by its end, in at most 160 characters", async () => {
    const f = fleet({ plugins: [{ name: "wordy", sessionProbe: {} }] });
    writeFileSync(
      path.join(f.rootOf("wordy"), "lib", "prerequisites.mjs"),
      'process.stderr.write("x".repeat(9000) + "\\n" + "y ".repeat(3000) + "\\nlast words\\n"); process.exitCode = 1;\n',
    );
    const [, detail] = /exited 1: (.*)\.$/.exec(await f.run("wordy-1"));
    assert.ok(detail.endsWith("y last words"), detail);
    assert.ok(detail.length <= 160, String(detail.length));
  });
});
