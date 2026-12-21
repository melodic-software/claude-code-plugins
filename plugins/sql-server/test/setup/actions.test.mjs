// test-scope: plugins/sql-server/* # a --yes install copies the whole plugin root (copySet lists its '' target)
import assert from 'node:assert/strict';
import { spawn, spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { cpSync, existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, statSync, symlinkSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createInterface } from 'node:readline';
import { after, describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';
import { createFakeClock } from '../../src/adapters/clock/fake.mjs';
import { createFakeConfigSource } from '../../src/adapters/config/fake.mjs';
import { RELOAD_STATE_FILE, loadConfig, parseConfigBytes, writeReloadState } from '../../src/adapters/config/file.mjs';
import { createConfigGenerations } from '../../src/kernel/session/config-generation.mjs';
import { runSetup } from '../../skills/setup/scripts/check-setup.mjs';
import { controllingPaths, coversCommand, denySetRows, readSettings, ruleCovers } from '../../skills/setup/scripts/deny-set.mjs';
import { serverLaunchPath } from '../../skills/setup/scripts/install.mjs';
import { registrationArgv } from '../../skills/setup/scripts/launch-command.mjs';

const PLUGIN_ROOT = fileURLToPath(new URL('../../', import.meta.url));
const CHECK_SETUP = join(PLUGIN_ROOT, 'skills', 'setup', 'scripts', 'check-setup.mjs');
const { version } = JSON.parse(readFileSync(join(PLUGIN_ROOT, '.claude-plugin', 'plugin.json'), 'utf8'));
const root = mkdtempSync(join(tmpdir(), 'sql-server-setup-actions-'));
after(() => rmSync(root, { recursive: true, force: true }));
let made = 0;
const freshDir = (label) => {
  const dir = join(root, `${label}-${(made += 1)}`);
  mkdirSync(dir, { recursive: true });
  return dir;
};
const sha = (path) => createHash('sha256').update(readFileSync(path)).digest('hex');
const treeDigest = (dir) =>
  readdirSync(dir, { recursive: true })
    .map(String)
    .sort()
    .map((path) => (statSync(join(dir, path)).isDirectory() ? `${path}/` : `${path} ${sha(join(dir, path))}`));

const READER = { type: 'sql-login', user: { env: 'SQL_READER_USER' }, password: { env: 'SQL_READER_PASSWORD' } };
const environment = (server = 'localhost') => ({ server, databases: ['app'], auth: READER });

/** One sandbox per test: a project dir, a config dir outside it, a data dir and a scratch Claude config dir. */
function sandbox(config = { schemaVersion: 1, environments: { alpha: environment() } }) {
  const base = freshDir('box');
  const dirs = Object.fromEntries(['project', 'config', 'data', 'claude'].map((name) => [name, join(base, name)]));
  for (const dir of Object.values(dirs)) mkdirSync(dir);
  const configPath = join(dirs.config, 'sql-server.json');
  writeFileSync(configPath, `${JSON.stringify(config, null, 2)}\n`);
  const env = { PATH: process.env.PATH, SystemRoot: process.env.SystemRoot, CLAUDE_CONFIG_DIR: dirs.claude, SQL_READER_USER: 'reader-name' };
  const calls = { registerServer: [], resolveClaude: 0 };
  const deps = {
    registerServer: (input) => (calls.registerServer.push(input), { ok: true, steps: [] }),
    resolveClaude: () => ((calls.resolveClaude += 1), { path: join(base, 'claude.exe') }),
    installer: (dir) => {
      for (const name of Object.keys(JSON.parse(readFileSync(join(dir, 'package.json'), 'utf8')).dependencies)) {
        mkdirSync(join(dir, 'node_modules', ...name.split('/')), { recursive: true });
        writeFileSync(join(dir, 'node_modules', ...name.split('/'), 'package.json'), '{}');
      }
      return { ok: true };
    },
    probe: async () => ({ ok: true }),
  };
  const run = async (...argv) => {
    const out = [];
    const err = [];
    const status = await runSetup([...argv, '--config', configPath, '--data-dir', dirs.data], { out: (l) => out.push(l), err: (l) => err.push(l), env, projectDir: dirs.project, deps });
    return { status, stdout: out.join('\n'), stderr: err.join('\n') };
  };
  /** Stores a user registration naming this config, as `claude mcp add` would have. */
  const register = (environments = ['alpha']) => {
    const { argv } = registrationArgv({
      envNames: ['SQL_READER_USER', 'SQL_READER_PASSWORD'],
      nodePath: process.execPath,
      launchPath: serverLaunchPath(dirs.data),
      configPath,
      dataDir: dirs.data,
      environments,
    });
    const dash = argv.indexOf('--');
    const env = { SQL_READER_USER: '${SQL_READER_USER}', SQL_READER_PASSWORD: '${SQL_READER_PASSWORD}' };
    writeFileSync(join(dirs.claude, '.claude.json'), JSON.stringify({ mcpServers: { 'sql-server': { type: 'stdio', command: argv[dash + 1], args: argv.slice(dash + 2), env } } }));
  };
  /** Re-stores the entry register() writes wherever place puts it, as a whole .claude.json. */
  const restore = (place) => {
    register();
    const file = join(dirs.claude, '.claude.json');
    writeFileSync(file, JSON.stringify(place(JSON.parse(readFileSync(file, 'utf8')).mcpServers['sql-server'])));
  };
  return { dirs, configPath, env, calls, deps, run, register, restore };
}

/**
 * Runs the server's config generations over an in-memory file through each config in turn and writes
 * what they publish to dataDir with the server's own writer, so the reload state is the producer's output.
 * Its first config is the one the server starts on; returns the state last published.
 */
function publishReloadState(dataDir, [first, ...changes]) {
  const source = createFakeConfigSource(first);
  let published;
  const generations = createConfigGenerations({
    source,
    parse: parseConfigBytes,
    launch: { environments: Object.keys(first.environments), write: false },
    serve: (bound) => new Map([...bound].map(([name, binding]) => [name, { binding }])),
    retire: () => {},
    clock: createFakeClock(),
    publish: (state) => {
      published = state;
      writeReloadState(dataDir, state);
    },
  });
  for (const config of changes) {
    source.set(config);
    generations.current();
  }
  generations.close();
  return published;
}
const PROD = { schemaVersion: 1, environments: { prod: environment() } };
/** Replaces prod's databases list with one that keeps no name already listed: the server closes prod and holds the added name. */
const PROD_REPLACED = { schemaVersion: 1, environments: { prod: { ...environment(), databases: ['other'] } } };

const ACTIONS = ['init', 'add-environment', 'edit-environment', 'remove-environment', 'check', 'status', 'diff', 'apply', 'rollback', 'resolve-pending'];

describe('the setup CLI lists its ten actions', () => {
  it('prints every action under --help', async () => {
    const out = [];
    assert.equal(await runSetup(['--help'], { out: (l) => out.push(l) }), 0);
    for (const action of ACTIONS) {
      assert.match(out.join('\n'), new RegExp(`^ {2}${action} `, 'm'));
    }
  });

  it('names only real actions in the skill argument-hint, leading with check and marking a shortened set with …', () => {
    const hint = /^argument-hint: "(.*)"$/m.exec(readFileSync(join(PLUGIN_ROOT, 'skills', 'setup', 'SKILL.md'), 'utf8'))?.[1] ?? '';
    const listed = /^\[([^\]]+)\]/.exec(hint)?.[1].split('|') ?? [];
    const named = listed.filter((item) => item !== '…');
    assert.equal(named[0], 'check', hint);
    assert.deepEqual(named.filter((item) => !ACTIONS.includes(item)), [], hint);
    assert.equal(listed.at(-1) === '…', named.length < ACTIONS.length, `a set that leaves actions out ends with …: ${hint}`);
    assert.ok(hint.length <= 100, `the hint fits the 100-character argument-hint budget: ${hint.length}`);
  });
});

describe('diff, apply, check and status change nothing (B13, S142)', () => {
  it('leaves the config, the data dir and the Claude config byte-identical, even over a leftover swap', async () => {
    const box = sandbox();
    for (const [name, copyVersion] of [['server', version], ['server.swap', '0.0.1']]) {
      mkdirSync(join(box.dirs.data, name, '.claude-plugin'), { recursive: true });
      writeFileSync(join(box.dirs.data, name, '.claude-plugin', 'plugin.json'), JSON.stringify({ version: copyVersion }));
    }
    box.register();
    const proposed = join(box.dirs.config, 'proposed.json');
    writeFileSync(proposed, JSON.stringify({ schemaVersion: 1, environments: { alpha: environment(), beta: environment('127.0.0.1') } }));
    const unchanged = join(box.dirs.config, 'unchanged.json');
    writeFileSync(unchanged, readFileSync(box.configPath));
    const before = [treeDigest(box.dirs.config), treeDigest(box.dirs.data), treeDigest(box.dirs.claude)];
    const diff = await box.run('diff', '--proposed', proposed);
    assert.equal(diff.status, 0, diff.stderr);
    assert.match(diff.stdout, /^widening \/environments\/beta added/m);
    const widening = await box.run('apply', '--proposed', proposed);
    assert.match(widening.stdout, /^This change widens the config, so apply_config refuses it; edit .+ by hand/);
    const apply = await box.run('apply', '--proposed', unchanged);
    assert.equal(JSON.parse(apply.stdout).expectedFingerprint, `sha256:${sha(box.configPath)}`);
    const check = await box.run('check');
    assert.match(check.stdout, /^FAIL {2}server copy: .* shows an interrupted swap; init or rollback finishes it/m);
    await box.run('status');
    assert.deepEqual([treeDigest(box.dirs.config), treeDigest(box.dirs.data), treeDigest(box.dirs.claude)], before);
    assert.equal(box.calls.resolveClaude + box.calls.registerServer.length, 0);
  });

  it('prints the apply_config request for a fix while the config file on disk is invalid, leaving the widening check to the server', async () => {
    const box = sandbox();
    box.register();
    const fixed = join(box.dirs.config, 'fixed.json');
    writeFileSync(fixed, readFileSync(box.configPath));
    writeFileSync(box.configPath, '{ not json');
    const apply = await box.run('apply', '--proposed', fixed);
    assert.equal(apply.status, 0, apply.stderr);
    const request = JSON.parse(apply.stdout);
    assert.equal(request.expectedFingerprint, `sha256:${sha(box.configPath)}`);
    assert.equal(request.configText, readFileSync(fixed, 'utf8'));
  });

  it('reports the registration server path missing as a FAIL (S115)', async () => {
    const box = sandbox();
    box.register();
    const check = await box.run('check');
    assert.equal(check.status, 1);
    assert.match(check.stdout, /^FAIL {2}registration sql-server server: .*launch\.mjs is missing/m);
    assert.match(check.stdout, /^PASS {2}registration sql-server: user entry .* names this config/m);
  });

  it('FAILs a registered node that is not an absolute path and never runs it', async () => {
    const box = sandbox();
    box.restore((entry) => ({ mcpServers: { 'sql-server': { ...entry, command: 'node' } } }));
    const ran = [];
    box.deps.run = (file) => (ran.push(file), { status: 0, stdout: 'v24.0.0\n', stderr: '' });
    const check = await box.run('check');
    assert.equal(check.status, 1);
    assert.match(check.stdout, /^FAIL {2}node: node that sql-server runs is not an absolute path/m);
    assert.deepEqual(ran, []);
  });

  it('status reports a reload state that does not parse as a JSON line instead of stopping', async () => {
    const box = sandbox();
    writeFileSync(join(box.dirs.data, RELOAD_STATE_FILE), '{"pending": [');
    const status = await box.run('status');
    assert.equal(status.status, 0, status.stderr);
    const line = status.stdout.split('\n').map((text) => JSON.parse(text)).find(({ kind }) => kind === 'pending-widening');
    assert.match(line.error, /does not parse$/);
    assert.equal(line.keys, undefined);
  });

  it('check and status report an environment the server closed when nothing is pending', async () => {
    const box = sandbox();
    const state = publishReloadState(box.dirs.data, [PROD, PROD_REPLACED, PROD]);
    assert.deepEqual([state.pending, state.closed], [[], ['prod']], 'restoring the list clears the hold, but prod stays closed');
    const check = await box.run('check');
    assert.match(check.stdout, new RegExp(`^WARN {2}pending widening: .*\\bprod\\b closed since ${state.since.replaceAll('.', '\\.')}`, 'm'));
    assert.doesNotMatch(check.stdout, /^PASS {2}pending widening/m);
    const status = await box.run('status');
    assert.equal(status.status, 0, status.stderr);
    const line = status.stdout.split('\n').map((text) => JSON.parse(text)).find(({ kind }) => kind === 'pending-widening');
    assert.deepEqual(line, { kind: 'pending-widening', keys: [], closed: ['prod'] });
  });

  it('check reports held widening and a closed environment together', async () => {
    const box = sandbox();
    const state = publishReloadState(box.dirs.data, [PROD, PROD_REPLACED]);
    assert.deepEqual([state.pending, state.closed], [['/environments/prod/databases'], ['prod']]);
    const check = await box.run('check');
    assert.match(check.stdout, /^WARN {2}pending widening: \/environments\/prod\/databases held .*\bprod\b closed/m);
  });

  for (const broken of ['.claude.json', '.mcp.json']) {
    it(`check reports a ${broken} that does not parse as a FAIL row and status as a JSON line, instead of stopping`, async () => {
      const box = sandbox();
      const file = join(broken === '.mcp.json' ? box.dirs.project : box.dirs.claude, broken);
      writeFileSync(file, '{');
      const check = await box.run('check');
      assert.equal(check.status, 1, check.stderr);
      assert.ok(check.stdout.split('\n').includes(`FAIL  registration sql-server: ${file} does not parse as JSON`), check.stdout);
      assert.match(check.stdout, /^PASS {2}config: /m);
      const status = await box.run('status');
      assert.equal(status.status, 0, status.stderr);
      const line = status.stdout.split('\n').map((text) => JSON.parse(text)).find(({ kind }) => kind === 'registration');
      assert.equal(line.error, `${file} does not parse as JSON`);
    });
  }
});

describe('rollback restores the previous server copy and check reports its version (S114)', () => {
  it('changes nothing without --yes, then swaps and reports the rolled-back version', async () => {
    const box = sandbox();
    for (const [name, copyVersion] of [['server', version], ['server.previous', '9.9.9']]) {
      mkdirSync(join(box.dirs.data, name, '.claude-plugin'), { recursive: true });
      writeFileSync(join(box.dirs.data, name, '.claude-plugin', 'plugin.json'), JSON.stringify({ version: copyVersion }));
      writeFileSync(join(box.dirs.data, name, 'package.json'), '{}');
    }
    const before = treeDigest(box.dirs.data);
    assert.match((await box.run('rollback')).stdout, /Not rolled back/);
    assert.deepEqual(treeDigest(box.dirs.data), before);
    const back = await box.run('rollback', '--yes');
    assert.equal(back.status, 0, back.stderr);
    assert.match(back.stdout, /holds 9\.9\.9/);
    const check = await box.run('check');
    assert.match(check.stdout, new RegExp(`^WARN {2}server copy: .* holds 9\\.9\\.9, rolled back from ${version.replaceAll('.', '\\.')}`, 'm'));
  });
});

describe('init without --yes reports the server copy state status reads, and changes nothing', () => {
  const placeCopy = (box, copyVersion, dependencies = {}) => {
    mkdirSync(join(box.dirs.data, 'server', '.claude-plugin'), { recursive: true });
    writeFileSync(join(box.dirs.data, 'server', '.claude-plugin', 'plugin.json'), JSON.stringify({ version: copyVersion }));
    writeFileSync(join(box.dirs.data, 'server', 'package.json'), JSON.stringify({ dependencies }));
  };
  const cases = [
    { name: 'none', place: () => {}, verdict: /^INFO {2}server copy: none in /m, askYes: true },
    { name: 'current', place: (box) => placeCopy(box, version), verdict: /^PASS {2}server copy: .* holds /m, askYes: false },
    { name: 'other-version', place: (box) => placeCopy(box, '0.0.1'), verdict: /^FAIL {2}server copy: .* holds 0\.0\.1, the plugin is /m, askYes: true },
    { name: 'current', missing: true, place: (box) => placeCopy(box, version, { tedious: '1.0.0' }), verdict: /^FAIL {2}server copy: tedious not installed in /m, askYes: true },
  ];
  for (const { name, missing, place, verdict, askYes } of cases) {
    it(`says ${name}${missing ? ' with a dependency missing' : ''} and ${askYes ? 'names' : 'does not ask for'} --yes`, async () => {
      const box = sandbox();
      place(box);
      const before = [treeDigest(box.dirs.data), treeDigest(box.dirs.claude)];
      const init = await box.run('init');
      assert.equal(init.status, 0, init.stderr);
      assert.match(init.stdout, verdict);
      assert.doesNotMatch(init.stdout, /^Not installed: rerun with --yes/m);
      assert.equal(/rerun with --yes to install/i.test(init.stdout), askYes, init.stdout);
      const status = await box.run('status');
      const line = status.stdout.split('\n').map((text) => JSON.parse(text)).find(({ kind }) => kind === 'server-copy');
      assert.equal(line.state, name);
      assert.deepEqual([treeDigest(box.dirs.data), treeDigest(box.dirs.claude)], before);
      assert.equal(box.calls.resolveClaude + box.calls.registerServer.length, 0);
    });
  }
});

describe('an unresolved pending audit record fails check until resolve-pending closes it (S98 (6))', () => {
  it('lists it, appends exactly one resolution line, and leaves earlier lines byte-identical', async () => {
    const auditDir = freshDir('audit');
    const box = sandbox({ schemaVersion: 1, audit: { dir: auditDir }, environments: { alpha: environment() } });
    const home = join(auditDir, 'sql-server');
    mkdirSync(home, { mode: 0o700 });
    const seeded = join(home, 'audit-2026-12-02-1-1-0000abcd.jsonl');
    const pending = { type: 'pending', id: 'p-1', time: '2026-12-02T00:00:00.000Z', pid: 1, environment: 'alpha', database: 'app' };
    writeFileSync(seeded, `${JSON.stringify(pending)}\n`);
    const seededHash = sha(seeded);
    const first = await box.run('check');
    assert.equal(first.status, 1);
    assert.match(first.stdout, /^FAIL {2}audit unresolved: alpha p-1 sent 2026-12-02T00:00:00\.000Z has no outcome/m);
    const resolved = await box.run('resolve-pending', 'p-1', '--outcome', 'not-committed', '--yes');
    assert.equal(resolved.status, 0, resolved.stderr);
    assert.equal(sha(seeded), seededHash);
    const added = readdirSync(home).filter((name) => join(home, name) !== seeded);
    assert.equal(added.length, 1);
    const lines = readFileSync(join(home, added[0]), 'utf8').trim().split('\n').map((line) => JSON.parse(line));
    assert.deepEqual(lines.map(({ type, pendingId, outcome }) => ({ type, pendingId, outcome })), [{ type: 'outcome', pendingId: 'p-1', outcome: 'not-committed' }]);
    const second = await box.run('check');
    assert.match(second.stdout, /^PASS {2}audit: no unresolved pending record/m);
    assert.equal(second.status, 0, second.stdout);
  });
});

describe('the deny-set rows (S107) and the Edit-deny INFO row (S142)', () => {
  const dir = freshDir('deny');
  const helperArg = join(dir, 'helper-arg.txt');
  writeFileSync(helperArg, '');
  const config = {
    schemaVersion: 1,
    audit: { dir: join(dir, 'audit') },
    environments: {
      alpha: {
        ...environment(),
        connection: { caFile: join(dir, 'ca.pem') },
        auth: { type: 'sql-login', user: { env: 'U' }, password: { command: [process.execPath, helperArg] } },
      },
    },
  };
  const paths = controllingPaths({ configFile: join(dir, 'sql.json'), claudeJson: join(dir, '.claude.json'), config });
  const posix = (path) => path.replaceAll('\\', '/').replace(/^([A-Za-z]):/, (_, d) => `/${d.toLowerCase()}`);

  it('lists the six path kinds', () => {
    assert.deepEqual(paths.map((p) => p.kind), ['config', '.claude.json', 'command argv[0]', 'command argument', 'connection.caFile', 'audit.dir and its contents']);
  });

  for (const { kind, path } of paths) {
    it(`passes ${kind} when an Edit deny rule covers it and warns when none does`, () => {
      const rule = `Edit(/${posix(path)})`;
      const covered = denySetRows({ paths: [{ kind, path }], scopes: [{ scope: 'user', settings: { permissions: { deny: [rule] } } }], configFile: join(dir, 'sql.json') });
      assert.match(covered[0].detail, new RegExp(`covered by ${rule.replace(/[()[\]\\.*+?^${}|]/g, '\\$&')} in user settings`));
      assert.equal(covered[0].status, 'PASS');
      const bare = denySetRows({ paths: [{ kind, path }], scopes: [], configFile: join(dir, 'sql.json') });
      assert.equal(bare[0].status, 'WARN');
      assert.ok(bare[0].detail.startsWith(path), bare[0].detail);
    });
  }

  it('covers a file under a ** directory rule, from the home or the project root, and never a bare relative pattern', () => {
    assert.equal(ruleCovers(`/${posix(dir)}/**`, join(dir, 'audit', 'x.jsonl'), {}), true);
    assert.equal(ruleCovers('~/cfg/*.json', join(dir, 'cfg', 'a.json'), { home: dir }), true);
    assert.equal(ruleCovers('/cfg/a.json', join(dir, 'cfg', 'a.json'), { root: dir }), true);
    assert.equal(ruleCovers('/cfg/a.json', join(dir, 'cfg', 'a.json'), { root: undefined }), false);
    assert.equal(ruleCovers('cfg/a.json', join(dir, 'cfg', 'a.json'), { root: dir }), false);
  });

  it('prints the sandbox row per platform, the claude mcp add row and the Edit-deny INFO row without checking it', () => {
    const rows = (platform, settings) => denySetRows({ paths: [], scopes: [{ scope: 'user', settings }], configFile: join(dir, 'sql.json'), platform });
    assert.match(rows('win32', {}).find((r) => r.item === 'sandbox').detail, /unavailable on native Windows/);
    assert.match(rows('linux', { sandbox: { enabled: true, allowUnsandboxedCommands: false } }).find((r) => r.item === 'sandbox').detail, /^on, unsandboxed retry off/);
    assert.match(rows('linux', {}).find((r) => r.item === 'sandbox').detail, /^off; recommended/);
    assert.equal(rows('linux', { permissions: { ask: ['Bash(claude mcp add*)'] } }).find((r) => r.item === 'deny-set claude mcp add').status, 'PASS');
    const wordOnly = rows('linux', { permissions: { ask: ['Bash(claude mcp add:*)'] } }).find((r) => r.item === 'deny-set claude mcp add');
    assert.equal(wordOnly.status, 'WARN');
    assert.match(wordOnly.detail, /^no deny or ask rule covers claude mcp add-json, claude mcp add-from-claude-desktop with any arguments/);
    assert.equal(rows('linux', {}).find((r) => r.item === 'deny-set claude mcp add').status, 'WARN');
    const info = rows('linux', {}).find((r) => r.item === 'edit-deny rule to keep');
    assert.equal(info.status, 'INFO');
    assert.match(info.detail, /does not check it/);
  });

  it('counts a Bash rule as covering a registering command only when it matches every argument list', () => {
    const add = 'claude mcp add';
    for (const rule of ['Bash', 'Bash(*)', 'Bash(claude:*)', 'Bash(claude mcp *)', 'Bash(claude mcp add:*)', 'Bash(claude mcp add*)']) assert.equal(coversCommand(rule, add), true, rule);
    for (const rule of ['Bash(claude mcp add)', 'Bash(claude mcp add foo:*)', 'Bash(claude mcp add-json:*)', 'Bash(claude mcp a:*)', 'Edit(claude mcp add*)']) assert.equal(coversCommand(rule, add), false, rule);
    assert.equal(coversCommand('Bash(claude mcp add:*)', 'claude mcp add-json'), false);
    assert.equal(coversCommand('Bash(claude mcp add*)', 'claude mcp add-json'), true);
  });

  it('notes when the covering rule sits in project or local settings, which the agent can edit', () => {
    const rows = denySetRows({ paths: [{ kind: 'config', path: join(dir, 'sql.json') }], scopes: [{ scope: 'project', root: dir, settings: { permissions: { deny: ['Edit(/sql.json)', 'Bash(claude mcp add*)'] } } }], configFile: join(dir, 'sql.json'), platform: 'linux' });
    assert.match(rows.find((r) => r.item === 'deny-set config').detail, /project settings live in the project, which the agent can edit$/);
    assert.match(rows.find((r) => r.item === 'deny-set claude mcp add').detail, /project settings live in the project, which the agent can edit/);
  });

  it('reads the user settings from CLAUDE_CONFIG_DIR, and check --strict fails on a WARN and passes with none', async () => {
    const box = sandbox();
    const strict = await box.run('check', '--strict');
    assert.equal(strict.status, 1);
    writeFileSync(join(box.dirs.claude, 'settings.json'), JSON.stringify({ permissions: { deny: ['Edit(//**)', 'Bash(claude mcp add*)'] } }));
    assert.equal(readSettings([{ scope: 'user', file: join(box.dirs.claude, 'settings.json') }])[0].settings.permissions.deny.length, 2);
    const clean = await box.run('check', '--strict');
    assert.doesNotMatch(clean.stdout, /^(WARN|FAIL) /m);
    assert.equal(clean.status, 0, clean.stdout);
  });
});

describe('no flag lets a non-interactive run widen what a running registration serves (S149)', () => {
  it('turns every widening config action into a hand-edit message, never an apply_config request, and prints, never runs, a wider registration', async () => {
    const box = sandbox();
    box.register();
    writeFileSync(`${box.configPath}.previous`, JSON.stringify({ schemaVersion: 1, environments: { alpha: environment(), gamma: environment('127.0.0.1') } }));
    const proposed = join(box.dirs.config, 'proposed.json');
    writeFileSync(proposed, JSON.stringify({ schemaVersion: 1, environments: { alpha: environment(), beta: environment('127.0.0.1') } }));
    const before = sha(box.configPath);
    const every = ['--yes', '--no-approval', '--name', 'sql-server'];
    for (const argv of [
      ['init', ...every, '--proposed', proposed],
      ['add-environment', 'beta', '--entry', JSON.stringify(environment('127.0.0.1')), ...every],
      ['edit-environment', 'alpha', '--entry', JSON.stringify({ ...environment(), databases: ['app', 'other'] }), ...every],
      ['apply', '--proposed', proposed, ...every],
      ['rollback', '--target', 'config', ...every],
    ]) {
      const result = await box.run(...argv);
      assert.equal(result.status, 0, `${argv[0]}: ${result.stderr}`);
      assert.equal(sha(box.configPath), before, `${argv[0]} wrote the config`);
      if (argv[0] === 'init') continue;
      assert.match(result.stdout, /^This change widens the config, so apply_config refuses it; edit .+ by hand, then restart the server \(an \/mcp reconnect\)\.$/m, argv[0]);
      assert.doesNotMatch(result.stdout, /expectedFingerprint/, `${argv[0]} printed an apply_config request apply_config refuses`);
    }
    assert.equal(box.calls.registerServer.length, 0);
    const added = await box.run('add-environment', 'beta', '--entry', JSON.stringify(environment('127.0.0.1')), '--yes');
    assert.match(added.stdout, /reaches further than the stored one: environment beta is added/);
    assert.match(added.stdout, /^bash: claude mcp add /m);
  });

  it('prints the wider registration an edit-environment needs once it turns on writes, and finds an unchanged one in place', async () => {
    const box = sandbox();
    box.register();
    const same = await box.run('edit-environment', 'alpha', '--entry', JSON.stringify({ ...environment(), databases: ['app', 'other'] }), '--yes');
    assert.equal(same.status, 0, same.stderr);
    assert.match(same.stdout, /^registration sql-server is already in place$/m);
    const writer = { type: 'sql-login', user: { env: 'SQL_WRITER_USER' }, password: { env: 'SQL_WRITER_PASSWORD' } };
    const edited = await box.run('edit-environment', 'alpha', '--entry', JSON.stringify({ ...environment(), expect: { serverName: 'ALPHA' }, write: { mode: 'approve', auth: writer } }), '--yes');
    assert.equal(edited.status, 0, edited.stderr);
    assert.match(edited.stdout, /reaches further than the stored one: /);
    assert.match(edited.stdout, /^bash: claude mcp add .*--write/m);
    assert.match(edited.stdout, /^bash: claude mcp add .*SQL_WRITER_PASSWORD/m);
    assert.equal(box.calls.registerServer.length, 0);
  });

  it('runs a registration that reaches no further only with --yes, passing no shadowing scope', async () => {
    const box = sandbox({ schemaVersion: 1, environments: { alpha: environment(), beta: environment('127.0.0.1') } });
    box.register(['alpha', 'beta']);
    const before = sha(box.configPath);
    const narrowed = await box.run('remove-environment', 'beta', '--yes', '--no-approval', '--name', 'sql-server');
    assert.equal(narrowed.status, 0, narrowed.stderr);
    assert.equal(sha(box.configPath), before);
    assert.match(narrowed.stdout, /"expectedFingerprint":"sha256:[0-9a-f]{64}"/);
    assert.equal(box.calls.registerServer.length, 1);
    assert.deepEqual(box.calls.registerServer[0].shadowing, []);
    assert.ok(!box.calls.registerServer[0].argv.includes('beta'));
  });

  it('finds a registration of any name, scope or project, and one naming the config through --config= or a directory link', async () => {
    const beta = ['add-environment', 'beta', '--entry', JSON.stringify(environment('127.0.0.1')), '--yes'];
    const withConfig = (entry, value) => ({ ...entry, args: entry.args.flatMap((arg, i, all) => (arg === '--config' ? [`--config=${value}`] : all[i - 1] === '--config' ? [] : [arg])) });
    const cases = {
      'another name at user scope': (box) => box.restore((entry) => ({ mcpServers: { 'sql-server-prod': entry } })),
      "another project's local scope": (box) => box.restore((entry) => ({ projects: { [join(box.dirs.project, '..', 'elsewhere')]: { mcpServers: { reports: entry } } } })),
      'the project .mcp.json': (box) =>
        box.restore((entry) => {
          writeFileSync(join(box.dirs.project, '.mcp.json'), JSON.stringify({ mcpServers: { shared: entry } }));
          return {};
        }),
      '--config=<path>': (box) => box.restore((entry) => ({ mcpServers: { 'sql-server': withConfig(entry, box.configPath) } })),
      'a second --config, which the server keeps over the first': (box) =>
        box.restore((entry) => ({ mcpServers: { 'sql-server': { ...entry, args: [entry.args[0], '--config', join(box.dirs.project, 'other.json'), ...entry.args.slice(1)] } } })),
      'a relative --config, which setup cannot resolve as the server would': (box) =>
        box.restore((entry) => ({ mcpServers: { 'sql-server': withConfig(entry, 'sql-server.json') } })),
      'a directory link to the config directory': (box) => {
        const alias = join(box.dirs.project, '..', 'config-link');
        symlinkSync(box.dirs.config, alias, 'junction');
        box.restore((entry) => ({ mcpServers: { 'sql-server': withConfig(entry, join(alias, 'sql-server.json')) } }));
      },
    };
    for (const [label, store] of Object.entries(cases)) {
      const box = sandbox();
      store(box);
      const before = sha(box.configPath);
      const result = await box.run(...beta);
      assert.equal(result.status, 0, `${label}: ${result.stderr}`);
      assert.equal(sha(box.configPath), before, `${label}: setup wrote the config`);
      assert.match(result.stdout, /^A registration names this config \(.+\), so setup writes nothing/m, label);
      assert.match(result.stdout, /^This change widens the config, so apply_config refuses it; edit .+ by hand/m, label);
    }
  });

  it('refuses init and config rollback over a missing config that a registration names', async () => {
    const box = sandbox();
    box.register();
    const proposed = join(box.dirs.config, 'proposed.json');
    writeFileSync(proposed, JSON.stringify({ schemaVersion: 1, environments: { alpha: environment(), beta: environment('127.0.0.1') } }));
    cpSync(proposed, `${box.configPath}.previous`);
    rmSync(box.configPath);
    for (const argv of [['init', '--proposed', proposed, '--yes'], ['rollback', '--target', 'config', '--yes']]) {
      const result = await box.run(...argv);
      assert.equal(result.status, 1, argv[0]);
      assert.match(result.stderr, /^sql-server \(user scope in .+\) names .+, which does not exist; setup writes nothing/, argv[0]);
      assert.equal(existsSync(box.configPath), false, argv[0]);
    }
  });

  it('writes a config no registration names only with --yes, keeping the replaced text', async () => {
    const box = sandbox();
    const entry = JSON.stringify(environment('127.0.0.1'));
    const before = readFileSync(box.configPath);
    assert.match((await box.run('add-environment', 'beta', '--entry', entry)).stdout, /Not written/);
    assert.deepEqual(readFileSync(box.configPath), before);
    const written = await box.run('add-environment', 'beta', '--entry', entry, '--yes');
    assert.match(written.stdout, /^written: /m);
    assert.deepEqual(readFileSync(`${box.configPath}.previous`), before);
    assert.ok(Object.hasOwn(JSON.parse(readFileSync(box.configPath, 'utf8')).environments, 'beta'));
  });

  it('refuses to write a config with a literal password, naming no value', async () => {
    const box = sandbox();
    const entry = JSON.stringify({ ...environment(), auth: { type: 'sql-login', user: { env: 'U' }, password: 'not-a-real-secret' } });
    const result = await box.run('add-environment', 'beta', '--entry', entry, '--yes');
    assert.equal(result.status, 1);
    assert.ok(!`${result.stdout}${result.stderr}`.includes('not-a-real-secret'));
  });
});

/** The server's verdict on a config: whether describe_environments answers without an error. */
async function serverVerdict(configPath, environmentName, { cwd, env }) {
  const child = spawn(process.execPath, [join(PLUGIN_ROOT, 'src', 'launch.mjs'), '--config', configPath, '--environment', environmentName], { cwd, env, stdio: ['pipe', 'pipe', 'ignore'] });
  const answer = new Promise((resolve) => {
    createInterface({ input: child.stdout }).on('line', (line) => {
      const message = JSON.parse(line);
      if (message.id === 2) resolve(message);
    });
  });
  child.stdin.write(`${JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'initialize', params: { protocolVersion: '2025-11-25', capabilities: {}, clientInfo: { name: 't', version: '0' } } })}\n`);
  child.stdin.write(`${JSON.stringify({ jsonrpc: '2.0', id: 2, method: 'tools/call', params: { name: 'describe_environments', arguments: {} } })}\n`);
  const message = await answer;
  child.stdin.end();
  child.kill();
  return { accepted: !Object.is(message.result?.isError, true), text: JSON.stringify(message.result ?? message.error) };
}

describe('offline check rows for remote filtered-admin and write environments', () => {
  it('warns, never fails, a remote filtered-admin environment, and shows write.mode and expect for a write environment', async () => {
    const writer = { type: 'sql-login', user: { env: 'W_USER' }, password: { env: 'W_PASSWORD' } };
    const box = sandbox({
      schemaVersion: 1,
      audit: { dir: freshDir('remote-audit') },
      environments: {
        remote: { server: 'remote-db.example.test', databases: ['app'], auth: READER, readMode: 'filtered-admin' },
        writing: { ...environment(), local: true, expect: { serverName: 'lab' }, write: { auth: writer, mode: 'approve' } },
      },
    });
    const check = await box.run('check');
    assert.match(check.stdout, /^WARN {2}environment remote: filtered-admin on a remote server/m);
    assert.doesNotMatch(check.stdout, /^FAIL {2}environment remote/m);
    assert.match(check.stdout, /^INFO {2}write writing: write\.mode approve, scripts\.mode off, expect serverName lab/m);
    assert.match(check.stdout, /^INFO {2}secrets writing write: user: env W_USER/m);
  });
});

describe('check and status name each allowedProjectRoots entry that does not resolve', () => {
  it('check warns with the position and path; status gives the position and count, never the path', async () => {
    const present = freshDir('fence-present');
    const missing = join(freshDir('fence-parent'), 'not-yet');
    const box = sandbox({
      schemaVersion: 1,
      allowedProjectRoots: [present],
      environments: { alpha: { ...environment(), allowedProjectRoots: [present, missing] }, beta: environment() },
    });
    const check = await box.run('check');
    const warnings = check.stdout.split('\n').filter((line) => line.includes('allowedProjectRoots'));
    assert.deepEqual(warnings, [`WARN  allowedProjectRoots alpha: root 2, ${missing}, does not resolve now; the server compares it by its text until it does`]);
    const status = await box.run('status');
    const fences = status.stdout.split('\n').map((text) => JSON.parse(text)).filter(({ kind }) => kind === 'project-fence');
    assert.deepEqual(fences, [
      { kind: 'project-fence', environment: 'alpha', roots: 2, unresolved: [2] },
      { kind: 'project-fence', environment: 'beta', roots: 1, unresolved: [] },
    ]);
    assert.doesNotMatch(status.stdout, /not-yet/);
  });
});

describe('setup and the server reach the same verdict on a config (S130)', () => {
  const fixtures = readdirSync(join(PLUGIN_ROOT, 'test', 'fixtures')).filter((name) => name.endsWith('.json') && name !== 'tools-list.json');
  const verdicts = [];
  after(() => {
    assert.ok(verdicts.includes(true) && verdicts.includes(false), `the fixtures need one accepted and one refused config: ${verdicts}`);
  });
  for (const name of fixtures) {
    it(`agrees on ${name}`, async () => {
      const text = readFileSync(join(PLUGIN_ROOT, 'test', 'fixtures', name), 'utf8');
      const box = sandbox();
      writeFileSync(box.configPath, text);
      let first = 'alpha';
      try {
        first = Object.keys(JSON.parse(text).environments ?? {})[0] ?? 'alpha';
      } catch {}
      const check = await box.run('check', '--environment', first);
      const setupAccepts = /^PASS {2}config: /m.test(check.stdout) && !new RegExp(`^FAIL {2}environment ${first}:`, 'm').test(check.stdout);
      const server = await serverVerdict(box.configPath, first, { cwd: box.dirs.project, env: box.env });
      assert.equal(setupAccepts, server.accepted, `${check.stdout}\n${server.text}`);
      verdicts.push(setupAccepts);
    });
  }

  for (const projectSet of [true, false]) {
    it(`agrees on a config inside the project with CLAUDE_PROJECT_DIR ${projectSet ? 'set' : 'unset'}`, async () => {
      const box = sandbox();
      const inside = join(box.dirs.project, 'sql-server.json');
      cpSync(box.configPath, inside);
      const elsewhere = freshDir('cwd');
      const env = projectSet ? { ...box.env, CLAUDE_PROJECT_DIR: box.dirs.project } : box.env;
      const cli = spawnSync(process.execPath, [CHECK_SETUP, 'check', '--config', inside], { cwd: elsewhere, env, encoding: 'utf8' });
      const setupAccepts = /^PASS {2}config: /m.test(cli.stdout);
      const server = await serverVerdict(inside, 'alpha', { cwd: elsewhere, env });
      assert.equal(setupAccepts, !projectSet, cli.stdout + cli.stderr);
      assert.equal(server.accepted, setupAccepts, server.text);
      if (projectSet) assert.match(server.text, /inside the project directory/);
    });
  }

  it('reports the server loader refusal word for word, a semantic rule included', async () => {
    const box = sandbox({ schemaVersion: 1, environments: { alpha: { ...environment(), readMode: 'impersonated-reader' } } });
    let refusal;
    try {
      loadConfig(box.configPath, { projectDir: box.dirs.project });
    } catch (error) {
      refusal = error.message;
    }
    assert.match(refusal ?? '', /impersonated-reader requires the reader user/);
    const check = await box.run('check');
    assert.ok(check.stdout.includes(`\nFAIL  config: ${refusal}\n`), check.stdout);
  });

  it('retires install-server.mjs', () => {
    assert.equal(existsSync(join(PLUGIN_ROOT, 'skills', 'setup', 'scripts', 'install-server.mjs')), false);
  });
});
