import { strict as assert } from "node:assert";
import { rmSync } from "node:fs";
import { after, test } from "node:test";
import { installed } from "./installed.mjs";
import { tempDir } from "./test-tmp.mjs";

const scratch = tempDir("installed-lib-");
after(() => rmSync(scratch, { recursive: true, force: true }));

const ROWS = [{ id: "dovetail", kind: "mcp", detect: "dovetail", account: "login" }];
function run(pluginList, mcpText = "dovetail: https://mcp.example.test (HTTP) - ✔ Connected\n") {
  let mcpCalls = 0;
  const result = installed(ROWS, {
    pluginRoot: scratch,
    home: scratch,
    projectDir: scratch,
    projectMcpServers: [],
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
  let mcpCalls = 0;
  const result = installed(ROWS, {
    pluginRoot: scratch,
    home: scratch,
    projectDir: scratch,
    projectMcpServers: [],
    pluginList: () => "[]",
    mcpList: () => {
      mcpCalls++;
      return new Error("claude mcp list failed: exit 2");
    },
  });
  assert.equal(mcpCalls, 1);
  assert.equal(result.installed, null);
  assert.equal(result.reason, "claude mcp list failed: exit 2");
});

const ROUTE = { id: "expo@claude-plugins-official", kind: "plugin", detect: "expo@claude-plugins-official", account: "none" };
const withPlugins = (ids, vendorCopies, records = []) =>
  installed([ROUTE], {
    pluginRoot: scratch,
    home: scratch,
    projectDir: scratch,
    projectMcpServers: [],
    pluginList: () => JSON.stringify([...records, ...ids.map((id) => ({ id, scope: "user", enabled: true }))]),
    mcpList: () => "",
    ...(vendorCopies && { vendorCopies }),
  });

test("a plugin of the same name from another marketplace is uncertain, not installed", () => {
  const result = withPlugins(["expo@someone-else"]);
  assert.deepEqual(result.installed, []);
  assert.deepEqual(result.uncertain, { [ROUTE.id]: "expo is installed as expo@someone-else, not expo@claude-plugins-official" });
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
