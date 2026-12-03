// test-scope: plugins/sql-server/.claude-plugin/plugin.json plugins/sql-server/package.json plugins/sql-server/package-lock.json
// test-scope: plugins/sql-server/src/** plugins/sql-server/skills/**
import assert from 'node:assert/strict';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { isAbsolute, join } from 'node:path';
import { after, describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';
import { install, npmInstaller, rollback, serverCopyState } from '../../skills/setup/scripts/install.mjs';
import { printedCommands, registrationArgv } from '../../skills/setup/scripts/launch-command.mjs';
import { registerServer, resolveClaude } from '../../skills/setup/scripts/register.mjs';

const PLUGIN_ROOT = fileURLToPath(new URL('../../', import.meta.url));
const { version } = JSON.parse(readFileSync(join(PLUGIN_ROOT, '.claude-plugin', 'plugin.json'), 'utf8'));

const root = mkdtempSync(join(tmpdir(), 'sql-server-setup-hardening-'));
after(() => rmSync(root, { recursive: true, force: true }));
let made = 0;
const freshDir = (label) => {
  const dir = join(root, `${label}-${(made += 1)}`);
  mkdirSync(dir, { recursive: true });
  return dir;
};
const withFiles = (label, files) => {
  const dir = freshDir(label);
  for (const file of files) writeFileSync(join(dir, file), '');
  return dir;
};

describe('registrationArgv refuses control characters and PowerShell quote characters, not other letters', () => {
  const dataDir = freshDir('argv');
  const base = {
    nodePath: process.execPath,
    launchPath: join(dataDir, 'server', 'src', 'launch.mjs'),
    configPath: join(dataDir, 'sql-server.json'),
    dataDir,
    environments: ['alpha'],
  };

  for (const [label, overrides] of [
    ['a registration name holding a typographic apostrophe', { name: 'x’;calc;’' }],
    ['an environment holding a typographic apostrophe', { environments: ['x’;calc;’'] }],
    ['a registration name holding a control character', { name: 'a\tb' }],
    ['a config path holding a control character', { configPath: join(dataDir, 'cfg\u0007.json') }],
    ['a data dir holding a C1 control character', { dataDir: join(dataDir, 'd\u0085') }],
  ]) {
    it(`refuses ${label}`, () => {
      const result = registrationArgv({ ...base, ...overrides });
      assert.equal(result.ok, false);
      assert.match(result.reason, /control character or a quote look-alike/);
    });
  }

  it('accepts a config path and a data dir holding a non-ASCII letter', () => {
    const result = registrationArgv({ ...base, configPath: join(dataDir, 'café.json'), dataDir: join(dataDir, 'données') });
    assert.equal(result.ok, true, result.reason);
    assert.ok(result.argv.includes(join(dataDir, 'café.json')));
  });

  it('doubles every apostrophe form PowerShell reads as a single quote', () => {
    const [bash, powershell] = printedCommands(['mcp', 'get', 'x’;calc;’'], { platform: 'linux' });
    assert.equal(powershell.text, "claude mcp get 'x’’;calc;’’'");
    assert.equal(bash.text, "claude mcp get 'x’;calc;’'");
    const [, every] = printedCommands(['a\'b‘c’d‚e‛f'], { platform: 'linux' });
    assert.equal(every.text, "claude 'a''b‘‘c’’d‚‚e‛‛f'");
  });
});

// Output as claude 2.1.334 printed it under a scratch CLAUDE_CONFIG_DIR (add, get present, get absent: user
// scope recorded; the project and local labels come from a string search of the same binary); the docs
// do not state the format.
const USER = '  Scope: User config (available in all your projects)';
const PROJECT = '  Scope: Project config (shared via .mcp.json)';
const LOCAL = '  Scope: Local config (private to you in this project)';
const got = (scopeLine) => ({ status: 0, stdout: `sql-server:\n${scopeLine}\n  Status: ✔ Connected\n  Type: stdio\n`, stderr: '' });
const ABSENT = { status: 1, stdout: '', stderr: 'No MCP server named "sql-server". Run `claude mcp add` to add one.\n' };
const ADDED = {
  status: 0,
  stdout: 'Added stdio MCP server sql-server with command: /n/node /d/server/src/launch.mjs to user config\nFile modified: /home/u/.claude.json\n',
  stderr: '',
};
const CLAUDE = join(root, 'no-such-dir', 'claude.exe');
const ARGV = ['mcp', 'add', '--scope', 'user', '--transport', 'stdio', 'sql-server', '--', '/n/node', '/d/server/src/launch.mjs', '--config', '/c/sql.json', '--environment', 'alpha'];

/** A runner that answers from the queue and records each call with its options and cwd contents. */
function scripted(...answers) {
  const calls = [];
  const run = (file, args, options = {}) => {
    const cwd = options.cwd;
    calls.push({ file, args, cwd, cwdEntries: cwd && existsSync(cwd) ? readdirSync(cwd) : undefined });
    return answers.shift() ?? { status: 0, stdout: '', stderr: '' };
  };
  return { run, calls };
}

describe('registerServer runs every claude call in an empty temporary cwd and counts only a user-scope entry as present', () => {
  it('runs get, add and the read-back in an empty temporary cwd it removes afterwards', () => {
    const { run, calls } = scripted(ABSENT, ADDED, got(USER));
    const result = registerServer({ claudePath: CLAUDE, argv: ARGV, name: 'sql-server', run });
    assert.equal(result.ok, true, result.reason);
    assert.equal(calls.length, 3);
    for (const call of calls) {
      assert.ok(typeof call.cwd === 'string' && isAbsolute(call.cwd), `no absolute cwd for ${call.args.join(' ')}`);
      assert.notEqual(call.cwd, process.cwd());
      assert.deepEqual(call.cwdEntries, []);
      assert.equal(existsSync(call.cwd), false, `${call.cwd} was left behind`);
    }
  });

  for (const [label, scopeLine] of [
    ['project', PROJECT],
    ['local', LOCAL],
  ]) {
    it(`refuses, touching nothing, when get answers with a ${label}-scope entry`, () => {
      const { run, calls } = scripted(got(scopeLine));
      const result = registerServer({ claudePath: CLAUDE, argv: ARGV, name: 'sql-server', run });
      assert.equal(result.ok, false);
      assert.match(result.reason, new RegExp(`${label} scope`));
      assert.deepEqual(calls.map((call) => call.args), [['mcp', 'get', 'sql-server']]);
    });
  }

  it('fails the read-back when the entry found after add is not user scope', () => {
    const { run } = scripted(ABSENT, ADDED, got(PROJECT));
    const result = registerServer({ claudePath: CLAUDE, argv: ARGV, name: 'sql-server', run });
    assert.equal(result.ok, false);
    assert.match(result.reason, /read-back.*project scope/);
  });

  it('removes and re-adds a present user-scope entry', () => {
    const { run, calls } = scripted(got(USER), { status: 0, stdout: '', stderr: '' }, ADDED, got(USER));
    const result = registerServer({ claudePath: CLAUDE, argv: ARGV, name: 'sql-server', run });
    assert.equal(result.ok, true, result.reason);
    assert.deepEqual(calls.map((call) => call.args[1]), ['get', 'remove', 'add', 'get']);
  });
});

/** Writes a manifest so the directory reads as a server copy of that version. */
const fakeCopy = (dir, copyVersion) => {
  mkdirSync(join(dir, '.claude-plugin'), { recursive: true });
  writeFileSync(join(dir, '.claude-plugin', 'plugin.json'), JSON.stringify({ version: copyVersion }));
  writeFileSync(join(dir, 'package.json'), JSON.stringify({ dependencies: {} }));
};
const versionIn = (dir) => JSON.parse(readFileSync(join(dir, '.claude-plugin', 'plugin.json'), 'utf8')).version;
const stubInstaller = (dir) => {
  for (const name of Object.keys(JSON.parse(readFileSync(join(dir, 'package.json'), 'utf8')).dependencies ?? {})) {
    mkdirSync(join(dir, 'node_modules', ...name.split('/')), { recursive: true });
    writeFileSync(join(dir, 'node_modules', ...name.split('/'), 'package.json'), '{}');
  }
  return { ok: true };
};
const layoutOf = (label, dirs) => {
  const dataDir = freshDir(label);
  for (const [name, copyVersion] of Object.entries(dirs)) fakeCopy(join(dataDir, name), copyVersion);
  return dataDir;
};

const listing = (dir) => readdirSync(dir, { recursive: true }).map(String).sort();

describe('serverCopyState reads every leftover layout and renames nothing', () => {
  for (const [label, dirs, expected] of [
    ['an install killed after its second rename', { 'server.previous': '0.0.1', 'server.swap': '0.0.0', 'server.next': '9.9.9' }, { interrupted: 'an interrupted install' }],
    ['a first-upgrade install killed after its first rename', { 'server.previous': '0.0.1', 'server.next': '9.9.9' }, { interrupted: 'an interrupted install' }],
    ['a rollback killed after its first rename', { 'server.swap': '0.0.1', 'server.previous': '0.0.0' }, { interrupted: 'an interrupted rollback' }],
    ['a rollback killed after its second rename', { server: '0.0.0', 'server.swap': '0.0.1' }, { interrupted: 'an interrupted swap' }],
    ['only server.previous left', { 'server.previous': '0.0.1' }, { previousOnly: true }],
    ['an intact layout', { server: '0.0.1', 'server.previous': '0.0.0' }, {}],
  ]) {
    it(`reports ${label}`, () => {
      const dataDir = layoutOf('read', dirs);
      const before = listing(dataDir);
      const state = serverCopyState({ dataDir, pluginVersion: version });
      assert.equal(state.interrupted, expected.interrupted);
      assert.equal(state.previousOnly, expected.previousOnly);
      assert.deepEqual(listing(dataDir), before);
    });
  }

  it('reports an empty or relative data dir as invalid', () => {
    assert.equal(serverCopyState({ dataDir: '', pluginVersion: version }).state, 'invalid');
    assert.equal(serverCopyState({ dataDir: 'relative', pluginVersion: version }).state, 'invalid');
  });
});

describe('install and rollback finish a swap killed between renames before anything else runs', () => {
  it('install moves server.swap back to server.previous when server is live and server.previous is missing', async () => {
    const dataDir = layoutOf('half-swap', { server: '0.0.0', 'server.swap': '0.0.1' });
    const result = await install({ dataDir, installer: stubInstaller });
    assert.equal(result.ok, true, result.reason);
    assert.match(result.recovered, /interrupted swap/);
    assert.deepEqual(readdirSync(dataDir).sort(), ['server', 'server.previous']);
    assert.equal(versionIn(join(dataDir, 'server.previous')), '0.0.0');
  });

  it('rollback finishes a half swap, then rolls back to the recovered previous copy', async () => {
    const dataDir = layoutOf('half-swap-rollback', { server: '0.0.0', 'server.swap': '0.0.1' });
    const result = await rollback({ dataDir, configPath: join(dataDir, 'none.json'), environments: ['alpha'], probe: async () => ({ ok: true }) });
    assert.equal(result.ok, true, result.reason);
    assert.match(result.recovered, /interrupted swap/);
    assert.equal(versionIn(join(dataDir, 'server')), '0.0.1');
    assert.equal(versionIn(join(dataDir, 'server.previous')), '0.0.0');
  });

  it('install refuses, changing nothing, when only server.previous is left', async () => {
    const dataDir = layoutOf('only-previous-install', { 'server.previous': '0.0.1' });
    const before = listing(dataDir);
    const result = await install({ dataDir, installer: stubInstaller });
    assert.equal(result.ok, false);
    assert.match(result.reason, /run rollback/);
    assert.deepEqual(listing(dataDir), before);
  });

  it('rollback restores a lone server.previous only after its probe passes', async () => {
    const dataDir = layoutOf('only-previous-rollback', { 'server.previous': '0.0.1' });
    const before = listing(dataDir);
    const refused = await rollback({ dataDir, configPath: join(dataDir, 'none.json'), environments: ['alpha'], probe: async () => ({ ok: false, reason: 'cannot load' }) });
    assert.equal(refused.ok, false);
    assert.deepEqual(listing(dataDir), before);
    const probed = [];
    const back = await rollback({ dataDir, configPath: join(dataDir, 'none.json'), environments: ['alpha'], probe: async (copy) => (probed.push(copy), { ok: true }) });
    assert.equal(back.ok, true, back.reason);
    assert.deepEqual(probed, [join(dataDir, 'server.previous')]);
    assert.deepEqual(readdirSync(dataDir), ['server']);
    assert.equal(versionIn(join(dataDir, 'server')), '0.0.1');
  });

  for (const dataDir of ['', 'relative']) {
    it(`install and rollback refuse the data dir ${JSON.stringify(dataDir)} before touching anything`, async () => {
      assert.match((await install({ dataDir, installer: stubInstaller })).reason, /not an absolute path/);
      assert.match((await rollback({ dataDir, configPath: '/x.json', environments: ['alpha'], probe: async () => ({ ok: true }) })).reason, /not an absolute path/);
    });
  }

  it('install recovers first, then installs over the restored copy', async () => {
    const dataDir = layoutOf('install-recovers', { 'server.previous': '0.0.1', 'server.swap': '0.0.0', 'server.next': '9.9.9' });
    const result = await install({ dataDir, installer: stubInstaller });
    assert.equal(result.ok, true, result.reason);
    assert.match(result.recovered, /server\.previous/);
    assert.deepEqual(readdirSync(dataDir).sort(), ['server', 'server.previous']);
    assert.equal(versionIn(join(dataDir, 'server')), version);
    assert.equal(versionIn(join(dataDir, 'server.previous')), '0.0.1');
  });

  it('rollback recovers first, then rolls back from the restored layout', async () => {
    const dataDir = layoutOf('rollback-recovers', { 'server.swap': '0.0.1', 'server.previous': '0.0.0' });
    const result = await rollback({ dataDir, configPath: join(dataDir, 'none.json'), environments: ['alpha'], probe: async () => ({ ok: true }) });
    assert.equal(result.ok, true, result.reason);
    assert.match(result.recovered, /interrupted rollback/);
    assert.equal(versionIn(join(dataDir, 'server')), '0.0.0');
    assert.equal(versionIn(join(dataDir, 'server.previous')), '0.0.1');
  });
});

describe('install resolves npm from absolute PATH directories and runs it by absolute path', () => {
  const NPM_CI = ['ci', '--omit=dev', '--ignore-scripts', '--no-audit', '--no-fund'];
  const recording = () => {
    const calls = [];
    const spawn = (file, args, options) => {
      calls.push({ file, args, options });
      return { status: 0, stdout: '', stderr: '' };
    };
    return { spawn, calls };
  };

  it('runs one verbatim cmd.exe /d /s /c line quoting the absolute npm.cmd on win32, skipping relative PATH entries', () => {
    const systemRoot = freshDir('windows');
    const npmDir = withFiles('npm-bin', ['npm.cmd']);
    const { spawn, calls } = recording();
    const result = npmInstaller({ env: { Path: ['', '.', 'relative-bin', npmDir].join(';'), SystemRoot: systemRoot }, platform: 'win32', spawn })(freshDir('staging'));
    assert.equal(result.ok, true, result.reason);
    assert.equal(calls.length, 1);
    assert.equal(calls[0].file, join(systemRoot, 'System32', 'cmd.exe'));
    assert.deepEqual(calls[0].args, ['/d', '/s', '/c', `""${join(npmDir, 'npm.cmd')}" ${NPM_CI.join(' ')}"`]);
    assert.equal(calls[0].options.windowsVerbatimArguments, true);
  });

  for (const bad of ['a"b', 'a%PATH%b']) {
    it(`refuses on win32, spawning nothing, when the npm directory holds ${bad.includes('%') ? '%' : '"'}`, () => {
      const { spawn, calls } = recording();
      const isFile = (path) => path.endsWith('npm.cmd');
      const result = npmInstaller({ env: { Path: `C:\\${bad}`, SystemRoot: 'C:\\Windows' }, platform: 'win32', spawn, isFile })(freshDir('staging'));
      assert.equal(result.ok, false);
      assert.match(result.reason, /cannot quote/);
      assert.equal(calls.length, 0);
    });
  }

  it('refuses without spawning when npm sits only in the working directory', () => {
    const cwdOnly = withFiles('npm-cwd', ['npm.cmd']);
    const { spawn, calls } = recording();
    const before = process.cwd();
    process.chdir(cwdOnly);
    try {
      const result = npmInstaller({ env: { Path: '.', SystemRoot: freshDir('windows') }, platform: 'win32', spawn })(freshDir('staging'));
      assert.equal(result.ok, false);
      assert.match(result.reason, /npm is not on PATH/);
      assert.equal(calls.length, 0);
    } finally {
      process.chdir(before);
    }
  });

  it('spawns the absolute npm path on POSIX', () => {
    const wanted = join('/opt/b', 'npm');
    const { spawn, calls } = recording();
    const result = npmInstaller({ env: { PATH: '/opt/a:/opt/b' }, platform: 'linux', spawn, isFile: (path) => path === wanted })(freshDir('staging'));
    assert.equal(result.ok, true, result.reason);
    assert.equal(calls[0].file, wanted);
    assert.deepEqual(calls[0].args, NPM_CI);
  });
});

describe('resolveClaude takes the first PATH directory holding any claude candidate', () => {
  it('refuses a shim in an earlier directory instead of reaching a later claude.exe', () => {
    const shimDir = withFiles('shim-first', ['claude.cmd']);
    const nativeDir = withFiles('native-later', ['claude.exe']);
    const result = resolveClaude({ env: { PATH: [shimDir, nativeDir].join(';') }, platform: 'win32' });
    assert.equal(result.path, undefined);
    assert.ok(result.refused?.includes(join(shimDir, 'claude.cmd')), result.refused);
  });

  it('prefers claude.exe over a shim in the same directory', () => {
    const both = withFiles('both', ['claude.cmd', 'claude.exe']);
    assert.deepEqual(resolveClaude({ env: { PATH: both }, platform: 'win32' }), { path: join(both, 'claude.exe') });
  });

  it('ignores a directory named claude.exe', () => {
    const decoy = freshDir('decoy');
    mkdirSync(join(decoy, 'claude.exe'));
    const nativeDir = withFiles('native', ['claude.exe']);
    assert.deepEqual(resolveClaude({ env: { PATH: [decoy, nativeDir].join(';') }, platform: 'win32' }), { path: join(nativeDir, 'claude.exe') });
  });
});
