import { createFakeClock } from '../../../src/adapters/clock/fake.mjs';
import { createFakeDriver } from '../../../src/adapters/driver/fake.mjs';
import { createFakeIdentity } from '../../../src/adapters/identity/fake.mjs';
import { principalKey } from '../../../src/kernel/config/merge.mjs';
import { bindRegistration } from '../../../src/kernel/config/registration.mjs';
import { createPoolRegistry, poolKey } from '../../../src/kernel/session/pool-registry.mjs';
import { createSession, formatEvent } from '../../../src/kernel/session/session.mjs';

/** The stats key of an environment's pool for one principal. */
export const poolOf = (environment, auth) => poolKey(environment, principalKey(auth));

export const READER = { type: 'sql-login', user: { env: 'ALPHA_READER_USER' }, password: { env: 'ALPHA_READER_PASSWORD' } };
export const WRITER = { type: 'sql-login', user: { env: 'ALPHA_WRITER_USER' }, password: { env: 'ALPHA_WRITER_PASSWORD' } };

/** Lets setImmediate callbacks and the promise chains they settle run. */
export async function flush(turns = 30) {
  for (let i = 0; i < turns; i += 1) await new Promise((resolve) => setImmediate(resolve));
}

/** Binds one environment named name from a config built around entry. */
export function bind(name, entry = {}, { write = false } = {}) {
  const config = {
    schemaVersion: 1,
    environments: {
      [name]: {
        server: `${name}-db.example.test`,
        port: 1433,
        databases: ['app', 'reporting', 'shop_east', 'shop_west'],
        auth: READER,
        write: { auth: WRITER },
        ...entry,
      },
    },
  };
  return bindRegistration(config, name, { write });
}

/**
 * A PoolRegistry over the fake driver and fake clock, with sessions built on it. lines holds
 * every stderr line the registry and sessions wrote.
 */
export function harness({ driver = {}, identity = {}, authentication, limits, onLoginFailure } = {}) {
  const lines = [];
  const fakeDriver = createFakeDriver(driver);
  const clock = createFakeClock();
  const ident = createFakeIdentity(authentication, identity);
  const registry = createPoolRegistry({
    driver: fakeDriver,
    clock,
    limits,
    onLoginFailure,
    random: () => 0,
    log: (fields) => lines.push(formatEvent(fields)),
  });
  const session = (binding, role = 'read') =>
    createSession(role === 'write' ? { ...binding, auth: binding.write.auth } : binding, {
      registry,
      identity: ident,
      clock,
      role,
      log: (line) => lines.push(line),
    });
  return { driver: fakeDriver, clock, identity: ident, registry, session, lines };
}

/** Settles a promise into a record, so a test can look at it without awaiting it. */
export function track(promise) {
  const record = { settled: false };
  promise.then(
    (value) => Object.assign(record, { settled: true, value }),
    (error) => Object.assign(record, { settled: true, error }),
  );
  return record;
}

export const requests = (driver) => driver.log.filter((entry) => entry.event === 'request');
