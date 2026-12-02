/**
 * What differs between the SQL Server targets, keyed by SERVERPROPERTY('EngineEdition').
 * Data only. basis names the claim ids of research/e1-t18-target-profile (and a page read
 * where a row rests on one outside it).
 */

const AZURE_TRANSIENT = Object.freeze([4060, 4221, 10928, 10929, 40020, 40143, 40166, 40197, 40501, 40540, 40613, 49918]);
const SQL_SERVER_TRANSIENT = Object.freeze([4060]);

const sqlServer = (edition, name) =>
  Object.freeze({
    engineEdition: edition,
    name,
    tested: true,
    transientErrors: SQL_SERVER_TRANSIENT,
    databaseSwitching: true,
    isolationNote: 'READ_COMMITTED_SNAPSHOT is off unless the database turns it on, so READ COMMITTED reads take shared locks',
    authTypes: Object.freeze(['sql-login', 'entra-default']),
    networkHints: 'a named instance without a port is found through SQL Browser (UDP 1434); give port to skip the lookup',
    strictEncryption: 'SQL Server 2022 and later; an older server fails the connect with tls',
    basis: Object.freeze(['ED1', 'U1', 'R1', 'T2', 'S1', 'S2', 'A3']),
  });

export const TARGET_PROFILES = Object.freeze({
  2: sqlServer(2, 'SQL Server Standard'),
  3: sqlServer(3, 'SQL Server Enterprise or Developer'),
  4: sqlServer(4, 'SQL Server Express'),
  5: Object.freeze({
    engineEdition: 5,
    name: 'Azure SQL Database',
    tested: true,
    transientErrors: AZURE_TRANSIENT,
    databaseSwitching: false,
    isolationNote: 'READ_COMMITTED_SNAPSHOT is on by default, so READ COMMITTED reads see row versions and take no shared locks',
    authTypes: Object.freeze(['sql-login', 'entra-default']),
    networkHints: 'the Redirect policy needs outbound 11000-11999 as well as 1433; a tunnel needs the Proxy connection policy',
    strictEncryption: 'supported',
    basis: Object.freeze(['ED1', 'U1', 'R1', 'T1', 'T2', 'P1', 'P3', 'A1', 'A3', 'S1', 'S2', 'L1']),
  }),
  8: Object.freeze({
    engineEdition: 8,
    name: 'Azure SQL Managed Instance',
    tested: false,
    transientErrors: AZURE_TRANSIENT,
    databaseSwitching: true,
    isolationNote: 'READ_COMMITTED_SNAPSHOT follows each database setting, as on SQL Server',
    authTypes: Object.freeze(['sql-login', 'entra-default']),
    networkHints: 'redirect is the default connection type; Windows Authentication would need a new Driver adapter',
    strictEncryption: 'supported',
    basis: Object.freeze(['ED1', 'R1', 'T1', 'T2', 'P2', 'A1', 'A2', 'A3', 'S1', 'L2']),
  }),
  12: Object.freeze({
    engineEdition: 12,
    name: 'SQL database in Microsoft Fabric',
    tested: false,
    transientErrors: AZURE_TRANSIENT,
    databaseSwitching: false,
    isolationNote: 'not measured; treat as Azure SQL Database',
    authTypes: Object.freeze(['entra-default']),
    networkHints: 'not measured',
    strictEncryption: 'not measured',
    basis: Object.freeze([
      'https://learn.microsoft.com/sql/t-sql/functions/serverproperty-transact-sql?view=sql-server-ver17 (read 2026-12-01): 12 = Microsoft Fabric SQL database in Microsoft Fabric',
      'T1 (Fabric applies)',
      'U1',
    ]),
  }),
});

/** The transient error numbers of every row, for a connection whose edition is not read yet. */
export const ALL_TRANSIENT_ERRORS = Object.freeze([...new Set(Object.values(TARGET_PROFILES).flatMap((row) => row.transientErrors))].sort((a, b) => a - b));

/** @param {number | undefined} engineEdition */
export const targetProfile = (engineEdition) => TARGET_PROFILES[engineEdition];
