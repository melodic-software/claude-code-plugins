// test-scope: plugins/sql-server/.claude-plugin/plugin.json
import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { createFakeAuditSink } from '../../src/adapters/audit/fake.mjs';
import { ALPHA_READ, call, cancel, stack, stdio, until } from './stack.mjs';

const hangStatements = { answer: (sql, { batch }) => (batch ? undefined : 'hang') };
const events = (fake, event) => fake.log.filter((entry) => entry.event === event);
const tick = () => new Promise((resolve) => setImmediate(resolve));

describe('notifications/cancelled', () => {
  it('S96 (1) a queued call leaves the queue and never connects', async () => {
    const s = stack({ driver: hangStatements, environments: { alpha: { connection: { poolMax: 1 } } } });
    const io = stdio(s.server);
    io.send(call(1, 'query', { sql: 'SELECT 1 AS n' }));
    await until(() => events(s.fake, 'request').some((entry) => !entry.batch), 'the first statement');
    io.send(call(2, 'query', { sql: 'SELECT 2 AS n' }));
    await until(() => s.registry.stats().pools[ALPHA_READ].waiters === 1, 'the second call to queue');
    io.send(cancel(2));
    await until(() => s.registry.stats().pools[ALPHA_READ].waiters === 0, 'the queue to empty');
    assert.equal(s.fake.attempts(), 1, 'the cancelled call never connected');
    io.send(cancel(1));
    io.end();
    await io.done;
    assert.deepEqual(io.messages(), []);
  });

  for (const [tool, args] of [
    ['query', { sql: 'SELECT 1 AS n' }],
    ['preview_write', { name: 'shop_orders' }],
  ]) {
    it(`S96 (2) a running ${tool} gets the driver's cancel before the next setImmediate tick, and its connection is discarded`, async () => {
      const s = stack({ driver: hangStatements });
      const controller = new AbortController();
      const answered = s.server.handle(call(1, tool, args), { signal: controller.signal });
      await until(() => events(s.fake, 'request').some((entry) => !entry.batch), 'the statement');
      controller.abort();
      const cancelledBeforeTick = events(s.fake, 'cancel').length;
      await tick();
      assert.equal(cancelledBeforeTick, 1);
      assert.equal(await answered, null, 'a cancelled call has no response');
      await until(() => events(s.fake, 'closed').length === 1, 'the discard');
    });
  }

  it('S96 (3) a write cancelled after its batch was sent runs to its end: no driver cancel, one write batch, one stderr line, outcome unknown in the result and the audit', async () => {
    const audit = createFakeAuditSink();
    const isWriteBatch = (sql) => /BEGIN TRANSACTION;/.test(sql);
    const s = stack({ driver: { answer: (sql) => (isWriteBatch(sql) ? 'hang' : undefined) }, environments: { alpha: { limits: { requestTimeoutMs: 300, lockTimeoutMs: 100 } } }, audit });
    const writeBatches = () => events(s.fake, 'request').filter((entry) => isWriteBatch(entry.sql)).length;
    const controller = new AbortController();
    const answered = s.server.handle(call(1, 'write', { sql: 'DELETE FROM shop_orders WHERE id = 1', expectedRows: 1, database: 'app' }), { signal: controller.signal });
    await until(() => writeBatches() === 1, 'the write batch');
    controller.abort();
    await tick();
    assert.equal(events(s.fake, 'cancel').length, 0, 'a cancel does not interrupt a sent write');
    const cancelLines = s.lines.filter((line) => /event=cancelled/.test(line));
    assert.equal(cancelLines.length, 1);
    assert.match(cancelLines[0], /held=sent/);
    const { result } = await answered;
    assert.equal(writeBatches(), 1);
    assert.equal(result.isError, true, 'the write ran to its own end, its request timeout');
    assert.equal(result.structuredContent.code, 'unknown');
    assert.equal(audit.events.at(-1).outcome, 'unknown');
  });

  it('S96 (4) the stdout transcript holds no message with the cancelled id', async () => {
    const s = stack({ driver: hangStatements });
    const io = stdio(s.server);
    io.send(call('read-7', 'query', { sql: 'SELECT 1 AS n' }));
    await until(() => events(s.fake, 'request').some((entry) => !entry.batch), 'the statement');
    io.send(cancel('read-7'));
    io.send({ jsonrpc: '2.0', id: 8, method: 'ping' });
    await until(() => io.messages().some((message) => message.id === 8), 'the ping answer');
    io.end();
    await io.done;
    assert.deepEqual(io.messages().map((message) => message.id), [8]);
  });

  it('S96 (5) a cancel for an unknown, finished or missing id is ignored with no output', async () => {
    const s = stack({ driver: { rows: [{ n: 1 }] } });
    const io = stdio(s.server);
    io.send(call(1, 'query', { sql: 'SELECT 1 AS n' }));
    await until(() => io.messages().length === 1, 'the first answer');
    io.send(cancel(1));
    io.send(cancel(99));
    io.send(cancel('1'));
    io.send({ jsonrpc: '2.0', method: 'notifications/cancelled', params: {} });
    io.send({ jsonrpc: '2.0', method: 'notifications/cancelled' });
    io.send({ jsonrpc: '2.0', id: 2, method: 'ping' });
    await until(() => io.messages().length === 2, 'the ping answer');
    io.end();
    await io.done;
    assert.deepEqual(io.messages().map((message) => message.id), [1, 2]);
    assert.deepEqual(s.lines, []);
  });

  it('S96 (6) a cancel with no _meta is honored while requests carry 2026-07-28 _meta', async () => {
    const s = stack({ driver: hangStatements });
    const io = stdio(s.server);
    const meta = { 'io.modelcontextprotocol/protocolVersion': '2026-07-28', 'io.modelcontextprotocol/clientCapabilities': {} };
    io.send(call(5, 'query', { sql: 'SELECT 1 AS n' }, { _meta: meta }));
    await until(() => events(s.fake, 'request').some((entry) => !entry.batch), 'the statement');
    io.send(cancel(5));
    await until(() => events(s.fake, 'cancel').length === 1, 'the driver cancel');
    io.end();
    await io.done;
    assert.deepEqual(io.messages(), []);
  });

  it('S96 (7) the end of stdin cancels a read still in flight, and serveStdio resolves', async () => {
    const s = stack({ driver: hangStatements });
    const io = stdio(s.server);
    io.send(call(1, 'query', { sql: 'SELECT 1 AS n' }));
    await until(() => events(s.fake, 'request').some((entry) => !entry.batch), 'the statement');
    const started = performance.now();
    io.end();
    await io.done;
    assert.ok(performance.now() - started < 5_000, 'served past stdin end for less than 5 s');
    assert.equal(events(s.fake, 'cancel').length, 1);
  });
});
