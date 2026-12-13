// test-scope: plugins/sql-server/.claude-plugin/plugin.json
// test-scope: plugins/sql-server/skills/**
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { PassThrough } from 'node:stream';
import { after, describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';
import { createFakeAuditSink } from '../../src/adapters/audit/fake.mjs';
import { createFakeClock } from '../../src/adapters/clock/fake.mjs';
import { createFakeConfigSource } from '../../src/adapters/config/fake.mjs';
import { loadConfig, parseConfigBytes } from '../../src/adapters/config/file.mjs';
import { SCRIPT_TOKEN_LIFETIME_MS } from '../../src/kernel/config/defaults.mjs';
import { ConfigError } from '../../src/kernel/config/model.mjs';
import { bindRegistration } from '../../src/kernel/config/registration.mjs';
import { OutcomeError } from '../../src/kernel/policy/outcomes.mjs';
import { REFUSALS, WRITE_NOT_OPTED_IN } from '../../src/kernel/policy/refusals.mjs';
import { REQUIRES_USER_INTERACTION } from '../../src/kernel/policy/tool-registry.mjs';
import { createConfigGenerations } from '../../src/kernel/session/config-generation.mjs';
import { createServer, main } from '../../src/main.mjs';
import { UsageError, parseRegistrationArgs } from '../../src/mcp/launch-args.mjs';
import { ERROR_CODES, LEGACY_PROTOCOL_VERSION, PROTOCOL_VERSION, serveStdio } from '../../src/mcp/server.mjs';
import { scriptStack } from './stack.mjs';

const FIXED_TOOLS = ['describe_environments', 'query', 'list_databases', 'list_objects', 'describe_object', 'preview_write', 'write', 'script_dry_run', 'script_commit', 'apply_config'];
const DATA_TOOLS = FIXED_TOOLS.filter((name) => !['describe_environments', 'list_databases', 'apply_config'].includes(name));
const DATABASES = ['app', 'reporting'];
const READER = { type: 'sql-login', user: { env: 'SQL_READER_USER' }, password: { env: 'SQL_READER_PASSWORD' } };
const WRITER = { type: 'sql-login', user: { env: 'SQL_WRITER_USER' }, password: { env: 'SQL_WRITER_PASSWORD' } };

/** A one-environment server state, as main builds it from a legacy single --environment launch. */
function oneEnvironment({ executor, writeExecutor }) {
  const config = {
    environments: { local: { server: 'localhost', databases: DATABASES, auth: READER, ...(writeExecutor ? { write: { auth: WRITER } } : {}) } },
  };
  const binding = bindRegistration(config, 'local', { write: writeExecutor !== undefined });
  return { write: writeExecutor !== undefined, environments: new Map([['local', { binding, executor, writeExecutor, audit: createFakeAuditSink() }]]) };
}

function fakeExecutor() {
  const calls = [];
  const record = (method) => async (request) => {
    calls.push({ method, request });
    return { rows: [] };
  };
  return {
    calls,
    query: record('query'),
    listObjects: record('listObjects'),
    describeObject: record('describeObject'),
    previewWrite: record('previewWrite'),
    write: async (request) => {
      calls.push({ method: 'write', request });
      return { outcome: 'committed', rowCount: request.expectedRows };
    },
  };
}

const settle = () => new Promise((resolve) => setImmediate(resolve));

const configDirs = [];
after(() => configDirs.forEach((dir) => rmSync(dir, { recursive: true, force: true })));

/** A config file whose one environment, local, declares local true with an expect block and a write login: a valid --no-approval target. */
function localWriteConfig() {
  const dir = mkdtempSync(join(tmpdir(), 'sql-server-local-write-'));
  configDirs.push(dir);
  const file = join(dir, 'config.json');
  const local = { server: 'localhost', port: 1433, local: true, expect: { serverName: 'LOCAL' }, databases: ['app'], auth: READER, write: { auth: WRITER } };
  writeFileSync(file, JSON.stringify({ schemaVersion: 1, environments: { local } }));
  return file;
}

/** Runs main over stdio on argv with fake executors until one line of input is answered; returns its responses and the executors it made. */
async function runMain(argv, lines, projectDir) {
  const created = [];
  const input = new PassThrough();
  const output = new PassThrough();
  const chunks = [];
  output.on('data', (chunk) => chunks.push(chunk));
  const createExecutor = (registration) => {
    const executor = fakeExecutor();
    created.push({ registration, executor });
    return executor;
  };
  const running = main({ argv, createExecutor, input, output, stderr: new PassThrough(), projectDir });
  input.end(`${lines.map((line) => JSON.stringify(line)).join('\n')}\n`);
  assert.equal(await running, 0);
  await settle();
  return { created, responses: Buffer.concat(chunks).toString('utf8').trim().split('\n').map((line) => JSON.parse(line)) };
}

const FILE_CONFIG = { schemaVersion: 1, environments: { alpha: { server: 'localhost', databases: DATABASES, auth: READER } } };

/** An in-memory config file and the config generations over it, each environment served by a fake executor. */
function fakeFile(config, environments = Object.keys(FILE_CONFIG.environments)) {
  const source = createFakeConfigSource(config);
  const generations = createConfigGenerations({
    source,
    parse: parseConfigBytes,
    launch: { environments, write: false },
    serve: (bound) => new Map([...bound].map(([name, binding]) => [name, { binding, executor: fakeExecutor() }])),
    retire: () => {},
    clock: createFakeClock(),
  });
  return { source, generations, server: createServer({ state: generations }) };
}
const fromFakeFile = (config) => fakeFile(config).generations;
const sha256 = (bytes) => `sha256:${createHash('sha256').update(bytes).digest('hex')}`;

const modernMeta = { 'io.modelcontextprotocol/protocolVersion': PROTOCOL_VERSION, 'io.modelcontextprotocol/clientCapabilities': {} };

function setup({ writeExecutor } = {}) {
  const executor = fakeExecutor();
  const server = createServer({ state: oneEnvironment({ executor, writeExecutor }) });
  let nextId = 1;
  const request = (method, params, { modern = true } = {}) =>
    server.handle({ jsonrpc: '2.0', id: nextId++, method, params: modern ? { ...params, _meta: modernMeta } : params });
  const call = async (name, args, options) => (await request('tools/call', { name, arguments: args }, options)).result;
  return { executor, server, request, call };
}

describe('tools/list', () => {
  for (const modern of [true, false]) {
    it(`returns exactly the ten fixed tools (${modern ? PROTOCOL_VERSION : LEGACY_PROTOCOL_VERSION})`, async () => {
      const { request } = setup();
      const { result } = await request('tools/list', {}, { modern });
      assert.deepEqual(
        result.tools.map((tool) => tool.name),
        FIXED_TOOLS,
      );
    });
  }

  it('returns the same list on repeated calls, before and after a tool call', async () => {
    const { request, call } = setup();
    const first = (await request('tools/list', {})).result.tools;
    await call('query', { sql: 'SELECT 1 AS one' });
    await call('query', { sql: 'DROP TABLE t' });
    const second = (await request('tools/list', {})).result.tools;
    const third = (await request('tools/list', {}, { modern: false })).result.tools;
    assert.deepEqual(second, first);
    assert.deepEqual(third, first);
  });

  it('gives every tool an object input schema that refuses unknown arguments', async () => {
    const { request } = setup();
    for (const tool of (await request('tools/list', {})).result.tools) {
      assert.equal(tool.inputSchema.type, 'object');
      assert.equal(tool.inputSchema.additionalProperties, false);
    }
  });

  it('gives every data tool an optional environment and database argument, each a plain non-empty string with no enum', async () => {
    const { request } = setup();
    const tools = (await request('tools/list', {})).result.tools.filter((tool) => DATA_TOOLS.includes(tool.name));
    assert.equal(tools.length, DATA_TOOLS.length);
    for (const tool of tools) {
      for (const name of ['environment', 'database']) {
        const property = tool.inputSchema.properties[name];
        assert.equal(property.type, 'string', `${tool.name} ${name}`);
        assert.equal(property.minLength, 1, `${tool.name} ${name}`);
        assert.equal(property.enum, undefined, `${tool.name} ${name}`);
        assert.equal((tool.inputSchema.required ?? []).includes(name), false, `${tool.name} ${name} is optional`);
      }
    }
  });

  it('marks describe_environments read-only and gives it no arguments', async () => {
    const { request } = setup();
    const tool = (await request('tools/list', {})).result.tools.find((candidate) => candidate.name === 'describe_environments');
    assert.equal(tool.annotations.readOnlyHint, true);
    assert.deepEqual(tool.inputSchema.properties, {});
  });

  it('lists the same tools whether or not the registration opted in to writes', async () => {
    const readOnly = (await setup().request('tools/list', {})).result.tools;
    const optedIn = (await setup({ writeExecutor: fakeExecutor() }).request('tools/list', {})).result.tools;
    assert.deepEqual(optedIn, readOnly);
  });
});

describe('list_databases', () => {
  /** A server whose one environment allows databases and whose read login sees names. */
  function listing(databases, seen) {
    const executor = fakeExecutor();
    executor.listDatabases = async (request) => {
      executor.calls.push({ method: 'listDatabases', request });
      return seen;
    };
    const binding = bindRegistration({ environments: { local: { server: 'localhost', databases, auth: READER } } }, 'local', { write: false });
    const server = createServer({ state: { write: false, environments: new Map([['local', { binding, executor }]]) } });
    const call = async (args) => (await server.handle({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'list_databases', arguments: args, _meta: modernMeta } })).result;
    return { executor, call };
  }
  const SEEN = ['tempdb', 'shopping', 'shop_west', 'reporting', 'master', 'app', 'shop_east', 'shop_x]'];

  it('returns only the names the allow-list admits, exact names and patterns alike, sorted', async () => {
    const { executor, call } = listing(['app', 'shop_*'], { names: SEEN, complete: true });
    const result = await call({});
    assert.equal(result.isError, false, result.content[0].text);
    assert.deepEqual(JSON.parse(result.content[0].text), { databases: ['app', 'shop_east', 'shop_west'], complete: true });
    assert.deepEqual(executor.calls, [{ method: 'listDatabases', request: { database: 'app' } }]);
  });

  it('passes an incomplete list on with its reason', async () => {
    const { call } = listing(['app', 'reporting'], { names: ['app', 'master'], complete: false, reason: 'master could not be read' });
    assert.deepEqual(JSON.parse((await call({})).content[0].text), { databases: ['app'], complete: false, reason: 'master could not be read' });
  });

  it('takes no database or SQL argument', async () => {
    const { executor, call } = listing(['app'], { names: ['app'], complete: true });
    for (const args of [{ database: 'master' }, { sql: 'SELECT name FROM sys.databases' }]) {
      const result = await call(args);
      assert.equal(result.isError, true);
      assert.equal(result.structuredContent.code, 'invalid-arguments');
    }
    assert.deepEqual(executor.calls, []);
  });

  it('refuses an environment with no default database, as every read that names none does', async () => {
    const { executor, call } = listing(['shop_*'], { names: ['shop_east'], complete: true });
    const result = await call({});
    assert.equal(result.structuredContent.code, 'database-required');
    assert.deepEqual(executor.calls, []);
  });
});

describe('the per-call approval flag', () => {
  const listed = async () => (await setup().request('tools/list', {})).result.tools;

  it('marks the write tool requiresUserInteraction with the JSON Boolean true', async () => {
    const write = (await listed()).find((tool) => tool.name === 'write');
    assert.equal(write._meta[REQUIRES_USER_INTERACTION], true);
  });

  it('marks apply_config requiresUserInteraction with the JSON Boolean true', async () => {
    const apply = (await listed()).find((tool) => tool.name === 'apply_config');
    assert.equal(apply._meta[REQUIRES_USER_INTERACTION], true);
  });

  it('keeps the flag on apply_config under --no-approval, as tools/list serves it over stdio', async () => {
    const projectDir = mkdtempSync(join(tmpdir(), 'sql-server-project-'));
    try {
      const argv = ['--config', fileURLToPath(new URL('../fixtures/valid-write.json', import.meta.url)), '--environment', 'local', '--write', '--no-approval'];
      assert.equal(parseRegistrationArgs(argv).approvalOptOut, true);
      const input = new PassThrough();
      const output = new PassThrough();
      const chunks = [];
      output.on('data', (chunk) => chunks.push(chunk));
      const running = main({ argv, createExecutor: () => fakeExecutor(), input, output, stderr: new PassThrough(), projectDir });
      input.end(`${JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/list' })}\n`);
      assert.equal(await running, 0);
      await settle();
      const { tools } = JSON.parse(Buffer.concat(chunks).toString('utf8')).result;
      const apply = tools.find((tool) => tool.name === 'apply_config');
      assert.equal(apply._meta?.[REQUIRES_USER_INTERACTION], true);
      assert.equal(apply.annotations.destructiveHint, true);
    } finally {
      rmSync(projectDir, { recursive: true, force: true });
    }
  });

  it('S104 under a valid --no-approval, tools/list over stdio serves write without the flag and apply_config with it', async () => {
    const projectDir = mkdtempSync(join(tmpdir(), 'sql-server-project-'));
    configDirs.push(projectDir);
    const { responses } = await runMain(['--config', localWriteConfig(), '--environment', 'local', '--write', '--no-approval'], [{ jsonrpc: '2.0', id: 1, method: 'tools/list' }], projectDir);
    const tools = Object.fromEntries(responses[0].result.tools.map((tool) => [tool.name, tool]));
    assert.equal(tools.write._meta?.[REQUIRES_USER_INTERACTION], undefined, 'the opt-out is valid, so write is unflagged');
    assert.equal(tools.write.annotations.destructiveHint, true);
    assert.equal(tools.apply_config._meta?.[REQUIRES_USER_INTERACTION], true);
    assert.equal(tools.apply_config.annotations.destructiveHint, true);
  });

  for (const name of ['query', 'list_databases', 'list_objects', 'describe_object', 'preview_write']) {
    it(`leaves the read tool ${name} unflagged`, async () => {
      const tool = (await listed()).find((candidate) => candidate.name === name);
      assert.equal(tool._meta?.[REQUIRES_USER_INTERACTION], undefined);
    });
  }
});

describe('apply_config', () => {
  const SECRET_HOST = 'sentinel-apply-host.example.test';
  const callApply = async (server, args) =>
    (await server.handle({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'apply_config', arguments: args, _meta: modernMeta } })).result;
  const withHost = (server, rowCap) => ({
    schemaVersion: 1,
    environments: { alpha: { server, databases: DATABASES, auth: READER, limits: { rowCap } } },
  });

  it('apply_config writes a change built on the current file and returns its classification by pointer, never a value', async () => {
    const { source, server } = fakeFile(withHost(SECRET_HOST, 50));
    const configText = JSON.stringify(withHost(SECRET_HOST, 20));
    const result = await callApply(server, { configText, expectedFingerprint: sha256(Buffer.from(JSON.stringify(withHost(SECRET_HOST, 50)))) });
    assert.equal(result.isError, false, result.content[0].text);
    assert.equal(source.text(), configText);
    assert.equal(source.counts.replaces, 1);
    assert.deepEqual(JSON.parse(result.content[0].text), {
      written: true,
      fingerprint: sha256(Buffer.from(configText)),
      generation: 2,
      narrowing: [{ pointer: '/environments/alpha/limits/rowCap', kind: 'changed', rule: 'limit-lowered' }],
      widening: [],
      pendingWidening: [],
    });
    assert.equal(result.content[0].text.includes(SECRET_HOST), false);
  });

  it('apply_config refuses a stale fingerprint and a configText that is not a valid config, writing nothing', async () => {
    const { source, server } = fakeFile(FILE_CONFIG);
    const current = sha256(Buffer.from(JSON.stringify(FILE_CONFIG)));
    const stale = await callApply(server, { configText: JSON.stringify(FILE_CONFIG), expectedFingerprint: 'sha256:stale' });
    assert.equal(stale.structuredContent.code, 'config-fingerprint-mismatch');
    for (const configText of ['{ "schemaVersion": 1, ', JSON.stringify({ schemaVersion: 1, environments: { alpha: { server: 'localhost', databases: DATABASES, auth: { type: 'sql-login', user: { env: 'U' }, password: 'sentinel-literal-pw-9' } } } })]) {
      const invalid = await callApply(server, { configText, expectedFingerprint: current });
      assert.equal(invalid.structuredContent.code, 'invalid-arguments');
      assert.match(invalid.structuredContent.message, /^configText is not a valid config, so nothing was written/);
      assert.equal(invalid.content[0].text.includes('sentinel-literal-pw-9'), false);
    }
    const missing = await callApply(server, { configText: JSON.stringify(FILE_CONFIG) });
    assert.equal(missing.structuredContent.code, 'invalid-arguments');
    assert.equal(source.counts.replaces, 0);
  });

  it('apply_config on a server started on an invalid config refuses a first valid config as widening, writing nothing', async () => {
    const { source, server } = fakeFile('{ "schemaVersion": 1, ');
    const result = await callApply(server, { configText: JSON.stringify(FILE_CONFIG), expectedFingerprint: sha256(Buffer.from('{ "schemaVersion": 1, ')) });
    assert.equal(result.structuredContent.code, 'config-widening', result.content[0].text);
    assert.match(result.structuredContent.message, /\(whole config\) \(first-valid-config\)/);
    assert.equal(source.counts.replaces, 0);
    const query = await server.handle({ jsonrpc: '2.0', id: 2, method: 'tools/call', params: { name: 'query', arguments: { sql: 'SELECT 1 AS one' } } });
    assert.equal(query.result.structuredContent.code, 'config-invalid');
  });

  it('apply_config refuses config-invalid on a server that reads no config file', async () => {
    const { server } = setup();
    const result = await server.handle({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'apply_config', arguments: { configText: '{}', expectedFingerprint: 'sha256:x' } } });
    assert.equal(result.result.structuredContent.code, 'config-invalid');
  });
});

describe('the write tool', () => {
  it('is refused without opt-in, before any executor is called', async () => {
    const { executor, call } = setup();
    for (const modern of [true, false]) {
      const result = await call('write', { sql: 'DELETE FROM orders WHERE id = 1', expectedRows: 1 }, { modern });
      assert.equal(result.isError, true);
      assert.equal(result.content[0].text.split('\n')[0], WRITE_NOT_OPTED_IN);
    }
    assert.deepEqual(executor.calls, []);
  });

  it('is refused without opt-in even when its arguments are wrong', async () => {
    const { call } = setup();
    const result = await call('write', { sql: 'DROP TABLE orders' });
    assert.equal(result.content[0].text.split('\n')[0], WRITE_NOT_OPTED_IN);
  });

  it('runs on the write executor, never the read one, with the row bound added and the statement terminated', async () => {
    const writeExecutor = fakeExecutor();
    const { executor, call } = setup({ writeExecutor });
    const result = await call('write', { sql: 'UPDATE orders SET status = 1 WHERE id = 7', expectedRows: 1, database: 'reporting' });
    assert.equal(result.isError, false);
    assert.deepEqual(JSON.parse(result.content[0].text), { committed: true, outcome: 'committed', rowCount: 1 });
    assert.deepEqual(executor.calls, []);
    assert.deepEqual(writeExecutor.calls, [
      { method: 'write', request: { database: 'reporting', sql: 'UPDATE TOP (2) orders SET status = 1 WHERE id = 7\n;', expectedRows: 1, kind: 'UPDATE', unapproved: false } },
    ]);
  });

  it('passes a statement that already ends in a semicolon on with only the row bound added', async () => {
    const writeExecutor = fakeExecutor();
    const { call } = setup({ writeExecutor });
    await call('write', { sql: 'DELETE FROM orders WHERE id = 7;', expectedRows: 0, database: 'app' });
    assert.equal(writeExecutor.calls[0].request.sql, 'DELETE TOP (1) FROM orders WHERE id = 7;');
  });

  it('refuses a TOP the statement carries itself, on a write block without write.mode too, before the executor is called', async () => {
    const writeExecutor = fakeExecutor();
    const { call } = setup({ writeExecutor });
    const result = await call('write', { sql: 'INSERT TOP (5) INTO t (a) SELECT a FROM s', expectedRows: 5, database: 'app' });
    assert.equal(result.structuredContent.code, 'statement-refused');
    assert.match(result.content[0].text, /the server sets the row bound; remove TOP from the INSERT/);
    assert.deepEqual(writeExecutor.calls, []);
  });

  for (const sql of ['SELECT 1 AS one', 'DELETE FROM a; DELETE FROM b', 'UPDATE t SET a = 1 COMMIT', 'TRUNCATE TABLE orders']) {
    it(`refuses through the write reject list: ${sql}`, async () => {
      const writeExecutor = fakeExecutor();
      const { call } = setup({ writeExecutor });
      const result = await call('write', { sql, expectedRows: 1, database: 'app' });
      assert.equal(result.isError, true);
      assert.match(result.content[0].text, /^the write reject list refused the statement: \S/);
      assert.equal(result.structuredContent.code, 'statement-refused');
      assert.deepEqual(writeExecutor.calls, []);
    });
  }

  for (const expectedRows of [-1, 1.5, '1', 2_147_483_648]) {
    it(`refuses expectedRows ${JSON.stringify(expectedRows)}`, async () => {
      const writeExecutor = fakeExecutor();
      const { call } = setup({ writeExecutor });
      const result = await call('write', { sql: 'DELETE FROM orders', expectedRows });
      assert.equal(result.isError, true);
      assert.match(result.content[0].text, /expectedRows must be a non-negative integer/);
      assert.deepEqual(writeExecutor.calls, []);
    });
  }

  it('refuses a database outside the allow-list', async () => {
    const writeExecutor = fakeExecutor();
    const { call } = setup({ writeExecutor });
    const result = await call('write', { sql: 'DELETE FROM orders', expectedRows: 1, database: 'master' });
    assert.match(result.content[0].text, /"master" is not in this registration's allow-list/);
    assert.deepEqual(writeExecutor.calls, []);
  });

  it('reports a rolled-back batch as a tool error carrying its outcome code', async () => {
    const writeExecutor = fakeExecutor();
    const message = 'rolled back: the statement affected 2 rows, not the expected 1';
    writeExecutor.write = async () => ({ outcome: 'rolled-back-count-mismatch', rowCount: 2, error: new OutcomeError(message, { code: 'rolled-back-count-mismatch', sent: true }) });
    const { call } = setup({ writeExecutor });
    const result = await call('write', { sql: 'DELETE FROM orders', expectedRows: 1, database: 'app' });
    assert.equal(result.isError, true);
    assert.equal(result.content[0].text.split('\n')[0], `the write call failed: ${message}`);
    assert.equal(result.structuredContent.code, 'rolled-back-count-mismatch');
  });

  it('refuses a write that names no database when the environment allows more than one, before the executor is called', async () => {
    const writeExecutor = fakeExecutor();
    const { call } = setup({ writeExecutor });
    const result = await call('write', { sql: 'DELETE FROM orders WHERE id = 7', expectedRows: 1 });
    assert.equal(result.isError, true);
    assert.equal(result.structuredContent.code, 'database-required');
    assert.match(result.content[0].text, /a write must name it: app, reporting/);
    assert.deepEqual(writeExecutor.calls, []);
  });
});

describe('the preview_write tool', () => {
  it('runs on the read executor, opted in or not', async () => {
    const { executor, call } = setup();
    const result = await call('preview_write', { schema: 'sales', name: 'orders' });
    assert.equal(result.isError, false);
    assert.deepEqual(executor.calls, [{ method: 'previewWrite', request: { database: 'app', schema: 'sales', name: 'orders' } }]);
  });
});

describe('the tools capability', () => {
  it('declares listChanged false in server/discover', async () => {
    const { request } = setup();
    const { result } = await request('server/discover', {});
    assert.equal(result.resultType, 'complete');
    assert.deepEqual(result.capabilities.tools, { listChanged: false });
    assert.ok(result.supportedVersions.includes(PROTOCOL_VERSION));
    assert.deepEqual(result.capabilities, { tools: { listChanged: false }, resources: {}, extensions: { 'io.modelcontextprotocol/skills': {} } });
    assert.deepEqual(result.supportedVersions, [PROTOCOL_VERSION]);
  });

  it('declares listChanged false in the legacy initialize result', async () => {
    const { request } = setup();
    const { result } = await request('initialize', { protocolVersion: LEGACY_PROTOCOL_VERSION, capabilities: {} }, { modern: false });
    assert.equal(result.protocolVersion, LEGACY_PROTOCOL_VERSION);
    assert.deepEqual(result.capabilities.tools, { listChanged: false });
    assert.deepEqual(result.capabilities, { tools: { listChanged: false }, resources: {} });
  });

  it('declares the same capabilities whatever the registration serves', async () => {
    const invalid = createServer({ state: { failure: 'the config is not in force', environments: new Map() } });
    const answers = [];
    for (const server of [setup().server, setup({ writeExecutor: fakeExecutor() }).server, invalid]) {
      const discover = await server.handle({ jsonrpc: '2.0', id: 1, method: 'server/discover', params: { _meta: modernMeta } });
      const initialize = await server.handle({ jsonrpc: '2.0', id: 2, method: 'initialize', params: { protocolVersion: LEGACY_PROTOCOL_VERSION } });
      answers.push(JSON.stringify([discover.result.capabilities, initialize.result.capabilities]));
    }
    assert.deepEqual(answers, [answers[0], answers[0], answers[0]]);
  });
});

describe('the database allow-list', () => {
  const calls = [
    ['query', { sql: 'SELECT 1 AS one' }],
    ['list_objects', {}],
    ['describe_object', { name: 'orders' }],
  ];

  for (const [name, args] of calls) {
    it(`refuses a database outside the list before the executor is called (${name})`, async () => {
      const { executor, call } = setup();
      const result = await call(name, { ...args, database: 'master' });
      assert.equal(result.isError, true);
      assert.match(result.content[0].text, /"master" is not in this registration's allow-list/);
      assert.deepEqual(executor.calls, []);
    });

    it(`uses the first allowed database when database is omitted (${name})`, async () => {
      const { executor, call } = setup();
      const result = await call(name, args);
      assert.equal(result.isError, false);
      assert.equal(executor.calls.length, 1);
      assert.equal(executor.calls[0].request.database, 'app');
    });
  }

  it('passes an allowed database through', async () => {
    const { executor, call } = setup();
    await call('describe_object', { database: 'reporting', schema: 'sales', name: 'orders' });
    assert.deepEqual(executor.calls, [
      { method: 'describeObject', request: { database: 'reporting', schema: 'sales', name: 'orders' } },
    ]);
  });
});

describe('the reject list on query', () => {
  for (const sql of ['DELETE FROM orders', 'SELECT 1 AS a; SELECT 2 AS b', 'SELECT * INTO copy FROM orders', 'SELECT * FROM t WITH (TABLOCKX)']) {
    it(`reaches the client as a tool error: ${sql}`, async () => {
      const { executor, call } = setup();
      const result = await call('query', { sql });
      assert.equal(result.isError, true);
      assert.match(result.content[0].text, /^the reject list refused the statement: \S/);
      assert.deepEqual(executor.calls, []);
    });
  }

  it('reaches a legacy client as a tool error too', async () => {
    const { call } = setup();
    const result = await call('query', { sql: 'EXEC sp_who' }, { modern: false });
    assert.equal(result.isError, true);
    assert.match(result.content[0].text, /EXEC is not allowed|only a SELECT/);
  });

  it('lets one SELECT through to the executor and returns its result', async () => {
    const { executor, call } = setup();
    const result = await call('query', { sql: 'WITH c AS (SELECT 1 AS n) SELECT n FROM c' });
    assert.equal(result.resultType, 'complete');
    assert.equal(result.isError, false);
    assert.equal(Object.hasOwn(result, 'structuredContent'), false);
    assert.deepEqual(JSON.parse(result.content[0].text), { rows: [] });
    assert.deepEqual(executor.calls, [{ method: 'query', request: { database: 'app', sql: 'WITH c AS (SELECT 1 AS n) SELECT n FROM c' } }]);
  });
});

describe('tool argument and protocol errors', () => {
  it('refuses an unknown tool as a protocol error', async () => {
    const { request } = setup();
    const response = await request('tools/call', { name: 'connect', arguments: {} });
    assert.equal(response.error.code, ERROR_CODES.invalidParams);
    assert.match(response.error.message, /Unknown tool: connect/);
  });

  it('refuses an argument no tool declares, such as a server name', async () => {
    const { executor, call } = setup();
    const result = await call('query', { sql: 'SELECT 1 AS one', server: 'other-host' });
    assert.equal(result.isError, true);
    assert.match(result.content[0].text, /takes no argument named server/);
    assert.deepEqual(executor.calls, []);
  });

  for (const [label, args, schemas] of [
    ['schema alone', { schema: 'dbo' }, ['dbo']],
    ['schemas and a distinct schema', { schemas: ['sales'], schema: 'dbo' }, ['sales', 'dbo']],
    ['schemas and a schema it already names', { schemas: ['sales', 'dbo'], schema: 'dbo' }, ['sales', 'dbo']],
    ['schemas naming one schema twice', { schemas: ['dbo', 'dbo'] }, ['dbo']],
  ]) {
    it(`list_objects passes ${label} through as one distinct list`, async () => {
      const { executor, call } = setup();
      const result = await call('list_objects', args);
      assert.equal(result.isError, false);
      assert.deepEqual(executor.calls, [{ method: 'listObjects', request: { database: 'app', schemas } }]);
    });
  }

  for (const [label, schemas] of [
    ['an empty list', []],
    ['a list holding a number', ['dbo', 7]],
    ['a string in place of a list', 'dbo'],
    ['a list of 51 names', Array.from({ length: 51 }, (_, i) => `s${i}`)],
  ]) {
    it(`list_objects refuses schemas given as ${label}, before any call`, async () => {
      const { executor, call } = setup();
      const result = await call('list_objects', { schemas });
      assert.equal(result.isError, true);
      assert.match(result.content[0].text, /schemas must be a list of 1 to 50 strings/);
      assert.deepEqual(executor.calls, []);
    });
  }

  it('refuses a missing required argument', async () => {
    const { call } = setup();
    const result = await call('describe_object', {});
    assert.equal(result.isError, true);
    assert.match(result.content[0].text, /needs the name argument/);
  });

  it('reports an executor failure as a tool error', async () => {
    const executor = fakeExecutor();
    executor.query = async () => {
      throw new Error('login failed');
    };
    const server = createServer({ state: oneEnvironment({ executor }) });
    const { result } = await server.handle({
      jsonrpc: '2.0',
      id: 1,
      method: 'tools/call',
      params: { name: 'query', arguments: { sql: 'SELECT 1 AS one' }, _meta: modernMeta },
    });
    assert.equal(result.isError, true);
    assert.equal(result.content[0].text.split('\n')[0], 'the query call failed: login failed');
  });

  it('answers an unsupported protocol version with the versions it supports', async () => {
    const { server } = setup();
    const response = await server.handle({
      jsonrpc: '2.0',
      id: 1,
      method: 'tools/list',
      params: { _meta: { ...modernMeta, 'io.modelcontextprotocol/protocolVersion': '1900-01-01' } },
    });
    assert.equal(response.error.code, ERROR_CODES.unsupportedProtocolVersion);
    assert.deepEqual(response.error.data, { supported: [PROTOCOL_VERSION], requested: '1900-01-01' });
  });

  it('answers a stateless request naming the initialize-only version 2025-11-25 with the one version it serves that way', async () => {
    const { server } = setup();
    const response = await server.handle({
      jsonrpc: '2.0',
      id: 1,
      method: 'tools/list',
      params: { _meta: { ...modernMeta, 'io.modelcontextprotocol/protocolVersion': LEGACY_PROTOCOL_VERSION } },
    });
    assert.equal(response.error.code, ERROR_CODES.unsupportedProtocolVersion);
    assert.deepEqual(response.error.data, { supported: [PROTOCOL_VERSION], requested: LEGACY_PROTOCOL_VERSION });
  });

  it('refuses a modern request whose _meta lacks clientCapabilities', async () => {
    const { server } = setup();
    const response = await server.handle({
      jsonrpc: '2.0',
      id: 1,
      method: 'tools/list',
      params: { _meta: { 'io.modelcontextprotocol/protocolVersion': PROTOCOL_VERSION } },
    });
    assert.equal(response.error.code, ERROR_CODES.invalidParams);
  });

  it('sends no response to a notification', async () => {
    const { server } = setup();
    assert.equal(await server.handle({ jsonrpc: '2.0', method: 'notifications/initialized' }), null);
  });

  it('answers an unknown method with method not found', async () => {
    const { request } = setup();
    assert.equal((await request('prompts/list', {})).error.code, ERROR_CODES.methodNotFound);
  });
});

describe('serveStdio', () => {
  it('answers one line per request and none for a notification, then resolves when input ends', async () => {
    const { server } = setup();
    const input = new PassThrough();
    const output = new PassThrough();
    const chunks = [];
    output.on('data', (chunk) => chunks.push(chunk));
    const done = serveStdio(server, { input, output });
    input.write(`${JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'initialize', params: { protocolVersion: LEGACY_PROTOCOL_VERSION } })}\n`);
    input.write(`${JSON.stringify({ jsonrpc: '2.0', method: 'notifications/initialized' })}\n`);
    input.write(`${JSON.stringify({ jsonrpc: '2.0', id: 2, method: 'tools/list' })}\n`);
    input.write('not json\n');
    input.end();
    await done;
    await settle();
    const responses = Buffer.concat(chunks)
      .toString('utf8')
      .trimEnd()
      .split('\n')
      .map((line) => JSON.parse(line));
    assert.equal(responses.length, 3);
    const byId = new Map(responses.map((response) => [response.id, response]));
    assert.equal(byId.get(1).result.protocolVersion, LEGACY_PROTOCOL_VERSION);
    assert.deepEqual(
      byId.get(2).result.tools.map((tool) => tool.name),
      FIXED_TOOLS,
    );
    assert.equal(byId.get(null).error.code, ERROR_CODES.parse);
  });
});

describe('the registration', () => {
  const fixture = (name) => fileURLToPath(new URL(`../fixtures/${name}`, import.meta.url));
  const projectDir = mkdtempSync(join(tmpdir(), 'sql-server-project-'));
  after(() => rmSync(projectDir, { recursive: true, force: true }));

  it('reads --config and one --environment as an allow-list of one', () => {
    assert.deepEqual(parseRegistrationArgs(['--config', '/etc/sql.json', '--environment', 'local']), {
      configPath: '/etc/sql.json',
      environments: ['local'],
      write: false,
    });
  });

  it('reads a repeated --environment as the allow-list, in launch order, and refuses a name given twice', () => {
    assert.deepEqual(parseRegistrationArgs(['--config', 'c', '--environment', 'beta', '--environment', 'alpha']).environments, ['beta', 'alpha']);
    assert.throws(() => parseRegistrationArgs(['--config', 'c', '--environment', 'a', '--environment', 'a']), (e) => e instanceof UsageError && /--environment a is given more than once/.test(e.message));
  });

  it('reads --write as the opt-in to writes', () => {
    assert.equal(parseRegistrationArgs(['--config', '/etc/sql.json', '--environment', 'local', '--write']).write, true);
    assert.throws(() => parseRegistrationArgs(['--config', 'a', '--environment', 'b', '--write=yes']), UsageError);
  });

  it('reads --data-dir as an absolute directory, and refuses a relative or empty one', () => {
    const data = join(tmpdir(), 'sql-server-data');
    assert.equal(parseRegistrationArgs(['--config', 'c', '--environment', 'a', '--data-dir', data]).dataDir, data);
    assert.equal(Object.hasOwn(parseRegistrationArgs(['--config', 'c', '--environment', 'a']), 'dataDir'), false);
    for (const value of ['data', './data', '']) {
      assert.throws(() => parseRegistrationArgs(['--config', 'c', '--environment', 'a', '--data-dir', value]), (e) => e instanceof UsageError && /--data-dir must be an absolute path/.test(e.message));
    }
  });

  it('binds the write principal only with --write', () => {
    const config = loadConfig(fixture('valid-write.json'), { projectDir });
    assert.equal(bindRegistration(config, 'local').write, undefined);
    const registration = bindRegistration(config, 'local', { write: true });
    assert.deepEqual(registration.write.auth.user, { env: 'SQL_WRITER_USER' });
    assert.deepEqual(registration.auth.user, { env: 'SQL_READER_USER' });
  });

  it('refuses --write on an environment with no write principal, or one that reuses the read principal', () => {
    const config = loadConfig(fixture('valid-write.json'), { projectDir });
    assert.throws(() => bindRegistration(config, 'read-only', { write: true }), (e) => e instanceof ConfigError && /--write needs a write principal/.test(e.message));
    assert.throws(() => bindRegistration(config, 'same-principal', { write: true }), (e) => e instanceof ConfigError && /must be a separate login/.test(e.message));
  });

  it('gives a --write registration a second executor bound to the write principal; a write to it without local true or an audit directory refuses before reaching it', async () => {
    const created = [];
    const input = new PassThrough();
    const output = new PassThrough();
    const chunks = [];
    output.on('data', (chunk) => chunks.push(chunk));
    const running = main({
      argv: ['--config', fixture('valid-write.json'), '--environment', 'local', '--write'],
      createExecutor: (registration) => {
        const executor = fakeExecutor();
        created.push({ registration, executor });
        return executor;
      },
      input,
      output,
      projectDir,
    });
    const params = { name: 'write', arguments: { sql: 'DELETE FROM orders WHERE id = 1', expectedRows: 1 } };
    input.end(`${JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params })}\n`);
    assert.equal(await running, 0);
    assert.deepEqual(
      created.map(({ registration }) => registration.auth.user.env),
      ['SQL_READER_USER', 'SQL_WRITER_USER'],
    );
    assert.deepEqual(created[0].executor.calls, []);
    assert.deepEqual(created[1].executor.calls, []);
    const [response] = Buffer.concat(chunks).toString('utf8').trim().split('\n').map((line) => JSON.parse(line));
    assert.equal(response.result.structuredContent.code, 'audit-unavailable');
  });

  it('routes a --write registration\'s write on a local environment to the executor bound to the write principal, never the read one', async () => {
    const params = { name: 'write', arguments: { sql: 'DELETE FROM orders WHERE id = 1', expectedRows: 1 } };
    const { created, responses } = await runMain(['--config', localWriteConfig(), '--environment', 'local', '--write'], [{ jsonrpc: '2.0', id: 1, method: 'tools/call', params }], projectDir);
    assert.deepEqual(created.map(({ registration }) => registration.auth.user.env), ['SQL_READER_USER', 'SQL_WRITER_USER']);
    assert.deepEqual(created[0].executor.calls, []);
    assert.equal(created[1].executor.calls.length, 1);
    assert.equal(created[1].executor.calls[0].method, 'write');
    assert.equal(created[1].executor.calls[0].request.sql, 'DELETE TOP (2) FROM orders WHERE id = 1\n;');
    assert.equal(JSON.parse(responses[0].result.content[0].text).outcome, 'committed');
  });

  it('gives a registration without --write no write executor, so its write tool refuses', async () => {
    const created = [];
    const input = new PassThrough();
    const output = new PassThrough();
    const chunks = [];
    output.on('data', (chunk) => chunks.push(chunk));
    const running = main({
      argv: ['--config', fixture('valid-write.json'), '--environment', 'local'],
      createExecutor: (registration) => {
        created.push(registration);
        return fakeExecutor();
      },
      input,
      output,
      projectDir,
    });
    const params = { name: 'write', arguments: { sql: 'DELETE FROM orders WHERE id = 1', expectedRows: 1 } };
    input.end(`${JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params })}\n`);
    assert.equal(await running, 0);
    await settle();
    assert.equal(created.length, 1);
    assert.equal(JSON.parse(Buffer.concat(chunks).toString('utf8')).result.content[0].text.split('\n')[0], WRITE_NOT_OPTED_IN);
  });

  it('refuses a missing --environment and any other argument', () => {
    assert.throws(() => parseRegistrationArgs(['--config', '/etc/sql.json']), (e) => e instanceof UsageError && /--environment is required/.test(e.message));
    assert.throws(() => parseRegistrationArgs(['--config', 'a', '--environment', 'b', '--server', 'c']), UsageError);
    assert.throws(() => parseRegistrationArgs(['--config', 'a', '--environment', 'b', 'extra']), UsageError);
  });

  it('binds one environment, its database allow-list and its limits', () => {
    const registration = bindRegistration(loadConfig(fixture('valid-entra.json'), { projectDir }), 'shared-dev');
    assert.deepEqual(registration.databases, ['app']);
    assert.equal(registration.server, 'example-dev.database.windows.net');
    assert.equal(registration.limits.rowCap, 200);
  });

  it('refuses an environment the config does not name', () => {
    const config = loadConfig(fixture('valid-entra.json'), { projectDir });
    assert.throws(() => bindRegistration(config, 'prod'), (e) => e instanceof ConfigError && /it names: shared-dev/.test(e.message));
  });

  it('serves no environment when the registration cannot bind, naming the reason on stderr and in every call, with no executor', async () => {
    const stderr = new PassThrough();
    let text = '';
    stderr.on('data', (chunk) => {
      text += chunk;
    });
    const input = new PassThrough();
    const output = new PassThrough();
    const chunks = [];
    output.on('data', (chunk) => chunks.push(chunk));
    const created = [];
    const running = main({
      argv: ['--config', fixture('valid-entra.json'), '--environment', 'prod'],
      createExecutor: (registration) => created.push(registration),
      input,
      output,
      stderr,
      projectDir,
    });
    input.end(`${JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'query', arguments: { sql: 'SELECT 1 AS one' } } })}\n`);
    assert.equal(await running, 0);
    await settle();
    assert.match(text, /--environment prod is not in the config/);
    const { result } = JSON.parse(Buffer.concat(chunks).toString('utf8'));
    assert.equal(result.isError, true);
    assert.equal(result.structuredContent.code, 'config-invalid');
    assert.match(result.content[0].text, /valid-entra\.json is not in force: --environment prod is not in the config/);
    assert.deepEqual(created, []);
  });

  it('exits 2 on a usage error: a missing --config or --environment', async () => {
    for (const argv of [['--environment', 'local'], ['--config', fixture('valid-entra.json')], ['--config', fixture('valid-entra.json'), '--environment', 'shared-dev', '--data-dir', 'relative']]) {
      const stderr = new PassThrough();
      assert.equal(await main({ argv, stderr, projectDir }), 2);
    }
  });

  it('serves the bound allow-list over stdio and closes the executor when input ends', async () => {
    const executor = fakeExecutor();
    let closed = false;
    executor.close = async () => {
      closed = true;
    };
    const input = new PassThrough();
    const output = new PassThrough();
    const chunks = [];
    output.on('data', (chunk) => chunks.push(chunk));
    const running = main({
      argv: ['--config', fixture('valid-entra.json'), '--environment', 'shared-dev'],
      createExecutor: () => executor,
      input,
      output,
      projectDir,
    });
    input.end(`${JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'list_objects', arguments: {} } })}\n`);
    assert.equal(await running, 0);
    await settle();
    assert.equal(closed, true);
    assert.deepEqual(executor.calls, [{ method: 'listObjects', request: { database: 'app' } }]);
    assert.equal(JSON.parse(Buffer.concat(chunks).toString('utf8')).result.isError, false);
  });
});

describe('the refusal text', () => {
  const config = {
    environments: {
      alpha: { server: 'localhost', databases: DATABASES, auth: READER, write: { auth: WRITER, maxRows: 5 } },
      beta: { server: 'localhost', databases: ['app'], auth: READER },
    },
  };
  const served = (name, write, change = (binding) => binding) => [name, { binding: change(bindRegistration(config, name, { write })), executor: fakeExecutor(), writeExecutor: fakeExecutor() }];
  const twoEnvironments = (write) => ({ write, environments: new Map([served('alpha', write), served('beta', false)]) });
  const brokenMatcher = {
    write: false,
    environments: new Map([
      served('alpha', false, (binding) => ({
        ...binding,
        allows: () => {
          throw new Error('matcher fault');
        },
      })),
    ]),
  };
  const alphaWith = (change) => ({ write: true, environments: new Map([served('alpha', true, change)]) });
  /** Local, so a write needs no audit sink and reaches the token check, which runs after the audit checks. */
  const confirming = (fields = {}) => alphaWith((binding) => ({ ...binding, local: true, write: { ...binding.write, confirmAbove: 0, ...fields } }));
  const DELETE_ONE = { sql: 'DELETE FROM orders WHERE id = 1', expectedRows: 1, environment: 'alpha', database: 'app' };
  /** A token preview_write issued for DELETE_ONE with a 1 ms lifetime, past it. */
  const expiredToken = async () => {
    const state = confirming({ previewTokenLifetimeMs: 1 });
    const { result } = await createServer({ state }).handle({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'preview_write', arguments: { ...DELETE_ONE, name: 'orders' } } });
    await new Promise((resolve) => setTimeout(resolve, 5));
    return { state, args: { ...DELETE_ONE, previewToken: JSON.parse(result.content[0].text).previewToken } };
  };
  const SCRIPT = { scriptText: 'UPDATE orders SET n = 1;', environment: 'alpha', database: 'app' };
  /**
   * The state of a script-capable stack and the arguments of one script call; with commits, a dry
   * run issues the token first and that many commits present it, and expire runs its lifetime out.
   */
  const scripted = async (options = {}, args = {}, { commits, expire = false } = {}) => {
    const s = scriptStack(options);
    const state = { write: true, environments: s.served };
    if (commits === undefined) return { state, args: { ...SCRIPT, ...args } };
    const server = createServer({ state, clock: options.clock });
    const dry = await server.handle({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'script_dry_run', arguments: SCRIPT } });
    const { token } = JSON.parse(dry.result.content[0].text);
    for (let i = 0; i < commits; i += 1) await server.handle({ jsonrpc: '2.0', id: 2, method: 'tools/call', params: { name: 'script_commit', arguments: { ...SCRIPT, token } } });
    if (expire) options.clock.advance(SCRIPT_TOKEN_LIFETIME_MS);
    return { state, clock: options.clock, args: { ...SCRIPT, token, ...args } };
  };
  const CASES = [
    ['audit-unavailable', twoEnvironments(true), 'write', DELETE_ONE],
    ['client-not-accepted', alphaWith((binding) => ({ ...binding, acceptedClients: ['listed-client'] })), 'write', DELETE_ONE],
    ['preview-token-required', confirming(), 'write', DELETE_ONE],
    ['preview-token-mismatch', confirming(), 'write', { ...DELETE_ONE, previewToken: 'never-issued' }],
    ['preview-token-expired', undefined, 'write', expiredToken],
    ['config-invalid', { failure: 'no environment is served: the config c.json is not in force: bad', environments: new Map() }, 'query', { sql: 'SELECT 1 AS one' }],
    ['environment-required', twoEnvironments(false), 'query', { sql: 'SELECT 1 AS one' }],
    ['environment-not-allowed', twoEnvironments(false), 'query', { sql: 'SELECT 1 AS one', environment: 'gamma' }],
    ['environment-closed', { ...twoEnvironments(false), closed: new Map([['gamma', 'a config reload closed it']]) }, 'query', { sql: 'SELECT 1 AS one', environment: 'gamma' }],
    ['project-not-allowed', alphaWith((binding) => ({ ...binding, allowedProjectRoots: ['/nowhere'] })), 'query', { sql: 'SELECT 1 AS one', environment: 'alpha' }],
    ['database-required', twoEnvironments(true), 'write', { sql: 'DELETE FROM orders WHERE id = 1', expectedRows: 1, environment: 'alpha' }],
    ['database-not-allowed', twoEnvironments(false), 'list_objects', { environment: 'alpha', database: 'master' }],
    ['write-not-opted-in', twoEnvironments(false), 'write', { sql: 'DELETE FROM orders WHERE id = 1', expectedRows: 1, environment: 'alpha', database: 'app' }],
    ['expected-rows-above-max', twoEnvironments(true), 'write', { sql: 'DELETE FROM orders', expectedRows: 6, environment: 'alpha', database: 'app' }],
    ['statement-refused', twoEnvironments(false), 'query', { sql: 'DELETE FROM orders', environment: 'beta' }],
    ['statement-too-long', alphaWith((binding) => ({ ...binding, limits: { ...binding.limits, maxStatementChars: 8 } })), 'query', { sql: 'SELECT 1 AS one', environment: 'alpha', database: 'app' }],
    ['invalid-arguments', twoEnvironments(false), 'describe_object', { environment: 'beta', server: 'other-host', name: 'orders' }],
    ['policy-error', brokenMatcher, 'preview_write', { name: 'orders', database: 'app' }],
    ['config-fingerprint-mismatch', fromFakeFile(FILE_CONFIG), 'apply_config', { configText: JSON.stringify(FILE_CONFIG), expectedFingerprint: 'sha256:not-the-file' }],
    [
      'config-widening',
      undefined,
      'apply_config',
      () => {
        const state = fromFakeFile(FILE_CONFIG);
        const auth = { ...READER, password: { command: ['/bin/sh', '-c', 'echo pw'] } };
        const configText = JSON.stringify({ ...FILE_CONFIG, environments: { alpha: { ...FILE_CONFIG.environments.alpha, auth } } });
        return { state, args: { configText, expectedFingerprint: state.peek().config.fingerprint() } };
      },
    ],
    ['scripts-not-opted-in', undefined, 'script_dry_run', () => scripted({ environments: { alpha: { local: true } } })],
    ['script-refused', undefined, 'script_dry_run', () => scripted({}, { scriptText: 'USE shop_west' })],
    ['script-token-unknown', undefined, 'script_commit', () => scripted({}, { token: 'never-issued' })],
    ['script-token-reused', undefined, 'script_commit', () => scripted({}, {}, { commits: 1 })],
    ['script-token-mismatch', undefined, 'script_commit', () => scripted({}, { scriptText: 'UPDATE orders SET n = 9;' }, { commits: 0 })],
    ['script-token-expired', undefined, 'script_commit', () => scripted({ clock: createFakeClock() }, {}, { commits: 0, expire: true })],
  ];

  it('covers every refusal code', () => {
    assert.deepEqual(CASES.map(([code]) => code).sort(), Object.keys(REFUSALS).sort());
  });

  for (const [code, given, tool, made] of CASES) {
    for (const modern of [true, false]) {
      it(`ends the refusal text with its fields as one JSON line: ${code} from ${tool} (${modern ? PROTOCOL_VERSION : LEGACY_PROTOCOL_VERSION})`, async () => {
        const { state, args, clock } = typeof made === 'function' ? await made() : { state: given, args: made };
        const server = createServer({ state, ...(clock === undefined ? {} : { clock }) });
        const { result } = await server.handle({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: tool, arguments: args, ...(modern ? { _meta: modernMeta } : {}) } });
        assert.equal(result.isError, true);
        const { message, ...fields } = result.structuredContent;
        assert.equal(fields.code, code);
        assert.equal(fields.next, REFUSALS[code]);
        const lines = result.content[0].text.split('\n');
        assert.equal(lines.length, 2);
        assert.equal(lines[0], message);
        assert.deepEqual(JSON.parse(lines[1]), fields);
      });
    }
  }

  it('names the resolved environment in the refusal text line', async () => {
    const server = createServer({ state: twoEnvironments(false) });
    const { result } = await server.handle({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'query', arguments: { sql: 'DELETE FROM orders', environment: 'beta' } } });
    assert.deepEqual(JSON.parse(result.content[0].text.split('\n')[1]), { code: 'statement-refused', environment: 'beta', next: REFUSALS['statement-refused'] });
  });
});

describe('the success encoding', () => {
  it('returns a successful result as its JSON text only, with no structuredContent', async () => {
    const executor = fakeExecutor();
    executor.query = async () => ({ columns: ['one'], rows: [[1]], rowCount: 1, truncated: false });
    const server = createServer({ state: oneEnvironment({ executor }) });
    for (const params of [{ _meta: modernMeta }, {}]) {
      const { result } = await server.handle({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'query', arguments: { sql: 'SELECT 1 AS one' }, ...params } });
      assert.equal(result.isError, false);
      assert.equal(Object.hasOwn(result, 'structuredContent'), false);
      assert.deepEqual(result.content, [{ type: 'text', text: result.content[0].text }]);
      assert.deepEqual(JSON.parse(result.content[0].text), { columns: ['one'], rows: [[1]], rowCount: 1, truncated: false });
    }
  });
});
