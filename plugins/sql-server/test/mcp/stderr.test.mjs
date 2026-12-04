// test-scope: plugins/sql-server/.claude-plugin/plugin.json
// test-scope: plugins/sql-server/skills/**
import assert from 'node:assert/strict';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { PassThrough } from 'node:stream';
import { after, describe, it } from 'node:test';
import { createFakeDriver } from '../../src/adapters/driver/fake.mjs';
import { DriverError } from '../../src/kernel/session/driver-error.mjs';
import { createServer, main } from '../../src/main.mjs';
import { call, cancel, stack, until } from './stack.mjs';

const SQL_SENTINEL = 'Zq9sqltext9qZ';
const ROW_SENTINEL = 'Zq9rowvalue9qZ';
const DRIVER_SENTINEL = 'Zq9drivermessage9qZ';
const SECRET_SENTINEL = 'Zq9secretvalue9qZ';
const SENTINELS = [SQL_SENTINEL, ROW_SENTINEL, DRIVER_SENTINEL, SECRET_SENTINEL];

const dir = mkdtempSync(join(tmpdir(), 'sql-server-stderr-'));
const projectDir = mkdtempSync(join(tmpdir(), 'sql-server-project-'));
after(() => {
  rmSync(dir, { recursive: true, force: true });
  rmSync(projectDir, { recursive: true, force: true });
});

const configPath = join(dir, 'config.json');
writeFileSync(
  configPath,
  JSON.stringify({
    schemaVersion: 1,
    environments: {
      alpha: {
        server: 'alpha-db.example.test',
        port: 1433,
        databases: ['app'],
        auth: { type: 'sql-login', user: { env: 'TEST_USER' }, password: { env: 'TEST_PASSWORD' } },
        limits: { requestTimeoutMs: 200, lockTimeoutMs: 100 },
        retry: { baseDelayMs: 5, maxDelayMs: 5 },
      },
    },
  }),
);

const statement = (what) => `SELECT '${SQL_SENTINEL}' AS s FROM shop_orders WHERE kind = '${what}'`;

describe('what the server writes to stderr', () => {
  it('S86 holds no SQL text, row value, driver message or secret, one line per event, a query hash on each statement line', async () => {
    let attempts = 0;
    const driver = createFakeDriver({
      connectError: () => (++attempts === 1 ? { kind: 'login', number: 40613, message: `not available ${DRIVER_SENTINEL}` } : undefined),
      answer: (sql, { batch }) => {
        if (batch) return undefined;
        if (sql.includes("'fail'")) return new DriverError(`Invalid column ${DRIVER_SENTINEL}`, { kind: 'server', number: 207 });
        if (sql.includes("'hang'")) return 'hang';
        if (sql.includes("'crash'")) throw new TypeError(`driver crashed near ${DRIVER_SENTINEL}`);
        return [{ value: ROW_SENTINEL }];
      },
    });
    const input = new PassThrough();
    const output = new PassThrough();
    const stderr = new PassThrough();
    const answers = [];
    let buffered = '';
    output.on('data', (chunk) => {
      buffered += chunk;
      const lines = buffered.split('\n');
      buffered = lines.pop();
      answers.push(...lines.map((line) => JSON.parse(line)));
    });
    let logged = '';
    stderr.on('data', (chunk) => {
      logged += chunk;
    });
    const running = main({
      argv: ['--config', configPath, '--environment', 'alpha'],
      driver,
      env: { TEST_USER: 'reader', TEST_PASSWORD: SECRET_SENTINEL },
      input,
      output,
      stderr,
      projectDir,
    });
    const send = (message) => input.write(`${JSON.stringify(message)}\n`);
    const answered = (id) => until(() => answers.some((answer) => answer.id === id), `answer ${id}`, 5_000);
    send(call(1, 'query', { sql: statement('ok') }));
    await answered(1);
    send(call(2, 'query', { sql: statement('fail') }));
    await answered(2);
    send(call(3, 'query', { sql: statement('hang') }));
    await answered(3);
    send(call(4, 'query', { sql: statement('crash') }));
    await answered(4);
    send(call(5, 'query', { sql: statement('hang') }));
    await until(() => driver.sends() === 5, 'the hung read', 5_000);
    send(cancel(5));
    await until(() => /event=cancelled/.test(logged), 'the cancel line', 5_000);
    input.end();
    assert.equal(await running, 0);

    assert.deepEqual(answers.map((answer) => [answer.id, answer.result.isError]), [[1, false], [2, true], [3, true], [4, true]]);
    const lines = logged.trimEnd().split('\n');
    for (const sentinel of SENTINELS) assert.ok(!logged.includes(sentinel), `stderr holds ${sentinel}`);
    for (const line of lines) assert.match(line, /^sql-server: /, 'one event per line');
    for (const event of ['retry', 'statement-failed', 'timeout', 'internal-error', 'cancelled', 'discard']) {
      assert.ok(lines.some((line) => line.includes(`event=${event}`)), `a ${event} line`);
    }
    for (const line of lines.filter((candidate) => /event=(statement-failed|timeout|internal-error|cancelled) /.test(candidate))) {
      assert.match(line, /\bhash=[0-9a-f]{16}\b/, `no query hash on: ${line}`);
    }
  });

  it("S86 a policy check that throws logs the cause's class and frames, not its text", async () => {
    const s = stack();
    const [[name, served]] = [...s.served];
    const lines = [];
    const broken = { ...served, binding: { ...served.binding, allows: () => { throw new TypeError(`allow-list ${SQL_SENTINEL}`); } } };
    const server = createServer({ state: { write: true, environments: new Map([[name, broken]]) }, log: (line) => lines.push(line) });
    const { result } = await server.handle(call(1, 'query', { sql: 'SELECT 1 AS n', database: 'app' }));
    assert.equal(result.structuredContent.code, 'policy-error');
    assert.equal(lines.length, 1);
    assert.match(lines[0], /event=policy-check-failed tool=query error="TypeError \| at /);
    assert.ok(!lines[0].includes(SQL_SENTINEL));
  });

  it("S86 an error the plugin's own code threw keeps its message in the log line", async () => {
    const s = stack({ environments: { alpha: { limits: { deadlockPriority: 'SOMETIMES' } } } });
    const { result } = await s.server.handle(call(1, 'query', { sql: 'SELECT 1 AS n' }));
    assert.equal(result.structuredContent.code, 'internal');
    const line = s.lines.find((candidate) => candidate.includes('event=internal-error'));
    assert.match(line, /deadlockPriority must be LOW, NORMAL, HIGH or -10 to 10/);
    assert.match(line, /\bhash=[0-9a-f]{16}\b/);
  });
});
