import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { STATS_FIELDS, statsRecord } from '../../../src/kernel/ports/stats-record.mjs';

const SENTINEL = 'SELECT secret FROM zq_sentinel_7731';

const CALL = {
  client: 'claude-code',
  tool: 'query',
  environment: 'alpha',
  outcome: 'committed',
  durationMs: 12.5,
  rows: 3,
  truncated: false,
  inFlight: 1,
  poolsOpen: 2,
};

describe('statsRecord', () => {
  it('STATS-RECORD keeps every allow-listed field with its type and freezes the record', () => {
    const record = statsRecord(CALL);
    assert.deepEqual(record, CALL);
    assert.ok(Object.isFrozen(record));
    assert.ok(Object.isFrozen(STATS_FIELDS));
  });

  it('STATS-RECORD drops sql and statement keys without throwing', () => {
    const record = statsRecord({ ...CALL, sql: SENTINEL, statement: SENTINEL });
    assert.deepEqual(record, CALL);
    assert.ok(!JSON.stringify(record).includes('zq_sentinel_7731'));
  });

  it('STATS-RECORD drops a wrong-typed field and keeps the rest', () => {
    assert.deepEqual(statsRecord({ ...CALL, rows: '3', truncated: 'no', durationMs: Number.NaN, client: { name: SENTINEL } }), {
      tool: 'query',
      environment: 'alpha',
      outcome: 'committed',
      inFlight: 1,
      poolsOpen: 2,
    });
  });

  it('STATS-RECORD returns an empty record for input that is not an object', () => {
    for (const junk of [undefined, null, 'x', 7, [CALL]]) assert.deepEqual(statsRecord(junk), {});
  });

  it('STATS-RECORD keeps a name field only as an identifier or an environment-name string of at most 64 characters', () => {
    const named = { client: 'claude-code', tool: 'script_commit', environment: 'Alpha2', outcome: 'rolled-back-count-mismatch' };
    assert.deepEqual(statsRecord(named), named);
    assert.deepEqual(statsRecord({ client: 'a'.repeat(64) }), { client: 'a'.repeat(64) });
    for (const environment of ['trail-', 'a--b', '9-lives']) assert.deepEqual(statsRecord({ environment }), { environment });
    for (const value of [SENTINEL, 'a'.repeat(65), 'claude code', '', 'x;y', "o'brien", 'café', '-lead', 'Trail-']) {
      assert.deepEqual(statsRecord({ client: value, tool: value, environment: value, outcome: value }), {}, JSON.stringify(value));
    }
  });
});
