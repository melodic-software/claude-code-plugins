// test-scope: plugins/sql-server/.claude-plugin/plugin.json
// test-scope: plugins/sql-server/skills/**
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { PassThrough } from 'node:stream';
import { after, describe, it } from 'node:test';
import { createFakeDriver } from '../../src/adapters/driver/fake.mjs';
import { createTediousExecutor, main } from '../../src/main.mjs';

const projectDir = mkdtempSync(join(tmpdir(), 'sql-server-project-'));
const configDir = mkdtempSync(join(tmpdir(), 'sql-server-config-'));
const auditDir = mkdtempSync(join(tmpdir(), 'sql-server-audit-allow-list-'));
after(() => {
  rmSync(projectDir, { recursive: true, force: true });
  rmSync(configDir, { recursive: true, force: true });
  rmSync(auditDir, { recursive: true, force: true });
});

const reader = { type: 'sql-login', user: { env: 'TEST_READER_USER' }, password: { env: 'TEST_READER_PASSWORD' } };
const writer = { type: 'sql-login', user: { env: 'TEST_WRITER_USER' }, password: { env: 'TEST_WRITER_PASSWORD' } };
const env = { TEST_READER_USER: 'reader', TEST_READER_PASSWORD: 'p1', TEST_WRITER_USER: 'writer', TEST_WRITER_PASSWORD: 'p2' };

function writeConfig(name, config) {
  const path = join(configDir, name);
  writeFileSync(path, JSON.stringify(config));
  return path;
}

const TWO_ENVIRONMENTS = writeConfig('two.json', {
  schemaVersion: 1,
  audit: { dir: auditDir },
  environments: {
    alpha: { server: 'localhost', databases: ['app'], auth: reader, write: { auth: writer } },
    beta: { server: 'localhost', databases: ['shop_*', 'reporting'], defaultDatabase: 'reporting', auth: reader, write: { auth: writer } },
    gamma: { server: 'localhost', databases: ['app'], auth: reader },
  },
});

/**
 * Runs main over stdio with a fake driver and sends each call, a [tool, arguments] pair or
 * 'tools/list'. Returns the answers in order, the connections opened and their driver configs.
 */
async function serve(argv, calls) {
  const fake = createFakeDriver({
    answer: (sql, { batch }) => {
      if (batch) return undefined;
      if (/dm_exec_describe_first_result_set/.test(sql)) {
        return [{ ordinal: 1, name: 'id', systemType: 'int', userTypeSchema: null, userTypeName: null, errorNumber: null, errorMessage: null }];
      }
      return [{ one: 1 }];
    },
  });
  const loaded = await fake.load();
  const connectionConfigs = [];
  const driver = {
    ...loaded,
    Connection: class extends loaded.Connection {
      constructor(config) {
        super(config);
        connectionConfigs.push(config);
      }
    },
  };
  const input = new PassThrough();
  const output = new PassThrough();
  const stderr = new PassThrough();
  const chunks = [];
  output.on('data', (chunk) => chunks.push(chunk));
  const running = main({
    argv,
    createExecutor: (registration) => createTediousExecutor(registration, { driver, env }),
    input,
    output,
    stderr,
    projectDir,
    ownerOnly: { protectDirectory: async () => {}, protectFile: async () => {} },
  });
  const lines = calls.map((call, i) =>
    JSON.stringify(
      call === 'tools/list'
        ? { jsonrpc: '2.0', id: i + 1, method: 'tools/list' }
        : { jsonrpc: '2.0', id: i + 1, method: 'tools/call', params: { name: call[0], arguments: call[1] } },
    ),
  );
  input.end(`${lines.join('\n')}\n`);
  const code = await running;
  await new Promise((resolve) => setImmediate(resolve));
  const answers = Buffer.concat(chunks)
    .toString('utf8')
    .trimEnd()
    .split('\n')
    .map((line) => JSON.parse(line))
    .sort((a, b) => a.id - b.id)
    .map((response) => response.result);
  return { code, answers, connects: fake.connects(), connectionConfigs };
}

const both = ['--config', TWO_ENVIRONMENTS, '--environment', 'alpha', '--environment', 'beta'];

describe('a registration serving two environments', () => {
  it('refuses an environment outside the allow-list before any connection opens', async () => {
    const { answers, connects } = await serve(both, [['query', { sql: 'SELECT 1 AS one', environment: 'gamma' }]]);
    assert.equal(answers[0].isError, true);
    assert.equal(answers[0].structuredContent?.code, 'environment-not-allowed');
    assert.match(answers[0].content[0].text, /alpha, beta/);
    assert.equal(connects, 0);
  });

  it('refuses a database outside the named environment\'s patterns before any connection opens', async () => {
    const { answers, connects } = await serve(both, [
      ['query', { sql: 'SELECT 1 AS one', environment: 'beta', database: 'app' }],
      ['list_objects', { environment: 'beta', database: 'shopping' }],
    ]);
    for (const answer of answers) {
      assert.equal(answer.isError, true);
      assert.equal(answer.structuredContent?.code, 'database-not-allowed');
      assert.equal(answer.structuredContent?.environment, 'beta');
    }
    assert.equal(connects, 0);
  });

  it('refuses an omitted environment on every data tool, naming the allowed set, before any connection opens', async () => {
    const { answers, connects } = await serve([...both, '--write'], [
      ['query', { sql: 'SELECT 1 AS one' }],
      ['list_objects', {}],
      ['describe_object', { name: 'orders' }],
      ['preview_write', { name: 'orders' }],
      ['write', { sql: 'DELETE FROM orders WHERE id = 1', expectedRows: 1, database: 'app' }],
    ]);
    for (const answer of answers) {
      assert.equal(answer.isError, true);
      assert.equal(answer.structuredContent?.code, 'environment-required');
      assert.match(answer.content[0].text, /alpha, beta/);
    }
    assert.equal(connects, 0);
  });

  it('runs two consecutive calls in different environments and databases from one process', async () => {
    const { code, answers, connects } = await serve(both, [
      ['query', { sql: 'SELECT 1 AS one', environment: 'alpha' }],
      ['query', { sql: 'SELECT 1 AS one', environment: 'beta', database: 'shop_east' }],
      ['query', { sql: 'SELECT 1 AS one', environment: 'beta' }],
    ]);
    assert.equal(code, 0);
    assert.deepEqual(
      answers.map((answer) => answer.isError),
      [false, false, false],
    );
    assert.equal(connects, 3);
  });

  it('refuses a write with no database when the environment allows more than one, before any connection opens', async () => {
    const { answers, connects } = await serve([...both, '--write'], [
      ['write', { sql: 'DELETE FROM orders WHERE id = 1', expectedRows: 1, environment: 'beta' }],
    ]);
    assert.equal(answers[0].structuredContent?.code, 'database-required');
    assert.equal(connects, 0);
  });

  it('runs a write with no database when the environment allows exactly one', async () => {
    const { answers, connects } = await serve([...both, '--write'], [
      ['write', { sql: 'DELETE FROM orders WHERE id = 1', expectedRows: 1, environment: 'alpha' }],
    ]);
    assert.match(answers[0].content[0].text, /the write batch returned no verdict/, 'the fake driver answers with no verdict row');
    assert.equal(connects, 1);
  });

  it('on a --write registration, refuses a write to an environment with no write block, naming it, and still reads there', async () => {
    const { answers, connects } = await serve(['--config', TWO_ENVIRONMENTS, '--environment', 'alpha', '--environment', 'gamma', '--write'], [
      ['write', { sql: 'DELETE FROM orders WHERE id = 1', expectedRows: 1, environment: 'gamma' }],
    ]);
    assert.equal(answers[0].structuredContent?.code, 'write-not-opted-in');
    assert.equal(answers[0].structuredContent?.environment, 'gamma');
    assert.match(answers[0].content[0].text, /^environment gamma has no write block/);
    assert.equal(connects, 0);
    const read = await serve(['--config', TWO_ENVIRONMENTS, '--environment', 'gamma', '--write'], [['query', { sql: 'SELECT 1 AS one' }]]);
    assert.equal(read.answers[0].isError, false);
  });

  it('describes each allowed environment with its patterns, modes and limits in force, without connecting', async () => {
    const inForce = {
      limits: { requestTimeoutMs: 30_000, wallClockMs: 45_000, lockTimeoutMs: 5_000, rowCap: 1_000, maxResultChars: 50_000, deadlockPriority: 'LOW', maxDop: null, maxGrantPercent: null, maxQueue: null, maxInFlight: null, maxStatementChars: null },
      connection: { encrypt: 'mandatory', trustServerCertificate: false, hostNameInCertificate: null, caFile: false, connectTimeoutMs: 15_000, poolMax: 2, idleTimeoutMs: 120_000, maxLifetimeMs: 300_000 },
    };
    const { answers, connects } = await serve([...both, '--write'], [['describe_environments', {}]]);
    assert.equal(answers[0].isError, false);
    assert.deepEqual(JSON.parse(answers[0].content[0].text), {
      environments: [
        {
          environment: 'alpha',
          databases: ['app'],
          defaultDatabase: 'app',
          readMode: 'read-only-principal',
          local: false,
          expect: null,
          read: { validate: true },
          write: { enabled: true, mode: null, maxRows: null, limits: { requestTimeoutMs: 30_000, lockTimeoutMs: 5_000, wallClockMs: 45_000 } },
          scripts: { mode: 'off' },
          limits: inForce.limits,
          connection: inForce.connection,
        },
        {
          environment: 'beta',
          databases: ['shop_*', 'reporting'],
          defaultDatabase: 'reporting',
          readMode: 'read-only-principal',
          local: false,
          expect: null,
          read: { validate: true },
          write: { enabled: true, mode: null, maxRows: null, limits: { requestTimeoutMs: 30_000, lockTimeoutMs: 5_000, wallClockMs: 45_000 } },
          scripts: { mode: 'off' },
          limits: inForce.limits,
          connection: inForce.connection,
        },
      ],
      fingerprint: `sha256:${createHash('sha256').update(readFileSync(TWO_ENVIRONMENTS)).digest('hex')}`,
    });
    assert.equal(connects, 0);
  });
});

describe('an environment with expect and write.mode off', () => {
  const GUARDED = writeConfig('guarded.json', {
    schemaVersion: 1,
    environments: {
      ledger: {
        server: 'db.example.test',
        databases: ['ledger'],
        auth: reader,
        expect: { serverName: 'ledger-host', engineEdition: 5 },
        write: { auth: writer, mode: 'off', maxRows: 10 },
      },
    },
  });

  it('is described with its expected identity and as taking no writes', async () => {
    const { answers } = await serve(['--config', GUARDED, '--environment', 'ledger', '--write'], [['describe_environments', {}]]);
    const [described] = JSON.parse(answers[0].content[0].text).environments;
    assert.deepEqual(described.expect, { serverName: 'ledger-host', engineEdition: 5 });
    assert.deepEqual(described.write, { enabled: false, mode: 'off', maxRows: 10, limits: { requestTimeoutMs: 30_000, lockTimeoutMs: 5_000, wallClockMs: 45_000 } });
  });

  it('refuses a write on a --write registration before any connection opens', async () => {
    const { answers, connects } = await serve(['--config', GUARDED, '--environment', 'ledger', '--write'], [
      ['write', { sql: 'DELETE FROM entries WHERE id = 1', expectedRows: 1 }],
    ]);
    assert.equal(answers[0].structuredContent?.code, 'write-not-opted-in');
    assert.match(answers[0].content[0].text, /environment ledger has write\.mode off/);
    assert.equal(connects, 0);
  });
});

describe('tools/list', () => {
  const DISJOINT = writeConfig('disjoint.json', {
    schemaVersion: 1,
    environments: {
      alpha: { server: 'localhost', databases: ['app'], auth: reader, write: { auth: writer } },
      delta: { server: 'db.example.test', port: 14330, databases: ['ledger_*'], defaultDatabase: 'ledger_main', auth: reader, limits: { rowCap: 7 } },
    },
  });

  it('serializes byte for byte the same across disjoint allow-lists, with and without --write, and with no config in force', async () => {
    const lists = [];
    for (const argv of [
      ['--config', DISJOINT, '--environment', 'alpha'],
      ['--config', DISJOINT, '--environment', 'alpha', '--write'],
      ['--config', DISJOINT, '--environment', 'delta'],
      ['--config', TWO_ENVIRONMENTS, '--environment', 'beta', '--environment', 'alpha', '--write'],
      ['--config', join(configDir, 'missing.json'), '--environment', 'alpha'],
    ]) {
      const { answers } = await serve(argv, ['tools/list']);
      lists.push(JSON.stringify(answers[0].tools));
    }
    assert.equal(new Set(lists).size, 1);
    assert.match(lists[0], /"describe_environments"/);
  });
});

describe('a config that cannot be loaded at first start', () => {
  const invalid = writeConfig('invalid.json', { schemaVersion: 1, environments: { alpha: { server: 'localhost', databases: ['app'], auth: reader, readOnly: true } } });
  const unparsable = join(configDir, 'unparsable.json');
  writeFileSync(unparsable, '{ "schemaVersion": 1, ');
  const directory = join(configDir, 'directory.json');
  mkdirSync(directory, { recursive: true });
  const calls = [
    ['describe_environments', {}],
    ['query', { sql: 'SELECT 1 AS one' }],
    ['list_objects', {}],
    ['describe_object', { name: 'orders' }],
    ['preview_write', { name: 'orders' }],
    ['write', { sql: 'DELETE FROM orders WHERE id = 1', expectedRows: 1 }],
  ];
  const cases = [
    ['missing', join(configDir, 'missing.json'), /missing\.json is not in force: cannot read --config/],
    ['a directory', directory, /directory\.json is not in force: cannot read --config .*: EISDIR/],
    ['unparsable', unparsable, /unparsable\.json is not in force: cannot parse --config .* it is not valid JSON/],
    ['invalid', invalid, /invalid\.json is not in force: the config does not match config\.v1\.schema\.json: \/environments\/alpha\/readOnly: unknown property/],
  ];

  for (const [label, path, reason] of cases) {
    it(`starts with no environment when ${label}, and every tool refuses naming the file and the first problem, with no connection`, async () => {
      const { code, answers, connects } = await serve(['--config', path, '--environment', 'alpha', '--write'], calls);
      assert.equal(code, 0);
      assert.equal(answers.length, calls.length);
      for (const answer of answers) {
        assert.equal(answer.isError, true);
        assert.equal(answer.structuredContent.code, 'config-invalid');
        assert.match(answer.content[0].text, reason);
      }
      assert.equal(connects, 0);
    });
  }
});

describe('a local environment', () => {
  const LOCAL = writeConfig('local.json', {
    schemaVersion: 1,
    environments: {
      lab: {
        server: 'localhost',
        databases: ['app'],
        auth: reader,
        local: true,
        expect: { serverName: 'lab-host' },
        read: { validate: false },
        connection: { trustServerCertificate: true },
      },
      alpha: { server: 'localhost', databases: ['app'], auth: reader },
    },
  });

  it('with read.validate false sends a read the reject list would refuse, and trusts the certificate it was told to', async () => {
    const { answers, connectionConfigs } = await serve(['--config', LOCAL, '--environment', 'lab'], [['query', { sql: 'SELECT @@OPTIONS AS options' }]]);
    assert.equal(answers[0].isError, false);
    assert.equal(connectionConfigs[0].options.trustServerCertificate, true);
  });

  it('is the only kind whose reads skip the reject list or whose certificate goes unchecked', async () => {
    const { answers, connectionConfigs } = await serve(['--config', LOCAL, '--environment', 'alpha'], [
      ['query', { sql: 'SELECT @@OPTIONS AS options' }],
      ['query', { sql: 'SELECT 1 AS one' }],
    ]);
    assert.equal(answers[0].structuredContent.code, 'statement-refused');
    assert.equal(answers[1].isError, false);
    assert.equal(connectionConfigs[0].options.trustServerCertificate, undefined);
  });
});
