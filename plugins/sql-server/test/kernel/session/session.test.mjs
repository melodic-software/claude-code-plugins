import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { DriverError } from '../../../src/kernel/session/driver-error.mjs';
import { TRANCOUNT_CHECK, guardBatch } from '../../../src/kernel/session/session.mjs';
import { bind, flush, harness, requests, track } from './harness.mjs';

const resets = (driver) => driver.log.filter((entry) => entry.event === 'reset').length;
const closed = (driver) => driver.log.filter((entry) => entry.event === 'closed').map((entry) => entry.id);

describe('the guard batch', () => {
  it('sets DEADLOCK_PRIORITY and, with expect, checks the server name and edition in the same batch', () => {
    const batch = guardBatch(5_000, { deadlockPriority: 'LOW', expect: { serverName: "o'brien", engineEdition: 5 } });
    assert.match(batch, /^SET DEADLOCK_PRIORITY LOW;$/m);
    assert.match(batch, /^IF ISNULL\(@@SERVERNAME, N''\) <> N'o''brien' OR ISNULL\(CAST\(SERVERPROPERTY\('EngineEdition'\) AS int\), 0\) <> 5 THROW 51001,/m, 'a NULL server name or edition fails the check instead of skipping it');
    assert.match(batch, /^IF ORIGINAL_LOGIN\(\) <> SUSER_SNAME\(\) THROW 51000,/m);
    assert.doesNotMatch(guardBatch(5_000), /@@SERVERNAME/, 'no expect, no identity check');
    assert.throws(() => guardBatch(5_000, { deadlockPriority: 'LOW; DROP TABLE t' }), /deadlockPriority/);
  });

  it('checks only the fields expect names: an edition alone, or a name alone, and refuses to build a check from neither', () => {
    const edition = guardBatch(5_000, { expect: { engineEdition: 3 } });
    assert.match(edition, /^IF ISNULL\(CAST\(SERVERPROPERTY\('EngineEdition'\) AS int\), 0\) <> 3 THROW 51001,/m);
    assert.doesNotMatch(edition, /@@SERVERNAME/);
    const name = guardBatch(5_000, { expect: { serverName: 'ALPHA' } });
    assert.match(name, /^IF ISNULL\(@@SERVERNAME, N''\) <> N'ALPHA' THROW 51001,/m);
    assert.doesNotMatch(name, /AS int\), 0\) <>/);
    assert.throws(() => guardBatch(5_000, { expect: {} }), /neither serverName nor engineEdition/);
  });

  it('an expect naming only an edition refuses a server reporting another edition as refused-identity, with nothing sent', async () => {
    const reportedEdition = 3;
    const answer = (sql, { batch }) => {
      const asserted = /EngineEdition'\) AS int\), 0\) <> (\d+) THROW 51001/.exec(sql);
      return batch && asserted && Number(asserted[1]) !== reportedEdition ? new DriverError('the server is not the one expect names', { kind: 'server', number: 51001 }) : undefined;
    };
    const h = harness({ driver: { answer } });
    await assert.rejects(h.session(bind('alpha', { expect: { engineEdition: 5 } })).run('app', [{ sql: 'SELECT 1 AS n' }]), { code: 'refused-identity', environment: 'alpha' });
    assert.equal(h.driver.sends(), 0);
    const matching = harness({ driver: { answer } });
    await matching.session(bind('alpha', { expect: { engineEdition: reportedEdition } })).run('app', [{ sql: 'SELECT 1 AS n' }]);
    assert.equal(matching.driver.sends(), 1);
  });

  it('a server that is not the expected one is refused-identity, its connection discarded, and nothing else sent', async () => {
    const h = harness({ driver: { answer: (sql, { batch }) => (batch && /THROW 51001/.test(sql) ? new DriverError('the server is not the one expect names', { kind: 'server', number: 51001 }) : undefined) } });
    const alpha = bind('alpha', { expect: { serverName: 'ALPHA' } });
    await assert.rejects(h.session(alpha).run('app', [{ sql: 'SELECT 1 AS n' }]), {
      code: 'refused-identity',
      environment: 'alpha',
      message: "alpha: the server is not the one the environment's expect block names, so nothing was sent",
    });
    assert.equal(h.driver.sends(), 0);
    await flush();
    assert.deepEqual(closed(h.driver), [1]);
  });

  it('a connection not signed in as its own login is identity-drift, with its own message, its connection discarded, and nothing else sent', async () => {
    const h = harness({ driver: { answer: (sql, { batch }) => (batch && /THROW 51000/.test(sql) ? new DriverError('the connection is not signed in as its own login', { kind: 'server', number: 51000 }) : undefined) } });
    await assert.rejects(h.session(bind('alpha')).run('app', [{ sql: 'SELECT 1 AS n' }]), {
      code: 'identity-drift',
      environment: 'alpha',
      message: 'alpha: the connection is not signed in as its own login, so nothing was sent',
    });
    assert.equal(h.driver.sends(), 0);
    await flush();
    assert.deepEqual(closed(h.driver), [1]);
  });
});

describe('the session lease', () => {
  it('LEASE sends each request as its own round trip on one connection after the guard batch, and never returns the connection to the pool', async () => {
    const h = harness();
    const lease = await h.session(bind('alpha')).lease('app');
    assert.equal(lease.sent(), false);
    await lease.request('BEGIN TRANSACTION;');
    assert.equal(lease.sent(), true);
    await lease.request('UPDATE shop_orders SET n = 2;');
    await lease.request('COMMIT TRANSACTION;');
    assert.deepEqual(
      requests(h.driver).map((entry) => entry.sql.split('\n')[0]),
      ['IF @@TRANCOUNT > 0 ROLLBACK;', 'BEGIN TRANSACTION;', 'UPDATE shop_orders SET n = 2;', 'COMMIT TRANSACTION;'],
    );
    assert.equal(h.driver.connects(), 1);
    await lease.release();
    await flush();
    assert.deepEqual(closed(h.driver), [1], 'a lease never returns its connection to the pool');
  });

  it('LEASE a request past its timeoutMs is cancelled and rejects with timedOut', async () => {
    const h = harness({ driver: { answer: (sql, { batch }) => (batch && /WAITFOR/.test(sql) ? 'hang' : undefined) } });
    const lease = await h.session(bind('alpha')).lease('app');
    const running = track(lease.request("WAITFOR DELAY '00:10';", { timeoutMs: 50 }));
    await flush();
    assert.equal(running.settled, false);
    h.clock.advance(50);
    await flush();
    assert.ok(h.driver.log.some((entry) => entry.event === 'cancel'));
    assert.equal(running.settled, true);
    assert.equal(running.error?.timedOut, true);
    await lease.release();
  });

  it('LEASE an abort cancels the running batch and discards the connection', async () => {
    const h = harness({ driver: { answer: (sql, { batch }) => (batch && /WAITFOR/.test(sql) ? 'hang' : undefined) } });
    const controller = new AbortController();
    const lease = await h.session(bind('alpha')).lease('app', { signal: controller.signal });
    const running = assert.rejects(lease.request('WAITFOR DELAY \'00:10\';'), { kind: 'cancel', code: 'ECANCEL' });
    await flush();
    controller.abort();
    await flush();
    assert.ok(h.driver.log.some((entry) => entry.event === 'cancel'));
    assert.deepEqual(closed(h.driver), [1]);
    await running;
  });

  for (const how of ['the signal', 'abort()']) {
    it(`LEASE a driver cancel that throws on ${how} is logged, and the connection is still discarded`, async () => {
      const h = harness();
      const controller = new AbortController();
      const lease = await h.session(bind('alpha')).lease('app', { signal: controller.signal });
      h.driver.state.connections[0].cancel = () => {
        throw new Error('cancel exploded');
      };
      if (how === 'the signal') controller.abort();
      else await lease.abort();
      await flush();
      assert.equal(h.lines.filter((line) => /event=cancel-failed environment=alpha role=read /.test(line)).length, 1);
      assert.deepEqual(closed(h.driver), [1]);
    });
  }
});

describe('impersonated reads', () => {
  const READER_USER = 'app_reader';
  const answer = ({ reverted = 1 } = {}) => (sql, { batch }) => {
    if (batch && /EXECUTE AS USER/.test(sql)) return [{ cookie: '0x01ab' }];
    if (batch && /REVERT WITH COOKIE/.test(sql)) return [{ reverted }];
    if (!batch) return [{ n: 1 }];
    return undefined;
  };
  const lab = () => bind('alpha', { readMode: 'impersonated-reader', read: { reader: READER_USER } });

  it('IMPERSONATE a read is three requests around the statement, the cookie never in the submitted text, and a reset after the call', async () => {
    const h = harness({ driver: { answer: answer() } });
    const session = h.session(lab());
    const [result] = await session.run('shop_east', [{ sql: 'SELECT n FROM shop_orders' }]);
    assert.deepEqual(result.rows, [[1]]);
    const sent = requests(h.driver).map((entry) => entry.sql);
    assert.equal(sent.length, 5);
    assert.match(sent[0], /^IF @@TRANCOUNT > 0 ROLLBACK;/);
    assert.equal(sent[1], `DECLARE @c varbinary(100);\nEXECUTE AS USER = N'${READER_USER}' WITH COOKIE INTO @c;\nSELECT @c AS cookie;`);
    assert.equal(sent[2], 'SELECT n FROM shop_orders', 'the statement goes as submitted, alone in its request');
    assert.equal(sent[3], "USE [shop_east];\nREVERT WITH COOKIE = 0x01ab;\nSELECT CASE WHEN SUSER_SNAME() = ORIGINAL_LOGIN() THEN 1 ELSE 0 END AS reverted;");
    assert.equal(sent[4], TRANCOUNT_CHECK);
    assert.equal(resets(h.driver), 1);
    await session.run('shop_east', [{ sql: 'SELECT n FROM shop_orders' }]);
    assert.equal(resets(h.driver), 2, 'a reset after every call');
    assert.equal(h.driver.connects(), 1, 'a verified revert and reset return the connection to the pool');
  });

  it('IMPERSONATE a revert that leaves the session on another identity discards the connection without a reset', async () => {
    const h = harness({ driver: { answer: answer({ reverted: 0 }) } });
    const session = h.session(lab());
    await session.run('app', [{ sql: 'SELECT n FROM shop_orders' }]);
    await flush();
    assert.equal(resets(h.driver), 0);
    assert.deepEqual(closed(h.driver), [1]);
    await session.run('app', [{ sql: 'SELECT n FROM shop_orders' }]);
    assert.equal(h.driver.connects(), 2);
  });

  it('IMPERSONATE a statement error discards the connection with no revert and no reset', async () => {
    const h = harness({
      driver: {
        answer: (sql, context) =>
          context.batch ? answer()(sql, context) : new DriverError('The INSERT permission was denied', { kind: 'server', number: 229 }),
      },
    });
    await assert.rejects(h.session(lab()).run('app', [{ sql: 'INSERT shop_orders VALUES (1)' }]), { number: 229 });
    await flush();
    assert.ok(!requests(h.driver).some((entry) => /REVERT/.test(entry.sql)));
    assert.equal(resets(h.driver), 0);
    assert.deepEqual(closed(h.driver), [1]);
  });

  it('IMPERSONATE a database name with a closing bracket is escaped in USE', async () => {
    const h = harness({ driver: { answer: answer() } });
    await h.session(lab()).run('shop]x', [{ sql: 'SELECT 1 AS n' }]);
    assert.match(requests(h.driver)[3].sql, /^USE \[shop\]\]x\];/);
  });

  it('IMPERSONATE the write principal is never impersonated', async () => {
    const h = harness({ driver: { answer: answer() } });
    const alpha = bind('alpha', { readMode: 'impersonated-reader', read: { reader: READER_USER } }, { write: true });
    await h.session(alpha, 'write').run('app', [{ sql: 'SELECT 1 AS n' }]);
    assert.ok(!requests(h.driver).some((entry) => /EXECUTE AS/.test(entry.sql)));
  });
});
