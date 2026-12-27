import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import {
  chmodSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { after } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

export const tests = dirname(dirname(fileURLToPath(import.meta.url)));
export const repoRootFrom = (dir) => {
  const raw = join(dir, "..", "..", "..");
  return raw.endsWith("/.dist/test-root") || raw.endsWith("\\.dist\\test-root")
    ? join(raw, "..", "..")
    : raw;
};
export const fixtures = join(tests, "fixtures");
export const fixture = (name) => readFileSync(join(fixtures, name), "utf8");
export const scratch = mkdtempSync(join(tmpdir(), "external-agents-runner-"));
after(() => rmSync(scratch, { recursive: true, force: true }));

export const fakeCodex = {
  path: process.execPath,
  args: [join(fixtures, "fake-codex.mjs")],
  shell: false,
};
export const fakeAgy = {
  path: process.execPath,
  args: [join(fixtures, "fake-agy.mjs")],
  shell: false,
};
export const fakeCmd = { path: join(fixtures, "fake-codex.cmd"), args: [], shell: true };

// Event shapes: the sample lines in https://learn.chatgpt.com/docs/non-interactive-mode.md and the
// item and status names in openai/codex codex-rs/exec/src/exec_events.rs, both read 2026-11-21.
export const events = (...list) => `${list.map((e) => JSON.stringify(e)).join("\n")}\n`;
export const THREAD = "00000000-0000-7000-8000-00000000000a";
export const opened = [{ type: "thread.started", thread_id: THREAD }, { type: "turn.started" }];
export const said = {
  type: "item.completed",
  item: { id: "item_0", type: "agent_message", text: "done" },
};
export const completed = { type: "turn.completed", usage: { input_tokens: 1, output_tokens: 1 } };
export const clean = events(...opened, said, completed);

export const noOperatorSettings = {
  install: { pluginId: null, name: null, userSettings: null },
  managed: () => [],
};
const pluginId = "external-agents@test-market";
export function operatorSettings(options, folder = mkdtempSync(join(scratch, "operator-"))) {
  const userSettings = join(folder, "settings.json");
  const text = JSON.stringify({ pluginConfigs: { [pluginId]: { options } } });
  writeFileSync(userSettings, text);
  return { install: { pluginId, name: "external-agents", userSettings }, managed: () => [] };
}

export const isolation = join(tests, "support", "no-operator-settings.mjs");
export const cli = (args, options) =>
  spawnSync(
    process.execPath,
    [
      "--import",
      pathToFileURL(isolation).href,
      join(tests, "..", "bin", "external-agents"),
      ...args,
    ],
    { encoding: "utf8", ...options },
  );
export const cliEnv = (dataDir = join(scratch, "external-agents-cli-data")) => ({
  ...process.env,
  CLAUDE_PLUGIN_DATA: dataDir,
});

export function world(scenario = {}, { local, team } = {}) {
  const root = mkdtempSync(join(scratch, "w-"));
  const cwd = join(root, "cwd");
  const dataDir = join(root, "data");
  const home = join(cwd, "docs", "conventions");
  mkdirSync(home, { recursive: true });
  mkdirSync(dataDir);
  if (local) writeFileSync(join(home, "external-agents.local.yaml"), local);
  if (team) writeFileSync(join(home, "external-agents.yaml"), team);
  const calls = join(root, "calls.jsonl");
  const set = (next) =>
    writeFileSync(join(root, "scenario.json"), JSON.stringify({ record: calls, ...next }));
  set(scenario);
  return {
    opts: {
      product: "codex",
      cwd,
      dataDir,
      binary: fakeCodex,
      warn: () => {},
      operatorSettings: noOperatorSettings,
      env: { ...process.env, FAKE_SCENARIO: join(root, "scenario.json") },
    },
    cwd,
    dataDir,
    set,
    calls: () =>
      existsSync(calls)
        ? readFileSync(calls, "utf8")
            .trim()
            .split("\n")
            .filter(Boolean)
            .map((l) => JSON.parse(l))
        : [],
  };
}
export const agyOpts = (w, extra) => ({
  ...w.opts,
  product: "antigravity",
  providersRoot: fixtures,
  binary: fakeAgy,
  model: "m1",
  ...extra,
});
export const withoutInstalledCLIs = (w) => ({
  ...w.opts.env,
  HOME: w.dataDir,
  LOCALAPPDATA: w.dataDir,
  APPDATA: w.dataDir,
  PATH: w.dataDir,
  Path: w.dataDir,
});

export function fakeLauncher(w, name, product = "codex", fake = fakeCodex) {
  const windows = process.platform === "win32";
  const dir = join(dirname(w.cwd), "tools");
  mkdirSync(dir, { recursive: true });
  const path = join(dir, windows ? `${name}.cmd` : name);
  const [script] = fake.args;
  writeFileSync(
    path,
    windows
      ? `@"${process.execPath}" "${script}" %*\r\n`
      : `#!/bin/sh\nexec "${process.execPath}" "${script}" "$@"\n`,
  );
  chmodSync(path, 0o755);
  return { path, yaml: `schema: 1\n${product}:\n  binary_path: "${path.replace(/\\/g, "/")}"\n` };
}
export const launched = (w, verb = "exec") => w.calls().filter((c) => c.argv[0] === verb);
export const cliArgs = (job) => job.argv.slice(2);
export const withoutLimit = (prompt) => prompt.replace(/\n\nTime limit: [^\n]+$/, "");

const WIDENING_FLAGS_IN_CODEX_EXEC_HELP =
  /dangerously|danger-full-access|approve-for-me|ignore-rules/;
export const assertNoBypass = (argv) =>
  assert.ok(!argv.some((a) => WIDENING_FLAGS_IN_CODEX_EXEC_HELP.test(a)), argv.join(" "));

export function gitRepo(cwd, files = { "a.txt": "two\n" }) {
  const g = (...args) =>
    execFileSync(
      "git",
      ["-C", cwd, "-c", "user.email=t@example.com", "-c", "user.name=t", ...args],
      { stdio: "ignore" },
    );
  g("init", "-q", "-b", "main");
  writeFileSync(join(cwd, "a.txt"), "one\n");
  g("add", "a.txt");
  g("commit", "-q", "-m", "base");
  g("branch", "a&b");
  g("checkout", "-q", "-b", "change");
  for (const [path, text] of Object.entries(files)) {
    mkdirSync(dirname(join(cwd, path)), { recursive: true });
    writeFileSync(join(cwd, path), text);
    g("add", path);
  }
  g("commit", "-q", "-m", "change");
}
