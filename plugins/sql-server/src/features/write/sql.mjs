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

/** Table variable holding pre-write rows inside the write batch. */
export const BEFORE_IMAGE_VAR = '@__sql_server_before';

/** Leading marker column identifying the before-image capture result set inside a multi-set write batch. */
export const BEFORE_IMAGE_MARKER_BASE = '__sql_server_before_image';

/** Trailing marker column identifying the write-batch verdict result set when triggers may emit rows. */
export const VERDICT_MARKER_COLUMN = '__sql_server_verdict';

/** Upper bound on columns returned by DESCRIBE_TARGET_COLUMNS (SQL Server wide-table maximum). */
export const MAX_DESCRIBE_COLUMNS = 30_000;

/** Resolves the target's exact columns and SQL types before BEGIN TRANSACTION without executing DML. */
export const DESCRIBE_TARGET_COLUMNS =
  'SELECT column_ordinal AS [ordinal], name AS [name], system_type_name AS [systemType], ' +
  'user_type_schema AS [userTypeSchema], user_type_name AS [userTypeName], ' +
  'error_number AS [errorNumber], error_message AS [errorMessage] ' +
  'FROM sys.dm_exec_describe_first_result_set(@tsql, NULL, 0) ORDER BY column_ordinal;';

const UNSUPPORTED_OUTPUT_TYPES = new Set(['text', 'ntext', 'image']);
const quoteIdent = (name) => `[${String(name).replaceAll(']', ']]')}]`;

/**
 * Maps rows from DESCRIBE_TARGET_COLUMNS to nullable table-variable column declarations:
 * timestamp/rowversion becomes varbinary(8), sysname becomes nvarchar(128), CLR types use their
 * schema-qualified name, and identity/computed attributes are omitted so OUTPUT deleted.* INTO succeeds.
 *
 * @param {readonly (readonly unknown[])[]} rows
 * @returns {{ ok: true, columns: readonly { name: string, sqlType: string }[] } | { ok: false, outcome: 'server-error' | 'refused', reason: string }}
 */
export function beforeImageColumns(rows) {
  if (!Array.isArray(rows) || rows.length === 0) {
    return { ok: false, outcome: 'server-error', reason: 'could not describe the target table columns before writing' };
  }
  const errorRow = rows.find((row) => row[6] !== null && row[6] !== undefined && row[6] !== '');
  if (errorRow !== undefined) {
    return { ok: false, outcome: 'server-error', reason: String(errorRow[6]) };
  }
  const columns = [];
  for (const row of rows) {
    const [, name, systemType, userTypeSchema, userTypeName] = row;
    if (typeof name !== 'string' || name === '') {
      return { ok: false, outcome: 'refused', reason: 'cannot capture before-images for a target with an unnamed column' };
    }
    const lower = typeof systemType === 'string' ? systemType.toLowerCase() : '';
    if (UNSUPPORTED_OUTPUT_TYPES.has(lower)) {
      return { ok: false, outcome: 'refused', reason: `cannot capture before-images for a target with a ${lower} column (${name}), which SQL Server forbids in OUTPUT deleted.*` };
    }
    let sqlType;
    if (lower === 'timestamp' || lower === 'rowversion') sqlType = 'varbinary(8)';
    else if (lower === 'sysname') sqlType = 'nvarchar(128)';
    else if (userTypeSchema && userTypeName && (lower === '' || lower === String(userTypeName).toLowerCase())) {
      sqlType = `${quoteIdent(userTypeSchema)}.${quoteIdent(userTypeName)}`;
    } else if (typeof systemType === 'string' && systemType !== '') {
      sqlType = systemType;
    } else {
      return { ok: false, outcome: 'refused', reason: `cannot capture before-images for column ${name}: unknown SQL type` };
    }
    columns.push(Object.freeze({ name, sqlType }));
  }
  return { ok: true, columns: Object.freeze(columns) };
}

/** Picks a column name that does not collide with any target column. */
function uniqueColumnName(columns, base) {
  const taken = new Set(columns.map(({ name }) => name.toLowerCase()));
  let candidate = base;
  for (let suffix = 1; taken.has(candidate); suffix += 1) candidate = `${base}_${suffix}`;
  return candidate;
}

/** Picks the leading marker column name for the before-image capture result set. */
export const beforeImageMarkerColumn = (columns) => uniqueColumnName(columns, BEFORE_IMAGE_MARKER_BASE);

/**
 * The write batch with before-image capture into a batch-scoped table variable. Returns the
 * captured before-image rows only when `@affected = expectedRows` (for MERGE, only UPDATE and
 * DELETE rows), tagged with a leading marker column so preceding trigger result sets cannot be
 * mistaken for the capture set, followed by the tagged verdict result set.
 *
 * @param {string} statement A prepared, terminated write with OUTPUT ... INTO @__sql_server_before.
 * @param {number} expectedRows
 * @param {'UPDATE' | 'DELETE' | 'MERGE'} kind
 * @param {readonly { name: string, sqlType: string }[]} columns
 * @param {{ unapproved?: boolean }} [options]
 */
export function writeBatchWithBeforeImage(statement, expectedRows, kind, columns, { unapproved = false } = {}) {
  if (!Number.isInteger(expectedRows) || expectedRows < 0 || expectedRows > WRITE_MAX_ROWS_CEILING) {
    throw new RangeError(`expectedRows must be an integer from 0 to ${WRITE_MAX_ROWS_CEILING}`);
  }
  const withAction = kind === 'MERGE';
  const actionCol = withAction ? uniqueColumnName(columns, '__sql_server_action') : undefined;
  const markerCol = beforeImageMarkerColumn(columns);
  const defs = [
    ...(withAction ? [`${quoteIdent(actionCol)} nvarchar(10) NULL`] : []),
    ...columns.map(({ name, sqlType }) => `${quoteIdent(name)} ${sqlType} NULL`),
  ];
  const selectCols = [
    `CAST(1 AS bit) AS ${quoteIdent(markerCol)}`,
    ...(withAction ? [quoteIdent(actionCol)] : []),
    ...columns.map(({ name }) => quoteIdent(name)),
  ].join(', ');
  const whereAction = withAction ? ` WHERE ${quoteIdent(actionCol)} IN (N'UPDATE', N'DELETE')` : '';
  const events = EVENTS[kind].map((event) => `N'${event}'`).join(', ');
  return [
    'DECLARE @affected bigint;',
    `DECLARE ${BEFORE_IMAGE_VAR} TABLE (${defs.join(', ')});`,
    ...(unapproved ? guard('IF EXISTS (SELECT 1 FROM sys.servers WHERE server_id <> 0)', GUARD_REFUSALS.linkedServer) : []),
    'IF EXISTS (SELECT 1 FROM sys.triggers AS tr JOIN sys.trigger_events AS te ON te.object_id = tr.object_id',
    ...guard(`  WHERE tr.is_instead_of_trigger = 1 AND tr.is_disabled = 0 AND te.type_desc IN (${events}))`, GUARD_REFUSALS.insteadOf),
    'BEGIN TRANSACTION;',
    statement,
    'SET @affected = ROWCOUNT_BIG();',
    `IF @affected <> ${expectedRows} ROLLBACK TRANSACTION;`,
    `IF @affected = ${expectedRows} SELECT ${selectCols} FROM ${BEFORE_IMAGE_VAR}${whereAction};`,
    `SELECT CAST(CASE WHEN @affected = ${expectedRows} THEN 1 ELSE 0 END AS bit) AS [matched], @affected AS [affected], CAST(1 AS bit) AS ${quoteIdent(VERDICT_MARKER_COLUMN)};`,
  ].join('\n');
}

/** The COMMIT round trip: commits the transaction the write batch left open, and says whether there was one. */
export const COMMIT_BATCH = 'IF @@TRANCOUNT > 0 BEGIN COMMIT TRANSACTION; SELECT CAST(1 AS bit) AS [committed]; END ELSE SELECT CAST(0 AS bit) AS [committed];';

/** The ROLLBACK round trip: rolls back an open transaction when persisting the before-image failed. */
export const ROLLBACK_BATCH = 'IF @@TRANCOUNT > 0 BEGIN ROLLBACK TRANSACTION; SELECT CAST(1 AS bit) AS [rolledBack]; END ELSE SELECT CAST(0 AS bit) AS [rolledBack];';
