import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { effectiveSettings } from '../../../src/kernel/config/defaults.mjs';
import { READER, bind, flush, harness, poolOf, requests, track } from './harness.mjs';

/** Takes one of the pool's slots for the whole test, the way a long call would, without a budget of its own. */
async function holdSlot(h, binding, role = 'read', database = 'app') {
  const settings = effectiveSettings(binding);
  const lease = h.registry.checkout({
    binding,
    role,
    settings,
    identity: h.identity,
    auth: role === 'write' ? binding.write.auth : binding.auth,
    database,
    appName: 'test',
    deadline: Number.POSITIVE_INFINITY,
  });
  await flush();
  return lease;
}

const ONE_SLOT = { connection: { poolMax: 1 }, limits: { requestTimeoutMs: 1_000, wallClockMs: 1_000, lockTimeoutMs: 100 } };

describe('the per-call budget', () => {
  it('S90 (1) a queued call fails busy in the queue phase at its budget, with the tolerance 0 ms on the fake clock, and leaves the queue', async () => {
    const h = harness();
    const alpha = bind('alpha', ONE_SLOT);
    await holdSlot(h, alpha);
    const call = track(h.session(alpha).run('app', [{ sql: 'SELECT 1 AS n' }]));
    await flush();
    assert.equal(h.registry.stats().pools[poolOf('alpha', READER)].waiters, 1);
    h.clock.advance(999);
    await flush();
    assert.equal(call.settled, false, 'still queued 1 ms before its budget ends');
    h.clock.advance(1);
    await flush();
    assert.equal(call.error?.code, 'busy');
    assert.equal(call.error?.phase, 'queue');
    assert.equal(call.error?.environment, 'alpha');
    assert.equal(h.registry.stats().pools[poolOf('alpha', READER)].waiters, 0);
  });

  it('S90 (2) with limits.maxQueue reached the next call fails busy at once and opens nothing', async () => {
    const h = harness();
    const alpha = bind('alpha', { ...ONE_SLOT, limits: { ...ONE_SLOT.limits, maxQueue: 1 } });
    await holdSlot(h, alpha);
    const queued = track(h.session(alpha).run('app', [{ sql: 'SELECT 1 AS n' }]));
    await flush();
    const connectsBefore = h.driver.attempts();
    const refused = track(h.session(alpha).run('app', [{ sql: 'SELECT 2 AS n' }]));
    await flush();
    assert.equal(refused.error?.code, 'busy');
    assert.equal(refused.error?.phase, 'queue');
    assert.equal(h.driver.attempts(), connectsBefore);
    assert.equal(queued.settled, false);
  });

  it('S90 (3) a hung connect fails as a connect-phase timeout within the budget, and the next call opens a connection', async () => {
    const h = harness({ driver: { connectHang: (attempt) => attempt === 1 } });
    const alpha = bind('alpha', { connection: { poolMax: 1, connectTimeoutMs: 400 }, limits: { requestTimeoutMs: 1_000, lockTimeoutMs: 100 } });
    const first = track(h.session(alpha).run('app', [{ sql: 'SELECT 1 AS n' }]));
    await flush();
    h.clock.advance(400);
    await flush();
    assert.equal(first.error?.code, 'timeout');
    assert.equal(first.error?.phase, 'connect');
    const second = await h.session(alpha).run('app', [{ sql: 'SELECT 2 AS n' }]);
    assert.equal(second.length, 1);
    assert.equal(h.driver.connects(), 1, 'the second attempt reached the server');
  });

  it('S90 (4) a hung credential lookup fails as a secret-phase timeout at the budget', async () => {
    const h = harness({ identity: { hang: true } });
    const alpha = bind('alpha', { limits: { requestTimeoutMs: 500, wallClockMs: 800, lockTimeoutMs: 100 } });
    const call = track(h.session(alpha).run('app', [{ sql: 'SELECT 1 AS n' }]));
    await flush();
    h.clock.advance(800);
    await flush();
    assert.equal(call.error?.code, 'timeout');
    assert.equal(call.error?.phase, 'secret');
    assert.equal(h.driver.attempts(), 0);
  });

  it('S90 (5) a write that hits its budget before send fails busy, sends nothing and carries no timedOut flag', async () => {
    const h = harness();
    const alpha = bind('alpha', ONE_SLOT, { write: true });
    await holdSlot(h, alpha, 'write');
    const call = track(h.session(alpha, 'write').run('app', [{ sql: 'DELETE FROM shop_orders WHERE id = 1;' }], { holdAfterSend: true }));
    await flush();
    h.clock.advance(1_000);
    await flush();
    assert.equal(call.error?.code, 'busy');
    assert.equal(call.error?.sent, false);
    assert.equal(Object.hasOwn(call.error, 'timedOut'), false);
    assert.equal(h.driver.sends(), 0);
  });

  it('S90 the execution timer is the smaller of requestTimeoutMs and the budget left', async () => {
    const h = harness({ driver: { hang: true } });
    const alpha = bind('alpha', { connection: { poolMax: 1 }, limits: { requestTimeoutMs: 900, wallClockMs: 1_000, lockTimeoutMs: 100 } });
    await holdSlot(h, alpha, 'read', 'reporting').then((lease) => {
      h.clock.advance(300);
      lease.release({ reusable: false });
    });
    const call = track(h.session(alpha).run('app', [{ sql: 'SELECT 1 AS n' }], { startedAt: 0 }));
    await flush();
    assert.equal(requests(h.driver).at(-1).sql, 'SELECT 1 AS n');
    h.clock.advance(699);
    await flush();
    assert.equal(call.settled, false);
    h.clock.advance(1);
    await flush();
    assert.equal(call.error?.code, 'timeout');
    assert.equal(call.error?.phase, 'execute');
    assert.match(call.error.message, /700 ms left of its time budget/);
  });
});
