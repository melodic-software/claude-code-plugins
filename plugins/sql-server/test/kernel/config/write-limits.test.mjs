// test-scope: plugins/sql-server/schemas/config.v1.schema.json
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { describe, it } from 'node:test';
import { effectiveSettings, writeSettings } from '../../../src/kernel/config/defaults.mjs';
import { ConfigError, createConfigParser } from '../../../src/kernel/config/model.mjs';
import { bindRegistration } from '../../../src/kernel/config/registration.mjs';
import { classifyConfigDiff } from '../../../src/kernel/policy/config-diff.mjs';
import { DESCRIBE_ENVIRONMENTS } from '../../../src/features/discovery/tools.mjs';
import { harness } from '../session/harness.mjs';

const schema = JSON.parse(readFileSync(new URL('../../../schemas/config.v1.schema.json', import.meta.url), 'utf8'));
const parse = createConfigParser(schema);
const problemOf = (config) => {
  try {
    parse(structuredClone(config));
    return undefined;
  } catch (error) {
    if (!(error instanceof ConfigError)) throw error;
    return error.message;
  }
};

const READER = { type: 'sql-login', user: { env: 'R_USER' }, password: { env: 'R_PASSWORD' } };
const WRITER = { type: 'sql-login', user: { env: 'W_USER' }, password: { env: 'W_PASSWORD' } };

const config = ({ defaults, limits, writeLimits } = {}) => ({
  schemaVersion: 1,
  ...(defaults === undefined ? {} : { defaults }),
  environments: {
    alpha: {
      server: 'db.example.test',
      databases: ['app'],
      auth: READER,
      ...(limits === undefined ? {} : { limits }),
      write: { auth: WRITER, ...(writeLimits === undefined ? {} : { limits: writeLimits }) },
    },
  },
});
const bind = (c) => bindRegistration(parse(structuredClone(c)), 'alpha', { write: true });
const timing = ({ requestTimeoutMs, lockTimeoutMs, wallClockMs }) => ({ requestTimeoutMs, lockTimeoutMs, wallClockMs });

describe('write.limits', () => {
  it('falls back to the read limits when unset', () => {
    const binding = bind(config({ limits: { requestTimeoutMs: 20_000, lockTimeoutMs: 4_000, wallClockMs: 40_000 } }));
    assert.deepEqual(timing(writeSettings(binding).limits), timing(effectiveSettings(binding).limits));
  });

  it('sets the write tier limits per key, the read limits filling the rest', () => {
    const binding = bind(config({ limits: { requestTimeoutMs: 20_000, lockTimeoutMs: 4_000 }, writeLimits: { requestTimeoutMs: 90_000, wallClockMs: 120_000 } }));
    assert.deepEqual(timing(writeSettings(binding).limits), { requestTimeoutMs: 90_000, lockTimeoutMs: 4_000, wallClockMs: 120_000 });
    assert.deepEqual(timing(effectiveSettings(binding).limits), { requestTimeoutMs: 20_000, lockTimeoutMs: 4_000, wallClockMs: 35_000 });
  });

  it('takes defaults.write.limits under its own', () => {
    const binding = bind(config({ defaults: { write: { limits: { requestTimeoutMs: 60_000, lockTimeoutMs: 1_000 } } }, writeLimits: { lockTimeoutMs: 2_000 } }));
    assert.deepEqual(timing(writeSettings(binding).limits), { requestTimeoutMs: 60_000, lockTimeoutMs: 2_000, wallClockMs: 75_000 });
  });

  it('a write session runs under the write limits and a read session under the read ones', () => {
    const binding = bind(config({ writeLimits: { requestTimeoutMs: 90_000, lockTimeoutMs: 100 } }));
    const { session } = harness();
    assert.deepEqual([session(binding, 'write').settings.limits.requestTimeoutMs, session(binding, 'write').settings.limits.lockTimeoutMs], [90_000, 100]);
    assert.equal(session(binding).settings.limits.requestTimeoutMs, 30_000);
  });

  it('refuses keys other than the timeouts, and write timeouts that break the cross-key rules', () => {
    assert.match(problemOf(config({ writeLimits: { rowCap: 5 } })), /does not match config\.v1\.schema\.json/);
    assert.match(problemOf(config({ writeLimits: { requestTimeoutMs: 1_000, lockTimeoutMs: 1_000 } })), /\/environments\/alpha\/write\/limits\/lockTimeoutMs: must be below requestTimeoutMs/);
    assert.match(problemOf(config({ writeLimits: { requestTimeoutMs: 9_000, wallClockMs: 8_000 } })), /\/environments\/alpha\/write\/limits\/wallClockMs: must be at least requestTimeoutMs/);
    assert.equal(problemOf(config({ limits: { lockTimeoutMs: 4_000 }, writeLimits: { requestTimeoutMs: 90_000 } })), undefined);
  });

  it('describe_environments reports the write limits in force', async () => {
    const binding = bind(config({ limits: { requestTimeoutMs: 20_000 }, writeLimits: { requestTimeoutMs: 90_000 } }));
    const {
      environments: [alpha],
    } = await DESCRIBE_ENVIRONMENTS.handler({ environments: new Map([['alpha', { binding }]]) });
    assert.deepEqual(alpha.write.limits, { requestTimeoutMs: 90_000, lockTimeoutMs: 5_000, wallClockMs: 105_000 });
    assert.equal(alpha.limits.requestTimeoutMs, 20_000);
  });

  it('a reload raising a write limit widens and lowering one narrows', () => {
    const rules = (before, after) => {
      const { narrowing, widening } = classifyConfigDiff(config({ writeLimits: before }), config({ writeLimits: after }));
      return [...narrowing, ...widening].map(({ pointer, rule }) => `${pointer} ${rule}`);
    };
    assert.deepEqual(rules({ requestTimeoutMs: 40_000 }, { requestTimeoutMs: 60_000 }), ['/environments/alpha/write/limits/requestTimeoutMs write-limit-raised']);
    assert.deepEqual(rules({ requestTimeoutMs: 40_000 }, { requestTimeoutMs: 20_000 }), ['/environments/alpha/write/limits/requestTimeoutMs write-limit-lowered']);
    assert.deepEqual(rules(undefined, { lockTimeoutMs: 100 }), ['/environments/alpha/write/limits/lockTimeoutMs write-limit-lowered']);
  });

  it('a reload of a read limit that raises the write limit it feeds widens', () => {
    const rules = (before, after) => {
      const { narrowing, widening } = classifyConfigDiff(config(before), config(after));
      return [...narrowing, ...widening].map(({ pointer, rule }) => `${pointer} ${rule}`);
    };
    // Read lockTimeoutMs 5000 -> 3000 lowers reads, but the write lock timeout, half of write requestTimeoutMs 4000 before, rises 2000 -> 3000.
    const writeLimits = { requestTimeoutMs: 4_000 };
    assert.equal(timing(writeSettings(bind(config({ writeLimits }))).limits).lockTimeoutMs, 2_000);
    assert.deepEqual(rules({ writeLimits }, { limits: { lockTimeoutMs: 3_000 }, writeLimits }), ['/environments/alpha/limits/lockTimeoutMs limit-raised']);
    assert.deepEqual(rules({ limits: { lockTimeoutMs: 3_000 } }, { limits: { lockTimeoutMs: 1_000 } }), ['/environments/alpha/limits/lockTimeoutMs limit-lowered']);
    assert.deepEqual(rules({ defaults: { limits: { lockTimeoutMs: 1_000 } }, writeLimits }, { defaults: { limits: { lockTimeoutMs: 1_500 } }, writeLimits }), [
      '/defaults/limits/lockTimeoutMs limit-raised',
    ]);
  });
});
