import { readFileSync } from 'node:fs';
import { basename, join, resolve } from 'node:path';

const readJson = (path) => {
  try {
    return JSON.parse(readFileSync(path, 'utf8'));
  } catch {
    return undefined;
  }
};

/** Claude Code's data directory name for a `<plugin>@<marketplace>` id. */
const dataIdOf = (pluginId) => pluginId.replace(/[^A-Za-z0-9_-]/g, '-');

/**
 * The installed plugin version from `<config dir>/plugins/installed_plugins.json`, whose
 * `<config dir>/plugins/data/<data id>` is dataDir: the user-scope record, else a lone record.
 */
function installedPluginVersion(dataDir) {
  const plugins = readJson(join(dataDir, '..', '..', 'installed_plugins.json'))?.plugins;
  if (plugins === null || typeof plugins !== 'object') return undefined;
  const id = Object.keys(plugins).find((key) => dataIdOf(key) === basename(dataDir));
  const records = Array.isArray(plugins[id]) ? plugins[id] : [];
  const record = records.find((entry) => entry?.scope === 'user') ?? (records.length === 1 ? records[0] : undefined);
  return typeof record?.version === 'string' && record.version !== '' ? record.version : undefined;
}

const numeric = (version) => (/^\d+\.\d+\.\d+/.test(version) ? version.split(/[.+-]/, 3).map(Number) : undefined);

/** older, newer, or other-version when either version is not x.y.z. */
function compare(running, plugin) {
  const [a, b] = [numeric(running), numeric(plugin)];
  const at = a === undefined || b === undefined ? -1 : a.findIndex((part, index) => part !== b[index]);
  if (at === -1) return 'other-version';
  return a[at] < b[at] ? 'older' : 'newer';
}

/**
 * The running server copy against the installed plugin, read without renaming or starting
 * anything: undefined when they match, the server does not run from `<dataDir>/server`, or no
 * installed version is found. Otherwise the state (older, newer, other-version, no-version, or
 * rolled-back when `server.previous` holds the plugin version), both versions, and the next step.
 *
 * @param {{ dataDir?: string, copyRoot: string, runningVersion?: string, configPath: string }} input
 * @returns {{ state: string, running: string, plugin: string, next: string } | undefined}
 */
export function serverCopyNotice({ dataDir, copyRoot, runningVersion, configPath }) {
  if (dataDir === undefined) return undefined;
  const live = join(resolve(dataDir), 'server');
  if (resolve(copyRoot) !== live) return undefined;
  const plugin = installedPluginVersion(resolve(dataDir));
  if (plugin === undefined || plugin === runningVersion) return undefined;
  const running = runningVersion ?? 'none';
  if (readJson(join(`${live}.previous`, '.claude-plugin', 'plugin.json'))?.version === plugin) {
    return { state: 'rolled-back', running, plugin, next: `this copy was rolled back from ${plugin}; the setup skill's rollback returns to it` };
  }
  return {
    state: runningVersion === undefined ? 'no-version' : compare(runningVersion, plugin),
    running,
    plugin,
    next: `run the setup skill's init --yes --config ${configPath} on each OS that runs this registration, then reconnect it (/mcp)`,
  };
}
