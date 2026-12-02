import { spawnSync } from 'node:child_process';
import { existsSync } from 'node:fs';
import { isAbsolute, join } from 'node:path';
import { printedCommands } from './launch-command.mjs';

/**
 * @typedef {{ status: number | null, stdout: string, stderr: string, error?: Error }} RunResult
 * @typedef {(file: string, args: string[]) => RunResult} Run
 */

/** @returns {Run} A runner that spawns a file with an argv array and never a shell. */
export function spawnRunner(spawn = spawnSync) {
  return (file, args) => {
    const { status, stdout, stderr, error } = spawn(file, args, { shell: false, windowsHide: true, encoding: 'utf8' });
    return { status, stdout, stderr, error };
  };
}

const pathValue = (env, platform) => {
  if (platform !== 'win32') return env.PATH;
  if (env.PATH !== undefined) return env.PATH;
  const key = Object.keys(env).find((name) => name.toLowerCase() === 'path');
  return key === undefined ? undefined : env[key];
};

/**
 * Finds the claude binary in the PATH directories only. A relative or empty PATH entry is skipped,
 * since it would resolve against the working directory. On win32 a claude.cmd or claude.ps1
 * launcher is refused: Node cannot spawn either without a shell
 * (https://nodejs.org/api/child_process.html#spawning-bat-and-cmd-files-on-windows).
 *
 * @param {{ env?: Record<string, string | undefined>, platform?: string, exists?: (path: string) => boolean }} [options]
 * @returns {{ path: string } | { refused: string }}
 */
export function resolveClaude({ env = process.env, platform = process.platform, exists = existsSync } = {}) {
  const dirs = (pathValue(env, platform) ?? '')
    .split(platform === 'win32' ? ';' : ':')
    .filter((dir) => dir !== '' && isAbsolute(dir));
  const binary = platform === 'win32' ? 'claude.exe' : 'claude';
  for (const dir of dirs) {
    const candidate = join(dir, binary);
    if (exists(candidate)) return { path: candidate };
  }
  if (platform === 'win32') {
    for (const dir of dirs) {
      for (const launcher of ['claude.cmd', 'claude.ps1']) {
        const candidate = join(dir, launcher);
        if (exists(candidate)) {
          return { refused: `only the ${candidate} launcher is on PATH, and it cannot run without a shell; run the printed command instead` };
        }
      }
    }
  }
  return { refused: 'claude is not on PATH' };
}

const exitOf = ({ status, error }) => (error ? `could not start (${error.code ?? error.message})` : `exited with status ${status}`);

/**
 * Registers the server at user scope: `mcp remove --scope user <name>` when an entry is present,
 * then `mcp add` with the builder's argv, then a read-back. It handles variable names only, never values.
 *
 * @param {object} input
 * @param {string} input.claudePath The resolved absolute claude binary.
 * @param {string[]} input.argv From registrationArgv.
 * @param {string} input.name The registration name in argv.
 * @param {Run} [input.run]
 * @param {(name: string) => boolean} [input.exists] Whether a user-scope entry is present; defaults to `claude mcp get <name>` exiting 0.
 * @param {string} [input.platform] For the printed commands.
 * @returns {{ ok: true, steps: Array<{ args: string[], status: number | null }> }
 *   | { ok: false, reason: string, steps: Array<{ args: string[], status: number | null }>, printedCommands?: ReturnType<typeof printedCommands> }}
 */
export function registerServer({ claudePath, argv, name, run = spawnRunner(), exists, platform = process.platform }) {
  const present = exists ?? ((entry) => run(claudePath, ['mcp', 'get', entry]).status === 0);
  const steps = [];
  const step = (args) => {
    const result = run(claudePath, args);
    steps.push({ args, status: result.status });
    return result;
  };

  let removed = false;
  if (present(name)) {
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
  if (!present(name)) return fail(`the read-back after adding ${name} found no entry`);
  return { ok: true, steps };
}
