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
/**
 * Argument + environment helpers for the youtube extraction launcher (`run.mjs`).
 *
 * The launcher accepts OPTIONAL leading flags ahead of the target script that
 * wire the knowledge plugin's personal userConfig options (`library_dir` and the
 * yt-dlp / throttle scalars) into the pipeline WITHOUT a shell-specific env prefix:
 * `VIDEO_DIGEST_WORK_ROOT=… node …` is bash-only (it fails under PowerShell), so each
 * option is passed as a cross-platform double-quoted CLI arg and translated here
 * into the environment variable the extraction child already reads. The env vars
 * are an internal launcher-to-child interface, not a consumer-facing channel.
 * `--data-dir` carries the plugin data directory the same way (see `resolvePluginData`).
 *
 * Both helpers are pure so the launcher's contract is unit-testable without
 * spawning a child process.
 */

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
 * Split the launcher's argv (already sliced past `node run.mjs`) into any leading
 * option flags, the target script, and its remaining arguments. Flags are honored
 * only in the leading position and in any order; the first token that is not a
 * known flag is the script, so a script argument that happens to match a flag name
 * is left untouched.
 *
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
 * Build the child process environment, layering each supplied launcher flag onto
 * the inherited environment as the variable the extraction child reads. Empty or
 * missing flags are skipped, so an unset option leaves the environment untouched
 * and the child's own default/fallback applies.
 *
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

/** The data directory resolver every knowledge extraction entry point shares. */
const { resolvePluginData } = await import(_pluginUrl("vendor/node-launcher/run.mjs").href);
export { resolvePluginData };

/** The `library_dir` value expander, owned by the plugin-level work-root module. */
const { expandPathValue } = await import(_pluginUrl("scripts/work-root.mjs").href);
export { expandPathValue };
