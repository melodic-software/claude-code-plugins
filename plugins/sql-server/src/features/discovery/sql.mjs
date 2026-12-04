/**
 * The engine edition (5 is Azure SQL Database) and, off Azure SQL Database, whether the login holds a
 * permission that lets sys.databases show it every database: ALTER ANY DATABASE, VIEW ANY DATABASE, or
 * CREATE DATABASE in master. Azure SQL Database accepts no server-level class in HAS_PERMS_BY_NAME, so
 * there it reports no answer and the check runs in master (MASTER_SCOPE).
 */
export const DATABASE_SCOPE = `IF CAST(SERVERPROPERTY('EngineEdition') AS int) = 5
  SELECT 5 AS [engineEdition], CAST(NULL AS int) AS [seesEvery];
ELSE
  SELECT CAST(SERVERPROPERTY('EngineEdition') AS int) AS [engineEdition],
    CASE WHEN HAS_PERMS_BY_NAME(NULL, NULL, 'ALTER ANY DATABASE') = 1
      OR HAS_PERMS_BY_NAME(NULL, NULL, 'VIEW ANY DATABASE') = 1
      OR HAS_PERMS_BY_NAME(N'master', N'DATABASE', N'CREATE DATABASE') = 1 THEN 1 ELSE 0 END AS [seesEvery];`;

const ownServerRole = (role) => `SELECT 1 FROM sys.server_role_members AS m
    JOIN sys.server_principals AS r ON r.principal_id = m.role_principal_id
    WHERE r.name = N'${role}' AND m.member_principal_id IN (
      SELECT principal_id FROM sys.server_principals WHERE sid = SUSER_SID()
      UNION ALL SELECT principal_id FROM sys.sql_logins WHERE sid = SUSER_SID())`;

/**
 * Run in master on Azure SQL Database, each column 1 when it holds: CREATE DATABASE in master; the
 * session is dbo there, as the server admin and the Microsoft Entra admin are; the login is a direct
 * member of ##MS_DatabaseManager## (ALTER ANY DATABASE) or ##MS_DefinitionReader## (VIEW ANY DATABASE).
 * IS_SRVROLEMEMBER is not supported in master, and SQL logins appear in sys.sql_logins, not
 * sys.server_principals: https://learn.microsoft.com/en-us/azure/azure-sql/database/security-server-roles#limitations-of-server-level-roles
 */
export const MASTER_SCOPE = `SELECT
  CASE WHEN HAS_PERMS_BY_NAME(NULL, N'DATABASE', N'CREATE DATABASE') = 1 THEN 1 ELSE 0 END AS [createDatabase],
  CASE WHEN USER_NAME() = N'dbo' THEN 1 ELSE 0 END AS [dbo],
  CASE WHEN EXISTS (${ownServerRole('##MS_DatabaseManager##')}) THEN 1 ELSE 0 END AS [databaseManager],
  CASE WHEN EXISTS (${ownServerRole('##MS_DefinitionReader##')}) THEN 1 ELSE 0 END AS [definitionReader];`;

export const LIST_DATABASES = `SELECT name AS [name]
FROM sys.databases
ORDER BY name;`;

export const LIST_SCHEMAS = `SELECT SCHEMA_NAME AS [schema]
FROM INFORMATION_SCHEMA.SCHEMATA
WHERE @schema IS NULL OR SCHEMA_NAME = @schema
ORDER BY SCHEMA_NAME;`;

export const LIST_OBJECTS = `SELECT TABLE_SCHEMA AS [schema], TABLE_NAME AS [name], TABLE_TYPE AS [type]
FROM INFORMATION_SCHEMA.TABLES
WHERE @schema IS NULL OR TABLE_SCHEMA = @schema
ORDER BY TABLE_SCHEMA, TABLE_NAME;`;

/**
 * The named schema; without one, the login's default schema when it holds the name, else the one
 * schema that does. Several candidates and no default match resolve to NULL, so nothing is described.
 */
const OBJECT_SCHEMA = `COALESCE(@schema,
  (SELECT TABLE_SCHEMA FROM INFORMATION_SCHEMA.TABLES WHERE TABLE_SCHEMA = SCHEMA_NAME() AND TABLE_NAME = @name),
  (SELECT MIN(TABLE_SCHEMA) FROM INFORMATION_SCHEMA.TABLES WHERE TABLE_NAME = @name HAVING COUNT(*) = 1))`;

/** Every schema holding the name, read only when no schema was given. */
export const DESCRIBE_CANDIDATES = `SELECT TABLE_SCHEMA AS [schema]
FROM INFORMATION_SCHEMA.TABLES
WHERE @schema IS NULL AND TABLE_NAME = @name
ORDER BY TABLE_SCHEMA;`;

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
