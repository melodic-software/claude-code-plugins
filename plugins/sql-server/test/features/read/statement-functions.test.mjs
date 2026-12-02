import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { checkStatement } from '../../../src/features/read/statement.mjs';

const ACCEPTED = [
  'SELECT @@SERVERNAME',
  'SELECT @@VERSION',
  'SELECT @@spid AS session',
  "SELECT SERVERPROPERTY('EngineEdition')",
  'SELECT SUSER_SNAME()',
  'SELECT SUSER_NAME()',
  'SELECT CAST(x AS VARCHAR(10)) FROM t',
  'SELECT CAST(x AS CHAR(10)) FROM t',
  'SELECT CAST(x AS NCHAR(10)) FROM t',
  'SELECT CONVERT(CHAR(10), x) FROM t',
  'SELECT TRY_CONVERT(NCHAR(4), x) FROM t',
  'SELECT CONVERT(NVARCHAR(10), x) FROM t',
  'SELECT char_count, ascii_name, host_name_col FROM t',
  'SELECT x AS CHAR FROM t',
  "SELECT 'HOST_NAME() CHAR(1) @@OPTIONS'",
  'SELECT 1 -- HOST_NAME() CHAR(1) @@OPTIONS\n',
  'SELECT @char AS a, @host_name AS b',
  'SELECT [CHAR], [USER_NAME] FROM t',
  'SELECT CAST(x AS [CHAR](10)) FROM t',
];

const REFUSED = [
  ['SELECT HOST_NAME()', /HOST_NAME\(\) system-information call is not allowed/],
  ['SELECT USER_NAME()', /USER_NAME\(\) system-information call is not allowed/],
  ['select host_name ( )', /HOST_NAME\(\) system-information call is not allowed/],
  ['SELECT @@OPTIONS', /@@OPTIONS global is not allowed/],
  ['SELECT @@TRANCOUNT AS n', /@@TRANCOUNT global is not allowed/],
  ["SELECT 'a' + CHAR(65)", /CHAR\(\.\.\.\) character-conversion call is not allowed/],
  ['SELECT ASCII(name) FROM t', /ASCII\(\.\.\.\) character-conversion call is not allowed/],
  ['SELECT NCHAR(66)', /NCHAR\(\.\.\.\) character-conversion call is not allowed/],
  ['SELECT CONVERT(VARCHAR(10), CHAR(65))', /CHAR\(\.\.\.\) character-conversion call is not allowed/],
  ['SELECT CAST(CHAR(65) AS VARCHAR(1))', /CHAR\(\.\.\.\) character-conversion call is not allowed/],
  ['SELECT [CHAR](65)', /CHAR\(\.\.\.\) character-conversion call is not allowed/],
  ['SELECT "CHAR"(65)', /CHAR\(\.\.\.\) character-conversion call is not allowed/],
  ['SELECT [nchar] (66)', /NCHAR\(\.\.\.\) character-conversion call is not allowed/],
  ['SELECT [USER_NAME]()', /USER_NAME\(\) system-information call is not allowed/],
  ['SELECT "host_name"()', /HOST_NAME\(\) system-information call is not allowed/],
];

describe('the read reject list on system-information and character-conversion calls accepts', () => {
  for (const sql of ACCEPTED) it(sql, () => assert.deepEqual(checkStatement(sql), { ok: true }, sql));
});

describe('the read reject list on system-information and character-conversion calls refuses', () => {
  for (const [sql, reason] of REFUSED) {
    it(sql, () => {
      const result = checkStatement(sql);
      assert.equal(result.ok, false, `expected a refusal: ${sql}`);
      assert.match(result.reason, reason);
    });
  }
});
