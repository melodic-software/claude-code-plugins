import { existsSync, readdirSync, readFileSync } from "node:fs";
import { join, posix } from "node:path";

import { approvalFor, isRecord, isStringList } from "./mod-policy.mjs";

const PLUGIN_MANIFEST = ".claude-plugin/plugin.json";
const DEFAULT_HOOKS_FILE = "hooks/hooks.json";
const PLUGIN_ROOT_PREFIX = /^\$\{CLAUDE_PLUGIN_ROOT\}\//;

function readJson(pluginDir, file, problems) {
  try {
    return JSON.parse(readFileSync(join(pluginDir, file), "utf8"));
  } catch (error) {
    problems.push(`${file} cannot be read as JSON, so its modules are unknown: ${error.message}`);
    return null;
  }
}

function manifestHookSources(pluginDir, problems) {
  if (!existsSync(join(pluginDir, PLUGIN_MANIFEST))) return [];
  const hooks = readJson(pluginDir, PLUGIN_MANIFEST, problems)?.hooks;
  return [hooks].flat().flatMap((entry) => {
    if (entry === undefined || entry === null) return [];
    if (isRecord(entry)) return [{ file: PLUGIN_MANIFEST, base: ".", config: entry }];
    if (typeof entry === "string") {
      const file = posix.normalize(entry.replace(PLUGIN_ROOT_PREFIX, ""));
      return file === DEFAULT_HOOKS_FILE ? [] : [hooksFileSource(pluginDir, file, problems)];
    }
    problems.push(`${PLUGIN_MANIFEST} \`hooks\` holds neither a path nor an object`);
    return [];
  });
}

function hooksFileSource(pluginDir, file, problems) {
  return { file, base: posix.dirname(file), config: readJson(pluginDir, file, problems) };
}

function modulesOf({ file, base, config }, problems) {
  const modules = config?.modules ?? [];
  if (!isStringList(modules)) {
    problems.push(`${file} \`modules\` is not a list of paths`);
    return [];
  }
  return modules.map((path) => ({ file, path: posix.normalize(posix.join(base, path)) }));
}

export function readDeclarations(pluginDir) {
  const problems = [];
  const sources = manifestHookSources(pluginDir, problems);
  if (existsSync(join(pluginDir, DEFAULT_HOOKS_FILE)))
    sources.unshift(hooksFileSource(pluginDir, DEFAULT_HOOKS_FILE, problems));
  return {
    modules: sources.flatMap((source) => modulesOf(source, problems)),
    settingsEvents: new Set(
      sources.flatMap(({ config }) =>
        Object.keys(isRecord(config?.hooks) ? config.hooks : (config ?? {})),
      ),
    ),
    problems,
  };
}

export function readPluginTree(pluginsDir) {
  return new Map(
    readdirSync(pluginsDir, { withFileTypes: true })
      .filter((entry) => entry.isDirectory())
      .map(({ name }) => [name, readDeclarations(join(pluginsDir, name))]),
  );
}

export function modPlugins(tree) {
  return [...tree].filter(([, { modules }]) => modules.length).map(([plugin]) => plugin);
}

function settingsGuardFailures(policy, plugin, { settingsEvents }) {
  const present = policy.settingsGuardEvents.filter((event) => settingsEvents.has(event));
  const approved = approvalFor(policy, plugin).settingsGuards;
  return [
    ...present
      .filter((event) => !approved.includes(event))
      .map(
        (event) =>
          `${plugin}: declares \`modules\` beside a ${event} settings hook; keep guards in a plugin without a mod, or have a reviewer add "${event}" to mods.${plugin}.settingsGuards`,
      ),
    ...approved
      .filter((event) => !present.includes(event))
      .map(
        (event) =>
          `${plugin}: stale approval: no ${event} settings hook is left; remove it from mods.${plugin}.settingsGuards`,
      ),
  ];
}

export function declarationFailures(tree, policy) {
  const failures = [];
  for (const [plugin, declared] of tree) {
    failures.push(...declared.problems.map((problem) => `${plugin}: ${problem}`));
    if (!declared.modules.length) continue;
    if (policy.guardPlugins.includes(plugin)) {
      const files = [...new Set(declared.modules.map(({ file }) => file))].join(", ");
      failures.push(
        `${plugin}: a guard plugin may not declare \`modules\` (${files}); remove the entry and keep the guard a settings hook, so it also runs where mods are off`,
      );
      continue;
    }
    failures.push(...settingsGuardFailures(policy, plugin, declared));
  }
  for (const plugin of policy.guardPlugins) {
    if (!tree.has(plugin))
      failures.push(`${plugin}: stale guardPlugins entry: no such plugin; rename or remove it`);
  }
  for (const plugin of Object.keys(policy.mods)) {
    if (!tree.get(plugin)?.modules.length)
      failures.push(`${plugin}: stale approval: the plugin declares no mod; remove mods.${plugin}`);
  }
  return failures;
}
