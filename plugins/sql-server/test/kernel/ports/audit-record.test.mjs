import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { AuditUnavailableError, beforeImageRecord, outcomeRecord, pendingRecord, textDroppedRecord } from '../../../src/kernel/ports/audit-record.mjs';

describe('text-dropped record', () => {
  const FINGERPRINT = `sha256:${'a'.repeat(64)}`;
  it('takes the environment, one of the two flags and the config fingerprint, and nothing else', () => {
    assert.deepEqual(textDroppedRecord({ environment: 'alpha', flag: 'scripts.keepText', configFingerprint: FINGERPRINT }), {
      environment: 'alpha',
      flag: 'scripts.keepText',
      configFingerprint: FINGERPRINT,
    });
    assert.throws(() => textDroppedRecord({ environment: 'alpha', flag: 'readMode', configFingerprint: FINGERPRINT }), TypeError);
    assert.throws(() => textDroppedRecord({ environment: 'alpha', flag: 'keepText', configFingerprint: 'abc' }), TypeError);
    assert.throws(() => textDroppedRecord({ environment: 'alpha', flag: 'keepText', configFingerprint: FINGERPRINT, statementText: 'x' }), TypeError);
  });
});

const SENTINEL = 'zq-sentinel-7731';

const PENDING = {
  callId: 'call-1',
  environment: 'alpha',
  database: 'shop_main',
  tool: 'write',
  statementKind: 'UPDATE',
  statementText: 'UPDATE t SET a = 1 WHERE id = 2',
  keepText: true,
  expectedRows: 1,
  serverIdentity: { serverName: 'alpha-host', engineEdition: 3 },
};

const OUTCOME = { pendingId: 'p-1', outcome: 'rolled-back-count-mismatch', actualRows: 2, sqlError: { number: 50000, state: 1, class: 16 }, cancelled: true };

const refusedByName = (build, fields, key) => {
  assert.throws(
    () => build(fields),
    (error) => error instanceof TypeError && error.message.includes(`"${key}"`) && !error.message.includes(SENTINEL),
    `${key} is refused by name`,
  );
};

describe('pendingRecord', () => {
  it('AUDIT-RECORD keeps every pending field and freezes the record', () => {
    const record = pendingRecord(PENDING);
    assert.deepEqual(record, PENDING);
    assert.ok(Object.isFrozen(record));
  });

  it('AUDIT-RECORD fills keepText with false and leaves absent optional fields out', () => {
    const { keepText, expectedRows, serverIdentity, ...required } = PENDING;
    assert.deepEqual(pendingRecord(required), { ...required, keepText: false });
  });

  it('AUDIT-RECORD accepts a script-shaped pending record unchanged', () => {
    const script = { ...PENDING, tool: 'script_commit', statementKind: 'SCRIPT', dryRunId: 'dry-9', keepText: false };
    delete script.expectedRows;
    assert.deepEqual(pendingRecord(script), script);
  });

  it('AUDIT-RECORD refuses an unknown key by name, never echoing its value', () => {
    refusedByName(pendingRecord, { ...PENDING, errorMessage: SENTINEL }, 'errorMessage');
  });

  it('AUDIT-RECORD refuses a wrong type on each pending field', () => {
    const wrong = {
      callId: 7,
      environment: 7,
      database: 7,
      tool: 'Write',
      statementKind: 'update',
      statementText: 7,
      keepText: 'yes',
      expectedRows: 1.5,
      serverIdentity: { serverName: 7 },
      dryRunId: 7,
    };
    for (const [key, value] of Object.entries(wrong)) refusedByName(pendingRecord, { ...PENDING, [key]: value }, key);
    refusedByName(pendingRecord, { ...PENDING, serverIdentity: { serverName: 'x', engineEdition: SENTINEL } }, 'serverIdentity');
    refusedByName(pendingRecord, { ...PENDING, serverIdentity: {} }, 'serverIdentity');
  });

  it('AUDIT-RECORD keeps a server identity that names only the engine edition', () => {
    const record = { ...PENDING, serverIdentity: { engineEdition: 3 } };
    assert.deepEqual(pendingRecord(record), record);
  });

  it('AUDIT-RECORD refuses a missing required pending field', () => {
    const { callId, ...rest } = PENDING;
    refusedByName(pendingRecord, rest, 'callId');
  });
});

describe('outcomeRecord', () => {
  it('AUDIT-RECORD keeps every outcome field and freezes the record', () => {
    const record = outcomeRecord(OUTCOME);
    assert.deepEqual(record, OUTCOME);
    assert.ok(Object.isFrozen(record));
  });

  it('AUDIT-RECORD fills cancelled with false', () => {
    assert.deepEqual(outcomeRecord({ pendingId: 'p-1', outcome: 'committed' }), { pendingId: 'p-1', outcome: 'committed', cancelled: false });
  });

  it('AUDIT-RECORD refuses an outcome that is not kebab-case', () => {
    for (const outcome of ['lock_timeout', 'Committed', '', '-x', 'a--b']) refusedByName(outcomeRecord, { ...OUTCOME, outcome }, 'outcome');
  });

  it('AUDIT-RECORD refuses a wrong type on each outcome field and an unknown key', () => {
    const wrong = { pendingId: 7, actualRows: -1, sqlError: { number: 1, state: 1 }, cancelled: 1, beforeImage: '', beforeImageRows: -1 };
    for (const [key, value] of Object.entries(wrong)) refusedByName(outcomeRecord, { ...OUTCOME, [key]: value }, key);
    refusedByName(outcomeRecord, { ...OUTCOME, message: SENTINEL }, 'message');
  });

  it('AUDIT-RECORD keeps beforeImage and beforeImageRows on outcome records', () => {
    const record = outcomeRecord({ pendingId: 'p-1', outcome: 'committed', actualRows: 2, beforeImage: 'before-images/before-2026-12-16-p-1.json', beforeImageRows: 2 });
    assert.equal(record.beforeImage, 'before-images/before-2026-12-16-p-1.json');
    assert.equal(record.beforeImageRows, 2);
  });
});

describe('beforeImageRecord', () => {
  const BASE = {
    pendingId: 'p-1',
    callId: 'c-1',
    environment: 'alpha',
    database: 'app',
    statementKind: 'UPDATE',
    columns: ['id', 'name'],
    rows: [[1, 'a']],
  };

  it('freezes valid records and accepts matching MERGE actions', () => {
    const rec = beforeImageRecord({ ...BASE, statementKind: 'MERGE', actions: ['UPDATE'] });
    assert.ok(Object.isFrozen(rec));
    assert.deepEqual(rec.actions, ['UPDATE']);
  });

  it('refuses INSERT, unsafe pendingId, mismatched actions length, and unknown keys', () => {
    refusedByName(beforeImageRecord, { ...BASE, statementKind: 'INSERT' }, 'statementKind');
    refusedByName(beforeImageRecord, { ...BASE, pendingId: '../escape' }, 'pendingId');
    assert.throws(() => beforeImageRecord({ ...BASE, statementKind: 'MERGE', actions: ['UPDATE', 'DELETE'] }), TypeError);
    refusedByName(beforeImageRecord, { ...BASE, extra: SENTINEL }, 'extra');
  });
});

describe('AuditUnavailableError', () => {
  it('AUDIT-RECORD carries the audit-unavailable code, the cause class and the directory', () => {
    const error = new AuditUnavailableError('fsync failed', '/var/audit');
    assert.ok(error instanceof Error);
    assert.equal(error.code, 'audit-unavailable');
    assert.equal(error.name, 'AuditUnavailableError');
    assert.match(error.message, /fsync failed/);
    assert.match(error.message, /\/var\/audit/);
  });
});
