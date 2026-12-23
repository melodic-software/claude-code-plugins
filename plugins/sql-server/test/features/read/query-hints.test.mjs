import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { appendQueryHints } from '#src/features/read/tools.mjs';

describe('where the hints land', () => {
  for (const [name, code, tail] of [
    ['trailing semicolons', 'SELECT 1', ' ; ;\r\n'],
    ['a nested trailing block comment', 'SELECT 1', ' /* a /* ; */ b */ ; -- c'],
    ['a trailing line comment ended by CRLF', 'SELECT n\r\nFROM t', ' -- x ;\r\n'],
    ['a comment between code', 'SELECT 1 /* ; */ AS n', ';'],
    ['a doubled quote', "SELECT 'it''s -- ;'", '; -- x'],
    ['a doubled bracket', 'SELECT 1 AS [a]];--b]', ';'],
    ['a quoted name', 'SELECT 1 AS "a"";b"', ' ;'],
  ]) {
    it(name, () => {
      assert.equal(appendQueryHints(code + tail, { maxDop: 1 }), `${code}\nOPTION (MAXDOP 1)`);
    });
  }
});
