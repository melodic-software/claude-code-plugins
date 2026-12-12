// test-scope: plugins/sql-server/.claude-plugin/plugin.json
// test-scope: plugins/sql-server/skills/**
import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { PassThrough } from 'node:stream';
import { after, describe, it } from 'node:test';
import { loadConfig } from '../../../src/adapters/config/file.mjs';
import { ConfigError, createConfigParser } from '../../../src/kernel/config/model.mjs';
import { main } from '../../../src/main.mjs';

const SENTINEL = 'Zq9sentinel9qZ';
const NUMBER = 987_654_321_987;
const schema = JSON.parse(readFileSync(new URL('../../../schemas/config.v1.schema.json', import.meta.url), 'utf8'));
const parse = createConfigParser(schema);

const projectDir = mkdtempSync(join(tmpdir(), 'sql-server-project-'));
const configDir = mkdtempSync(join(tmpdir(), 'sql-server-config-'));
after(() => {
  rmSync(projectDir, { recursive: true, force: true });
  rmSync(configDir, { recursive: true, force: true });
});

const READER = { type: 'sql-login', user: { env: 'R_USER' }, password: { env: 'R_PASSWORD' } };
const WRITER = { type: 'sql-login', user: { env: 'W_USER' }, password: { env: 'W_PASSWORD' } };
const environment = (fields) => ({ server: 'localhost', databases: ['app'], auth: READER, ...fields });
const withAlpha = (fields, top = {}) => ({ schemaVersion: 1, ...top, environments: { alpha: environment(fields) } });

const INVALID = {
  schemaVersion: { schemaVersion: SENTINEL, environments: { alpha: environment({}) } },
  'numeric schemaVersion': { schemaVersion: NUMBER, environments: { alpha: environment({}) } },
  $schema: withAlpha({}, { $schema: NUMBER }),
  server: withAlpha({ server: `${SENTINEL} host` }),
  'server holding a password pair': withAlpha({ server: `x;Password=${SENTINEL}` }),
  'server holding a connection string': withAlpha({ server: `Server=${SENTINEL}` }),
  port: withAlpha({ port: SENTINEL }),
  'port out of range': withAlpha({ port: NUMBER }),
  'databases item': withAlpha({ databases: [`${SENTINEL};`] }),
  defaultDatabase: withAlpha({ defaultDatabase: SENTINEL }),
  readMode: withAlpha({ readMode: SENTINEL }),
  local: withAlpha({ local: SENTINEL }),
  'read.validate': withAlpha({ read: { validate: SENTINEL } }),
  'expect.serverName': withAlpha({ expect: { serverName: NUMBER } }),
  'expect.engineEdition': withAlpha({ expect: { serverName: 'x', engineEdition: SENTINEL } }),
  'connection.trustServerCertificate': withAlpha({ connection: { trustServerCertificate: SENTINEL } }),
  'auth.type': withAlpha({ auth: { type: SENTINEL } }),
  'auth.user.env': withAlpha({ auth: { ...READER, user: { env: `${SENTINEL}-x` } } }),
  'auth.password literal': withAlpha({ auth: { ...READER, password: SENTINEL } }),
  'auth.clientId': withAlpha({ auth: { type: 'entra-default', clientId: SENTINEL } }),
  'auth.tenantId': withAlpha({ auth: { type: 'entra-default', tenantId: SENTINEL } }),
  'auth.password.command relative element': withAlpha({ auth: { ...READER, password: { command: [`${SENTINEL}/helper`] } } }),
  'auth.password.command literal password element': withAlpha({ auth: { ...READER, password: { command: ['/opt/helper', `pwd=${SENTINEL}`] } } }),
  'auth.password.command non-string element': withAlpha({ auth: { ...READER, password: { command: ['/opt/helper', NUMBER] } } }),
  'auth.password env and command': withAlpha({ auth: { ...READER, password: { env: 'P', command: [`/opt/${SENTINEL}`] } } }),
  'auth.password.timeoutMs': withAlpha({ auth: { ...READER, password: { command: ['/opt/helper'], timeoutMs: SENTINEL } } }),
  'auth.password.maxStdoutBytes': withAlpha({ auth: { ...READER, password: { command: ['/opt/helper'], maxStdoutBytes: NUMBER * 1e9 } } }),
  'auth.password.cacheLastKnownGood': withAlpha({ auth: { ...READER, password: { command: ['/opt/helper'], cacheLastKnownGood: SENTINEL } } }),
  'auth.password.maxAgeMs': withAlpha({ auth: { ...READER, password: { command: ['/opt/helper'], cacheLastKnownGood: true, maxAgeMs: SENTINEL } } }),
  'auth.password.allowedEnv': withAlpha({ auth: { ...READER, password: { command: ['/opt/helper'], allowedEnv: [`${SENTINEL}-x`] } } }),
  'write.mode': withAlpha({ write: { auth: WRITER, mode: SENTINEL } }),
  'write.maxRows': withAlpha({ write: { auth: WRITER, maxRows: NUMBER } }),
  'limits.rowCap': withAlpha({ limits: { rowCap: SENTINEL } }),
  'limits.lockTimeoutMs': withAlpha({ limits: { lockTimeoutMs: NUMBER } }),
  'defaults.rowCap': withAlpha({}, { defaults: { rowCap: SENTINEL } }),
  'defaults.readMode': withAlpha({}, { defaults: { readMode: SENTINEL } }),
  'unknown property': withAlpha({ extra: SENTINEL }),
  'connection.encrypt': withAlpha({ connection: { encrypt: SENTINEL } }),
  'connection.hostNameInCertificate': withAlpha({ connection: { hostNameInCertificate: `${SENTINEL} x` } }),
  'connection.caFile relative': withAlpha({ connection: { caFile: `certs/${SENTINEL}.pem` } }),
  'connection.caFile type': withAlpha({ connection: { caFile: NUMBER } }),
  'connection.connectTimeoutMs': withAlpha({ connection: { connectTimeoutMs: SENTINEL } }),
  'connection.appName': withAlpha({ connection: { appName: NUMBER } }),
  'connection.poolMax': withAlpha({ connection: { poolMax: SENTINEL } }),
  'connection.idleTimeoutMs': withAlpha({ connection: { idleTimeoutMs: SENTINEL } }),
  'connection.maxLifetimeMs': withAlpha({ connection: { maxLifetimeMs: SENTINEL } }),
  'limits.wallClockMs': withAlpha({ limits: { wallClockMs: SENTINEL } }),
  'limits.deadlockPriority': withAlpha({ limits: { deadlockPriority: SENTINEL } }),
  'limits.maxDop': withAlpha({ limits: { maxDop: SENTINEL } }),
  'limits.maxGrantPercent': withAlpha({ limits: { maxGrantPercent: NUMBER } }),
  'limits.maxQueue': withAlpha({ limits: { maxQueue: SENTINEL } }),
  'limits.maxInFlight': withAlpha({ limits: { maxInFlight: SENTINEL } }),
  'limits.maxResultChars': withAlpha({ limits: { maxResultChars: SENTINEL } }),
  'retry.maxRetries': withAlpha({ retry: { maxRetries: NUMBER } }),
  'retry.baseDelayMs': withAlpha({ retry: { baseDelayMs: SENTINEL } }),
  'retry.maxDelayMs': withAlpha({ retry: { maxDelayMs: SENTINEL } }),
  'breaker.failureThreshold': withAlpha({ breaker: { failureThreshold: SENTINEL } }),
  'breaker.breakMs': withAlpha({ breaker: { breakMs: SENTINEL } }),
  'breaker.maxBreakMs': withAlpha({ breaker: { maxBreakMs: SENTINEL } }),
  'breaker.enabled': withAlpha({ breaker: { enabled: SENTINEL } }),
  'read.reader': withAlpha({ readMode: 'impersonated-reader', read: { reader: `${SENTINEL} x` } }),
  'limits.maxPools': withAlpha({}, { limits: { maxPools: SENTINEL } }),
  'limits.maxInFlightPerHost': withAlpha({}, { limits: { maxInFlightPerHost: SENTINEL } }),
  'defaults.connection': withAlpha({}, { defaults: { connection: { poolMax: SENTINEL } } }),
  'defaults.retry': withAlpha({}, { defaults: { retry: { maxRetries: SENTINEL } } }),
  'defaults.breaker': withAlpha({}, { defaults: { breaker: { breakMs: SENTINEL } } }),
  'defaults.maxResultChars': withAlpha({}, { defaults: { maxResultChars: SENTINEL } }),
};

const leaks = (message) => message.includes(SENTINEL) || message.includes(String(NUMBER));

describe('a config refusal message holds no property value', () => {
  for (const [position, config] of Object.entries(INVALID)) {
    it(position, () => {
      assert.throws(() => parse(config), (e) => e instanceof ConfigError && !leaks(e.message), `the refusal for ${position} names its value`);
    });
  }

  it('in every call a server started on such a config refuses', async () => {
    const path = join(configDir, 'sentinel.json');
    writeFileSync(path, JSON.stringify(INVALID.readMode));
    const input = new PassThrough();
    const output = new PassThrough();
    const stderr = new PassThrough();
    const chunks = [];
    let logged = '';
    output.on('data', (chunk) => chunks.push(chunk));
    stderr.on('data', (chunk) => {
      logged += chunk;
    });
    const running = main({ argv: ['--config', path, '--environment', 'alpha'], input, output, stderr, projectDir, createExecutor: () => assert.fail('no executor') });
    input.end(`${JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'query', arguments: { sql: 'SELECT 1 AS one' } } })}\n`);
    assert.equal(await running, 0);
    const { result } = JSON.parse(Buffer.concat(chunks).toString('utf8'));
    assert.match(result.content[0].text, /\/environments\/alpha\/readMode: must be one of/);
    assert.equal(leaks(JSON.stringify(result)), false);
    assert.equal(leaks(logged), false);
  });
});

describe('the config file text', () => {
  const text = JSON.stringify(withAlpha({ databases: ['app', 'shop_*'], defaultDatabase: 'app' }), null, 2);
  const variants = { LF: text, CRLF: text.replaceAll('\n', '\r\n'), 'BOM and LF': `\uFEFF${text}`, 'BOM and CRLF': `\uFEFF${text.replaceAll('\n', '\r\n')}` };

  it('parses to the same config with or without a byte order mark, with LF or CRLF line ends', () => {
    const loaded = Object.fromEntries(
      Object.entries(variants).map(([name, body]) => {
        const path = join(configDir, `${name.replaceAll(' ', '-')}.json`);
        writeFileSync(path, body, 'utf8');
        return [name, loadConfig(path, { projectDir })];
      }),
    );
    assert.deepEqual(loaded.CRLF, loaded.LF);
    assert.deepEqual(loaded['BOM and LF'], loaded.LF);
    assert.deepEqual(loaded['BOM and CRLF'], loaded.LF);
    assert.deepEqual(loaded.LF.environments.alpha.databases, ['app', 'shop_*']);
  });

  it('names a real parse failure without quoting the text', () => {
    const path = join(configDir, 'broken.json');
    writeFileSync(path, `\uFEFF{ "schemaVersion": ${SENTINEL} }`, 'utf8');
    assert.throws(() => loadConfig(path, { projectDir }), (e) => e instanceof ConfigError && /is not valid JSON/.test(e.message) && !leaks(e.message));
  });
});
