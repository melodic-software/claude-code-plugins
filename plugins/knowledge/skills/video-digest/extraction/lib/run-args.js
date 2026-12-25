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

const LEADING_FLAGS = {
  "--data-dir": { key: "dataDir", env: "CLAUDE_PLUGIN_DATA", valueLabel: "directory value" },
  "--work-root": { key: "workRoot", env: "VIDEO_DIGEST_WORK_ROOT", valueLabel: "directory value" },
  "--js-runtimes": {
    key: "jsRuntimes",
    env: "VIDEO_DIGEST_YT_DLP_JS_RUNTIMES",
    valueLabel: "value",
  },
  "--cookies-file": {
    key: "cookiesFile",
    env: "VIDEO_DIGEST_YT_DLP_COOKIES_FILE",
    valueLabel: "value",
  },
  "--cookies-from-browser": {
    key: "cookiesFromBrowser",
    env: "VIDEO_DIGEST_YT_DLP_COOKIES_FROM_BROWSER",
    valueLabel: "value",
  },
  "--max-concurrent-acquires": {
    key: "maxConcurrentAcquires",
    env: "VIDEO_DIGEST_MAX_CONCURRENT_ACQUIRES",
    valueLabel: "value",
  },
  "--acquire-phase-gap": {
    key: "acquirePhaseGap",
    env: "VIDEO_DIGEST_ACQUIRE_PHASE_GAP_SEC",
    valueLabel: "value",
  },
  "--asr-python": {
    key: "asrPython",
    env: "VIDEO_DIGEST_ASR_PYTHON",
    valueLabel: "interpreter path",
  },
};

/**
 * @typedef {object} RunArgs
 * @property {string} [dataDir]
 * @property {string} [workRoot]
 * @property {string} [jsRuntimes]
 * @property {string} [cookiesFile]
 * @property {string} [cookiesFromBrowser]
 * @property {string} [maxConcurrentAcquires]
 * @property {string} [acquirePhaseGap]
 * @property {string} [asrPython]
 * @property {string} [script]
 * @property {string[]} rest
 */

/**
 * @param {string[]} argv
 * @returns {RunArgs}
 */
export function parseRunArgs(argv) {
  const args = [...argv];
  /** @type {Record<string, string>} */
  const flags = {};
  while (args.length > 0 && Object.hasOwn(LEADING_FLAGS, args[0])) {
    const flag = LEADING_FLAGS[args[0]];
    if (args.length < 2) {
      throw new Error(`\`${args[0]}\` requires a ${flag.valueLabel}`);
    }
    flags[flag.key] = args[1];
    args.splice(0, 2);
  }
  const [script, ...rest] = args;
  return { ...flags, script, rest };
}

/**
 * @param {NodeJS.ProcessEnv} baseEnv
 * @param {Partial<RunArgs>} [flags]
 * @returns {NodeJS.ProcessEnv}
 */
export function buildChildEnv(baseEnv, flags = {}) {
  /** @type {Record<string, string>} */
  const overlay = {};
  for (const { key, env } of Object.values(LEADING_FLAGS)) {
    const value = flags[key];
    if (value) {
      overlay[env] = value;
    }
  }
  if (Object.keys(overlay).length === 0) {
    return baseEnv;
  }
  return { ...baseEnv, ...overlay };
}

const { resolvePluginData } = await import(_pluginUrl("vendor/node-launcher/run.mjs").href);

export { resolvePluginData };

const { expandPathValue } = await import(_pluginUrl("scripts/work-root.mjs").href);

export { expandPathValue };
