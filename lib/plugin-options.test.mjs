import assert from "node:assert/strict";
import { mkdirSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";

import { readBrandingOption } from "./plugin-options.mjs";
import { tempDir } from "./test-tmp.mjs";

function makePlugin(base, name = "demo") {
  const root = join(base, "plugins", "cache", "test-mp", name, "1.0.0");
  mkdirSync(join(root, ".claude-plugin"), { recursive: true });
  writeFileSync(join(root, ".claude-plugin", "plugin.json"), JSON.stringify({ name }));
  return { root, configRoot: base };
}

test("readBrandingOption prefers explicit non-placeholder option over env and settings", () => {
  const base = tempDir("plugin-options-explicit-");
  try {
    const { root } = makePlugin(base);
    const value = readBrandingOption(root, '{"palette":{"light":{"bg":"#ffffff"}}}', {
      env: { CLAUDE_PLUGIN_OPTION_BRANDING: '{"palette":{"light":{"bg":"#000000"}}}' },
      managedFiles: [],
    });
    assert.equal(value, '{"palette":{"light":{"bg":"#ffffff"}}}');
  } finally {
    rmSync(base, { recursive: true, force: true });
  }
});

test("readBrandingOption ignores unexpanded user_config placeholder and falls back to env", () => {
  const base = tempDir("plugin-options-placeholder-");
  try {
    const { root } = makePlugin(base);
    const placeholder = ["$", "{user_config.branding}"].join("");
    const value = readBrandingOption(root, placeholder, {
      env: { CLAUDE_PLUGIN_OPTION_BRANDING: '{"logo":{"label":"Acme"}}' },
      managedFiles: [],
    });
    assert.equal(value, '{"logo":{"label":"Acme"}}');
  } finally {
    rmSync(base, { recursive: true, force: true });
  }
});

test("readBrandingOption reads pluginConfigs branding from installed user settings", () => {
  const base = tempDir("plugin-options-settings-");
  try {
    const { root, configRoot } = makePlugin(base, "views");
    writeFileSync(
      join(configRoot, "settings.json"),
      JSON.stringify({
        pluginConfigs: {
          "views@test-mp": { options: { branding: '{"logo":{"label":"Installed"}}' } },
        },
      }),
    );
    const value = readBrandingOption(root, null, { env: {}, managedFiles: [] });
    assert.equal(value, '{"logo":{"label":"Installed"}}');
  } finally {
    rmSync(base, { recursive: true, force: true });
  }
});

test("readBrandingOption supports CLAUDE_CONFIG_DIR fallback only when requested", () => {
  const base = tempDir("plugin-options-cfgdir-");
  try {
    const pluginRoot = join(base, "checkout");
    const cfgDir = join(base, "cfg");
    mkdirSync(join(pluginRoot, ".claude-plugin"), { recursive: true });
    mkdirSync(cfgDir, { recursive: true });
    writeFileSync(join(pluginRoot, ".claude-plugin", "plugin.json"), JSON.stringify({ name: "p" }));
    writeFileSync(
      join(cfgDir, "settings.json"),
      JSON.stringify({
        pluginConfigs: { p: { options: { branding: '{"logo":{"label":"Cfg"}}' } } },
      }),
    );

    assert.equal(
      readBrandingOption(pluginRoot, null, {
        env: { CLAUDE_CONFIG_DIR: cfgDir },
        managedFiles: [],
      }),
      null,
    );
    assert.equal(
      readBrandingOption(pluginRoot, null, {
        env: { CLAUDE_CONFIG_DIR: cfgDir },
        fallbackToConfigDir: true,
        managedFiles: [],
      }),
      '{"logo":{"label":"Cfg"}}',
    );
  } finally {
    rmSync(base, { recursive: true, force: true });
  }
});

test("readBrandingOption emits notice to stderr and returns null on malformed settings JSON", () => {
  const base = tempDir("plugin-options-err-");
  try {
    const { root, configRoot } = makePlugin(base, "broken");
    writeFileSync(join(configRoot, "settings.json"), "{ not-json");
    const notices = [];
    const value = readBrandingOption(root, null, {
      env: {},
      managedFiles: [],
      stderr: (msg) => notices.push(msg),
    });
    assert.equal(value, null);
    assert.equal(notices.length, 1);
    assert.match(notices[0], /^notice: branding userConfig: /);
  } finally {
    rmSync(base, { recursive: true, force: true });
  }
});
