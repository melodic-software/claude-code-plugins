import { lstatSync, readdirSync, readFileSync, realpathSync } from "node:fs";
import { join, posix, resolve } from "node:path";

import { createNodeFsPort } from "../plugin-bundles/adapters.ts";
import { loadBundleManifest } from "../plugin-bundles/assembler.ts";
import { resolveManifestPaths } from "../plugin-bundles/bundle-manifest.ts";

const MISSING = new Set(["ENOENT", "ENOTDIR"]);

const isMissing = (error) => MISSING.has(error?.code);

function escapes(file) {
  return posix.isAbsolute(file) || file.includes("\\") || file.split(posix.sep).includes("..");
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
  if (escapes(file)) throw new Error("it lies outside the plugin directory");
  const target = resolve(realpathSync(root), file);
  const stat = statOf(target);
  if (!stat) throw new Error("it does not exist");
  if (stat.isSymbolicLink() || realpathSync(target) !== target)
    throw new Error("it is reached through a symbolic link");
  if (!stat.isFile()) throw new Error("it is not a regular file");
  return readFileSync(target, "utf8");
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

function bundledFiles(root) {
  const port = createNodeFsPort(root);
  const isActive = resolveManifestPaths((path) => port.lstat(path) !== null, port.listFiles).some(
    (path) => port.lstat(path) !== null,
  );
  if (!isActive) return () => new Map();
  const { byPlugin } = loadBundleManifest(port).manifest;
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
