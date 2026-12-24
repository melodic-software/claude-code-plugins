import { join } from "node:path";

import { parseBundleManifest } from "../plugin-bundles/bundle-manifest.ts";
import { listAllBundleManifestFiles } from "../plugin-bundles/manifest-files.ts";
import { emptyResult } from "./context.mjs";

const PLUGIN_ROOT_TOKEN = "$" + "{CLAUDE_PLUGIN_ROOT}";

const EXEMPT_HOOKS = Object.freeze([
  {
    plugin: "discovery",
    args: [`${PLUGIN_ROOT_TOKEN}/lib/docs-fetcher-gate.mjs`, "discovery:docs-fetcher"],
  },
  {
    plugin: "multi-agent",
    args: [`${PLUGIN_ROOT_TOKEN}/hooks/drift-checker-fetch-gate.mjs`],
  },
  {
    plugin: "multi-agent",
    args: [`${PLUGIN_ROOT_TOKEN}/lib/docs-fetcher-gate.mjs`, "multi-agent:docs-fetcher"],
  },
  {
    plugin: "multi-agent",
    args: [`${PLUGIN_ROOT_TOKEN}/lib/docs-fetcher-gate.mjs`, "multi-agent:registry-fetcher"],
  },
]);

const STATE_KEY_REF_RE = /\$\{CLAUDE_PLUGIN_ROOT\}\/lib\/state-key\.sh/;

function handlerArgv(handler) {
  if (Array.isArray(handler?.args)) return handler.args;
  if (typeof handler?.command === "string" && handler.command.includes("| exec node ")) {
    const tail = handler.command.split("| exec node ").at(-1) ?? "";
    return tail.replaceAll('"', "").split(" ");
  }
  return [];
}

function isExemptHandler(plugin, handler) {
  const argv = handlerArgv(handler);
  return EXEMPT_HOOKS.some(
    (entry) =>
      entry.plugin === plugin &&
      entry.args.length <= argv.length &&
      entry.args.every((arg, i) => argv[i] === arg),
  );
}

export function hasNonExemptHooks(plugin, hooksConfig) {
  if (Array.isArray(hooksConfig?.modules) && hooksConfig.modules.length > 0) return true;
  const hooksByEvent = hooksConfig?.hooks;
  if (!hooksByEvent || typeof hooksByEvent !== "object") return false;
  for (const groups of Object.values(hooksByEvent)) {
    if (!Array.isArray(groups)) continue;
    for (const group of groups) {
      if (!Array.isArray(group?.hooks)) continue;
      if (group.hooks.some((handler) => !isExemptHandler(plugin, handler))) return true;
    }
  }
  return false;
}

function checkManifestEnablementOptions(manifestPath, manifest, fail) {
  let hasBooleanEnabledKey = false;
  for (const [key, option] of Object.entries(manifest?.userConfig ?? {})) {
    if (!key.endsWith("_enabled")) continue;
    if (!option || typeof option !== "object" || option.type !== "boolean") {
      fail(
        manifestPath,
        `userConfig.${key} is an enablement option and must declare type: "boolean"`,
      );
      continue;
    }
    hasBooleanEnabledKey = true;
    if ("default" in option && typeof option.default !== "boolean") {
      fail(
        manifestPath,
        `userConfig.${key} default must be a boolean, got ${typeof option.default}`,
      );
    }
  }
  return hasBooleanEnabledKey;
}

function parseJsonFile(ctx, filePath, fail) {
  try {
    return JSON.parse(ctx.read(filePath));
  } catch {
    fail(filePath, "invalid JSON");
    return null;
  }
}

function checkHookEnablement(ctx, fail) {
  const hasEnabledOptionByPlugin = new Map();
  for (const manifestPath of ctx.pluginManifests) {
    const parts = ctx.pluginPathParts(manifestPath);
    if (parts.length !== 3 || parts[1] !== ".claude-plugin" || parts[2] !== "plugin.json") continue;
    const plugin = parts[0];
    const manifest = parseJsonFile(ctx, manifestPath, fail);
    if (!manifest) continue;
    const hasKey = checkManifestEnablementOptions(manifestPath, manifest, fail);
    hasEnabledOptionByPlugin.set(plugin, hasKey);
  }

  for (const filePath of ctx.pluginFiles) {
    const parts = ctx.pluginPathParts(filePath);
    if (parts.length !== 3 || parts[1] !== "hooks" || parts[2] !== "hooks.json") continue;
    const plugin = parts[0];
    const hooksConfig = parseJsonFile(ctx, filePath, fail);
    if (!hooksConfig || !hasNonExemptHooks(plugin, hooksConfig)) continue;
    if (!hasEnabledOptionByPlugin.get(plugin)) {
      fail(
        filePath,
        `plugin "${plugin}" declares non-exempt hooks but has no boolean *_enabled option in userConfig`,
      );
    }
  }
}

function loadBundledStateKeyPlugins(ctx) {
  const primaryFiles = listAllBundleManifestFiles(ctx.root, { includeLegacy: false });
  if (primaryFiles.length === 0) {
    return new Set();
  }
  const bundled = new Set();
  for (const rel of primaryFiles) {
    const manifestFull = join(ctx.root, ...rel.split("/"));
    const manifest = parseBundleManifest(ctx.read(manifestFull), rel);
    for (const entry of manifest.entries) {
      if (
        entry.canonical === "lib/state-key.sh" &&
        entry.destination === `plugins/${entry.plugin}/lib/state-key.sh`
      ) {
        bundled.add(entry.plugin);
      }
    }
  }
  return bundled;
}

function checkStateKeyCarriers(ctx, fail) {
  const bundledPlugins = loadBundledStateKeyPlugins(ctx);
  for (const filePath of ctx.pluginFiles) {
    const parts = ctx.pluginPathParts(filePath);
    if (parts.length < 2) continue;
    if (parts[1] === "lib" && parts[2] === "state-key.sh") continue;
    if (!STATE_KEY_REF_RE.test(ctx.read(filePath))) continue;
    const plugin = parts[0];
    const carrier = join(ctx.pluginRoot, plugin, "lib", "state-key.sh");
    if (!ctx.pluginFileSet.has(carrier) && !bundledPlugins.has(plugin)) {
      fail(
        filePath,
        `references \${CLAUDE_PLUGIN_ROOT}/lib/state-key.sh without shipping plugins/${plugin}/lib/state-key.sh`,
      );
    }
  }
}

export function checkHookEnablementAndKeying(ctx) {
  const result = emptyResult();
  const fail = (filePath, message) => result.failures.push(ctx.formatPath(filePath, message));
  checkHookEnablement(ctx, fail);
  checkStateKeyCarriers(ctx, fail);
  return result;
}
