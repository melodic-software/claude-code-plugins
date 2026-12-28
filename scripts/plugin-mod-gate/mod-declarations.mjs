import { posix } from "node:path";

import { approvalFor, isRecord, isStringList } from "./mod-policy.mjs";
import {
  effectivePlugins,
  MARKETPLACE_MANIFEST,
  PLUGIN_MANIFEST,
  pluginFiles,
} from "./plugin-files.mjs";

const DEFAULT_HOOKS_FILE = "hooks/hooks.json";
const PLUGIN_ROOT_PREFIX = /^\$\{CLAUDE_PLUGIN_ROOT\}\//;
const REPOSITORY_URL = "https://github.com/melodic-software/claude-code-plugins.git";
const RELEASE_REF = "dist";
const PLUGIN_NAME = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;
const HANDLER_FIELDS = Object.freeze({
  command: ["command"],
  http: ["url"],
  prompt: ["prompt"],
  agent: ["prompt"],
  mcp_tool: ["server", "tool"],
});

const DIRECT = Object.freeze(["command", "http", "mcp_tool"]);
const DIRECT_OR_MODEL = Object.freeze([...DIRECT, "prompt", "agent"]);
const GUARD_HANDLERS = Object.freeze({
  ConfigChange: DIRECT,
  Elicitation: DIRECT,
  ElicitationResult: DIRECT,
  PermissionRequest: DIRECT,
  PostToolBatch: DIRECT_OR_MODEL,
  PreCompact: DIRECT,
  PreModelSwitch: DIRECT,
  PreSkillShellCommand: DIRECT,
  PreToolUse: DIRECT_OR_MODEL,
  Stop: DIRECT_OR_MODEL,
  SubagentStop: DIRECT_OR_MODEL,
  TaskCompleted: DIRECT_OR_MODEL,
  TaskCreated: DIRECT_OR_MODEL,
  TeammateIdle: DIRECT_OR_MODEL,
  UserPromptExpansion: DIRECT_OR_MODEL,
  UserPromptSubmit: DIRECT_OR_MODEL,
  WorktreeCreate: DIRECT,
  WorktreeRemove: DIRECT,
});

const isText = (value) => typeof value === "string" && value.trim() !== "";

function readSource(files, file, problems) {
  try {
    return files.readJson(file);
  } catch (error) {
    problems.push(
      `${JSON.stringify(file)} cannot be read, so its modules are unknown: ${error.message}; make it a JSON file inside the plugin`,
    );
    return null;
  }
}

function hooksFileSource(files, file, problems) {
  return { file, base: posix.dirname(file), config: readSource(files, file, problems) };
}

function manifestHookSources(files, problems) {
  if (!files.has(PLUGIN_MANIFEST)) return [];
  const hooks = readSource(files, PLUGIN_MANIFEST, problems)?.hooks;
  return [hooks].flat().flatMap((entry) => {
    if (entry === undefined || entry === null) return [];
    if (isRecord(entry)) return [{ file: PLUGIN_MANIFEST, base: ".", config: entry }];
    if (typeof entry === "string") {
      const file = posix.normalize(entry.replace(PLUGIN_ROOT_PREFIX, ""));
      return file === DEFAULT_HOOKS_FILE ? [] : [hooksFileSource(files, file, problems)];
    }
    problems.push(`${PLUGIN_MANIFEST} \`hooks\` holds neither a path nor an object`);
    return [];
  });
}

function modulesOf({ file, base, config }, problems) {
  const modules = config?.modules ?? [];
  if (!isStringList(modules)) {
    problems.push(`${file} \`modules\` is not a list of paths`);
    return [];
  }
  return modules.map((path) => ({ file, path: posix.normalize(posix.join(base, path)) }));
}

const runsInBackground = ({ type, async, asyncRewake }) =>
  type === "command" && (async === true || asyncRewake === true);

function canGuard(event, handler) {
  return (
    isRecord(handler) &&
    !runsInBackground(handler) &&
    GUARD_HANDLERS[event].includes(handler.type) &&
    HANDLER_FIELDS[handler.type].every((field) => isText(handler[field]))
  );
}

function guardedEvents({ config }) {
  const events = isRecord(config?.hooks) ? config.hooks : (config ?? {});
  return Object.keys(GUARD_HANDLERS).filter(
    (event) =>
      Array.isArray(events[event]) &&
      events[event].some(
        (group) =>
          Array.isArray(group?.hooks) && group.hooks.some((handler) => canGuard(event, handler)),
      ),
  );
}

export function readDeclarations(files) {
  const problems = [];
  const sources = manifestHookSources(files, problems);
  if (files.has(DEFAULT_HOOKS_FILE))
    sources.unshift(hooksFileSource(files, DEFAULT_HOOKS_FILE, problems));
  return {
    modules: sources.flatMap((source) => modulesOf(source, problems)),
    settingsEvents: new Set(sources.flatMap(guardedEvents)),
    problems,
  };
}

export function readPluginTree(root) {
  return new Map(
    effectivePlugins(root).map(({ plugin, isLink, files }) => [
      plugin,
      isLink
        ? {
            modules: [],
            settingsEvents: new Set(),
            problems: [`plugins/${plugin} is a symbolic link; replace it with the plugin itself`],
          }
        : readDeclarations(files),
    ]),
  );
}

function sourcePath(source) {
  if (typeof source === "string") return source.replace(/^\.\//, "");
  const isOwnSubdir =
    isRecord(source) &&
    source.source === "git-subdir" &&
    source.url === REPOSITORY_URL &&
    source.ref === RELEASE_REF;
  return isOwnSubdir ? source.path : undefined;
}

const resolvesToOwnPlugin = ({ name, source }) =>
  typeof name === "string" && PLUGIN_NAME.test(name) && sourcePath(source) === `plugins/${name}`;

function entryFailures(entry, index) {
  const where = `${MARKETPLACE_MANIFEST}: entry ${JSON.stringify(entry.name ?? index)}`;
  const failures = [];
  if (!resolvesToOwnPlugin(entry))
    failures.push(
      `${where} has a \`source\` that does not resolve to plugins/<its name>, the only place the plugin checks read; use "./plugins/<name>", or a git-subdir of ${REPOSITORY_URL} at ref ${RELEASE_REF} with path "plugins/<name>"`,
    );
  if (Object.hasOwn(entry, "hooks"))
    failures.push(
      `${where} has a \`hooks\` field, which the plugin checks do not read; move it to the plugin's ${DEFAULT_HOOKS_FILE}`,
    );
  return failures;
}

export function marketplaceFailures(root) {
  const files = pluginFiles(root);
  if (!files.has(MARKETPLACE_MANIFEST)) return [];
  let plugins;
  try {
    plugins = files.readJson(MARKETPLACE_MANIFEST)?.plugins;
  } catch (error) {
    return [
      `${MARKETPLACE_MANIFEST} cannot be read, so the hooks of its entries are unknown: ${error.message}; make it a regular JSON file inside the repository`,
    ];
  }
  if (!Array.isArray(plugins) || !plugins.every(isRecord))
    return [
      `${MARKETPLACE_MANIFEST}: \`plugins\` is not a list of objects, so the hooks of its entries are unknown; make each entry an object in that list`,
    ];
  return plugins.flatMap(entryFailures);
}

export function modPlugins(tree) {
  return [...tree].filter(([, { modules }]) => modules.length).map(([plugin]) => plugin);
}

function guardEvents(policy, { settingsEvents }) {
  return policy.settingsGuardEvents.filter((event) => settingsEvents.has(event));
}

function modFailures(policy, plugin, declared) {
  const present = guardEvents(policy, declared);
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
          `${plugin}: stale approval: no ${event} settings hook is left; restore the guard, or remove it from mods.${plugin}.settingsGuards`,
      ),
  ];
}

function guardPluginFailures(policy, plugin, declared) {
  const failures = [];
  if (declared.modules.length) {
    const sources = [...new Set(declared.modules.map(({ file }) => file))].join(", ");
    failures.push(
      `${plugin}: a guard plugin may not declare \`modules\` (${sources}); remove the entry and keep the guard a settings hook, so it also runs where mods are off`,
    );
  }
  if (!guardEvents(policy, declared).length)
    failures.push(
      `${plugin}: no settings hook on a guard event is left; restore the guard, or have a reviewer remove ${plugin} from guardPlugins`,
    );
  return failures;
}

function unlistedGuardFailures(policy, plugin, declared) {
  const events = guardEvents(policy, declared).join(", ");
  return events
    ? [
        `${plugin}: has a settings hook that can refuse an action (${events}) but is not protected; add ${plugin} to guardPlugins`,
      ]
    : [];
}

function pluginFailures(policy, plugin, declared) {
  if (policy.guardPlugins.includes(plugin)) return guardPluginFailures(policy, plugin, declared);
  if (declared.modules.length) return modFailures(policy, plugin, declared);
  return unlistedGuardFailures(policy, plugin, declared);
}

export function declarationFailures(tree, policy) {
  const failures = [...tree].flatMap(([plugin, declared]) => [
    ...declared.problems.map((problem) => `${plugin}: ${problem}`),
    ...pluginFailures(policy, plugin, declared),
  ]);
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
