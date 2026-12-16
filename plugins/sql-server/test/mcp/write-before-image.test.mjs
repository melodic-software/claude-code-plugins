// test-scope: plugins/sql-server/.claude-plugin/plugin.json
import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, readdirSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, describe, it } from 'node:test';
import { createFakeAuditSink } from '../../src/adapters/audit/fake.mjs';
import { AUDIT_HOME, createJsonlAuditSink } from '../../src/adapters/audit/jsonl.mjs';
import {
  BEFORE_IMAGE_MARKER_BASE,
  BEFORE_IMAGE_VAR,
  MAX_DESCRIBE_COLUMNS,
  ROLLBACK_BATCH,
  VERDICT_MARKER_COLUMN,
  beforeImageColumns,
  beforeImageMarkerColumn,
  writeBatchWithBeforeImage,
} from '../../src/features/write/sql.mjs';
import { prepareBeforeImageCapture, prepareWrite } from '../../src/features/write/statement.mjs';
import { createRedactor, isPasswordColumn, redactBeforeImageRows } from '../../src/kernel/policy/redactor.mjs';
import { DriverError } from '../../src/kernel/session/driver-error.mjs';
import { call, stack } from './stack.mjs';

const tempRoot = mkdtempSync(join(tmpdir(), 'sql-server-before-image-'));
after(() => rmSync(tempRoot, { recursive: true, force: true }));

const resultOf = async (s, name, args) => (await s.server.handle(call(1, name, args))).result;
const dataOf = (result) => JSON.parse(result.content[0].text);
const verdictRow = (matched, affected) => [{ matched, affected, [VERDICT_MARKER_COLUMN]: true }];
const captureRows = (rows, marker = BEFORE_IMAGE_MARKER_BASE) => rows.map((row) => ({ [marker]: true, ...row }));

describe('prepareBeforeImageCapture builds probe SQL and splices OUTPUT ... INTO', () => {
  it('returns undefined for INSERT statements', () => {
    const prep = prepareWrite("INSERT INTO dbo.items (id, name) VALUES (1, N'a')", { expectedRows: 1 });
    assert.equal(prep.ok, true);
    assert.equal(prepareBeforeImageCapture(prep.statement, prep.kind), undefined);
  });

  const CASES = [
    [
      'simple UPDATE',
      "UPDATE dbo.items SET name = N'x' WHERE id = 1",
      'SELECT * FROM dbo.items',
      `UPDATE TOP (2) dbo.items SET name = N'x' OUTPUT deleted.* INTO ${BEFORE_IMAGE_VAR} WHERE id = 1`,
      false,
    ],
    [
      'UPDATE with FROM alias and join',
      'UPDATE o SET o.status = 2 FROM dbo.Orders AS o JOIN dbo.Customers c ON c.id = o.cid WHERE o.id = 7',
      'SELECT * FROM dbo.Orders',
      `UPDATE TOP (2) o SET o.status = 2 OUTPUT deleted.* INTO ${BEFORE_IMAGE_VAR} FROM dbo.Orders AS o JOIN dbo.Customers c ON c.id = o.cid WHERE o.id = 7`,
      false,
    ],
    [
      'UPDATE with bare FROM alias (no AS)',
      'UPDATE o SET o.status = 2 FROM dbo.Orders o WHERE o.id = 7',
      'SELECT * FROM dbo.Orders',
      `UPDATE TOP (2) o SET o.status = 2 OUTPUT deleted.* INTO ${BEFORE_IMAGE_VAR} FROM dbo.Orders o WHERE o.id = 7`,
      false,
    ],
    [
      'UPDATE ending with line comment and trailing space',
      'UPDATE dbo.items SET a = 1 -- trailing comment ',
      'SELECT * FROM dbo.items',
      `UPDATE TOP (2) dbo.items SET a = 1 -- trailing comment \nOUTPUT deleted.* INTO ${BEFORE_IMAGE_VAR}`,
      false,
    ],
    [
      'UPDATE with OPTION and no WHERE',
      'UPDATE dbo.items SET a = 1 OPTION (MAXDOP 1)',
      'SELECT * FROM dbo.items',
      `UPDATE TOP (2) dbo.items SET a = 1 OUTPUT deleted.* INTO ${BEFORE_IMAGE_VAR} OPTION (MAXDOP 1)`,
      false,
    ],
    [
      'WITH-led UPDATE targeting CTE',
      "WITH c AS (SELECT id, name FROM dbo.items WHERE id = 1) UPDATE c SET name = N'z'",
      'WITH c AS (SELECT id, name FROM dbo.items WHERE id = 1) SELECT * FROM c',
      `WITH c AS (SELECT id, name FROM dbo.items WHERE id = 1) UPDATE TOP (2) c SET name = N'z'\nOUTPUT deleted.* INTO ${BEFORE_IMAGE_VAR}`,
      false,
    ],
    [
      'simple DELETE FROM',
      'DELETE FROM dbo.items WHERE id = 1',
      'SELECT * FROM dbo.items',
      `DELETE TOP (2) FROM dbo.items OUTPUT deleted.* INTO ${BEFORE_IMAGE_VAR} WHERE id = 1`,
      false,
    ],
    [
      'DELETE with table hint',
      'DELETE FROM dbo.items WITH (ROWLOCK) WHERE id = 1',
      'SELECT * FROM dbo.items',
      `DELETE TOP (2) FROM dbo.items WITH (ROWLOCK) OUTPUT deleted.* INTO ${BEFORE_IMAGE_VAR} WHERE id = 1`,
      false,
    ],
    [
      'DELETE alias FROM table',
      'DELETE t FROM dbo.items AS t JOIN dbo.other o ON o.id = t.id WHERE o.k = 1',
      'SELECT * FROM dbo.items',
      `DELETE TOP (2) t OUTPUT deleted.* INTO ${BEFORE_IMAGE_VAR} FROM dbo.items AS t JOIN dbo.other o ON o.id = t.id WHERE o.k = 1`,
      false,
    ],
    [
      'DELETE ending in semicolon and comment',
      'DELETE FROM dbo.items; -- done',
      'SELECT * FROM dbo.items',
      `DELETE TOP (2) FROM dbo.items\nOUTPUT deleted.* INTO ${BEFORE_IMAGE_VAR}; -- done`,
      false,
    ],
    [
      'MERGE with OPTION and semicolon',
      'MERGE INTO dbo.merged AS t USING dbo.src AS s ON t.id = s.id WHEN MATCHED THEN UPDATE SET t.name = s.name OPTION (MAXDOP 1);',
      'SELECT * FROM dbo.merged',
      `MERGE TOP (2) INTO dbo.merged AS t USING dbo.src AS s ON t.id = s.id WHEN MATCHED THEN UPDATE SET t.name = s.name OUTPUT $action, deleted.* INTO ${BEFORE_IMAGE_VAR} OPTION (MAXDOP 1);`,
      true,
    ],
    [
      'MERGE ending in semicolon',
      'MERGE INTO dbo.merged AS t USING dbo.src AS s ON t.id = s.id WHEN MATCHED THEN DELETE;',
      'SELECT * FROM dbo.merged',
      `MERGE TOP (2) INTO dbo.merged AS t USING dbo.src AS s ON t.id = s.id WHEN MATCHED THEN DELETE\nOUTPUT $action, deleted.* INTO ${BEFORE_IMAGE_VAR};`,
      true,
    ],
  ];

  for (const [label, sql, expectedProbe, expectedOutput, expectedWithAction] of CASES) {
    it(label, () => {
      const prep = prepareWrite(sql, { expectedRows: 1 });
      assert.equal(prep.ok, true, prep.reason);
      const capture = prepareBeforeImageCapture(prep.statement, prep.kind);
      assert.equal(capture.probeSql, expectedProbe);
      assert.equal(capture.withAction, expectedWithAction);
      assert.equal(capture.outputSql(BEFORE_IMAGE_VAR), expectedOutput);
    });
  }
});

describe('beforeImageColumns maps SQL Server metadata for table variables', () => {
  it('maps timestamp/rowversion, sysname, CLR types and ordinary types', () => {
    const res = beforeImageColumns([
      [1, 'id', 'int', null, null, null, null],
      [2, 'rv', 'timestamp', null, null, null, null],
      [3, 'obj', 'sysname', null, null, null, null],
      [4, 'h', 'hierarchyid', 'sys', 'hierarchyid', null, null],
      [5, 'total', 'decimal(29,4)', null, null, null, null],
      [6, 'name', 'nvarchar(50)', null, null, null, null],
    ]);
    assert.deepEqual(res, {
      ok: true,
      columns: [
        { name: 'id', sqlType: 'int' },
        { name: 'rv', sqlType: 'varbinary(8)' },
        { name: 'obj', sqlType: 'nvarchar(128)' },
        { name: 'h', sqlType: '[sys].[hierarchyid]' },
        { name: 'total', sqlType: 'decimal(29,4)' },
        { name: 'name', sqlType: 'nvarchar(50)' },
      ],
    });
  });

  for (const bad of ['text', 'ntext', 'image']) {
    it(`refuses unsupported ${bad} columns before BEGIN TRANSACTION`, () => {
      const res = beforeImageColumns([[1, 'legacy', bad, null, null, null, null]]);
      assert.equal(res.ok, false);
      assert.equal(res.outcome, 'refused');
      assert.match(res.reason, new RegExp(bad));
    });
  }

  it('reports compile error messages as server-error', () => {
    const res = beforeImageColumns([[0, null, null, null, null, 208, "Invalid object name 'dbo.missing'."]]);
    assert.deepEqual(res, { ok: false, outcome: 'server-error', reason: "Invalid object name 'dbo.missing'." });
  });

  it('avoids colliding with existing __sql_server_action and __sql_server_before_image columns', () => {
    const cols = [
      { name: '__sql_server_action', sqlType: 'nvarchar(20)' },
      { name: BEFORE_IMAGE_MARKER_BASE, sqlType: 'int' },
      { name: 'id', sqlType: 'int' },
    ];
    assert.equal(beforeImageMarkerColumn(cols), `${BEFORE_IMAGE_MARKER_BASE}_1`);
    const batch = writeBatchWithBeforeImage(
      `MERGE TOP (2) INTO dbo.t USING s ON t.id = s.id WHEN MATCHED THEN DELETE\nOUTPUT $action, deleted.* INTO ${BEFORE_IMAGE_VAR};`,
      1,
      'MERGE',
      cols,
    );
    assert.match(batch, /\[__sql_server_action_1\] nvarchar\(10\) NULL, \[__sql_server_action\] nvarchar\(20\) NULL/);
    assert.match(batch, /CAST\(1 AS bit\) AS \[__sql_server_before_image_1\], \[__sql_server_action_1\]/);
    assert.match(batch, /WHERE \[__sql_server_action_1\] IN \(N'UPDATE', N'DELETE'\);/);
  });
});

describe('before-image row redaction', () => {
  it('redacts password-named columns, registered secrets, and credential-shaped strings while keeping ordinary columns', () => {
    const redactor = createRedactor();
    redactor.register('UltraSecretValue99!');
    assert.equal(isPasswordColumn('password'), true);
    assert.equal(isPasswordColumn('dbPassword'), true);
    assert.equal(isPasswordColumn('user_pwd'), true);
    assert.equal(isPasswordColumn('passwordHint'), false);
    assert.equal(isPasswordColumn('name'), false);

    const columns = ['id', 'name', 'password', 'dbPassword', 'passwordHint', 'notes'];
    const rows = [
      [1, 'alpha', 'plain-pw', null, 'pet name', 'Server=db;Password=hunter2; secret=UltraSecretValue99!'],
      [2, 'beta', 12345, 'other-pw', 'color', 'https://admin:topsecret@db.example/app'],
    ];
    const redacted = redactBeforeImageRows(columns, rows, redactor.redact);
    assert.deepEqual(redacted, [
      [1, 'alpha', '[redacted]', null, 'pet name', 'Server=db;Password=[redacted]; secret=[redacted]'],
      [2, 'beta', '[redacted]', '[redacted]', 'color', 'https://admin:[redacted]@db.example/app'],
    ]);
  });
});

describe('commit-coupled before-image capture in writeOperations', () => {
  const DESCRIBE_ROWS = [
    { ordinal: 1, name: 'id', systemType: 'int', userTypeSchema: null, userTypeName: null, errorNumber: null, errorMessage: null },
    { ordinal: 2, name: 'name', systemType: 'nvarchar(50)', userTypeSchema: null, userTypeName: null, errorNumber: null, errorMessage: null },
    { ordinal: 3, name: 'password', systemType: 'nvarchar(50)', userTypeSchema: null, userTypeName: null, errorNumber: null, errorMessage: null },
  ];

  const writeDriver = ({
    describeRows = DESCRIBE_ROWS,
    capturedSets = [captureRows([{ id: 1, name: 'old', password: 'pw1' }]), verdictRow(true, 1)],
    commit = [{ committed: true }],
    rollback = [{ rolledBack: true }],
  } = {}) => ({
    answer: (sql) => {
      if (/dm_exec_describe_first_result_set/.test(sql)) return describeRows;
      if (/BEGIN TRANSACTION;/.test(sql)) return { sets: capturedSets };
      if (/COMMIT TRANSACTION;/.test(sql)) return commit;
      if (/ROLLBACK TRANSACTION;/.test(sql)) return rollback;
      return undefined;
    },
  });

  it('persists the redacted before-image before COMMIT and links it on the outcome audit record', async () => {
    const order = [];
    const redactor = createRedactor();
    const auditDir = mkdtempSync(join(tempRoot, 'commit-'));
    const real = createJsonlAuditSink({ dir: auditDir, pid: 10, now: () => Date.UTC(2026, 11, 16, 10, 0, 0), redact: redactor.redact });
    const audit = {
      pending: async (rec) => {
        order.push('pending');
        return real.pending(rec);
      },
      beforeImage: async (rec) => {
        order.push(`beforeImage:commits=${commitsSeen()}`);
        return real.beforeImage(rec);
      },
      outcome: async (rec) => {
        order.push(`outcome:commits=${commitsSeen()}`);
        return real.outcome(rec);
      },
    };
    const s = stack({ driver: writeDriver(), audit });
    const commitsSeen = () => s.fake.log.filter((e) => e.event === 'request' && /COMMIT TRANSACTION;/.test(e.sql)).length;
    const result = await resultOf(s, 'write', { sql: "UPDATE dbo.users SET name = N'new' WHERE id = 1", expectedRows: 1, database: 'app' });
    assert.deepEqual(dataOf(result), { committed: true, outcome: 'committed', rowCount: 1 });
    assert.deepEqual(order, ['pending', 'beforeImage:commits=0', 'outcome:commits=1']);

    const auditFile = readFileSync(join(auditDir, AUDIT_HOME, readdirSync(join(auditDir, AUDIT_HOME)).find((f) => f.startsWith('audit-'))), 'utf8')
      .trim()
      .split('\n')
      .map((line) => JSON.parse(line));
    const [pendingLine, outcomeLine] = auditFile;
    assert.equal(outcomeLine.outcome, 'committed');
    assert.equal(outcomeLine.beforeImageRows, 1);
    assert.equal(outcomeLine.beforeImage, `before-images/before-2026-12-16-${pendingLine.id}.json`);
    const saved = JSON.parse(readFileSync(join(auditDir, AUDIT_HOME, outcomeLine.beforeImage), 'utf8'));
    assert.equal(saved.pendingId, pendingLine.id);
    assert.deepEqual(saved.columns, ['id', 'name', 'password']);
    assert.deepEqual(saved.rows, [[1, 'old', '[redacted]']]);
  });

  it('ignores preceding AFTER trigger result sets and their row volume when capturing the before-image', async () => {
    const audit = createFakeAuditSink({ beforeImages: true });
    const triggerRows = Array.from({ length: 12 }, (_, idx) => ({ trigger_msg: `fired-${idx}`, matched: true, affected: 99 }));
    const s = stack({
      driver: writeDriver({
        capturedSets: [
          triggerRows,
          [{ note: 'second trigger set' }],
          captureRows([{ id: 1, name: 'real-old', password: 'pw1' }]),
          verdictRow(true, 1),
        ],
      }),
      audit,
    });
    const result = await resultOf(s, 'write', { sql: "UPDATE dbo.users SET name = N'new' WHERE id = 1", expectedRows: 1, database: 'app' });
    assert.deepEqual(dataOf(result), { committed: true, outcome: 'committed', rowCount: 1 });
    const img = audit.events.find((e) => e.type === 'before-image');
    assert.deepEqual(img.columns, ['id', 'name', 'password']);
    assert.deepEqual(img.rows, [[1, 'real-old', '[redacted]']]);
  });

  it('rolls back instead of committing if a trigger outputs rows and no marker-tagged capture set arrives', async () => {
    const audit = createFakeAuditSink({ beforeImages: true });
    const s = stack({
      driver: writeDriver({
        capturedSets: [[{ trigger_msg: 'only trigger output' }], verdictRow(true, 1)],
      }),
      audit,
    });
    const result = await resultOf(s, 'write', { sql: "UPDATE dbo.users SET name = N'new' WHERE id = 1", expectedRows: 1, database: 'app' });
    assert.equal(result.isError, true);
    assert.equal(result.structuredContent.code, 'audit-unavailable');
    assert.equal(s.fake.log.filter((e) => e.event === 'request' && /COMMIT TRANSACTION;/.test(e.sql)).length, 0);
    assert.equal(s.fake.log.filter((e) => e.event === 'request' && e.sql === ROLLBACK_BATCH).length, 1);
    assert.equal(audit.events.filter((e) => e.type === 'before-image').length, 0);
  });

  it('describes all target columns even when write.limits.rowCap is smaller than the column count', async () => {
    const audit = createFakeAuditSink({ beforeImages: true });
    const s = stack({
      environments: { alpha: { write: { auth: { type: 'sql-login', user: { env: 'ALPHA_WRITE_USER' }, password: { env: 'ALPHA_WRITE_PASSWORD' } }, limits: { rowCap: 1 } } } },
      driver: writeDriver(),
      audit,
    });
    const result = await resultOf(s, 'write', { sql: "UPDATE dbo.users SET name = N'new' WHERE id = 1", expectedRows: 1, database: 'app' });
    assert.deepEqual(dataOf(result), { committed: true, outcome: 'committed', rowCount: 1 });
    const img = audit.events.find((e) => e.type === 'before-image');
    assert.deepEqual(img.columns, ['id', 'name', 'password']);
    assert.deepEqual(img.rows, [[1, 'old', '[redacted]']]);
  });

  it('refuses before sending the write when DESCRIBE_TARGET_COLUMNS exceeds MAX_DESCRIBE_COLUMNS', async () => {
    const audit = createFakeAuditSink({ beforeImages: true });
    const hugeDescribe = Array.from({ length: MAX_DESCRIBE_COLUMNS + 1 }, (_, i) => ({
      ordinal: i + 1,
      name: `c${i + 1}`,
      systemType: 'int',
      userTypeSchema: null,
      userTypeName: null,
      errorNumber: null,
      errorMessage: null,
    }));
    const s = stack({ driver: writeDriver({ describeRows: hugeDescribe }), audit });
    const result = await resultOf(s, 'write', { sql: "UPDATE dbo.users SET name = N'new' WHERE id = 1", expectedRows: 1, database: 'app' });
    assert.equal(result.isError, true);
    assert.equal(result.structuredContent.code, 'refused');
    assert.equal(s.fake.log.filter((e) => e.event === 'request' && /BEGIN TRANSACTION;/.test(e.sql)).length, 0);
  });

  it('captures MERGE UPDATE and DELETE actions cleanly while skipping INSERT actions', async () => {
    const audit = createFakeAuditSink({ beforeImages: true });
    const s = stack({
      driver: writeDriver({
        capturedSets: [
          captureRows([
            { __sql_server_action: 'UPDATE', id: 1, name: 'm1', password: 'p1' },
            { __sql_server_action: 'DELETE', id: 2, name: 'm2', password: 'p2' },
          ]),
          verdictRow(true, 3),
        ],
      }),
      audit,
    });
    const merge =
      "MERGE INTO dbo.merged AS t USING (VALUES (1, N'x')) AS s(id, name) ON t.id = s.id " +
      'WHEN MATCHED THEN UPDATE SET name = s.name WHEN NOT MATCHED THEN INSERT (id, name) VALUES (s.id, s.name);';
    const result = await resultOf(s, 'write', { sql: merge, expectedRows: 3, database: 'app' });
    assert.equal(dataOf(result).outcome, 'committed');
    const img = audit.events.find((e) => e.type === 'before-image');
    assert.deepEqual(img.columns, ['id', 'name', 'password']);
    assert.deepEqual(img.actions, ['UPDATE', 'DELETE']);
    assert.deepEqual(img.rows, [
      [1, 'm1', '[redacted]'],
      [2, 'm2', '[redacted]'],
    ]);
  });

  it('saves an empty before-image when expectedRows is 0 or MERGE inserts only', async () => {
    const audit = createFakeAuditSink({ beforeImages: true });
    const s = stack({
      driver: writeDriver({
        capturedSets: [
          { columns: [BEFORE_IMAGE_MARKER_BASE, '__sql_server_action', 'id', 'name', 'password'], rows: [] },
          verdictRow(true, 1),
        ],
      }),
      audit,
    });
    const merge =
      "MERGE INTO dbo.merged AS t USING (VALUES (9, N'n')) AS s(id, name) ON t.id = s.id " +
      'WHEN NOT MATCHED THEN INSERT (id, name) VALUES (s.id, s.name);';
    const result = await resultOf(s, 'write', { sql: merge, expectedRows: 1, database: 'app' });
    assert.equal(dataOf(result).outcome, 'committed');
    const img = audit.events.find((e) => e.type === 'before-image');
    assert.deepEqual(img.columns, ['id', 'name', 'password']);
    assert.deepEqual(img.actions, []);
    assert.deepEqual(img.rows, []);
  });

  it('rolls back and refuses audit-unavailable when persisting the before-image fails', async () => {
    const audit = createFakeAuditSink({ beforeImageFault: true });
    const s = stack({ driver: writeDriver(), audit });
    const result = await resultOf(s, 'write', { sql: 'DELETE FROM dbo.users WHERE id = 1', expectedRows: 1, database: 'app' });
    assert.equal(result.isError, true);
    assert.equal(result.structuredContent.code, 'audit-unavailable');
    assert.equal(s.fake.log.filter((e) => e.event === 'request' && /COMMIT TRANSACTION;/.test(e.sql)).length, 0);
    assert.equal(s.fake.log.filter((e) => e.event === 'request' && e.sql === ROLLBACK_BATCH).length, 1);
    assert.equal(audit.events.at(-1).outcome, 'audit-unavailable');
  });

  it('reports unknown if before-image fails and ROLLBACK fails', async () => {
    const audit = createFakeAuditSink({ beforeImageFault: true });
    const s = stack({ driver: writeDriver({ rollback: new DriverError('connection lost', { kind: 'closed', code: 'ESOCKET' }) }), audit });
    const result = await resultOf(s, 'write', { sql: 'DELETE FROM dbo.users WHERE id = 1', expectedRows: 1, database: 'app' });
    assert.equal(result.isError, true);
    assert.equal(result.structuredContent.code, 'unknown');
    assert.equal(audit.events.at(-1).outcome, 'unknown');
  });

  it('keeps the beforeImage link on the outcome line when COMMIT fails with unknown', async () => {
    const audit = createFakeAuditSink({ beforeImages: true });
    const s = stack({ driver: writeDriver({ commit: new DriverError('connection lost', { kind: 'closed', code: 'ESOCKET' }) }), audit });
    const result = await resultOf(s, 'write', { sql: 'DELETE FROM dbo.users WHERE id = 1', expectedRows: 1, database: 'app' });
    assert.equal(result.isError, true);
    assert.equal(result.structuredContent.code, 'unknown');
    const outcome = audit.events.at(-1);
    assert.equal(outcome.outcome, 'unknown');
    assert.match(outcome.beforeImage, /^before-images\/before-1970-01-01-pending-1\.json$/);
    assert.equal(outcome.beforeImageRows, 1);
  });

  it('writes no before-image on rolled-back-count-mismatch or on INSERT', async () => {
    const audit = createFakeAuditSink({ beforeImages: true });
    const mismatchStack = stack({
      driver: writeDriver({ capturedSets: [verdictRow(false, 2)], commit: [{ committed: false }] }),
      audit,
    });
    const mismatch = await resultOf(mismatchStack, 'write', { sql: 'DELETE FROM dbo.users WHERE id > 0', expectedRows: 1, database: 'app' });
    assert.equal(mismatch.structuredContent.code, 'rolled-back-count-mismatch');
    assert.equal(audit.events.filter((e) => e.type === 'before-image').length, 0);

    const insertStack = stack({
      driver: {
        answer: (sql) => {
          if (/BEGIN TRANSACTION;/.test(sql)) return [{ matched: true, affected: 1 }];
          if (/COMMIT TRANSACTION;/.test(sql)) return [{ committed: true }];
          return undefined;
        },
      },
      audit,
    });
    const inserted = await resultOf(insertStack, 'write', { sql: "INSERT INTO dbo.users (id, name) VALUES (9, N'i')", expectedRows: 1, database: 'app' });
    assert.equal(dataOf(inserted).outcome, 'committed');
    assert.equal(insertStack.fake.log.filter((e) => e.event === 'request' && /dm_exec_describe_first_result_set/.test(e.sql)).length, 0);
    assert.equal(audit.events.filter((e) => e.type === 'before-image').length, 0);
  });
});
