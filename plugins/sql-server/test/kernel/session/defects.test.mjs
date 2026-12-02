// test-scope: plugins/sql-server/.claude-plugin/plugin.json
import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
import { describe, it } from 'node:test';
import { bindRegistration } from '../../../src/kernel/config/registration.mjs';
import { createTediousExecutor } from '../../../src/main.mjs';

const tick = () => new Promise((resolve) => setImmediate(resolve));

/** Resolves with how the promise settled, or with settled false once ms of real time pass first. */
function settleWithin(promise, ms) {
  const started = performance.now();
  let timer;
  const deadline = new Promise((resolve) => {
    timer = setTimeout(() => resolve({ settled: false }), ms);
  });
  const outcome = promise.then(
    (value) => ({ settled: true, value, elapsed: performance.now() - started }),
    (error) => ({ settled: true, error, elapsed: performance.now() - started }),
  );
  return Promise.race([outcome, deadline]).finally(() => clearTimeout(timer));
}

/**
 * A tedious-shaped module owned by this file. connect() calls back only when hangConnects is
 * false; a statement (execSql) waits until the test answers it; batches finish at once and the
 * @@TRANCOUNT probe reports 0. close() never reports the end of a connection whose connect hung.
 */
function ownTedious({ hangConnects = false } = {}) {
  const state = { connections: [], statements: [] };

  class Request extends EventEmitter {
    constructor(sql, callback) {
      super();
      this.sql = sql;
      this.callback = callback;
    }

    addParameter() {}
  }

  class Connection extends EventEmitter {
    constructor(config) {
      super();
      this.config = config;
      this.current = null;
      state.connections.push(this);
    }

    connect(callback) {
      if (hangConnects) return;
      setImmediate(() => callback(null));
    }

    execSqlBatch(request) {
      this.current = request;
      setImmediate(() => {
        if (/@@TRANCOUNT AS trancount/.test(request.sql)) {
          request.emit('columnMetadata', [{ colName: 'trancount' }]);
          request.emit('row', [{ value: 0, metadata: { colName: 'trancount' } }]);
        }
        this.current = null;
        request.callback(null, 0);
      });
    }

    execSql(request) {
      this.current = request;
      state.statements.push({ sql: request.sql, answer: () => this.answer(request) });
    }

    answer(request) {
      request.emit('columnMetadata', [{ colName: 'n' }]);
      request.emit('row', [{ value: 1, metadata: { colName: 'n' } }]);
      this.current = null;
      request.callback(null, 1);
    }

    cancel() {
      return false;
    }

    close() {
      if (hangConnects) return;
      setImmediate(() => this.emit('end'));
    }
  }

  return { module: { Connection, Request, TYPES: { NVarChar: 'NVarChar' } }, state };
}

const ENV = { DEFECT_USER: 'reader', DEFECT_PASSWORD: 'not-a-real-password' };

function binding(entry) {
  const config = {
    schemaVersion: 1,
    environments: {
      alpha: {
        server: 'localhost',
        port: 1433,
        databases: ['app', 'reporting'],
        auth: { type: 'sql-login', user: { env: 'DEFECT_USER' }, password: { env: 'DEFECT_PASSWORD' } },
        ...entry,
      },
    },
  };
  return bindRegistration(config, 'alpha');
}

describe('the queued-wait defect', () => {
  it('DEFECT-FIFO (a) a call queued behind two held slots fails in the queue phase within its budget', async () => {
    const budgetMs = 300;
    const toleranceMs = 250;
    const fake = ownTedious({ hangConnects: true });
    const executor = createTediousExecutor(binding({ limits: { requestTimeoutMs: budgetMs, wallClockMs: budgetMs, lockTimeoutMs: 100 } }), {
      driver: fake.module,
      env: ENV,
      maxConnections: 2,
    });
    const holders = [1, 2].map((n) => executor.query({ database: 'app', sql: `SELECT ${n} AS n` }).catch(() => {}));
    while (fake.state.connections.length < 2) await tick();
    const outcome = await settleWithin(executor.query({ database: 'app', sql: 'SELECT 3 AS n' }), budgetMs + toleranceMs);
    assert.ok(outcome.settled, `the queued call did not settle within its ${budgetMs} ms budget plus ${toleranceMs} ms`);
    assert.ok(outcome.error, 'the queued call should fail, not succeed, while both slots stay held');
    assert.ok(['busy', 'timeout'].includes(outcome.error.code), `outcome code ${outcome.error.code} is not busy or timeout`);
    assert.equal(outcome.error.phase, 'queue');
    assert.ok(outcome.elapsed <= budgetMs + toleranceMs, `settled after ${Math.round(outcome.elapsed)} ms`);
    assert.equal(fake.state.connections.length, 2, 'the queued call opened no connection');
    void holders;
  });

  it('DEFECT-FIFO (b) queued calls get slots in arrival order when slots free one at a time', async () => {
    const fake = ownTedious();
    const executor = createTediousExecutor(binding({ limits: { requestTimeoutMs: 5_000, wallClockMs: 5_000, lockTimeoutMs: 100 } }), {
      driver: fake.module,
      env: ENV,
      maxConnections: 2,
    });
    const calls = [executor.query({ database: 'app', sql: 'SELECT 1 AS n' }), executor.query({ database: 'app', sql: 'SELECT 2 AS n' })];
    const waitForStatements = async (count) => {
      const deadline = performance.now() + 2_000;
      while (fake.state.statements.length < count) {
        if (performance.now() > deadline) assert.fail(`only ${fake.state.statements.length} of ${count} statements reached the driver`);
        await tick();
      }
    };
    await waitForStatements(2);
    for (const n of [3, 4, 5]) calls.push(executor.query({ database: 'reporting', sql: `SELECT ${n} AS n` }));
    await tick();
    for (let freed = 0; freed < 3; freed += 1) {
      fake.state.statements[freed].answer();
      await waitForStatements(3 + freed);
    }
    fake.state.statements.slice(3).forEach((statement) => statement.answer());
    const outcome = await settleWithin(Promise.all(calls), 2_000);
    assert.ok(outcome.settled, 'the five calls did not settle within 2000 ms');
    assert.deepEqual(
      fake.state.statements.slice(2).map((statement) => statement.sql),
      ['SELECT 3 AS n', 'SELECT 4 AS n', 'SELECT 5 AS n'],
    );
  });
});

describe('the named-instance port defect', () => {
  it('DEFECT-PORT a named instance with a configured port connects to that port, with no instance lookup', async () => {
    const fake = ownTedious();
    const executor = createTediousExecutor(binding({ server: 'db-host\\INST', port: 50123 }), { driver: fake.module, env: ENV });
    const call = executor.query({ database: 'app', sql: 'SELECT 1 AS n' });
    while (fake.state.statements.length < 1) await tick();
    fake.state.statements[0].answer();
    await call;
    const { options, server } = fake.state.connections[0].config;
    assert.equal(server, 'db-host');
    assert.equal(options.port, 50123);
    assert.equal(Object.hasOwn(options, 'instanceName'), false);
  });

  it('DEFECT-PORT a named instance with no port is looked up by instance name', async () => {
    const fake = ownTedious();
    const executor = createTediousExecutor(binding({ server: 'db-host\\INST', port: undefined }), { driver: fake.module, env: ENV });
    const call = executor.query({ database: 'app', sql: 'SELECT 1 AS n' });
    while (fake.state.statements.length < 1) await tick();
    fake.state.statements[0].answer();
    await call;
    const { options } = fake.state.connections[0].config;
    assert.equal(options.instanceName, 'INST');
    assert.equal(Object.hasOwn(options, 'port'), false);
  });
});
