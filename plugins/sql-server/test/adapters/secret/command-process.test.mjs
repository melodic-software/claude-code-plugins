import assert from 'node:assert/strict';
import { execFile, spawn as realSpawn } from 'node:child_process';
import { mkdtempSync, realpathSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, describe, it } from 'node:test';
import { promisify } from 'node:util';
import { createCommandSecretProvider } from '../../../src/adapters/secret/command.mjs';

const run = promisify(execFile);
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
const WIN = process.platform === 'win32';
const realClock = { setTimeout: (callback, ms) => setTimeout(callback, ms), clearTimeout: (handle) => clearTimeout(handle) };
const LABEL = 'environments.alpha.auth.password';

const dirs = [];
after(() => dirs.forEach((dir) => rmSync(dir, { recursive: true, force: true })));
const tempDir = () => {
  const dir = mkdtempSync(join(tmpdir(), 'sql-server-cmd-'));
  dirs.push(dir);
  return dir;
};
const canonical = (dir) => {
  const real = realpathSync.native(dir);
  return WIN ? real.toLowerCase() : real;
};

const provider = (overrides = {}) =>
  createCommandSecretProvider({ env: process.env, allowedEnv: [], cwd: tempDir(), timeoutMs: 20000, maxStdoutBytes: 1 << 20, clock: realClock, ...overrides });

const REPORT = "process.stdout.write(JSON.stringify({ names: Object.keys(process.env), cwd: process.cwd() }) + '\\n')";

describe('the command secret provider: the child it starts', () => {
  it('CMD-CHILD sees no server variable outside the allowed set and runs in the configured directory', async () => {
    const sentinel = `sentinel-7c-${Math.random().toString(16).slice(2)}`;
    const cwd = tempDir();
    const secrets = provider({ cwd, env: { ...process.env, SQL_SENTINEL_PASSWORD: sentinel } });
    const report = JSON.parse(await secrets.resolve({ command: [process.execPath, '-e', REPORT] }, { key: 'alpha/read', label: LABEL }));
    const names = report.names.map((name) => name.toUpperCase());
    assert.equal(names.includes('SQL_SENTINEL_PASSWORD'), false);
    assert.ok(names.includes('PATH'), `PATH crosses: ${report.names.join(',')}`);
    assert.equal(canonical(report.cwd), canonical(cwd));
    assert.notEqual(canonical(report.cwd), canonical(process.cwd()));
    await secrets.close();
  });

  it(`CMD-CHILD lets a listed name cross${WIN ? ', matched case-insensitively' : ''}`, async () => {
    const secrets = provider({
      env: { ...process.env, Sql_Helper_Store: 'alpha-store', SQL_OTHER: 'beta' },
      allowedEnv: [WIN ? 'SQL_HELPER_STORE' : 'Sql_Helper_Store'],
    });
    const report = JSON.parse(await secrets.resolve({ command: [process.execPath, '-e', REPORT] }, { key: 'alpha/read', label: LABEL }));
    assert.ok(report.names.includes('Sql_Helper_Store'), report.names.join(','));
    assert.equal(report.names.includes('SQL_OTHER'), false);
    await secrets.close();
  });
});

/** The tree the adapter must end: an intermediate that is not Node, holding a long-lived grandchild. */
const TREE = WIN ? [process.env.ComSpec, '/d', '/c', 'ping -n 30 127.0.0.1'] : ['/bin/sh', '-c', 'sleep 30 & wait'];

const WMI_SCRIPT =
  "([wmisearcher]'SELECT ProcessId,ParentProcessId,Name FROM Win32_Process').Get() | " +
  "ForEach-Object { '{0} {1} {2}' -f $_.ProcessId, $_.ParentProcessId, $_.Name }";

/** @returns {Promise<{ pid: number, name: string }[]>} every live descendant of `root` */
async function descendants(root) {
  if (WIN) {
    const env = Object.fromEntries(Object.entries(process.env).filter(([name]) => name.toUpperCase() !== 'PSMODULEPATH'));
    const shell = join(process.env.SystemRoot, 'System32', 'WindowsPowerShell', 'v1.0', 'powershell.exe');
    const { stdout } = await run(shell, ['-NoLogo', '-NoProfile', '-NonInteractive', '-Command', WMI_SCRIPT], { env, windowsHide: true });
    const rows = stdout
      .split(/\r?\n/)
      .filter(Boolean)
      .map((line) => line.split(' '))
      .map(([pid, parent, ...name]) => ({ pid: Number(pid), parent: Number(parent), name: name.join(' ') }));
    const found = [];
    const pending = [root];
    while (pending.length > 0) {
      const parent = pending.pop();
      for (const row of rows.filter((candidate) => candidate.parent === parent)) {
        found.push(row);
        pending.push(row.pid);
      }
    }
    return found;
  }
  const found = [];
  const pending = [root];
  while (pending.length > 0) {
    const parent = pending.pop();
    const { stdout } = await run('/bin/ps', ['-o', 'pid=,comm=', '--ppid', String(parent)]).catch(() => ({ stdout: '' }));
    for (const line of stdout.split('\n').map((text) => text.trim()).filter(Boolean)) {
      const [pid, ...name] = line.split(/\s+/);
      found.push({ pid: Number(pid), name: name.join(' ') });
      pending.push(Number(pid));
    }
  }
  return found;
}

/** Polls until the long-lived grandchild exists, so every PID is known before the kill. */
async function treeOf(child) {
  for (let attempt = 0; attempt < 20; attempt += 1) {
    const found = await descendants(child.pid);
    if (found.some(({ name }) => /^(ping|sleep)/i.test(name))) return found;
    await sleep(100);
  }
  throw new Error(`no grandchild appeared under ${child.pid}`);
}

const alive = (pid) => {
  try {
    process.kill(pid, 0);
    return true;
  } catch (error) {
    if (error.code === 'ESRCH') return false;
    throw error;
  }
};

const reap = (pids) => {
  for (const pid of pids) {
    try {
      process.kill(pid, 'SIGKILL');
    } catch {
      // Already gone.
    }
  }
};

/** A provider whose spawn records the direct child it starts. */
function recordingProvider(overrides) {
  const children = [];
  const spawn = (file, args, options) => {
    const child = realSpawn(file, args, options);
    children.push(child);
    return child;
  };
  return { secrets: provider({ spawn, ...overrides }), children };
}

describe('the command secret provider: ending the process tree', () => {
  it('CMD-TREE a timed-out helper leaves no process of its tree alive 2 s after the call returns', async () => {
    const { secrets, children } = recordingProvider({ timeoutMs: WIN ? 6000 : 3000 });
    const pending = secrets.resolve({ command: TREE }, { key: 'alpha/read', label: LABEL });
    pending.catch(() => {});
    const [child] = children;
    const tree = [{ pid: child.pid, name: 'intermediate' }, ...(await treeOf(child))];
    try {
      assert.ok(tree.length >= 2, `the tree holds a grandchild: ${JSON.stringify(tree)}`);
      await assert.rejects(pending, (error) => error.code === 'secret-command-timeout' && error.timedOut === true);
      await sleep(2000);
      assert.deepEqual(
        tree.filter(({ pid }) => alive(pid)),
        [],
        'every process of the tree is gone',
      );
    } finally {
      reap(tree.map(({ pid }) => pid));
      await secrets.close();
    }
  });

  it('CMD-TREE control: ending only the direct child leaves the grandchild alive, so the check can fail', async () => {
    const child = realSpawn(TREE[0], TREE.slice(1), { stdio: ['ignore', 'pipe', 'ignore'], windowsHide: true });
    const tree = await treeOf(child);
    const grandchildren = tree.filter(({ name }) => /^(ping|sleep)/i.test(name));
    try {
      child.kill('SIGKILL');
      await sleep(2000);
      assert.equal(alive(child.pid), false, 'the direct child is gone');
      assert.ok(grandchildren.length > 0);
      assert.deepEqual(
        grandchildren.filter(({ pid }) => !alive(pid)),
        [],
        'the grandchild outlives a direct-child kill',
      );
    } finally {
      reap(tree.map(({ pid }) => pid));
      child.stdout.destroy();
    }
  });

  it('CMD-TREE close ends an in-flight hung tree, leaving no process alive 2 s later', async () => {
    const { secrets, children } = recordingProvider({ timeoutMs: 30000 });
    const pending = secrets.resolve({ command: TREE }, { key: 'alpha/read', label: LABEL });
    pending.catch(() => {});
    const [child] = children;
    const tree = [{ pid: child.pid, name: 'intermediate' }, ...(await treeOf(child))];
    try {
      await secrets.close();
      await assert.rejects(pending, { code: 'secret-command-closed' });
      await sleep(2000);
      assert.deepEqual(tree.filter(({ pid }) => alive(pid)), []);
    } finally {
      reap(tree.map(({ pid }) => pid));
    }
  });
});
