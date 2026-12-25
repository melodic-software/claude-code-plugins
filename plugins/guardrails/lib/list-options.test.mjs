import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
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
    JSON.stringify({
      name: "guardrails",
      userConfig: {
        a_enabled: { default: true },
        b_enabled: { default: false },
        allow: {},
        timeout: { type: "number", default: 2 },
      },
    }),
  );
  if (settings !== undefined) writeFileSync(path.join(config, "settings.json"), settings);
  return { config, root };
}
const configured = (options) =>
  JSON.stringify({ pluginConfigs: { "guardrails@market": { options } } });

test("each option comes with the user's value or its default, and the source", (t) => {
  const { root } = setup(t, configured({ a_enabled: false, allow: "clean", timeout: 10 }));
  assert.deepEqual(
    optionRows(root, () => []),
    [
      ["a_enabled", false, "user"],
      ["b_enabled", false, "default"],
      ["allow", "clean", "user"],
      ["timeout", 10, "user"],
    ],
  );
});

test("another plugin's values are not taken", (t) => {
  const { root } = setup(
    t,
    JSON.stringify({ pluginConfigs: { "other@market": { options: { a_enabled: false } } } }),
  );
  assert.deepEqual(optionRows(root, () => [])[0], ["a_enabled", true, "default"]);
});

test("an option the team file can also set says that file was not read", (t) => {
  const { root } = setup(t, configured({}));
  writeFileSync(
    path.join(root, ".claude-plugin", "plugin.json"),
    JSON.stringify({
      name: "guardrails",
      userConfig: { deny_on_crash: {}, block_fix_request_post_enabled: { default: true } },
    }),
  );
  assert.deepEqual(
    optionRows(root, () => []),
    [
      ["deny_on_crash", "", "default; docs/conventions/guardrails.yaml not read"],
      [
        "block_fix_request_post_enabled",
        true,
        "default; docs/conventions/guardrails.yaml not read",
      ],
    ],
  );
});

test("on Windows an unset shfmt timeout is the one the guards wait, not the manifest's", (t) => {
  const rows = (options, platform) => {
    const { root } = setup(t, configured(options));
    writeFileSync(
      path.join(root, ".claude-plugin", "plugin.json"),
      JSON.stringify({
        name: "guardrails",
        userConfig: { shfmt_parse_timeout_seconds: { default: 5 } },
      }),
    );
    return optionRows(root, () => [], platform)[0].slice(1);
  };
  const hook = readFileSync(new URL("../hooks/hook-bash-parse.sh", import.meta.url), "utf8");
  const waited = Number(/msys\* \| cygwin\*\) HOOK_BPS_TIMEOUT=(\d+)/.exec(hook)[1]);
  assert.deepEqual(rows({}, "win32"), [waited, "default on Windows"]);
  assert.deepEqual(rows({}, "linux"), [5, "default"]);
  assert.deepEqual(rows({ shfmt_parse_timeout_seconds: 8 }, "win32"), [8, "user"]);
});

test("a managed value wins over the user's", (t) => {
  const { config, root } = setup(t, configured({ b_enabled: false }));
  const managed = path.join(config, "managed.json");
  writeFileSync(managed, configured({ b_enabled: true }));
  assert.deepEqual(optionRows(root, () => [managed])[1], ["b_enabled", true, "managed"]);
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
  writeFileSync(
    path.join(config, ".claude-plugin", "plugin.json"),
    JSON.stringify({ name: "guardrails", userConfig: { a_enabled: { default: true } } }),
  );
  assert.deepEqual(optionRows(config, () => [])[0], [
    "a_enabled",
    true,
    "default (user settings not read: not an installed copy)",
  ]);
});
