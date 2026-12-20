import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import {
  calledProcedures,
  checkScript,
  commitCount,
  createdProcedures,
  moduleTransactionControl,
  potentialServerTriggerEvents,
  SCRIPT_RULES,
  SERVER_TRIGGER_EVENTS,
  splitScript,
  validateServerTriggerEvents,
} from '../../../src/features/scripts/statement.mjs';


const MAX = 4096;
const split = (text) => splitScript(text, { maxBytes: MAX });
const check = (text) => checkScript(text, { maxBytes: MAX });

const batchesOf = (text) => {
  const result = split(text);
  assert.equal(result.ok, true, `expected a split: ${JSON.stringify(text)} gave ${JSON.stringify(result)}`);
  return result.batches;
};
const texts = (text) => batchesOf(text).map((batch) => batch.text);
const splitRefusal = (text, rule) => {
  const result = split(text);
  assert.equal(result.ok, false, `expected a refusal: ${JSON.stringify(text)}`);
  assert.equal(result.rule, rule, JSON.stringify(text));
  return result;
};

describe('splitScript separates batches on GO lines', () => {
  it('splits on a GO line with LF line ends (GO page: GO ends a batch; sqlcmd utility: GO on a line by itself)', () =>
    assert.deepEqual(batchesOf('SELECT 1\nGO\nSELECT 2\n'), [
      { text: 'SELECT 1\n', line: 1 },
      { text: 'SELECT 2\n', line: 3 },
    ]));
  it('splits with CRLF line ends and keeps the CRLF bytes in each batch', () =>
    assert.deepEqual(batchesOf('SELECT 1\r\nSELECT 2\r\nGO\r\nSELECT 3'), [
      { text: 'SELECT 1\r\nSELECT 2\r\n', line: 1 },
      { text: 'SELECT 3', line: 4 },
    ]));
  it('reads GO in any case (sqlcmd commands: all sqlcmd commands are case insensitive)', () => {
    for (const go of ['go', 'Go', 'gO']) assert.deepEqual(texts(`SELECT 1\n${go}\nSELECT 2`), ['SELECT 1\n', 'SELECT 2'], go);
  });
  it('reads GO with leading and trailing spaces and tabs (judgment)', () =>
    assert.deepEqual(texts('SELECT 1\n  \tGO \t \nSELECT 2'), ['SELECT 1\n', 'SELECT 2']));
  it('reads GO followed by a -- comment (GO page: the GO line can contain comments)', () =>
    assert.deepEqual(texts('SELECT 1\nGO -- next batch\nSELECT 2'), ['SELECT 1\n', 'SELECT 2']));
  it('reads GO beside /* */ comments on its line (GO page: the GO line can contain comments)', () => {
    assert.deepEqual(texts('SELECT 1\nGO /* next */\nSELECT 2'), ['SELECT 1\n', 'SELECT 2']);
    assert.deepEqual(texts('SELECT 1\n/* end */ GO\nSELECT 2'), ['SELECT 1\n', 'SELECT 2']);
  });
  it('drops batches that hold nothing but whitespace and comments (judgment)', () =>
    assert.deepEqual(batchesOf('GO\n\nGO\n-- only a note\nSELECT 1\nGO\n  \n/* c */\nGO\n'), [
      { text: '-- only a note\nSELECT 1\n', line: 4 },
    ]));
  it('returns a script with no GO line as one batch', () => assert.deepEqual(batchesOf('SELECT 1'), [{ text: 'SELECT 1', line: 1 }]));
});

describe('splitScript leaves GO alone inside literals, identifiers and comments', () => {
  const rows = [
    ['a string literal spanning lines', "SELECT 'a\nGO\nb'"],
    ['a string literal holding a doubled quote', "SELECT 'it''s\nGO\n'"],
    ['a -- comment', 'SELECT 1\n-- GO\nSELECT 2'],
    ['a nested block comment spanning lines', 'SELECT 1 /* outer /* inner */\nGO\nstill outer */\nSELECT 2'],
    ['a bracket identifier spanning lines', 'SELECT 1 AS [a\nGO\n]'],
    ['a double-quoted identifier spanning lines', 'SELECT 1 AS "a\nGO\n"'],
  ];
  for (const [label, text] of rows) it(`inside ${label}`, () => assert.deepEqual(texts(text), [text]));
  it('a bracketed [GO] alone on a line is a name, not a separator', () => assert.deepEqual(texts('SELECT 1 AS\n[GO]\n'), ['SELECT 1 AS\n[GO]\n']));
});

describe('splitScript refuses', () => {
  it('GO with a count (judgment: refused rather than repeated)', () => {
    assert.equal(splitRefusal('SELECT 1\nGO 2\n', 'go-count').line, 2);
    splitRefusal('SELECT 1\ngo 10 -- twice\n', 'go-count');
  });
  it('GO followed by a semicolon (GO page: do not use a semicolon after GO)', () => splitRefusal('SELECT 1\nGO;\n', 'go-line'));
  it('GO sharing its line with a statement (GO page: a statement cannot occupy the same line as GO)', () =>
    splitRefusal('SELECT 1\nGO SELECT 2\n', 'go-line'));
  it('a GO line whose block comment stays open past the line (judgment)', () =>
    splitRefusal('SELECT 1\nGO /* open\n*/\nSELECT 2', 'go-line'));
  it('sqlcmd commands, which start with a colon (sqlcmd commands page; refusing is judgment)', () => {
    for (const line of [':setvar zeta 1', '  :r other.sql', ':on error exit', ':connect zeta']) {
      assert.equal(splitRefusal(`SELECT 1\n${line}\nSELECT 2`, 'sqlcmd-command').line, 2, line);
    }
  });
  it('a sqlcmd scripting variable outside a literal (sqlcmd commands page: $(VARNAME); refusing is judgment)', () =>
    assert.equal(splitRefusal('SELECT 1\nGO\nSELECT * FROM $(zeta)', 'sqlcmd-variable').line, 3));
  it('an unterminated string literal, identifier or block comment, at the line it opens', () => {
    assert.equal(splitRefusal("SELECT 1\nSELECT 'open\n", 'script-unterminated').line, 2);
    splitRefusal('SELECT [open', 'script-unterminated');
    splitRefusal('SELECT "open', 'script-unterminated');
    splitRefusal('SELECT 1 /* outer /* inner */ still open', 'script-unterminated');
  });
  it('a leading byte order mark', () => splitRefusal('\ufeffSELECT 1', 'script-bom'));
  it('a Unicode bidirectional control character in a comment or a string literal (CVE-2021-42574)', () => {
    for (const control of ['\u202e', '\u2066', '\u200f', '\u061c']) {
      splitRefusal(`SELECT 1; -- ${control} note\nDELETE FROM dbo.t`, 'script-bidi-control');
      splitRefusal(`SELECT N'${control}x'`, 'script-bidi-control');
    }
  });
  it('text with a lone surrogate, which has no UTF-8 form', () => splitRefusal("SELECT N'\ud800'", 'script-not-utf8'));
  it('an empty script or one holding only whitespace and comments (judgment)', () => {
    for (const text of ['', '  \n', '-- note\n/* c */\nGO\n']) splitRefusal(text, 'script-empty');
  });
});

describe('whole-script refusals', () => {
  it('carry batch 0', () => {
    for (const [text, maxBytes] of [
      ['\ufeffSELECT 1', MAX],
      ["SELECT N'\ud800'", MAX],
      ['SELECT 1', 2],
      ['-- note\n', MAX],
    ]) {
      assert.equal(splitScript(text, { maxBytes }).batch, 0, JSON.stringify(text));
      assert.equal(checkScript(text, { maxBytes }).batch, 0, JSON.stringify(text));
    }
  });
});

describe('splitScript accepts', () => {
  it('a colon or $( inside a literal or comment', () =>
    assert.deepEqual(texts("SELECT ':setvar', '$(zeta)'\n-- :r x $(y)\n"), ["SELECT ':setvar', '$(zeta)'\n-- :r x $(y)\n"]));
  it('a line starting with a colon inside a block comment or string literal', () => {
    for (const text of ['SELECT 1 /*\n:setvar zeta 1\n*/', "SELECT '\n:r zeta.sql\n'"]) assert.deepEqual(texts(text), [text]);
  });
  it('names no identifier or literal from the script in a refusal reason', () => {
    for (const text of ['SELECT 1\n:setvar zeta 1', 'SELECT $(zeta)', "SELECT 'zeta", 'SELECT 1\nGO zeta']) {
      assert.doesNotMatch(split(text).reason, /zeta/i, text);
    }
  });
});

describe('splitScript size cap counts UTF-8 bytes', () => {
  const text = "SELECT N'é'";
  it('accepts a script of exactly maxBytes bytes, a two-byte character counted as two', () =>
    assert.equal(splitScript(text, { maxBytes: 12 }).ok, true));
  it('refuses a script one byte over maxBytes', () => assert.equal(splitScript(text, { maxBytes: 11 }).rule, 'script-too-large'));
  it('throws a TypeError when maxBytes is missing or not a positive integer', () => {
    for (const maxBytes of [undefined, 0, -1, 1.5, '4096']) {
      assert.throws(() => splitScript('SELECT 1', { maxBytes }), TypeError, String(maxBytes));
      assert.throws(() => checkScript('SELECT 1', { maxBytes }), TypeError, String(maxBytes));
    }
    assert.throws(() => splitScript('SELECT 1'), TypeError);
  });
});

const refuseRows = [
  ['four-part-name', 'a four-part name', 'SELECT * FROM zeta_srv.zeta_db.dbo.zeta_t'],
  ['four-part-name', 'a four-part name with an empty part', 'SELECT * FROM zeta_srv..dbo.zeta_t'],
  ['four-part-name', 'a four-part name of delimited parts', 'SELECT * FROM [zeta_srv].[zeta_db].[dbo].[zeta_t]'],
  ['remote-rowset', 'OPENQUERY', "SELECT * FROM OPENQUERY(zeta_srv, 'SELECT zeta')"],
  ['remote-rowset', 'OPENROWSET', "SELECT * FROM OPENROWSET('zeta', 'zeta_conn', 'SELECT 1')"],
  ['remote-rowset', 'OPENDATASOURCE', "SELECT * FROM OPENDATASOURCE('zeta', 'zeta_conn').zeta_db.dbo.zeta_t"],
  ['external-rest', 'the external REST procedure', "EXEC sp_invoke_external_rest_endpoint @url = N'https://zeta.example.com'"],
  [
    'external-rest',
    'the external REST procedure with a schema and a return code',
    "DECLARE @zeta int; EXEC @zeta = sys.sp_invoke_external_rest_endpoint @url = N'https://zeta.example.com'",
  ],
  ['system-procedure', 'EXEC of an sp_ procedure', 'EXEC sp_zeta'],
  ['system-procedure', 'EXECUTE of an xp_ procedure', "EXECUTE xp_zeta 'zeta_arg'"],
  ['system-procedure', 'EXEC of a three-part xp_ name', 'EXEC zeta_db.dbo.xp_zeta'],
  ['system-procedure', 'EXEC of a delimited upper-case SP_ name', 'EXEC [SP_ZETA]'],
  ['system-procedure', 'EXEC with a return code of a sys-schema procedure', 'DECLARE @zeta_rc int; EXEC @zeta_rc = sys.zeta_proc'],
  ['system-procedure', 'EXEC of a procedure named by a variable (judgment)', "DECLARE @zeta sysname = N'xp_zeta'; EXEC @zeta"],
  ['system-procedure', 'EXEC with a return code of a variable (judgment)', 'DECLARE @zeta_rc int; EXEC @zeta_rc = @zeta_name'],
  ['system-procedure', 'an sp_ procedure as the first statement without EXEC (GO page)', "sp_zeta 'zeta_arg'"],
  ['system-procedure', 'a sys-schema procedure as the first statement without EXEC (GO page)', 'sys.zeta_proc'],
  ['cross-database-call', 'EXEC of a procedure named with a database part', 'EXEC zeta_db.dbo.zeta_proc'],
  ['cross-database-call', 'EXEC of a procedure named with a database part and an empty schema part', 'EXEC zeta_db..zeta_proc'],
  ['cross-database-call', 'EXEC with a return code of a procedure named with a database part', 'DECLARE @zeta_rc int; EXEC @zeta_rc = zeta_db.dbo.zeta_proc'],
  ['cross-database-call', 'EXECUTE of delimited database, schema and procedure parts', 'EXECUTE [zeta_db].[dbo].[zeta_proc]'],
  ['cross-database-call', 'a procedure named with a database part as the first statement without EXEC', 'zeta_db.dbo.zeta_proc 1'],
  ['cross-database-call', 'a call with a database part inside a procedure the script creates', 'CREATE PROCEDURE dbo.zeta_p AS EXEC zeta_db.dbo.zeta_proc'],
  ['cross-database-write', 'an INSERT into a table named with a database part', 'INSERT INTO zeta_db.dbo.zeta_t VALUES (1)'],
  ['cross-database-write', 'an INSERT without INTO, in lower case', 'insert zeta_db.dbo.zeta_t values (1)'],
  ['cross-database-write', 'an UPDATE of a table named with a database part', 'UPDATE zeta_db.dbo.zeta_t SET a = 1'],
  ['cross-database-write', 'an UPDATE TOP of delimited database, schema and table parts', 'UPDATE TOP (5) [zeta_db].[dbo].[zeta_t] SET a = 1'],
  ['cross-database-write', 'a DELETE FROM a table named with an empty schema part', 'DELETE FROM zeta_db..zeta_t WHERE a = 1'],
  ['cross-database-write', 'a DELETE TOP without FROM', 'DELETE TOP (5) zeta_db.dbo.zeta_t'],
  [
    'cross-database-write',
    'a MERGE into a table named with a database part',
    'MERGE INTO zeta_db.dbo.zeta_t AS t USING dbo.zeta_s AS s ON t.id = s.id WHEN MATCHED THEN DELETE;',
  ],
  ['cross-database-write', 'SELECT INTO a table named with a database part', 'SELECT a INTO zeta_db.dbo.zeta_t FROM dbo.zeta_s'],
  ['cross-database-write', 'TRUNCATE TABLE of a table named with a database part', 'TRUNCATE TABLE zeta_db.dbo.zeta_t'],
  ['cross-database-write', 'OUTPUT INTO a table named with a database part', 'DELETE FROM dbo.zeta_t OUTPUT deleted.a INTO zeta_db.dbo.zeta_log (a)'],
  ['cross-database-write', 'BULK INSERT into a table named with a database part', "BULK INSERT zeta_db.dbo.zeta_t FROM 'zeta.csv'"],
  ['cross-database-write', 'a synonym for a table named with a database part', 'CREATE SYNONYM dbo.zeta FOR zeta_db.dbo.zeta_t'],
  ['cross-database-write', 'a synonym for a table named with an empty schema part', 'CREATE SYNONYM zeta FOR zeta_db..zeta_t'],
  ['cross-database-write', 'an UPDATE through an alias of a table named with a database part', 'UPDATE t SET a = 1 FROM zeta_db.dbo.zeta_t AS t'],
  ['cross-database-write', 'a DELETE through an alias of a table named with a database part', 'DELETE t FROM zeta_db.dbo.zeta_t t WHERE t.a = 1'],
  [
    'cross-database-write',
    'an UPDATE through a common table expression over a table named with a database part',
    'WITH zeta_c AS (SELECT a FROM zeta_db.dbo.zeta_t) UPDATE zeta_c SET a = 1',
  ],
  ['cross-database-write', 'a write with a database part inside a procedure the script creates', 'CREATE PROCEDURE dbo.zeta_p AS INSERT INTO zeta_db.dbo.zeta_t VALUES (1)'],
  [
    'cross-database-write',
    'a write with a database part inside a trigger the script creates',
    'CREATE TRIGGER dbo.zeta_tr ON dbo.zeta_t AFTER UPDATE AS UPDATE zeta_db.dbo.zeta_x SET a = 1',
  ],
  ['cross-database-write', 'CREATE TABLE named with a database part', 'CREATE TABLE zeta_db.dbo.zeta_t (a int);'],
  ['cross-database-write', 'ALTER TABLE named with a database part', 'ALTER TABLE zeta_db.dbo.zeta_t ADD b int'],
  ['cross-database-write', 'DROP TABLE IF EXISTS with a database part later in its list', 'DROP TABLE IF EXISTS dbo.zeta_a, zeta_db.dbo.zeta_t'],
  ['cross-database-write', 'CREATE UNIQUE CLUSTERED INDEX on a table named with a database part', 'CREATE UNIQUE CLUSTERED INDEX zeta_ix ON zeta_db.dbo.zeta_t (a)'],
  ['cross-database-write', 'ALTER INDEX ALL on a table named with a database part', 'ALTER INDEX ALL ON zeta_db.dbo.zeta_t REBUILD'],
  ['cross-database-write', 'DROP INDEX IF EXISTS on a table named with a database part', 'DROP INDEX IF EXISTS zeta_ix ON zeta_db.dbo.zeta_t'],
  ['cross-database-write', 'DROP INDEX with a database part on the second item of its list', 'DROP INDEX zeta_a ON dbo.zeta_l, zeta_b ON zeta_db.dbo.zeta_t'],
  [
    'cross-database-write',
    'DROP INDEX with a database part after a WITH option group in its list',
    'DROP INDEX zeta_a ON dbo.zeta_l WITH (ONLINE = ON), zeta_b ON zeta_db.dbo.zeta_t',
  ],
  ['cross-database-write', 'CREATE FULLTEXT INDEX on a table named with a database part', 'CREATE FULLTEXT INDEX ON zeta_db.dbo.zeta_t (a) KEY INDEX zeta_pk'],
  ['cross-database-write', 'ALTER FULLTEXT INDEX on a table named with a database part', 'ALTER FULLTEXT INDEX ON zeta_db.dbo.zeta_t ENABLE'],
  [
    'cross-database-write',
    'an UPDATE through an alias listed after a CASE in a JOIN condition',
    'UPDATE zeta_x SET c = 1 FROM dbo.zeta_a JOIN dbo.zeta_b ON CASE WHEN zeta_a.id = zeta_b.id THEN 1 ELSE 0 END = 1, zeta_db.dbo.zeta_t AS zeta_x;',
  ],
  [
    'cross-database-write',
    'a DELETE through an alias listed after a CASE in a JOIN condition',
    'DELETE zeta_x FROM dbo.zeta_a JOIN dbo.zeta_b ON CASE WHEN zeta_a.id = zeta_b.id THEN 1 ELSE 0 END = 1, zeta_db.dbo.zeta_t AS zeta_x;',
  ],
  [
    'cross-database-write',
    'an UPDATE through an alias listed after a MERGE join hint',
    'UPDATE zeta_x SET c = 1 FROM dbo.zeta_a INNER MERGE JOIN dbo.zeta_b ON zeta_a.id = zeta_b.id, zeta_db.dbo.zeta_t AS zeta_x;',
  ],
  [
    'cross-database-write',
    'an UPDATE through a common table expression listing a table after a MERGE join hint',
    'WITH zeta_c AS (SELECT zeta_x.* FROM dbo.zeta_a INNER MERGE JOIN dbo.zeta_b ON zeta_a.id = zeta_b.id, zeta_db.dbo.zeta_t AS zeta_x) UPDATE zeta_c SET c = 1;',
  ],
  [
    'cross-database-write',
    'a view listing a table with a database part after a MERGE join hint',
    'CREATE VIEW dbo.zeta_v AS SELECT zeta_x.* FROM dbo.zeta_a INNER MERGE JOIN dbo.zeta_b ON zeta_a.id = zeta_b.id, zeta_db.dbo.zeta_t AS zeta_x',
  ],
  ['cross-database-write', 'CREATE STATISTICS on a table named with a database part', 'CREATE STATISTICS zeta_s ON zeta_db.dbo.zeta_t (a)'],
  ['cross-database-write', 'UPDATE STATISTICS of a table named with a database part', 'UPDATE STATISTICS zeta_db.dbo.zeta_t'],
  ['cross-database-write', 'DISABLE TRIGGER of two triggers on a table named with a database part', 'DISABLE TRIGGER zeta_a, zeta_b ON zeta_db.dbo.zeta_t'],
  ['cross-database-write', 'a DELETE through the exposed name of an unaliased table named with a database part', 'DELETE zeta_t FROM zeta_db.dbo.zeta_t;'],
  ['cross-database-write', 'an UPDATE through the exposed name before WHERE', 'UPDATE zeta_t SET a = 1 FROM zeta_db.dbo.zeta_t WHERE a = 2'],
  ['cross-database-write', 'a two-part target matching the last two parts of a name with a database part', 'UPDATE dbo.zeta_t SET a = 1 FROM zeta_db.dbo.zeta_t WHERE a = 2'],
  ['cross-database-write', 'a two-part target matching a name with an empty schema part','UPDATE dbo.zeta_t SET a = 1 FROM zeta_db..zeta_t WHERE a = 2'],
  ['cross-database-write', 'a view the script creates over a table named with a database part', 'CREATE VIEW dbo.zeta_v AS SELECT a FROM zeta_db.dbo.zeta_t\nGO\nUPDATE dbo.zeta_v SET a = 1'],
  [
    'cross-database-write',
    'a view calling a method on a column in an APPLY entry, read like a function of another database (judgment: fail closed)',
    "CREATE VIEW dbo.zeta_v AS SELECT d.id, n.c.value('@k', 'int') AS k FROM dbo.zeta_t d CROSS APPLY d.zeta_col.nodes('/r') AS n(c)",
  ],
  ['cross-database-write', 'CREATE OR ALTER VIEW over a table named with a database part','CREATE OR ALTER VIEW dbo.zeta_v AS SELECT a FROM zeta_db..zeta_t'],
  [
    'cross-database-write',
    'an inline table-valued function over a table named with a database part',
    'CREATE FUNCTION dbo.zeta_f () RETURNS TABLE AS RETURN SELECT a FROM zeta_db.dbo.zeta_t',
  ],
  [
    'cross-database-write',
    'a view inside CREATE SCHEMA over a table named with a database part, written in a later batch',
    'CREATE SCHEMA zeta_s CREATE VIEW zeta_v AS SELECT a FROM zeta_db.dbo.zeta_t\nGO\nINSERT INTO zeta_s.zeta_v (a) VALUES (1)',
  ],
  [
    'cross-database-write',
    'a view after AUTHORIZATION and a table inside CREATE SCHEMA',
    'CREATE SCHEMA zeta_s AUTHORIZATION dbo CREATE TABLE zeta_x (a int) CREATE VIEW zeta_v AS SELECT a FROM zeta_db..zeta_t',
  ],
  ['cross-database-write', 'an UPDATE through an alias of a three-part table-valued function call', 'UPDATE x SET a = 1 FROM zeta_db.dbo.zeta_f(1) AS x'],
  ['cross-database-write', 'a DELETE through an alias of a three-part function in CROSS APPLY', 'DELETE x FROM dbo.zeta_l AS l CROSS APPLY zeta_db.dbo.zeta_f(l.id) x'],
  [
    'cross-database-write',
    'an alias of a three-part function whose arguments draw a sequence value',
    'UPDATE x SET a = 1 FROM zeta_db.dbo.zeta_f(NEXT VALUE FOR dbo.zeta_q) AS x',
  ],
  ['cross-database-write', 'an alias after an old-style table hint (judgment: fail closed)', 'UPDATE x SET a = 1 FROM zeta_db.dbo.zeta_t (NOLOCK) x'],
  ['cross-database-write', 'an alias after a WITH table hint (judgment: fail closed)', 'UPDATE x SET a = 1 FROM zeta_db.dbo.zeta_t WITH (NOLOCK) AS x'],
  ['cross-database-write', 'an alias after FOR SYSTEM_TIME AS OF', 'UPDATE x SET a = 1 FROM zeta_db.dbo.zeta_t FOR SYSTEM_TIME AS OF @zeta_d AS x'],
  [
    'cross-database-write',
    'an alias after FOR SYSTEM_TIME AS OF a function call, without AS',
    'UPDATE zeta_x SET a = 1 FROM zeta_db.dbo.zeta_t FOR SYSTEM_TIME AS OF DATEADD(day, -1, @zeta_d) zeta_x',
  ],
  ['cross-database-write', 'an alias after FOR SYSTEM_TIME CONTAINED IN', 'UPDATE zeta_x SET a = 1 FROM zeta_db.dbo.zeta_t FOR SYSTEM_TIME CONTAINED IN (@zeta_a, @zeta_b) AS zeta_x'],
  ['cross-database-write', 'an alias after FOR SYSTEM_TIME BETWEEN', "DELETE zeta_x FROM zeta_db.dbo.zeta_t FOR SYSTEM_TIME BETWEEN '2020' AND '2021' AS zeta_x"],
  [
    'cross-database-write',
    'an UPDATE target after a FOR SYSTEM_TIME clause it cannot read past (judgment: every target of that scope counts)',
    'UPDATE zeta_x SET a = 1 FROM zeta_db.dbo.zeta_t FOR SYSTEM_TIME AS OF NEXT VALUE FOR dbo.zeta_q AS zeta_x',
  ],
  ['cross-database-write', 'an UPDATE through a derived table over a name with a database part', 'UPDATE zeta_x SET a = 1 FROM (SELECT a FROM zeta_db.dbo.zeta_t) AS zeta_x'],
  ['cross-database-write', 'a DELETE through a TOP derived table with no AS', 'DELETE zeta_x FROM (SELECT TOP (10) a FROM zeta_db.dbo.zeta_t ORDER BY a) zeta_x'],
  ['cross-database-write', 'a DELETE FROM through a derived table', 'DELETE FROM zeta_x FROM (SELECT TOP (5) a FROM zeta_db..zeta_t ORDER BY a) zeta_x'],
  ['cross-database-write', 'a derived table nested in a derived table', 'UPDATE zeta_x SET a = 1 FROM (SELECT * FROM (SELECT a FROM zeta_db.dbo.zeta_t) AS zeta_i) AS zeta_x'],
  ['cross-database-write', 'a derived table with a column list', 'UPDATE zeta_x SET a = 1 FROM (SELECT a FROM zeta_db.dbo.zeta_t WITH (NOLOCK)) AS zeta_x (a)'],
  ['cross-database-write', 'a derived table in doubled parentheses', 'UPDATE zeta_x SET a = 1 FROM ((SELECT a FROM zeta_db.dbo.zeta_t)) AS zeta_x'],
  ['cross-database-write', 'a derived table holding UNION ALL', 'UPDATE zeta_x SET a = 1 FROM (SELECT a FROM dbo.zeta_l UNION ALL SELECT a FROM zeta_db.dbo.zeta_t) AS zeta_x'],
  [
    'cross-database-write',
    'a derived table in a JOIN',
    'UPDATE zeta_x SET a = 1 FROM dbo.zeta_l JOIN (SELECT id, a FROM zeta_db.dbo.zeta_t) AS zeta_x ON zeta_x.id = zeta_l.id',
  ],
  [
    'cross-database-write',
    'a derived table in CROSS APPLY',
    'UPDATE zeta_x SET a = 1 FROM dbo.zeta_l CROSS APPLY (SELECT a FROM zeta_db.dbo.zeta_t WHERE zeta_t.id = zeta_l.id) AS zeta_x',
  ],
  ['cross-database-write', 'a derived table in a procedure body', 'CREATE PROCEDURE dbo.zeta_p AS UPDATE zeta_d SET a = 1 FROM (SELECT a FROM [zeta_db].[dbo].[zeta_t]) [zeta_d]'],
  [
    'cross-database-write',
    'an UPDATE through a common table expression over another one',
    'WITH zeta_a AS (SELECT a FROM zeta_db.dbo.zeta_t), zeta_b AS (SELECT a FROM zeta_a) UPDATE zeta_b SET a = 1',
  ],
  [
    'cross-database-write',
    'an INSERT into a common table expression over another one',
    'WITH zeta_a (a) AS (SELECT a FROM zeta_db.dbo.zeta_t), zeta_b (a) AS (SELECT a FROM zeta_a) INSERT INTO zeta_b (a) VALUES (1)',
  ],
  [
    'cross-database-write',
    'a MERGE into a common table expression over another one',
    'WITH zeta_a AS (SELECT a FROM zeta_db.dbo.zeta_t), zeta_b AS (SELECT a FROM zeta_a) MERGE zeta_b AS g USING dbo.zeta_s ON g.a = zeta_s.a WHEN MATCHED THEN DELETE;',
  ],
  [
    'cross-database-write',
    'a DELETE through a chain of three common table expressions',
    'WITH zeta_a AS (SELECT a FROM zeta_db.dbo.zeta_t), zeta_b AS (SELECT a FROM zeta_a), zeta_c AS (SELECT a FROM zeta_b) DELETE FROM zeta_c',
  ],
  ['cross-database-write', 'an UPDATE through an alias of a common table expression', 'WITH zeta_c AS (SELECT a FROM zeta_db.dbo.zeta_t) UPDATE zeta_x SET a = 1 FROM zeta_c AS zeta_x'],
  [
    'cross-database-write',
    'a DELETE through an alias of a common table expression in a JOIN',
    'WITH zeta_c AS (SELECT id, a FROM zeta_db.dbo.zeta_t) DELETE zeta_x FROM dbo.zeta_l JOIN zeta_c zeta_x ON zeta_x.id = zeta_l.id',
  ],
  [
    'cross-database-write',
    'an UPDATE through a derived table over a common table expression',
    'WITH zeta_c AS (SELECT a FROM zeta_db.dbo.zeta_t) UPDATE zeta_d SET a = 1 FROM (SELECT a FROM zeta_c) zeta_d',
  ],
  ['cross-database-write', 'a parenthesized join holding the alias', 'UPDATE zeta_x SET a = 1 FROM dbo.zeta_l JOIN (zeta_db.dbo.zeta_t zeta_x JOIN dbo.zeta_m ON zeta_m.id = zeta_x.id) ON zeta_l.id = zeta_x.id'],
  [
    'cross-database-write',
    'a parenthesized join that opens with a derived table and holds the alias',
    'UPDATE zeta_x SET a = 1 FROM dbo.zeta_l JOIN ((SELECT id FROM dbo.zeta_m) zeta_d JOIN zeta_db.dbo.zeta_t zeta_x ON zeta_x.id = zeta_d.id) ON zeta_l.id = zeta_x.id',
  ],
  [
    'cross-database-write',
    'an alias after a comma that follows a JOIN condition',
    'UPDATE zeta_x SET a = 1 FROM dbo.zeta_l JOIN dbo.zeta_m ON zeta_m.id = zeta_l.id, zeta_db.dbo.zeta_t zeta_x',
  ],
  ['cross-database-write', 'an exposed name before TABLESAMPLE', 'UPDATE zeta_t SET a = 1 FROM zeta_db.dbo.zeta_t TABLESAMPLE (10 PERCENT)'],
  ['cross-database-write', 'a composable DELETE through an alias inside an INSERT', 'INSERT INTO dbo.zeta_l (a) SELECT a FROM (DELETE zeta_x OUTPUT deleted.a FROM zeta_db.dbo.zeta_t zeta_x) AS zeta_d'],
  ['cross-database-write', 'an alias of a derived table after SET ANSI_NULLS ON, with no semicolon', 'SET ANSI_NULLS ON\nDELETE no FROM (SELECT a FROM zeta_db.dbo.zeta_t) no'],
  ['cross-database-write', 'an alias in a comma-separated FROM list','UPDATE zeta_x SET a = 1 FROM dbo.zeta_l, zeta_db.dbo.zeta_t zeta_x'],
  ['cross-database-write', 'an alias before a WITH table hint', 'UPDATE zeta_x SET a = 1 FROM zeta_db.dbo.zeta_t AS zeta_x WITH (NOLOCK)'],
  ['cross-database-write', 'a delimited alias spelled like a reserved word', 'UPDATE [ON] SET a = 1 FROM zeta_db.dbo.zeta_t AS [ON]'],
  ['cross-database-write', 'an alias spelled NEXT, which is not reserved', 'UPDATE next SET a = 1 FROM zeta_db.dbo.zeta_t next'],
  ['cross-database-write', 'an exposed name after a CASE expression in SET', 'UPDATE zeta_t SET a = CASE WHEN a > 1 THEN 2 ELSE 3 END FROM zeta_db.dbo.zeta_t'],
  ['cross-database-write', 'an exposed name with a variable assignment in SET', 'UPDATE zeta_t SET @zeta_v = a = 1 FROM zeta_db.dbo.zeta_t'],
  [
    'cross-database-write',
    'an exposed name followed by a statement word that is not reserved, with no semicolon (judgment: alias and exposed name both count)',
    'UPDATE zeta_t SET a = 1 FROM zeta_db.dbo.zeta_t\nSEND ON CONVERSATION @zeta_h',
  ],
  ['cross-database-write', 'an alias write followed by a SELECT with no semicolon', 'UPDATE zeta_x SET a = 1 FROM dbo.zeta_l l JOIN zeta_db.dbo.zeta_t zeta_x ON zeta_x.id = l.id\nSELECT 1'],
  ['cross-database-write', 'a delimited UPDATE target with a trailing space, matching an alias', 'UPDATE [zeta_x ] SET a = 1 FROM zeta_db.dbo.zeta_t AS zeta_x'],
  ['cross-database-write', 'a quoted DELETE target with a trailing space, matching an alias', 'DELETE "zeta_x " FROM zeta_db.dbo.zeta_t AS zeta_x'],
  ['cross-database-write', 'a delimited alias with a trailing space', 'UPDATE zeta_x SET a = 1 FROM zeta_db.dbo.zeta_t AS [zeta_x ];'],
  ['cross-database-write', 'a delimited target with a trailing space, matching an exposed name', 'UPDATE dbo.[zeta_t ] SET a = 1 FROM zeta_db.dbo.zeta_t'],
  ['cross-database-write', 'a delimited source part with a trailing space', 'UPDATE zeta_t SET a = 1 FROM zeta_db.dbo.[zeta_t ]'],
  [
    'cross-database-write',
    'an INSERT into a common table expression named with a trailing space',
    'WITH zeta_c AS (SELECT a FROM zeta_db.dbo.zeta_t) INSERT INTO [zeta_c ] (a) VALUES (1)',
  ],
  ['cross-database-write', 'a common table expression defined with a trailing space', 'WITH [zeta_c ] AS (SELECT a FROM zeta_db.dbo.zeta_t) UPDATE zeta_c SET a = 1;'],
  ['cross-database-write', 'a DELETE TOP whose subquery reads a column named next', 'DELETE TOP ((SELECT next FROM dbo.zeta_cfg)) FROM zeta_db.dbo.zeta_t;'],
  ['cross-database-write', 'an UPDATE TOP whose subquery reads next', 'UPDATE TOP ((SELECT MAX(next) FROM dbo.zeta_cfg)) zeta_db.dbo.zeta_t SET a = 1;'],
  [
    'cross-database-write',
    'a MERGE TOP whose subquery reads next',
    'MERGE TOP ((SELECT next FROM dbo.zeta_cfg)) zeta_db.dbo.zeta_t AS g USING dbo.zeta_s AS s ON g.id = s.id WHEN MATCHED THEN DELETE;',
  ],
  ['cross-database-write', 'an UPDATE TOP with next through an alias', 'UPDATE TOP ((SELECT next FROM dbo.zeta_cfg)) zeta_x SET a = 1 FROM zeta_db.dbo.zeta_t AS zeta_x;'],
  ['cross-database-write', 'a sequence value drawn from another database', 'SELECT NEXT VALUE FOR zeta_db.dbo.zeta_q'],
  ['cross-database-write', 'a sequence value from another database in an INSERT', 'INSERT INTO dbo.zeta_t (a) VALUES (NEXT VALUE FOR zeta_db.dbo.zeta_q)'],
  ['cross-database-write', 'a sequence value from another database with an empty schema part', 'SELECT NEXT VALUE FOR [zeta_db]..[zeta_q] AS n'],
  ['cross-database-write', 'DROP SEQUENCE named with a database part', 'DROP SEQUENCE zeta_db.dbo.zeta_q'],
  ['cross-database-write', 'DROP SEQUENCE IF EXISTS with a database part later in its list', 'DROP SEQUENCE IF EXISTS dbo.zeta_a, zeta_db.dbo.zeta_q'],
  ['cross-database-write', 'CREATE QUEUE named with a database part', 'create /*x*/ queue [zeta_db] . [dbo] . [zeta_q] WITH STATUS = OFF'],
  ['cross-database-write', 'ALTER QUEUE named with a database part', 'ALTER QUEUE zeta_db.dbo.zeta_q WITH STATUS = OFF;'],
  ['cross-database-write', 'DROP QUEUE named with a database part', 'DROP QUEUE zeta_db.dbo.zeta_q;'],
  ['cross-database-write', 'DROP EXTERNAL TABLE named with a database part', 'DROP EXTERNAL TABLE zeta_db.dbo.zeta_t'],
  ['cross-database-write', 'DROP EXTERNAL TABLE with a database part later in its list', 'drop /*x*/ external\ttable dbo.zeta_a, [zeta_db] . [dbo] . "zeta_t"'],
  ['cross-database-write', 'DROP FULLTEXT INDEX on a table named with a database part', 'DROP FULLTEXT INDEX ON zeta_db.dbo.zeta_t;'],
  ['cross-database-write', 'DBCC CHECKIDENT of a string naming another database', "DBCC CHECKIDENT ('zeta_db.dbo.zeta_t', RESEED, 0)"],
  ['cross-database-write', 'DBCC CHECKIDENT of a delimited name holding a database part', 'DBCC CHECKIDENT ([zeta_db.dbo.zeta_t], RESEED, 0)'],
  ['cross-database-write', 'DBCC CHECKIDENT with no option of a Unicode string with an empty schema part', "DBCC CHECKIDENT (N'zeta_db..zeta_t')"],
  ['cross-database-write', 'RECEIVE from a queue in another database', 'RECEIVE TOP (1) * FROM zeta_db.dbo.zeta_q;'],
  ['cross-database-write', 'WAITFOR RECEIVE from a queue in another database', 'WAITFOR (RECEIVE TOP (1) * FROM zeta_db.dbo.zeta_q), TIMEOUT 1000;'],
  ['cross-database-write', 'RECEIVE INTO a table variable from a queue in another database', 'DECLARE @zeta_m TABLE (b varbinary(max));\nRECEIVE message_body FROM zeta_db.dbo.zeta_q INTO @zeta_m;'],
  ['cross-database-write', 'an UPDATE through an alias after a MERGE join hint', 'UPDATE x SET a = 1 FROM dbo.zeta_l AS l INNER MERGE JOIN zeta_db.dbo.zeta_t AS x ON l.a = x.a'],
  ['cross-database-write', 'a DELETE through an alias after a bare MERGE join hint', 'DELETE x FROM dbo.zeta_l AS l MERGE JOIN zeta_db.dbo.zeta_t AS x ON l.a = x.a'],
  ['cross-database-write', 'an alias in a statement after another with no semicolon', 'INSERT INTO dbo.zeta_l (a) VALUES (1)\nUPDATE x SET a = 1 FROM zeta_db.dbo.zeta_t AS x'],
  [
    'cross-database-write',
    'an alias in an UPDATE under IF after another statement with no semicolon',
    'DELETE FROM dbo.zeta_l WHERE a = 0\nIF 1 = 1 UPDATE x SET a = 1 FROM zeta_db.dbo.zeta_t AS x',
  ],
  [
    'cross-database-write',
    'a MERGE into a common table expression over a table named with a database part',
    'WITH zeta_c AS (SELECT a FROM zeta_db.dbo.zeta_t) MERGE INTO zeta_c AS t USING dbo.zeta_s AS s ON t.a = s.a ' +
      'WHEN MATCHED THEN UPDATE SET a = s.a WHEN NOT MATCHED THEN INSERT (a) VALUES (s.a);',
  ],
  [
    'cross-database-write',
    'a common table expression that opens a procedure body, then an UPDATE through it',
    'CREATE PROCEDURE dbo.zeta_p AS WITH zeta_c AS (SELECT a FROM zeta_db.dbo.zeta_t) UPDATE zeta_c SET a = 1',
  ],
  [
    'cross-database-write',
    'a second common table expression whose body draws a sequence value, then a DELETE through it',
    'WITH zeta_a AS (SELECT 1 AS a), zeta_c AS (SELECT a, NEXT VALUE FOR dbo.zeta_q AS n FROM zeta_db.dbo.zeta_t) DELETE FROM zeta_c',
  ],
  [
    'cross-database-write',
    'an alias in a trigger body after its INSERT, UPDATE event list',
    'CREATE TRIGGER dbo.zeta_tr ON dbo.zeta_l AFTER INSERT, UPDATE AS UPDATE x SET a = 1 FROM zeta_db.dbo.zeta_t AS x',
  ],
  ['not-in-transaction', 'ALTER DATABASE', 'ALTER DATABASE zeta_db SET RECOVERY FULL'],
  ['not-in-transaction', 'CREATE DATABASE', 'CREATE DATABASE zeta_db'],
  ['not-in-transaction', 'DROP DATABASE', 'DROP DATABASE zeta_db'],
  ['not-in-transaction', 'BACKUP', "BACKUP DATABASE zeta_db TO DISK = 'zeta.bak'"],
  ['not-in-transaction', 'RESTORE', "RESTORE DATABASE zeta_db FROM DISK = 'zeta.bak'"],
  ['not-in-transaction', 'RECONFIGURE', 'RECONFIGURE'],
  ['use-database', 'USE (parity)', 'USE zeta_db'],
  ['dynamic-sql', 'EXEC of a string (parity)', "EXEC ('SELECT zeta')"],
  ['dynamic-sql', 'EXECUTE of a variable in parentheses (parity)', 'DECLARE @zeta nvarchar(100); EXECUTE (@zeta)'],
  ['while-goto', 'WHILE (parity)', 'WHILE 1 = 0 BEGIN SELECT zeta END'],
  ['while-goto', 'GOTO (parity)', 'GOTO zeta_label'],
  ['script-unreadable', 'a delimited name spanning lines, which the strict lexer refuses', 'SELECT 1 AS [zeta\nname]'],
  ['script-unreadable', 'a non-ASCII character outside a literal, which the strict lexer refuses', 'SELECT zeta_é'],
  ['system-procedure', 'a synonym for an extended procedure', 'CREATE SYNONYM dbo.zeta FOR master.sys.xp_zeta'],
  ['system-procedure', 'a synonym for a sys-schema procedure', 'CREATE SYNONYM zeta FOR sys.zeta_proc'],
  ['system-procedure', 'an sp_ procedure as the first statement after leading semicolons', ";; sp_zeta 'zeta_arg'"],
  ['statement-after-transaction-end', 'ROLLBACK followed by a write, which would run outside the transaction', 'ROLLBACK; DELETE FROM dbo.zeta_t'],
  ['statement-after-transaction-end', 'an INSERT after a matched COMMIT', 'BEGIN TRAN; COMMIT; INSERT INTO dbo.zeta_t VALUES (1)'],
  ['statement-after-transaction-end', 'a SET after ROLLBACK', 'ROLLBACK TRAN; SET XACT_ABORT OFF'],
  ['statement-after-transaction-end', 'a read from a table after COMMIT', 'BEGIN TRAN; COMMIT TRAN; SELECT a FROM dbo.zeta_t'],
  ['statement-after-transaction-end', 'DBCC after ROLLBACK', 'ROLLBACK; DBCC CHECKIDENT (zeta_t)'],
  ['statement-after-transaction-end', 'a Service Broker SEND after ROLLBACK at the top level', "ROLLBACK; SEND ON CONVERSATION @zeta_h MESSAGE TYPE [zeta_type] (N'zeta')"],
  [
    'statement-after-transaction-end',
    'a Service Broker SEND after ROLLBACK nested inside IF ... BEGIN ... END',
    "IF 1 = 1 BEGIN ROLLBACK; SEND ON CONVERSATION @zeta_h (N'zeta') END",
  ],
  ['statement-after-transaction-end', 'END CONVERSATION after ROLLBACK (END is structural only bare or before TRY or CATCH)', 'ROLLBACK; END CONVERSATION @zeta_h'],
  ['statement-after-transaction-end', 'BEGIN DIALOG after ROLLBACK', "ROLLBACK; BEGIN DIALOG @zeta_h FROM SERVICE zeta_s TO SERVICE 'zeta_t'"],
  ['statement-after-transaction-end', 'BEGIN TRAN after ROLLBACK', 'ROLLBACK; BEGIN TRAN; UPDATE dbo.zeta_t SET a = 1'],
  ['statement-after-transaction-end', 'BEGIN CONVERSATION TIMER after ROLLBACK', 'ROLLBACK; BEGIN CONVERSATION TIMER (@zeta_h) TIMEOUT = 60'],
  ['statement-after-transaction-end', 'an IF wrapping a write after ROLLBACK', 'ROLLBACK; IF 1 = 1 DELETE FROM dbo.zeta_t'],
  [
    'statement-after-transaction-end',
    'an IF EXISTS wrapping a write after ROLLBACK',
    'ROLLBACK; IF EXISTS (SELECT 1 FROM dbo.zeta_t) UPDATE dbo.zeta_t SET a = 1',
  ],
  ['statement-after-transaction-end', 'an ELSE branch holding a write after ROLLBACK', "ROLLBACK; IF 1 = 1 PRINT 'zeta' ELSE DELETE FROM dbo.zeta_t"],
  ['statement-after-transaction-end', 'a write after a PRINT expression', "ROLLBACK; PRINT 'zeta' DELETE FROM dbo.zeta_t"],
  ['statement-after-transaction-end', 'a sequence value read in a PRINT after ROLLBACK', 'ROLLBACK; PRINT NEXT VALUE FOR dbo.zeta_seq'],
  ['statement-after-transaction-end', 'RETURN after ROLLBACK', 'IF @@ERROR <> 0 BEGIN ROLLBACK; RETURN END'],
  ['statement-after-transaction-end', 'a write after a PRINT of a CASE expression', "ROLLBACK; PRINT CASE WHEN 1 = 1 THEN 'zeta' END DELETE FROM dbo.zeta_t"],
  ['statement-after-transaction-end', 'a sequence value read inside a CASE expression', "ROLLBACK; PRINT CASE WHEN NEXT VALUE FOR dbo.zeta_seq > 0 THEN 'zeta' END"],
  ['commit-without-begin', 'COMMIT with no BEGIN TRAN', 'UPDATE dbo.zeta_t SET a = 1; COMMIT'],
  ['commit-without-begin', 'a second COMMIT for one BEGIN TRAN', 'BEGIN TRAN; UPDATE dbo.zeta_t SET a = 1; COMMIT; COMMIT'],
  ['commit-without-begin', 'COMMIT TRANSACTION with no BEGIN TRAN', 'CREATE TABLE dbo.zeta_t (a int) COMMIT TRANSACTION'],
  ['distributed-transaction', 'BEGIN DISTRIBUTED TRANSACTION', 'BEGIN DISTRIBUTED TRANSACTION'],
  ['implicit-transactions', 'SET IMPLICIT_TRANSACTIONS ON', 'SET IMPLICIT_TRANSACTIONS ON'],
  ['implicit-transactions', 'SET ANSI_DEFAULTS ON', 'SET ANSI_DEFAULTS ON; UPDATE dbo.zeta_t SET a = 1'],
  ['implicit-transactions', 'IMPLICIT_TRANSACTIONS in a list of SET options', 'SET NOCOUNT, IMPLICIT_TRANSACTIONS ON'],
  [
    'module-transaction-control',
    'a procedure body with COMMIT',
    'CREATE PROCEDURE dbo.zeta_proc AS BEGIN BEGIN TRAN; UPDATE dbo.zeta_t SET a = 1; COMMIT TRAN; END',
  ],
  [
    'module-transaction-control',
    'a procedure whose CATCH block rolls back',
    'CREATE PROCEDURE dbo.zeta_fix AS BEGIN BEGIN TRY UPDATE dbo.zeta_t SET a = 2; END TRY ' +
      'BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK TRAN; THROW; END CATCH END',
  ],
  ['module-transaction-control', 'a trigger that rolls back', 'CREATE OR ALTER TRIGGER dbo.zeta_tr ON dbo.zeta_t AFTER DELETE AS BEGIN ROLLBACK TRANSACTION; END'],
  ['module-transaction-control', 'ALTER PROC with SAVE TRAN in its body', 'ALTER PROC dbo.zeta_y AS SAVE TRANSACTION zeta_point; SELECT 1'],
  ['impersonation', 'EXECUTE AS LOGIN', "EXECUTE AS LOGIN = 'zeta_login'"],
  ['impersonation', 'EXEC AS USER', "EXEC AS USER = 'zeta_user'; SELECT 1"],
  ['impersonation', 'SETUSER', "SETUSER 'zeta_user'"],
  ['server-operation', 'SHUTDOWN', 'SHUTDOWN WITH NOWAIT'],
  ['server-operation', 'KILL', 'KILL 53'],
  ['server-operation', 'BULK INSERT of a two-part table, which cross-database-write passes', "BULK INSERT dbo.zeta_t FROM 'zeta.csv'"],
  ['server-operation', 'CREATE EXTERNAL DATA SOURCE', "CREATE EXTERNAL DATA SOURCE zeta_src WITH (LOCATION = 'zeta')"],
  ['server-operation', 'CREATE EXTERNAL TABLE', "CREATE EXTERNAL TABLE dbo.zeta_t (a int) WITH (LOCATION = 'zeta', DATA_SOURCE = zeta_src)"],
  ['server-operation', 'ALTER EXTERNAL DATA SOURCE', "ALTER EXTERNAL DATA SOURCE zeta_src SET LOCATION = 'zeta'"],
  ['server-operation', 'CREATE EXTERNAL FILE FORMAT', 'CREATE EXTERNAL FILE FORMAT zeta_fmt WITH (FORMAT_TYPE = DELIMITEDTEXT)'],
  ['dbcc', 'a DBCC command outside the allow-list', 'DBCC FREEPROCCACHE'],
  ['dbcc', 'a DBCC command with arguments outside the allow-list', "DBCC SHRINKFILE ('zeta_log', 1)"],
  ['dbcc', 'DBCC with no command name', "DBCC ('zeta')"],
  ['dbcc', 'DBCC SQLPERF with CLEAR, which resets server-wide statistics', "DBCC SQLPERF ('sys.dm_os_wait_stats', CLEAR)"],
  ['dbcc', 'DBCC CHECKDB with a REPAIR_ option', 'DBCC CHECKDB (0, REPAIR_ALLOW_DATA_LOSS)'],
  ['dbcc', 'DBCC CHECKIDENT of a variable, whose table cannot be read (judgment)', 'DECLARE @zeta_t sysname; DBCC CHECKIDENT (@zeta_t, RESEED, 0)'],
  ['dbcc', 'DBCC CHECKTABLE with a REPAIR_ option after WITH', "DBCC CHECKTABLE ('dbo.zeta_t') WITH NO_INFOMSGS, REPAIR_REBUILD"],
];

describe('checkScript refuses each static rule', () => {
  for (const [rule, label, text] of refuseRows) {
    it(`${rule}: ${label}`, () => {
      const result = check(text);
      assert.equal(result.ok, false, `expected a refusal: ${text}`);
      assert.equal(result.rule, rule, text);
      assert.equal(result.batch, 1, text);
      assert.ok(result.reason.startsWith(SCRIPT_RULES[rule].reason), text);
    });
  }
  it('names no identifier or literal from the script in any refusal reason', () => {
    for (const [, , text] of refuseRows) assert.doesNotMatch(check(text).reason, /zeta/i, text);
  });
  it('carries the rule and the 1-based batch number of a later batch', () => {
    const result = check('SELECT 1\nGO\nSELECT 2\nGO\nUSE zeta_db');
    assert.equal(result.rule, 'use-database');
    assert.equal(result.batch, 3);
    assert.equal(result.line, 5);
  });
  it('counts BEGIN TRAN and COMMIT across batches', () => {
    const result = check('BEGIN TRAN\nGO\nCOMMIT\nGO\nCOMMIT\n');
    assert.equal(result.rule, 'commit-without-begin');
    assert.equal(result.batch, 3);
  });
  it('names the word and the COMMIT or ROLLBACK it follows', () =>
    assert.equal(check('ROLLBACK; DELETE FROM dbo.zeta_t').reason, `${SCRIPT_RULES['statement-after-transaction-end'].reason} (DELETE after ROLLBACK)`));
  it('names a statement that starts with a name by its kind, never the name', () =>
    assert.equal(check('ROLLBACK; zeta_proc').reason, `${SCRIPT_RULES['statement-after-transaction-end'].reason} (name after ROLLBACK)`));
  it('leaves a batch after the one that rolled back to the runner, which aborts the run before sending it', () =>
    assert.equal(check('BEGIN TRAN\nGO\nROLLBACK\nGO\nSEND ON CONVERSATION @zeta_h\nGO\n').ok, true));
  it('accepts SET in a batch after the one that committed', () => assert.equal(check('BEGIN TRAN; COMMIT\nGO\nSET ANSI_NULLS ON\nGO\n').ok, true));
  it('accepts a module created in a batch after ROLLBACK', () =>
    assert.equal(check("BEGIN TRY BEGIN TRAN; COMMIT; END TRY BEGIN CATCH ROLLBACK; END CATCH\nGO\nCREATE PROCEDURE dbo.zeta_p AS SELECT 1\n").ok, true));
  it("applies the allow-list from a later batch's own ROLLBACK to the end of that batch", () => {
    const result = check('BEGIN TRAN; COMMIT\nGO\nBEGIN TRAN; ROLLBACK; DELETE FROM dbo.zeta_t\n');
    assert.equal(result.rule, 'statement-after-transaction-end');
    assert.equal(result.batch, 2);
    assert.equal(result.reason, `${SCRIPT_RULES['statement-after-transaction-end'].reason} (DELETE after ROLLBACK)`);
  });
  it("names the COMMIT or ROLLBACK of the refusing batch, not an earlier batch's", () =>
    assert.equal(
      check('BEGIN TRAN; ROLLBACK\nGO\nBEGIN TRAN; COMMIT; SET ANSI_NULLS ON\n').reason,
      `${SCRIPT_RULES['statement-after-transaction-end'].reason} (SET after COMMIT)`,
    ));
  it('refuses a call into another database even when the script creates a procedure of that name', () => {
    const result = check('CREATE PROCEDURE dbo.LogError AS RETURN 0\nGO\nUPDATE dbo.t SET a = 1; EXEC Shared.dbo.LogError;\n');
    assert.equal(result.rule, 'cross-database-call');
    assert.equal(result.batch, 2);
  });
  it('passes a splitter refusal through with its batch number', () => {
    const result = check('SELECT 1\nGO\nSELECT 2\nGO 2\n');
    assert.equal(result.rule, 'go-count');
    assert.equal(result.batch, 2);
  });
});

describe('checkScript accepts', () => {
  const acceptRows = [
    ['a three-part name', 'SELECT * FROM shop_db.dbo.orders'],
    ['a two-part column reference and a decimal number', 'SELECT o.id, 1.5 FROM dbo.orders AS o'],
    ['a user procedure', 'EXEC dbo.usp_refresh'],
    ['a user procedure with a return code', 'DECLARE @rc int; EXEC @rc = dbo.usp_refresh'],
    ['a user procedure as the first statement', 'usp_refresh 1'],
    ['EXECUTE of a user procedure with arguments', "EXECUTE usp_refresh @id = 1, @name = N'x'"],
    ['SET NOCOUNT ON', 'SET NOCOUNT ON; UPDATE dbo.orders SET status = 2 WHERE id = 1'],
    ['ALTER TABLE and CREATE TABLE', 'CREATE TABLE dbo.t (a int); ALTER TABLE dbo.t ADD b int'],
    ['a word that only starts like a refused keyword', 'SELECT 1 AS used, 2 AS whiled'],
    ['a refused keyword as a delimited name', 'SELECT 1 AS [WHILE], 2 AS [USE]'],
    [
      'refused keywords inside a string literal and comments',
      "SELECT 'USE x; EXEC sp_who; WHILE 1; OPENQUERY; a.b.c.d' /* BACKUP RESTORE */ -- GOTO EXEC ('x')\nFROM dbo.t",
    ],
    ['a non-ASCII character inside a string literal', "SELECT N'café'"],
    ['several batches', 'SELECT 1\r\nGO\r\nSELECT 2\r\n'],
    ['a script that wraps itself in BEGIN TRAN and COMMIT', 'BEGIN TRAN; UPDATE dbo.orders SET status = 2 WHERE id = 1; COMMIT TRAN'],
    [
      'a TRY block that commits and a CATCH block that rolls back and rethrows',
      'BEGIN TRY BEGIN TRAN; UPDATE dbo.orders SET status = 2; COMMIT; END TRY ' +
        'BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; THROW; END CATCH',
    ],
    [
      'a CATCH block that rolls back and raises an error',
      "BEGIN TRY BEGIN TRANSACTION; DELETE FROM dbo.orders WHERE id = 1; COMMIT TRANSACTION; END TRY BEGIN CATCH ROLLBACK TRANSACTION; RAISERROR ('failed', 16, 1); END CATCH",
    ],
    ['PRINT and a second ROLLBACK after ROLLBACK', "ROLLBACK; PRINT 'rolled back'; ROLLBACK TRAN"],
    ['THROW with arguments and RAISERROR with options after ROLLBACK', "ROLLBACK; RAISERROR (N'failed %d', 16, 1, 5) WITH NOWAIT; THROW 50001, N'failed', 1"],
    ['a PRINT expression joining strings and a conversion after ROLLBACK', "ROLLBACK; PRINT N'rows: ' + CAST(@@ROWCOUNT AS varchar(10))"],
    ['widening IF: an IF wrapping ROLLBACK after COMMIT', 'BEGIN TRAN; COMMIT; IF @@TRANCOUNT > 0 ROLLBACK'],
    ['a PRINT of a nested CASE expression after ROLLBACK', "ROLLBACK; PRINT CASE WHEN @x = 1 THEN CASE WHEN @y = 2 THEN 'a' END ELSE 'b' END"],
    ['widening ELSE: an IF and ELSE choosing COMMIT or ROLLBACK', 'BEGIN TRAN; IF @@ERROR = 0 COMMIT ELSE ROLLBACK'],
    ['widening BEGIN and END: a bare block after ROLLBACK', "ROLLBACK; IF XACT_STATE() <> 0 BEGIN PRINT 'zeta'; ROLLBACK END"],
    ['BEGIN TRAN in one batch and its COMMIT in a later one', 'BEGIN TRAN\nGO\nUPDATE dbo.orders SET status = 2\nGO\nCOMMIT\n'],
    ['BEGIN TRANSACTION with a name and SAVE TRAN at batch level', 'BEGIN TRANSACTION deploy_1; SAVE TRAN before_x; UPDATE dbo.orders SET status = 2'],
    ['SET IMPLICIT_TRANSACTIONS OFF and SET ANSI_DEFAULTS OFF', 'SET IMPLICIT_TRANSACTIONS OFF; SET ANSI_DEFAULTS OFF'],
    ['a procedure body with TRY and CATCH and no transaction control', 'CREATE PROCEDURE dbo.usp_t AS BEGIN TRY SELECT 1 END TRY BEGIN CATCH THROW; END CATCH'],
    ['a function created after a comment', '/* header */ CREATE FUNCTION dbo.fn_x (@a AS int) RETURNS int AS BEGIN RETURN @a END'],
    ['a procedure body that impersonates a user', "CREATE PROCEDURE dbo.usp_z AS EXECUTE AS USER = 'app_user'; SELECT 1; REVERT"],
    ['BEGIN TRY and BEGIN CATCH blocks at batch level', 'BEGIN TRY SELECT 1 END TRY BEGIN CATCH SELECT 2 END CATCH'],
    ['SET IMPLICIT_TRANSACTIONS named only inside a literal', "SELECT 'SET IMPLICIT_TRANSACTIONS ON'"],
    ['a synonym for a two-part user table', 'CREATE SYNONYM dbo.orders_alias FOR dbo.orders'],
    ['an INSERT into a two-part table that reads another database', 'INSERT INTO dbo.orders (a) SELECT a FROM shop_db.dbo.orders'],
    ['an INSERT without INTO into a two-part table, in lower case', 'insert dbo.orders values (1)'],
    ['an UPDATE of a two-part table joined to another database', 'UPDATE o SET a = s.a FROM dbo.orders AS o JOIN shop_db.dbo.orders AS s ON s.id = o.id'],
    ['an UPDATE TOP of a delimited two-part table', 'UPDATE TOP (5) [dbo].[orders] SET a = 1'],
    ['a DELETE TOP FROM a two-part table', 'DELETE TOP (5) FROM dbo.orders WHERE a = 1'],
    ['a DELETE through an alias of a two-part table', 'DELETE o FROM dbo.orders o WHERE o.a = 1'],
    [
      'a MERGE into a two-part table from another database',
      'MERGE INTO dbo.orders AS t USING shop_db.dbo.orders AS s ON t.id = s.id WHEN MATCHED THEN UPDATE SET a = s.a WHEN NOT MATCHED THEN INSERT (a) VALUES (s.a);',
    ],
    ['SELECT INTO a temporary table from another database', 'SELECT a INTO #orders FROM shop_db.dbo.orders'],
    ['TRUNCATE TABLE of a two-part table', 'TRUNCATE TABLE dbo.orders'],
    ['OUTPUT INTO a two-part table', 'DELETE FROM dbo.orders OUTPUT deleted.a INTO dbo.orders_log (a)'],
    ['a common table expression over another database that is only read', 'WITH c AS (SELECT a FROM shop_db.dbo.orders) SELECT a FROM c'],
    ['an UPDATE through a common table expression over a two-part table', 'WITH c AS (SELECT a FROM dbo.orders) UPDATE c SET a = 1'],
    [
      'a trigger on INSERT, UPDATE and DELETE that tests UPDATE() and writes a two-part table',
      'CREATE TRIGGER dbo.tr ON dbo.orders AFTER INSERT, UPDATE, DELETE AS IF UPDATE(a) UPDATE dbo.orders_log SET a = 1',
    ],
    ['FETCH INTO a variable', 'DECLARE @a int; FETCH NEXT FROM orders_cursor INTO @a'],
    ['a module that runs as its owner', 'CREATE PROCEDURE dbo.usp_owner WITH EXECUTE AS OWNER AS SELECT 1'],
    ['a module that runs as itself, its caller or a named user', "CREATE PROCEDURE dbo.usp_n WITH EXECUTE AS 'app_user' AS SELECT 1"],
    ['a function that runs as its caller', 'CREATE FUNCTION dbo.fn_c () RETURNS int WITH EXECUTE AS CALLER AS BEGIN RETURN 1 END'],
    ['a procedure that runs as self', 'ALTER PROCEDURE dbo.usp_s WITH EXECUTE AS SELF AS SELECT 1'],
    ['allow-listed DBCC commands', "DBCC CHECKIDENT ('dbo.orders', RESEED, 0); DBCC CHECKCONSTRAINTS; DBCC USEROPTIONS; DBCC OPENTRAN"],
    ['DBCC SHOW_STATISTICS, CHECKDB and SQLPERF', "DBCC SHOW_STATISTICS ('dbo.orders', ix_orders); DBCC CHECKDB; DBCC SQLPERF (LOGSPACE)"],
    ['DBCC CHECKTABLE, CHECKALLOC, CHECKCATALOG and INPUTBUFFER', "DBCC CHECKTABLE ('dbo.orders'); DBCC CHECKALLOC; DBCC CHECKCATALOG; DBCC INPUTBUFFER (53)"],
    ['an INSERT that only names a bulk column', 'INSERT INTO dbo.orders (bulk_flag) VALUES (1)'],
    ['DROP TABLE IF EXISTS of two-part tables', 'DROP TABLE IF EXISTS dbo.orders, dbo.orders_log'],
    ['an index, statistics and a trigger toggle on a two-part table', 'CREATE UNIQUE INDEX ix ON dbo.orders (a); CREATE STATISTICS s ON dbo.orders (a); DISABLE TRIGGER tr ON dbo.orders'],
    ['an index on a filegroup and on a partition scheme', 'CREATE INDEX ix ON dbo.orders (a) WITH (FILLFACTOR = 80) ON [PRIMARY]; CREATE INDEX ix2 ON dbo.orders (a) ON ps_orders (a)'],
    ['DROP INDEX of a list on two-part tables', 'DROP INDEX IF EXISTS ix1 ON dbo.orders, ix2 ON dbo.items WITH (ONLINE = ON)'],
    [
      'an UPDATE of a local table listed after a CASE join condition and after a MERGE join hint',
      'UPDATE dbo.l SET c = 1 FROM dbo.a JOIN dbo.b ON CASE WHEN a.id = b.id THEN 1 ELSE 0 END = 1, dbo.l;\nUPDATE l SET c = 1 FROM dbo.a INNER MERGE JOIN dbo.b ON a.id = b.id, dbo.l AS l;',
    ],
    ['a MERGE whose ON holds a CASE, then a WHEN MATCHED', 'MERGE dbo.t AS t USING dbo.s AS s ON CASE WHEN t.id = s.id THEN 1 ELSE 0 END = 1 WHEN MATCHED THEN UPDATE SET t.a = s.a;'],
    [
      'a full-text index on a two-part table with its key index and catalog',
      'CREATE FULLTEXT INDEX ON dbo.orders (a) KEY INDEX pk_orders ON ft_cat; CREATE FULLTEXT INDEX ON dbo.items (a) KEY INDEX pk_items ON (ft_cat, FILEGROUP fg)',
    ],
    ['an index hint and a JOIN on a schema.table.column reference', 'SELECT o.a FROM dbo.orders AS o WITH (INDEX(ix)) JOIN dbo.items ON dbo.items.id = o.id'],
    ['UPDATE STATISTICS and SET STATISTICS IO on a two-part table', 'SET STATISTICS IO ON; UPDATE STATISTICS dbo.orders'],
    ['a view over two-part tables', 'CREATE VIEW dbo.v_orders AS SELECT o.a FROM dbo.orders AS o'],
    ['a scalar function that reads another database', 'CREATE FUNCTION dbo.fn_n () RETURNS int AS BEGIN RETURN (SELECT COUNT(*) FROM shop_db.dbo.orders) END'],
    ['a copy from another database, then a DELETE of the local table in the next statement', 'INSERT INTO dbo.orders (id) SELECT id FROM archive_db.dbo.orders;\nDELETE FROM dbo.orders WHERE id < 0;'],
    ['a copy from another database, then a DELETE of the local table, with no semicolons', 'INSERT INTO dbo.orders (id) SELECT id FROM archive_db.dbo.orders\nDELETE FROM dbo.orders WHERE id < 0'],
    [
      'an alias of another database reused for a local table in the next statement',
      'INSERT INTO dbo.log (id) SELECT o.id FROM archive_db.dbo.orders o;\nUPDATE o SET flag = 1 FROM dbo.orders o WHERE o.id = 1;',
    ],
    ['a view over a two-part table inside CREATE SCHEMA', 'CREATE SCHEMA rpt CREATE VIEW v_orders AS SELECT a FROM dbo.orders'],
    ['GRANT CREATE VIEW, then a read of another database', 'GRANT CREATE VIEW TO app_user; SELECT a FROM shop_db.dbo.orders'],
    ['an UPDATE of a local table that a subquery reads from another database', 'UPDATE dbo.orders SET flag = 1 WHERE id IN (SELECT id FROM archive_db.dbo.orders);'],
    ['a one-part UPDATE target that a subquery reads from another database', 'UPDATE orders SET flag = 1 WHERE id IN (SELECT id FROM archive_db.dbo.orders);'],
    [
      'a DELETE with an EXISTS subquery over another database',
      'DELETE FROM dbo.orders WHERE EXISTS (SELECT 1 FROM archive_db.dbo.orders a WHERE a.id = dbo.orders.id);',
    ],
    ['a subquery reading another database with an empty schema part', 'UPDATE stage.orders SET flag = 1 WHERE id IN (SELECT id FROM archive_db..orders);'],
    ['a subquery reading the catalog of another database', 'DELETE FROM tables WHERE name NOT IN (SELECT name FROM archive_db.sys.tables);'],
    [
      'an UPDATE of the unaliased local table joined to an aliased same-named table in another database',
      'UPDATE dbo.orders SET flag = a.flag FROM dbo.orders JOIN archive_db.dbo.orders a ON a.id = dbo.orders.id;',
    ],
    ['a one-part local target sharing the last part of an aliased name with a database part', 'UPDATE orders SET a = s.a FROM orders JOIN shop_db.dbo.orders AS s ON s.id = orders.id'],
    ['SELECT INTO a local table named like the alias of another database', 'SELECT x.a INTO x FROM shop_db.dbo.orders x;'],
    ['an INSERT target named like the alias of another database', 'INSERT INTO orders (id) SELECT orders.id FROM archive_db.dbo.orders orders;'],
    [
      'a common table expression over another database, then a DELETE of the local table',
      'WITH a AS (SELECT id FROM archive_db.dbo.orders) DELETE FROM dbo.orders WHERE id IN (SELECT id FROM a);',
    ],
    [
      'a common table expression over another database joined to an unaliased local target',
      'WITH src AS (SELECT id, flag FROM archive_db.dbo.orders) UPDATE dbo.orders SET flag = s.flag FROM dbo.orders JOIN src s ON s.id = dbo.orders.id;',
    ],
    ['an alias reused inside a common table expression', 'WITH a AS (SELECT o.id FROM archive_db.dbo.orders o) UPDATE o SET flag = 1 FROM dbo.orders o JOIN a ON a.id = o.id;'],
    ['an alias reused inside a subquery', 'UPDATE o SET flag = 1 FROM dbo.orders o WHERE o.id IN (SELECT o.id FROM archive_db.dbo.orders o)'],
    [
      'a temporal read in a scalar subquery of an UPDATE',
      "UPDATE dbo.orders SET a = (SELECT TOP (1) h.a FROM archive_db.dbo.orders FOR SYSTEM_TIME AS OF '2020-01-01' AS h WHERE h.id = dbo.orders.id);",
    ],
    [
      'a temporal read joined to an aliased local UPDATE target',
      "UPDATE o SET o.status = h.status FROM dbo.orders o JOIN archive_db.dbo.orders FOR SYSTEM_TIME AS OF '2024-01-01' AS h ON h.id = o.id;",
    ],
    [
      'a temporal read as a MERGE source',
      "MERGE dbo.orders AS t USING (SELECT id, status FROM archive_db.dbo.orders FOR SYSTEM_TIME AS OF '2024-01-01') AS s ON t.id = s.id WHEN MATCHED THEN UPDATE SET t.status = s.status;",
    ],
    ['MERGE actions after a source named like SET', 'MERGE dbo.orders AS g USING shop_db.dbo.[Set] ON g.id = [Set].id WHEN MATCHED THEN UPDATE SET g.a = 1;'],
    [
      'a MERGE action DELETE before WHEN with a source named like WHEN',
      'MERGE dbo.orders AS g USING shop_db.dbo.[When] ON g.id = [When].id WHEN MATCHED THEN DELETE WHEN NOT MATCHED THEN INSERT (id) VALUES ([When].id);',
    ],
    ['an XML value whose column alias equals the INSERT target', "INSERT INTO ids (id) SELECT x.n.value('@id', 'int') ids FROM @d.nodes('/i') x(n);"],
    ['a reserved word after an unaliased name of another database', 'INSERT INTO [Order] (id) SELECT id FROM archive_db.dbo.[Order] ORDER BY id;'],
    ['GROUP BY after an unaliased name of another database', 'SELECT customer_id, COUNT(*) AS n INTO [Group] FROM archive_db.dbo.orders GROUP BY customer_id;'],
    ['a schema.table.column reference in a subquery', 'DELETE FROM category WHERE id NOT IN (SELECT dbo.product.category FROM dbo.product);'],
    ['a schema.table.column reference in a JOIN condition', 'UPDATE status SET in_use = 1 FROM status JOIN dbo.orders ON dbo.orders.status = status.id;'],
    ['a view reading schema.table.column references', 'CREATE VIEW dbo.v_orders2 AS SELECT dbo.orders.id, dbo.orders.status FROM dbo.orders'],
    ['a view calling a method on a column', 'CREATE VIEW dbo.v_tree AS SELECT n.id, n.node.GetLevel() AS lvl FROM dbo.tree n'],
    [
      'an inline function shredding an XML variable',
      "CREATE FUNCTION dbo.fn_ids (@x xml) RETURNS TABLE AS RETURN SELECT T.c.value('.', 'int') AS id FROM @x.nodes('/ids/id') AS T(c)",
    ],
    [
      'a common table expression partitioned by an XML value, then a DELETE through it',
      "WITH d AS (SELECT t.id, ROW_NUMBER() OVER (PARTITION BY t.doc.value('(/k)[1]', 'int') ORDER BY t.id) AS rn FROM dbo.orders t) DELETE FROM d WHERE rn > 1;",
    ],
    [
      'an XML method in a subquery whose name equals the DELETE target',
      "DELETE FROM nodes WHERE id IN (SELECT x.n.value('@id', 'int') FROM dbo.orders d CROSS APPLY d.body.nodes('/r/n') x(n));",
    ],
    [
      'GRANT after a copy from an unaliased name of another database, with no semicolon',
      'INSERT INTO dbo.orders (id) SELECT a.id FROM dbo.staging a JOIN archive_db.dbo.closed ON closed.id = a.id\nGRANT SELECT, INSERT, UPDATE, DELETE ON dbo.orders TO app_role',
    ],
    [
      'GRANT after a copy from a hinted name of another database, with no semicolon',
      'INSERT INTO dbo.orders (id) SELECT a.id FROM dbo.staging a JOIN archive_db.dbo.closed WITH (NOLOCK) ON closed.id = a.id\nGRANT INSERT ON dbo.orders TO app_role',
    ],
    [
      'a MERGE with a schema.table.column reference before a DELETE action',
      'MERGE dbo.orders AS t USING dbo.src ON t.id = dbo.src.id WHEN MATCHED THEN DELETE WHEN NOT MATCHED THEN INSERT (id) VALUES (dbo.src.id);',
    ],
    [
      'a MERGE calling a scalar function of another database before a DELETE action',
      'MERGE dbo.orders AS t USING dbo.src AS s ON t.id = s.id WHEN MATCHED THEN UPDATE SET t.name = shop_db.dbo.clean(s.name) WHEN NOT MATCHED BY SOURCE THEN DELETE WHEN NOT MATCHED BY TARGET THEN INSERT (id) VALUES (s.id);',
    ],
    [
      'a copy, SET XACT_ABORT ON and a MERGE, with no semicolons',
      'INSERT INTO dbo.log (id) SELECT id FROM archive_db.dbo.closed\nSET XACT_ABORT ON\nMERGE dbo.orders AS t USING dbo.src AS s ON t.id = s.id WHEN MATCHED THEN UPDATE SET t.a = s.a;',
    ],
    [
      'a copy, SET XACT_ABORT ON and an UPDATE of the same-named local table, with no semicolons',
      'INSERT INTO dbo.orders (id) SELECT id FROM archive_db.dbo.orders\nSET XACT_ABORT ON\nUPDATE dbo.orders SET flag = 1 WHERE flag IS NULL',
    ],
    [
      'a restore from another database between SET IDENTITY_INSERT lines, with no semicolons',
      'DELETE FROM dbo.orders WHERE id IN (1, 2)\nSET IDENTITY_INSERT dbo.orders ON\nINSERT INTO dbo.orders (id) SELECT id FROM archive_db.dbo.orders WHERE id IN (1, 2)\nSET IDENTITY_INSERT dbo.orders OFF',
    ],
    [
      'a staged read, SET NOCOUNT ON and an UPDATE, with no semicolons',
      'SELECT id INTO #ids FROM archive_db.dbo.orders WHERE closed = 1\nSET NOCOUNT ON\nUPDATE dbo.orders SET flag = 1 WHERE id IN (SELECT id FROM #ids)',
    ],
    ['a DELETE, then a count of the same-named table in another database, with no semicolon', 'DELETE FROM dbo.orders WHERE id < 0\nSELECT COUNT(*) FROM archive_db.dbo.orders'],
    ['an UPDATE, a DECLARE and a read of another database, with no semicolons', 'UPDATE dbo.orders SET flag = 1\nDECLARE @n int\nSELECT @n = COUNT(*) FROM archive_db.dbo.orders'],
    ['a procedure that updates locally, then reads another database', 'CREATE PROCEDURE dbo.usp_fix AS\nUPDATE dbo.orders SET flag = 1\nSELECT COUNT(*) FROM archive_db.dbo.orders'],
    ['an alias reused by a later read of another database, with no semicolon', 'UPDATE o SET flag = 1 FROM dbo.orders o WHERE o.id = 1\nSELECT o.id FROM archive_db.dbo.closed o'],
    [
      'a read after SET STATISTICS IO ON, with no semicolons',
      'SET STATISTICS IO ON\nSELECT COUNT(*) FROM archive_db.dbo.orders\nSELECT COUNT(*) FROM dbo.orders\nSET STATISTICS IO OFF',
    ],
    [
      'a read after SET STATISTICS TIME ON and DECLARE, with no semicolons',
      'SET STATISTICS TIME ON\nDECLARE @n int\nSELECT @n = COUNT(*) FROM archive_db.dbo.orders\nDECLARE @m int\nSET STATISTICS TIME OFF',
    ],
    ['a MERGE JOIN query hint after a read of another database', 'INSERT INTO dbo.t (id) SELECT s.id FROM archive_db.dbo.orders JOIN dbo.staging s ON s.id = orders.id OPTION (MERGE JOIN);'],
    ['a MERGE UNION query hint after a read of another database', 'INSERT INTO dbo.all_ids (id) SELECT id FROM archive_db.dbo.orders UNION SELECT id FROM dbo.orders OPTION (MERGE UNION);'],
    [
      'ON DELETE SET NULL after a read of another database, with no semicolons',
      'DECLARE @n int\nSELECT @n = COUNT(*) FROM archive_db.dbo.orders\nSET @n = @n + 1\nALTER TABLE dbo.lines ADD CONSTRAINT fk_lines FOREIGN KEY (order_id) REFERENCES dbo.orders (id) ON DELETE SET NULL',
    ],
    ['a sequence value from the target database', 'INSERT INTO dbo.orders (id) VALUES (NEXT VALUE FOR dbo.orders_seq)'],
    ['RECEIVE from a two-part queue and DROP QUEUE of one', 'RECEIVE TOP (1) * FROM dbo.q; DROP QUEUE dbo.q'],
    ['DBCC CHECKIDENT of a two-part name in a string, with no option', "DBCC CHECKIDENT ('dbo.orders')"],
    ['DROP SEQUENCE and DROP EXTERNAL TABLE of two-part names', 'DROP SEQUENCE IF EXISTS dbo.orders_seq; DROP EXTERNAL TABLE dbo.orders_ext'],
  ];
  for (const [label, text] of acceptRows) {
    it(label, () => assert.equal(check(text).ok, true, `${text} gave ${JSON.stringify(check(text))}`));
  }
  it('returns the split batches', () =>
    assert.deepEqual(check('SELECT 1\r\nGO\r\nSELECT 2\r\n'), {
      ok: true,
      batches: [
        { text: 'SELECT 1\r\n', line: 1 },
        { text: 'SELECT 2\r\n', line: 3 },
      ],
    }));
  it('two COMMIT for two BEGIN TRAN an IF may skip at run time (the runner bounds those at run time)', () =>
    assert.equal(check('IF 1 = 0 BEGIN TRAN; IF 1 = 0 BEGIN TRAN; UPDATE dbo.t SET a = 1; COMMIT; COMMIT;').ok, true));
});

describe('what the runner reads from accepted batches', () => {
  const batches = (...texts) => texts.map((text) => ({ text }));
  it('counts every COMMIT word across batches, inside TRY and CATCH and after IF', () =>
    assert.equal(commitCount(batches('BEGIN TRY BEGIN TRAN; COMMIT; END TRY BEGIN CATCH IF 1 = 1 COMMIT TRAN; END CATCH', 'COMMIT WORK', "SELECT 'COMMIT'")), 3));
  it('names each procedure a CREATE or ALTER PROCEDURE defines, by its last name part', () =>
    assert.deepEqual(createdProcedures(batches('CREATE PROCEDURE dbo.made AS SELECT 1', 'CREATE OR ALTER PROC [s].[other] AS SELECT 2', 'CREATE TABLE dbo.t (a int)')), ['MADE', 'OTHER']));
  it('reads the procedures a module definition calls, without the strict lexer', () =>
    assert.deepEqual(calledProcedures(batches('CREATE PROCEDURE dbo.p AS SELECT N\'é\'; EXEC dbo.inner_p; EXECUTE @rc = s.other_p'), { strict: false }), ['INNER_P', 'OTHER_P']));
  it('counts dynamic SQL in a module definition as transaction control it cannot read', () => {
    assert.equal(moduleTransactionControl('CREATE PROCEDURE dbo.p @s nvarchar(100) AS EXEC (@s)'), 'dynamic SQL');
    assert.equal(moduleTransactionControl('CREATE PROCEDURE dbo.p @n sysname AS EXECUTE @n'), 'dynamic SQL');
    assert.equal(moduleTransactionControl('CREATE PROCEDURE dbo.p @n sysname AS DECLARE @rc int; EXEC @rc = @n'), 'dynamic SQL');
    assert.equal(moduleTransactionControl('CREATE PROCEDURE dbo.p AS DECLARE @rc int; EXEC @rc = dbo.q'), undefined);
    assert.equal(moduleTransactionControl('CREATE PROCEDURE dbo.p WITH EXECUTE AS OWNER AS SELECT 1'), undefined);
  });
  it('counts a call named with a database part in a module definition as a body it cannot read', () => {
    assert.equal(moduleTransactionControl('CREATE PROCEDURE dbo.p AS EXEC other_db.dbo.q'), 'a cross-database call');
    assert.equal(moduleTransactionControl('CREATE PROCEDURE dbo.p AS DECLARE @rc int; EXEC @rc = other_db..q'), 'a cross-database call');
    assert.equal(moduleTransactionControl('CREATE TRIGGER dbo.tr ON dbo.t AFTER UPDATE AS EXECUTE [other_db].[dbo].[q]'), 'a cross-database call');
    assert.equal(moduleTransactionControl('CREATE TRIGGER dbo.tr ON dbo.t AFTER UPDATE AS SELECT a FROM other_db.dbo.t'), undefined);
  });
});

describe('server trigger event validation and matching', () => {
  it('models the 30 atomic server trigger events and rejects missing, grouped, broad or unknown events', () => {
    assert.equal(SERVER_TRIGGER_EVENTS.length, 30);
    assert.deepEqual(validateServerTriggerEvents(SERVER_TRIGGER_EVENTS.map((typeDesc) => ({ typeDesc, eventGroupType: null }))), {
      ok: true,
      events: [...SERVER_TRIGGER_EVENTS].sort(),
    });
    assert.deepEqual(validateServerTriggerEvents([{ typeDesc: ' grant_database ', eventGroupType: null }]), {
      ok: true,
      events: ['GRANT_DATABASE'],
    });
    for (const [label, events, reasonPattern] of [
      ['empty rows', [], /no event rows/],
      ['null type_desc', [{ typeDesc: null, eventGroupType: null }], /missing event type/],
      ['blank type_desc', [{ typeDesc: '  ', eventGroupType: null }], /missing event type/],
      ['non-null event_group_type', [{ typeDesc: 'CREATE_TABLE', eventGroupType: 10018 }], /event group 10018/],
      ['DDL_DATABASE_LEVEL_EVENTS', [{ typeDesc: 'DDL_DATABASE_LEVEL_EVENTS', eventGroupType: null }], /unmodeled event DDL_DATABASE_LEVEL_EVENTS/],
      ['DDL_SERVER_LEVEL_EVENTS', [{ typeDesc: 'DDL_SERVER_LEVEL_EVENTS', eventGroupType: null }], /unmodeled event DDL_SERVER_LEVEL_EVENTS/],
      ['DDL_EVENTS', [{ typeDesc: 'DDL_EVENTS', eventGroupType: null }], /unmodeled event DDL_EVENTS/],
      ['LOGON', [{ typeDesc: 'LOGON', eventGroupType: null }], /unmodeled event LOGON/],
      ['unmodeled atomic event CREATE_TABLE', [{ typeDesc: 'CREATE_TABLE', eventGroupType: null }], /unmodeled event CREATE_TABLE/],
      [
        'mixed valid and invalid event',
        [
          { typeDesc: 'GRANT_DATABASE', eventGroupType: null },
          { typeDesc: 'DROP_ROLE_MEMBER', eventGroupType: null },
        ],
        /unmodeled event DROP_ROLE_MEMBER/,
      ],
    ]) {
      const verdict = validateServerTriggerEvents(events);
      assert.equal(verdict.ok, false, label);
      assert.match(verdict.reason, reasonPattern, label);
    }
  });

  it('matches no modeled event on routine DDL and DML, ignoring comments, strings and delimited identifiers', () => {
    const routine = [
      'CREATE OR ALTER PROCEDURE dbo.usp_sync (@database sysname, @login sysname, @audit int) AS BEGIN SET NOCOUNT ON; UPDATE dbo.t SET a = 1; END;',
      'CREATE OR ALTER FUNCTION dbo.fn_x (@a int) RETURNS int AS BEGIN RETURN @a; END;',
      'CREATE TABLE dbo.t (id int NOT NULL, [grant] bit, [login] nvarchar(50), [database] sysname, [credential] nvarchar(50));',
      'CREATE NONCLUSTERED INDEX ix_t ON dbo.t (id);',
      "CREATE TRIGGER dbo.tr_t ON dbo.t AFTER INSERT AS INSERT INTO dbo.log (msg) VALUES ('GRANT SELECT; ALTER ROLE x ADD MEMBER y');",
      'INSERT INTO dbo.t (id) VALUES (1); UPDATE dbo.t SET id = 2; DELETE FROM dbo.t WHERE id = 2; SELECT 1;',
      'CREATE USER u WITHOUT LOGIN; ALTER USER u WITH LOGIN = l;',
      'ALTER ROLE db_owner DROP MEMBER u; ALTER ROLE db_owner WITH NAME = r2;',
      "SELECT 'CREATE LOGIN x; DROP DATABASE y; REVOKE ALL; DENY SELECT' AS sql_text -- GRANT ALL\n/* ALTER SERVER ROLE sysadmin ADD MEMBER u; EXEC sp_addrolemember */",
      'SELECT [GRANT], "DENY", [REVOKE], [ALTER] FROM dbo.t;',
    ];
    for (const sql of routine) {
      const res = potentialServerTriggerEvents(sql);
      assert.equal(res.unreadable, false, sql);
      assert.deepEqual([...res.events], [], sql);
    }
  });

  it('conservatively matches every modeled statement, comment-separated keyword and legacy system procedure', () => {
    const cases = [
      ['CREATE DATABASE app2;', ['CREATE_DATABASE']],
      ['CREATE /* c */ OR /* c */ ALTER DATABASE app2;', ['CREATE_DATABASE', 'ALTER_DATABASE']],
      ['ALTER DATABASE app2 SET RECOVERY FULL;', ['ALTER_DATABASE']],
      ['DROP DATABASE IF EXISTS app2;', ['DROP_DATABASE']],
      ["CREATE LOGIN l WITH PASSWORD = N'p';", ['CREATE_LOGIN']],
      ['ALTER LOGIN l ENABLE;', ['ALTER_LOGIN']],
      ['DROP LOGIN l;', ['DROP_LOGIN']],
      ['CREATE SERVER ROLE sr;', ['CREATE_SERVER_ROLE']],
      ['ALTER SERVER ROLE sr ADD MEMBER l;', ['ALTER_SERVER_ROLE', 'ADD_SERVER_ROLE_MEMBER', 'DROP_SERVER_ROLE_MEMBER']],
      ['ALTER SERVER ROLE sr DROP MEMBER l;', ['ALTER_SERVER_ROLE', 'ADD_SERVER_ROLE_MEMBER', 'DROP_SERVER_ROLE_MEMBER']],
      ['DROP SERVER ROLE sr;', ['DROP_SERVER_ROLE']],
      ["CREATE CREDENTIAL c WITH IDENTITY = N'i';", ['CREATE_CREDENTIAL']],
      ["CREATE DATABASE SCOPED CREDENTIAL c WITH IDENTITY = N'i';", ['CREATE_CREDENTIAL']],
      ["CREATE SERVER AUDIT a TO FILE (FILEPATH = N'/tmp');", ['CREATE_SERVER_AUDIT']],
      ['ALTER SERVER AUDIT a WITH (STATE = ON);', ['ALTER_SERVER_AUDIT']],
      ['DROP SERVER AUDIT a;', ['DROP_SERVER_AUDIT']],
      ['CREATE SERVER AUDIT SPECIFICATION s FOR SERVER AUDIT a;', ['CREATE_SERVER_AUDIT_SPECIFICATION']],
      ['ALTER SERVER AUDIT SPECIFICATION s WITH (STATE = ON);', ['ALTER_SERVER_AUDIT_SPECIFICATION']],
      ['DROP SERVER AUDIT SPECIFICATION s;', ['DROP_SERVER_AUDIT_SPECIFICATION']],
      ['CREATE DATABASE AUDIT SPECIFICATION s FOR SERVER AUDIT a;', ['CREATE_DATABASE_AUDIT_SPECIFICATION']],
      ['ALTER DATABASE AUDIT SPECIFICATION s WITH (STATE = ON);', ['ALTER_DATABASE_AUDIT_SPECIFICATION']],
      ['DROP DATABASE AUDIT SPECIFICATION s;', ['DROP_DATABASE_AUDIT_SPECIFICATION']],
      ['CREATE EVENT SESSION e ON SERVER ADD EVENT sqlserver.sql_batch_completed;', ['CREATE_EVENT_SESSION']],
      ['ALTER EVENT SESSION e ON SERVER STATE = START;', ['ALTER_EVENT_SESSION']],
      ['DROP EVENT SESSION e ON SERVER;', ['DROP_EVENT_SESSION']],
      ['GRANT SELECT ON dbo.t TO app_user;', ['GRANT_SERVER', 'GRANT_DATABASE']],
      ['REVOKE SELECT ON dbo.t FROM app_user;', ['REVOKE_SERVER', 'REVOKE_DATABASE']],
      ['DENY SELECT ON dbo.t TO app_user;', ['DENY_SERVER', 'GRANT_DATABASE']],
      ['ALTER /* c */ ROLE [db_owner] ADD MEMBER [app_user];', ['ADD_ROLE_MEMBER']],
      ["EXEC [sys].[sp_addrolemember ] N'db_owner', N'app_user';", ['ADD_ROLE_MEMBER']],
      ["CREATE PROCEDURE dbo.p AS sp_addrolemember N'db_owner', N'app_user';", ['ADD_ROLE_MEMBER']],
      ["EXEC dbo.sp_addsrvrolemember N'l', N'sysadmin';", ['ADD_SERVER_ROLE_MEMBER']],
      ["EXEC sys.sp_dropsrvrolemember N'l', N'sysadmin';", ['DROP_SERVER_ROLE_MEMBER']],
    ];
    for (const [sql, expected] of cases) {
      const res = potentialServerTriggerEvents(sql);
      assert.equal(res.unreadable, false, sql);
      assert.deepEqual([...res.events].sort(), [...expected].sort(), sql);
    }
  });

  it('fails closed when tokenization refuses malformed SQL or non-string input', () => {
    for (const bad of [null, undefined, "SELECT 'unterminated", 'SELECT /* open']) {
      assert.deepEqual(potentialServerTriggerEvents(bad), { unreadable: true }, String(bad));
    }
  });

  it('keeps existing BATCH_RULES behavior unchanged when server triggers are checked at runtime', () => {
    for (const sql of [
      'GRANT SELECT ON dbo.t TO app_user;',
      'REVOKE SELECT ON dbo.t FROM app_user;',
      'DENY SELECT ON dbo.t TO app_user;',
      'ALTER ROLE db_datareader ADD MEMBER app_user;',
    ]) {
      assert.equal(check(sql).ok, true, sql);
    }
    assert.equal(check('CREATE DATABASE AUDIT SPECIFICATION s FOR SERVER AUDIT a;').rule, 'not-in-transaction');
  });
});
