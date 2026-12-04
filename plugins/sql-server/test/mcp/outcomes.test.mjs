// test-scope: plugins/sql-server/.claude-plugin/plugin.json plugins/sql-server/README.md
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { describe, it } from 'node:test';
import { CATALOG, OUTCOMES, PENDING } from '../../src/kernel/policy/outcomes.mjs';
import { REFUSALS } from '../../src/kernel/policy/refusals.mjs';
import { DriverError } from '../../src/kernel/session/driver-error.mjs';
import { createServer } from '../../src/main.mjs';
import { call, stack, until } from './stack.mjs';

const serverError = (number, message) => new DriverError(message, { kind: 'server', number });
const onStatement = (reply) => ({ answer: (sql, { batch }) => (batch ? undefined : reply(sql)) });

async function toolResult(s, name, args) {
  const response = await s.server.handle(call(1, name, args));
  return response.result;
}

/** How each code a shipped path raises is raised, through tools/call. */
const RAISED = {
  'identity-drift': () =>
    toolResult(stack({ driver: { answer: (sql, { batch }) => (batch && /THROW 51000/.test(sql) ? serverError(51000, 'not signed in as its own login') : undefined) } }), 'query', { sql: 'SELECT 1 AS n' }),
  'auth-failed': () => toolResult(stack({ driver: { connectError: { kind: 'login', number: 18456, message: 'Login failed.' } } }), 'query', { sql: 'SELECT 1 AS n' }),
  busy: async () => {
    const s = stack({ driver: onStatement(() => 'hang'), environments: { alpha: { connection: { poolMax: 1 }, limits: { maxQueue: 0, requestTimeoutMs: 300, lockTimeoutMs: 100 } } } });
    const holder = s.server.handle(call(1, 'query', { sql: 'SELECT 1 AS n' }));
    await until(() => s.fake.sends() === 1, 'the holder');
    const result = await toolResult(s, 'query', { sql: 'SELECT 2 AS n' });
    await holder;
    return result;
  },
  internal: () => toolResult(stack({ driver: onStatement(() => [{ n: { toJSON: () => { throw new TypeError('no JSON'); } } }]) }), 'query', { sql: 'SELECT n FROM shop_orders' }),
  'lock-timeout': () => toolResult(stack({ driver: onStatement(() => serverError(1222, 'Lock request time out period exceeded.')) }), 'query', { sql: 'SELECT 1 AS n' }),
  'refused-identity': () =>
    toolResult(
      stack({ driver: { answer: (sql, { batch }) => (batch && /THROW 51001/.test(sql) ? serverError(51001, 'not the expected server') : undefined) }, environments: { alpha: { expect: { serverName: 'ALPHA' } } } }),
      'query',
      { sql: 'SELECT 1 AS n' },
    ),
  'result-too-wide': () =>
    toolResult(
      stack({ driver: onStatement(() => [Object.fromEntries(Array.from({ length: 40 }, (_, i) => [`column_${String(i).padStart(3, '0')}`, i]))]), environments: { alpha: { limits: { maxResultChars: 200 } } } }),
      'query',
      { sql: 'SELECT * FROM shop_orders' },
    ),
  'server-error': () => toolResult(stack({ driver: onStatement(() => serverError(208, "Invalid object name 'nope'.")) }), 'query', { sql: 'SELECT n FROM nope' }),
  timeout: () => toolResult(stack({ driver: onStatement(() => 'hang'), environments: { alpha: { limits: { requestTimeoutMs: 100, lockTimeoutMs: 50 } } } }), 'query', { sql: 'SELECT 1 AS n' }),
  tls: () => toolResult(stack({ driver: { connectError: { kind: 'tls', message: 'self-signed certificate' } } }), 'query', { sql: 'SELECT 1 AS n' }),
  unreachable: () => toolResult(stack({ driver: { connectError: { kind: 'unreachable', message: 'connect ECONNREFUSED' } }, environments: { alpha: { retry: { maxRetries: 0 } } } }), 'query', { sql: 'SELECT 1 AS n' }),
  'config-invalid': () => createServer({ state: { failure: 'no environment is served: the config is not in force', environments: new Map() } }).handle(call(1, 'query', { sql: 'SELECT 1 AS n' })).then((response) => response.result),
  'environment-required': () => toolResult(stack({ environments: { alpha: {}, beta: {} } }), 'query', { sql: 'SELECT 1 AS n' }),
  'environment-not-allowed': () => toolResult(stack(), 'query', { sql: 'SELECT 1 AS n', environment: 'gamma' }),
  'database-required': () => toolResult(stack(), 'write', { sql: 'DELETE FROM shop_orders WHERE id = 1', expectedRows: 1 }),
  'database-not-allowed': () => toolResult(stack(), 'query', { sql: 'SELECT 1 AS n', database: 'shop_west' }),
  'write-not-opted-in': () => toolResult(stack({ write: false }), 'write', { sql: 'DELETE FROM shop_orders WHERE id = 1', expectedRows: 1, database: 'app' }),
  'expected-rows-above-max': () =>
    toolResult(stack({ environments: { alpha: { write: { auth: { type: 'sql-login', user: { env: 'ALPHA_WRITE_USER' }, password: { env: 'ALPHA_WRITE_PASSWORD' } }, maxRows: 1 } } } }), 'write', {
      sql: 'DELETE FROM shop_orders WHERE id < 3',
      expectedRows: 2,
      database: 'app',
    }),
  'statement-refused': () => toolResult(stack(), 'query', { sql: 'DELETE FROM shop_orders' }),
  'invalid-arguments': () => toolResult(stack(), 'query', { sql: 5 }),
  'policy-error': async () => {
    const s = stack();
    const [[name, served]] = [...s.served];
    const broken = { ...served, binding: { ...served.binding, allows: () => { throw new TypeError('broken allow-list'); } } };
    return createServer({ state: { write: true, environments: new Map([[name, broken]]) } }).handle(call(1, 'query', { sql: 'SELECT 1 AS n', database: 'app' })).then((response) => response.result);
  },
};

const WITHOUT_ENVIRONMENT = new Set(['config-invalid', 'environment-required', 'environment-not-allowed', 'write-not-opted-in', 'invalid-arguments', 'policy-error']);

describe('the outcome and refusal catalog', () => {
  it('S97 (a) every code has a raising row below or a pending entry naming the feature that will raise it', () => {
    for (const code of Object.keys(CATALOG)) {
      assert.ok(Object.hasOwn(RAISED, code) !== Object.hasOwn(PENDING, code), `${code} needs exactly one of a raising row and a pending entry`);
      if (Object.hasOwn(PENDING, code)) assert.match(PENDING[code], /^[a-z]+( [a-z]+)*$/, `${code} names its feature in words`);
    }
    assert.deepEqual(Object.keys(CATALOG).sort(), [...new Set([...Object.keys(OUTCOMES), ...Object.keys(REFUSALS)])].sort());
    assert.ok(Object.keys(CATALOG).every((code) => /^[a-z]+(-[a-z]+)*$/.test(code)), 'every code is kebab-case');
  });

  for (const [code, raise] of Object.entries(RAISED)) {
    it(`S97 (b) ${code}: the isError result carries the code, ${WITHOUT_ENVIRONMENT.has(code) ? 'no environment' : 'the environment'} and its next step`, async () => {
      const result = await raise();
      assert.equal(result.isError, true);
      assert.equal(result.structuredContent?.code, code);
      assert.equal(result.structuredContent.next, CATALOG[code]);
      if (!WITHOUT_ENVIRONMENT.has(code)) assert.equal(result.structuredContent.environment, 'alpha');
    });
  }

  it('S97 (c) the README outcome table lists exactly the exported catalog', () => {
    const readme = readFileSync(new URL('../../README.md', import.meta.url), 'utf8');
    const start = readme.indexOf('### Outcome and refusal codes');
    assert.ok(start >= 0, 'the README has the outcome table section');
    const section = readme.slice(start, readme.indexOf('\n#', start + 1));
    const rows = Object.fromEntries([...section.matchAll(/^\| `([a-z-]+)` \| (.+?) \|$/gm)].map(([, code, next]) => [code, next.trim()]));
    assert.deepEqual(rows, { ...CATALOG });
  });
});
