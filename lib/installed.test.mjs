import { strict as assert } from "node:assert";
import { spawnSync } from "node:child_process";
import { mkdirSync, writeFileSync } from "node:fs";
import { delimiter, join } from "node:path";
import { test } from "node:test";

import { claudeLists, installed } from "./installed.mjs";
import { tempDir } from "./test-tmp.mjs";

const scratch = tempDir("installed-lib-");
const BASE = { pluginRoot: scratch, home: scratch, projectDir: scratch, projectMcpServers: [] };

const ROWS = [{ id: "dovetail", kind: "mcp", detect: "dovetail", account: "login" }];
function run(pluginList, mcpText = "dovetail: https://mcp.example.test (HTTP) - ✔ Connected\n") {
  let mcpCalls = 0;
  const result = installed(ROWS, {
    ...BASE,
    pluginList,
    mcpList: () => {
      mcpCalls++;
      return mcpText;
    },
  });
  return { result, mcpCalls };
}

test("the MCP reader is not called when the plugin reader returns an Error", () => {
  const { result, mcpCalls } = run(() => new Error("claude plugin list --json failed: exit 1"));
  assert.equal(mcpCalls, 0);
  assert.equal(result.installed, null);
  assert.equal(result.reason, "claude plugin list --json failed: exit 1");
});

test("the MCP reader is not called when the plugin list is unparsable", () => {
  const { result, mcpCalls } = run(() => "{not json");
  assert.equal(mcpCalls, 0);
  assert.equal(result.installed, null);
  assert.match(result.reason, /^unreadable plugin list/);
});

test("a parsed plugin list reads the MCP list once and detects a connected server", () => {
  const { result, mcpCalls } = run(() => "[]");
  assert.equal(mcpCalls, 1);
  assert.deepEqual(result.installed, ["dovetail"]);
  assert.deepEqual(result.reachable, { dovetail: true });
});

test("an MCP reader Error nulls installed with its message", () => {
  const { result, mcpCalls } = run(() => "[]", new Error("claude mcp list failed: exit 2"));
  assert.equal(mcpCalls, 1);
  assert.equal(result.installed, null);
  assert.equal(result.reason, "claude mcp list failed: exit 2");
});

const ROUTE = {
  id: "expo@claude-plugins-official",
  kind: "plugin",
  detect: "expo@claude-plugins-official",
  account: "none",
};
const withPlugins = (ids, vendorCopies, records = []) =>
  installed([ROUTE], {
    ...BASE,
    pluginList: () =>
      JSON.stringify([...records, ...ids.map((id) => ({ id, scope: "user", enabled: true }))]),
    mcpList: () => "",
    ...(vendorCopies && { vendorCopies }),
  });

test("a plugin of the same name from another marketplace is uncertain, not installed", () => {
  const result = withPlugins(["expo@someone-else"]);
  assert.deepEqual(result.installed, []);
  assert.deepEqual(result.uncertain, {
    [ROUTE.id]: "expo is installed as expo@someone-else, not expo@claude-plugins-official",
  });
});

test("the vendor's own copy of a plugin counts as installed", () => {
  const copies = { [ROUTE.detect]: ["expo@expo-plugins"] };
  const result = withPlugins(["expo@expo-plugins"], copies);
  assert.deepEqual(result.installed, [ROUTE.id]);
  assert.equal(result.uncertain, undefined);
  assert.deepEqual(withPlugins(["expo@someone-else"], copies).installed, []);
});

test("the exact plugin is installed whatever else shares its name, and an absent one is not uncertain", () => {
  const both = withPlugins(["expo@someone-else", ROUTE.detect]);
  assert.deepEqual(both.installed, [ROUTE.id]);
  assert.equal(both.uncertain, undefined);
  assert.equal(withPlugins([]).uncertain, undefined);
});

test("a sibling of the same name in this plugin's own marketplace is not uncertain", () => {
  const self = { id: "router@our-market", scope: "user", enabled: true, installPath: scratch };
  assert.equal(withPlugins(["expo@our-market"], undefined, [self]).uncertain, undefined);
  assert.ok(withPlugins(["expo@someone-else"], undefined, [self]).uncertain[ROUTE.id]);
});

test("on Windows the claude lookup skips the project folder", {
  skip: process.platform === "win32",
}, () => {
  const dir = tempDir("claude-lists-");
  const shell = join(dir, "shell");
  writeFileSync(shell, '#!/bin/sh\nprintf %s "$NoDefaultCurrentDirectoryInExePath"\n', {
    mode: 0o755,
  });
  const { comspec } = process.env;
  const platform = Object.getOwnPropertyDescriptor(process, "platform");
  process.env.comspec = shell;
  Object.defineProperty(process, "platform", { ...platform, value: "win32" });
  try {
    assert.equal(claudeLists({ projectDir: dir }).pluginList(), "1");
  } finally {
    Object.defineProperty(process, "platform", platform);
    if (comspec === undefined) delete process.env.comspec;
    else process.env.comspec = comspec;
  }
});

test("on Windows a claude.cmd planted in the examined project does not run", {
  skip: process.platform !== "win32",
}, (t) => {
  const project = join(scratch, "planted-project");
  const bin = join(scratch, "real-bin");
  for (const [dir, output] of [
    [project, "planted"],
    [bin, "[]"],
  ]) {
    mkdirSync(dir);
    writeFileSync(join(dir, "claude.cmd"), `@echo ${output}\r\n`);
  }
  const { PATH, NoDefaultCurrentDirectoryInExePath: noProjectLookup } = process.env;
  t.after(() => {
    process.env.PATH = PATH;
    if (noProjectLookup !== undefined)
      process.env.NoDefaultCurrentDirectoryInExePath = noProjectLookup;
  });
  process.env.PATH = `${bin}${delimiter}${PATH}`;
  delete process.env.NoDefaultCurrentDirectoryInExePath;
  const unguarded = spawnSync("claude", [], { cwd: project, encoding: "utf8", shell: true });
  assert.equal(unguarded.stdout.trim(), "planted");
  const lists = claudeLists({ projectDir: project });
  assert.equal(lists.pluginList().trim(), "[]");
  assert.equal(lists.mcpList().trim(), "[]");
});
