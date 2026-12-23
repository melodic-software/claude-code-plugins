import assert from 'node:assert/strict';
import { copyFileSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, renameSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';
import { RELOAD_STATE_FILE, createFileConfigSource, loadConfig, writeReloadState } from '#src/adapters/config/file.mjs';
import { ConfigError } from '#src/kernel/config/model.mjs';
import { compileSchema } from '#src/kernel/config/schema-validate.mjs';

const fixture = (name) => fileURLToPath(new URL(`../../fixtures/${name}`, import.meta.url));
const projectDir = mkdtempSync(join(tmpdir(), 'sql-server-project-'));
after(() => rmSync(projectDir, { recursive: true, force: true }));

const load = (name) => loadConfig(fixture(name), { projectDir });
function refuses(name, message) {
  assert.throws(() => load(name), (e) => e instanceof ConfigError && message.test(e.message));
}

describe('loadConfig accepts', () => {
  it('a sql-login environment whose credentials are named by environment variable', () => {
    const config = load('valid-sql-login.json');
    assert.deepEqual(config.environments.local.auth.password, { env: 'SQL_READER_PASSWORD' });
  });

  it('an entra-default environment with limit overrides', () => {
    assert.equal(load('valid-entra.json').environments['shared-dev'].limits.rowCap, 200);
  });

  it('a write block naming a separate write principal by reference', () => {
    assert.deepEqual(load('valid-write.json').environments.local.write.auth.password, { env: 'SQL_WRITER_PASSWORD' });
  });
});

describe('loadConfig refuses', () => {
  it('a literal password in place of an environment variable reference', () => {
    refuses('literal-password.json', /literal password/);
  });

  it('a password key=value pair inside any value', () => {
    refuses('literal-password-pair.json', /literal password/);
  });

  it('a literal connection string as a value', () => {
    refuses('literal-connection-string.json', /literal connection string/);
  });

  it('a connection string property', () => {
    refuses('connection-string-property.json', /literal connection string/);
  });

  it('an unknown schemaVersion, naming only the supported one', () => {
    refuses('unknown-schema-version.json', /^unsupported schemaVersion; this plugin reads schemaVersion 1$/);
  });

  it('an unknown property', () => {
    refuses('unknown-property.json', /\/environments\/local\/readOnly: unknown property/);
  });

  it('a --config path inside the project directory', () => {
    const nested = join(projectDir, 'config');
    mkdirSync(nested, { recursive: true });
    const inside = join(nested, 'sql-server.json');
    copyFileSync(fixture('valid-sql-login.json'), inside);
    assert.throws(
      () => loadConfig(inside, { projectDir }),
      (e) => e instanceof ConfigError && /inside the project directory/.test(e.message),
    );
  });

  it('a config file source re-resolves its real path on every read and replace: a link repointed into the project is refused', () => {
    const outside = mkdtempSync(join(tmpdir(), 'sql-server-config-link-'));
    after(() => rmSync(outside, { recursive: true, force: true }));
    const real = join(outside, 'real');
    mkdirSync(real);
    copyFileSync(fixture('valid-sql-login.json'), join(real, 'sql-server.json'));
    const planted = join(projectDir, 'planted');
    mkdirSync(planted);
    copyFileSync(fixture('valid-write.json'), join(planted, 'sql-server.json'));
    const link = join(outside, 'link');
    symlinkSync(real, link, 'junction');
    const source = createFileConfigSource(join(link, 'sql-server.json'), { projectDir });
    assert.deepEqual(source.read(), readFileSync(join(real, 'sql-server.json')));
    symlinkSync(planted, join(outside, 'next'), 'junction');
    renameSync(link, join(outside, 'old'));
    renameSync(join(outside, 'next'), link);
    const inside = (e) => e instanceof ConfigError && /inside the project directory/.test(e.message);
    assert.throws(() => source.read(), inside);
    assert.throws(() => source.replace(Buffer.from('{}')), inside);
    assert.deepEqual(readFileSync(join(planted, 'sql-server.json')), readFileSync(fixture('valid-write.json')), 'replace wrote nothing');
  });

  it('a --config path that is the project directory itself', () => {
    assert.throws(() => loadConfig(projectDir, { projectDir }), /inside the project directory/);
  });

  it('a missing --config', () => {
    assert.throws(() => loadConfig('', { projectDir }), /--config <path> is required/);
  });

  it('malformed JSON, without quoting the file text', () => {
    const outside = mkdtempSync(join(tmpdir(), 'sql-server-config-'));
    try {
      const file = join(outside, 'broken.json');
      writeFileSync(file, '{ "auth": { "pwd": not-a-real-secret } }');
      assert.throws(
        () => loadConfig(file, { projectDir }),
        (e) => e instanceof ConfigError && /not valid JSON/.test(e.message) && !e.message.includes('not-a-real-secret'),
      );
    } finally {
      rmSync(outside, { recursive: true, force: true });
    }
  });
});

describe('createFileConfigSource watch', () => {
  it('reports a change and stops watching when the config directory is deleted', async () => {
    const root = mkdtempSync(join(tmpdir(), 'sql-server-watch-'));
    const dir = join(root, 'config');
    mkdirSync(dir);
    const configPath = join(dir, 'config.json');
    writeFileSync(configPath, '{}');
    let changes = 0;
    const stop = createFileConfigSource(configPath, { projectDir }).watch(() => {
      changes += 1;
    });
    try {
      rmSync(dir, { recursive: true, force: true });
      await new Promise((done) => setTimeout(done, 500));
      const before = process.cpuUsage();
      await new Promise((done) => setTimeout(done, 1_000));
      const used = process.cpuUsage(before);
      assert.ok(changes >= 1, 'the deletion is reported as a change');
      assert.ok((used.user + used.system) / 1e6 < 0.25, `idle after the delete, used ${(used.user + used.system) / 1e6} s of CPU in 1 s`);
    } finally {
      stop();
      rmSync(root, { recursive: true, force: true });
    }
  });

  it('keeps watching through an atomic save while the directory stays', async () => {
    const dir = mkdtempSync(join(tmpdir(), 'sql-server-watch-save-'));
    const configPath = join(dir, 'config.json');
    writeFileSync(configPath, '{}');
    let changes = 0;
    const stop = createFileConfigSource(configPath, { projectDir }).watch(() => {
      changes += 1;
    });
    const save = (text) => {
      const temp = join(dir, '.config.json.tmp');
      writeFileSync(temp, text);
      renameSync(temp, configPath);
    };
    const settle = () => new Promise((done) => setTimeout(done, 400));
    try {
      save('{"a":1}');
      await settle();
      const afterFirst = changes;
      save('{"a":2}');
      await settle();
      assert.ok(afterFirst >= 1, 'the watcher reports the first save before the 2 s poll runs');
      assert.ok(changes > afterFirst, 'the watcher is still open for the second save');
    } finally {
      stop();
      rmSync(dir, { recursive: true, force: true });
    }
  });
});

describe('writeReloadState', () => {
  it('leaves only the target when the rename over it fails', () => {
    const dir = mkdtempSync(join(tmpdir(), 'sql-server-reload-'));
    after(() => rmSync(dir, { recursive: true, force: true }));
    mkdirSync(join(dir, RELOAD_STATE_FILE));
    assert.throws(() => writeReloadState(dir, { pending: [], since: '2026-01-01T00:00:00.000Z' }));
    assert.deepEqual(readdirSync(dir), [RELOAD_STATE_FILE]);
  });
});

describe('compileSchema', () => {
  it('refuses a keyword it does not implement', () => {
    assert.throws(() => compileSchema({ type: 'object', if: { type: 'object' } }), /keyword if/);
  });

  it('does not treat inherited object members as declared properties', () => {
    const validate = compileSchema({ type: 'object', additionalProperties: false, properties: {} });
    assert.deepEqual(validate(JSON.parse('{"constructor": 1}')), ['/constructor: unknown property']);
  });
});

describe('a schema error names the fix', () => {
  const validate = compileSchema(JSON.parse(readFileSync(new URL(import.meta.resolve('#schemas/config.v1.schema.json')), 'utf8')));
  const environment = { server: 'localhost', databases: ['app'], auth: { type: 'entra-default' } };
  const config = (top, fields = {}) => ({ schemaVersion: 1, ...top, environments: { alpha: { ...environment, ...fields } } });

  it('a per-environment limit under the top-level limits block names where it belongs', () => {
    assert.deepEqual(validate(config({ limits: { rowCap: 100 } })), [
      '/limits/rowCap: unknown property; it belongs under defaults, defaults.limits or environments.<name>.limits',
    ]);
  });

  it('a key placed in the wrong block names the top level when that is its place', () => {
    assert.deepEqual(validate(config({}, { stats: { dir: '/var/log' } })), ['/environments/alpha/stats: unknown property; it belongs at the top level']);
  });

  it('a misspelled key names the closest property of its block', () => {
    assert.deepEqual(validate(config({}, { acceptedClient: ['claude-code'] })), ['/environments/alpha/acceptedClient: unknown property; did you mean acceptedClients?']);
  });

  it('an invalid enum value names the closest allowed value', () => {
    assert.deepEqual(validate(config({}, { scripts: { mode: 'on' } })), ['/environments/alpha/scripts/mode: must be one of "off", "approve"; the closest is "off"']);
  });

  it('an enum value close to no allowed value names none', () => {
    assert.deepEqual(validate(config({}, { scripts: { mode: 'sometimes-maybe' } })), ['/environments/alpha/scripts/mode: must be one of "off", "approve"']);
  });
});
