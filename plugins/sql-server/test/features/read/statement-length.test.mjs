// test-scope: plugins/sql-server/.claude-plugin/plugin.json
import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { readFileSync } from 'node:fs';
import { describeEnvironment } from '../../../src/kernel/config/describe.mjs';
import { ConfigError, createConfigParser } from '../../../src/kernel/config/model.mjs';
import { REFUSALS } from '../../../src/kernel/policy/refusals.mjs';
import { call, stack } from '../../mcp/stack.mjs';

const parse = createConfigParser(JSON.parse(readFileSync(new URL('../../../schemas/config.v1.schema.json', import.meta.url), 'utf8')));
const query = async (s, sql) => (await s.server.handle(call(1, 'query', { sql, database: 'app' }))).result;
const LONG = `SELECT 1 AS n ${'-'.repeat(60)}`;

describe('limits.maxStatementChars', () => {
  it('is off by default: a long statement is sent', async () => {
    const s = stack();
    const result = await query(s, LONG);
    assert.equal(result.isError, false);
    assert.equal(s.fake.sends() > 0, true);
    assert.equal(describeEnvironment(s.served.get('alpha').binding).limits.maxStatementChars, null);
  });

  it('refuses a longer query statement with statement-too-long before any connection', async () => {
    const s = stack({ environments: { alpha: { limits: { maxStatementChars: 40 } } } });
    const result = await query(s, LONG);
    assert.equal(result.isError, true);
    assert.equal(result.structuredContent.code, 'statement-too-long');
    assert.equal(result.structuredContent.environment, 'alpha');
    assert.equal(result.structuredContent.next, REFUSALS['statement-too-long']);
    assert.match(result.content[0].text, new RegExp(`${LONG.length} characters.*limits\\.maxStatementChars \\(40\\)`));
    assert.equal(s.fake.attempts(), 0);
    assert.equal(s.fake.sends(), 0);
  });

  it('refuses a long statement on an environment whose reads skip the reject list too', async () => {
    const s = stack({ environments: { alpha: { local: true, read: { validate: false }, limits: { maxStatementChars: 40 } } } });
    assert.equal((await query(s, LONG)).structuredContent.code, 'statement-too-long');
    assert.equal(s.fake.attempts(), 0);
  });

  it('sends a statement at the cap, and reports the cap in force', async () => {
    const s = stack({ environments: { alpha: { limits: { maxStatementChars: 13 } } } });
    assert.equal((await query(s, 'SELECT 1 AS n')).isError, false);
    assert.equal(describeEnvironment(s.served.get('alpha').binding).limits.maxStatementChars, 13);
  });

  it('is a config key an environment and the defaults take, a whole number of 1 or more', () => {
    const config = (limits, defaults) => ({
      schemaVersion: 1,
      ...(defaults === undefined ? {} : { defaults }),
      environments: { alpha: { server: 'localhost', databases: ['app'], auth: { type: 'entra-default' }, limits } },
    });
    assert.doesNotThrow(() => parse(config({ maxStatementChars: 4000 })));
    assert.doesNotThrow(() => parse(config({}, { maxStatementChars: 4000 })));
    assert.doesNotThrow(() => parse(config({}, { limits: { maxStatementChars: 4000 } })));
    for (const bad of [0, 1.5, '4000']) assert.throws(() => parse(config({ maxStatementChars: bad })), ConfigError);
  });
});
