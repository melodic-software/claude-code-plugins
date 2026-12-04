import { WRITE_MAX_ROWS_CEILING } from '../../kernel/config/semantics.mjs';

const OBJECT_SCHEMA = 'COALESCE(@schema, SCHEMA_NAME())';

const CASCADE_REACH = `WITH reached AS (
  SELECT t.object_id AS object_id, CAST(NULL AS int) AS fk_id, 0 AS depth
  FROM sys.tables AS t
  WHERE t.object_id = OBJECT_ID(QUOTENAME(${OBJECT_SCHEMA}) + N'.' + QUOTENAME(@name))
  UNION ALL
  SELECT fk.parent_object_id, fk.object_id, r.depth + 1
  FROM reached AS r
  JOIN sys.foreign_keys AS fk ON fk.referenced_object_id = r.object_id
  WHERE (fk.delete_referential_action <> 0 OR fk.update_referential_action <> 0) AND r.depth < 32
)`;

export const PREVIEW_CASCADES = `${CASCADE_REACH}
SELECT r.depth AS [depth], OBJECT_SCHEMA_NAME(r.object_id) + N'.' + OBJECT_NAME(r.object_id) AS [table],
  fk.name AS [foreignKey], OBJECT_SCHEMA_NAME(fk.referenced_object_id) + N'.' + OBJECT_NAME(fk.referenced_object_id) AS [references],
  fk.delete_referential_action_desc AS [onDelete], fk.update_referential_action_desc AS [onUpdate]
FROM reached AS r
LEFT JOIN sys.foreign_keys AS fk ON fk.object_id = r.fk_id
ORDER BY r.depth, [table], [foreignKey];`;

export const PREVIEW_TRIGGERS = `${CASCADE_REACH}
SELECT OBJECT_SCHEMA_NAME(tr.parent_id) + N'.' + OBJECT_NAME(tr.parent_id) AS [table], tr.name AS [name],
  te.type_desc AS [event], tr.is_instead_of_trigger AS [insteadOf], tr.is_disabled AS [disabled]
FROM sys.triggers AS tr
JOIN sys.trigger_events AS te ON te.object_id = tr.object_id
WHERE tr.parent_id IN (SELECT object_id FROM reached)
ORDER BY [table], [name], [event];`;

/**
 * The errors the write batch's guards throw before BEGIN TRANSACTION, by number and exact text: a
 * trigger could throw the same number, so only both together say the statement never ran.
 */
export const GUARD_REFUSALS = Object.freeze({
  insteadOf: Object.freeze({ number: 51010, text: 'an enabled INSTEAD OF trigger could run in place of the statement' }),
  linkedServer: Object.freeze({ number: 51011, text: 'the server has a linked server, and a write that runs without approval may not run where one could be reached' }),
});

/** The trigger events each statement kind can fire. */
const EVENTS = Object.freeze({ INSERT: ['INSERT'], UPDATE: ['UPDATE'], DELETE: ['DELETE'], MERGE: ['INSERT', 'UPDATE', 'DELETE'] });

const guard = (condition, { number, text }) => [condition, `  THROW ${number}, N'${text}', 1;`];

/**
 * The write batch: refuses while any enabled INSTEAD OF trigger in the database answers the
 * statement's action (one could run in place of the statement, so the row bound and the count
 * would not describe what changed), and for a write that runs without approval while the server
 * has any linked server (a four-part name, a synonym or a remote query could reach it), then runs
 * the bounded statement in a transaction it leaves open only when the statement affected exactly
 * expectedRows rows. Its last row is the verdict.
 *
 * @param {string} statement A prepared, terminated write.
 * @param {number} expectedRows
 * @param {'INSERT' | 'UPDATE' | 'DELETE' | 'MERGE'} kind
 * @param {{ unapproved?: boolean }} [options]
 */
export function writeBatch(statement, expectedRows, kind, { unapproved = false } = {}) {
  if (!Number.isInteger(expectedRows) || expectedRows < 0 || expectedRows > WRITE_MAX_ROWS_CEILING) {
    throw new RangeError(`expectedRows must be an integer from 0 to ${WRITE_MAX_ROWS_CEILING}`);
  }
  const events = EVENTS[kind].map((event) => `N'${event}'`).join(', ');
  return [
    'DECLARE @affected bigint;',
    ...(unapproved ? guard('IF EXISTS (SELECT 1 FROM sys.servers WHERE server_id <> 0)', GUARD_REFUSALS.linkedServer) : []),
    'IF EXISTS (SELECT 1 FROM sys.triggers AS tr JOIN sys.trigger_events AS te ON te.object_id = tr.object_id',
    ...guard(`  WHERE tr.is_instead_of_trigger = 1 AND tr.is_disabled = 0 AND te.type_desc IN (${events}))`, GUARD_REFUSALS.insteadOf),
    'BEGIN TRANSACTION;',
    statement,
    'SET @affected = ROWCOUNT_BIG();',
    `IF @affected <> ${expectedRows} ROLLBACK TRANSACTION;`,
    `SELECT CAST(CASE WHEN @affected = ${expectedRows} THEN 1 ELSE 0 END AS bit) AS [matched], @affected AS [affected];`,
  ].join('\n');
}

/** The COMMIT round trip: commits the transaction the write batch left open, and says whether there was one. */
export const COMMIT_BATCH = 'IF @@TRANCOUNT > 0 BEGIN COMMIT TRANSACTION; SELECT CAST(1 AS bit) AS [committed]; END ELSE SELECT CAST(0 AS bit) AS [committed];';
