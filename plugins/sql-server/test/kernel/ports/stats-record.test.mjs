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
});
