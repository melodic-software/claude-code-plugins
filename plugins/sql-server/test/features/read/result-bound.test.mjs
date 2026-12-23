// test-scope: plugins/sql-server/.claude-plugin/plugin.json
import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
import { readFileSync } from 'node:fs';
import { describe, it } from 'node:test';
import { bindRegistration } from '#src/kernel/config/registration.mjs';
import { createServer, createTediousExecutor } from '#src/main.mjs';

const SNAPSHOT = JSON.parse(readFileSync(new URL('../../fixtures/read-result-before-bound.json', import.meta.url), 'utf8'));

const decode = (value) => {
  if (value && typeof value === 'object' && 'bigint' in value) return BigInt(value.bigint);
  if (value && typeof value === 'object' && 'hex' in value) return Buffer.from(value.hex, 'hex');
  return value;
};

/** A tedious-shaped module answering every statement with the given columns and rows. */
function snapshotTedious({ columns, rows }) {
  const state = { cancels: 0 };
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
    }

    connect(callback) {
      setImmediate(() => callback(null));
    }

    execSqlBatch(request) {
      setImmediate(() => {
        if (/@@TRANCOUNT AS trancount/.test(request.sql)) {
          request.emit('columnMetadata', [{ colName: 'trancount' }]);
          request.emit('row', [{ value: 0 }]);
        }
        request.callback(null, 0);
      });
    }

    execSql(request) {
      this.current = request;
      setImmediate(() => {
        request.emit('columnMetadata', columns.map((colName) => ({ colName })));
        for (const row of rows) {
          if (request.canceled) break;
          request.emit('row', row.map((value) => ({ value: decode(value) })));
        }
        this.current = null;
        request.callback(request.canceled ? Object.assign(new Error('Canceled.'), { code: 'ECANCEL' }) : null, rows.length);
      });
    }

    cancel() {
      state.cancels += 1;
      if (this.current) this.current.canceled = true;
      return this.current !== null;
    }

    close() {
      setImmediate(() => this.emit('end'));
    }
  }
  return { module: { Connection, Request, TYPES: { NVarChar: 'NVarChar' } }, state };
}

async function callQuery(config, input, sql) {
  const binding = bindRegistration(config, 'alpha');
  const fake = snapshotTedious(input);
  const executor = createTediousExecutor(binding, { driver: fake.module, env: { TEST_USER: 'u', TEST_PASSWORD: 'p' } });
  const server = createServer({ state: { environments: new Map([['alpha', { binding, executor }]]) } });
  const response = await server.handle({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'query', arguments: { sql } } });
  await executor.close();
  return { response, fake };
}

describe('the result bound', () => {
  it('S135 a result under both bounds is byte-identical to the read path recorded before the bound existed', async () => {
    const { response } = await callQuery(SNAPSHOT.config, SNAPSHOT.input, SNAPSHOT.request.sql);
    const { structuredContent: recordedData, ...recordedResult } = SNAPSHOT.response.result;
    assert.deepEqual(response, { ...SNAPSHOT.response, result: recordedResult });
    assert.equal(response.result.content[0].text, SNAPSHOT.response.result.content[0].text);
    assert.deepEqual(JSON.parse(response.result.content[0].text), recordedData);
  });

  const wide = (count) => ({
    columns: ['id', 'body'],
    rows: Array.from({ length: count }, (_, i) => [i, `${'x'.repeat(180)}${i}`]),
  });
  const config = (limits) => ({ ...SNAPSHOT.config, environments: { alpha: { ...SNAPSHOT.config.environments.alpha, limits } } });

  it('S135 a result that would cross limits.maxResultChars stops at the crossing row, cancels it and says truncatedBy chars', async () => {
    const bound = 2_000;
    const { response, fake } = await callQuery(config({ rowCap: 1_000, maxResultChars: bound }), wide(500), 'SELECT id, body FROM shop_notes');
    const text = response.result.content[0].text;
    const result = JSON.parse(text);
    assert.ok(text.length <= bound, `the result text is ${text.length} characters, over ${bound}`);
    assert.equal(result.truncated, true);
    assert.equal(result.truncatedBy, 'chars');
    const nextRow = JSON.stringify(wide(500).rows[result.rows.length]);
    assert.ok(text.length + nextRow.length + 1 > bound, 'one more row would have crossed the bound');
    assert.equal(fake.state.cancels, 1, 'the request was cancelled at the crossing row');
    assert.equal(result.rowCount, result.rows.length);
  });

  it('S135 a result that fits beside the widest rowCount is not cut', async () => {
    const input = wide(3);
    const maxResultChars = JSON.stringify({ ...input, rowCount: Number.MAX_SAFE_INTEGER, truncated: true, truncatedBy: 'chars' }).length;
    const { response } = await callQuery(config({ rowCap: 1_000, maxResultChars }), input, 'SELECT id, body FROM shop_notes');
    const { rowCount, truncated } = JSON.parse(response.result.content[0].text);
    assert.deepEqual([rowCount, truncated], [3, false]);
  });

  it('S135 the row cap stops a result with truncatedBy rows', async () => {
    const { response, fake } = await callQuery(config({ rowCap: 3 }), wide(10), 'SELECT id, body FROM shop_notes');
    const result = JSON.parse(response.result.content[0].text);
    assert.deepEqual([result.rowCount, result.truncated, result.truncatedBy], [3, true, 'rows']);
    assert.equal(fake.state.cancels, 1);
  });

  it('S135 a result whose column names alone cross limits.maxResultChars refuses with result-too-wide, with or without rows, and reads no row', async () => {
    const columns = Array.from({ length: 40 }, (_, i) => `column_${String(i).padStart(3, '0')}`);
    for (const rows of [[], [columns.map((_, i) => i)]]) {
      const { response, fake } = await callQuery(config({ rowCap: 1_000, maxResultChars: 200 }), { columns, rows }, 'SELECT * FROM shop_notes');
      const text = response.result.content[0].text;
      assert.equal(response.result.isError, true, text);
      assert.equal(response.result.structuredContent.code, 'result-too-wide');
      assert.ok(!text.includes('column_039'), 'no column name reaches the result');
      assert.equal(fake.state.cancels, 1, 'the request was cancelled at the column metadata');
    }
  });

  it('S135 with no maxResultChars configured the default bound of 50000 characters applies', async () => {
    const { response } = await callQuery(config({ rowCap: 1_000 }), wide(400), 'SELECT id, body FROM shop_notes');
    const text = response.result.content[0].text;
    const result = JSON.parse(text);
    assert.ok(text.length <= 50_000);
    assert.equal(result.truncatedBy, 'chars');
  });
});

describe('the query hints', () => {
  async function sentStatement(limits, sql, validate = true) {
    const statements = [];
    const fake = snapshotTedious({ columns: ['n'], rows: [[1]] });
    const Connection = class extends fake.module.Connection {
      execSql(request) {
        statements.push(request.sql);
        super.execSql(request);
      }
    };
    const binding = bindRegistration(
      { schemaVersion: 1, environments: { alpha: { ...SNAPSHOT.config.environments.alpha, limits, ...(validate ? {} : { read: { validate: false } }) } } },
      'alpha',
    );
    const executor = createTediousExecutor(binding, { driver: { ...fake.module, Connection }, env: { TEST_USER: 'u', TEST_PASSWORD: 'p' } });
    const server = createServer({ state: { environments: new Map([['alpha', { binding, executor }]]) } });
    const response = await server.handle({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'query', arguments: { sql } } });
    await executor.close();
    return { statement: statements[0], response };
  }

  it('S134 both keys append OPTION on its own line after the statement', async () => {
    const { statement } = await sentStatement({ maxDop: 1, maxGrantPercent: 10 }, 'SELECT n FROM shop_orders');
    assert.equal(statement, 'SELECT n FROM shop_orders\nOPTION (MAXDOP 1, MAX_GRANT_PERCENT = 10)');
  });

  it('S134 one key appends only its own hint', async () => {
    assert.equal((await sentStatement({ maxDop: 2 }, 'SELECT n FROM shop_orders')).statement, 'SELECT n FROM shop_orders\nOPTION (MAXDOP 2)');
    assert.equal((await sentStatement({ maxGrantPercent: 12.5 }, 'SELECT n FROM shop_orders')).statement, 'SELECT n FROM shop_orders\nOPTION (MAX_GRANT_PERCENT = 12.5)');
  });

  it('S134 a trailing semicolon or line comment leaves a valid statement whose hint is not commented out', async () => {
    assert.equal((await sentStatement({ maxDop: 1 }, 'SELECT n FROM shop_orders;  \n')).statement, 'SELECT n FROM shop_orders\nOPTION (MAXDOP 1)');
    assert.equal((await sentStatement({ maxDop: 1 }, 'SELECT n FROM shop_orders -- recent only')).statement, 'SELECT n FROM shop_orders\nOPTION (MAXDOP 1)');
    assert.equal((await sentStatement({ maxDop: 1 }, 'SELECT n FROM shop_orders; -- note')).statement, 'SELECT n FROM shop_orders\nOPTION (MAXDOP 1)');
    assert.equal(
      (await sentStatement({ maxDop: 1 }, "SELECT n FROM shop_orders WHERE note = '-- ;' /* a ; */")).statement,
      "SELECT n FROM shop_orders WHERE note = '-- ;'\nOPTION (MAXDOP 1)",
    );
  });

  it('S134 with neither key the statement is sent byte for byte', async () => {
    const sql = 'SELECT n FROM shop_orders; -- note\n';
    assert.equal((await sentStatement({}, sql)).statement, sql);
  });

  it('S134 a user-written OPTION is still refused before any hint is added', async () => {
    const { response, statement } = await sentStatement({ maxDop: 1 }, 'SELECT n FROM shop_orders OPTION (MAXDOP 8)');
    assert.equal(response.result.structuredContent.code, 'statement-refused');
    assert.equal(statement, undefined);
  });
});
