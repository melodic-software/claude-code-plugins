// test-scope: plugins/sql-server/.claude-plugin/plugin.json
import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
import { describe, it } from 'node:test';
import { COMMIT_BATCH, GUARD_REFUSALS, writeBatch } from '../../../src/features/write/sql.mjs';
import { WRITE_MAX_ROWS_CEILING } from '../../../src/kernel/config/semantics.mjs';
import { APP_NAME, TRANCOUNT_CHECK } from '../../../src/kernel/session/session.mjs';
import { createTediousExecutor } from '../../../src/main.mjs';

const tick = () => new Promise((resolve) => setImmediate(resolve));
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

const cancelError = () => Object.assign(new Error('Canceled.'), { code: 'ECANCEL' });

function fakeTedious({ answer = (request, connection) => connection.respond([{ one: 1 }]), batch = (request, connection) => connection.finish(), connectError } = {}) {
  const state = { trancount: 0, connections: [] };

  class Request extends EventEmitter {
    constructor(sql, callback) {
      super();
      this.sql = sql;
      this.callback = callback;
      this.parameters = {};
    }

    addParameter(name, type, value) {
      this.parameters[name] = { type, value };
    }
  }

  class Connection extends EventEmitter {
    constructor(config) {
      super();
      this.config = config;
      this.log = [];
      this.cancels = 0;
      this.closed = false;
      this.began = false;
      this.current = null;
      state.connections.push(this);
    }

    connect(callback) {
      setImmediate(() => callback(connectError ?? null));
    }

    execSqlBatch(request) {
      this.start(request, 'batch');
    }

    execSql(request) {
      this.start(request, 'execSql');
    }

    start(request, kind) {
      assert.equal(this.current, null, 'tedious runs one request at a time per connection');
      this.log.push({ kind, sql: request.sql, parameters: request.parameters });
      this.current = request;
      setImmediate(() => {
        if (request.sql === TRANCOUNT_CHECK) this.respond([{ trancount: state.trancount }]);
        else if (kind === 'batch') batch(request, this);
        else answer(request, this);
      });
    }

    respond(rows) {
      const request = this.current;
      const names = Object.keys(rows[0] ?? {});
      request.emit('columnMetadata', names.map((colName) => ({ colName })));
      for (const row of rows) {
        if (request.canceled) return;
        request.emit('row', names.map((colName) => ({ value: row[colName], metadata: { colName } })));
      }
      this.finish();
    }

    finish(error = null) {
      const request = this.current;
      if (!request) return;
      this.current = null;
      request.callback(error, 0);
    }

    cancel() {
      this.cancels += 1;
      if (!this.current) return false;
      this.current.canceled = true;
      setImmediate(() => this.finish(cancelError()));
      return true;
    }

    beginTransaction() {
      this.began = true;
    }

    close() {
      this.closed = true;
      this.emit('end');
    }
  }

  return { driver: { Connection, Request, TYPES: { NVarChar: 'NVarChar' } }, state };
}

function registration(overrides = {}) {
  return {
    environment: 'local',
    server: 'localhost',
    port: 1433,
    databases: ['app', 'reporting'],
    auth: { type: 'sql-login', user: { env: 'SQL_READER_USER' }, password: { env: 'SQL_READER_PASSWORD' } },
    limits: { requestTimeoutMs: 1_000, lockTimeoutMs: 2_500, rowCap: 100 },
    ...overrides,
  };
}

const env = { SQL_READER_USER: 'reader', SQL_READER_PASSWORD: 'secret-value' };

function setup({ fake = fakeTedious(), reg = registration(), ...options } = {}) {
  const executor = createTediousExecutor(reg, { driver: fake.driver, env, ...options });
  return { executor, state: fake.state };
}

const sqlOf = (connection) => connection.log.map((entry) => entry.sql);

describe('the per-call guards', () => {
  it('opens each call with IF @@TRANCOUNT > 0 ROLLBACK, before the statement', async () => {
    const { executor, state } = setup();
    await executor.query({ database: 'app', sql: 'SELECT 1 AS one' });
    const [guard, statement] = state.connections[0].log;
    assert.equal(guard.kind, 'batch');
    assert.match(guard.sql, /^IF @@TRANCOUNT > 0 ROLLBACK;/);
    assert.equal(statement.sql, 'SELECT 1 AS one');
  });

  it('sets XACT_ABORT ON, READ COMMITTED and the configured LOCK_TIMEOUT in a plain batch', async () => {
    const { executor, state } = setup();
    await executor.query({ database: 'app', sql: 'SELECT 1 AS one' });
    const [guard] = state.connections[0].log;
    assert.equal(guard.kind, 'batch', 'a SET inside sp_executesql would revert when it returns');
    assert.match(guard.sql, /^SET XACT_ABORT ON;$/m);
    assert.match(guard.sql, /^SET TRANSACTION ISOLATION LEVEL READ COMMITTED;$/m);
    assert.match(guard.sql, /^SET LOCK_TIMEOUT 2500;$/m);
  });

  it('runs the statement in autocommit: no transaction opened and implicit transactions off', async () => {
    const { executor, state } = setup();
    await executor.query({ database: 'app', sql: 'SELECT 1 AS one' });
    const [connection] = state.connections;
    assert.equal(connection.began, false);
    assert.equal(connection.config.options.enableImplicitTransactions, false);
    assert.match(connection.log[0].sql, /^SET IMPLICIT_TRANSACTIONS OFF;$/m);
    assert.ok(sqlOf(connection).every((sql) => !/BEGIN\s+TRAN/i.test(sql)));
    assert.deepEqual(
      connection.log.map((entry) => entry.kind),
      ['batch', 'execSql', 'batch'],
    );
  });

  it('checks @@TRANCOUNT after the statement and reuses the connection when it is 0', async () => {
    const { executor, state } = setup();
    await executor.query({ database: 'app', sql: 'SELECT 1 AS one' });
    await executor.query({ database: 'app', sql: 'SELECT 2 AS two' });
    assert.equal(state.connections.length, 1);
    assert.equal(sqlOf(state.connections[0])[2], TRANCOUNT_CHECK);
    assert.equal(state.connections[0].closed, false);
  });

  it('discards the connection when @@TRANCOUNT is above 0 after the call', async () => {
    const { executor, state } = setup();
    state.trancount = 1;
    const result = await executor.query({ database: 'app', sql: 'SELECT 1 AS one' });
    assert.deepEqual(result.rows, [[1]]);
    assert.equal(state.connections[0].closed, true);
    state.trancount = 0;
    await executor.query({ database: 'app', sql: 'SELECT 1 AS one' });
    assert.equal(state.connections.length, 2);
  });
});

describe('the discard rule', () => {
  it('discards the connection after a timeout', async () => {
    const fake = fakeTedious({ answer: () => {} });
    const { executor, state } = setup({ fake, reg: registration({ limits: { requestTimeoutMs: 20, lockTimeoutMs: 0, rowCap: 10 } }) });
    await assert.rejects(executor.query({ database: 'app', sql: 'SELECT 1 AS one' }), /ran past the 20 ms request timeout/);
    assert.equal(state.connections[0].cancels, 1);
    assert.equal(state.connections[0].closed, true);
  });

  it('discards the connection after a cancel', async () => {
    const fake = fakeTedious({ answer: (request, connection) => connection.finish(cancelError()) });
    const { executor, state } = setup({ fake });
    await assert.rejects(executor.query({ database: 'app', sql: 'SELECT 1 AS one' }), { code: 'ECANCEL' });
    assert.equal(state.connections[0].closed, true);
  });

  it('discards the connection after an error, and the next call opens a fresh one', async () => {
    let fail = true;
    const fake = fakeTedious({
      answer: (request, connection) => (fail ? connection.finish(new Error("Invalid object name 'nope'.")) : connection.respond([{ one: 1 }])),
    });
    const { executor, state } = setup({ fake });
    await assert.rejects(executor.query({ database: 'app', sql: 'SELECT * FROM nope' }), /Invalid object name/);
    assert.equal(state.connections[0].closed, true);
    assert.ok(!sqlOf(state.connections[0]).includes(TRANCOUNT_CHECK));
    fail = false;
    await executor.query({ database: 'app', sql: 'SELECT 1 AS one' });
    assert.equal(state.connections.length, 2);
    assert.equal(state.connections[1].closed, false);
  });

  it('discards a connection the driver reported an error on, even after a clean call', async () => {
    const fake = fakeTedious({
      answer: (request, connection) => {
        connection.emit('error', new Error('socket hang up'));
        connection.respond([{ one: 1 }]);
      },
    });
    const { executor, state } = setup({ fake });
    await executor.query({ database: 'app', sql: 'SELECT 1 AS one' });
    assert.equal(state.connections[0].closed, true);
  });
});

describe('the pool', () => {
  it('opens at most two connections and queues a third call until one is free', async () => {
    const pending = [];
    const fake = fakeTedious({ answer: (request, connection) => pending.push(() => connection.respond([{ one: 1 }])) });
    const { executor, state } = setup({ fake });
    const calls = [1, 2, 3].map(() => executor.query({ database: 'app', sql: 'SELECT 1 AS one' }));
    while (pending.length < 2) await tick();
    await tick();
    assert.equal(state.connections.length, 2);
    pending.shift()();
    while (pending.length < 2) await tick();
    pending.splice(0).forEach((respond) => respond());
    await Promise.all(calls);
    assert.equal(state.connections.length, 2);
  });

  it('never hands out an idle connection the server has since ended', async () => {
    const { executor, state } = setup();
    await executor.query({ database: 'app', sql: 'SELECT 1 AS one' });
    state.connections[0].emit('end');
    await executor.query({ database: 'app', sql: 'SELECT 1 AS one' });
    assert.equal(state.connections.length, 2);
    assert.equal(state.connections[0].log.length, 3, 'the ended connection ran nothing more');
  });

  it('closes a connection once it has sat idle', async () => {
    const { executor, state } = setup({ idleTimeoutMs: 10 });
    await executor.query({ database: 'app', sql: 'SELECT 1 AS one' });
    assert.equal(state.connections[0].closed, false);
    await sleep(40);
    assert.equal(state.connections[0].closed, true);
  });

  it('opens a connection per database and closes every idle one on close', async () => {
    const { executor, state } = setup();
    await executor.query({ database: 'app', sql: 'SELECT 1 AS one' });
    await executor.query({ database: 'reporting', sql: 'SELECT 1 AS one' });
    assert.deepEqual(
      state.connections.map((connection) => connection.config.options.database),
      ['app', 'reporting'],
    );
    await executor.close();
    assert.ok(state.connections.every((connection) => connection.closed));
  });

  it('marks every session with the agent application name', async () => {
    const { executor, state } = setup();
    await executor.query({ database: 'app', sql: 'SELECT 1 AS one' });
    assert.equal(state.connections[0].config.options.appName, APP_NAME);
    assert.match(APP_NAME, /agent/);
  });
});

describe('auth', () => {
  it('sql-login reads the user and password from the named environment variables', async () => {
    const { executor, state } = setup();
    await executor.query({ database: 'app', sql: 'SELECT 1 AS one' });
    assert.deepEqual(state.connections[0].config.authentication, {
      type: 'default',
      options: { userName: 'reader', password: 'secret-value' },
    });
    assert.equal(state.connections[0].config.server, 'localhost');
    assert.equal(state.connections[0].config.options.port, 1433);
  });

  it('passes a named instance with a configured port as that port, with no instance lookup', async () => {
    const { executor, state } = setup({ reg: registration({ server: 'db-host\\READER' }) });
    await executor.query({ database: 'app', sql: 'SELECT 1 AS one' });
    const { config } = state.connections[0];
    assert.equal(config.server, 'db-host');
    assert.equal(config.options.port, 1433);
    assert.equal(Object.hasOwn(config.options, 'instanceName'), false);
  });

  it('sql-login names a missing variable, never a value, and opens no connection', async () => {
    const fake = fakeTedious();
    const executor = createTediousExecutor(registration(), { driver: fake.driver, env: { SQL_READER_USER: 'reader' } });
    await assert.rejects(executor.query({ database: 'app', sql: 'SELECT 1 AS one' }), /SQL_READER_PASSWORD is not set/);
    assert.equal(fake.state.connections.length, 0);
  });

  it('entra-default passes one token credential, built with the client id, to every connection', async () => {
    const built = [];
    const credential = { getToken: async () => ({ token: 't', expiresOnTimestamp: 0 }) };
    const { executor, state } = setup({
      reg: registration({ auth: { type: 'entra-default', clientId: '00000000-0000-0000-0000-000000000001' } }),
      createCredential: (clientId) => {
        built.push(clientId);
        return credential;
      },
    });
    await executor.query({ database: 'app', sql: 'SELECT 1 AS one' });
    await executor.query({ database: 'reporting', sql: 'SELECT 1 AS one' });
    assert.deepEqual(built, ['00000000-0000-0000-0000-000000000001']);
    for (const connection of state.connections) {
      assert.deepEqual(connection.config.authentication, { type: 'token-credential', options: { credential } });
    }
  });
});

describe('the request timeout and the row cap', () => {
  it('the request timeout cancels the request', async () => {
    const fake = fakeTedious({ answer: () => {} });
    const { executor, state } = setup({ fake, reg: registration({ limits: { requestTimeoutMs: 20, lockTimeoutMs: 0, rowCap: 10 } }) });
    await assert.rejects(executor.query({ database: 'app', sql: 'SELECT 1 AS one' }));
    assert.equal(state.connections[0].cancels, 1);
    assert.equal(state.connections[0].config.options.requestTimeout, 0, "the executor's timer owns the timeout");
  });

  it('the row cap cancels the request at the first row past it and returns the capped rows', async () => {
    const fake = fakeTedious({ answer: (request, connection) => connection.respond([1, 2, 3, 4, 5].map((n) => ({ n }))) });
    const { executor, state } = setup({ fake, reg: registration({ limits: { requestTimeoutMs: 1_000, lockTimeoutMs: 0, rowCap: 3 } }) });
    const result = await executor.query({ database: 'app', sql: 'SELECT n FROM t' });
    assert.deepEqual(result, { columns: ['n'], rows: [[1], [2], [3]], rowCount: 3, truncated: true });
    assert.equal(state.connections[0].cancels, 1);
    assert.equal(state.connections[0].closed, true, 'a cancelled connection is not reused');
  });

  it('a result of exactly the row cap is complete and cancels nothing', async () => {
    const fake = fakeTedious({ answer: (request, connection) => connection.respond([1, 2, 3].map((n) => ({ n }))) });
    const { executor, state } = setup({ fake, reg: registration({ limits: { requestTimeoutMs: 1_000, lockTimeoutMs: 0, rowCap: 3 } }) });
    const result = await executor.query({ database: 'app', sql: 'SELECT n FROM t' });
    assert.equal(result.truncated, false);
    assert.equal(state.connections[0].cancels, 0);
    assert.equal(state.connections[0].closed, false);
  });
});

describe('list_databases', () => {
  /** A server reporting edition, where the login may see every database, whose sys.databases shows each database the names listed for it. */
  const server = (edition, shows) =>
    fakeTedious({
      answer: (request, connection) => {
        if (/SERVERPROPERTY\('EngineEdition'\)/.test(request.sql)) connection.respond([{ engineEdition: edition, seesEvery: edition === 5 ? null : 1 }]);
        else if (/'CREATE DATABASE'/.test(request.sql)) connection.respond([{ createDatabase: 1, dbo: 1, dboSid: 1, databaseManager: 0, definitionReader: 0, inMaster: 1 }]);
        else connection.respond(shows[connection.config.options.database].map((name) => ({ name })));
      },
    });
  const databasesOf = (state) => state.connections.map((connection) => connection.config.options.database);

  it('reads sys.databases in the default database on SQL Server, inside the same guards, and opens nothing else', async () => {
    const { executor, state } = setup({ fake: server(3, { app: ['app', 'master', 'reporting', 'tempdb'] }) });
    assert.deepEqual(await executor.listDatabases({ database: 'app' }), { names: ['app', 'master', 'reporting', 'tempdb'], complete: true });
    assert.deepEqual(databasesOf(state), ['app']);
    const { log } = state.connections[0];
    assert.match(log[0].sql, /^IF @@TRANCOUNT > 0 ROLLBACK;/);
    assert.equal(log.at(-1).sql, TRANCOUNT_CHECK);
  });

  it('reads sys.databases in master on Azure SQL Database (engine edition 5)', async () => {
    const { executor, state } = setup({ fake: server(5, { app: ['app', 'master'], master: ['app', 'master', 'reporting'] }) });
    assert.deepEqual(await executor.listDatabases({ database: 'app' }), { names: ['app', 'master', 'reporting'], complete: true });
    assert.deepEqual(databasesOf(state), ['app', 'master']);
  });
});

describe('list_objects and describe_object', () => {
  it('list_objects passes each schema as its own parameter and runs inside the same guards', async () => {
    const fake = fakeTedious({
      answer: (request, connection) =>
        connection.respond(/SCHEMATA/.test(request.sql) ? [{ schema: 'dbo' }, { schema: 'sales' }] : [{ schema: 'dbo', name: 'orders', type: 'BASE TABLE' }]),
    });
    const { executor, state } = setup({ fake });
    const result = await executor.listObjects({ database: 'app', schemas: ['dbo', 'sales'] });
    assert.deepEqual(result, { schemas: ['dbo', 'sales'], objects: [{ schema: 'dbo', name: 'orders', type: 'BASE TABLE' }], truncated: false });
    const { log } = state.connections[0];
    assert.match(log[0].sql, /^IF @@TRANCOUNT > 0 ROLLBACK;/);
    assert.match(log[1].sql, /WHERE SCHEMA_NAME IN \(@schema0, @schema1\)/);
    const params = { schema0: { type: 'NVarChar', value: 'dbo' }, schema1: { type: 'NVarChar', value: 'sales' } };
    assert.deepEqual(log[1].parameters, params);
    assert.match(log[2].sql, /FROM INFORMATION_SCHEMA\.TABLES\s+WHERE TABLE_SCHEMA IN \(@schema0, @schema1\)/);
    assert.deepEqual(log[2].parameters, params);
    assert.equal(log.at(-1).sql, TRANCOUNT_CHECK);
  });

  it('list_objects with no schema sends no filter and no parameter', async () => {
    const fake = fakeTedious({ answer: (request, connection) => connection.respond([]) });
    const { executor, state } = setup({ fake });
    await executor.listObjects({ database: 'app' });
    const { log } = state.connections[0];
    for (const statement of [log[1], log[2]]) {
      assert.doesNotMatch(statement.sql, /WHERE/);
      assert.deepEqual(statement.parameters ?? {}, {});
    }
    assert.match(log[2].sql, /FROM INFORMATION_SCHEMA\.TABLES/);
  });

  it('describe_object returns columns, keys and indexes, with a null schema when none is given', async () => {
    const fake = fakeTedious({
      answer: (request, connection) => {
        if (/INFORMATION_SCHEMA\.COLUMNS/.test(request.sql)) connection.respond([{ name: 'id', type: 'int' }]);
        else if (/TABLE_CONSTRAINTS/.test(request.sql)) connection.respond([{ name: 'pk_orders', type: 'PRIMARY KEY', column: 'id' }]);
        else connection.respond([{ name: 'pk_orders', type: 'CLUSTERED', unique: true, column: 'id', included: false }]);
      },
    });
    const { executor, state } = setup({ fake });
    const result = await executor.describeObject({ database: 'app', name: 'orders' });
    assert.deepEqual(result.columns, [{ name: 'id', type: 'int' }]);
    assert.equal(result.keys[0].type, 'PRIMARY KEY');
    assert.equal(result.indexes[0].type, 'CLUSTERED');
    assert.deepEqual(state.connections[0].log[1].parameters, {
      schema: { type: 'NVarChar', value: null },
      name: { type: 'NVarChar', value: 'orders' },
    });
  });

  it('describe_object without a schema names every schema holding an ambiguous name', async () => {
    const fake = fakeTedious({
      answer: (request, connection) => connection.respond(/@schema IS NULL AND TABLE_NAME/.test(request.sql) ? [{ schema: 'billing' }, { schema: 'sales' }] : []),
    });
    const { executor } = setup({ fake });
    await assert.rejects(executor.describeObject({ database: 'app', name: 'orders' }), /named orders in schemas billing, sales; pass schema/);
  });

  it('describe_object refuses an object it cannot see', async () => {
    const fake = fakeTedious({ answer: (request, connection) => connection.respond([]) });
    const { executor } = setup({ fake });
    await assert.rejects(executor.describeObject({ database: 'app', schema: 'dbo', name: 'missing' }), /no table or view named dbo\.missing/);
  });
});

describe('the guarded write batch', () => {
  /** Answers the write batch with its verdict and the COMMIT round trip with whether it committed. */
  const verdict = (matched, affected) => (request, connection) => {
    if (/BEGIN TRANSACTION;/.test(request.sql)) connection.respond([{ matched, affected }]);
    else if (request.sql === COMMIT_BATCH) connection.respond([{ committed: matched }]);
    else connection.finish();
  };

  it('holds the INSTEAD OF check, BEGIN, the statement and the row-count check in one batch, without COMMIT', () => {
    const lines = writeBatch('DELETE TOP (2) FROM t WHERE id = 1;', 1, 'DELETE').split('\n');
    assert.equal(lines[0], 'DECLARE @affected bigint;');
    assert.match(lines[2], /te\.type_desc IN \(N'DELETE'\)\)$/);
    assert.match(lines[3], /^ {2}THROW 51010,/);
    assert.equal(lines[4], 'BEGIN TRANSACTION;');
    assert.equal(lines[5], 'DELETE TOP (2) FROM t WHERE id = 1;');
    assert.equal(lines[6], 'SET @affected = ROWCOUNT_BIG();', 'the count is read straight after the statement');
    assert.equal(lines[7], 'IF @affected <> 1 ROLLBACK TRANSACTION;');
    assert.equal(lines.filter((line) => /COMMIT/.test(line)).length, 0);
  });

  it('checks the INSTEAD OF triggers of every action a MERGE can take', () => {
    assert.match(writeBatch('MERGE TOP (2) INTO t USING s ON t.id = s.id WHEN MATCHED THEN DELETE;', 1, 'MERGE'), /IN \(N'INSERT', N'UPDATE', N'DELETE'\)/);
  });

  it('refuses an expected row count that is not an integer from 0 to the ceiling, before any SQL is built', () => {
    for (const expectedRows of [-1, 2.5, '1', Number.NaN, undefined, WRITE_MAX_ROWS_CEILING + 1, '1; DROP TABLE t']) {
      assert.throws(() => writeBatch('DELETE TOP (2) FROM t;', expectedRows, 'DELETE'), RangeError);
    }
    assert.match(writeBatch('DELETE TOP (1) FROM t;', 0, 'DELETE'), /IF @affected <> 0 ROLLBACK TRANSACTION;/);
    assert.match(writeBatch('DELETE TOP (1) FROM t;', WRITE_MAX_ROWS_CEILING, 'DELETE'), new RegExp(`IF @affected <> ${WRITE_MAX_ROWS_CEILING} ROLLBACK`));
  });

  it('refuses on any linked server, before the INSTEAD OF check and BEGIN, only for a write that runs without approval', () => {
    const unapproved = writeBatch('DELETE TOP (2) FROM t WHERE id = 1;', 1, 'DELETE', { unapproved: true }).split('\n');
    assert.equal(unapproved[1], 'IF EXISTS (SELECT 1 FROM sys.servers WHERE server_id <> 0)');
    assert.equal(unapproved[2], `  THROW ${GUARD_REFUSALS.linkedServer.number}, N'${GUARD_REFUSALS.linkedServer.text}', 1;`);
    assert.ok(unapproved.indexOf('BEGIN TRANSACTION;') > 2);
    assert.doesNotMatch(writeBatch('DELETE TOP (2) FROM t WHERE id = 1;', 1, 'DELETE'), /sys\.servers/);
  });

  it('sends the write batch, then COMMIT as its own round trip, as plain batches inside the per-call guards', async () => {
    const fake = fakeTedious({ batch: verdict(true, 2) });
    const { executor, state } = setup({ fake });
    const result = await executor.write({ database: 'app', sql: 'DELETE TOP (3) FROM t WHERE id < 3;', expectedRows: 2, kind: 'DELETE' });
    assert.deepEqual(result, { outcome: 'committed', rowCount: 2 });
    const { log } = state.connections[0];
    assert.match(log[0].sql, /^IF @@TRANCOUNT > 0 ROLLBACK;/);
    assert.deepEqual(log.slice(1, 3).map(({ kind, sql }) => [kind, sql]), [
      ['batch', writeBatch('DELETE TOP (3) FROM t WHERE id < 3;', 2, 'DELETE')],
      ['batch', COMMIT_BATCH],
    ]);
    assert.equal(log.at(-1).sql, TRANCOUNT_CHECK);
  });

  it('reports a count mismatch as rolled-back-count-mismatch naming both counts', async () => {
    const { executor } = setup({ fake: fakeTedious({ batch: verdict(false, 5) }) });
    const result = await executor.write({ database: 'app', sql: 'DELETE TOP (2) FROM t;', expectedRows: 1, kind: 'DELETE' });
    assert.equal(result.outcome, 'rolled-back-count-mismatch');
    assert.match(result.error.message, /rolled back: the statement affected 5 rows, not the expected 1/);
  });

  it('reports an unknown outcome when the batch returns no verdict', async () => {
    const { executor } = setup({ fake: fakeTedious({ batch: (request, connection) => (/BEGIN TRANSACTION;/.test(request.sql) ? connection.respond([]) : connection.finish()) }) });
    const result = await executor.write({ database: 'app', sql: 'DELETE TOP (2) FROM t;', expectedRows: 1, kind: 'DELETE' });
    assert.equal(result.outcome, 'unknown');
    assert.match(result.error.message, /returned no verdict/);
  });

  it('closes the connection when a transaction is still open after the batch', async () => {
    const fake = fakeTedious({ batch: verdict(true, 1) });
    fake.state.trancount = 1;
    const { executor, state } = setup({ fake });
    await executor.write({ database: 'app', sql: 'DELETE TOP (2) FROM t;', expectedRows: 1, kind: 'DELETE' });
    assert.equal(state.connections[0].closed, true);
  });
});

describe('preview_write', () => {
  const answer = (request, connection) => {
    if (/sys\.triggers/.test(request.sql)) {
      connection.respond([{ table: 'dbo.lines', name: 'tr_lines_audit', event: 'DELETE', insteadOf: false, disabled: false }]);
    } else {
      connection.respond([
        { depth: 0, table: 'dbo.orders', foreignKey: null, references: null, onDelete: null, onUpdate: null },
        { depth: 1, table: 'dbo.lines', foreignKey: 'fk_lines_orders', references: 'dbo.orders', onDelete: 'CASCADE', onUpdate: 'NO_ACTION' },
      ]);
    }
  };

  it('returns the target, the cascades it reaches and the triggers on each table', async () => {
    const { executor, state } = setup({ fake: fakeTedious({ answer }) });
    const result = await executor.previewWrite({ database: 'app', schema: 'dbo', name: 'orders' });
    assert.equal(result.table, 'dbo.orders');
    assert.deepEqual(result.cascades.map((row) => row.foreignKey), ['fk_lines_orders']);
    assert.deepEqual(result.triggers.map((row) => row.name), ['tr_lines_audit']);
    assert.equal(result.truncated, false);
    assert.deepEqual(state.connections[0].log[1].parameters, {
      schema: { type: 'NVarChar', value: 'dbo' },
      name: { type: 'NVarChar', value: 'orders' },
    });
  });

  it('refuses a table it cannot see', async () => {
    const { executor } = setup({ fake: fakeTedious({ answer: (request, connection) => connection.respond([]) }) });
    await assert.rejects(executor.previewWrite({ database: 'app', name: 'missing' }), /no table named missing that this login can see/);
  });
});
