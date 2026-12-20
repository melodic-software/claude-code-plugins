import { existsSync as _existsSync } from "node:fs";
import { dirname as _dirname, join as _join } from "node:path";
import { fileURLToPath as _fileURLToPath, pathToFileURL as _pathToFileURL } from "node:url";

function _findPluginRoot(fromUrl) {
  let dir = _dirname(_fileURLToPath(fromUrl));
  while (!_existsSync(_join(dir, ".claude-plugin", "plugin.json"))) {
    const parent = _dirname(dir);
    if (parent === dir) throw new Error(`Could not locate plugin root from ${fromUrl}`);
    dir = parent;
  }
  return dir;
}
const _PLUGIN_ROOT = _findPluginRoot(import.meta.url);
const _pluginPath = (rel) => _join(_PLUGIN_ROOT, rel);
const _pluginUrl = (rel) => _pathToFileURL(_pluginPath(rel));
const { sessionRoot } = await import(_pluginUrl("scripts/work-root.mjs").href);
import { resolveEnvWithLegacy } from "./env-compat.js";

/**
 * Resolve the base directory under which the watch pipeline lands its
 * `.work/<epic>/…` artifacts in the CONSUMING project.
 *
 * Under plugin cache isolation the pipeline scripts live in a per-version cache
 * dir, so a climb from the script location cannot reach the consumer's repo.
 * The base follows the knowledge plugin's one work-root rule
 * (`reference/work-root.md`):
 *
 * 1. `VIDEO_DIGEST_WORK_ROOT`: the work root the invoking skill resolved from a
 *    non-default `library_dir` and passed as `run.mjs --work-root <dir>`, which
 *    sets this var for the extraction child.
 *    The deprecated `YOUTUBE_WORK_ROOT` spelling still works with a warning.
 * 2. The git top-level of the working directory, or `<CLAUDE_PLUGIN_DATA>/work`
 *    outside git when `CLAUDE_PLUGIN_DATA` is set (refusing cleanly when neither
 *    holds).
 *
 * @returns {string}
 */
export function resolveWorkRoot() {
  return (
    resolveEnvWithLegacy("VIDEO_DIGEST_WORK_ROOT", "YOUTUBE_WORK_ROOT") ||
    sessionRoot(process.cwd(), process.env)
  );
}
