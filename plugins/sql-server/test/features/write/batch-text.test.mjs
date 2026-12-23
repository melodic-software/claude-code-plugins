import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { writeBatch, writeBatchWithBeforeImage } from '#src/features/write/sql.mjs';

const LINKED_SERVER_GUARD = [
  'IF EXISTS (SELECT 1 FROM sys.servers WHERE server_id <> 0)',
  "  THROW 51011, N'the server has a linked server, and a write that runs without approval may not run where one could be reached', 1;",
];
const insteadOfGuard = (events) => [
  'IF EXISTS (SELECT 1 FROM sys.triggers AS tr JOIN sys.trigger_events AS te ON te.object_id = tr.object_id',
  `  WHERE tr.is_instead_of_trigger = 1 AND tr.is_disabled = 0 AND te.type_desc IN (${events}))`,
  "  THROW 51010, N'an enabled INSTEAD OF trigger could run in place of the statement', 1;",
];
const MERGE_EVENTS = "N'INSERT', N'UPDATE', N'DELETE'";
const COLUMNS = [
  { name: 'id', sqlType: 'int' },
  { name: 'a]b', sqlType: 'nvarchar(10)' },
];

describe('the write batch text', () => {
  for (const [name, options, guard] of [
    ['approved', undefined, []],
    ['unapproved', { unapproved: true }, LINKED_SERVER_GUARD],
  ]) {
    it(`${name}, without a before-image`, () => {
      assert.deepEqual(writeBatch('S;', 2, 'DELETE', options).split('\n'), [
        'DECLARE @affected bigint;',
        ...guard,
        ...insteadOfGuard("N'DELETE'"),
        'BEGIN TRANSACTION;',
        'S;',
        'SET @affected = ROWCOUNT_BIG();',
        'IF @affected <> 2 ROLLBACK TRANSACTION;',
        'SELECT CAST(CASE WHEN @affected = 2 THEN 1 ELSE 0 END AS bit) AS [matched], @affected AS [affected];',
      ]);
    });

    it(`${name}, with a MERGE before-image`, () => {
      assert.deepEqual(writeBatchWithBeforeImage('S;', 2, 'MERGE', COLUMNS, options).split('\n'), [
        'DECLARE @affected bigint;',
        'DECLARE @__sql_server_before TABLE ([__sql_server_action] nvarchar(10) NULL, [id] int NULL, [a]]b] nvarchar(10) NULL);',
        ...guard,
        ...insteadOfGuard(MERGE_EVENTS),
        'BEGIN TRANSACTION;',
        'S;',
        'SET @affected = ROWCOUNT_BIG();',
        'IF @affected <> 2 ROLLBACK TRANSACTION;',
        "IF @affected = 2 SELECT CAST(1 AS bit) AS [__sql_server_before_image], [__sql_server_action], [id], [a]]b] FROM @__sql_server_before WHERE [__sql_server_action] IN (N'UPDATE', N'DELETE');",
        'SELECT CAST(CASE WHEN @affected = 2 THEN 1 ELSE 0 END AS bit) AS [matched], @affected AS [affected], CAST(1 AS bit) AS [__sql_server_verdict];',
      ]);
    });
  }

  it('refuses a row count outside the ceiling with a before-image too', () => {
    for (const expectedRows of [-1, 1.5, '1']) {
      assert.throws(() => writeBatchWithBeforeImage('S;', expectedRows, 'DELETE', COLUMNS), RangeError);
    }
  });
});
