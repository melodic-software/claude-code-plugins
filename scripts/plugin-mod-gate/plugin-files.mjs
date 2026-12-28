import { lstatSync, readdirSync, readFileSync, realpathSync } from "node:fs";
import path, { join, resolve } from "node:path";

import { createNodeFsPort } from "../plugin-bundles/adapters.ts";
import { loadBundleManifest } from "../plugin-bundles/assembler.ts";
import { assertSafeRelativePath, resolveManifestPaths } from "../plugin-bundles/bundle-manifest.ts";

export const PLUGIN_MANIFEST = ".claude-plugin/plugin.json";
export const MARKETPLACE_MANIFEST = ".claude-plugin/marketplace.json";

const MISSING = new Set(["ENOENT", "ENOTDIR"]);

const isMissing = (error) => MISSING.has(error?.code);

function requirePlainRelative(file) {
  try {
    assertSafeRelativePath(file, "hooks file", PLUGIN_MANIFEST, 0);
  } catch {
    throw new Error("it lies outside the plugin directory, or is no plain relative path with /");
  }
}

export function isInside(root, target, pathApi = path) {
  const rel = pathApi.relative(root, target);
  return (
    rel !== "" && rel !== ".." && !rel.startsWith(`..${pathApi.sep}`) && !pathApi.isAbsolute(rel)
  );
}

function statOf(path) {
  try {
    return lstatSync(path);
  } catch (error) {
    if (isMissing(error)) return null;
    throw error;
  }
}

function readConfined(root, file) {
  requirePlainRelative(file);
  const canonicalRoot = realpathSync(root);
  const target = resolve(canonicalRoot, file);
  const stat = statOf(target);
  if (!stat) throw new Error("it does not exist");
  if (stat.isSymbolicLink()) throw new Error("it is reached through a symbolic link");
  const canonical = realpathSync(target);
  if (!isInside(canonicalRoot, canonical))
    throw new Error("it is reached through a symbolic link that leaves the plugin directory");
  if (canonical !== target) throw new Error("it is reached through a symbolic link");
  if (!stat.isFile()) throw new Error("it is not a regular file");
  return readFileSync(target, "utf8");
}

function canonicalPath(file) {
  try {
    return realpathSync(file);
  } catch (error) {
    if (isMissing(error)) return resolve(file);
    throw error;
  }
}

export function isManifestOf(pluginDir, file) {
  return (
    typeof file === "string" &&
    path.isAbsolute(file) &&
    path.relative(canonicalPath(join(pluginDir, PLUGIN_MANIFEST)), canonicalPath(file)) === ""
  );
}

export function pluginFiles(pluginDir, bundled = new Map()) {
  const sourceOf = (file) => bundled.get(file) ?? { root: pluginDir, file };
  return {
    has: (file) => bundled.has(file) || statOf(join(pluginDir, file)) !== null,
    readJson(file) {
      const source = sourceOf(file);
      const text = readConfined(source.root, source.file);
      try {
        return JSON.parse(text);
      } catch {
        throw new Error("it is not valid JSON");
      }
    },
  };
}

function bundleEntries(root) {
  const port = createNodeFsPort(root);
  const exists = (file) => port.lstat(file) !== null;
  return resolveManifestPaths(exists, port.listFiles).some(exists)
    ? loadBundleManifest(port).manifest.byPlugin
    : new Map();
}

export function bundledPlugins(root) {
  return [...bundleEntries(root).keys()];
}

function bundledFiles(root) {
  const byPlugin = bundleEntries(root);
  return (plugin) =>
    new Map(
      (byPlugin.get(plugin) ?? []).map(({ pluginRelPath, canonical }) => [
        pluginRelPath,
        { root, file: canonical },
      ]),
    );
}

export function effectivePlugins(root) {
  const bundledFor = bundledFiles(root);
  const pluginsDir = join(root, "plugins");
  return readdirSync(pluginsDir, { withFileTypes: true })
    .filter((entry) => entry.isDirectory() || entry.isSymbolicLink())
    .map((entry) => ({
      plugin: entry.name,
      isLink: entry.isSymbolicLink(),
      files: pluginFiles(join(pluginsDir, entry.name), bundledFor(entry.name)),
    }));
}
