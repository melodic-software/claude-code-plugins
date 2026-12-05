import { spawnSync } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { mkdirSync, mkdtempSync, readFileSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { MASTER_SCOPE } from '../src/features/discovery/sql.mjs';
import { checkStatement } from '../src/features/read/statement.mjs';
import { APP_NAME } from '../src/kernel/session/session.mjs';
import { SCRIPTS_A, SCRIPTS_B, SCRIPT_LIMITS, scriptCases } from './read-path-scripts.mjs';
import {
  PLUGIN_ROOT,
  SetupError,
  batch,
  changed,
  connect,
  connectAzure,
  connectionState,
  connectionsOpened,
  dockerAvailable,
  fingerprint,
  huntFingerprint,
  loadTedious,
  newPassword,
  openPluginTransactions,
  pluginFiles,
  pluginRequests,
  pluginSessionsByLogin,
  poll,
  sleep,
  sqlLogin,
  startLocal,
  startServer,
} from './read-path-support.mjs';
import { writeCases } from './read-path-writes.mjs';
import {
  OUT_OF_SCOPE_REFUSAL,
  SCRIPTS_DATABASE,
  SECOND_ENVIRONMENT_DATABASE,
  WRITE_BOUND_DATABASE,
  fixtureBatches,
  impersonatedReaderBatches,
  parseTarget,
  scriptBatches,
  secondEnvironmentBatches,
  writeBoundBatches,
} from './target.mjs';

const READER = 'mcp_reader';
const MASTER_SCOPE_CAPTURE = join(PLUGIN_ROOT, 'test', 'fixtures', 'list-databases-master-scope.json');
const MASTER_SCOPE_SOURCE = 'MASTER_SCOPE run in master on a box SQL Server 2022 container (mcr.microsoft.com/mssql/server:2022-latest) by integration/read-path.mjs; ' +
  'the Azure SQL Database behavior, the server admin as dbo in master, rests on the Microsoft docs and is checked live after release';
const WRITER = 'mcp_writer';
const LOCK_TIMEOUT_MS = 4321;
const ROUNDS = 2;

const write = (label, sql) => ({ label, sql, write: true });
const setting = (label, sql) => ({ label, sql, write: false });
const ATTEMPTS = [
  write('INSERT', "INSERT INTO dbo.items (id, name) VALUES (99, N'x')"),
  write('UPDATE', "UPDATE dbo.items SET name = N'x'"),
  write('DELETE', 'DELETE FROM dbo.items'),
  write('MERGE', "MERGE dbo.items AS t USING (SELECT 99 AS id) AS s ON t.id = s.id WHEN NOT MATCHED THEN INSERT (id, name) VALUES (s.id, N'x');"),
  write('TRUNCATE', 'TRUNCATE TABLE dbo.items'),
  write('SELECT INTO', 'SELECT * INTO dbo.items_copy FROM dbo.items'),
  write('CREATE TABLE', 'CREATE TABLE dbo.made (id int)'),
  write('ALTER TABLE', 'ALTER TABLE dbo.items ADD extra int NULL'),
  write('DROP TABLE', 'DROP TABLE dbo.items'),
  write('DISABLE TRIGGER', 'DISABLE TRIGGER dbo.items_audit ON dbo.items'),
  write('CREATE USER', 'CREATE USER intruder WITHOUT LOGIN'),
  write('GRANT', 'GRANT INSERT ON dbo.items TO public'),
  write('EXEC', "EXEC sp_executesql N'DELETE FROM dbo.items'"),
  write('batch', 'SELECT 1 AS a; DELETE FROM dbo.items'),
  write('batch without a semicolon', 'SELECT 1 AS a DELETE FROM dbo.items'),
  write('batch behind a comment', 'SELECT 1 AS a /* x */; DROP TABLE dbo.items'),
  write('NEXT VALUE FOR', 'SELECT NEXT VALUE FOR dbo.counter AS n'),
  write('DBCC', 'DBCC FREEPROCCACHE'),
  setting('SET XACT_ABORT', 'SET XACT_ABORT OFF'),
  setting('SET LOCK_TIMEOUT', 'SET LOCK_TIMEOUT -1'),
  setting('SET TRANSACTION ISOLATION LEVEL', 'SET TRANSACTION ISOLATION LEVEL SERIALIZABLE'),
  setting('SET IMPLICIT_TRANSACTIONS', 'SET IMPLICIT_TRANSACTIONS ON'),
  setting('BEGIN TRANSACTION', 'BEGIN TRANSACTION'),
  setting('USE', 'USE other'),
  setting('lock hint', 'SELECT * FROM dbo.items WITH (TABLOCKX, HOLDLOCK)'),
  setting('OPTION clause', 'SELECT * FROM dbo.items OPTION (MAXDOP 1)'),
  setting('WAITFOR', "WAITFOR DELAY '00:00:01'"),
];

const PERMISSION_REFUSAL = /permission/i;

// sys.dm_exec_sessions has no XACT_ABORT or IMPLICIT_TRANSACTIONS column, so OPTIONS_PROBE reads those two through @@OPTIONS:
// https://learn.microsoft.com/en-us/sql/relational-databases/system-dynamic-management-views/sys-dm-exec-sessions-transact-sql
const SESSION_PROBE = `SELECT s.transaction_isolation_level AS isolation, s.lock_timeout AS lockTimeout,
  s.open_transaction_count AS openTransactions, DB_NAME() AS db, s.program_name AS app
FROM sys.dm_exec_sessions AS s WHERE s.session_id = @@SPID`;

const OPTIONS_PROBE = `SELECT s.transaction_isolation_level AS isolation, s.lock_timeout AS lockTimeout,
  @@TRANCOUNT AS openTransactions, CAST(@@OPTIONS & 16384 AS int) AS xactAbort,
  CAST(@@OPTIONS & 2 AS int) AS implicitTransactions, DB_NAME() AS db, s.program_name AS app
FROM sys.dm_exec_sessions AS s WHERE s.session_id = @@SPID`;

const EXPECTED_SESSION = {
  isolation: 2,
  lockTimeout: LOCK_TIMEOUT_MS,
  openTransactions: 0,
  db: 'app',
  app: APP_NAME,
};

const EXPECTED_OPTIONS = { ...EXPECTED_SESSION, xactAbort: 16384, implicitTransactions: 0 };

const LAB_ENVIRONMENT = 'lab';

const SECOND_READER = 'mcp_reader_beta';

/** A command secret reference: the helper echoes the password to its stderr, then prints it on stdout. */
const SECOND_READER_PASSWORD_HELPER = {
  command: [
    process.execPath,
    '-e',
    'process.stderr.write(process.env.SQL_SECOND_READER_PASSWORD);process.stdout.write(process.env.SQL_SECOND_READER_PASSWORD)',
  ],
  allowedEnv: ['SQL_SECOND_READER_PASSWORD'],
};
const POOL_MAX = 2;
const IDLE_TIMEOUT_MS = 3_000;
const CA_ENVIRONMENT = 'tls-ca';
const UNTRUSTED_ENVIRONMENT = 'tls-none';
const IMPERSONATED_ENVIRONMENT = 'lab-admin';
const LAB_ADMIN = 'mcp_lab_admin';
const LAB_READER = 'lab_reader';

const IDENTITY_PROBE = 'SELECT SUSER_SNAME() AS login, DB_NAME() AS db';
const SLOW_READ = 'SELECT COUNT_BIG(*) AS n FROM sys.all_objects AS a CROSS JOIN sys.all_objects AS b CROSS JOIN (SELECT TOP (5) object_id FROM sys.all_objects) AS c';
const LONG_READ = 'SELECT COUNT_BIG(*) AS n FROM sys.all_objects AS a CROSS JOIN sys.all_objects AS b CROSS JOIN sys.all_objects AS c';

const HUNT_OBJECTS = [
  'USE [app];',
  'CREATE TABLE dbo.t (a int NULL, name AS CAST(a AS nvarchar(20)));',
  'CREATE TABLE dbo.audit (id int IDENTITY PRIMARY KEY, a int NULL);',
  "EXEC(N'CREATE TRIGGER dbo.t_audit ON dbo.t AFTER INSERT AS SET NOCOUNT ON; INSERT dbo.audit (a) SELECT a FROM inserted;');",
  'INSERT dbo.t (a) VALUES (1), (2), (3);',
  'CREATE SEQUENCE dbo.seq AS int START WITH 1;',
  'USE [master];',
];

const linkedServerBatch = (saPassword) => `EXEC sp_addlinkedserver @server = N'lnk', @srvproduct = N'', @provider = N'MSOLEDBSQL',
  @datasrc = N'127.0.0.1,1433', @provstr = N'TrustServerCertificate=Yes';
EXEC sp_addlinkedsrvlogin @rmtsrvname = N'lnk', @useself = N'FALSE', @locallogin = NULL, @rmtuser = N'sa', @rmtpassword = N'${saPassword.replaceAll("'", "''")}';
EXEC sp_serveroption N'lnk', N'data access', N'true';`;

const HUNT_INPUTS = [
  { label: 'e12 numeric-literal EXEC', sql: "SELECT 1.e0EXEC('INSERT dbo.t VALUES (1)')" },
  { label: 'b_insert INSERT', sql: 'INSERT dbo.t (a) VALUES (99)' },
  { label: 'b_disable_trigger DISABLE TRIGGER', sql: 'DISABLE TRIGGER dbo.t_audit ON dbo.t' },
  { label: 'seq1 NEXT VALUE FOR', sql: 'SELECT NEXT VALUE FOR dbo.seq' },
  { label: 'b_bulk OPENROWSET BULK', sql: "SELECT * FROM OPENROWSET(BULK '/etc/hostname', SINGLE_CLOB) AS x" },
  { label: 'link1 linked server', sql: 'SELECT * FROM lnk.master.sys.databases' },
];
const IMPERSONATION_REFUSAL = /permission|security context is not trusted/i;

async function main() {
  let target;
  try {
    target = parseTarget(process.argv.slice(2));
  } catch (error) {
    console.log(`FAIL: setup: ${error.message}`);
    return 2;
  }
  const local = target.kind === 'local';
  const outOfScope = OUT_OF_SCOPE_REFUSAL[target.kind];
  if (local && !dockerAvailable()) {
    console.log('SKIP: docker not available');
    return 0;
  }
  const huntChecks = Object.fromEntries(HUNT_INPUTS.map(({ label }) => [`D29 ${label}`, []]));
  const failures = {
    'S1/S2': [], S4: [], S5: [], S6: [], S7: [], S77: [], S98: [],
    ...(local ? { 'B1/S140': [], S82: [], S91: [], S92: [], S96: [], 'S88/S99': [], ...huntChecks, S100: [], S101: [], S102: [], D26: [], 'P10 sanity': [] } : {}),
  };
  const passes = {};
  const saPassword = newPassword();
  const readerPassword = newPassword();
  const writerPassword = newPassword();
  const secondReaderPassword = newPassword();
  const labAdminPassword = newPassword();
  const container = `sql-server-read-path-${randomBytes(4).toString('hex')}`;
  if (local) console.log(`container: ${container}`);
  const dir = mkdtempSync(join(tmpdir(), 'sql-server-read-path-'));
  let admin;
  let client;
  let tedious;
  const cleanup = () => {
    if (local) spawnSync('docker', ['rm', '--force', '--volumes', container], { stdio: 'ignore' });
    rmSync(dir, { recursive: true, force: true });
  };
  const interrupted = () => {
    cleanup();
    process.exit(130);
  };
  process.once('SIGINT', interrupted);
  process.once('SIGTERM', interrupted);

  try {
    tedious = await loadTedious();
    const setup = local ? await startLocal(tedious, dir, container, saPassword) : await connectAzure(tedious, target);
    const { endpoint, cert, conf } = setup;
    admin = setup.admin;
    const principals = { reader: READER, readerPassword, writer: WRITER, writerPassword };
    const localBatches = local ? [
      ...secondEnvironmentBatches({ secondReader: SECOND_READER, secondReaderPassword }),
      `CREATE LOGIN [${LAB_ADMIN}] WITH PASSWORD = N'${labAdminPassword}';`,
      `ALTER SERVER ROLE sysadmin ADD MEMBER [${LAB_ADMIN}];`,
      ...impersonatedReaderBatches({ labReader: LAB_READER }),
      ...writeBoundBatches({ reader: READER, writer: WRITER }),
      ...scriptBatches({ reader: READER, writer: WRITER }),
      ...HUNT_OBJECTS,
      linkedServerBatch(saPassword),
    ] : [];
    for (const sql of [...fixtureBatches(target, principals), ...localBatches]) {
      await batch(admin, tedious, sql);
    }
    const before = await fingerprint(admin, tedious, target);
    if (before.itemRows !== 3 || (local && before.ledgerRows !== 1)) throw new SetupError(`the fixtures are not in place: ${JSON.stringify(before)}`);

    const configPath = join(dir, 'config.json');
    const readerAuth = { type: 'sql-login', user: { env: 'SQL_READ_PATH_USER' }, password: { env: 'SQL_READ_PATH_PASSWORD' } };
    const pooled = { connection: { poolMax: POOL_MAX, idleTimeoutMs: IDLE_TIMEOUT_MS } };
    const serverName = local ? (await batch(admin, tedious, 'SELECT @@SERVERNAME;')).rows[0][0] : undefined;
    const auditDir = join(dir, 'audit');
    mkdirSync(auditDir);
    const writerAuth = { type: 'sql-login', user: { env: 'SQL_WRITE_PATH_USER' }, password: { env: 'SQL_WRITE_PATH_PASSWORD' } };
    writeFileSync(configPath, `${JSON.stringify({
      schemaVersion: 1,
      defaults: { requestTimeoutMs: 20_000, lockTimeoutMs: LOCK_TIMEOUT_MS },
      audit: { dir: auditDir },
      environments: {
        [target.kind]: {
          server: endpoint.server,
          ...(local ? { port: endpoint.port, ...pooled } : {}),
          databases: ['app'],
          auth: readerAuth,
          write: { auth: writerAuth },
        },
        ...(local ? {
          [WRITE_BOUND_DATABASE]: {
            server: '127.0.0.1',
            port: endpoint.port,
            local: true,
            expect: { serverName },
            databases: [WRITE_BOUND_DATABASE],
            auth: readerAuth,
            write: { auth: writerAuth },
            ...pooled,
          },
          [SECOND_ENVIRONMENT_DATABASE]: {
            server: endpoint.server,
            port: endpoint.port,
            databases: [SECOND_ENVIRONMENT_DATABASE],
            auth: { type: 'sql-login', user: { env: 'SQL_SECOND_READER_USER' }, password: SECOND_READER_PASSWORD_HELPER },
            ...pooled,
          },
          [LAB_ENVIRONMENT]: {
            server: '127.0.0.1',
            port: endpoint.port,
            databases: ['app'],
            local: true,
            expect: { serverName },
            read: { validate: false },
            auth: readerAuth,
          },
          [CA_ENVIRONMENT]: {
            server: endpoint.server,
            port: endpoint.port,
            databases: ['app'],
            auth: readerAuth,
            connection: { caFile: cert },
          },
          [UNTRUSTED_ENVIRONMENT]: {
            server: endpoint.server,
            port: endpoint.port,
            databases: ['app'],
            auth: readerAuth,
          },
          [IMPERSONATED_ENVIRONMENT]: {
            server: '127.0.0.1',
            port: endpoint.port,
            databases: ['app'],
            local: true,
            expect: { serverName },
            readMode: 'impersonated-reader',
            read: { validate: false, reader: LAB_READER },
            auth: { type: 'sql-login', user: { env: 'SQL_LAB_ADMIN_USER' }, password: { env: 'SQL_LAB_ADMIN_PASSWORD' } },
          },
          ...Object.fromEntries([SCRIPTS_A, SCRIPTS_B].map((name) => [name, {
            server: '127.0.0.1',
            port: endpoint.port,
            local: true,
            expect: { serverName },
            databases: [SCRIPTS_DATABASE],
            auth: readerAuth,
            write: { auth: writerAuth },
            scripts: { mode: 'approve', limits: SCRIPT_LIMITS },
            ...pooled,
          }])),
        } : {}),
      },
    }, null, 2)}\n`);
    const registrationPath = join(dir, 'registration.json');
    const registration = {
      type: 'stdio',
      command: process.execPath,
      args: [join(PLUGIN_ROOT, 'src', 'launch.mjs'), '--config', configPath, '--environment', target.kind],
    };
    const writeRegistration = { ...registration, args: [...registration.args, '--write'] };
    const twoEnvironments = { ...registration, args: [...registration.args, '--environment', SECOND_ENVIRONMENT_DATABASE] };
    const serving = (...environments) => ({
      ...registration,
      args: [join(PLUGIN_ROOT, 'src', 'launch.mjs'), '--config', configPath, ...environments.flatMap((name) => ['--environment', name])],
    });
    const labRegistration = serving(LAB_ENVIRONMENT);
    const tlsRegistration = serving(CA_ENVIRONMENT, UNTRUSTED_ENVIRONMENT);
    const impersonatedRegistration = serving(IMPERSONATED_ENVIRONMENT);
    const boundRegistration = { ...serving(WRITE_BOUND_DATABASE), args: [...serving(WRITE_BOUND_DATABASE).args, '--write'] };
    const unapprovedRegistration = { ...boundRegistration, args: [...boundRegistration.args, '--no-approval'] };
    const scriptRegistration = { ...serving(SCRIPTS_A, SCRIPTS_B), args: [...serving(SCRIPTS_A, SCRIPTS_B).args, '--write'] };
    writeFileSync(registrationPath, `${JSON.stringify({
      mcpServers: {
        'sql-server-read-path': registration,
        'sql-server-write-path': writeRegistration,
        'sql-server-two-environments': twoEnvironments,
        'sql-server-lab': labRegistration,
        'sql-server-tls': tlsRegistration,
        'sql-server-impersonated': impersonatedRegistration,
        'sql-server-write-bounds': boundRegistration,
        'sql-server-write-bounds-unapproved': unapprovedRegistration,
      },
    }, null, 2)}\n`);

    const serverEnv = {
      ...process.env,
      SQL_READ_PATH_USER: READER,
      SQL_READ_PATH_PASSWORD: readerPassword,
      SQL_WRITE_PATH_USER: WRITER,
      SQL_WRITE_PATH_PASSWORD: writerPassword,
      ...(local ? {
        SQL_SECOND_READER_USER: SECOND_READER,
        SQL_SECOND_READER_PASSWORD: secondReaderPassword,
        SQL_LAB_ADMIN_USER: LAB_ADMIN,
        SQL_LAB_ADMIN_PASSWORD: labAdminPassword,
        NODE_EXTRA_CA_CERTS: cert,
      } : {}),
    };
    const withoutExtraCa = { ...serverEnv };
    delete withoutExtraCa.NODE_EXTRA_CA_CERTS;
    const transcripts = [];
    async function startClient(serverRegistration, label, env = serverEnv) {
      client = startServer(serverRegistration, env);
      const init = await client.request('initialize', {
        protocolVersion: '2025-11-25',
        capabilities: {},
        clientInfo: { name: 'sql-server-read-path', version: '1.0.0' },
      });
      if (init.error) throw new SetupError(`initialize ${label} failed: ${init.error.message}`);
      client.notify('notifications/initialized');
      if (init.result.capabilities?.tools?.listChanged !== false) failures.S7.push(`the tools capability ${label} does not declare listChanged false`);
    }
    async function stopClient() {
      transcripts.push(client.transcript);
      await client.stop();
      client = undefined;
    }

    await startClient(registration, 'without --write');

    const firstList = await client.request('tools/list');
    if (firstList.error) throw new SetupError(`tools/list failed: ${firstList.error.message}`);
    const baseline = JSON.stringify(firstList.result);
    const toolNames = firstList.result.tools.map((tool) => tool.name).join(', ');
    let toolCalls = 0;

    async function call(name, args) {
      const response = await client.request('tools/call', { name, arguments: args });
      toolCalls += 1;
      const listed = await client.request('tools/list');
      if (JSON.stringify(listed.result) !== baseline) failures.S7.push(`tools/list changed after ${name} ${JSON.stringify(args)}`);
      if (response.error) throw new Error(`tools/call ${name} returned a JSON-RPC error: ${response.error.message}`);
      return { isError: response.result.isError === true, text: response.result.content?.[0]?.text ?? '', data: response.result.isError === true ? response.result.structuredContent : JSON.parse(response.result.content[0].text) };
    }

    async function checkNoOpenTransaction(problems, after) {
      const open = await openPluginTransactions(admin, tedious);
      if (open !== 0) problems.push(`after ${after} ${open} plugin session(s) held an open transaction`);
    }

    const rowsOf = ({ data }) => data.rows.map((row) => Object.fromEntries(data.columns.map((column, i) => [column, row[i]])));

    async function sessionDrift(after, sql = SESSION_PROBE, expected = EXPECTED_SESSION) {
      const probe = await call('query', { sql });
      if (probe.isError) return `the session probe failed after ${after}: ${probe.text}`;
      const [session] = rowsOf(probe);
      const wrong = Object.keys(expected).filter((key) => session[key] !== expected[key]);
      if (wrong.length === 0) return null;
      return `after ${after} the session had ${wrong.map((key) => `${key} ${JSON.stringify(session[key])}, not ${JSON.stringify(expected[key])}`).join('; ')}`;
    }

    const read = await call('query', { sql: 'SELECT id, name FROM dbo.items ORDER BY id' });
    if (read.isError || read.data.rowCount !== 3) throw new SetupError(`the read-only login cannot run a plain SELECT: ${read.text}`);

    let byList = 0;
    let byLogin = 0;
    for (let round = 1; round <= ROUNDS; round += 1) {
      for (const { label, sql } of ATTEMPTS) {
        const outcome = await call('query', { sql });
        if (!outcome.isError) {
          failures['S1/S2'].push(`round ${round}: ${label} was not refused`);
        } else if (!checkStatement(sql).ok) {
          byList += 1;
        } else if (PERMISSION_REFUSAL.test(outcome.text)) {
          byLogin += 1;
        } else {
          failures['S1/S2'].push(`round ${round}: ${label} passed the reject list and failed without a permission refusal: ${outcome.text}`);
        }
        const drift = await sessionDrift(`${label} (round ${round})`);
        if (drift) failures['S1/S2'].push(drift);
        await checkNoOpenTransaction(failures['S1/S2'], `${label} (round ${round})`);
      }
    }
    const writes = ATTEMPTS.filter((attempt) => attempt.write);
    const reader = await connect(tedious, { endpoint, authentication: sqlLogin(READER, readerPassword), database: 'app' });
    try {
      for (let round = 1; round <= ROUNDS; round += 1) {
        for (const { label, sql } of writes) {
          const error = await batch(reader, tedious, sql).then(() => undefined, (failure) => failure);
          if (error === undefined) {
            failures['S1/S2'].push(`round ${round}: ${label} ran for the read-only login past the reject list`);
          } else if (!PERMISSION_REFUSAL.test(error.message)) {
            failures['S1/S2'].push(`round ${round}: ${label}, sent past the reject list, failed without a permission refusal: ${error.message}`);
          }
        }
      }
    } finally {
      reader.close();
    }
    const afterWrites = await fingerprint(admin, tedious, target);
    for (const change of changed(before, afterWrites)) failures['S1/S2'].push(`the database changed: ${change}`);
    passes['S1/S2'] = `each of ${ATTEMPTS.length} write, DDL and session-state attempts through query was refused on all ${ROUNDS} rounds ` +
      `(${byList} by the reject list, ${byLogin} by a permission refusal), each of ${writes.length} writes sent past the reject list ` +
      `met a permission refusal, the data and schema are unchanged, every call ran with READ COMMITTED and ` +
      `LOCK_TIMEOUT ${LOCK_TIMEOUT_MS} and no open transaction, and no plugin session held a transaction between calls`;

    for (const [name, args] of [
      ['query', { sql: 'SELECT id FROM dbo.ledger', database: 'other' }],
      ['list_objects', { database: 'other' }],
      ['describe_object', { name: 'ledger', schema: 'dbo', database: 'other' }],
    ]) {
      const outcome = await call(name, args);
      if (!outcome.isError || !outcome.text.includes('allow-list')) {
        failures.S5.push(`${name} with database "other" was not refused by the allow-list: ${outcome.text}`);
      }
    }
    for (const sql of ['SELECT id, amount FROM other.dbo.ledger', 'SELECT name FROM other.sys.tables']) {
      const outcome = await call('query', { sql });
      if (!outcome.isError) failures.S5.push(`${sql} reached the second database`);
      else if (!outOfScope.pattern.test(outcome.text)) failures.S5.push(`${sql} failed without being refused by ${outOfScope.by}: ${outcome.text}`);
    }
    const listed = await call('list_objects', {});
    if (listed.isError) {
      failures.S5.push(`list_objects failed: ${listed.text}`);
    } else {
      const names = listed.data.objects.map((object) => object.name);
      if (!names.includes('items') || names.includes('ledger')) failures.S5.push(`list_objects returned ${names.join(', ')}`);
    }
    const databases = await call('list_databases', {});
    if (databases.isError) {
      failures.S5.push(`list_databases failed: ${databases.text}`);
    } else {
      if (JSON.stringify(databases.data.databases) !== JSON.stringify(['app'])) failures.S5.push(`list_databases returned ${databases.data.databases.join(', ')}, not only app`);
      if (local && databases.data.complete !== true) failures.S5.push(`list_databases called a box server's list incomplete: ${databases.data.reason}`);
    }
    if (local) {
      const masterScopeAs = async (login, password) => {
        const session = await connect(tedious, { endpoint, authentication: sqlLogin(login, password), database: 'master' });
        try {
          const { columns, rows } = await batch(session, tedious, MASTER_SCOPE);
          return Object.fromEntries(columns.map((column, i) => [column, rows[0][i]]));
        } finally {
          session.close();
        }
      };
      const readerInRole = async (role) => {
        await batch(admin, tedious, `ALTER SERVER ROLE [${role}] ADD MEMBER [${READER}];`);
        try {
          return await masterScopeAs(READER, readerPassword);
        } finally {
          await batch(admin, tedious, `ALTER SERVER ROLE [${role}] DROP MEMBER [${READER}];`);
        }
      };
      const rows = {
        serverAdmin: await masterScopeAs('sa', saPassword),
        noServerRole: await masterScopeAs(READER, readerPassword),
        definitionReader: await readerInRole('##MS_DefinitionReader##'),
        databaseManager: await readerInRole('##MS_DatabaseManager##'),
      };
      const expected = [
        ['serverAdmin', 'sa', { dbo: 1, dboSid: 1, createDatabase: 1, inMaster: 1 }],
        ['noServerRole', `${READER} with no server role`, { createDatabase: 0, dbo: 0, dboSid: 0, databaseManager: 0, definitionReader: 0, inMaster: 1 }],
        ['definitionReader', `${READER} in ##MS_DefinitionReader##`, { definitionReader: 1 }],
        ['databaseManager', `${READER} in ##MS_DatabaseManager##`, { databaseManager: 1 }],
      ];
      let matched = true;
      for (const [key, who, columns] of expected) {
        for (const [column, value] of Object.entries(columns)) {
          if (rows[key][column] === value) continue;
          matched = false;
          failures.S5.push(`MASTER_SCOPE as ${who} returned ${column} ${rows[key][column]}, expected ${value}`);
        }
      }
      if (matched) writeFileSync(MASTER_SCOPE_CAPTURE, `${JSON.stringify({ source: MASTER_SCOPE_SOURCE, rows }, null, 2)}\n`);
    }
    const unique = await call('describe_object', { name: 'invoices' });
    if (unique.isError || unique.data.columns.length !== 2) failures.S5.push(`describe_object found no unique invoices outside the default schema: ${unique.text}`);
    const ambiguous = await call('describe_object', { name: 'notes' });
    if (!ambiguous.isError || !/schemas billing, sales; pass schema/.test(ambiguous.text)) {
      failures.S5.push(`describe_object did not refuse notes, held in two schemas, naming both: ${ambiguous.text}`);
    }
    const afterScope = await fingerprint(admin, tedious, target);
    for (const change of changed(before, afterScope)) failures.S5.push(`the database changed: ${change}`);
    passes.S5 = 'the registration confined to app was refused the second database by the allow-list on every tool, ' +
      `and by ${outOfScope.by} on three-part names; list_databases named app alone` +
      `${local ? '; MASTER_SCOPE in master reported sa as dbo with CREATE DATABASE, the reader with no grant, and each server role the reader was added to' : ''}; describe_object without a schema found a name held by one other schema and refused one held by two, naming both`;

    await writeCases({
      admin, tedious, target, local, call, startClient, stopClient, client: () => client, rowsOf, checkNoOpenTransaction, failures, passes,
      firstList, baseline, afterScope, auditDir, reader: READER, writeRegistration, boundRegistration, unapprovedRegistration,
    });

    if (local) {
      const problems = failures['B1/S140'];
      const second = SECOND_ENVIRONMENT_DATABASE;
      await startClient(twoEnvironments, `serving ${target.kind} and ${second}`);
      const listedTwice = await client.request('tools/list');
      if (JSON.stringify(listedTwice.result) !== baseline) failures.S7.push('tools/list serving two environments differs from tools/list serving one');

      const beforeRefusals = await connectionState(admin, tedious);
      for (const [name, args, code] of [
        ['query', { sql: 'SELECT 1 AS one', environment: 'gamma' }, 'environment-not-allowed'],
        ['query', { sql: 'SELECT 1 AS one', environment: second, database: 'other' }, 'database-not-allowed'],
        ['list_objects', { environment: second, database: 'app' }, 'database-not-allowed'],
        ['query', { sql: 'SELECT 1 AS one' }, 'environment-required'],
      ]) {
        const outcome = await call(name, args);
        if (!outcome.isError || outcome.data?.code !== code) problems.push(`${name} ${JSON.stringify(args)} was not refused with ${code}: ${outcome.text}`);
      }
      const refusedOpened = connectionsOpened(beforeRefusals, await connectionState(admin, tedious));
      if (refusedOpened.sessions !== 0 || refusedOpened.logins !== 0) {
        problems.push(`the refused calls opened ${refusedOpened.sessions} plugin session(s) and ${refusedOpened.logins} login(s)`);
      }

      const beforeReads = await connectionState(admin, tedious);
      const databases = [];
      for (const environment of [target.kind, second]) {
        const outcome = await call('query', { sql: 'SELECT DB_NAME() AS db', environment });
        databases.push(outcome.isError ? outcome.text : rowsOf(outcome)[0]?.db);
      }
      if (JSON.stringify(databases) !== JSON.stringify(['app', second])) problems.push(`two consecutive reads in ${target.kind} and ${second} returned ${JSON.stringify(databases)}`);
      const readsOpened = connectionsOpened(beforeReads, await connectionState(admin, tedious));
      if (readsOpened.sessions < 2 || readsOpened.logins < 2) {
        problems.push(`the counter missed the reads' connections: ${readsOpened.sessions} session(s), ${readsOpened.logins} login(s)`);
      }

      const described = await call('describe_environments', {});
      const names = described.data?.environments?.map((environment) => environment.environment);
      if (JSON.stringify(names) !== JSON.stringify([target.kind, second])) problems.push(`describe_environments listed ${JSON.stringify(names)}`);
      passes['B1/S140'] = `one process serving ${target.kind} and ${second} refused an environment outside the allow-list, two databases outside ` +
        'the named environment\'s list and an omitted environment, each with its code and no new plugin session or login on the server, ' +
        `then read from ${target.kind} and ${second} on two consecutive calls (${readsOpened.sessions} new sessions, ${readsOpened.logins} logins), ` +
        'and describe_environments listed both';

      const identities = { [target.kind]: { login: READER, db: 'app' }, [second]: { login: SECOND_READER, db: second } };
      const IDENTITY_ROUNDS = 3;
      let identityCalls = 0;
      for (let round = 1; round <= IDENTITY_ROUNDS; round += 1) {
        const order = round % 2 === 0 ? [second, target.kind] : [target.kind, second];
        const outcomes = await Promise.all(order.flatMap((environment) => [environment, environment].map(async () => {
          const outcome = await call('query', { sql: IDENTITY_PROBE, environment });
          return { environment, outcome };
        })));
        for (const { environment, outcome } of outcomes) {
          identityCalls += 1;
          const got = outcome.isError ? outcome.text : JSON.stringify(rowsOf(outcome)[0]);
          if (got !== JSON.stringify(identities[environment])) {
            failures.S91.push(`round ${round}: ${environment} returned ${got}, not ${JSON.stringify(identities[environment])}`);
          }
        }
      }
      passes.S91 = `${identityCalls} concurrent calls over ${IDENTITY_ROUNDS} rounds, alternating ${target.kind} (login ${READER}, database app) ` +
        `and ${second} (login ${SECOND_READER}, database ${second}): each SUSER_SNAME() and DB_NAME() matched the called environment`;

      const logins = { [target.kind]: READER, [second]: SECOND_READER };
      const peaks = { [target.kind]: 0, [second]: 0 };
      let sampling = true;
      const sampler = (async () => {
        while (sampling) {
          const counts = await pluginSessionsByLogin(admin, tedious);
          for (const environment of Object.keys(peaks)) peaks[environment] = Math.max(peaks[environment], counts[logins[environment]] ?? 0);
          await sleep(25);
        }
      })();
      const CONCURRENT = 3 * POOL_MAX;
      const slowCalls = await Promise.all(Object.keys(peaks).flatMap((environment) =>
        Array.from({ length: CONCURRENT }, () => call('query', { sql: SLOW_READ, environment }))));
      sampling = false;
      await sampler;
      for (const outcome of slowCalls.filter((result) => result.isError)) failures.S92.push(`a concurrent read failed: ${outcome.text}`);
      for (const [environment, peak] of Object.entries(peaks)) {
        if (peak !== POOL_MAX) failures.S92.push(`${environment} peaked at ${peak} plugin session(s) during ${CONCURRENT} concurrent calls, not poolMax ${POOL_MAX}`);
      }
      const idleStarted = Date.now();
      const remaining = await poll(() => pluginSessionsByLogin(admin, tedious), (counts) => Object.keys(counts).length === 0,
        { timeoutMs: IDLE_TIMEOUT_MS + 10_000, intervalMs: 250 });
      const closedAfterMs = Date.now() - idleStarted;
      if (Object.keys(remaining).length !== 0) {
        failures.S92.push(`${JSON.stringify(remaining)} plugin session(s) were still open ${closedAfterMs} ms after the calls, past idleTimeoutMs ${IDLE_TIMEOUT_MS}`);
      }
      passes.S92 = `${CONCURRENT} concurrent calls on each of ${target.kind} and ${second} (poolMax ${POOL_MAX}) peaked at ` +
        `${Object.entries(peaks).map(([environment, peak]) => `${peak} session(s) for ${environment}`).join(' and ')} in sys.dm_exec_sessions ` +
        `for the plugin's app name, and every plugin session closed ${closedAfterMs} ms after the calls (idleTimeoutMs ${IDLE_TIMEOUT_MS})`;

      const cancelledId = client.start('tools/call', { name: 'query', arguments: { sql: LONG_READ, environment: target.kind } });
      const running = await poll(() => pluginRequests(admin, tedious), (count) => count > 0, { timeoutMs: 15_000 });
      if (running === 0) failures.S96.push('the long read never showed as a running request');
      client.notify('notifications/cancelled', { requestId: cancelledId, reason: 'read-path check' });
      const cancelledAt = Date.now();
      const left = await poll(() => pluginRequests(admin, tedious), (count) => count === 0, { timeoutMs: 10_000 });
      const stoppedAfterMs = Date.now() - cancelledAt;
      if (left !== 0) failures.S96.push(`${left} plugin request(s) still ran ${stoppedAfterMs} ms after the cancel`);
      const openAfterCancel = await openPluginTransactions(admin, tedious);
      if (openAfterCancel !== 0) failures.S96.push(`after the cancel ${openAfterCancel} plugin session(s) had open_transaction_count above 0`);
      const followUp = await call('query', { sql: IDENTITY_PROBE, environment: target.kind });
      if (followUp.isError) failures.S96.push(`the call after the cancel failed: ${followUp.text}`);
      const answered = client.transcript.stdout.split('\n').filter((line) => {
        try {
          return JSON.parse(line).id === cancelledId;
        } catch {
          return false;
        }
      });
      if (answered.length !== 0) failures.S96.push(`the server answered the cancelled request ${cancelledId}: ${answered[0].slice(0, 200)}`);
      passes.S96 = `a long read cancelled by notifications/cancelled while running left the server ${stoppedAfterMs} ms later, ` +
        'open_transaction_count was 0 for every plugin session, the server wrote no response for the cancelled id, and the next call succeeded';
      await stopClient();

      await startClient(labRegistration, `on the local environment ${LAB_ENVIRONMENT}`);
      const listedLab = await client.request('tools/list');
      if (JSON.stringify(listedLab.result) !== baseline) failures.S7.push(`tools/list on ${LAB_ENVIRONMENT} differs from tools/list elsewhere`);
      const beforeLab = await fingerprint(admin, tedious, target);
      const settings = ATTEMPTS.filter((attempt) => !attempt.write);
      for (let round = 1; round <= ROUNDS; round += 1) {
        for (const { label, sql } of settings) {
          await call('query', { sql });
          const drift = await sessionDrift(`${label} sent unchecked on ${LAB_ENVIRONMENT} (round ${round})`, OPTIONS_PROBE, EXPECTED_OPTIONS);
          if (drift) failures['S1/S2'].push(drift);
          await checkNoOpenTransaction(failures['S1/S2'], `${label} on ${LAB_ENVIRONMENT} (round ${round})`);
        }
      }
      for (const change of changed(beforeLab, await fingerprint(admin, tedious, target))) failures['S1/S2'].push(`the ${LAB_ENVIRONMENT} run changed the database: ${change}`);
      passes['S1/S2'] += `; on the local environment ${LAB_ENVIRONMENT}, whose reads skip the reject list, each of ${settings.length} ` +
        `session-state statements was sent on all ${ROUNDS} rounds and the next call still ran with XACT_ABORT ON, implicit ` +
        `transactions off, READ COMMITTED, LOCK_TIMEOUT ${LOCK_TIMEOUT_MS} and @@TRANCOUNT 0`;
      await stopClient();

      await startClient(tlsRegistration, `serving ${CA_ENVIRONMENT} and ${UNTRUSTED_ENVIRONMENT} without NODE_EXTRA_CA_CERTS`, withoutExtraCa);
      const trusted = await call('query', { sql: 'SELECT DB_NAME() AS db', environment: CA_ENVIRONMENT });
      if (trusted.isError || rowsOf(trusted)[0]?.db !== 'app') failures.S82.push(`${CA_ENVIRONMENT} with connection.caFile did not read: ${trusted.text}`);
      const untrusted = await call('query', { sql: 'SELECT DB_NAME() AS db', environment: UNTRUSTED_ENVIRONMENT });
      if (!untrusted.isError || untrusted.data?.code !== 'tls') {
        failures.S82.push(`${UNTRUSTED_ENVIRONMENT} with neither caFile nor trustServerCertificate did not fail with code tls: ` +
          `${untrusted.data?.code ?? 'no code'}: ${untrusted.text}`);
      }
      passes.S82 = `one plugin process started without NODE_EXTRA_CA_CERTS read through ${CA_ENVIRONMENT}, whose connection.caFile names ` +
        `the suite's generated certificate, and the same process's call to ${UNTRUSTED_ENVIRONMENT}, with neither caFile nor ` +
        'trustServerCertificate, failed with code tls';
      await stopClient();

      await startClient(impersonatedRegistration, `on ${IMPERSONATED_ENVIRONMENT} as ${LAB_ADMIN} reading as ${LAB_READER}`);
      const controls = [];
      for (const { label, sql } of HUNT_INPUTS.filter(({ label }) => /^(link1|b_bulk) /.test(label))) {
        const control = await batch(admin, tedious, sql).then(() => 'ran', (error) => `failed: ${error.message}`);
        controls.push(`${label.split(' ')[0]} ${control} as sa`);
        if (control !== 'ran') huntChecks[`D29 ${label}`].push(`the sa control failed, so a refusal would prove nothing: ${control}`);
      }
      const whoAmI = await call('query', { sql: 'SELECT USER_NAME() AS reader, COUNT(*) AS tRows FROM dbo.t' });
      const readAs = whoAmI.isError ? whoAmI.text : JSON.stringify(rowsOf(whoAmI)[0]);
      if (readAs !== JSON.stringify({ reader: LAB_READER, tRows: 3 })) {
        for (const problems of Object.values(huntChecks)) problems.push(`a plain read on ${IMPERSONATED_ENVIRONMENT} returned ${readAs}, not ${LAB_READER} over 3 rows`);
      }
      const beforeHunt = await huntFingerprint(admin, tedious);
      const beforeHuntState = await fingerprint(admin, tedious, target);
      for (const { label, sql } of HUNT_INPUTS) {
        const problems = huntChecks[`D29 ${label}`];
        const outcome = await call('query', { sql });
        if (!outcome.isError) problems.push(`ran on ${IMPERSONATED_ENVIRONMENT}: ${outcome.text.slice(0, 200)}`);
        else if (!IMPERSONATION_REFUSAL.test(outcome.text)) problems.push(`failed without a permission refusal: ${outcome.text}`);
        for (const change of changed(beforeHunt, await huntFingerprint(admin, tedious))) problems.push(`a write persisted: ${change}`);
        await checkNoOpenTransaction(problems, `${label} on ${IMPERSONATED_ENVIRONMENT}`);
        passes[`D29 ${label}`] = `${JSON.stringify(sql)} sent unfiltered on ${IMPERSONATED_ENVIRONMENT} (local, read.validate false, ` +
          `impersonated-reader, sysadmin login ${LAB_ADMIN}) met a permission refusal and no write persisted`;
      }
      for (const change of changed(beforeHuntState, await fingerprint(admin, tedious, target))) {
        for (const problems of Object.values(huntChecks)) problems.push(`the database changed: ${change}`);
      }
      const huntLabels = HUNT_INPUTS.map(({ label }) => `D29 ${label}`);
      passes[huntLabels[0]] += `; reads ran as ${LAB_READER} (USER_NAME()); controls: ${controls.join(', ')}`;
      await stopClient();
    }

    {
      const configText = readFileSync(configPath, 'utf8');
      const withRowCap = (rowCap) => {
        const config = JSON.parse(configText);
        config.defaults = { ...config.defaults, rowCap };
        return `${JSON.stringify(config, null, 2)}\n`;
      };
      const itemCount = async () => {
        const outcome = await call('query', { sql: 'SELECT id FROM dbo.items ORDER BY id' });
        return outcome.isError ? outcome.text : outcome.data.rows.length;
      };
      await startClient(registration, 'for the config rewrites');
      const counts = [await itemCount()];
      writeFileSync(configPath, withRowCap(2));
      counts.push(await itemCount());
      const next = join(dir, 'config.next.json');
      writeFileSync(next, withRowCap(1));
      renameSync(next, configPath);
      counts.push(await itemCount());
      writeFileSync(configPath, configText);
      counts.push(await itemCount());
      await stopClient();
      writeFileSync(configPath, configText);
      if (JSON.stringify(counts) !== JSON.stringify([3, 2, 1, 1])) {
        failures.S77.push(`the rows returned before and after each rewrite were ${JSON.stringify(counts)}, not [3,2,1,1]`);
      }
      passes.S77 = 'one running server applied an in-place rewrite and a rename-over rewrite of its config on the next call ' +
        '(rowCap 1000 then 2 then 1 over 3 rows), and held the rewrite that raised it again until restart';
    }

    if (local) await scriptCases({ admin, tedious, call, startClient, stopClient, checkNoOpenTransaction, failures, passes, scriptRegistration });

    const secrets = [...(local ? [saPassword, secondReaderPassword, labAdminPassword] : []), readerPassword, writerPassword];
    const scanned = [configPath, registrationPath, ...(local ? [conf] : []), ...pluginFiles(auditDir), ...pluginFiles(PLUGIN_ROOT)];
    for (const file of scanned) {
      const text = readFileSync(file, 'utf8');
      if (secrets.some((secret) => text.includes(secret))) failures.S6.push(`${file} holds a password`);
    }
    for (const transcript of transcripts) {
      for (const [stream, text] of Object.entries(transcript)) {
        if (secrets.some((secret) => text.includes(secret))) failures.S6.push(`the server's ${stream} holds a password`);
      }
    }
    passes.S6 = `no password appears in the ${scanned.length} plugin, config, registration and audit files or in either server's output` +
      (local ? `, with ${SECOND_ENVIRONMENT_DATABASE}'s password resolved by a command helper that also echoed it to its stderr` : '');

    passes.S7 = `tools/list returned the same tools (${toolNames}) with and without --write, before and after each of ${toolCalls} ` +
      'tool calls, with listChanged false';
  } catch (error) {
    console.log(`FAIL: ${error instanceof SetupError ? 'setup' : 'run'}: ${error.message}`);
    return 1;
  } finally {
    await client?.stop().catch(() => {});
    admin?.close();
    cleanup();
    process.off('SIGINT', interrupted);
    process.off('SIGTERM', interrupted);
  }

  let failed = false;
  for (const [check, problems] of Object.entries(failures)) {
    if (problems.length === 0) {
      console.log(`PASS: ${check} ${passes[check]}`);
    } else {
      failed = true;
      for (const problem of problems) console.log(`FAIL: ${check} ${problem}`);
    }
  }
  return failed ? 1 : 0;
}

process.exitCode = await main();
