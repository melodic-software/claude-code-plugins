import { existsSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

function findPluginRoot(fromUrl) {
  let dir = dirname(fileURLToPath(fromUrl));
  while (!existsSync(join(dir, ".claude-plugin", "plugin.json"))) {
    const parent = dirname(dir);
    if (parent === dir) throw new Error(`Could not locate plugin root from ${fromUrl}`);
    dir = parent;
  }
  return dir;
}

export const PLUGIN_ROOT = findPluginRoot(import.meta.url);
export const pluginPath = (rel) => join(PLUGIN_ROOT, rel);
export const pluginUrl = (rel) => pathToFileURL(pluginPath(rel));
