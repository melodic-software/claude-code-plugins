import assert from 'node:assert/strict';
import { it } from 'node:test';
import { writesAcrossDatabases } from '#src/kernel/policy/cross-database.mjs';
import { tokenize } from '#src/kernel/policy/statement.mjs';

/** @type {[string, string, boolean][]} */
const CASES = [
  ['a common table expression over a local table', 'WITH c AS (SELECT a FROM dbo.t) UPDATE c SET a = 1', false],
  ['a common table expression over a remote table', 'WITH c AS (SELECT a FROM other.dbo.t) UPDATE c SET a = 1', true],
  ['a column list and nested groups in the body', 'WITH c (a) AS (SELECT ((a)) FROM (SELECT a FROM other.dbo.t) AS d) UPDATE c SET a = 1', true],
  ['a stray closing parenthesis before the definition', ') WITH c AS (SELECT a FROM other.dbo.t) UPDATE c SET a = 1', true],
  ['a definition whose group never closes', 'UPDATE c SET a = 1 FROM c, c AS (SELECT a FROM other.dbo.t', true],
  ['a remote source after the common table expression', 'WITH c AS (SELECT a FROM dbo.t) UPDATE c SET a = 1 FROM c, other.dbo.t', false],
  ['a view over a local table', 'CREATE VIEW dbo.v AS SELECT a FROM dbo.t', false],
  ['a second view over a remote table', 'CREATE VIEW dbo.v AS SELECT a FROM dbo.t; CREATE VIEW dbo.w AS SELECT a FROM other.dbo.t', true],
  ['a remote read before the view only', 'SELECT a FROM other.dbo.t; CREATE VIEW dbo.v AS SELECT a FROM dbo.t', false],
  ['a view permission and a remote read', 'GRANT CREATE VIEW TO u; SELECT a FROM other.dbo.t', false],
  ['an inline function over a remote table', 'CREATE FUNCTION dbo.f() RETURNS TABLE AS RETURN (SELECT a FROM other.dbo.t)', true],
  ['DROP IF EXISTS of a remote table in a list', 'DROP TABLE IF EXISTS dbo.t, other.dbo.t', true],
  ['DROP INDEX IF EXISTS on a remote table', 'DROP INDEX IF EXISTS i ON other.dbo.t', true],
];

for (const [name, sql, crosses] of CASES) {
  it(`${name}: ${crosses ? 'crosses' : 'stays in the database'}`, () => {
    assert.equal(writesAcrossDatabases(tokenize(sql)), crosses);
  });
}
