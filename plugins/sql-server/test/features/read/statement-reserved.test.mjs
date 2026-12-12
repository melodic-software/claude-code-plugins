import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { SELECT_RESERVED_KEYWORDS, checkStatement } from '../../../src/features/read/statement.mjs';

const refusedWith = (sql, reason) => {
  const result = checkStatement(sql);
  assert.equal(result.ok, false, sql);
  assert.match(result.reason, reason, sql);
};

describe('the six second-statement forms', () => {
  const FORMS = [
    'SELECT 1 AS a DISABLE TRIGGER trg ON dbo.t',
    'SELECT 1 AS a ENABLE TRIGGER trg ON dbo.t',
    'SELECT 1 AS a RECEIVE TOP(1) * FROM q',
    'SELECT 1 AS a SEND ON CONVERSATION @h',
    'SELECT 1 AS a MOVE CONVERSATION @h TO @g',
    "SELECT 1 AS a THROW 50000, N'x', 1",
  ];
  for (const sql of FORMS) it(`are refused: ${sql}`, () => refusedWith(sql, /only one read statement may run/));
});

describe('a word no SELECT uses, refused by name even where an alias could stand', () => {
  const CASES = [
    ['SELECT a FROM t PLAN', /^PLAN is a reserved keyword no SELECT uses/],
    ['SELECT a x FROM t TRIGGER', /^TRIGGER is a reserved keyword no SELECT uses/],
    ['SELECT a FROM t KEY', /^KEY is a reserved keyword no SELECT uses/],
    ['SELECT x CONVERSATION FROM t', /^CONVERSATION is not allowed: only one read statement may run/],
    ['SELECT x THROW FROM t', /^THROW is not allowed: only one read statement may run/],
    ['SELECT * FROM t RECEIVE', /^RECEIVE is not allowed: only one read statement may run/],
    ['SELECT send FROM t', /^SEND is not allowed: only one read statement may run/],
  ];
  for (const [sql, reason] of CASES) it(sql, () => refusedWith(sql, reason));

  it('counts nothing inside a bracketed name, a string or a comment', () => {
    assert.deepEqual(checkStatement("SELECT [plan], [send], 'THROW CONVERSATION' AS x FROM t -- TRIGGER"), { ok: true });
  });
});

describe('ordinary reads with SELECT keywords', () => {
  const READS = [
    "SELECT CASE WHEN a > 1 THEN 'x' ELSE 'y' END AS c FROM t",
    'SELECT a COLLATE Latin1_General_CI_AS AS a2 FROM t',
    'SELECT p.[1], p.[2] FROM (SELECT k, v FROM t) AS s PIVOT (SUM(v) FOR k IN ([1], [2])) AS p',
    'SELECT u.k, u.v FROM t UNPIVOT (v FOR k IN (a, b)) AS u',
    'SELECT ROW_NUMBER() OVER (ORDER BY a) AS n FROM t',
    'SELECT a FROM t TABLESAMPLE (10 PERCENT)',
    'SELECT a FROM t FOR JSON PATH',
    "SELECT a FROM t FOR XML PATH('r')",
    'SELECT a FROM t ORDER BY a OFFSET 5 ROWS FETCH NEXT 10 ROWS ONLY',
    'SELECT TOP 3 WITH TIES a FROM t ORDER BY a',
    'SELECT COALESCE(a, b), NULLIF(a, 0), CURRENT_TIMESTAMP, SESSION_USER, SYSTEM_USER FROM t',
    'SELECT a FROM t WHERE CONTAINS(body, N\'x\') AND NOT EXISTS (SELECT 1 FROM u)',
  ];
  for (const sql of READS) it(`is accepted: ${sql}`, () => assert.deepEqual(checkStatement(sql), { ok: true }, sql));
});

describe('the SELECT-legal reserved keywords', () => {
  it('are one frozen set', () => {
    assert.ok(Object.isFrozen(SELECT_RESERVED_KEYWORDS));
    assert.ok(SELECT_RESERVED_KEYWORDS.includes('PIVOT'));
    assert.equal(SELECT_RESERVED_KEYWORDS.includes('TRIGGER'), false);
  });
});
