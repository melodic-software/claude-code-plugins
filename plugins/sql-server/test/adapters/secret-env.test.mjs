// test-scope: plugins/sql-server/.claude-plugin/plugin.json
import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { createEnvSecretProvider } from '../../src/adapters/secret/env.mjs';
import { createFakeDriver } from '../../src/adapters/driver/fake.mjs';
import { createTediousExecutor } from '../../src/main.mjs';

const NOT_SET = { message: 'variable SQL_READER_PASSWORD is not set in the server environment' };

describe('the env secret provider', () => {
  const forms = { unset: {}, empty: { SQL_READER_PASSWORD: '' }, 'left unexpanded': { SQL_READER_PASSWORD: '${SQL_READER_PASSWORD}' } };
  for (const [label, env] of Object.entries(forms)) {
    it(`refuses a variable ${label}, naming the variable only`, async () => {
      await assert.rejects(createEnvSecretProvider(env).resolve({ env: 'SQL_READER_PASSWORD' }), NOT_SET);
    });
  }

  it('returns a set value, including one that only contains a dollar sign', async () => {
    assert.equal(await createEnvSecretProvider({ SQL_READER_PASSWORD: 'p$w{d}' }).resolve({ env: 'SQL_READER_PASSWORD' }), 'p$w{d}');
  });

  it('refuses before any connection opens', async () => {
    const fake = createFakeDriver();
    const executor = createTediousExecutor(
      {
        environment: 'alpha',
        server: 'localhost',
        auth: { type: 'sql-login', user: { env: 'SQL_READER_USER' }, password: { env: 'SQL_READER_PASSWORD' } },
        limits: {},
      },
      { driver: await fake.load(), env: { SQL_READER_USER: 'reader', SQL_READER_PASSWORD: '${SQL_READER_PASSWORD}' } },
    );
    await assert.rejects(executor.query({ database: 'app', sql: 'SELECT 1 AS one' }), NOT_SET);
    assert.equal(fake.connects(), 0);
    await executor.close();
  });
});
