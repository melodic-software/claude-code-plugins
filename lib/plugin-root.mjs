import { existsSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

/**
 * Walk upward from a module URL until a plugin root (`.claude-plugin/plugin.json`) is found.
 * @param {string | URL} fromUrl
 * @returns {string}
 */
export function findPluginRoot(fromUrl) {
  let dir = dirname(fileURLToPath(fromUrl));
  while (!existsSync(join(dir, ".claude-plugin", "plugin.json"))) {
    const parent = dirname(dir);
    if (parent === dir) {
      throw new Error(`Could not locate plugin root from ${fromUrl}`);
    }
    dir = parent;
  }
  return dir;
}

/**
 * Create path and URL resolvers anchored at the enclosing plugin root.
 * @param {string | URL} fromUrl
 * @param {{ lazy?: boolean }} [options]
 * @returns {{ readonly pluginRoot: string, pluginPath: (rel: string) => string, pluginUrl: (rel: string) => URL }}
 */
export function createPluginPaths(fromUrl, { lazy = false } = {}) {
  let cached = lazy ? undefined : findPluginRoot(fromUrl);
  const getRoot = () => {
    cached ??= findPluginRoot(fromUrl);
    return cached;
  };
  const pluginPath = (rel) => join(getRoot(), rel);
  const pluginUrl = (rel) => pathToFileURL(pluginPath(rel));
  return {
    get pluginRoot() {
      return getRoot();
    },
    pluginPath,
    pluginUrl,
  };
}

const defaultPaths = createPluginPaths(import.meta.url, { lazy: true });

/**
 * Resolve the enclosing plugin root for this bundled module instance.
 * @returns {string}
 */
export function getPluginRoot() {
  return defaultPaths.pluginRoot;
}

/**
 * Resolve a plugin-root-relative filesystem path.
 * @param {string} rel
 * @returns {string}
 */
export const pluginPath = (rel) => defaultPaths.pluginPath(rel);

/**
 * Resolve a plugin-root-relative file URL.
 * @param {string} rel
 * @returns {URL}
 */
export const pluginUrl = (rel) => defaultPaths.pluginUrl(rel);
