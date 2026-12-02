import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { checkScript, SCRIPT_RULES, splitScript } from '../../../src/features/scripts/statement.mjs';

// Sources cited by the rows below:
//   GO page: https://learn.microsoft.com/en-us/sql/t-sql/language-elements/sql-server-utilities-statements-go
//   sqlcmd utility: https://learn.microsoft.com/en-us/sql/tools/sqlcmd/sqlcmd-utility
//   sqlcmd commands: https://learn.microsoft.com/en-us/sql/tools/sqlcmd/sqlcmd-commands
// A row no page states is labeled judgment in its name.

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
  it('a leading byte order mark', () => splitRefusal('﻿SELECT 1', 'script-bom'));
  it('text with a lone surrogate, which has no UTF-8 form', () => splitRefusal("SELECT N'\ud800'", 'script-not-utf8'));
  it('an empty script or one holding only whitespace and comments (judgment)', () => {
    for (const text of ['', '  \n', '-- note\n/* c */\nGO\n']) splitRefusal(text, 'script-empty');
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
});
