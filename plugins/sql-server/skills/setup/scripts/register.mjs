import { spawnSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync, statSync } from 'node:fs';
import { homedir, tmpdir } from 'node:os';
import { isAbsolute, join, posix, resolve, win32 } from 'node:path';
import { ConfigError } from '../../../src/kernel/config/model.mjs';
import { parseRegistrationArgs } from '../../../src/mcp/launch-args.mjs';
import { printedCommands } from './launch-command.mjs';

/** Where Claude Code keeps .claude.json: CLAUDE_CONFIG_DIR when set, else the home directory. */
export const claudeConfigFile = (env = process.env) => join(env.CLAUDE_CONFIG_DIR || homedir(), '.claude.json');

const readJsonOrUndefined = (path, readFile) => {
  let text;
  try {
    text = readFile(path, 'utf8');
  } catch (error) {
    if (error?.code === 'ENOENT') return undefined;
    throw error;
  }
  try {
    return JSON.parse(text);
  } catch {
    throw new ConfigError(`${path} does not parse as JSON`);
  }
};

const samePath = (a, b, platform) => {
  const norm = (path) => resolve(path).replaceAll('\\', '/').replace(/\/+$/, '');
  return platform === 'win32' ? norm(a).toLowerCase() === norm(b).toLowerCase() : norm(a) === norm(b);
};

/**
 * The entries named `name` that Claude Code would load in projectDir, read from the files alone (no
 * `claude mcp get`, which starts a present entry's server): user scope from .claude.json
 * `mcpServers`, local scope from its `projects[<projectDir>].mcpServers`, project scope from
 * `<projectDir>/.mcp.json`. Scope precedence: https://code.claude.com/docs/en/mcp
 *
 * @param {{ name: string, projectDir: string, env?: Record<string, string | undefined>, platform?: string, readFile?: typeof readFileSync }} input
 * @returns {{ file: string, user?: object, local?: object, project?: object }}
 */
export function readRegistrations({ name, projectDir, env = process.env, platform = process.platform, readFile = readFileSync }) {
  const file = claudeConfigFile(env);
  const state = readJsonOrUndefined(file, readFile) ?? {};
  const projectKey = Object.keys(state.projects ?? {}).find((key) => samePath(key, projectDir, platform));
  const mcpJson = readJsonOrUndefined(join(projectDir, '.mcp.json'), readFile) ?? {};
  const pick = (servers) => (servers && Object.hasOwn(servers, name) ? servers[name] : undefined);
  const found = {
    user: pick(state.mcpServers),
    local: projectKey === undefined ? undefined : pick(state.projects[projectKey].mcpServers),
    project: pick(mcpJson.mcpServers),
  };
  return { file, ...Object.fromEntries(Object.entries(found).filter(([, entry]) => entry !== undefined)) };
}

/**
 * Every stored entry under any name, wherever readRegistrations looks: user scope, the local scope
 * of every project in .claude.json, and `<projectDir>/.mcp.json`. Setup uses it to find each
 * registration that serves a config, whatever its name or project.
 *
 * @param {{ projectDir: string, env?: Record<string, string | undefined>, readFile?: typeof readFileSync }} input
 * @returns {Array<{ where: string, name: string, entry: object }>}
 */
export function storedEntries({ projectDir, env = process.env, readFile = readFileSync }) {
  const file = claudeConfigFile(env);
  const state = readJsonOrUndefined(file, readFile) ?? {};
  const mcpJson = join(projectDir, '.mcp.json');
  const listed = (where, servers) => Object.entries(servers && typeof servers === 'object' ? servers : {}).map(([name, entry]) => ({ where, name, entry }));
  return [
    ...listed(`user scope in ${file}`, state.mcpServers),
    ...Object.entries(state.projects ?? {}).flatMap(([project, settings]) => listed(`local scope for ${project} in ${file}`, settings?.mcpServers)),
    ...listed(`project scope in ${mcpJson}`, readJsonOrUndefined(mcpJson, readFile)?.mcpServers),
  ];
}

const pathKey = (path, platform) => {
  const flavor = platform === 'win32' ? win32 : posix;
  const normalized = platform === 'win32' ? win32.normalize(path).toLowerCase() : posix.normalize(path);
  return normalized.endsWith(flavor.sep) && normalized.length > flavor.parse(normalized).root.length ? normalized.slice(0, -1) : normalized;
};

/** Whether two stored path strings name one path: separators and dot segments normalized, letter case ignored on win32 only. */
const sameStoredPath = (a, b, platform) => a === b || (typeof a === 'string' && typeof b === 'string' && pathKey(a, platform) === pathKey(b, platform));

const tailOf = (args) => {
  try {
    return parseRegistrationArgs(args);
  } catch {
    return undefined;
  }
};

/**
 * How a new registration argv would reach further than the stored user entry: each reason, or an
 * empty list when it reaches no further (same node, launch path, config and data dir; environments,
 * forwarded names, --write and --no-approval each a subset of what is stored).
 *
 * @param {{ command?: string, args?: string[], env?: Record<string, string> } | undefined} stored
 * @param {string[]} argv From registrationArgv.
 * @param {string} [platform] Paths compare case-blind with either separator on win32.
 * @returns {string[]}
 */
export function registrationWidens(stored, argv, platform = process.platform) {
  if (stored === undefined) return ['no registration of this name is stored yet'];
  const dash = argv.indexOf('--');
  const [nodePath, launchPath, ...serverArgs] = argv.slice(dash + 1);
  const names = argv.slice(0, dash).flatMap((arg, i, all) => (all[i - 1] === '--env' ? [arg.split('=')[0]] : []));
  const next = tailOf(serverArgs);
  const before = tailOf((stored.args ?? []).slice(1));
  if (next === undefined || before === undefined) return ['the stored registration does not read as a sql-server launch'];
  const reasons = [];
  const differs = (a, b) => !sameStoredPath(a, b, platform);
  if (differs(stored.command, nodePath)) reasons.push(`the node path changes from ${stored.command} to ${nodePath}`);
  if (differs(stored.args[0], launchPath)) reasons.push(`the launch path changes from ${stored.args[0]} to ${launchPath}`);
  if (differs(before.configPath, next.configPath)) reasons.push(`the config changes from ${before.configPath} to ${next.configPath}`);
  if (differs(before.dataDir, next.dataDir)) reasons.push(`the data dir changes from ${before.dataDir ?? '(none)'} to ${next.dataDir ?? '(none)'}`);
  for (const environment of next.environments.filter((e) => !before.environments.includes(e))) reasons.push(`environment ${environment} is added`);
  if (next.write && !before.write) reasons.push('--write is added');
  if (next.approvalOptOut && !before.approvalOptOut) reasons.push('--no-approval is added');
  for (const variable of names.filter((n) => !Object.hasOwn(stored.env ?? {}, n))) reasons.push(`the variable ${variable} is forwarded`);
  return reasons;
}

/**
 * @typedef {{ status: number | null, stdout: string, stderr: string, error?: Error }} RunResult
 * @typedef {(file: string, args: string[], options?: { cwd?: string }) => RunResult} Run
 */

/** How long one spawned call may run; `claude mcp get` health-checks the server it reads. */
export const SPAWN_TIMEOUT_MS = 60_000;

/** @returns {Run} A runner that spawns a file with an argv array and never a shell, killed after timeoutMs. */
export function spawnRunner(spawn = spawnSync, timeoutMs = SPAWN_TIMEOUT_MS) {
  return (file, args, { cwd } = {}) => {
    const { status, stdout, stderr, error } = spawn(file, args, { cwd, shell: false, windowsHide: true, encoding: 'utf8', timeout: timeoutMs });
    return { status, stdout, stderr, error };
  };
}

const isFileAt = (path) => statSync(path, { throwIfNoEntry: false })?.isFile() === true;

const pathValue = (env, platform) => {
  if (platform !== 'win32') return env.PATH;
  if (env.PATH !== undefined) return env.PATH;
  const key = Object.keys(env).find((name) => name.toLowerCase() === 'path');
  return key === undefined ? undefined : env[key];
};

/**
 * The first absolute PATH directory, in PATH order, holding a regular file with one of the names;
 * within it the earlier name wins. A relative or empty entry is skipped, since it would resolve
 * against the working directory.
 *
 * @param {{ env?: Record<string, string | undefined>, platform?: string, names: string[], isFile?: (path: string) => boolean }} input
 * @returns {{ path: string, name: string } | undefined}
 */
export function findOnPath({ env = process.env, platform = process.platform, names, isFile = isFileAt }) {
  const dirs = (pathValue(env, platform) ?? '')
    .split(platform === 'win32' ? ';' : ':')
    .filter((dir) => dir !== '' && isAbsolute(dir));
  for (const dir of dirs) {
    for (const name of names) {
      const path = join(dir, name);
      if (isFile(path)) return { path, name };
    }
  }
  return undefined;
}

/**
 * Finds the claude binary in the PATH directories only. When the first directory holding any
 * candidate holds only a claude.cmd or claude.ps1 launcher on win32, that is refused, not skipped:
 * Node cannot spawn either without a shell
 * (https://nodejs.org/api/child_process.html#spawning-bat-and-cmd-files-on-windows).
 *
 * @param {{ env?: Record<string, string | undefined>, platform?: string, isFile?: (path: string) => boolean }} [options]
 * @returns {{ path: string } | { refused: string }}
 */
export function resolveClaude({ env = process.env, platform = process.platform, isFile = isFileAt } = {}) {
  const binary = platform === 'win32' ? 'claude.exe' : 'claude';
  const names = platform === 'win32' ? [binary, 'claude.cmd', 'claude.ps1'] : [binary];
  const hit = findOnPath({ env, platform, names, isFile });
  if (hit === undefined) return { refused: 'claude is not on PATH' };
  if (hit.name !== binary) {
    return { refused: `the first claude on PATH is the ${hit.path} launcher, which cannot run without a shell; run the printed command instead` };
  }
  return { path: hit.path };
}

const SCOPE_LABELS = [
  ['User config', 'user'],
  ['Local config', 'local'],
  ['Project config', 'project'],
  ['Dynamic config', 'dynamic'],
];

/**
 * The scope `claude mcp get` reports for an entry: absent on a non-zero exit, else from its
 * `Scope:` line. The docs state no output format; the labels are those claude 2.1.334 prints.
 */
function scopeFromGet(result) {
  if (result.status !== 0) return 'absent';
  const label = /^\s*Scope:\s*(.*)$/m.exec(result.stdout ?? '')?.[1] ?? '';
  return SCOPE_LABELS.find(([prefix]) => label.startsWith(prefix))?.[1] ?? 'unknown';
}

const exitOf = ({ status, error }) => (error ? `could not start (${error.code ?? error.message})` : `exited with status ${status}`);

/**
 * Registers the server at user scope: `mcp remove --scope user <name>` when a user-scope entry is
 * present, then `mcp add` with the builder's argv, then a read-back that must find a user-scope
 * entry. Every claude call runs in a fresh empty directory, so no project .mcp.json or local entry
 * of the caller's directory can answer; the caller passes `shadowing`, the scopes of same-named
 * entries readRegistrations finds for the person's project, and any one of them refuses before a
 * spawn. An entry at any other scope is refused. It handles variable names only, never values.
 *
 * @param {object} input
 * @param {string} input.claudePath The resolved absolute claude binary.
 * @param {string[]} input.argv From registrationArgv.
 * @param {string} input.name The registration name in argv.
 * @param {Array<'local' | 'project'>} [input.shadowing]
 * @param {Run} [input.run]
 * @param {(name: string) => string} [input.scopeOf] absent, user, local, project, dynamic or unknown; defaults to `claude mcp get <name>`.
 * @param {string} [input.platform] For the printed commands.
 * @returns {{ ok: true, steps: Array<{ args: string[], status: number | null }> }
 *   | { ok: false, reason: string, steps: Array<{ args: string[], status: number | null }>, printedCommands?: ReturnType<typeof printedCommands> }}
 */
export function registerServer({ claudePath, argv, name, shadowing = [], run = spawnRunner(), scopeOf, platform = process.platform }) {
  if (shadowing.length > 0) {
    return { ok: false, reason: `an entry named ${name} at ${shadowing.join(' and ')} scope in this project would shadow a user entry; nothing changed`, steps: [] };
  }
  const cwd = mkdtempSync(join(tmpdir(), 'sql-server-setup-claude-'));
  try {
    return registerIn(cwd, { claudePath, argv, name, run, scopeOf, platform });
  } finally {
    rmSync(cwd, { recursive: true, force: true });
  }
}

function registerIn(cwd, { claudePath, argv, name, run, scopeOf, platform }) {
  const lookup = scopeOf ?? ((entry) => scopeFromGet(run(claudePath, ['mcp', 'get', entry], { cwd })));
  const steps = [];
  const step = (args) => {
    const result = run(claudePath, args, { cwd });
    steps.push({ args, status: result.status });
    return result;
  };

  let removed = false;
  const found = lookup(name);
  if (found !== 'absent' && found !== 'user') {
    return { ok: false, reason: `an entry named ${name} exists at ${found} scope, which setup does not manage; nothing changed`, steps };
  }
  if (found === 'user') {
    const remove = step(['mcp', 'remove', '--scope', 'user', name]);
    if (remove.status !== 0) return { ok: false, reason: `remove of ${name} ${exitOf(remove)}; nothing was added`, steps };
    removed = true;
  }

  const fail = (what) => {
    if (!removed) return { ok: false, reason: what, steps };
    return {
      ok: false,
      reason: `${what}; ${name} was removed, not re-added, so no registration named ${name} exists; run the printed add command to restore it`,
      steps,
      printedCommands: printedCommands(argv, { platform }),
    };
  };

  const add = step(argv);
  if (add.status !== 0) return fail(`add of ${name} ${exitOf(add)}`);
  if (!/^Added\b/m.test(add.stdout ?? '')) return fail(`add of ${name} exited 0 but printed no Added line`);
  const readBack = lookup(name);
  if (readBack !== 'user') {
    return fail(`the read-back after adding ${name} found ${readBack === 'absent' ? 'no entry' : `an entry at ${readBack} scope, not user scope`}`);
  }
  return { ok: true, steps };
}
