import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { describe, it } from 'node:test';
import { effectiveSettings } from '../../../src/kernel/config/defaults.mjs';
import { ConfigError, createConfigParser } from '../../../src/kernel/config/model.mjs';
import { bindRegistration, processLimits } from '../../../src/kernel/config/registration.mjs';

const schema = JSON.parse(readFileSync(new URL('../../../schemas/config.v1.schema.json', import.meta.url), 'utf8'));
const parse = createConfigParser(schema);
const READER = { type: 'sql-login', user: { env: 'R_USER' }, password: { env: 'R_PASSWORD' } };
const withAlpha = (fields, top = {}) => ({ schemaVersion: 1, ...top, environments: { alpha: { server: 'db.example.test', databases: ['app'], auth: READER, ...fields } } });

const FULL = withAlpha(
  {
    connection: {
      encrypt: 'strict',
      hostNameInCertificate: 'db.internal.example',
      caFile: 'C:\\certs\\private-ca.pem',
      connectTimeoutMs: 20_000,
      appName: 'reports agent',
      poolMax: 3,
      idleTimeoutMs: 60_000,
      maxLifetimeMs: 600_000,
    },
    limits: { deadlockPriority: -5, maxDop: 1, maxGrantPercent: 12.5, maxQueue: 4, maxInFlight: 2, maxResultChars: 80_000 },
    retry: { maxRetries: 0, baseDelayMs: 1_000, maxDelayMs: 2_000 },
    breaker: { failureThreshold: 3, breakMs: 10_000, maxBreakMs: 20_000 },
  },
  {
    limits: { maxPools: 4, maxInFlightPerHost: 8 },
    defaults: { connection: { poolMax: 5 }, retry: { maxRetries: 1 }, breaker: { breakMs: 15_000 }, maxResultChars: 60_000, deadlockPriority: 'NORMAL' },
  },
);

describe('the connection, limit, retry and breaker keys', () => {
  it('CFG6 a config using every new key loads, binds what it sets and fills the rest at use', () => {
    const config = parse(structuredClone(FULL));
    const binding = bindRegistration(config, 'alpha');
    assert.equal(binding.connection.poolMax, 3, "the environment's own value wins over defaults.connection");
    assert.equal(binding.retry.maxRetries, 0);
    assert.equal(binding.breaker.breakMs, 10_000);
    assert.equal(binding.limits.maxResultChars, 80_000);
    assert.equal(effectiveSettings(binding).limits.maxInFlight, 2, "the environment's in-flight cap reaches its settings");
    assert.deepEqual(processLimits(config), { maxPools: 4, maxInFlightPerHost: 8 });
    const settings = effectiveSettings(binding);
    assert.equal(settings.limits.wallClockMs, 30_000 + 20_000, 'wallClockMs left out is requestTimeoutMs plus connectTimeoutMs');
    assert.equal(settings.limits.deadlockPriority, -5);
    assert.equal(settings.breaker.failureThreshold, 3);
  });

  it('CFG6 a binding holds only what the config sets, so the server defaults never reach it', () => {
    const binding = bindRegistration(parse(withAlpha({})), 'alpha');
    assert.deepEqual(binding.connection, {});
    assert.equal(Object.hasOwn(binding, 'retry'), false);
    assert.equal(Object.hasOwn(binding, 'breaker'), false);
    assert.deepEqual(binding.limits, {});
    assert.deepEqual(binding.read, { validate: true });
  });

  it('CFG6 breaker.enabled false loads from the environment or defaults, and an environment can turn it back on', () => {
    const off = parse(withAlpha({ breaker: { enabled: false } }));
    assert.equal(effectiveSettings(bindRegistration(off, 'alpha')).breaker.enabled, false);
    const fromDefaults = parse(withAlpha({}, { defaults: { breaker: { enabled: false } } }));
    assert.equal(effectiveSettings(bindRegistration(fromDefaults, 'alpha')).breaker.enabled, false);
    const backOn = parse(withAlpha({ breaker: { enabled: true } }, { defaults: { breaker: { enabled: false } } }));
    assert.equal(effectiveSettings(bindRegistration(backOn, 'alpha')).breaker.enabled, true);
  });

  const refused = [
    ['CFG6 breaker.enabled not a boolean', withAlpha({ breaker: { enabled: 'no' } }), /\/environments\/alpha\/breaker\/enabled/],
    ['S82 a relative caFile', withAlpha({ connection: { caFile: 'certs/ca.pem' } }), /\/environments\/alpha\/connection\/caFile/],
    ['S134 maxDop 0', withAlpha({ limits: { maxDop: 0 } }), /\/environments\/alpha\/limits\/maxDop/],
    ['S92 maxInFlight 0', withAlpha({ limits: { maxInFlight: 0 } }), /\/environments\/alpha\/limits\/maxInFlight/],
    ['S134 maxGrantPercent 0', withAlpha({ limits: { maxGrantPercent: 0 } }), /\/environments\/alpha\/limits\/maxGrantPercent: must be above 0/],
    ['S134 maxGrantPercent 101', withAlpha({ limits: { maxGrantPercent: 101 } }), /\/environments\/alpha\/limits\/maxGrantPercent/],
    ['CFG6 retry.maxRetries 2', withAlpha({ retry: { maxRetries: 2 } }), /\/environments\/alpha\/retry\/maxRetries/],
    ['CFG6 deadlockPriority 11', withAlpha({ limits: { deadlockPriority: 11 } }), /\/environments\/alpha\/limits\/deadlockPriority/],
    ['CFG6 encrypt optional without local', withAlpha({ connection: { encrypt: 'optional' } }), /connection\/encrypt: optional/],
    ['CFG6 an unknown connection key', withAlpha({ connection: { pooling: true } }), /\/environments\/alpha\/connection/],
    ['CFG6 an unknown top-level limit', withAlpha({}, { limits: { maxSessions: 1 } }), /\/limits/],
  ];
  for (const [name, config, pattern] of refused) {
    it(`${name} is refused at load`, () => assert.throws(() => parse(config), (error) => error instanceof ConfigError && pattern.test(error.message)));
  }

  it('CFG6 accepts an IPv6 literal server and still refuses a connection-string fragment there', () => {
    assert.doesNotThrow(() => parse(withAlpha({ server: '::1', local: true, expect: { serverName: 'x' } })));
    assert.doesNotThrow(() => parse(withAlpha({ server: 'fe80::1' })));
    assert.throws(() => parse(withAlpha({ server: 'db;user id=x' })), ConfigError);
  });
});
