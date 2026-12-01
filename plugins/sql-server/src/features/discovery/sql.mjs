export const LIST_SCHEMAS = `SELECT SCHEMA_NAME AS [schema]
FROM INFORMATION_SCHEMA.SCHEMATA
WHERE @schema IS NULL OR SCHEMA_NAME = @schema
ORDER BY SCHEMA_NAME;`;

export const LIST_OBJECTS = `SELECT TABLE_SCHEMA AS [schema], TABLE_NAME AS [name], TABLE_TYPE AS [type]
FROM INFORMATION_SCHEMA.TABLES
WHERE @schema IS NULL OR TABLE_SCHEMA = @schema
ORDER BY TABLE_SCHEMA, TABLE_NAME;`;

const OBJECT_SCHEMA = 'COALESCE(@schema, SCHEMA_NAME())';

export const DESCRIBE_COLUMNS = `SELECT COLUMN_NAME AS [name], DATA_TYPE AS [type], CHARACTER_MAXIMUM_LENGTH AS [maxLength],
  NUMERIC_PRECISION AS [precision], NUMERIC_SCALE AS [scale], IS_NULLABLE AS [nullable], COLUMN_DEFAULT AS [default]
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_SCHEMA = ${OBJECT_SCHEMA} AND TABLE_NAME = @name
ORDER BY ORDINAL_POSITION;`;

export const DESCRIBE_KEYS = `SELECT tc.CONSTRAINT_NAME AS [name], tc.CONSTRAINT_TYPE AS [type], kcu.COLUMN_NAME AS [column]
FROM INFORMATION_SCHEMA.TABLE_CONSTRAINTS AS tc
JOIN INFORMATION_SCHEMA.KEY_COLUMN_USAGE AS kcu
  ON kcu.CONSTRAINT_SCHEMA = tc.CONSTRAINT_SCHEMA AND kcu.CONSTRAINT_NAME = tc.CONSTRAINT_NAME
WHERE tc.TABLE_SCHEMA = ${OBJECT_SCHEMA} AND tc.TABLE_NAME = @name
ORDER BY tc.CONSTRAINT_NAME, kcu.ORDINAL_POSITION;`;

export const DESCRIBE_INDEXES = `SELECT i.name AS [name], i.type_desc AS [type], i.is_unique AS [unique], c.name AS [column],
  ic.is_included_column AS [included]
FROM sys.indexes AS i
JOIN sys.index_columns AS ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id
JOIN sys.columns AS c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
WHERE i.object_id = OBJECT_ID(QUOTENAME(${OBJECT_SCHEMA}) + N'.' + QUOTENAME(@name))
ORDER BY i.name, ic.is_included_column, ic.key_ordinal, ic.index_column_id;`;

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
