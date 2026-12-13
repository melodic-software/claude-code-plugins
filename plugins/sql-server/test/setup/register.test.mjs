import assert from 'node:assert/strict';
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, describe, it } from 'node:test';
import { registrationArgv } from '../../skills/setup/scripts/launch-command.mjs';
import { readRegistrations, registerServer, registrationWidens, resolveClaude, spawnRunner } from '../../skills/setup/scripts/register.mjs';

const root = mkdtempSync(join(tmpdir(), 'sql-server-setup-register-'));
after(() => rmSync(root, { recursive: true, force: true }));

/** A directory under the test root holding empty marker files; none is ever run. */
function binDir(name, files) {
  const dir = join(root, name);
  mkdirSync(dir, { recursive: true });
  for (const file of files) writeFileSync(join(dir, file), '');
  return dir;
}

describe('resolveClaude searches only the PATH directories', () => {
  const empty = binDir('empty', []);
  const native = binDir('native', ['claude.exe']);

  it('finds claude.exe in a PATH directory on win32', () => {
    const result = resolveClaude({ env: { PATH: [empty, native].join(';') }, platform: 'win32' });
    assert.deepEqual(result, { path: join(native, 'claude.exe') });
  });

  it('reads the Path key on win32 when PATH is absent', () => {
    assert.deepEqual(resolveClaude({ env: { Path: native }, platform: 'win32' }), { path: join(native, 'claude.exe') });
  });

  it('never finds a claude.exe that sits only in the working directory', () => {
    const cwdOnly = binDir('cwd-only', ['claude.exe']);
    const before = process.cwd();
    process.chdir(cwdOnly);
    try {
      const result = resolveClaude({ env: { PATH: ['', '.', empty].join(';') }, platform: 'win32' });
      assert.deepEqual(result, { refused: 'claude is not on PATH' });
    } finally {
      process.chdir(before);
    }
  });

  for (const shim of ['claude.cmd', 'claude.ps1']) {
    it(`refuses a ${shim} launcher on win32, naming it`, () => {
      const dir = binDir(`shim-${shim}`, [shim]);
      const result = resolveClaude({ env: { PATH: dir }, platform: 'win32' });
      assert.equal(result.path, undefined);
      assert.ok(result.refused.includes(join(dir, shim)), result.refused);
    });
  }

  it('refuses when nothing is found', () => {
    assert.deepEqual(resolveClaude({ env: { PATH: empty }, platform: 'win32' }), { refused: 'claude is not on PATH' });
    assert.deepEqual(resolveClaude({ env: {}, platform: 'win32' }), { refused: 'claude is not on PATH' });
  });

  it('finds claude on a POSIX PATH', () => {
    const wanted = join('/opt/tools/bin', 'claude');
    const result = resolveClaude({ env: { PATH: '/usr/bin:/opt/tools/bin' }, platform: 'linux', isFile: (path) => path === wanted });
    assert.deepEqual(result, { path: wanted });
  });
});

const CLAUDE = join(root, 'no-such-dir', 'claude.exe');
const ARGV = ['mcp', 'add', '--scope', 'user', '--transport', 'stdio', 'sql-server', '--', '/n/node', '/d/server/src/launch.mjs', '--config', '/c/sql.json', '--environment', 'alpha'];
const ADDED = { status: 0, stdout: 'Added stdio MCP server sql-server with command: /n/node to user config\n', stderr: '' };

/** A run that answers each call from the queue and records it. */
function scripted(...answers) {
  const calls = [];
  const run = (file, args) => {
    calls.push({ file, args });
    return answers.shift() ?? { status: 0, stdout: '', stderr: '' };
  };
  return { run, calls };
}
/** Answers each scope lookup from the queue: true is a user-scope entry, false is none. */
const presence = (...values) => {
  const asked = [];
  return { scopeOf: (name) => (asked.push(name), values.shift() ? 'user' : 'absent'), asked };
};

describe('registerServer adds, or removes then adds, at user scope', () => {
  it('adds once and reads the entry back when none is present', () => {
    const { run, calls } = scripted(ADDED);
    const { scopeOf, asked } = presence(false, true);
    const result = registerServer({ claudePath: CLAUDE, argv: ARGV, name: 'sql-server', run, scopeOf });
    assert.equal(result.ok, true, result.reason);
    assert.deepEqual(calls, [{ file: CLAUDE, args: ARGV }]);
    assert.deepEqual(asked, ['sql-server', 'sql-server']);
    assert.deepEqual(result.steps, [{ args: ARGV, status: 0 }]);
  });

  it('removes the present entry at user scope before adding', () => {
    const { run, calls } = scripted({ status: 0, stdout: '', stderr: '' }, ADDED);
    const { scopeOf } = presence(true, true);
    const result = registerServer({ claudePath: CLAUDE, argv: ARGV, name: 'sql-server', run, scopeOf });
    assert.equal(result.ok, true, result.reason);
    assert.deepEqual(calls.map((call) => call.args), [['mcp', 'remove', '--scope', 'user', 'sql-server'], ARGV]);
    for (const call of calls) {
      assert.equal(call.file, CLAUDE);
      assert.ok(Array.isArray(call.args));
    }
  });

  it('fails at add on a non-zero exit, naming the status', () => {
    const { run } = scripted({ status: 1, stdout: '', stderr: 'boom' });
    const result = registerServer({ claudePath: CLAUDE, argv: ARGV, name: 'sql-server', run, scopeOf: presence(false, false).scopeOf });
    assert.equal(result.ok, false);
    assert.match(result.reason, /add .*status 1/);
  });

  it('fails at add when stdout holds no Added line', () => {
    const { run } = scripted({ status: 0, stdout: 'nothing happened\n', stderr: '' });
    const result = registerServer({ claudePath: CLAUDE, argv: ARGV, name: 'sql-server', run, scopeOf: presence(false, true).scopeOf });
    assert.equal(result.ok, false);
    assert.match(result.reason, /add .*Added/);
  });

  it('fails at the read-back when the entry is not there after add', () => {
    const { run } = scripted(ADDED);
    const result = registerServer({ claudePath: CLAUDE, argv: ARGV, name: 'sql-server', run, scopeOf: presence(false, false).scopeOf });
    assert.equal(result.ok, false);
    assert.match(result.reason, /read-back/);
  });

  it('stops at a failed remove without adding', () => {
    const { run, calls } = scripted({ status: 1, stdout: '', stderr: '' });
    const result = registerServer({ claudePath: CLAUDE, argv: ARGV, name: 'sql-server', run, scopeOf: presence(true).scopeOf });
    assert.equal(result.ok, false);
    assert.match(result.reason, /remove .*status 1/);
    assert.equal(calls.length, 1);
  });

  it('says removed, not re-added, and prints the add, when add fails after a remove', () => {
    const { run } = scripted({ status: 0, stdout: '', stderr: '' }, { status: 1, stdout: '', stderr: '' });
    const result = registerServer({ claudePath: CLAUDE, argv: ARGV, name: 'sql-server', run, scopeOf: presence(true, false).scopeOf });
    assert.equal(result.ok, false);
    assert.match(result.reason, /removed, not re-added/);
    assert.match(result.reason, /sql-server/);
    assert.deepEqual(result.printedCommands.map((entry) => entry.shell), ['bash', 'powershell']);
    for (const { text } of result.printedCommands) assert.ok(text.startsWith('claude mcp add '), text);
  });

  it('decides presence with claude mcp get through the injected run when no scopeOf is given', () => {
    const userEntry = { status: 0, stdout: 'sql-server:\n  Scope: User config (available in all your projects)\n', stderr: '' };
    const { run, calls } = scripted({ status: 1, stdout: '', stderr: '' }, ADDED, userEntry);
    const result = registerServer({ claudePath: CLAUDE, argv: ARGV, name: 'sql-server', run });
    assert.equal(result.ok, true, result.reason);
    assert.deepEqual(calls.map((call) => call.args), [['mcp', 'get', 'sql-server'], ARGV, ['mcp', 'get', 'sql-server']]);
  });
});

describe('spawnRunner runs a file with an argv array and no shell', () => {
  it('passes shell false, windowsHide and utf8 to spawnSync', () => {
    const seen = [];
    const spawn = (file, args, options) => {
      seen.push({ file, args, options });
      return { status: 0, stdout: 'out', stderr: 'err' };
    };
    const result = spawnRunner(spawn)(CLAUDE, ['mcp', 'get', 'sql-server']);
    assert.deepEqual(result, { status: 0, stdout: 'out', stderr: 'err', error: undefined });
    assert.equal(seen.length, 1);
    assert.equal(seen[0].file, CLAUDE);
    assert.deepEqual(seen[0].args, ['mcp', 'get', 'sql-server']);
    assert.equal(seen[0].options.shell, false);
    assert.equal(seen[0].options.windowsHide, true);
    assert.equal(seen[0].options.encoding, 'utf8');
    assert.equal(seen[0].options.timeout, 60_000);
    spawnRunner(spawn, 5)(CLAUDE, ['--version']);
    assert.equal(seen[1].options.timeout, 5);
  });
});

describe('readRegistrations reads the stored entries from the files, never through claude', () => {
  const configDir = join(root, 'claude-config');
  const projectDir = join(root, 'project');
  mkdirSync(configDir, { recursive: true });
  mkdirSync(projectDir, { recursive: true });
  const entry = (tag) => ({ type: 'stdio', command: `/n/${tag}`, args: [] });

  it('finds the user entry, a local entry for the project and a project .mcp.json entry', () => {
    writeFileSync(
      join(configDir, '.claude.json'),
      JSON.stringify({ mcpServers: { 'sql-server': entry('user') }, projects: { [projectDir.replaceAll('\\', '/')]: { mcpServers: { 'sql-server': entry('local') } } } }),
    );
    writeFileSync(join(projectDir, '.mcp.json'), JSON.stringify({ mcpServers: { 'sql-server': entry('project') } }));
    const found = readRegistrations({ name: 'sql-server', projectDir, env: { CLAUDE_CONFIG_DIR: configDir } });
    assert.equal(found.file, join(configDir, '.claude.json'));
    assert.deepEqual([found.user.command, found.local.command, found.project.command], ['/n/user', '/n/local', '/n/project']);
  });

  it('finds nothing for another name, and treats a missing file as empty', () => {
    assert.deepEqual(readRegistrations({ name: 'other', projectDir, env: { CLAUDE_CONFIG_DIR: configDir } }), { file: join(configDir, '.claude.json') });
    const empty = join(root, 'no-config');
    assert.deepEqual(readRegistrations({ name: 'sql-server', projectDir: empty, env: { CLAUDE_CONFIG_DIR: empty } }), { file: join(empty, '.claude.json') });
  });
});

describe('registerServer refuses before any spawn when a project or local entry would shadow it', () => {
  it('spawns nothing and names the scopes', () => {
    const calls = [];
    const result = registerServer({ claudePath: '/c/claude', argv: ['mcp', 'add'], name: 'sql-server', shadowing: ['local'], run: () => calls.push(1) });
    assert.equal(result.ok, false);
    assert.match(result.reason, /local scope in this project would shadow/);
    assert.equal(calls.length, 0);
  });
});

describe('registrationWidens compares a new argv with the stored entry', () => {
  const dataDir = join(root, 'data');
  const base = {
    nodePath: join(root, 'node'),
    launchPath: join(dataDir, 'server', 'src', 'launch.mjs'),
    configPath: join(root, 'sql.json'),
    dataDir,
    envNames: ['A'],
    environments: ['alpha', 'beta'],
  };
  const argvOf = (overrides = {}) => registrationArgv({ ...base, ...overrides }).argv;
  const storedFrom = (argv) => {
    const dash = argv.indexOf('--');
    const env = Object.fromEntries(argv.slice(0, dash).flatMap((arg, i, all) => (all[i - 1] === '--env' ? [arg.split('=')] : [])));
    return { type: 'stdio', command: argv[dash + 1], args: argv.slice(dash + 2), env };
  };
  const stored = storedFrom(argvOf());

  it('finds nothing wider in the same argv or a narrower one', () => {
    assert.deepEqual(registrationWidens(stored, argvOf()), []);
    assert.deepEqual(registrationWidens(stored, argvOf({ environments: ['alpha'], envNames: [] })), []);
  });

  for (const [label, overrides, named] of [
    ['an added environment', { environments: ['alpha', 'beta', 'gamma'] }, /environment gamma is added/],
    ['--write', { write: true }, /--write is added/],
    ['--no-approval', { write: true, approvalOptOut: true }, /--no-approval is added/],
    ['a new forwarded variable', { envNames: ['A', 'B'] }, /variable B/],
    ['another config', { configPath: join(root, 'other.json') }, /config changes/],
    ['another node', { nodePath: join(root, 'node2') }, /node path changes/],
  ]) {
    it(`names ${label}`, () => {
      assert.ok(registrationWidens(stored, argvOf(overrides)).some((reason) => named.test(reason)));
    });
  }

  it('treats a missing entry as wider', () => {
    assert.deepEqual(registrationWidens(undefined, argvOf()), ['no registration of this name is stored yet']);
  });
});

describe('registrationWidens compares the four paths as paths', () => {
  const argvFrom = ({ node, launch, config, dataDir }) => ['--scope', 'user', 'sql-server', '--', node, launch, '--config', config, '--environment', 'alpha', '--data-dir', dataDir];
  const storedFrom = ({ node, launch, config, dataDir }) => ({ type: 'stdio', command: node, args: [launch, '--config', config, '--environment', 'alpha', '--data-dir', dataDir], env: {} });

  const winStored = { node: 'C:/Users/me/node.exe', launch: 'C:/Users/me/data/server/src/launch.mjs', config: 'C:/Users/me/sql.json', dataDir: '/Users/me/data' };
  const winNext = { node: 'C:\\Users\\me\\node.exe', launch: 'c:\\users\\ME\\data\\server\\src\\launch.mjs', config: 'C:\\Users\\Me\\sql.json', dataDir: '/users/ME/data' };

  it('finds nothing wider on win32 when the paths differ only by separator or letter case', () => {
    assert.deepEqual(registrationWidens(storedFrom(winStored), argvFrom(winNext), 'win32'), []);
  });

  for (const key of ['node', 'launch', 'config', 'dataDir']) {
    it(`names a really different ${key} path on win32, as written`, () => {
      const reasons = registrationWidens(storedFrom(winStored), argvFrom({ ...winNext, [key]: `${winNext[key]}2` }), 'win32');
      assert.equal(reasons.length, 1);
      assert.ok(reasons[0].includes(winStored[key]) && reasons[0].includes(`${winNext[key]}2`), reasons[0]);
    });
  }

  const posixStored = { node: '/opt/node/bin/node', launch: '/home/me/data/server/src/launch.mjs', config: '/home/me/sql.json', dataDir: '/home/me/data' };

  it('finds nothing wider on posix when the paths differ only by redundant separators or dot segments', () => {
    const next = { node: '/opt//node/bin/node', launch: '/home/me/./data/server/src/launch.mjs', config: '/home/me//sql.json', dataDir: '/home/me/data/.' };
    assert.deepEqual(registrationWidens(storedFrom(posixStored), argvFrom(next), 'linux'), []);
  });

  for (const key of ['node', 'launch', 'config', 'dataDir']) {
    it(`names a ${key} path differing only in case on posix`, () => {
      const reasons = registrationWidens(storedFrom(posixStored), argvFrom({ ...posixStored, [key]: posixStored[key].toUpperCase() }), 'linux');
      assert.equal(reasons.length, 1, reasons.join('; '));
    });

    it(`names a ${key} path differing only by a backslash on posix`, () => {
      const reasons = registrationWidens(storedFrom(posixStored), argvFrom({ ...posixStored, [key]: posixStored[key].replace(/\/(?=[^/]*$)/, '\\') }), 'linux');
      assert.equal(reasons.length, 1, reasons.join('; '));
    });
  }
});
