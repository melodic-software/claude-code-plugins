#!/usr/bin/env node
import { readFileSync, realpathSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";
import { managedSettingsFiles, readOperatorOptions, resolveInstall } from "../../../lib/plugin-options.mjs";

const cell = (value) => String(value).replace(/\s+/g, " ");

export function optionRows(root, managedFiles) {
  const declared = JSON.parse(readFileSync(path.join(root, ".claude-plugin", "plugin.json"), "utf8")).userConfig ?? {};
  const install = resolveInstall(root);
  const unset = install.userSettings === null ? "default (user settings not read: not an installed copy)" : "default";
  return Object.entries(declared).map(([key, { default: fallback }]) => {
    try {
      const set = readOperatorOptions(install, managedFiles(), [key], { booleans: true })[key];
      return set ? [key, set.value, set.scope] : [key, fallback ?? "", unset];
    } catch (error) {
      return [key, "", `not observed: ${error.message}`];
    }
  });
}

if (process.argv[1] && realpathSync(process.argv[1]) === realpathSync(fileURLToPath(import.meta.url))) {
  const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../../..");
  for (const row of optionRows(root, managedSettingsFiles)) console.log(row.map(cell).join("\t"));
}
