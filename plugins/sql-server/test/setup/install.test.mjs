// test-scope: plugins/sql-server/.claude-plugin/plugin.json plugins/sql-server/package.json plugins/sql-server/package-lock.json plugins/sql-server/schemas/*.json
// test-scope: plugins/sql-server/src/** plugins/sql-server/skills/**
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import { chmodSync, cpSync, existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:net';
import { tmpdir } from 'node:os';
import { join, relative, sep } from 'node:path';
import { createInterface } from 'node:readline';
import { after, before, describe, it } from 'node:test';
import { fileURLToPath, pathToFileURL } from 'node:url';
import {
  copySet,
  dependencies,
  install,
  npmInstaller,
  probeCopy,
  rollback,
  serverCopyState,
  serverLaunchPath,
} from '../../skills/setup/scripts/install.mjs';

const PLUGIN_ROOT = fileURLToPath(new URL('../../', import.meta.url));
const readJson = (path) => JSON.parse(readFileSync(path, 'utf8'));
const { version } = readJson(join(PLUGIN_ROOT, '.claude-plugin', 'plugin.json'));

const root = mkdtempSync(join(tmpdir(), 'sql-server-setup-install-'));
after(() => rmSync(root, { recursive: true, force: true }));
let made = 0;
const freshDir = (label) => {
  const dir = join(root, `${label}-${(made += 1)}`);
  mkdirSync(dir, { recursive: true });
  return dir;
};

const READER = { type: 'sql-login', user: { env: 'SQL_READER_USER' }, password: { env: 'SQL_READER_PASSWORD' } };
const configDir = freshDir('config');
const VALID_CONFIG = join(configDir, 'valid.json');
writeFileSync(VALID_CONFIG, JSON.stringify({ schemaVersion: 1, environments: { alpha: { server: 'localhost', databases: ['app'], auth: READER } } }));
const INVALID_CONFIG = join(configDir, 'invalid.json');
writeFileSync(INVALID_CONFIG, JSON.stringify({ schemaVersion: 1 }));

/** Writes a package.json stub for each dependency the staged copy declares, as npm ci would. */
const stubInstaller = (dir) => {
  for (const name of Object.keys(readJson(join(dir, 'package.json')).dependencies ?? {})) {
    const modules = join(dir, 'node_modules', ...name.split('/'));
    mkdirSync(modules, { recursive: true });
    writeFileSync(join(modules, 'package.json'), JSON.stringify({ name, version: '0.0.0' }));
  }
  return { ok: true };
};

const fakeCopy = (dir, copyVersion) => {
  mkdirSync(join(dir, '.claude-plugin'), { recursive: true });
  writeFileSync(join(dir, '.claude-plugin', 'plugin.json'), JSON.stringify({ version: copyVersion }));
  writeFileSync(join(dir, 'package.json'), JSON.stringify({ dependencies: {} }));
};
const versionIn = (dir) => readJson(join(dir, '.claude-plugin', 'plugin.json')).version;

/** Sorted recursive listing of a tree with the SHA-256 of every file. */
const treeDigest = (dir) =>
  readdirSync(dir, { recursive: true })
    .map(String)
    .sort()
    .map((path) => {
      const full = join(dir, path);
      return statSync(full).isDirectory() ? `${path}/` : `${path} ${createHash('sha256').update(readFileSync(full)).digest('hex')}`;
    });

const loadable = async () => ({ ok: true });

/** A copy of this plugin's source tree that reports another version. */
const sourceAtVersion = (sourceVersion) => {
  const dir = freshDir('source');
  for (const path of copySet(PLUGIN_ROOT)) cpSync(join(PLUGIN_ROOT, path), join(dir, path), { recursive: true });
  writeFileSync(join(dir, '.claude-plugin', 'plugin.json'), JSON.stringify({ version: sourceVersion }));
  return dir;
};

/** A stdio client for one server process; stop() ends it and waits for the exit. */
function startServer(launchPath, args, cwd) {
  const child = spawn(process.execPath, [launchPath, ...args], { cwd, stdio: ['pipe', 'pipe', 'pipe'], windowsHide: true });
  const waiting = new Map();
  let next = 0;
  createInterface({ input: child.stdout }).on('line', (line) => {
    const message = JSON.parse(line);
    waiting.get(message.id)?.(message);
  });
  const exited = new Promise((resolve) => child.once('exit', resolve));
  return {
    child,
    request(method, params = {}) {
      next += 1;
      const id = next;
      const answered = new Promise((resolve) => waiting.set(id, resolve));
      child.stdin.write(`${JSON.stringify({ jsonrpc: '2.0', id, method, params })}\n`);
      return answered;
    },
    async stop() {
      child.stdin.end();
      const timer = setTimeout(() => child.kill(), 5000);
      await exited;
      clearTimeout(timer);
    },
  };
}
const toolNames = async (server) => {
  await server.request('initialize', { protocolVersion: '2025-11-25', capabilities: {}, clientInfo: { name: 'test', version: '0' } });
  const answer = await server.request('tools/list');
  return answer.result.tools.map((tool) => tool.name);
};

describe('copySet and dependencies are derived from the source tree', () => {
  it('covers src, the manifests and every new URL target outside src', () => {
    const targets = [];
    for (const file of readdirSync(join(PLUGIN_ROOT, 'src'), { recursive: true }).map(String).filter((path) => path.endsWith('.mjs'))) {
      const full = join(PLUGIN_ROOT, 'src', file);
      const pieces = readFileSync(full, 'utf8').split('new URL(').slice(1);
      for (const piece of pieces) {
        const literal = piece.trimStart();
        const quote = literal[0];
        if (quote !== "'" && quote !== '"') continue;
        const target = relative(PLUGIN_ROOT, fileURLToPath(new URL(literal.slice(1, literal.indexOf(quote, 1)), pathToFileURL(full))));
        if (!target.startsWith(`src${sep}`)) targets.push(target);
      }
    }
    assert.ok(targets.length > 0, 'the scan found no new URL target outside src');
    const set = copySet(PLUGIN_ROOT);
    const covered = (path) => set.some((entry) => path === entry || path.startsWith(`${entry}${sep}`));
    const required = ['src', 'schemas', join('.claude-plugin', 'plugin.json'), 'package.json', 'package-lock.json', ...targets];
    for (const path of required) assert.ok(covered(path), `${path} is not in the copy set ${set.join(', ')}`);
  });

  it('lists the dependencies package.json declares', () => {
    assert.deepEqual(dependencies(PLUGIN_ROOT), Object.keys(readJson(join(PLUGIN_ROOT, 'package.json')).dependencies));
  });
});

describe('install stages, swaps and keeps one previous copy', () => {
  it('leaves only server after a first install', async () => {
    const dataDir = freshDir('first');
    const result = await install({ dataDir, installer: stubInstaller });
    assert.equal(result.ok, true, result.reason);
    assert.deepEqual(readdirSync(dataDir), ['server']);
    assert.equal(versionIn(join(dataDir, 'server')), version);
    assert.equal(serverLaunchPath(dataDir), join(dataDir, 'server', 'src', 'launch.mjs'));
    assert.ok(existsSync(serverLaunchPath(dataDir)));
  });

  it('reports unchanged and runs no installer when the live copy is current', async () => {
    const dataDir = freshDir('unchanged');
    await install({ dataDir, installer: stubInstaller });
    let ran = 0;
    const result = await install({ dataDir, installer: (dir) => ((ran += 1), stubInstaller(dir)) });
    assert.equal(result.ok, true);
    assert.equal(result.outcome, 'unchanged');
    assert.equal(ran, 0);
  });

  it('keeps exactly one previous copy, and rollback swaps the two each time', async () => {
    const dataDir = freshDir('upgrade');
    fakeCopy(join(dataDir, 'server'), '0.0.1');
    fakeCopy(join(dataDir, 'server.previous'), '0.0.0');
    const installed = await install({ dataDir, installer: stubInstaller });
    assert.equal(installed.ok, true, installed.reason);
    assert.deepEqual(readdirSync(dataDir).sort(), ['server', 'server.previous']);
    assert.equal(versionIn(join(dataDir, 'server')), version);
    assert.equal(versionIn(join(dataDir, 'server.previous')), '0.0.1');

    const back = await rollback({ dataDir, configPath: VALID_CONFIG, environments: ['alpha'], probe: loadable });
    assert.equal(back.ok, true, back.reason);
    assert.equal(versionIn(join(dataDir, 'server')), '0.0.1');
    assert.equal(versionIn(join(dataDir, 'server.previous')), version);
    assert.equal(serverCopyState({ dataDir, pluginVersion: version }).state, 'rolled-back');

    const forward = await rollback({ dataDir, configPath: VALID_CONFIG, environments: ['alpha'], probe: loadable });
    assert.equal(forward.ok, true, forward.reason);
    assert.deepEqual(readdirSync(dataDir).sort(), ['server', 'server.previous']);
    assert.equal(versionIn(join(dataDir, 'server')), version);
    assert.equal(serverCopyState({ dataDir, pluginVersion: version }).state, 'current');
  });

  it('leaves server and server.previous byte-identical when the installer fails', async () => {
    const dataDir = freshDir('failed');
    fakeCopy(join(dataDir, 'server'), '0.0.1');
    fakeCopy(join(dataDir, 'server.previous'), '0.0.0');
    const before = treeDigest(dataDir);
    const result = await install({ dataDir, installer: () => ({ ok: false, reason: 'npm ci exited with status 1' }) });
    assert.equal(result.ok, false);
    assert.match(result.reason, /status 1/);
    assert.deepEqual(treeDigest(dataDir), before);
    assert.equal(existsSync(join(dataDir, 'server.next')), false);
  });

  it('serves the same tools from a staged copy as from the source tree', async () => {
    const dataDir = freshDir('serve');
    await install({ dataDir, installer: stubInstaller });
    const source = startServer(join(PLUGIN_ROOT, 'src', 'launch.mjs'), ['--config', VALID_CONFIG, '--environment', 'alpha'], freshDir('cwd'));
    const staged = startServer(serverLaunchPath(dataDir), ['--config', VALID_CONFIG, '--environment', 'alpha'], freshDir('cwd'));
    try {
      const names = await toolNames(staged);
      assert.ok(names.includes('describe_environments'), names.join(', '));
      assert.deepEqual(names, await toolNames(source));
    } finally {
      await Promise.all([source.stop(), staged.stop()]);
    }
  });

  it('swaps while the installed copy has a running process, which keeps answering', async () => {
    const dataDir = freshDir('running');
    assert.equal((await install({ dataDir, sourceRoot: sourceAtVersion('9.9.9'), installer: stubInstaller })).ok, true);

    const running = startServer(serverLaunchPath(dataDir), ['--config', VALID_CONFIG, '--environment', 'alpha'], freshDir('cwd'));
    try {
      const before = await toolNames(running);
      const beforeTree = treeDigest(dataDir);
      const result = await install({ dataDir, installer: stubInstaller });
      if (result.ok) {
        assert.equal(versionIn(join(dataDir, 'server')), version);
        assert.equal(versionIn(join(dataDir, 'server.previous')), '9.9.9');
      } else {
        assert.match(result.reason, /server/);
        assert.deepEqual(treeDigest(dataDir), beforeTree);
      }
      const again = await running.request('tools/list');
      assert.deepEqual(again.result.tools.map((tool) => tool.name), before);
      assert.equal(running.child.exitCode, null);
      process.stdout.write(`# swap while running on ${process.platform}: ${result.ok ? 'swapped, process still answering' : `refused: ${result.reason}`}\n`);
    } finally {
      await running.stop();
    }
  });

  it('a process started before the swap loads a lazy dependency from the new copy, so install asks for a reconnect', async () => {
    const dataDir = freshDir('lazy');
    assert.equal((await install({ dataDir, sourceRoot: sourceAtVersion('9.9.9'), installer: stubInstaller })).ok, true);
    const marker = join(freshDir('lazy-marker'), 'loaded');
    const markingInstaller = (dir) => {
      stubInstaller(dir);
      const tedious = join(dir, 'node_modules', 'tedious');
      writeFileSync(join(tedious, 'package.json'), JSON.stringify({ name: 'tedious', version: '0.0.0', type: 'module', main: 'index.js' }));
      writeFileSync(join(tedious, 'index.js'), `import { writeFileSync } from 'node:fs';\nwriteFileSync(process.env.LAZY_MARKER, ${JSON.stringify(join(dir, 'node_modules'))});\n`);
      return { ok: true };
    };
    const env = { ...process.env, LAZY_MARKER: marker, SQL_READER_USER: 'reader', SQL_READER_PASSWORD: 'a-long-enough-password' };
    const child = spawn(process.execPath, [serverLaunchPath(dataDir), '--config', VALID_CONFIG, '--environment', 'alpha'], { cwd: freshDir('cwd'), env, stdio: ['pipe', 'pipe', 'ignore'], windowsHide: true });
    const answers = new Map();
    createInterface({ input: child.stdout }).on('line', (line) => {
      const message = JSON.parse(line);
      answers.get(message.id)?.(message);
    });
    const ask = (id, method, params) => {
      const answered = new Promise((resolve) => answers.set(id, resolve));
      child.stdin.write(`${JSON.stringify({ jsonrpc: '2.0', id, method, params })}\n`);
      return answered;
    };
    try {
      await ask(1, 'initialize', { protocolVersion: '2025-11-25', capabilities: {}, clientInfo: { name: 'test', version: '0' } });
      const result = await install({ dataDir, installer: markingInstaller });
      assert.equal(result.ok, true, result.reason);
      await ask(2, 'tools/call', { name: 'query', arguments: { database: 'app', sql: 'SELECT 1' } });
      assert.equal(readFileSync(marker, 'utf8'), join(dataDir, 'server.next', 'node_modules'));
    } finally {
      child.stdin.end();
      child.kill();
    }
  });

  it('refuses through the default npm installer when npm exits 1, and leaves the live copy', async () => {
    const dataDir = freshDir('shim');
    fakeCopy(join(dataDir, 'server'), '0.0.1');
    const shimDir = freshDir('shim-bin');
    const marker = join(shimDir, 'npm-ran');
    let env;
    if (process.platform === 'win32') {
      writeFileSync(join(shimDir, 'npm.cmd'), `@echo off\r\necho ran> "${marker}"\r\nexit /b 1\r\n`);
      env = { Path: shimDir, SystemRoot: process.env.SystemRoot };
    } else {
      writeFileSync(join(shimDir, 'npm'), `#!/bin/sh\necho ran > '${marker}'\nexit 1\n`);
      chmodSync(join(shimDir, 'npm'), 0o755);
      env = { PATH: shimDir };
    }
    const result = await install({ dataDir, installer: npmInstaller({ env }) });
    assert.equal(existsSync(marker), true, `the npm shim did not run: ${result.reason}`);
    assert.equal(result.ok, false);
    assert.match(result.reason, /status 1\b/);
    assert.equal(versionIn(join(dataDir, 'server')), '0.0.1');
    assert.equal(existsSync(join(dataDir, 'server', 'src')), false);
  });
});

describe('rollback refuses and changes nothing when it cannot swap safely', () => {
  it('refuses with no previous copy', async () => {
    const dataDir = freshDir('no-previous');
    fakeCopy(join(dataDir, 'server'), '0.0.1');
    const before = treeDigest(dataDir);
    const result = await rollback({ dataDir, configPath: VALID_CONFIG, environments: ['alpha'], probe: loadable });
    assert.equal(result.ok, false);
    assert.match(result.reason, /server\.previous/);
    assert.deepEqual(treeDigest(dataDir), before);
  });

  it('refuses when the probe says the previous copy cannot load the config', async () => {
    const dataDir = freshDir('cannot-load');
    fakeCopy(join(dataDir, 'server'), '0.0.1');
    fakeCopy(join(dataDir, 'server.previous'), '0.0.0');
    const before = treeDigest(dataDir);
    const probe = async () => ({ ok: false, reason: 'the copy exited before answering (exit 2)' });
    const result = await rollback({ dataDir, configPath: VALID_CONFIG, environments: ['alpha'], probe });
    assert.equal(result.ok, false);
    assert.match(result.reason, /exited before answering \(exit 2\)/);
    assert.deepEqual(treeDigest(dataDir), before);
  });

  it('refuses while a staging directory is left over, naming it', async () => {
    const dataDir = freshDir('leftover');
    fakeCopy(join(dataDir, 'server'), '0.0.1');
    fakeCopy(join(dataDir, 'server.previous'), '0.0.0');
    mkdirSync(join(dataDir, 'server.next'));
    const before = treeDigest(dataDir);
    const result = await rollback({ dataDir, configPath: VALID_CONFIG, environments: ['alpha'], probe: loadable });
    assert.equal(result.ok, false);
    assert.ok(result.reason.includes(join(dataDir, 'server.next')), result.reason);
    assert.deepEqual(treeDigest(dataDir), before);
  });
});

describe('the default probe starts the copy against the current config', () => {
  const dataDir = freshDir('probe');
  const copy = join(dataDir, 'server');
  const probeWith = async (configPath, environments) => {
    const children = [];
    const tracked = (...args) => {
      const child = spawn(...args);
      children.push(child);
      return child;
    };
    const result = await probeCopy(copy, { configPath, environments, spawn: tracked });
    assert.equal(children.length, 1);
    assert.ok(children[0].exitCode !== null || children[0].signalCode !== null, 'the probed server is still running');
    return result;
  };

  before(async () => {
    assert.equal((await install({ dataDir, installer: stubInstaller })).ok, true);
  });

  it('passes for a config the copy can load', async () => {
    const result = await probeWith(VALID_CONFIG, ['alpha']);
    assert.equal(result.ok, true, result.reason);
  });

  it('refuses an invalid config', async () => {
    const result = await probeWith(INVALID_CONFIG, ['alpha']);
    assert.equal(result.ok, false);
    assert.match(result.reason, /config-invalid/);
  });

  it('refuses an environment the config does not name', async () => {
    const result = await probeWith(VALID_CONFIG, ['missing']);
    assert.equal(result.ok, false);
    assert.match(result.reason, /config-invalid/);
  });
});

describe('the probe replays the registration tail in its own data dir and touches no secret or database', () => {
  const dataDir = freshDir('probe-tail');
  const copy = join(dataDir, 'server');
  before(async () => {
    assert.equal((await install({ dataDir, installer: stubInstaller })).ok, true);
  });

  it('passes --write, --no-approval and its own --data-dir, with an env holding only PATH, SystemRoot and the forwarded names', async () => {
    let seen;
    const recording = (file, args, options) => {
      seen = { args, env: options.env };
      return spawn(file, args, options);
    };
    const env = { ...process.env, SQL_READER_USER: 'u', UNRELATED_SECRET: 'x' };
    await probeCopy(copy, { configPath: VALID_CONFIG, environments: ['alpha'], write: true, approvalOptOut: true, envNames: ['SQL_READER_USER'], env, spawn: recording });
    assert.deepEqual(seen.args.slice(1, 3), ['--config', VALID_CONFIG]);
    assert.equal(seen.args[3], '--data-dir');
    assert.notEqual(seen.args[4], dataDir);
    assert.deepEqual(seen.args.slice(5), ['--environment', 'alpha', '--write', '--no-approval']);
    assert.equal(seen.env.SQL_READER_USER, 'u');
    assert.equal(seen.env.UNRELATED_SECRET, undefined);
    assert.ok(Object.keys(seen.env).every((key) => ['path', 'systemroot', 'sql_reader_user'].includes(key.toLowerCase())), Object.keys(seen.env).join());
  });

  it('runs no command secret helper, opens no connection and leaves the real data dir unchanged', async () => {
    const marker = join(freshDir('helper'), 'helper-ran');
    const listener = createServer((socket) => {
      connections += 1;
      socket.destroy();
    });
    let connections = 0;
    await new Promise((resolve) => listener.listen(0, '127.0.0.1', resolve));
    const helper = [process.execPath, '-e', `require('fs').writeFileSync(${JSON.stringify(marker)}, 'ran');process.stdout.write('secret-value')`];
    const configPath = join(freshDir('helper-config'), 'sql.json');
    writeFileSync(configPath, JSON.stringify({
      schemaVersion: 1,
      environments: { alpha: { server: '127.0.0.1', port: listener.address().port, databases: ['app'], auth: { type: 'sql-login', user: { env: 'SQL_READER_USER' }, password: { command: helper } } } },
    }));
    const before = treeDigest(dataDir);
    try {
      const result = await probeCopy(copy, { configPath, environments: ['alpha'], envNames: ['SQL_READER_USER'] });
      assert.equal(result.ok, true, result.reason);
    } finally {
      await new Promise((resolve) => listener.close(resolve));
    }
    assert.equal(existsSync(marker), false);
    assert.equal(connections, 0);
    assert.deepEqual(treeDigest(dataDir), before);
  });
});

describe('npm under a directory holding parentheses and an ampersand', () => {
  it('runs the npm launcher there and reports its exit status', async () => {
    const dataDir = freshDir('paren');
    fakeCopy(join(dataDir, 'server'), '0.0.1');
    const shimDir = join(freshDir('paren-bin'), 'tools (x86) & more');
    mkdirSync(shimDir);
    const marker = join(shimDir, 'npm-ran');
    let env;
    if (process.platform === 'win32') {
      writeFileSync(join(shimDir, 'npm.cmd'), `@echo off\r\necho ran> "${marker}"\r\nexit /b 3\r\n`);
      env = { Path: shimDir, SystemRoot: process.env.SystemRoot };
    } else {
      writeFileSync(join(shimDir, 'npm'), `#!/bin/sh\necho ran > '${marker}'\nexit 3\n`);
      chmodSync(join(shimDir, 'npm'), 0o755);
      env = { PATH: shimDir };
    }
    const result = await install({ dataDir, installer: npmInstaller({ env }) });
    assert.equal(existsSync(marker), true, `the npm shim did not run: ${result.reason}`);
    assert.match(result.reason, /status 3\b/);
    assert.equal(versionIn(join(dataDir, 'server')), '0.0.1');
  });
});

describe('rollback probes the real previous copy before swapping', () => {
  it('refuses a config the previous copy cannot load, then swaps for one it can', async () => {
    const dataDir = freshDir('real-rollback');
    assert.equal((await install({ dataDir, sourceRoot: sourceAtVersion('9.9.9'), installer: stubInstaller })).ok, true);
    assert.equal((await install({ dataDir, installer: stubInstaller })).ok, true);
    const before = treeDigest(dataDir);

    const refused = await rollback({ dataDir, configPath: INVALID_CONFIG, environments: ['alpha'] });
    assert.equal(refused.ok, false);
    assert.match(refused.reason, /config-invalid/);
    assert.deepEqual(treeDigest(dataDir), before);

    const back = await rollback({ dataDir, configPath: VALID_CONFIG, environments: ['alpha'] });
    assert.equal(back.ok, true, back.reason);
    assert.equal(back.restoredVersion, '9.9.9');
    assert.equal(back.previousVersion, version);
  });
});

describe('serverCopyState names the live copy against the plugin version', () => {
  it('reports none, other-version and current', async () => {
    const dataDir = freshDir('state');
    assert.equal(serverCopyState({ dataDir, pluginVersion: version }).state, 'none');
    fakeCopy(join(dataDir, 'server'), '0.0.1');
    fakeCopy(join(dataDir, 'server.previous'), '0.0.0');
    assert.deepEqual(serverCopyState({ dataDir, pluginVersion: version }), {
      state: 'other-version',
      liveVersion: '0.0.1',
      previousVersion: '0.0.0',
      missingDependencies: [],
    });
    assert.equal(serverCopyState({ dataDir, pluginVersion: '0.0.1' }).state, 'current');
  });
});
