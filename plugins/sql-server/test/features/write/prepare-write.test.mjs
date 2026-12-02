// Grammar positions of TOP and the OUTPUT clause, read 2026-12-01:
// https://learn.microsoft.com/en-us/sql/t-sql/queries/update-transact-sql
// https://learn.microsoft.com/en-us/sql/t-sql/statements/delete-transact-sql
// https://learn.microsoft.com/en-us/sql/t-sql/statements/merge-transact-sql
import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { checkWriteStatement, prepareWrite } from '../../../src/features/write/statement.mjs';
import { tokenize } from '../../../src/kernel/policy/statement.mjs';

const MERGE_THREE_ACTIONS =
  'MERGE INTO t USING (SELECT id, v FROM s) AS src ON t.id = src.id ' +
  'WHEN MATCHED THEN UPDATE SET t.v = src.v WHEN NOT MATCHED THEN INSERT (id, v) VALUES (src.id, src.v) ' +
  'WHEN NOT MATCHED BY SOURCE THEN DELETE;';

const VARIABLE = '@sql_server_before_image';
const CAPTURE = `OUTPUT deleted.* INTO ${VARIABLE}`;
const COLUMNS = [
  { name: 'id', type: 'int' },
  { name: 'na]me', type: 'nvarchar(50)' },
  { name: 'rv', type: 'rowversion' },
];

const BOUND_CASES = [
  ['an INSERT ... VALUES', 'INSERT INTO t (a) VALUES (1)', 'INSERT TOP (4) INTO t (a) VALUES (1)', 'INSERT'],
  ['an INSERT ... DEFAULT VALUES without INTO', 'INSERT t DEFAULT VALUES', 'INSERT TOP (4) t DEFAULT VALUES', 'INSERT'],
  [
    'an INSERT ... SELECT with a set operator',
    'INSERT INTO t (a) SELECT a FROM s UNION ALL SELECT a FROM u',
    'INSERT TOP (4) INTO t (a) SELECT a FROM s UNION ALL SELECT a FROM u',
    'INSERT',
  ],
  [
    'an UPDATE with a subquery in SET, a FROM, a join and a WHERE',
    'UPDATE o SET o.status = 2, o.total = (SELECT SUM(x) FROM l) FROM dbo.Orders AS o JOIN c ON c.id = o.cid WHERE o.id = 7',
    'UPDATE TOP (4) o SET o.status = 2, o.total = (SELECT SUM(x) FROM l) FROM dbo.Orders AS o JOIN c ON c.id = o.cid WHERE o.id = 7',
    'UPDATE',
  ],
  [
    'a DELETE with a subquery',
    'DELETE FROM t WHERE id IN (SELECT id FROM s)',
    'DELETE TOP (4) FROM t WHERE id IN (SELECT id FROM s)',
    'DELETE',
  ],
  ['a DELETE t FROM t JOIN u', 'DELETE t FROM t JOIN u ON u.id = t.id', 'DELETE TOP (4) t FROM t JOIN u ON u.id = t.id', 'DELETE'],
  [
    'a WITH-led DELETE',
    'WITH old AS (SELECT id FROM t WHERE d < 1) DELETE FROM old',
    'WITH old AS (SELECT id FROM t WHERE d < 1) DELETE TOP (4) FROM old',
    'DELETE',
  ],
  [
    'a WITH-led UPDATE',
    'WITH c AS (SELECT id, v FROM t) UPDATE c SET v = 0',
    'WITH c AS (SELECT id, v FROM t) UPDATE TOP (4) c SET v = 0',
    'UPDATE',
  ],
  [
    'an UPDATE with a table hint',
    'UPDATE t WITH (ROWLOCK) SET a = 1 WHERE id = 2',
    'UPDATE TOP (4) t WITH (ROWLOCK) SET a = 1 WHERE id = 2',
    'UPDATE',
  ],
  ['the three-action MERGE', MERGE_THREE_ACTIONS, MERGE_THREE_ACTIONS.replace('MERGE INTO', 'MERGE TOP (4) INTO'), 'MERGE', true],
  ['a statement ending in a semicolon and a comment', 'DELETE FROM t WHERE id = 1; -- done', 'DELETE TOP (4) FROM t WHERE id = 1; -- done', 'DELETE', true],
];

const SUBQUERY_TOP_CASES = [
  [
    'a TOP in a WHERE subquery',
    'DELETE FROM t WHERE id IN (SELECT TOP (5) id FROM t ORDER BY d)',
    'DELETE TOP (4) FROM t WHERE id IN (SELECT TOP (5) id FROM t ORDER BY d)',
    'DELETE',
  ],
  [
    'a TOP in the source SELECT of INSERT ... SELECT',
    'INSERT INTO t (a) SELECT TOP (5) a FROM s ORDER BY a',
    'INSERT TOP (4) INTO t (a) SELECT TOP (5) a FROM s ORDER BY a',
    'INSERT',
  ],
  [
    'a TOP in a CTE',
    'WITH c AS (SELECT TOP (5) id FROM t ORDER BY d) DELETE FROM c',
    'WITH c AS (SELECT TOP (5) id FROM t ORDER BY d) DELETE TOP (4) FROM c',
    'DELETE',
  ],
];

const COMMENTED_CASES = [
  [
    'keywords in a comment, a string and a bracketed name',
    "/* UPDATE */ UPDATE t SET note = 'DELETE FROM x' WHERE [UPDATE] = 1",
    "/* UPDATE */ UPDATE TOP (4) t SET note = 'DELETE FROM x' WHERE [UPDATE] = 1",
    'UPDATE',
  ],
  [
    'the DML word in a leading line comment',
    '-- MERGE\nMERGE INTO t USING s ON t.id = s.id WHEN MATCHED THEN DELETE;',
    '-- MERGE\nMERGE TOP (4) INTO t USING s ON t.id = s.id WHEN MATCHED THEN DELETE;',
    'MERGE',
    true,
  ],
  ['a lower-case statement', 'update t set a = 1 where id = 2', 'update TOP (4) t set a = 1 where id = 2', 'UPDATE'],
];

const BEFORE_IMAGE_CASES = [
  ['a simple UPDATE', 'UPDATE t SET a = 1 WHERE id = 2', `UPDATE TOP (2) t SET a = 1 ${CAPTURE} WHERE id = 2`],
  [
    'an UPDATE with a FROM and a join',
    'UPDATE o SET o.status = 2 FROM dbo.Orders AS o JOIN c ON c.id = o.cid WHERE o.id = 7',
    `UPDATE TOP (2) o SET o.status = 2 ${CAPTURE} FROM dbo.Orders AS o JOIN c ON c.id = o.cid WHERE o.id = 7`,
  ],
  [
    'an UPDATE with a subquery FROM inside SET',
    'UPDATE t SET total = (SELECT SUM(x) FROM l WHERE l.id = t.id) WHERE id = 7',
    `UPDATE TOP (2) t SET total = (SELECT SUM(x) FROM l WHERE l.id = t.id) ${CAPTURE} WHERE id = 7`,
  ],
  ['a DELETE FROM t WHERE', 'DELETE FROM t WHERE id = 1', `DELETE TOP (2) FROM t ${CAPTURE} WHERE id = 1`],
  ['a DELETE t FROM t JOIN u', 'DELETE t FROM t JOIN u ON u.id = t.id', `DELETE TOP (2) t ${CAPTURE} FROM t JOIN u ON u.id = t.id`],
  ['a DELETE with no WHERE', 'DELETE FROM t', `DELETE TOP (2) FROM t\n${CAPTURE}`],
  [
    'a DELETE with a table hint',
    'DELETE FROM t WITH (ROWLOCK) WHERE id = 1',
    `DELETE TOP (2) FROM t WITH (ROWLOCK) ${CAPTURE} WHERE id = 1`,
  ],
  [
    'a MERGE without OPTION',
    'MERGE INTO t USING s ON t.id = s.id WHEN MATCHED THEN DELETE;',
    `MERGE TOP (2) INTO t USING s ON t.id = s.id WHEN MATCHED THEN DELETE ${CAPTURE};`,
  ],
  [
    'a MERGE with OPTION',
    'MERGE INTO t USING s ON t.id = s.id WHEN MATCHED THEN UPDATE SET t.v = s.v OPTION (MAXDOP 1);',
    `MERGE TOP (2) INTO t USING s ON t.id = s.id WHEN MATCHED THEN UPDATE SET t.v = s.v ${CAPTURE} OPTION (MAXDOP 1);`,
  ],
  [
    'a WITH-led DELETE',
    'WITH c AS (SELECT id FROM t WHERE d < 1) DELETE FROM c WHERE id > 0',
    `WITH c AS (SELECT id FROM t WHERE d < 1) DELETE TOP (2) FROM c ${CAPTURE} WHERE id > 0`,
  ],
  ['an UPDATE ending in a line comment', 'UPDATE t SET a = 1 -- set a', `UPDATE TOP (2) t SET a = 1 -- set a\n${CAPTURE}`],
  [
    'an UPDATE with OPTION and no WHERE',
    'UPDATE t SET a = 1 OPTION (MAXDOP 1)',
    `UPDATE TOP (2) t SET a = 1 ${CAPTURE} OPTION (MAXDOP 1)`,
  ],
];

/** One sample per refusal class in write-statement.test.mjs. */
const REFUSAL_SAMPLES = [
  'SELECT * FROM t',
  'DROP TABLE t',
  'DELETE FROM a; DELETE FROM b',
  'UPDATE a SET x = 1 DELETE FROM b',
  'DELETE FROM t COMMIT TRANSACTION',
  'UPDATE t SET a = 1 SET NOCOUNT ON',
  'UPDATE t SET a = 1 SELECT * FROM big',
  'INSERT INTO t SELECT x INTO newtab FROM s',
  'UPDATE t SET a = 1 DISABLE TRIGGER tr ON t',
  'INSERT INTO t EXEC dbo.p',
  'DELETE FROM t OUTPUT deleted.* WHERE id = 1',
  "INSERT INTO t SELECT * FROM OPENROWSET('x', 'y', 'z')",
  'WITH c AS (SELECT 1 AS a)',
  'DELETE FROM t WHERE id IN (1, 2',
  ' ; ',
  "UPDATE t SET a = 'x",
];

const prepares = (sql, expected, kind, terminated = false, expectedRows = 3) => {
  const result = prepareWrite(sql, { expectedRows });
  assert.deepEqual(result, { ok: true, statement: expected, bound: expectedRows + 1, kind, terminated }, sql);
  assert.ok(Object.isFrozen(result), 'the prepared write is frozen');
};

const sameTokens = (actual, expected, message) =>
  assert.deepEqual(
    actual.map(({ kind, value }) => [kind, value]),
    expected.map(({ kind, value }) => [kind, value]),
    message,
  );

/**
 * The prepared text is the source with the inserted texts added and nothing else: removing them
 * gives the source byte for byte, and the tokens are the source's with the inserted tokens spliced
 * in where the inserted text sits.
 */
function assertInsertedOnly(sql, statement, insertions) {
  let rest = statement;
  const positions = [];
  for (const text of insertions) {
    const at = rest.indexOf(text);
    assert.ok(at >= 0, `the statement holds ${JSON.stringify(text)}`);
    positions.push(at);
    rest = rest.slice(0, at) + rest.slice(at + text.length);
  }
  assert.equal(rest, sql, 'removing the inserted texts gives the source');
  const expected = [];
  let cursor = 0;
  for (const text of insertions) {
    const at = statement.indexOf(text);
    expected.push(...tokenize(statement.slice(cursor, at)), ...tokenize(text));
    cursor = at + text.length;
  }
  expected.push(...tokenize(statement.slice(cursor)));
  sameTokens(tokenize(statement), expected, 'tokens are the source tokens plus the inserted ones');
  sameTokens(
    tokenize(sql),
    expected.filter((_, k) => !insertedTokenIndexes(statement, insertions).has(k)),
    'no source token changed',
  );
}

function insertedTokenIndexes(statement, insertions) {
  const indexes = new Set();
  let count = 0;
  let cursor = 0;
  for (const text of insertions) {
    const at = statement.indexOf(text);
    count += tokenize(statement.slice(cursor, at)).length;
    const width = tokenize(text).length;
    for (let k = 0; k < width; k += 1) indexes.add(count + k);
    count += width;
    cursor = at + text.length;
  }
  return indexes;
}

describe('prepareWrite adds the row bound', () => {
  for (const [name, sql, expected, kind, terminated] of BOUND_CASES) {
    it(`TOP-BOUND ${name}`, () => prepares(sql, expected, kind, terminated));
  }

  it('TOP-BOUND expectedRows 0 gives TOP (1)', () =>
    prepares('DELETE FROM t WHERE id = 1', 'DELETE TOP (1) FROM t WHERE id = 1', 'DELETE', false, 0));

  it('TOP-BOUND expectedRows 2147483647 gives TOP (2147483648)', () => {
    const result = prepareWrite('UPDATE t SET a = 1', { expectedRows: 2147483647 });
    assert.equal(result.statement, 'UPDATE TOP (2147483648) t SET a = 1');
    assert.equal(result.bound, 2147483648);
  });

  for (const expectedRows of [-1, 2147483648, 1.5, '3', undefined, Number.NaN]) {
    it(`TOP-BOUND expectedRows ${String(expectedRows)} (${typeof expectedRows}) throws a RangeError`, () =>
      assert.throws(() => prepareWrite('DELETE FROM t', { expectedRows }), RangeError));
  }

  for (const sql of REFUSAL_SAMPLES) {
    it(`TOP-BOUND returns checkWriteStatement's refusal unchanged: ${JSON.stringify(sql)}`, () => {
      const result = prepareWrite(sql, { expectedRows: 1 });
      assert.equal(result.ok, false, 'a refusal');
      assert.deepEqual(result, checkWriteStatement(sql));
    });
  }
});

describe('prepareWrite lexes strictly, as the read path does', () => {
  for (const [name, sql] of [
    ['a non-ASCII letter outside a literal', 'UPDATE t SET a = 1 WHERE né = 1'],
    ['a control character outside a literal', 'DELETE FROM t WHERE id = 1\u0001'],
    ['a line-end lookalike that may end a comment differently', 'DELETE FROM t -- c WHERE id = 1'],
    ['a bare carriage return', 'DELETE FROM t\rWHERE id = 1'],
  ]) {
    it(`STRICT refuses ${name}`, () => {
      const result = prepareWrite(sql, { expectedRows: 1 });
      assert.equal(result.ok, false, 'a refusal');
      assert.equal(typeof result.reason, 'string');
    });
  }

  it('STRICT accepts non-ASCII inside a string literal', () => {
    prepares("UPDATE t SET a = N'café' WHERE id = 2", "UPDATE TOP (4) t SET a = N'café' WHERE id = 2", 'UPDATE');
  });
});

describe('prepareWrite and a user-written TOP', () => {
  for (const sql of [
    'INSERT TOP (5) INTO t (a) SELECT a FROM s',
    'UPDATE TOP (3) t SET a = 1',
    'DELETE TOP (2) FROM t',
    'MERGE TOP (1) INTO t USING s ON t.id = s.id WHEN MATCHED THEN DELETE;',
    'UPDATE TOP (10) PERCENT t SET a = 1',
    'WITH c AS (SELECT id FROM t) DELETE TOP (1) FROM c',
  ]) {
    it(`TOP-REFUSE refuses a TOP on the DML itself: ${sql}`, () => {
      const result = prepareWrite(sql, { expectedRows: 1 });
      assert.equal(result.ok, false, 'a refusal');
      assert.match(result.reason, /the server sets the row bound; remove TOP from the (INSERT|UPDATE|DELETE|MERGE)/);
    });
  }

  for (const [name, sql, expected, kind] of SUBQUERY_TOP_CASES) {
    it(`TOP-REFUSE accepts ${name}`, () => prepares(sql, expected, kind));
  }
});

describe('prepareWrite only inserts text', () => {
  for (const [name, sql, expected, kind, terminated] of [...BOUND_CASES, ...SUBQUERY_TOP_CASES, ...COMMENTED_CASES]) {
    it(`TOP-INVARIANT ${name}`, () => {
      const result = prepareWrite(sql, { expectedRows: 3 });
      assert.deepEqual(result, { ok: true, statement: expected, bound: 4, kind, terminated: terminated ?? false });
      assertInsertedOnly(sql, result.statement, [' TOP (4)']);
      const tokens = tokenize(result.statement);
      const top = tokens.findIndex((t, k) => t.value === 'TOP' && tokens[k + 2]?.value === '4');
      assert.equal(tokens[top - 1].value, kind, 'the bound follows the main DML word');
    });
  }

  for (const [name, sql, options, insertion] of [
    ['expectedRows 0', 'DELETE FROM t WHERE id = 1', { expectedRows: 0 }, ' TOP (1)'],
    ['expectedRows 2147483647', 'UPDATE t SET a = 1', { expectedRows: 2147483647 }, ' TOP (2147483648)'],
    ['an INSERT given a beforeImage', 'INSERT INTO t (a) VALUES (1)', { expectedRows: 1, beforeImage: { columns: COLUMNS } }, ' TOP (2)'],
    ['an UPDATE without a beforeImage', 'UPDATE t SET a = 1', { expectedRows: 1 }, ' TOP (2)'],
    ['a DELETE without a beforeImage', 'DELETE FROM t', { expectedRows: 1 }, ' TOP (2)'],
    ['a MERGE without a beforeImage', 'MERGE INTO t USING s ON t.id = s.id WHEN MATCHED THEN DELETE;', { expectedRows: 1 }, ' TOP (2)'],
  ]) {
    it(`TOP-INVARIANT ${name}`, () => {
      const result = prepareWrite(sql, options);
      assert.equal(result.ok, true, result.reason);
      assertInsertedOnly(sql, result.statement, [insertion]);
    });
  }

  for (const [name, sql, expected] of BEFORE_IMAGE_CASES) {
    it(`TOP-INVARIANT with a before-image plan: ${name}`, () => {
      const result = prepareWrite(sql, { expectedRows: 1, beforeImage: { columns: COLUMNS } });
      assert.equal(result.statement, expected);
      const capture = expected.includes(`\n${CAPTURE}`) ? `\n${CAPTURE}` : expected.includes(`${CAPTURE};`) ? ` ${CAPTURE}` : `${CAPTURE} `;
      assertInsertedOnly(sql, result.statement, [' TOP (2)', capture]);
    });
  }
});

describe('prepareWrite plans a before-image', () => {
  const declare = `DECLARE ${VARIABLE} TABLE ([id] int, [na]]me] nvarchar(50), [rv] binary(8))`;

  for (const [name, sql, expected] of BEFORE_IMAGE_CASES) {
    it(`BEFORE-IMAGE ${name}`, () => {
      const result = prepareWrite(sql, { expectedRows: 1, beforeImage: { columns: COLUMNS } });
      assert.equal(result.ok, true, result.reason);
      assert.equal(result.statement, expected);
      assert.deepEqual(result.beforeImage, { variable: VARIABLE, declare });
      assert.ok(Object.isFrozen(result.beforeImage), 'the plan is frozen');
    });
  }

  it('BEFORE-IMAGE gives an INSERT no plan', () => {
    const result = prepareWrite('INSERT INTO t (a) VALUES (1)', { expectedRows: 1, beforeImage: { columns: COLUMNS } });
    assert.deepEqual(result, { ok: true, statement: 'INSERT TOP (2) INTO t (a) VALUES (1)', bound: 2, kind: 'INSERT', terminated: false });
  });

  it('BEFORE-IMAGE adds no OUTPUT without a beforeImage', () => {
    for (const sql of ['UPDATE t SET a = 1', 'DELETE FROM t', 'MERGE INTO t USING s ON t.id = s.id WHEN MATCHED THEN DELETE;']) {
      const result = prepareWrite(sql, { expectedRows: 1 });
      assert.equal(result.ok, true, sql);
      assert.equal('beforeImage' in result, false, sql);
      assert.doesNotMatch(result.statement, /OUTPUT/, sql);
    }
  });

  for (const [name, beforeImage] of [
    ['empty columns', { columns: [] }],
    ['missing columns', {}],
    ['a type that is not a type name', { columns: [{ name: 'id', type: 'int); DROP TABLE x; --' }] }],
  ]) {
    it(`BEFORE-IMAGE refuses ${name}`, () => {
      const result = prepareWrite('DELETE FROM t WHERE id = 1', { expectedRows: 1, beforeImage });
      assert.equal(result.ok, false, 'a refusal');
      assert.match(result.reason, /before-image/);
    });
  }
});
