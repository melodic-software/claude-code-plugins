import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { buildSignature, compareSignatures } from '../../../src/features/scripts/signature.mjs';

const USER_DB = 5;
const OTHER_USER_DB = 6;
const MASTER = 1;
const TEMPDB = 2;
const RESOURCE = 32767;

const row = (databaseId, records, bytes = 0) => ({ databaseId, records, bytes });

const oneBatch = (baseline, after, { completed = true, resultSets = [] } = {}) =>
  buildSignature({ baseline, batches: [{ after, completed, resultSets }] });

describe('buildSignature', () => {
  it('turns cumulative readings into per-batch deltas and drops zero-record rows', () => {
    const signature = buildSignature({
      baseline: [row(USER_DB, 0, 0), row(TEMPDB, 0, 0), row(RESOURCE, 0, 0)],
      batches: [
        { after: [row(USER_DB, 101, 12920), row(TEMPDB, 0, 0), row(RESOURCE, 0, 0)], completed: true, resultSets: [] },
        { after: [row(USER_DB, 151, 18920), row(MASTER, 0, 0)], completed: true, resultSets: [] },
        { after: [row(USER_DB, 161, 20120), row(MASTER, 0, 0)], completed: true, resultSets: [] },
      ],
    });
    assert.deepEqual(signature, {
      batches: [
        { completed: true, records: { 5: 101 }, bytes: { 5: 12920 }, resultSets: [] },
        { completed: true, records: { 5: 50 }, bytes: { 5: 6000 }, resultSets: [] },
        { completed: true, records: { 5: 10 }, bytes: { 5: 1200 }, resultSets: [] },
      ],
    });
  });
  it('counts from an empty baseline on a cold start, so the first writing batch carries every record', () =>
    assert.deepEqual(oneBatch([], [row(USER_DB, 51, 6120)]).batches[0].records, { 5: 51 }));
  it('excludes tempdb even when its records move', () =>
    assert.deepEqual(oneBatch([], [row(USER_DB, 51, 6120), row(TEMPDB, 28, 11444)]).batches[0], {
      completed: true,
      records: { 5: 51 },
      bytes: { 5: 6120 },
      resultSets: [],
    }));
  it('counts a database missing from the later reading as 0, so a lower count throws', () =>
    assert.throws(() => oneBatch([row(USER_DB, 10)], []), RangeError));
  it('throws a RangeError when a later reading is lower than the earlier one', () =>
    assert.throws(() => oneBatch([row(USER_DB, 161)], [row(USER_DB, 151)]), RangeError));
  it('reads a decimal integer string as the same count as the number', () =>
    assert.deepEqual(oneBatch([row(USER_DB, '0', '0')], [row(USER_DB, '101', '12920')]), oneBatch([row(USER_DB, 0, 0)], [row(USER_DB, 101, 12920)])));
  it('throws for a count that is negative, fractional, not a number or above the safe integer range', () => {
    for (const [records, error] of [
      ['-1', TypeError],
      ['1.5', TypeError],
      ['abc', TypeError],
      ['', TypeError],
      [-1, RangeError],
      [1.5, TypeError],
      [2 ** 53, RangeError],
      ['9007199254740992', RangeError],
      [null, TypeError],
    ]) {
      assert.throws(() => oneBatch([], [row(USER_DB, records)]), error, String(records));
    }
  });
  it('throws a TypeError for a database id repeated within one reading', () =>
    assert.throws(() => oneBatch([], [row(USER_DB, 1), row(USER_DB, 2)]), TypeError));
  it('throws a TypeError when the baseline is missing', () =>
    assert.throws(() => buildSignature({ batches: [{ after: [], completed: true, resultSets: [] }] }), TypeError));
  it('throws a TypeError for a reading that is not an array', () => assert.throws(() => oneBatch([], {}), TypeError));
  it('throws a TypeError for a batch without a boolean completed flag', () =>
    assert.throws(() => buildSignature({ baseline: [], batches: [{ after: [], resultSets: [] }] }), TypeError));
  it('throws a TypeError for a result set without column names or a row count', () => {
    assert.throws(() => oneBatch([], [], { resultSets: [{ rowCount: 1 }] }), TypeError);
    assert.throws(() => oneBatch([], [], { resultSets: [{ columns: ['id'] }] }), TypeError);
  });
  it('keeps the result-set shapes as column names in order and row counts', () =>
    assert.deepEqual(oneBatch([], [], { resultSets: [{ columns: ['id', 'name'], rowCount: 3 }] }).batches[0].resultSets, [
      { columns: ['id', 'name'], rowCount: 3 },
    ]));
});

describe('compareSignatures matches', () => {
  it('equal per-batch records and shapes on both sides', () => {
    const readings = [
      [row(USER_DB, 101, 12920)],
      [row(USER_DB, 151, 18920)],
      [row(USER_DB, 161, 20120)],
    ];
    const build = () =>
      buildSignature({ baseline: [row(USER_DB, 0, 0)], batches: readings.map((after) => ({ after, completed: true, resultSets: [] })) });
    assert.deepEqual(compareSignatures(build(), build()), { match: true, advisory: [] });
  });
  it('equal records with different log bytes, reporting the bytes only as advisory', () =>
    assert.deepEqual(compareSignatures(oneBatch([], [row(USER_DB, 281, 790056)]), oneBatch([], [row(USER_DB, 281, 311480)])), {
      match: true,
      advisory: [{ batch: 1, databaseId: USER_DB, dry: 790056, commit: 311480 }],
    }));
  it('a same-count change to different values, which the signature cannot see', () =>
    assert.deepEqual(compareSignatures(oneBatch([], [row(USER_DB, 51, 6120)]), oneBatch([], [row(USER_DB, 51, 6120)])), {
      match: true,
      advisory: [],
    }));
  it('tempdb records that differ', () =>
    assert.equal(
      compareSignatures(oneBatch([], [row(USER_DB, 32), row(TEMPDB, 28)]), oneBatch([], [row(USER_DB, 32), row(TEMPDB, 30)])).match,
      true,
    ));
  it('zero-record master and resource rows present on one side only', () =>
    assert.equal(
      compareSignatures(oneBatch([], [row(USER_DB, 9), row(MASTER, 0), row(RESOURCE, 0)]), oneBatch([], [row(USER_DB, 9)])).match,
      true,
    ));
  it('result sets with the same shape whatever their values', () => {
    const shape = { resultSets: [{ columns: ['id', 'total'], rowCount: 2 }] };
    assert.equal(compareSignatures(oneBatch([], [], shape), oneBatch([], [], shape)).match, true);
  });
});

describe('compareSignatures refuses', () => {
  it('one more record in a batch, naming the batch and the database and returning both signatures', () => {
    const dry = oneBatch([], [row(USER_DB, 51)]);
    const commit = oneBatch([], [row(USER_DB, 52)]);
    assert.deepEqual(compareSignatures(dry, commit), {
      match: false,
      differences: [{ batch: 1, kind: 'records', databaseId: USER_DB, dry: 51, commit: 52 }],
      dry,
      commit,
      advisory: [],
    });
  });
  it('a user database with records on one side only', () =>
    assert.deepEqual(compareSignatures(oneBatch([], [row(USER_DB, 9)]), oneBatch([], [row(USER_DB, 9), row(OTHER_USER_DB, 4)])).differences, [
      { batch: 1, kind: 'records', databaseId: OTHER_USER_DB, dry: 0, commit: 4 },
    ]));
  it('a different batch count', () => {
    const batches = (n) => Array.from({ length: n }, (_, i) => ({ after: [row(USER_DB, i + 1)], completed: true, resultSets: [] }));
    const result = compareSignatures(buildSignature({ baseline: [], batches: batches(3) }), buildSignature({ baseline: [], batches: batches(2) }));
    assert.equal(result.match, false);
    assert.deepEqual(result.differences, [{ batch: 3, kind: 'batch-count', dry: 3, commit: 2 }]);
  });
  it('a batch that did not finish without error, on either side', () => {
    const done = oneBatch([], [row(USER_DB, 9)]);
    const failed = oneBatch([], [row(USER_DB, 9)], { completed: false });
    assert.deepEqual(compareSignatures(done, failed).differences, [{ batch: 1, kind: 'incomplete', dry: true, commit: false }]);
    assert.deepEqual(compareSignatures(failed, done).differences, [{ batch: 1, kind: 'incomplete', dry: false, commit: true }]);
    assert.equal(compareSignatures(failed, failed).match, false);
  });
  const base = [{ columns: ['id', 'name'], rowCount: 3 }];
  for (const [label, other] of [
    ['an extra result set', [...base, { columns: ['n'], rowCount: 1 }]],
    ['a renamed column', [{ columns: ['id', 'title'], rowCount: 3 }]],
    ['reordered columns', [{ columns: ['name', 'id'], rowCount: 3 }]],
    ['a different row count', [{ columns: ['id', 'name'], rowCount: 4 }]],
  ]) {
    it(`result sets with ${label}`, () =>
      assert.deepEqual(compareSignatures(oneBatch([], [], { resultSets: base }), oneBatch([], [], { resultSets: other })).differences, [
        { batch: 1, kind: 'result-sets', dry: base, commit: other },
      ]));
  }
});

describe('buildSignature leaves tempdb out before it checks a count', () => {
  it('reads a tempdb record count that went down without throwing, and keeps it out of the signature', () => {
    const signature = buildSignature({
      baseline: [{ databaseId: 2, records: 30, bytes: 900 }, { databaseId: USER_DB, records: 10, bytes: 100 }],
      batches: [{ after: [{ databaseId: 2, records: 28, bytes: 800 }, { databaseId: USER_DB, records: 13, bytes: 400 }], completed: true, resultSets: [] }],
    });
    assert.deepEqual(signature.batches[0].records, { [USER_DB]: 3 });
  });
  it('still refuses a user database count that went down', () =>
    assert.throws(
      () => buildSignature({ baseline: [{ databaseId: USER_DB, records: 10, bytes: 1 }], batches: [{ after: [{ databaseId: USER_DB, records: 9, bytes: 1 }], completed: true, resultSets: [] }] }),
      RangeError,
    ));
});
