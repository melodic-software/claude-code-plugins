import { readFileSync } from 'node:fs';
import { meetsNodeFloor } from './check-setup.mjs';
import { spawnRunner } from './register.mjs';

const enginesFloor = () => JSON.parse(readFileSync(new URL('../../../package.json', import.meta.url), 'utf8')).engines.node;

/**
 * The check row for the node a registration runs: its path, its version and the engines floor.
 *
 * @param {{ execPath?: string, version?: string, engines?: string }} [options]
 * @returns {{ status: 'PASS' | 'FAIL', item: 'node', detail: string }}
 */
export function nodeRow({ execPath = process.execPath, version = process.versions.node, engines = enginesFloor() } = {}) {
  return {
    status: meetsNodeFloor(version, engines) ? 'PASS' : 'FAIL',
    item: 'node',
    detail: `${execPath} is ${version}; the server needs ${engines}`,
  };
}

/**
 * The version a node binary reports through `<path> --version`.
 *
 * @param {string} path
 * @param {{ run?: (file: string, args: string[]) => { status: number | null, stdout: string, error?: Error } }} [options]
 * @returns {{ ok: true, version: string } | { ok: false, reason: string }}
 */
export function nodeVersionOf(path, { run = spawnRunner() } = {}) {
  const result = run(path, ['--version']);
  if (result.status !== 0) {
    const how = result.error ? `could not start (${result.error.code ?? result.error.message})` : `exited with status ${result.status}`;
    return { ok: false, reason: `${path} --version ${how}` };
  }
  const match = /^v(\d+\.\d+\.\d+)\s*$/.exec(result.stdout ?? '');
  if (!match) return { ok: false, reason: `${path} --version printed no v<major>.<minor>.<patch> version` };
  return { ok: true, version: match[1] };
}
