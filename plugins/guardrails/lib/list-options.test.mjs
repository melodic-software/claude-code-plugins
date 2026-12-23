import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";
import { optionRows } from "./list-options.mjs";

function setup(t, settings) {
  const config = mkdtempSync(path.join(tmpdir(), "list-options-"));
  t.after(() => rmSync(config, { recursive: true, force: true }));
  const root = path.join(config, "plugins", "cache", "market", "guardrails", "1.0.0");
  mkdirSync(path.join(root, ".claude-plugin"), { recursive: true });
  writeFileSync(
    path.join(root, ".claude-plugin", "plugin.json"),
    JSON.stringify({ name: "guardrails", userConfig: { a_enabled: { default: true }, b_enabled: { default: false }, allow: {} } }),
  );
  if (settings !== undefined) writeFileSync(path.join(config, "settings.json"), settings);
  return { config, root };
}
const configured = (options) => JSON.stringify({ pluginConfigs: { "guardrails@market": { options } } });

test("a guard the user turned off is reported off, with its source", (t) => {
  const { root } = setup(t, configured({ a_enabled: false, allow: "clean" }));
  assert.deepEqual(optionRows(root, () => []), [
    ["a_enabled", "false", "user"],
    ["b_enabled", false, "default"],
    ["allow", "clean", "user"],
  ]);
});

test("a managed value wins over the user's", (t) => {
  const { config, root } = setup(t, configured({ b_enabled: false }));
  const managed = path.join(config, "managed.json");
  writeFileSync(managed, configured({ b_enabled: true }));
  assert.deepEqual(optionRows(root, () => [managed])[1], ["b_enabled", "true", "managed"]);
});

test("unreadable settings give not observed, never the default", (t) => {
  const { root } = setup(t, "{");
  for (const [, value, source] of optionRows(root, () => [])) {
    assert.equal(value, "");
    assert.match(source, /^not observed: /);
  }
});

test("a copy outside the plugin cache says its user settings were not read", (t) => {
  const { config } = setup(t, configured({ a_enabled: false }));
  mkdirSync(path.join(config, ".claude-plugin"));
  writeFileSync(path.join(config, ".claude-plugin", "plugin.json"), JSON.stringify({ name: "guardrails", userConfig: { a_enabled: { default: true } } }));
  assert.deepEqual(optionRows(config, () => [])[0], ["a_enabled", true, "default (user settings not read: not an installed copy)"]);
});
