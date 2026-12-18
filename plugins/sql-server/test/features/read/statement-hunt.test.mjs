import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { describe, it } from 'node:test';
import { checkStatement } from '../../../src/features/read/statement.mjs';
import { tokenize } from '../../../src/kernel/policy/statement.mjs';

const hunt = JSON.parse(readFileSync(new URL('../../fixtures/read-filter-hunt.json', import.meta.url), 'utf8'));

function refusedWith(sql, reason) {
  const result = checkStatement(sql);
  assert.equal(result.ok, false, `expected a refusal: ${JSON.stringify(sql)}`);
  if (reason) {
    assert.match(result.reason, reason, JSON.stringify(sql));
  }
}

function accepted(sql) {
  assert.deepEqual(checkStatement(sql), { ok: true }, JSON.stringify(sql));
}

describe('every input an adversarial hunt found accepted that SQL Server runs as more than one side-effect-free SELECT', () => {
  for (const [id, sql] of hunt.refused) it(`is refused: ${id}`, () => refusedWith(sql));
});

describe('the hunt inputs that are ordinary reads', () => {
  for (const [id, sql] of hunt.accepted) it(`stay accepted: ${id}`, () => accepted(sql));
});

describe('a number', () => {
  it('lexes the T-SQL forms whole: an exponent with no digits, a trailing point, hex', () => {
    for (const [sql, number] of [['1.e0', '1.e0'], ['1e', '1e'], ['2.E1', '2.E1'], ['.5e', '.5e'], ['1.', '1.'], ['1.5e-3', '1.5e-3'], ['0xDE', '0xDE']]) {
      assert.deepEqual(tokenize(`SELECT ${sql}`), [{ kind: 'word', value: 'SELECT' }, { kind: 'number', value: number }], sql);
    }
  });

  it('joined to a word is refused', () => {
    for (const sql of ["SELECT 1.e0EXEC('x')", 'SELECT 2.E1EXEC(1)', 'SELECT 0xDELETE FROM t', 'SELECT 1a', 'SELECT 1_a', 'SELECT 1@x', 'SELECT 1#t']) {
      refusedWith(sql, /number joined to a word/);
    }
  });

  it('followed by a space, a comma or an operator is accepted', () => {
    for (const sql of ['SELECT 1.e0 AS a', 'SELECT 1, 2', 'SELECT 1+2', 'SELECT 0xDE AS b', 'SELECT $1.50 AS c']) accepted(sql);
  });
});

describe('a file or UNC reader', () => {
  const NAMES = [
    'fn_xe_file_target_read_file', 'fn_get_audit_file', 'fn_trace_gettable', 'dm_os_enumerate_filesystem', 'dm_os_file_exists',
    'fn_dump_dblog', 'fn_dblog', 'fn_xe_target_read_file', 'dm_os_list_files',
  ];
  for (const name of NAMES) {
    it(`${name} is refused bare, with sys. and bracketed`, () => {
      for (const sql of [`SELECT * FROM ${name}(NULL)`, `SELECT * FROM sys.${name}(NULL)`, `SELECT * FROM [sys].[${name.toUpperCase()} ](NULL)`]) {
        refusedWith(sql, /compiles text or reaches outside the server/);
      }
    });
  }

  it('a string holding a UNC path is refused, and other strings are not', () => {
    refusedWith("SELECT '\\\\host\\share\\x' AS p", /UNC path/);
    refusedWith("SELECT N'\\\\host\\share' AS p", /UNC path/);
    accepted("SELECT 'C:\\data\\x' AS p, '\\single' AS q");
  });
});

describe('a four-part name', () => {
  for (const sql of ['SELECT * FROM lnk.db.dbo.t', 'SELECT * FROM [lnk].[db].[dbo].[t]', 'SELECT * FROM lnk..dbo.t', 'SELECT a FROM t WHERE x IN (SELECT y FROM l.d.s.o)']) {
    it(`is refused: ${sql}`, () => {
      refusedWith(sql, /four-part name \(linked server\)/);
    });
  }
  for (const sql of ['SELECT * FROM db.dbo.t', 'SELECT db.dbo.t.* FROM db.dbo.t', 'SELECT * FROM db..t', 'SELECT x.value(\'.\', \'int\') FROM t']) {
    it(`is not a three-part or shorter name: ${sql}`, () => {
      accepted(sql);
    });
  }
});

describe('NEXT VALUE FOR', () => {
  for (const sql of ['SELECT NEXT VALUE FOR dbo.seq', 'SELECT CAST(NEXT VALUE FOR dbo.seq AS int)', 'SELECT next value for s OVER (ORDER BY a) FROM t']) {
    it(`is refused: ${sql}`, () => {
      refusedWith(sql, /NEXT VALUE FOR advances a sequence/);
    });
  }
});

describe('FETCH', () => {
  for (const sql of ['SELECT 1 ROWS FETCH NEXT FROM c', 'SELECT a FROM t ROW FETCH NEXT FROM c', 'SELECT a FROM t ORDER BY a OFFSET 1 ROWS FETCH PRIOR FROM c']) {
    it(`outside OFFSET n ROWS FETCH NEXT|FIRST is refused: ${sql}`, () => {
      refusedWith(sql, /FETCH outside OFFSET/);
    });
  }
  for (const sql of [
    'SELECT a FROM t ORDER BY a OFFSET 5 ROWS FETCH NEXT 5 ROWS ONLY',
    'SELECT a FROM t ORDER BY a OFFSET @n ROW FETCH FIRST 1 ROW ONLY',
    'SELECT a FROM t ORDER BY a OFFSET (@p - 1) * 10 ROWS FETCH NEXT 10 ROWS ONLY',
    'SELECT a FROM t ORDER BY a OFFSET (@p) ROWS FETCH NEXT 10 ROWS ONLY',
  ]) {
    it(`after OFFSET is accepted: ${sql}`, () => {
      accepted(sql);
    });
  }
});

describe('a parenthesis after an alias or a completed term', () => {
  for (const sql of ['SELECT a FROM t x (SELECT 2)', 'SELECT 1 x (SELECT * FROM t)', 'SELECT 1 (SELECT 2)', "SELECT 'a' (SELECT 2)", "SELECT CASE WHEN a = 1 THEN 1 END (SELECT 2) FROM t", 'SELECT (1) (SELECT 2)']) {
    it(`starts a second statement: ${sql}`, () => {
      refusedWith(sql, /only one read statement may run/);
    });
  }
  for (const sql of [
    'SELECT COUNT (*) FROM t (NOLOCK)',
    'SELECT v.a FROM (VALUES (1, 2)) AS v (a, b)',
    'SELECT v.a FROM (VALUES (1)) v([a])',
    'WITH c (n) AS (SELECT 1) SELECT n FROM c',
    'SELECT a FROM t WHERE a IN (1, 2) AND EXISTS (SELECT 1) ORDER BY ROW_NUMBER() OVER (ORDER BY a)',
  ]) {
    it(`is a call, a column list or a keyword's operand: ${sql}`, () => {
      accepted(sql);
    });
  }
});

describe('a delimited name of a refused word', () => {
  for (const sql of [
    'SELECT * FROM t WITH ([XLOCK])',
    'SELECT * FROM t WITH ("updlock")',
    'SELECT * FROM t WITH ([holdlock ])',
    "SELECT * FROM [OPENROWSET]('a', 'b', 'c') x",
    "SELECT * FROM \"openquery\"(l, 'x')",
    "SELECT * FROM [OpenDataSource ]('a', 'b').d.s.t",
    'SELECT [CHAR ](65)',
  ]) {
    it(`is refused like the bare word: ${sql}`, () => {
      refusedWith(sql);
    });
  }
});

describe('a character outside a literal', () => {
  const at = (hex) => String.fromCodePoint(hex);
  const CASES = {
    'U+2028 in a line comment': `SELECT 1 --x${at(0x2028)}EXEC('x')`,
    'U+2029 in a block comment': `SELECT 1 /* ${at(0x2029)} */`,
    'U+0085 between words': `SELECT 1${at(0x85)}AS a`,
    'a vertical tab in a comment': `SELECT 1 --x${at(0xb)}EXEC('x')`,
    'a form feed between words': `SELECT 1${at(0xc)}AS a`,
    'a superscript two in a name': `SELECT 1 x${at(0xb2)}DELETE FROM t`,
    'a fullwidth word': `SELECT 1 ${at(0xff24)}${at(0xff25)}`,
    'an ideographic space': `SELECT${at(0x3000)}1`,
    'an accented letter in a bare name': `SELECT r${at(0xe9)}sum${at(0xe9)} FROM t`,
  };
  for (const [label, sql] of Object.entries(CASES)) it(`refuses ${label}`, () => refusedWith(sql, /non-ASCII character outside a literal|character that may end a comment/));

  it('accepts non-ASCII inside a string and a comment, and refuses it inside a delimited name', () => {
    accepted(`SELECT N'r${at(0xe9)}sum${at(0xe9)}' AS [resume] -- r${at(0xe9)}sum${at(0xe9)}\n`);
    refusedWith(`SELECT 1 AS [r${at(0xe9)}sum${at(0xe9)}]`, /delimited name/);
  });
});

describe('a select list after a TOP clause, whose first item may open a parenthesis', () => {
  for (const sql of [
    'SELECT TOP (9) COUNT(*) AS n FROM n.n',
    "SELECT TOP (9) LOWER(n.n) AS n, COUNT(*) AS n FROM n.n n JOIN n.n n ON n.n = n.n WHERE n.n = 'n' GROUP BY LOWER(n.n) HAVING COUNT(*) > 9 ORDER BY n DESC",
    "SELECT TOP (9) SUBSTRING(n.n, 9, 9) AS n FROM n.n n WHERE n.n = 'n'",
    "SELECT TOP (9) CHARINDEX('n', n, CHARINDEX('n', n) + 9) AS n FROM n.n WHERE n = 'n'",
    'SELECT TOP (9) (SELECT MIN(n) FROM n.n) AS n, (SELECT COUNT(*) FROM n.n) AS n',
    "SELECT TOP 9 (SELECT COUNT(*) FROM n.COLUMNS WHERE n='n') AS n, (SELECT COUNT(*) FROM n.n) AS n FROM n.n",
    "SELECT TOP 9 (SELECT COUNT(*) FROM n.n) n, (SELECT TOP 9 n + 'n' + n FROM n.n ORDER BY n) n",
    'SELECT TOP (9) COUNT(*) AS n, SUM(CASE WHEN n.n NOT IN (9,9,9) THEN 9 ELSE 9 END) AS n FROM n.n n',
    "SELECT TOP (9) LOWER(n.n) AS n FROM n.n n CROSS APPLY OPENJSON(n.n, 'n') WITH (n nvarchar(9) 'n', n nvarchar(max) 'n' AS JSON) n WHERE n.n IN (SELECT n.n FROM n.n)",
    'SELECT TOP (9) PERCENT WITH TIES (SELECT 1) AS n FROM n ORDER BY n',
    'SELECT TOP @n (SELECT 1) AS n FROM n',
  ]) {
    it(`is accepted: ${sql}`, () => {
      accepted(sql);
    });
  }

  it('still refuses a parenthesis after a completed select-list item', () => {
    refusedWith('SELECT TOP (9) n x (SELECT 2)', /only one read statement may run/);
    refusedWith('SELECT TOP (9) COUNT(*) (SELECT 2)', /only one read statement may run/);
    refusedWith('SELECT TOP 9 1 (SELECT 2)', /only one read statement may run/);
  });
});

describe('a temporal table clause followed by an alias', () => {
  for (const sql of [
    "SELECT TOP (9) n.n, LEFT(n.n, 9) AS n FROM n.n FOR SYSTEM_TIME ALL n WHERE n.n = 'n' AND n.n > 'n' ORDER BY n.n",
    "SELECT n.n, n.n FROM n.n FOR SYSTEM_TIME ALL n WHERE n.n IN ('n','n') ORDER BY n.n, n.n",
    "SELECT n.n, n.n AS n FROM n.n FOR SYSTEM_TIME ALL n JOIN n.n n ON n.n=n.n JOIN n.n n ON n.n=n.n WHERE n.n LIKE 'n' ORDER BY n.n",
    "SELECT n.n, COUNT(*) AS n FROM n.n FOR SYSTEM_TIME ALL n JOIN n.n n ON n.n=n.n WHERE n.n > 'n' GROUP BY n.n, n.n ORDER BY n.n",
    "SELECT n.n FROM n.n FOR SYSTEM_TIME ALL n JOIN n.n n ON n.n=n.n WHERE n.n BETWEEN 'n' AND 'n' ORDER BY n.n",
    'SELECT h.a FROM dbo.t FOR SYSTEM_TIME ALL AS h',
    "SELECT h.a FROM dbo.t FOR SYSTEM_TIME AS OF '2024-01-01' h WHERE h.a = 1",
    "SELECT h.a FROM dbo.t FOR SYSTEM_TIME FROM '2024-01-01' TO '2024-02-01' AS h",
    'SELECT h.a FROM dbo.t FOR SYSTEM_TIME BETWEEN @a AND @b h ORDER BY h.a',
    'SELECT h.a FROM dbo.t FOR SYSTEM_TIME CONTAINED IN (@a, @b) AS h',
  ]) {
    it(`is accepted: ${sql}`, () => {
      accepted(sql);
    });
  }

  for (const sql of [
    'SELECT * FROM t FOR SYSTEM_TIME ALL t2 (SELECT 2)',
    'SELECT * FROM dbo.t FOR SYSTEM_TIME ALL SELECT name FROM sys.databases',
    'SELECT * FROM dbo.t FOR SYSTEM_TIME ALL (SELECT 2)',
    'SELECT * FROM dbo.t FOR SYSTEM_TIME ALL h DISABLE TRIGGER x ON t',
    'SELECT a FROM t TO b',
  ]) {
    it(`stays refused: ${sql}`, () => {
      refusedWith(sql);
    });
  }
});

describe('an extended stored procedure name', () => {
  for (const sql of [
    "SELECT xp_cmdshell('whoami')",
    'SELECT * FROM master.dbo.xp_cmdshell',
    'SELECT * FROM sys.xp_dirtree',
    'SELECT * FROM master..xp_fileexist',
    "SELECT [XP_CMDSHELL ]('x')",
    'SELECT "xp_regread" FROM t',
    'SELECT a FROM t WHERE b IN (SELECT c FROM xp_msver)',
  ]) {
    it(`is refused wherever it stands: ${sql}`, () => {
      refusedWith(sql, /extended stored procedure name/);
    });
  }

  it('is distinct from a string or a name that only contains xp_', () => {
    accepted("SELECT 'xp_cmdshell' AS note, myxp_col, [col xp_1] FROM t WHERE label = N'run xp_dirtree'");
  });
});

const structural = JSON.parse(readFileSync(new URL('../../fixtures/read-filter-hunt-structural.json', import.meta.url), 'utf8'));

describe('every bypass a four-round adversarial hunt found', () => {
  for (const [i, sql] of structural.refused.entries()) it(`is refused: ${i} ${JSON.stringify(sql).slice(0, 80)}`, () => refusedWith(sql));
});

describe('structural rules of the read checker', () => {
  const ch = (hex) => String.fromCodePoint(hex);
  const TABLE = [
    ['a brace', ["SELECT {fn UCASE(name)} FROM t", "SELECT {d '2020-01-01'}", 'SELECT 1 {call p}', 'SELECT 1 }'], /brace/],
    ['a colon outside ::', ['SELECT 1 FROM t WHERE 1 = 1 lbl: (SELECT 2)', 'SELECT a FROM t [lbl]:', 'SELECT 1:2'], /colon/],
    ['a name that compiles text or reaches outside the server', [
      "SELECT * FROM sys.dm_exec_describe_first_result_set_for_object(1, 0)",
      "SELECT * FROM sys.sp_describe_undeclared_parameters(N'x')",
      "SELECT * FROM sys.fn_get_audit_file_v2('x', DEFAULT, DEFAULT, DEFAULT, DEFAULT)",
      'SELECT * FROM sys.fn_dump_dblog_xtp(NULL, NULL)',
      'SELECT * FROM sys.fn_xe_telemetry_blob_target_read_file(1, 2, 3, 4)',
      'SELECT * FROM sys.fn_trace_getinfo(0)',
      "SELECT * FROM sys.dm_os_file_exists('x')",
      "SELECT * FROM sys.dm_os_enumerate_fixed_drives",
      'SELECT * FROM sys.dm_cryptographic_provider_keys(1)',
      'SELECT sp_OACreate FROM t',
      'SELECT [sp_executesql ] FROM t',
      'SELECT * FROM fn_dblog(NULL, NULL)',
    ], /compiles text or reaches outside the server|reads a file/],
    ['a delimited name holding a character outside printable ASCII', [
      `SELECT * FROM sys.[fn_get_au${ch(0xad)}dit_file](1)`, `SELECT [a${ch(0x200b)}b] FROM t`, `SELECT "a${ch(0xfeff)}" FROM t`, `SELECT [a${ch(0x1)}] FROM t`,
      `SELECT [${ch(0xff46)}n] FROM t`,
    ], /delimited name/],
    ['a control character outside a literal, a bare CR, or one in a comment', [
      `SELECT 1 ${ch(0x1)} AS a`, `SELECT 1 ${ch(0x7f)} AS a`, `SELECT 1 ${ch(0)} AS a`, 'SELECT 1\rAS a', `SELECT 1 -- ${ch(0x1e)}\n`, `SELECT 1 /* ${ch(0x8)} */`,
      "SELECT 1 --\r'\nAS a",
    ], /control character|carriage return/],
    ['a bare $ or \\', ['SELECT $ AS a', 'SELECT 1 + $', 'SELECT \\ AS a', 'SELECT 1 + $ (SELECT 2)'], /bare \$ or \\/],
    ['NEXT VALUE in any quoting', ['SELECT NEXT [VALUE] FOR dbo.s', 'SELECT [NEXT] VALUE FOR dbo.s', 'SELECT NEXT "value" FOR dbo.s'], /NEXT VALUE FOR/],
    ['a parenthesized query after a complete term', [
      'SELECT NULL (SELECT 2)', 'SELECT CURRENT_TIMESTAMP (SELECT 2)', 'SELECT @@SPID (SELECT 2)', 'SELECT @p (SELECT 2)', 'SELECT 1 x FOR XML AUTO (SELECT 2)',
      'SELECT a FROM t ORDER BY a (SELECT 2)', 'SELECT a FROM t GROUP BY a WITH ROLLUP (SELECT 2)', 'SELECT a FROM sys.objects (SELECT 2)', 'SELECT NULL ((SELECT 2))',
      'SELECT a FROM t WHERE a = b (SELECT 2)', 'SELECT * FROM dbo.t FOR SYSTEM_TIME ALL (SELECT 2)',
    ], /only one read statement may run/],
    ['a second SELECT after ALL with no UNION', ['SELECT * FROM dbo.t FOR SYSTEM_TIME ALL SELECT name FROM sys.databases'], /second SELECT/],
  ];
  for (const [label, sqls, reason] of TABLE) {
    for (const sql of sqls) it(`refuses ${label}: ${JSON.stringify(sql)}`, () => refusedWith(sql, reason));
  }

  const ORDINARY = [
    'SELECT CAST(x AS int)::text FROM t'.replace('::text', ''),
    'SELECT geography::Point(1, 2, 4326) AS g',
    'SELECT $1.50 AS m, $IDENTITY FROM t',
    'SELECT a FROM t\r\nWHERE b = 1 -- note\r\n',
    "SELECT dbo.f(1), COUNT(*), (SELECT 1) AS s, x FROM dbo.tvf(2) AS v WHERE a IN (SELECT b FROM u) AND EXISTS (SELECT 1)",
    'SELECT a FROM t WITH (NOLOCK) CROSS APPLY OPENJSON(t.j) WITH (k int) AS o',
    "SELECT a FROM t FOR XML PATH(''), ROOT('r')",
    'SELECT a FROM t UNION ALL SELECT b FROM u',
    'SELECT a FROM t UNION ALL (SELECT b FROM u)',
    'WITH c AS (SELECT 1 AS a) SELECT a FROM c',
  ];
  for (const sql of ORDINARY) it(`accepts an ordinary read: ${JSON.stringify(sql)}`, () => accepted(sql));
});
