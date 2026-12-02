import { spawnSync } from 'node:child_process';
import { mkdtempSync, rmSync, statSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { isAbsolute, join } from 'node:path';
import { printedCommands } from './launch-command.mjs';

/**
 * @typedef {{ status: number | null, stdout: string, stderr: string, error?: Error }} RunResult
 * @typedef {(file: string, args: string[], options?: { cwd?: string }) => RunResult} Run
 */

/** @returns {Run} A runner that spawns a file with an argv array and never a shell. */
export function spawnRunner(spawn = spawnSync) {
  return (file, args, { cwd } = {}) => {
    const { status, stdout, stderr, error } = spawn(file, args, { cwd, shell: false, windowsHide: true, encoding: 'utf8' });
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
 * of the caller's directory can answer. An entry at any other scope is refused. It handles variable
 * names only, never values.
 *
 * @param {object} input
 * @param {string} input.claudePath The resolved absolute claude binary.
 * @param {string[]} input.argv From registrationArgv.
 * @param {string} input.name The registration name in argv.
 * @param {Run} [input.run]
 * @param {(name: string) => string} [input.scopeOf] absent, user, local, project, dynamic or unknown; defaults to `claude mcp get <name>`.
 * @param {string} [input.platform] For the printed commands.
 * @returns {{ ok: true, steps: Array<{ args: string[], status: number | null }> }
 *   | { ok: false, reason: string, steps: Array<{ args: string[], status: number | null }>, printedCommands?: ReturnType<typeof printedCommands> }}
 */
export function registerServer({ claudePath, argv, name, run = spawnRunner(), scopeOf, platform = process.platform }) {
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
