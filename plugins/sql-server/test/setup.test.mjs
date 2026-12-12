// test-scope: plugins/sql-server/.claude-plugin/plugin.json plugins/sql-server/README.md plugins/sql-server/package-lock.json
// test-scope: plugins/sql-server/skills/** plugins/sql-server/src/**
// test-scope: plugins/sql-server/* # the installed-copy test copies the whole plugin root (copySet lists its '' target)
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';
import { loadSkillCatalog } from '../src/features/skills/catalog.mjs';

const pluginFile = (path) => fileURLToPath(new URL(`../${path}`, import.meta.url));
const SCRIPT = pluginFile('skills/setup/scripts/check-setup.mjs');
const { version } = JSON.parse(readFileSync(pluginFile('.claude-plugin/plugin.json'), 'utf8'));

const projectDir = mkdtempSync(join(tmpdir(), 'sql-server-setup-project-'));
const outside = mkdtempSync(join(tmpdir(), 'sql-server-setup-config-'));
const claudeDir = mkdtempSync(join(tmpdir(), 'sql-server-setup-claude-'));
after(() => {
  rmSync(projectDir, { recursive: true, force: true });
  rmSync(outside, { recursive: true, force: true });
  rmSync(claudeDir, { recursive: true, force: true });
});

const writeConfig = (name, text) => {
  const file = join(outside, name);
  writeFileSync(file, text);
  return file;
};
const setup = (...args) =>
  spawnSync(process.execPath, [SCRIPT, ...args], {
    cwd: projectDir,
    encoding: 'utf8',
    env: { PATH: process.env.PATH, SystemRoot: process.env.SystemRoot, CLAUDE_CONFIG_DIR: claudeDir, SQL_READER_USER: 'reader' },
  });
const check = (...args) => setup('check', ...args);

const DOCS = ['README.md', 'reference/azure-sql-database.md'];
const examples = DOCS.flatMap((doc) =>
  [...readFileSync(pluginFile(doc), 'utf8').matchAll(/```json\n([\s\S]*?)```/g)]
    .map((match) => match[1])
    .filter((text) => text.includes('"schemaVersion"'))
    .map((text, i) => ({ doc, i, text })),
);

describe('check-setup.mjs', () => {
  it('finds a config example in each doc', () => {
    assert.deepEqual([...new Set(examples.map((e) => e.doc))], DOCS);
  });

  for (const { doc, i, text } of examples) {
    it(`passes the config example ${i + 1} in ${doc}`, () => {
      const result = check('--config', writeConfig(`example-${i}-${doc.replaceAll('/', '-')}`, text));
      assert.equal(result.status, 0, result.stdout + result.stderr);
      assert.match(result.stdout, /^PASS {2}config: /m);
      assert.match(result.stdout, /^PASS {2}environment /m);
    });
  }

  it('fails a config with a literal password, without printing it', () => {
    const fixture = readFileSync(pluginFile('test/fixtures/literal-password.json'), 'utf8');
    const result = check('--config', writeConfig('literal-password.json', fixture));
    assert.equal(result.status, 1);
    assert.match(result.stdout, /^FAIL {2}config: .*literal password/m);
    assert.ok(!result.stdout.includes('not-a-real-secret'));
  });

  it('fails a misplaced limit, naming where it belongs', () => {
    const config = { schemaVersion: 1, limits: { rowCap: 100 }, environments: { alpha: { server: 'localhost', databases: ['app'], auth: { type: 'entra-default' } } } };
    const result = check('--config', writeConfig('misplaced-limit.json', JSON.stringify(config)));
    assert.equal(result.status, 1);
    assert.match(result.stdout, /^\/limits\/rowCap: unknown property; it belongs under defaults, defaults\.limits or environments\.<name>\.limits$/m);
  });

  it('fails an environment the config does not name', () => {
    const file = writeConfig('valid.json', examples[0].text);
    const result = check('--config', file, '--environment', 'missing');
    assert.equal(result.status, 1);
    assert.match(result.stdout, /^FAIL {2}environment missing: /m);
  });

  it('names each credential by kind and variable, never by value', () => {
    const fixture = readFileSync(pluginFile('test/fixtures/valid-sql-login.json'), 'utf8');
    const result = check('--config', writeConfig('sql-login.json', fixture));
    assert.equal(result.status, 0, result.stdout + result.stderr);
    assert.match(result.stdout, /^INFO {2}secrets local read: user: env SQL_READER_USER, set in this shell/m);
    assert.match(result.stdout, /^INFO {2}secrets local read: password: env SQL_READER_PASSWORD, not set in this shell/m);
    assert.ok(!/\breader\b/.test(result.stdout.replaceAll('read:', '').replaceAll('READER', '')), 'a variable value reached the output');
  });

  it('describes a command credential by program and argument count', () => {
    const config = {
      schemaVersion: 1,
      environments: {
        alpha: {
          server: 'localhost',
          databases: ['app'],
          auth: { type: 'sql-login', user: { env: 'SQL_READER_USER' }, password: { command: ['/opt/helper/fetch', 'alpha', 'pw'], cacheLastKnownGood: true } },
        },
      },
    };
    const result = check('--config', writeConfig('command-secret.json', JSON.stringify(config)));
    assert.equal(result.status, 0, result.stdout + result.stderr);
    assert.match(result.stdout, /^INFO {2}secrets alpha read: password: command \/opt\/helper\/fetch with 2 argument\(s\), last-known-good cache requested \(on only when the server has a data dir\)$/m);
  });

  it('offers a registration from init that forwards only the names a command ref lists, and spawns nothing', () => {
    const helper = { command: ['/opt/helper/fetch', 'alpha'], allowedEnv: ['FETCH_TOKEN'] };
    const config = {
      schemaVersion: 1,
      environments: { alpha: { server: 'localhost', databases: ['app'], auth: { type: 'sql-login', user: { env: 'SQL_READER_USER' }, password: helper } } },
    };
    const dataDir = mkdtempSync(join(tmpdir(), 'sql-server-setup-data-'));
    try {
      const result = setup('init', '--config', writeConfig('command-ref.json', JSON.stringify(config)), '--data-dir', dataDir);
      assert.equal(result.status, 0, result.stdout + result.stderr);
      const command = /^bash: (claude mcp add .*)$/m.exec(result.stdout)?.[1];
      assert.ok(command, result.stdout);
      assert.match(result.stdout, /^powershell: claude mcp add /m);
      assert.deepEqual([...command.matchAll(/--env '?([A-Z_]+)=/g)].map((match) => match[1]), ['SQL_READER_USER', 'FETCH_TOKEN']);
      assert.ok(command.includes(' sql-server -- '), command);
      assert.ok(command.includes('--data-dir'), command);
      assert.equal(existsSync(join(dataDir, 'server')), false);
    } finally {
      rmSync(dataDir, { recursive: true, force: true });
    }
  });

  it('fails a server copy of another version, and one missing its dependencies', () => {
    const dataDir = mkdtempSync(join(tmpdir(), 'sql-server-setup-data-'));
    const manifest = join(dataDir, 'server', '.claude-plugin');
    mkdirSync(manifest, { recursive: true });
    writeFileSync(join(dataDir, 'server', 'package.json'), JSON.stringify({ dependencies: { tedious: '1', '@azure/identity': '1' } }));
    const file = writeConfig('copy.json', examples[0].text);
    try {
      writeFileSync(join(manifest, 'plugin.json'), JSON.stringify({ version: '0.0.1' }));
      let result = check('--config', file, '--data-dir', dataDir);
      assert.equal(result.status, 1);
      assert.match(result.stdout, /^FAIL {2}server copy: .* holds 0\.0\.1, the plugin is /m);

      writeFileSync(join(manifest, 'plugin.json'), JSON.stringify({ version }));
      result = check('--config', file, '--data-dir', dataDir);
      assert.equal(result.status, 1);
      assert.match(result.stdout, /^FAIL {2}server copy: tedious, @azure\/identity not installed/m);
    } finally {
      rmSync(dataDir, { recursive: true, force: true });
    }
  });

  it('refuses a missing action or --config, or an empty --data-dir, as a usage error', () => {
    assert.equal(setup().status, 2);
    assert.equal(check().status, 2);
    assert.equal(check('--config', writeConfig('usage.json', examples[0].text), '--data-dir', '').status, 2);
  });
});

describe('check-setup.mjs check --effective', () => {
  const config = {
    schemaVersion: 1,
    defaults: { limits: { rowCap: 250, requestTimeoutMs: 20_000 }, connection: { trustServerCertificate: true, caFile: '/etc/ssl/ca-from-defaults.pem' }, read: { validate: false } },
    environments: {
      inherits: { server: 'localhost', local: true, expect: { serverName: 'DEVBOX2' }, databases: ['app', 'app_*'], auth: { type: 'sql-login', user: { env: 'SQL_READER_USER' }, password: { env: 'SQL_READER_PASSWORD' } } },
      overrides: {
        server: 'localhost',
        local: true,
        expect: { serverName: 'DEVBOX' },
        port: 14330,
        databases: ['app'],
        limits: { rowCap: 5000 },
        connection: { trustServerCertificate: false },
        acceptedClients: ['client-a'],
        audit: { keepText: true },
        auth: { type: 'sql-login', user: { env: 'SQL_READER_USER' }, password: { env: 'SQL_READER_PASSWORD' } },
        write: { mode: 'approve', maxRows: 40, auth: { type: 'sql-login', user: { env: 'SQL_WRITER_USER' }, password: { command: ['/opt/helper/fetch', 'argument-that-must-not-print'] } } },
        scripts: { mode: 'approve', maxBytes: 1000, limits: { totalMs: 9000 } },
      },
    },
  };
  const effective = () => {
    const result = check('--config', writeConfig('effective.json', JSON.stringify(config)), '--effective');
    const lines = Object.fromEntries(
      [...result.stdout.matchAll(/^EFFECTIVE {2}(\S+): (.*)$/gm)].map((match) => [match[1], JSON.parse(match[2])]),
    );
    return { result, lines };
  };

  it('prints one JSON line per environment after the usual rows', () => {
    const { result, lines } = effective();
    assert.equal(result.status, 0, result.stdout + result.stderr);
    assert.deepEqual(Object.keys(lines), ['inherits', 'overrides']);
    assert.ok(result.stdout.indexOf('EFFECTIVE') > result.stdout.indexOf('PASS  config:'));
  });

  it('shows a value from defaults merged into an environment that sets none', () => {
    const { inherits } = effective().lines;
    assert.equal(inherits.limits.rowCap, 250);
    assert.equal(inherits.limits.requestTimeoutMs, 20_000);
    assert.equal(inherits.connection.trustServerCertificate, true);
    assert.equal(inherits.connection.caFile, true);
    assert.equal(inherits.read.validate, false);
    assert.deepEqual(inherits.databases, ['app', 'app_*']);
    assert.equal(inherits.defaultDatabase, 'app');
    assert.equal(inherits.limits.maxResultChars, 50_000);
  });

  it('shows the environment value where it sets one defaults also set', () => {
    const { overrides } = effective().lines;
    assert.equal(overrides.limits.rowCap, 5000);
    assert.equal(overrides.limits.requestTimeoutMs, 20_000);
    assert.equal(overrides.connection.trustServerCertificate, false);
    assert.deepEqual(overrides.write, {
      enabled: true,
      mode: 'approve',
      maxRows: 40,
      limits: { requestTimeoutMs: 20_000, lockTimeoutMs: 5000, wallClockMs: 35_000 },
      confirmAbove: null,
      previewTokenLifetimeMs: null,
    });
    assert.deepEqual(overrides.scripts, { mode: 'approve', maxBytes: 1000, limits: { batchTimeoutMs: 15_000, totalMs: 9000, lockTimeoutMs: 3000 } });
    assert.deepEqual(overrides.acceptedClients, ['client-a']);
    assert.deepEqual(overrides.audit, { keepText: true, scriptsKeepText: null });
    assert.equal(overrides.port, 14_330);
  });

  it('prints no secret value, helper argument or file path', () => {
    const { result } = effective();
    for (const leaked of ['argument-that-must-not-print', '/opt/helper/fetch', 'SQL_WRITER_USER', 'SQL_READER_PASSWORD', '/etc/ssl/ca-from-defaults.pem']) {
      assert.ok(!result.stdout.split('\n').filter((line) => line.startsWith('EFFECTIVE')).join('\n').includes(leaked), `${leaked} reached an EFFECTIVE line`);
    }
  });

  it('prints no EFFECTIVE line without the flag', () => {
    assert.ok(!check('--config', writeConfig('plain.json', JSON.stringify(config))).stdout.includes('EFFECTIVE'));
  });
});

describe('the installed copy', () => {
  it('stages the skills tree, so the installed copy serves the same skills as the plugin', async () => {
    const { install } = await import('../skills/setup/scripts/install.mjs');
    const dataDir = mkdtempSync(join(tmpdir(), 'sql-server-setup-data-'));
    try {
      const stub = (dir) => {
        for (const name of Object.keys(JSON.parse(readFileSync(join(dir, 'package.json'), 'utf8')).dependencies)) {
          mkdirSync(join(dir, 'node_modules', ...name.split('/')), { recursive: true });
          writeFileSync(join(dir, 'node_modules', ...name.split('/'), 'package.json'), '{}');
        }
        return { ok: true };
      };
      assert.equal(install({ dataDir, installer: stub }).ok, true);
      const live = join(dataDir, 'server');
      assert.equal(existsSync(join(live, 'skills', 'setup', 'SKILL.md')), true);
      const uris = (root) => loadSkillCatalog(root).resources.map((resource) => resource.uri);
      assert.deepEqual(uris(join(live, 'skills')), uris(pluginFile('skills')));
    } finally {
      rmSync(dataDir, { recursive: true, force: true });
    }
  });
});
