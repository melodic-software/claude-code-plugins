import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { createFakeAuditSink } from '../../../src/adapters/audit/fake.mjs';
import { createJsonlAuditSink } from '../../../src/adapters/audit/jsonl.mjs';
import { createFakeClock } from '../../../src/adapters/clock/fake.mjs';
import { systemClock } from '../../../src/adapters/clock/system.mjs';
import { createFakeConfigSource } from '../../../src/adapters/config/fake.mjs';
import { createFileConfigSource } from '../../../src/adapters/config/file.mjs';
import { createFakeDriver } from '../../../src/adapters/driver/fake.mjs';
import { tediousDriver } from '../../../src/adapters/driver/tedious.mjs';
import { createEntraDefaultIdentity } from '../../../src/adapters/identity/entra-default.mjs';
import { createFakeIdentity } from '../../../src/adapters/identity/fake.mjs';
import { createSqlLoginIdentity } from '../../../src/adapters/identity/sql-login.mjs';
import { createEnvSecretProvider } from '../../../src/adapters/secret/env.mjs';
import { createFakeSecretProvider } from '../../../src/adapters/secret/fake.mjs';
import { createFakeStatsSink } from '../../../src/adapters/stats/fake.mjs';
import { createJsonlStatsSink } from '../../../src/adapters/stats/jsonl.mjs';
import { PORTS } from '../../../src/kernel/ports/ports.mjs';
import { createSession } from '../../../src/kernel/session/session.mjs';

const tick = () => new Promise((resolve) => setImmediate(resolve));

const registration = {
  server: 'localhost',
  port: 1433,
  databases: ['app'],
  auth: { type: 'fake' },
  limits: { requestTimeoutMs: 50, lockTimeoutMs: 0, rowCap: 10 },
};

describe('every adapter implements its port', () => {
  const adapters = {
    driver: [tediousDriver, createFakeDriver()],
    secret: [createEnvSecretProvider({}), createFakeSecretProvider()],
    identity: [createSqlLoginIdentity({ secrets: createFakeSecretProvider() }), createEntraDefaultIdentity(), createFakeIdentity()],
    clock: [systemClock, createFakeClock()],
    config: [createFakeConfigSource({ schemaVersion: 1 }), createFileConfigSource('config.json')],
    audit: [createFakeAuditSink(), createJsonlAuditSink({ dir: 'audit', pid: 1, now: () => 0 })],
    stats: [createFakeStatsSink(), createJsonlStatsSink({ dir: 'stats', pid: 1, now: () => 0 })],
  };

  it('has an adapter for every port', () => assert.deepEqual(Object.keys(adapters).sort(), Object.keys(PORTS).sort()));

  for (const [port, implementations] of Object.entries(adapters)) {
    it(`${port}: ${PORTS[port].join(', ')}`, () => {
      for (const adapter of implementations) {
        for (const method of PORTS[port]) assert.equal(typeof adapter[method], 'function', `${port} adapter lacks ${method}`);
      }
    });
  }
});

describe('a session wired to fake adapters', () => {
  it('signs in through the identity port and returns the driver\'s rows inside the per-call guards', async () => {
    const driver = createFakeDriver({ rows: [{ id: 1, name: 'one' }, { id: 2, name: 'two' }] });
    const identity = createFakeIdentity();
    const clock = createFakeClock();
    const session = createSession(registration, { driver, identity, clock });

    const [result] = await session.run('app', [{ sql: 'SELECT id, name FROM t' }]);

    assert.deepEqual(result, { columns: ['id', 'name'], rows: [[1, 'one'], [2, 'two']], truncated: false });
    assert.deepEqual(identity.calls, [registration.auth]);
    assert.deepEqual(
      driver.log.filter(({ event }) => event === 'request').map(({ batch, sql }) => [batch, sql.split('\n')[0]]),
      [
        [true, 'IF @@TRANCOUNT > 0 ROLLBACK;'],
        [false, 'SELECT id, name FROM t'],
        [true, 'SELECT @@TRANCOUNT AS trancount;'],
      ],
    );
    assert.equal(clock.pending(), 1, 'once the call ends only the idle timer of the returned connection remains');
    await session.close();
  });

  it('cancels a call when the clock passes the request timeout', async () => {
    const driver = createFakeDriver({ hang: true });
    const clock = createFakeClock();
    const session = createSession(registration, { driver, identity: createFakeIdentity(), clock });

    const call = session.run('app', [{ sql: 'SELECT 1' }]);
    for (let i = 0; i < 50 && !driver.log.some((entry) => entry.event === 'request' && !entry.batch); i += 1) await tick();
    clock.advance(49);
    assert.equal(clock.pending(), 1, 'the timer has not fired 1 ms before the timeout');
    clock.advance(1);

    await assert.rejects(call, { message: 'the call ran past the 50 ms request timeout and was cancelled', timedOut: true });
    await session.close();
  });
});
