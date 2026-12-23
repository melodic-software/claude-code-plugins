import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { effectiveSettings } from '#src/kernel/config/defaults.mjs';
import { DriverError } from '#src/kernel/session/driver-error.mjs';
import { compareConnectionIdentity } from '#src/kernel/session/pool-registry.mjs';
import { READER, WRITER, bind, flush, harness, poolOf, requests, track } from './harness.mjs';

const opens = (driver) => driver.log.filter((entry) => entry.event === 'open');

describe('isolation between environments in one process', () => {
  it('S91 (1) every connection opens to the called environment, role and database', async () => {
    const h = harness();
    const alpha = bind('alpha', { port: 14330 });
    const beta = bind('beta', { port: 14331 }, { write: true });
    await h.session(alpha).run('app', [{ sql: 'SELECT 1 AS n' }]);
    await h.session(beta).run('reporting', [{ sql: 'SELECT 1 AS n' }]);
    await h.session(beta, 'write').run('shop_east', [{ sql: 'SELECT 1 AS n' }]);
    assert.deepEqual(
      opens(h.driver).map(({ target }) => [target.server, target.port, target.database, target.authentication.options.userName]),
      [
        ['alpha-db.example.test', 14330, 'app', 'fake'],
        ['beta-db.example.test', 14331, 'reporting', 'fake'],
        ['beta-db.example.test', 14331, 'shop_east', 'fake'],
      ],
    );
    assert.deepEqual(Object.keys(h.registry.stats().pools).sort(), [poolOf('alpha', READER), poolOf('beta', READER), poolOf('beta', WRITER)].sort());
    assert.deepEqual(h.identity.calls, [alpha.auth, beta.auth, beta.write.auth]);
  });

  it("S91 (2) with alpha's connect hung and its pool full, every beta call finishes before alpha's budget", async () => {
    const h = harness({ driver: { connectHang: (attempt, target) => target.server.startsWith('alpha') } });
    const alpha = bind('alpha', { connection: { poolMax: 1 }, limits: { requestTimeoutMs: 1_000, wallClockMs: 1_000, lockTimeoutMs: 100 } });
    const beta = bind('beta', { limits: { requestTimeoutMs: 1_000, wallClockMs: 1_000, lockTimeoutMs: 100 } });
    const hungConnect = track(h.session(alpha).run('app', [{ sql: 'SELECT 1 AS n' }]));
    const queued = track(h.session(alpha).run('app', [{ sql: 'SELECT 2 AS n' }]));
    await flush();
    const betaCalls = [1, 2, 3].map((n) => track(h.session(beta).run('app', [{ sql: `SELECT ${n} AS n` }])));
    await flush();
    assert.ok(betaCalls.every((call) => call.settled && call.value !== undefined), 'every beta call finished with the clock still at 0');
    assert.equal(hungConnect.settled, false);
    assert.equal(queued.settled, false);
    h.clock.advance(1_000);
    await flush();
    assert.equal(hungConnect.error?.phase, 'connect');
    assert.equal(queued.error?.phase, 'queue');
  });

  it("S91 (2) a hung credential lookup in alpha holds no beta call", async () => {
    const h = harness();
    const alpha = bind('alpha', { auth: { type: 'sql-login', user: { env: 'HANG_USER' }, password: { env: 'HANG_PASSWORD' } } });
    const beta = bind('beta');
    const { createSession } = await import('#src/kernel/session/session.mjs');
    const { createFakeIdentity } = await import('#src/adapters/identity/fake.mjs');
    const hanging = createSession(alpha, { registry: h.registry, identity: createFakeIdentity(undefined, { hang: true }), clock: h.clock });
    const alphaCall = track(hanging.run('app', [{ sql: 'SELECT 1 AS n' }]));
    const betaCall = track(h.session(beta).run('app', [{ sql: 'SELECT 1 AS n' }]));
    await flush();
    assert.ok(betaCall.value, 'beta finished while alpha waits on its credentials');
    assert.equal(alphaCall.settled, false);
  });

  it("S91 (3) alpha's errors name alpha", async () => {
    const h = harness({ driver: { connectError: (attempt, target) => (target.server.startsWith('alpha') ? { kind: 'unreachable', message: 'connect ECONNREFUSED' } : undefined) } });
    const alpha = bind('alpha', { retry: { maxRetries: 0 } });
    const call = track(h.session(alpha).run('app', [{ sql: 'SELECT 1 AS n' }]));
    await flush();
    assert.equal(call.error?.environment, 'alpha');
    assert.match(call.error.message, /^alpha: /);
    assert.equal(call.error.code, 'unreachable');
  });

  it("S91 (4) RETIRE retiring alpha closes its idle connections at once and its in-use one on release, refuses new checkouts, and never touches beta", async () => {
    const h = harness();
    const alpha = bind('alpha');
    const beta = bind('beta');
    await h.session(alpha).run('app', [{ sql: 'SELECT 1 AS n' }]);
    await h.session(beta).run('app', [{ sql: 'SELECT 1 AS n' }]);
    const settings = effectiveSettings(alpha);
    const inUse = await h.registry.checkout({ binding: alpha, role: 'read', settings, identity: h.identity, auth: alpha.auth, database: 'reporting', appName: 'test', deadline: 1e9 });
    await h.registry.retire('alpha', 'read');
    await flush();
    const closedIds = h.driver.log.filter((entry) => entry.event === 'closed').map((entry) => entry.id);
    assert.deepEqual(closedIds, [1], 'the idle alpha connection closed; the in-use one and beta stay open');
    inUse.release({ reusable: true });
    await flush();
    assert.deepEqual(h.driver.log.filter((entry) => entry.event === 'closed').map((entry) => entry.id), [1, 3]);
    await assert.rejects(h.session(alpha).run('app', [{ sql: 'SELECT 1 AS n' }]), { code: 'config-invalid', environment: 'alpha' });
    await h.session(beta).run('app', [{ sql: 'SELECT 2 AS n' }]);
    assert.equal(h.registry.stats().pools[poolOf('beta', READER)].open, 1);
  });

  it('RETIRE the connection-identity comparison names what changed', () => {
    const before = bind('alpha');
    const after = bind('alpha', { port: 14333, connection: { encrypt: 'strict' } });
    const same = compareConnectionIdentity(before, bind('alpha'), 'read', effectiveSettings(before), effectiveSettings(bind('alpha')));
    assert.deepEqual(same, { same: true, changed: [] });
    const moved = compareConnectionIdentity(before, after, 'read', effectiveSettings(before), effectiveSettings(after));
    assert.deepEqual(moved, { same: false, changed: ['port', 'tls'] });
    const other = bind('alpha', { auth: { type: 'sql-login', user: { env: 'OTHER_USER' }, password: { env: 'OTHER_PASSWORD' } }, databases: ['app'] });
    assert.deepEqual(compareConnectionIdentity(before, other, 'read', effectiveSettings(before), effectiveSettings(other)).changed, ['database', 'role']);
  });

  const checkoutOn = (h, binding) =>
    h.registry.checkout({ binding, role: 'read', settings: effectiveSettings(binding), identity: h.identity, auth: binding.auth, database: 'app', appName: 'test', deadline: 1e9 });

  it('RETIRE after a TLS-tightening replace, a pool an earlier call re-creates with the old settings lends its idle connection to no call with the new ones', async () => {
    const h = harness();
    const trusting = bind('alpha', { server: '127.0.0.1', local: true, connection: { trustServerCertificate: true } });
    const strict = bind('alpha', { server: '127.0.0.1', local: true });
    (await checkoutOn(h, trusting)).release({ reusable: true });
    await h.registry.retire('alpha', 'read', { replace: true });
    (await checkoutOn(h, trusting)).release({ reusable: true });
    const lease = await checkoutOn(h, strict);
    assert.equal(lease.fresh, true, 'the strict call opened its own connection');
    assert.deepEqual(opens(h.driver).map(({ target }) => target.tls.trustServerCertificate), [true, true, false]);
    const again = await checkoutOn(h, trusting);
    assert.equal(again.fresh, false, 'a call with the old settings still reuses the connection opened with them');
    assert.equal(h.driver.connects(), 3);
  });

  it('RETIRE removing the write role of a principal the read role shares refuses writes and keeps reads working on a fresh pool', async () => {
    const h = harness();
    const alpha = bind('alpha', { write: { auth: READER } });
    const request = (role) => ({ binding: alpha, role, settings: effectiveSettings(alpha), identity: h.identity, auth: READER, database: 'app', appName: 'test', deadline: 1e9 });
    (await h.registry.checkout(request('read'))).release({ reusable: true });
    (await h.registry.checkout(request('write'))).release({ reusable: true });
    assert.equal(h.driver.connects(), 1, 'both roles share one pool');
    await h.registry.retire('alpha', 'write');
    await assert.rejects(h.registry.checkout(request('write')), { code: 'config-invalid', environment: 'alpha' });
    const read = await h.registry.checkout(request('read'));
    assert.equal(read.fresh, true, 'the read role opened a new connection, not one from the retired pool');
    read.release({ reusable: true });
    assert.equal(h.driver.connects(), 2);
  });

  it('RETIRE a replaced pool whose connection is still in use counts toward maxPools until that connection closes', async () => {
    const h = harness({ limits: { maxPools: 1 } });
    const inUse = await checkoutOn(h, bind('alpha'));
    await h.registry.retire('alpha', 'read', { replace: true });
    const next = track(checkoutOn(h, bind('alpha', { databases: ['app'] })));
    await flush();
    assert.equal(next.settled, false, 'the new pool waits while the replaced one holds a connection');
    assert.equal(h.registry.stats().heldPools, 1);
    assert.equal(h.driver.connects(), 1);
    inUse.release({ reusable: true });
    await flush();
    assert.ok(next.value, 'granted once the replaced pool closed its last connection');
    assert.equal(h.driver.connects(), 2);
    assert.equal(h.registry.stats().heldPools, 1);
  });
});

describe('connection caps', () => {
  it('S92 opens per pool stay at poolMax, an unused environment opens nothing, idle connections close, and a waiter past the cap is busy', async () => {
    const h = harness({ driver: { answer: (sql, { batch }) => (batch ? undefined : 'hang') } });
    const alpha = bind('alpha', { connection: { poolMax: 2, idleTimeoutMs: 5_000 }, limits: { requestTimeoutMs: 1_000, wallClockMs: 1_000, lockTimeoutMs: 100 } });
    h.session(bind('gamma'));
    const calls = [1, 2, 3, 4].map((n) => track(h.session(alpha).run('app', [{ sql: `SELECT ${n} AS n` }])));
    await flush();
    assert.equal(h.driver.state.maxOpen, 2);
    h.clock.advance(1_000);
    await flush();
    assert.deepEqual(calls.map((call) => call.error?.code), ['timeout', 'timeout', 'busy', 'busy']);
    assert.ok(opens(h.driver).every(({ target }) => target.server.startsWith('alpha')), 'gamma, a session never called, opened nothing');
    assert.deepEqual(Object.keys(h.registry.stats().pools), [poolOf('alpha', READER)]);
    const idle = harness();
    await idle.session(alpha).run('app', [{ sql: 'SELECT 1 AS n' }]);
    assert.equal(idle.driver.state.open, 1);
    idle.clock.advance(5_000);
    await flush();
    assert.equal(idle.driver.state.open, 0, 'closed after idleTimeoutMs');
  });

  it('S92 with limits.maxPools 1 the process never holds connections for two pools at once', async () => {
    const h = harness({ limits: { maxPools: 1 } });
    const held = [];
    const open = h.driver.open;
    h.driver.open = (target, options) => {
      held.push(h.registry.stats().heldPools);
      return open(target, options);
    };
    await h.session(bind('alpha')).run('app', [{ sql: 'SELECT 1 AS n' }]);
    await h.session(bind('beta')).run('app', [{ sql: 'SELECT 1 AS n' }]);
    await h.session(bind('alpha')).run('app', [{ sql: 'SELECT 1 AS n' }]);
    await flush();
    assert.deepEqual(held, [1, 1, 1], 'at each open the only pool holding a slot is the one opening');
    assert.equal(h.registry.stats().heldPools, 1);
    assert.equal(h.driver.connects(), 3, 'each switch closed the other pool first');
  });

  it('S92 limits.maxInFlightPerHost queues a call to a busy host until its budget, without opening', async () => {
    const h = harness({ limits: { maxInFlightPerHost: 1 }, driver: { answer: (sql, { batch }) => (batch ? undefined : 'hang') } });
    const shared = { server: 'shared-db.example.test', limits: { requestTimeoutMs: 1_000, wallClockMs: 1_000, lockTimeoutMs: 100 } };
    const first = track(h.session(bind('alpha', shared)).run('app', [{ sql: 'SELECT 1 AS n' }]));
    const second = track(h.session(bind('beta', shared)).run('app', [{ sql: 'SELECT 1 AS n' }]));
    await flush();
    assert.equal(h.driver.attempts(), 1);
    h.clock.advance(1_000);
    await flush();
    assert.equal(first.error?.code, 'timeout');
    assert.equal(second.error?.code, 'busy');
  });

  it("S92 an environment's limits.maxInFlight overrides limits.maxInFlightPerHost for its calls, above or below it", async () => {
    const hang = { answer: (sql, { batch }) => (batch ? undefined : 'hang') };
    const budget = { requestTimeoutMs: 1_000, wallClockMs: 1_000, lockTimeoutMs: 100 };
    const raised = harness({ limits: { maxInFlightPerHost: 1 }, driver: hang });
    const roomy = bind('alpha', { server: 'shared-db.example.test', limits: { ...budget, maxInFlight: 2 } });
    for (const n of [1, 2]) track(raised.session(roomy).run('app', [{ sql: `SELECT ${n} AS n` }]));
    await flush();
    assert.equal(raised.driver.attempts(), 2, 'the environment cap of 2 replaced the process-wide 1');

    const lowered = harness({ limits: { maxInFlightPerHost: 8 }, driver: hang });
    const tight = bind('alpha', { server: 'shared-db.example.test', limits: { ...budget, maxInFlight: 1 } });
    for (const n of [1, 2]) track(lowered.session(tight).run('app', [{ sql: `SELECT ${n} AS n` }]));
    await flush();
    assert.equal(lowered.driver.attempts(), 1, 'the environment cap of 1 held the second call under the process-wide 8');
  });

  it("S92 a call past its environment's limits.maxInFlight waits and fails busy while another environment on the host still runs", async () => {
    const h = harness({ driver: { answer: (sql, { batch }) => (batch || !sql.includes('hang') ? undefined : 'hang') } });
    const budget = { requestTimeoutMs: 1_000, wallClockMs: 1_000, lockTimeoutMs: 100 };
    const alpha = bind('alpha', { server: 'shared-db.example.test', limits: { ...budget, maxInFlight: 1 } });
    const beta = bind('beta', { server: 'shared-db.example.test', limits: budget });
    const first = track(h.session(alpha).run('app', [{ sql: "SELECT 'hang' AS n" }]));
    const second = track(h.session(alpha).run('app', [{ sql: 'SELECT 1 AS n' }]));
    await flush();
    const betaCalls = [1, 2].map((n) => track(h.session(beta).run('app', [{ sql: `SELECT ${n} AS n` }])));
    await flush();
    assert.ok(betaCalls.every((call) => call.settled && call.value !== undefined), 'beta ran while alpha sat at its cap');
    assert.equal(second.settled, false, "alpha's second call waits for alpha's own cap");
    h.clock.advance(1_000);
    await flush();
    assert.equal(first.error?.code, 'timeout');
    assert.equal(second.error?.code, 'busy');
    assert.equal(h.registry.stats().inFlightByEnvironment.alpha ?? 0, 0);
  });
});

describe('fan-out across databases', () => {
  it('S94 with poolMax 2, alternating two databases makes 2 connects, a sweep pays only for databases not idle-held, and an evicted connection closes before the next opens', async () => {
    const h = harness();
    const alpha = bind('alpha', { connection: { poolMax: 2 } });
    const session = h.session(alpha);
    for (const database of ['app', 'reporting', 'app', 'reporting', 'app']) await session.run(database, [{ sql: 'SELECT 1 AS n' }]);
    assert.equal(h.driver.connects(), 2);
    for (const database of ['app', 'reporting', 'shop_east', 'shop_west']) await session.run(database, [{ sql: 'SELECT 1 AS n' }]);
    assert.equal(h.driver.connects(), 4, 'the sweep over 4 databases opened 4 minus the 2 already idle');
    assert.equal(h.driver.state.maxOpen, 2);
    const order = h.driver.log.filter((entry) => entry.event === 'open' || entry.event === 'closed').map((entry) => `${entry.event}:${entry.id}`);
    assert.deepEqual(order, ['open:1', 'open:2', 'closed:1', 'open:3', 'closed:2', 'open:4']);
  });
});

describe('the breaker', () => {
  const failing = { kind: 'unreachable', message: 'connect ECONNREFUSED' };

  it('BREAKER opens after 5 connect failures, fails fast, lets one trial through after the break, doubles it on a failed trial and closes on success', async () => {
    let fail = true;
    const h = harness({ driver: { connectError: (attempt, target) => (fail && target.server.startsWith('alpha') ? failing : undefined) } });
    const alpha = bind('alpha', { retry: { maxRetries: 0 } });
    const beta = bind('beta');
    const call = () => h.session(alpha).run('app', [{ sql: 'SELECT 1 AS n' }]);
    for (let i = 0; i < 5; i += 1) await assert.rejects(call(), { code: 'unreachable', phase: 'connect' });
    assert.equal(h.driver.attempts(), 5);
    await assert.rejects(call(), { code: 'unreachable', phase: 'breaker' });
    assert.equal(h.driver.attempts(), 5, 'an open breaker opens nothing');
    await h.session(beta).run('app', [{ sql: 'SELECT 1 AS n' }]);
    h.clock.advance(30_000);
    await assert.rejects(call(), { code: 'unreachable', phase: 'connect' });
    assert.equal(h.driver.attempts(), 7, 'the trial reached the driver');
    h.clock.advance(30_000);
    await assert.rejects(call(), { phase: 'breaker' });
    h.clock.advance(30_000);
    fail = false;
    await call();
    await call();
    assert.equal(h.clock.pending() > 0, true);
    assert.ok(h.lines.some((line) => line.includes('event=breaker-open')));
  });

  it('BREAKER doubles the break up to maxBreakMs', async () => {
    const h = harness({ driver: { connectError: failing } });
    const alpha = bind('alpha', { retry: { maxRetries: 0 }, breaker: { failureThreshold: 1, breakMs: 100, maxBreakMs: 250 } });
    const call = () => h.session(alpha).run('app', [{ sql: 'SELECT 1 AS n' }]);
    await assert.rejects(call(), { phase: 'connect' });
    for (const breakMs of [100, 200, 250, 250]) {
      h.clock.advance(breakMs - 1);
      await assert.rejects(call(), { phase: 'breaker' });
      h.clock.advance(1);
      await assert.rejects(call(), { phase: 'connect' });
    }
  });

  it('BREAKER enabled false never holds a call off, however many connects fail', async () => {
    const h = harness({ driver: { connectError: failing } });
    const alpha = bind('alpha', { retry: { maxRetries: 0 }, breaker: { enabled: false, failureThreshold: 1 } });
    for (let i = 0; i < 10; i += 1) await assert.rejects(h.session(alpha).run('app', [{ sql: 'SELECT 1 AS n' }]), { code: 'unreachable', phase: 'connect' });
    assert.equal(h.driver.attempts(), 10, 'every call reached the driver');
    assert.equal(h.lines.some((line) => line.includes('event=breaker-open')), false);
  });

  it('BREAKER auth, TLS and config failures do not count', async () => {
    for (const kind of ['login', 'tls', 'config']) {
      const h = harness({ driver: { connectError: { kind, number: kind === 'login' ? 18456 : undefined, message: 'refused' } } });
      const alpha = bind('alpha', { breaker: { failureThreshold: 2 } });
      for (let i = 0; i < 4; i += 1) await assert.rejects(h.session(alpha).run('app', [{ sql: 'SELECT 1 AS n' }]));
      assert.equal(h.driver.attempts(), 4, `${kind} failures never opened the breaker`);
    }
  });

  it('BREAKER a missing database (4060) leaves other databases readable and never opens it', async () => {
    const h = harness({
      driver: { connectError: (attempt, target) => (target.database === 'gone' ? { kind: 'login', number: 4060, message: 'Cannot open database "gone".' } : undefined) },
    });
    const alpha = bind('alpha', { retry: { maxRetries: 0 }, breaker: { failureThreshold: 2 } });
    for (let i = 0; i < 5; i += 1) await assert.rejects(h.session(alpha).run('gone', [{ sql: 'SELECT 1 AS n' }]), { code: 'database-unavailable', phase: 'connect' });
    await h.session(alpha).run('app', [{ sql: 'SELECT 1 AS n' }]);
    assert.equal(h.lines.some((line) => line.includes('event=breaker-open')), false);
  });

  it('BREAKER a throttled sign-in (40501) still opens it and a failed trial doubles the break', async () => {
    const h = harness({ driver: { connectError: { kind: 'login', number: 40501, message: 'busy' } } });
    const alpha = bind('alpha', { retry: { maxRetries: 0 }, breaker: { failureThreshold: 2, breakMs: 100, maxBreakMs: 1_000 } });
    const call = () => h.session(alpha).run('app', [{ sql: 'SELECT 1 AS n' }]);
    await assert.rejects(call(), { phase: 'connect' });
    await assert.rejects(call(), { phase: 'connect' });
    await assert.rejects(call(), { phase: 'breaker' });
    h.clock.advance(100);
    await assert.rejects(call(), { phase: 'connect' }, 'the trial reached the driver');
    h.clock.advance(100);
    await assert.rejects(call(), { phase: 'breaker' }, 'the failed trial doubled the break to 200 ms');
  });

  it('BREAKER a database-level refusal neither resets the count nor closes a half-open breaker', async () => {
    const state = { appFails: true };
    const h = harness({
      driver: {
        connectError: (attempt, target) => {
          if (target.database === 'gone') return { kind: 'login', number: 40613, message: 'not available' };
          return state.appFails ? failing : undefined;
        },
      },
    });
    const alpha = bind('alpha', { retry: { maxRetries: 0 }, breaker: { failureThreshold: 2, breakMs: 100, maxBreakMs: 1_000 } });
    const app = () => h.session(alpha).run('app', [{ sql: 'SELECT 1 AS n' }]);
    const gone = () => h.session(alpha).run('gone', [{ sql: 'SELECT 1 AS n' }]);
    await assert.rejects(app(), { phase: 'connect' });
    await assert.rejects(gone(), { phase: 'connect' });
    await assert.rejects(app(), { phase: 'connect' });
    await assert.rejects(app(), { phase: 'breaker' }, 'the refusal between the two app failures did not reset the count');
    h.clock.advance(100);
    await assert.rejects(gone(), { phase: 'connect' }, 'the refused read was the half-open trial');
    assert.equal(h.lines.some((line) => line.includes('event=breaker-closed')), false);
    await assert.rejects(app(), { phase: 'connect' }, 'the trial was released, so the next call is the trial');
  });

  describe('a half-open trial that ends without a connect result hands the trial to the next call', () => {
    function trialSetup({ retry = { maxRetries: 0 }, ...options }) {
      const h = harness(options);
      const alpha = bind('alpha', { retry, breaker: { failureThreshold: 1, breakMs: 100, maxBreakMs: 1_000 } });
      return { h, call: (runOptions) => h.session(alpha).run('app', [{ sql: 'SELECT 1 AS n' }], runOptions) };
    }

    it('when the credential lookup fails', async () => {
      const state = { lookupFails: false };
      const { h, call } = trialSetup({
        driver: { connectError: (attempt) => (attempt === 1 ? failing : undefined) },
        authentication: () => {
          if (state.lookupFails) throw new Error('no secret');
          return { type: 'default', options: { userName: 'fake', password: 'fake' } };
        },
      });
      await assert.rejects(call(), { phase: 'connect' });
      h.clock.advance(100);
      state.lookupFails = true;
      await assert.rejects(call(), { code: 'auth-failed', phase: 'secret' });
      state.lookupFails = false;
      await call();
    });

    it('when the client cancels during the connect', async () => {
      const { h, call } = trialSetup({
        driver: { connectError: (attempt) => (attempt === 1 ? failing : undefined), connectHang: (attempt) => attempt === 2 },
      });
      await assert.rejects(call(), { phase: 'connect' });
      h.clock.advance(100);
      const controller = new AbortController();
      const trial = track(call({ signal: controller.signal }));
      await flush();
      await assert.rejects(call(), { phase: 'breaker' }, 'the trial is taken');
      controller.abort();
      await flush();
      assert.equal(trial.error?.cancelled, true);
      await call();
    });

    it('when the client cancels during the retry delay', async () => {
      const { h, call } = trialSetup({
        driver: { connectError: (attempt) => (attempt <= 3 ? { kind: 'login', number: 40501, message: 'busy' } : undefined) },
        retry: { maxRetries: 1 },
      });
      const opening = track(call());
      await flush();
      h.clock.advance(10_000);
      await flush();
      assert.equal(opening.error?.phase, 'connect');
      h.clock.advance(100);
      const controller = new AbortController();
      const trial = track(call({ signal: controller.signal }));
      await flush();
      assert.equal(h.driver.attempts(), 3);
      await assert.rejects(call(), { phase: 'breaker' }, 'the trial spans the retry delay');
      controller.abort();
      await flush();
      assert.equal(trial.error?.cancelled, true);
      await call();
    });
  });

  describe('an expected refusal (a read of master on Azure SQL Database)', () => {
    /** app fails to connect while appFails; master always refuses the login with 4060. */
    function refusing(breaker) {
      const state = { appFails: true };
      const h = harness({
        driver: {
          connectError: (attempt, target) => {
            if (target.database === 'master') return { kind: 'login', number: 4060, message: 'Cannot open database "master".' };
            return state.appFails ? failing : undefined;
          },
        },
      });
      const alpha = bind('alpha', { retry: { maxRetries: 0 }, breaker });
      const app = () => h.session(alpha).run('app', [{ sql: 'SELECT 1 AS n' }]);
      const master = () => h.session(alpha).run('master', [{ sql: 'SELECT 1 AS n' }], { refusalExpected: true });
      return { h, app, master, state };
    }

    it('leaves the failure count where it was', async () => {
      const { h, app, master } = refusing({ failureThreshold: 2 });
      await assert.rejects(app(), { phase: 'connect' });
      await assert.rejects(master(), { phase: 'connect' });
      await assert.rejects(app(), { phase: 'connect' });
      const attempts = h.driver.attempts();
      await assert.rejects(app(), { phase: 'breaker' }, 'the two app failures opened the breaker; the refusal between them neither reset nor added to the count');
      assert.equal(h.driver.attempts(), attempts);
    });

    it('neither closes a half-open breaker nor keeps its trial', async () => {
      const { h, app, master } = refusing({ failureThreshold: 1, breakMs: 100, maxBreakMs: 1_000 });
      await assert.rejects(app(), { phase: 'connect' });
      h.clock.advance(100);
      await assert.rejects(master(), { phase: 'connect' }, 'the refused read was the half-open trial');
      assert.equal(h.lines.some((line) => line.includes('event=breaker-closed')), false, 'the refusal did not close the breaker');
      const attempts = h.driver.attempts();
      await assert.rejects(app(), { phase: 'connect' }, 'the trial was released, so the next call is the trial');
      assert.equal(h.driver.attempts(), attempts + 1);
      await assert.rejects(app(), { phase: 'breaker' });
    });
  });
});

describe('connect retry', () => {
  const faults = [
    { name: 'login failure 18456', error: { kind: 'login', number: 18456, message: 'Login failed.' }, retriesRead: false },
    { name: 'transient 40613 at connect', error: { kind: 'login', number: 40613, message: 'not available' }, retriesRead: true },
    { name: 'socket reset', error: { kind: 'unreachable', transient: true, code: 'ESOCKET', message: 'read ECONNRESET' }, retriesRead: true },
    { name: 'connect timeout', error: { kind: 'timeout', code: 'ETIMEOUT', message: 'timed out' }, retriesRead: false },
  ];
  for (const role of ['read', 'write']) {
    for (const fault of faults) {
      it(`S89 ${role}, ${fault.name}: ${role === 'read' && fault.retriesRead ? 'one more connect after the delay' : 'no retry'}, and no statement sent`, async () => {
        const h = harness({ driver: { connectError: fault.error } });
        const alpha = bind('alpha', {}, { write: true });
        const call = track(h.session(alpha, role).run('app', [{ sql: 'SELECT 1 AS n' }]));
        await flush();
        h.clock.advance(5_000);
        await flush();
        assert.ok(call.error, 'the call failed');
        assert.equal(h.driver.attempts(), role === 'read' && fault.retriesRead ? 2 : 1);
        assert.equal(h.driver.sends(), 0);
      });
    }
    it(`S89 ${role}, permission error after send: one send, no retry`, async () => {
      const h = harness({ driver: { answer: (sql, { batch }) => (batch ? undefined : new DriverError('permission denied', { kind: 'server', number: 229 })) } });
      const alpha = bind('alpha', {}, { write: true });
      await assert.rejects(h.session(alpha, role).run('app', [{ sql: 'SELECT 1 AS n' }]), { kind: 'server', outcome: 'server-error' });
      assert.equal(h.driver.sends(), 1);
      assert.equal(h.driver.attempts(), 1);
    });
    it(`S89 ${role}, connection lost after send: one send, no retry`, async () => {
      const h = harness({ driver: { lossAfterSend: () => true } });
      const alpha = bind('alpha', {}, { write: true });
      await assert.rejects(h.session(alpha, role).run('app', [{ sql: 'SELECT 1 AS n' }]), { sent: true });
      assert.equal(h.driver.sends(), 1);
      assert.equal(h.driver.attempts(), 1);
    });
  }

  it('S89 a read whose connect fails with 40613 succeeds on the retry after the 5000 ms delay', async () => {
    const h = harness({ driver: { connectError: (attempt) => (attempt === 1 ? { kind: 'login', number: 40613, message: 'not available' } : undefined) } });
    const call = track(h.session(bind('alpha')).run('app', [{ sql: 'SELECT 1 AS n' }]));
    await flush();
    h.clock.advance(4_999);
    await flush();
    assert.equal(h.driver.attempts(), 1);
    h.clock.advance(1);
    await flush();
    assert.equal(h.driver.attempts(), 2);
    await flush();
    assert.ok(call.value, 'the read succeeded');
    assert.ok(h.lines.some((line) => /event=retry .*number=40613/.test(line)));
  });

  it('S89 no retry when the budget left cannot cover the delay', async () => {
    const h = harness({ driver: { connectError: { kind: 'login', number: 40613, message: 'not available' } } });
    const call = track(h.session(bind('alpha', { limits: { requestTimeoutMs: 3_000, wallClockMs: 4_000, lockTimeoutMs: 100 } })).run('app', [{ sql: 'SELECT 1 AS n' }]));
    await flush();
    assert.equal(call.error?.code, 'database-unavailable');
    assert.equal(h.driver.attempts(), 1);
  });

  it('4060 and 40613 report database-unavailable with list_databases guidance while 18456 stays auth-failed and 40501/network stay unreachable', async () => {
    for (const number of [4060, 40613]) {
      for (const role of ['read', 'write']) {
        const h = harness({ driver: { connectError: { kind: 'login', number, message: `Database error ${number}` } } });
        const alpha = bind('alpha', { retry: { maxRetries: 0 } }, { write: true });
        await assert.rejects(h.session(alpha, role).run('app', [{ sql: 'SELECT 1 AS n' }]), (error) => {
          assert.equal(error.code, 'database-unavailable');
          assert.equal(error.phase, 'connect');
          assert.match(error.refusal.next, /\blist_databases\b/);
          assert.doesNotMatch(error.refusal.next, /server and port/i);
          return true;
        });
      }
    }

    for (const role of ['read', 'write']) {
      const h = harness({ driver: { connectError: { kind: 'login', number: 4060, message: 'Cannot open database "app".' } } });
      const alpha = bind('alpha', {}, { write: true });
      const call = track(h.session(alpha, role).run('app', [{ sql: 'SELECT 1 AS n' }]));
      await flush();
      h.clock.advance(5_000);
      await flush();
      assert.equal(call.error?.code, 'database-unavailable');
      assert.equal(h.driver.attempts(), role === 'read' ? 2 : 1);
    }

    const authHarness = harness({ driver: { connectError: { kind: 'login', number: 18456, message: 'Login failed.' } } });
    await assert.rejects(authHarness.session(bind('alpha', { retry: { maxRetries: 0 } })).run('app', [{ sql: 'SELECT 1 AS n' }]), { code: 'auth-failed', phase: 'connect' });

    const throttledHarness = harness({ driver: { connectError: { kind: 'login', number: 40501, message: 'Service is currently busy.' } } });
    await assert.rejects(throttledHarness.session(bind('alpha', { retry: { maxRetries: 0 } })).run('app', [{ sql: 'SELECT 1 AS n' }]), { code: 'unreachable', phase: 'connect' });

    const networkHarness = harness({ driver: { connectError: { kind: 'unreachable', message: 'connect ECONNREFUSED' } } });
    await assert.rejects(networkHarness.session(bind('alpha', { retry: { maxRetries: 0 } })).run('app', [{ sql: 'SELECT 1 AS n' }]), { code: 'unreachable', phase: 'connect' });
  });

  it('S89 40501 waits at least 10000 ms before the retry', async () => {
    const h = harness({ driver: { connectError: (attempt) => (attempt === 1 ? { kind: 'login', number: 40501, message: 'busy' } : undefined) } });
    const call = track(h.session(bind('alpha')).run('app', [{ sql: 'SELECT 1 AS n' }]));
    await flush();
    h.clock.advance(9_999);
    await flush();
    assert.equal(h.driver.attempts(), 1);
    h.clock.advance(1);
    await flush();
    assert.ok(call.value);
  });
});

describe('S87 (2) an authentication error on a reused connection', () => {
  /** A harness whose password rotates when the hook re-fetches, and whose connection 1 refuses its second guard batch as a rotated login. */
  function rotating({ hook = true } = {}) {
    let password = 'before-rotation';
    const guards = new Map();
    const heard = [];
    const h = harness({
      driver: {
        answer: (sql, { batch, connection }) => {
          if (!batch || !sql.startsWith('IF @@TRANCOUNT > 0 ROLLBACK;')) return undefined;
          const sent = (guards.get(connection.id) ?? 0) + 1;
          guards.set(connection.id, sent);
          return connection.id === 1 && sent === 2 ? new DriverError("Login failed for user 'reader'.", { kind: 'login', number: 18456 }) : undefined;
        },
      },
      authentication: () => ({ type: 'default', options: { userName: 'reader', password } }),
      onLoginFailure: async (event) => {
        heard.push(event);
        if (!hook) return false;
        password = 'after-rotation';
        return true;
      },
    });
    return { h, heard };
  }
  const passwords = (h) => opens(h.driver).map(({ target }) => target.authentication.options.password);

  it('S87 (2) a read discards the connection, re-fetches the credential once and succeeds on a fresh connection', async () => {
    const { h, heard } = rotating();
    const alpha = bind('alpha');
    await h.session(alpha).run('app', [{ sql: 'SELECT 1 AS n' }]);
    const results = await h.session(alpha).run('app', [{ sql: 'SELECT 2 AS n' }]);
    assert.equal(results.length, 1);
    assert.deepEqual(passwords(h), ['before-rotation', 'after-rotation']);
    assert.deepEqual(heard, [{ environment: 'alpha', role: 'read', windowMs: 60_000 }]);
    assert.ok(h.driver.log.some((entry) => entry.event === 'close' && entry.id === 1), 'the rotated connection was discarded');
    assert.equal(requests(h.driver).filter((entry) => entry.sql === 'SELECT 2 AS n').length, 1, 'the statement was sent once, on the fresh connection');
  });

  it('S87 (2) a reused connection that refuses its sign-in re-fetches the credential even on a read that expects a refusal', async () => {
    const { h, heard } = rotating();
    const alpha = bind('alpha');
    await h.session(alpha).run('master', [{ sql: 'SELECT 1 AS n' }], { refusalExpected: true });
    const results = await h.session(alpha).run('master', [{ sql: 'SELECT 2 AS n' }], { refusalExpected: true });
    assert.equal(results.length, 1);
    assert.deepEqual(heard, [{ environment: 'alpha', role: 'read', windowMs: 60_000 }], 'an earlier sign-in succeeded, so the refusal means a rotated credential');
    assert.deepEqual(passwords(h), ['before-rotation', 'after-rotation']);
  });

  it('S87 (2) a write re-fetches the credential but never retries', async () => {
    const { h, heard } = rotating();
    const alpha = bind('alpha', {}, { write: true });
    await h.session(alpha, 'write').run('app', [{ sql: 'SELECT 1 AS n' }]);
    await assert.rejects(h.session(alpha, 'write').run('app', [{ sql: 'SELECT 2 AS n' }]), { code: 'auth-failed', environment: 'alpha' });
    assert.deepEqual(passwords(h), ['before-rotation']);
    assert.deepEqual(heard, [{ environment: 'alpha', role: 'write', windowMs: 60_000 }]);
  });

  it('S87 (2) a read with its retry turned off fails auth-failed and opens nothing new', async () => {
    const { h } = rotating();
    const alpha = bind('alpha', { retry: { maxRetries: 0 } });
    await h.session(alpha).run('app', [{ sql: 'SELECT 1 AS n' }]);
    await assert.rejects(h.session(alpha).run('app', [{ sql: 'SELECT 2 AS n' }]), { code: 'auth-failed' });
    assert.deepEqual(passwords(h), ['before-rotation']);
  });

  it('S87 (2) with nothing re-fetched there is no retry', async () => {
    const { h, heard } = rotating({ hook: false });
    const alpha = bind('alpha');
    await h.session(alpha).run('app', [{ sql: 'SELECT 1 AS n' }]);
    await assert.rejects(h.session(alpha).run('app', [{ sql: 'SELECT 2 AS n' }]), { code: 'auth-failed' });
    assert.equal(heard.length, 1);
    assert.deepEqual(passwords(h), ['before-rotation']);
  });
});

describe('the login-failure hook', () => {
  it('LOGIN-HOOK 18456 calls the hook once per environment and role per 60 s window, and with no re-fetch makes no retry', async () => {
    const heard = [];
    const h = harness({ driver: { connectError: { kind: 'login', number: 18456, message: 'Login failed.' } }, onLoginFailure: (event) => heard.push(event) && false });
    const alpha = bind('alpha', {}, { write: true });
    const call = (role) => h.session(alpha, role).run('app', [{ sql: 'SELECT 1 AS n' }]);
    await assert.rejects(call('read'), { code: 'auth-failed' });
    await assert.rejects(call('read'), { code: 'auth-failed' });
    await assert.rejects(call('write'), { code: 'auth-failed' });
    assert.deepEqual(heard, [
      { environment: 'alpha', role: 'read', windowMs: 60_000 },
      { environment: 'alpha', role: 'write', windowMs: 60_000 },
    ]);
    assert.equal(h.driver.attempts(), 3);
    h.clock.advance(60_000);
    await assert.rejects(call('read'));
    assert.equal(heard.length, 3);
  });

  it('LOGIN-HOOK a hook that re-fetched retries the connect once', async () => {
    const h = harness({
      driver: { connectError: (attempt) => (attempt === 1 ? { kind: 'login', number: 18456, message: 'Login failed.' } : undefined) },
      onLoginFailure: async () => true,
    });
    await h.session(bind('alpha')).run('app', [{ sql: 'SELECT 1 AS n' }]);
    assert.equal(h.driver.attempts(), 2);
  });

  it('LOGIN-HOOK the retry after a re-fetch signs in with the re-fetched credential', async () => {
    let password = 'before-refetch';
    const h = harness({
      driver: { connectError: (attempt) => (attempt === 1 ? { kind: 'login', number: 18456, message: 'Login failed.' } : undefined) },
      authentication: () => ({ type: 'default', options: { userName: 'reader', password } }),
      onLoginFailure: async () => {
        password = 'after-refetch';
        return true;
      },
    });
    await h.session(bind('alpha')).run('app', [{ sql: 'SELECT 1 AS n' }]);
    assert.deepEqual(opens(h.driver).map(({ target }) => target.authentication.options.password), ['before-refetch', 'after-refetch']);
  });

  it('LOGIN-HOOK a write never retries its connect, even when the hook re-fetched', async () => {
    const h = harness({ driver: { connectError: { kind: 'login', number: 18456, message: 'Login failed.' } }, onLoginFailure: async () => true });
    await assert.rejects(h.session(bind('alpha', {}, { write: true }), 'write').run('app', [{ sql: 'SELECT 1 AS n' }]), { code: 'auth-failed' });
    assert.equal(h.driver.attempts(), 1);
  });

  it("LOGIN-HOOK a re-fetch retry counts against the one retry a read gets", async () => {
    const h = harness({
      driver: { connectError: (attempt) => (attempt === 1 ? { kind: 'login', number: 40613, message: 'not available' } : { kind: 'login', number: 18456, message: 'Login failed.' }) },
      onLoginFailure: async () => true,
    });
    const call = track(h.session(bind('alpha')).run('app', [{ sql: 'SELECT 1 AS n' }]));
    await flush();
    h.clock.advance(5_000);
    await flush();
    await flush();
    assert.equal(call.error?.code, 'auth-failed');
    assert.equal(h.driver.attempts(), 2, "the transient retry used the call's one retry, so the 18456 does not retry");
  });
});

describe('round trips per call', () => {
  it('S137 a query sends the guard batch, the statement and the @@TRANCOUNT probe, on a new and on a reused connection', async () => {
    const h = harness();
    const session = h.session(bind('alpha', { expect: { serverName: 'ALPHA', engineEdition: 3 } }));
    await session.run('app', [{ sql: 'SELECT 1 AS n' }]);
    assert.equal(requests(h.driver).length, 3);
    await session.run('app', [{ sql: 'SELECT 1 AS n' }]);
    assert.equal(requests(h.driver).length, 6, 'a reused connection costs the same 3 round trips: no reset, the identity check rides the guard batch');
    assert.equal(h.driver.connects(), 1);
    assert.equal(h.driver.log.filter((entry) => entry.event === 'reset').length, 0);
  });
});
