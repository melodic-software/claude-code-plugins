#!/usr/bin/env node
import { existsSync, readFileSync, realpathSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

import { managedSettingsFiles, resolveInstall } from "./plugin-options.mjs";

const TEAM_FILE_OPTIONS = new Set([
  "block_dangerous_git_unpinned_lease",
  "block_fix_request_post_enabled",
  "deny_on_crash",
]);

const WINDOWS_DEFAULTS = { shfmt_parse_timeout_seconds: 15 };

const cell = (value) => String(value).replace(/\s+/g, " ");

function configured(install, layers, key) {
  let found = null;
  for (const [source, file] of layers) {
    if (!existsSync(file)) continue;
    const configs = JSON.parse(readFileSync(file, "utf8")).pluginConfigs ?? {};
    for (const id of Object.keys(configs).sort()) {
      const mine =
        install.pluginId === null ? id.split("@")[0] === install.name : id === install.pluginId;
      const value = mine ? configs[id].options?.[key] : undefined;
      if (value !== undefined) found = [value, source];
    }
  }
  return found;
}

export function optionRows(root, managedFiles, platform = process.platform) {
  const declared =
    JSON.parse(readFileSync(path.join(root, ".claude-plugin", "plugin.json"), "utf8")).userConfig ??
    {};
  const install = resolveInstall(root);
  const unset =
    install.userSettings === null
      ? "default (user settings not read: not an installed copy)"
      : "default";
  return Object.entries(declared).map(([key, { default: declaredDefault }]) => {
    try {
      const onWindows = platform === "win32" ? WINDOWS_DEFAULTS[key] : undefined;
      const layers = managedFiles().map((file) => ["managed", file]);
      if (install.userSettings !== null) layers.unshift(["user", install.userSettings]);
      const [value, source] = configured(install, layers, key) ?? [
        onWindows ?? declaredDefault ?? "",
        onWindows === undefined ? unset : `${unset} on Windows`,
      ];
      return [
        key,
        value,
        TEAM_FILE_OPTIONS.has(key)
          ? `${source}; docs/conventions/guardrails.yaml not read`
          : source,
      ];
    } catch (error) {
      return [key, "", `not observed: ${error.message}`];
    }
  });
}

if (
  process.argv[1] &&
  realpathSync(process.argv[1]) === realpathSync(fileURLToPath(import.meta.url))
) {
  const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
  for (const row of optionRows(root, managedSettingsFiles))
    process.stdout.write(`${row.map(cell).join("\t")}\n`);
}
