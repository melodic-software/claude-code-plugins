import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { checkStatement } from '../../../src/features/read/statement.mjs';

const SECOND_STATEMENTS = [
  'SELECT 1 AS a DISABLE TRIGGER trg ON dbo.t',
  'SELECT 1 AS a ENABLE TRIGGER trg ON dbo.t',
  'SELECT 1 AS a RECEIVE TOP(1) * FROM q',
  'SELECT 1 AS a SEND ON CONVERSATION @h',
  'SELECT 1 AS a MOVE CONVERSATION @h TO @g',
  "SELECT 1 AS a THROW 50000, N'x', 1",
  'SELECT x DISABLE TRIGGER trg ON dbo.t',
  'SELECT * ENABLE TRIGGER trg ON dbo.t',
  'SELECT * RECEIVE TOP(1) * FROM q',
  'SELECT x FROM t SEND ON CONVERSATION @h',
  'SELECT * MOVE CONVERSATION @h TO @g',
  "SELECT x THROW 50000, N'x', 1",
  'SELECT a FROM t WHERE a = 1 DISABLE TRIGGER trg ON dbo.t',
  'SELECT a FROM t ORDER BY a DESC RECEIVE TOP(1) * FROM q',
  'WITH c AS (SELECT 1 AS n) SELECT n FROM c THROW 50000, N\'x\', 1',
];

const LEGITIMATE_READS = [
  'SELECT a b, c d FROM t x',
  'SELECT a.b c FROM dbo.t AS x WITH (NOLOCK) JOIN dbo.u y ON y.id = x.id',
  "SELECT 1 'label', N'text' AS other",
  "SELECT N'abc' b",
  'WITH c (n) AS (SELECT 1), d AS (SELECT n FROM c) SELECT n FROM d',
  'SELECT a FROM t ORDER BY a DESC, b ASC OFFSET 10 ROWS FETCH NEXT 5 ROWS ONLY',
  'SELECT a FROM t ORDER BY 1 OFFSET 0 ROWS FETCH FIRST 1 ROW ONLY',
  'SELECT a, b FROM t FOR JSON PATH, ROOT(\'r\'), INCLUDE_NULL_VALUES',
  "SELECT a FROM t FOR XML PATH('r'), ROOT('x'), TYPE",
  'SELECT a FROM t FOR XML RAW, ELEMENTS XSINIL',
  'SELECT TOP 10 PERCENT WITH TIES a FROM t ORDER BY a',
  'SELECT TOP (5) PERCENT a, b FROM t',
  'SELECT DISTINCT a FROM t LEFT OUTER JOIN u ON u.a = t.a CROSS APPLY f(t.a) AS g',
  "SELECT CASE x WHEN 1 THEN 'a' ELSE 'b' END AS y, CASE WHEN x IS NOT NULL THEN 1 END z FROM t",
  "SELECT a FROM t WHERE a BETWEEN 1 AND 2 AND b NOT LIKE 'x%' ESCAPE '!' OR c IN (1, 2) OR d IS NULL",
  'SELECT a COLLATE Latin1_General_CI_AS AS b FROM t',
  "SELECT d AT TIME ZONE 'UTC' AS utc FROM t",
  'SELECT COUNT(*) OVER (PARTITION BY a ORDER BY b ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS n FROM t',
  "SELECT STRING_AGG(a, ',') WITHIN GROUP (ORDER BY a) AS s FROM t",
  'SELECT a, COUNT(*) FROM t GROUP BY a HAVING COUNT(*) > 1',
  'SELECT a FROM t GROUP BY GROUPING SETS ((a), ())',
  "SELECT a FROM t FOR SYSTEM_TIME AS OF '2024-01-01' AS h",
  'SELECT a FROM t UNION ALL SELECT b FROM u EXCEPT SELECT c FROM v',
  'SELECT a FROM t WHERE EXISTS (SELECT 1 FROM u) AND a IS DISTINCT FROM b',
  'SELECT x = 1, @@SERVERNAME AS s, NULL AS n',
  'SELECT a FROM OPENJSON(@j) WITH (a int) AS j',
  'SELECT a FROM t WINDOW w AS (PARTITION BY a)',
];

describe('a second statement led by a word after a complete SELECT', () => {
  for (const sql of SECOND_STATEMENTS) {
    it(`is refused: ${sql}`, () => {
      const result = checkStatement(sql);
      assert.equal(result.ok, false, sql);
      assert.match(result.reason, /only one read statement may run/);
    });
  }
});

describe('a read whose words continue the SELECT', () => {
  for (const sql of LEGITIMATE_READS) it(`is accepted: ${sql}`, () => assert.deepEqual(checkStatement(sql), { ok: true }, sql));
});
