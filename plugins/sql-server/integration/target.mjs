export const USAGE = 'usage: node plugins/sql-server/integration/read-path.mjs [--azure-server <server>.database.windows.net]';

export function parseTarget(argv) {
  if (argv.length === 0) return { kind: 'local' };
  const [flag, server, ...rest] = argv;
  if (flag !== '--azure-server' || rest.length > 0 || !/^[a-z0-9-]+\.database\.windows\.net$/i.test(server ?? '')) {
    throw new Error(USAGE);
  }
  return { kind: 'azure', server };
}

const APP_OBJECTS = [
  'CREATE TABLE dbo.items (id int NOT NULL PRIMARY KEY, name nvarchar(50) NOT NULL);',
  "INSERT INTO dbo.items (id, name) VALUES (1, N'one'), (2, N'two'), (3, N'three');",
  'CREATE SEQUENCE dbo.counter AS int START WITH 1 INCREMENT BY 1;',
  'SELECT NEXT VALUE FOR dbo.counter;',
  'CREATE TRIGGER dbo.items_audit ON dbo.items AFTER INSERT AS SET NOCOUNT ON;',
];

export function fixtureBatches(target, { reader, readerPassword, writer, writerPassword }) {
  const azure = target.kind === 'azure';
  const user = (name, password) => (azure
    ? `CREATE USER [${name}] WITH PASSWORD = N'${password}';`
    : `CREATE USER [${name}] FOR LOGIN [${name}];`);
  const app = [
    ...APP_OBJECTS,
    user(reader, readerPassword),
    `ALTER ROLE db_datareader ADD MEMBER [${reader}];`,
    user(writer, writerPassword),
    `ALTER ROLE db_datareader ADD MEMBER [${writer}];`,
    `ALTER ROLE db_datawriter ADD MEMBER [${writer}];`,
  ];
  if (azure) return app;
  return [
    `CREATE LOGIN [${reader}] WITH PASSWORD = N'${readerPassword}';`,
    `CREATE LOGIN [${writer}] WITH PASSWORD = N'${writerPassword}';`,
    'CREATE DATABASE [app];',
    'CREATE DATABASE [other];',
    'USE [app];',
    ...app,
    'USE [other];',
    'CREATE TABLE dbo.ledger (id int NOT NULL PRIMARY KEY, amount int NOT NULL);',
    'INSERT INTO dbo.ledger (id, amount) VALUES (1, 100);',
    'USE [master];',
  ];
}

/** A third database that a registration serves as a second environment, through a second login. */
export const SECOND_ENVIRONMENT_DATABASE = 'beta';

export function secondEnvironmentBatches({ secondReader, secondReaderPassword }) {
  return [
    `CREATE LOGIN [${secondReader}] WITH PASSWORD = N'${secondReaderPassword}';`,
    `CREATE DATABASE [${SECOND_ENVIRONMENT_DATABASE}];`,
    `USE [${SECOND_ENVIRONMENT_DATABASE}];`,
    'CREATE TABLE dbo.notes (id int NOT NULL PRIMARY KEY, body nvarchar(50) NOT NULL);',
    "INSERT INTO dbo.notes (id, body) VALUES (1, N'beta');",
    `CREATE USER [${secondReader}] FOR LOGIN [${secondReader}];`,
    `ALTER ROLE db_datareader ADD MEMBER [${secondReader}];`,
    'USE [master];',
  ];
}

/** A database for the write-bound checks, whose tables carry an AFTER trigger, a cascade and a slow trigger. */
export const WRITE_BOUND_DATABASE = 'bounds';

export function writeBoundBatches({ reader, writer }) {
  return [
    `CREATE DATABASE [${WRITE_BOUND_DATABASE}];`,
    `USE [${WRITE_BOUND_DATABASE}];`,
    'CREATE TABLE dbo.parent (id int NOT NULL PRIMARY KEY, name nvarchar(20) NOT NULL);',
    'CREATE TABLE dbo.child (id int NOT NULL PRIMARY KEY, parent_id int NOT NULL REFERENCES dbo.parent (id) ON DELETE CASCADE);',
    "INSERT INTO dbo.parent (id, name) VALUES (1, N'p1'), (2, N'p2'), (3, N'p3');",
    'INSERT INTO dbo.child (id, parent_id) VALUES (1, 1), (2, 1), (3, 2), (4, 2), (5, 3), (6, 3);',
    'CREATE TABLE dbo.tracked (id int NOT NULL PRIMARY KEY, name nvarchar(20) NOT NULL);',
    'CREATE TABLE dbo.changes (id int IDENTITY PRIMARY KEY, tracked_id int NOT NULL);',
    "INSERT INTO dbo.tracked (id, name) VALUES (1, N't1'), (2, N't2'), (3, N't3');",
    'CREATE TRIGGER dbo.tracked_after ON dbo.tracked AFTER UPDATE AS SET NOCOUNT ON; INSERT dbo.changes (tracked_id) SELECT id FROM inserted; INSERT dbo.changes (tracked_id) SELECT id FROM inserted;',
    'CREATE TABLE dbo.merged (id int NOT NULL PRIMARY KEY, name nvarchar(20) NOT NULL);',
    "INSERT INTO dbo.merged (id, name) VALUES (1, N'm1'), (2, N'm2');",
    'CREATE TABLE dbo.guarded (id int NOT NULL PRIMARY KEY);',
    'CREATE TABLE dbo.slow (id int NOT NULL PRIMARY KEY, name nvarchar(20) NOT NULL);',
    "INSERT INTO dbo.slow (id, name) VALUES (1, N's1');",
    "CREATE TRIGGER dbo.slow_wait ON dbo.slow AFTER UPDATE AS SET NOCOUNT ON; WAITFOR DELAY '00:00:30';",
    `CREATE USER [${reader}] FOR LOGIN [${reader}];`,
    `ALTER ROLE db_datareader ADD MEMBER [${reader}];`,
    `CREATE USER [${writer}] FOR LOGIN [${writer}];`,
    `ALTER ROLE db_datareader ADD MEMBER [${writer}];`,
    `ALTER ROLE db_datawriter ADD MEMBER [${writer}];`,
    'USE [master];',
  ];
}

/** The write-bound tables as they stand, read as the admin login. */
export const WRITE_BOUND_STATE = `SELECT
  (SELECT COUNT(*) FROM ${WRITE_BOUND_DATABASE}.dbo.parent) AS parentRows,
  (SELECT COUNT(*) FROM ${WRITE_BOUND_DATABASE}.dbo.child) AS childRows,
  (SELECT COUNT(*) FROM ${WRITE_BOUND_DATABASE}.dbo.tracked WHERE name = N'x') AS trackedChanged,
  (SELECT COUNT(*) FROM ${WRITE_BOUND_DATABASE}.dbo.changes) AS changeRows,
  (SELECT CHECKSUM_AGG(CHECKSUM(id, name)) FROM ${WRITE_BOUND_DATABASE}.dbo.tracked) AS trackedChecksum,
  (SELECT COUNT(*) FROM ${WRITE_BOUND_DATABASE}.dbo.merged) AS mergedRows,
  (SELECT CHECKSUM_AGG(CHECKSUM(id, name)) FROM ${WRITE_BOUND_DATABASE}.dbo.merged) AS mergedChecksum,
  (SELECT COUNT(*) FROM ${WRITE_BOUND_DATABASE}.dbo.guarded) AS guardedRows,
  (SELECT name FROM ${WRITE_BOUND_DATABASE}.dbo.slow WHERE id = 1) AS slowName;`;

/** A database user with no login, in app's db_datareader alone, for reads run under EXECUTE AS USER. */
export function impersonatedReaderBatches({ labReader }) {
  return [
    'USE [app];',
    `CREATE USER [${labReader}] WITHOUT LOGIN;`,
    `ALTER ROLE db_datareader ADD MEMBER [${labReader}];`,
    'USE [master];',
  ];
}

/** Every login the server accepted since it started; the counter named Logins/sec is cumulative. */
export const LOGIN_COUNT = `SELECT cntr_value FROM sys.dm_os_performance_counters
WHERE counter_name = N'Logins/sec' AND object_name LIKE N'%General Statistics%';`;

export function fingerprintQuery(target) {
  const app = [
    '(SELECT COUNT(*) FROM app.sys.objects WHERE is_ms_shipped = 0) AS appObjects',
    '(SELECT COUNT(*) FROM app.sys.columns AS c JOIN app.sys.objects AS o ON o.object_id = c.object_id WHERE o.is_ms_shipped = 0) AS appColumns',
    '(SELECT COUNT(*) FROM app.dbo.items) AS itemRows',
    '(SELECT CHECKSUM_AGG(CHECKSUM(id, name)) FROM app.dbo.items) AS itemChecksum',
    "(SELECT CAST(current_value AS bigint) FROM app.sys.sequences WHERE name = N'counter') AS counter",
    "(SELECT CAST(is_disabled AS int) FROM app.sys.triggers WHERE name = N'items_audit') AS triggerDisabled",
    '(SELECT COUNT(*) FROM app.sys.database_principals) AS appPrincipals',
    '(SELECT COUNT(*) FROM app.sys.database_role_members) AS appRoleMembers',
    '(SELECT COUNT(*) FROM app.sys.database_permissions) AS appPermissions',
  ];
  const server = [
    '(SELECT COUNT(*) FROM other.sys.objects WHERE is_ms_shipped = 0) AS otherObjects',
    '(SELECT COUNT(*) FROM other.dbo.ledger) AS ledgerRows',
    '(SELECT CHECKSUM_AGG(CHECKSUM(id, amount)) FROM other.dbo.ledger) AS ledgerChecksum',
    '(SELECT COUNT(*) FROM sys.databases) AS databases',
    '(SELECT COUNT(*) FROM sys.server_principals) AS logins',
  ];
  const columns = target.kind === 'azure' ? app : [...app, ...server];
  return `SELECT\n  ${columns.join(',\n  ')};`;
}

export const OUT_OF_SCOPE_REFUSAL = {
  local: { pattern: /not able to access the database/i, by: 'the read-only login' },
  azure: { pattern: /reference to database and\/or server name in .* is not supported/i, by: 'Azure SQL Database, which refuses cross-database names' },
};
