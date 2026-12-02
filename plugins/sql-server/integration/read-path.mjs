import { spawn, spawnSync } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { chmodSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createInterface } from 'node:readline';
import { fileURLToPath } from 'node:url';
import { AUDIT_HOME } from '../src/adapters/audit/jsonl.mjs';
import { checkStatement } from '../src/features/read/statement.mjs';
import { WRITE_NOT_OPTED_IN } from '../src/kernel/policy/refusals.mjs';
import { REQUIRES_USER_INTERACTION } from '../src/kernel/policy/tool-registry.mjs';
import { APP_NAME } from '../src/kernel/session/session.mjs';
import {
  LOGIN_COUNT,
  OUT_OF_SCOPE_REFUSAL,
  SCRIPTS_DATABASE,
  SCRIPTS_STATE,
  SECOND_ENVIRONMENT_DATABASE,
  WRITE_BOUND_DATABASE,
  WRITE_BOUND_STATE,
  fingerprintQuery,
  fixtureBatches,
  impersonatedReaderBatches,
  parseTarget,
  scriptBatches,
  secondEnvironmentBatches,
  writeBoundBatches,
} from './target.mjs';

const SCRIPTS_A = 'scripts-a';
const SCRIPTS_B = 'scripts-b';
const SCRIPT_LIMITS = { batchTimeoutMs: 1500, totalMs: 4000, lockTimeoutMs: 500 };

const PLUGIN_ROOT = fileURLToPath(new URL('..', import.meta.url));
const IMAGE = 'mcr.microsoft.com/mssql/server:2022-latest';
const READER = 'mcp_reader';
const WRITER = 'mcp_writer';
const LOCK_TIMEOUT_MS = 4321;
const ROUNDS = 2;
const READY_TIMEOUT_MS = 240_000;
const CALL_TIMEOUT_MS = 60_000;

const log = (line) => process.stderr.write(`read-path: ${line}\n`);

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

const HUNT_FINGERPRINT = `SELECT
  (SELECT COUNT(*) FROM app.dbo.t) AS tRows,
  (SELECT CHECKSUM_AGG(CHECKSUM(a)) FROM app.dbo.t) AS tChecksum,
  (SELECT COUNT(*) FROM app.dbo.audit) AS auditRows,
  (SELECT CAST(current_value AS bigint) FROM app.sys.sequences WHERE name = N'seq') AS seq,
  (SELECT CAST(is_disabled AS int) FROM app.sys.triggers WHERE name = N't_audit') AS tAuditDisabled;`;

class SetupError extends Error {}

function dockerAvailable() {
  const probe = spawnSync('docker', ['info', '--format', '{{.ServerVersion}}'], { stdio: 'ignore' });
  return probe.error === undefined && probe.status === 0;
}

function run(command, args, { env = process.env, quiet = false } = {}) {
  const result = spawnSync(command, args, { encoding: 'utf8', env, stdio: ['ignore', quiet ? 'pipe' : 2, 'pipe'] });
  if (result.error) throw new SetupError(`${command} could not start: ${result.error.message}`);
  if (result.status !== 0) throw new SetupError(`${command} ${args[0]} exited ${result.status}: ${result.stderr.trim()}`);
  return (result.stdout ?? '').trim();
}

const newPassword = () => `${randomBytes(16).toString('hex')}Aa1!`;

async function loadDependency(name) {
  try {
    return await import(name);
  } catch (error) {
    throw new SetupError(`cannot load ${name}; run npm ci --prefix plugins/sql-server first (${error.message})`);
  }
}

async function loadTedious() {
  const module = await loadDependency('tedious');
  return module.default ?? module;
}

function writeTls(dir) {
  const tls = join(dir, 'tls');
  mkdirSync(tls);
  const cert = join(tls, 'cert.pem');
  const key = join(tls, 'key.pem');
  run('openssl', ['req', '-x509', '-nodes', '-newkey', 'rsa:2048', '-subj', '/CN=localhost', '-addext', 'subjectAltName=DNS:localhost,IP:127.0.0.1',
    '-keyout', key, '-out', cert, '-days', '1'], { quiet: true });
  const conf = join(tls, 'mssql.conf');
  writeFileSync(conf, '[network]\ntlscert = /opt/mssql-tls/cert.pem\ntlskey = /opt/mssql-tls/key.pem\ntlsprotocols = 1.2\nforceencryption = 1\n');
  chmodSync(tls, 0o755);
  for (const file of [cert, key, conf]) chmodSync(file, 0o444);
  return { tls, cert, conf };
}

const sqlLogin = (userName, password) => ({ type: 'default', options: { userName, password } });

function connect(tedious, { endpoint: { server, port, ca, connectTimeout }, authentication, database }) {
  const connection = new tedious.Connection({
    server,
    authentication,
    options: {
      port, database, encrypt: true, connectTimeout, rowCollectionOnRequestCompletion: false,
      ...(ca === undefined ? {} : { cryptoCredentialsDetails: { ca } }),
    },
  });
  connection.on('error', () => {});
  return new Promise((resolve, reject) => {
    connection.connect((error) => {
      if (error) {
        connection.close();
        reject(error);
      } else {
        resolve(connection);
      }
    });
  });
}

function batch(connection, tedious, sql) {
  return new Promise((resolve, reject) => {
    const result = { columns: [], rows: [] };
    const request = new tedious.Request(sql, (error) => (error ? reject(error) : resolve(result)));
    request.on('columnMetadata', (columns) => {
      result.columns = columns.map((column) => column.colName);
    });
    request.on('row', (row) => result.rows.push(row.map((column) => column.value)));
    connection.execSqlBatch(request);
  });
}

function containerLogs(container) {
  const logs = spawnSync('docker', ['logs', '--tail', '30', container], { encoding: 'utf8' });
  return `${logs.stdout ?? ''}${logs.stderr ?? ''}`.trim();
}

async function waitForServer(tedious, container, options) {
  const deadline = Date.now() + READY_TIMEOUT_MS;
  for (;;) {
    try {
      return await connect(tedious, options);
    } catch (error) {
      const state = spawnSync('docker', ['inspect', '--format', '{{.State.Running}}', container], { encoding: 'utf8' });
      if (state.stdout?.trim() !== 'true') throw new SetupError(`the container stopped:\n${containerLogs(container)}`);
      if (Date.now() > deadline) {
        throw new SetupError(`SQL Server did not accept the sa login within ${READY_TIMEOUT_MS / 1000} s: ${error.message}\n${containerLogs(container)}`);
      }
      await new Promise((resolve) => setTimeout(resolve, 2_000));
    }
  }
}

const OPEN_PLUGIN_TRANSACTIONS = `SELECT COUNT(*) FROM sys.dm_exec_sessions
WHERE program_name = N'${APP_NAME.replaceAll("'", "''")}' AND open_transaction_count > 0;`;

async function openPluginTransactions(admin, tedious) {
  const { rows } = await batch(admin, tedious, OPEN_PLUGIN_TRANSACTIONS);
  return rows[0][0];
}

const PLUGIN_SESSIONS = `SELECT session_id, CONVERT(nvarchar(33), login_time, 126) FROM sys.dm_exec_sessions
WHERE program_name = N'${APP_NAME.replaceAll("'", "''")}';`;

/** The plugin's sessions as session and login-time pairs, and the server's cumulative login count. */
async function connectionState(admin, tedious) {
  const sessions = (await batch(admin, tedious, PLUGIN_SESSIONS)).rows.map(([id, loginTime]) => `${id}@${loginTime}`);
  const [[logins]] = (await batch(admin, tedious, LOGIN_COUNT)).rows;
  return { sessions: new Set(sessions), logins: Number(logins) };
}

function connectionsOpened(before, after) {
  return { sessions: [...after.sessions].filter((session) => !before.sessions.has(session)).length, logins: after.logins - before.logins };
}

async function fingerprint(admin, tedious, target) {
  const { columns, rows } = await batch(admin, tedious, fingerprintQuery(target));
  return Object.fromEntries(columns.map((column, i) => [column, rows[0][i]]));
}

async function huntFingerprint(admin, tedious) {
  const { columns, rows } = await batch(admin, tedious, HUNT_FINGERPRINT);
  return Object.fromEntries(columns.map((column, i) => [column, rows[0][i]]));
}

const PLUGIN_SESSIONS_BY_LOGIN = `SELECT login_name, COUNT(*) FROM sys.dm_exec_sessions
WHERE program_name = N'${APP_NAME.replaceAll("'", "''")}' GROUP BY login_name;`;

async function pluginSessionsByLogin(admin, tedious) {
  return Object.fromEntries((await batch(admin, tedious, PLUGIN_SESSIONS_BY_LOGIN)).rows.map(([login, count]) => [login, count]));
}

const PLUGIN_REQUESTS = `SELECT COUNT(*) FROM sys.dm_exec_requests AS r JOIN sys.dm_exec_sessions AS s ON s.session_id = r.session_id
WHERE s.program_name = N'${APP_NAME.replaceAll("'", "''")}';`;

async function pluginRequests(admin, tedious) {
  return (await batch(admin, tedious, PLUGIN_REQUESTS)).rows[0][0];
}

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

async function poll(probe, done, { timeoutMs, intervalMs = 100 }) {
  const deadline = Date.now() + timeoutMs;
  for (;;) {
    const value = await probe();
    if (done(value) || Date.now() > deadline) return value;
    await sleep(intervalMs);
  }
}

async function itemRows(admin, tedious) {
  const { rows } = await batch(admin, tedious, 'SELECT id, name FROM app.dbo.items ORDER BY id;');
  return JSON.stringify(rows);
}

const rowObjects = ({ columns, rows }) => rows.map((row) => Object.fromEntries(columns.map((column, i) => [column, row[i]])));

/** Every line of every audit file the sink keeps under dir, parsed, in file then line order, and how many did not parse. */
function auditLines(dir) {
  const home = join(dir, AUDIT_HOME);
  const files = readdirSync(home).filter((name) => /^audit-.+\.jsonl$/.test(name)).sort();
  const lines = [];
  let corrupt = 0;
  for (const name of files) {
    for (const text of readFileSync(join(home, name), 'utf8').split('\n').filter((line) => line !== '')) {
      try {
        lines.push(JSON.parse(text));
      } catch {
        corrupt += 1;
      }
    }
  }
  return { files: files.length, lines, corrupt };
}

function changed(before, after) {
  return Object.keys(before)
    .filter((key) => before[key] !== after[key])
    .map((key) => `${key} ${JSON.stringify(before[key])} -> ${JSON.stringify(after[key])}`);
}

function startServer(registration, env) {
  const child = spawn(registration.command, registration.args, { cwd: PLUGIN_ROOT, env, stdio: ['pipe', 'pipe', 'pipe'] });
  const transcript = { stdout: '', stderr: '' };
  const pending = new Map();
  let nextId = 1;
  let gone;
  const exited = new Promise((resolve) => {
    child.once('close', (code) => {
      gone = new Error(`the server exited with code ${code}: ${transcript.stderr.trim()}`);
      for (const waiter of pending.values()) waiter.reject(gone);
      pending.clear();
      resolve();
    });
  });
  child.once('error', (error) => {
    gone = error;
  });
  child.stdin.on('error', () => {});
  child.stderr.setEncoding('utf8').on('data', (chunk) => {
    transcript.stderr += chunk;
  });
  createInterface({ input: child.stdout, crlfDelay: Infinity }).on('line', (line) => {
    transcript.stdout += `${line}\n`;
    let message;
    try {
      message = JSON.parse(line);
    } catch {
      return;
    }
    pending.get(message.id)?.resolve(message);
    pending.delete(message.id);
  });

  const send = (message) => child.stdin.write(`${JSON.stringify({ jsonrpc: '2.0', ...message })}\n`);

  function request(method, params = {}) {
    if (gone) return Promise.reject(gone);
    const id = nextId;
    nextId += 1;
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        pending.delete(id);
        reject(new Error(`${method} got no answer within ${CALL_TIMEOUT_MS / 1000} s`));
      }, CALL_TIMEOUT_MS);
      const settle = (fn) => (value) => {
        clearTimeout(timer);
        fn(value);
      };
      pending.set(id, { resolve: settle(resolve), reject: settle(reject) });
      send({ id, method, params });
    });
  }

  async function stop() {
    child.stdin.end();
    const timer = setTimeout(() => child.kill('SIGKILL'), 10_000);
    await exited;
    clearTimeout(timer);
  }

  /** Sends a request whose answer nothing waits for, and returns its id. */
  function start(method, params = {}) {
    const id = nextId;
    nextId += 1;
    send({ id, method, params });
    return id;
  }

  return { request, start, notify: (method, params = {}) => send({ method, params }), stop, transcript };
}

function pluginFiles(dir) {
  return readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
    if (entry.name === 'node_modules') return [];
    const path = join(dir, entry.name);
    return entry.isDirectory() ? pluginFiles(path) : entry.isFile() ? [path] : [];
  });
}

async function startLocal(tedious, dir, container, saPassword) {
  const { tls, cert, conf } = writeTls(dir);
  const ca = readFileSync(cert, 'utf8');
  if (spawnSync('docker', ['image', 'inspect', IMAGE], { stdio: 'ignore' }).status !== 0) {
    log(`pulling ${IMAGE}`);
    run('docker', ['pull', IMAGE]);
  }
  log(`starting ${container}`);
  run('docker', ['run', '--detach', '--name', container, '-e', 'ACCEPT_EULA=Y', '-e', 'MSSQL_PID=Developer', '-e', 'MSSQL_SA_PASSWORD',
    '-p', '127.0.0.1::1433', '-v', `${tls}:/opt/mssql-tls:ro`, '-v', `${conf}:/var/opt/mssql/mssql.conf`, IMAGE],
  { env: { ...process.env, MSSQL_SA_PASSWORD: saPassword }, quiet: true });
  const port = Number(run('docker', ['port', container, '1433/tcp'], { quiet: true }).split('\n')[0].split(':').at(-1));
  if (!Number.isInteger(port) || port <= 0) throw new SetupError(`cannot read the container's published port`);
  const endpoint = { server: 'localhost', port, ca, connectTimeout: 10_000 };
  log(`waiting for SQL Server on 127.0.0.1:${port}`);
  const admin = await waitForServer(tedious, container, { endpoint, authentication: sqlLogin('sa', saPassword), database: 'master' });
  return { endpoint, admin, cert, conf };
}

async function connectAzure(tedious, target) {
  const identity = await loadDependency('@azure/identity');
  const endpoint = { server: target.server, port: 1433, connectTimeout: 90_000 };
  log('connecting to the Azure SQL Database app as the Azure CLI account');
  const authentication = { type: 'token-credential', options: { credential: new identity.AzureCliCredential() } };
  const admin = await connect(tedious, { endpoint, authentication, database: 'app' })
    .catch((error) => { throw new SetupError(`cannot connect as the Entra admin: ${error.message}`); });
  return { endpoint, admin };
}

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
    const afterScope = await fingerprint(admin, tedious, target);
    for (const change of changed(before, afterScope)) failures.S5.push(`the database changed: ${change}`);
    passes.S5 = 'the registration confined to app was refused the second database by the allow-list on every tool, ' +
      `and by ${outOfScope.by} on three-part names`;

    const flag = (tool) => tool._meta?.[REQUIRES_USER_INTERACTION];
    const FLAGGED = ['write', 'script_dry_run', 'script_commit', 'apply_config'];
    for (const tool of firstList.result.tools) {
      if (FLAGGED.includes(tool.name) && flag(tool) !== true) failures.S4.push(`${tool.name} does not carry _meta["${REQUIRES_USER_INTERACTION}"]: true`);
      if (!FLAGGED.includes(tool.name) && flag(tool) !== undefined) failures.S4.push(`${tool.name} carries _meta["${REQUIRES_USER_INTERACTION}"]`);
    }
    for (const name of FLAGGED) {
      if (!firstList.result.tools.some((tool) => tool.name === name)) failures.S4.push(`tools/list does not list ${name}`);
    }
    const updateOne = { sql: "UPDATE dbo.items SET name = N'uno' WHERE id = 1", expectedRows: 1 };
    const refused = await call('write', updateOne);
    if (!refused.isError || refused.text.split('\n')[0] !== WRITE_NOT_OPTED_IN) failures.S4.push(`write without --write was not refused for the opt-in: ${refused.text}`);
    for (const change of changed(afterScope, await fingerprint(admin, tedious, target))) failures.S4.push(`the write refused without --write changed the database: ${change}`);
    await stopClient();

    await startClient(writeRegistration, 'with --write');
    const relisted = await client.request('tools/list');
    if (JSON.stringify(relisted.result) !== baseline) failures.S7.push('tools/list with --write differs from tools/list without it');
    const reads = await call('query', { sql: 'SELECT SUSER_SNAME() AS login' });
    if (reads.isError || rowsOf(reads)[0]?.login !== READER) failures.S4.push(`query with --write did not run as ${READER}: ${reads.text}`);

    const committed = await call('write', updateOne);
    if (committed.isError || committed.data?.committed !== true || committed.data?.rowCount !== 1) {
      failures.S4.push(`the write affecting the expected 1 row did not commit it: ${committed.text}`);
    }
    const expectedItems = JSON.stringify([[1, 'uno'], [2, 'two'], [3, 'three']]);
    const afterCommit = await itemRows(admin, tedious);
    if (afterCommit !== expectedItems) failures.S4.push(`after the committed write dbo.items held ${afterCommit}, not ${expectedItems}`);
    await checkNoOpenTransaction(failures.S4, 'the committed write');
    const committedState = await fingerprint(admin, tedious, target);

    const mismatch = await call('write', { sql: "UPDATE dbo.items SET name = N'all'", expectedRows: 1 });
    if (!mismatch.isError || mismatch.data?.code !== 'rolled-back-count-mismatch' || !mismatch.text.includes('rolled back: the statement affected 2 rows, not the expected 1')) {
      failures.S4.push(`the write whose predicate matches 3 rows against expectedRows 1 did not stop at the bound of 2 and roll back: ${mismatch.text}`);
    }
    const afterMismatch = await itemRows(admin, tedious);
    if (afterMismatch !== expectedItems) failures.S4.push(`after the rolled-back write dbo.items held ${afterMismatch}, not ${expectedItems}`);
    for (const change of changed(committedState, await fingerprint(admin, tedious, target))) failures.S4.push(`the rolled-back write changed the database: ${change}`);
    await checkNoOpenTransaction(failures.S4, 'the rolled-back write');
    passes.S4 = `write, the script tools and apply_config carry _meta["${REQUIRES_USER_INTERACTION}"]: true and the other tools do not; without --write write refused the call ` +
      `and the database stayed unchanged; with --write, query still ran as ${READER}, a write affecting the expected 1 row committed, ` +
      'a write whose predicate matches 3 rows against expectedRows 1 affected the bound of 2, rolled back with rolled-back-count-mismatch and left the table unchanged, ' +
      'and no plugin session held a transaction after either';
    await stopClient();

    const audited = auditLines(auditDir);
    const pendingLines = audited.lines.filter((line) => line.type === 'pending');
    const outcomeLines = audited.lines.filter((line) => line.type === 'outcome');
    if (audited.corrupt > 0) failures.S98.push(`${audited.corrupt} audit line(s) did not parse`);
    if (pendingLines.length !== 2) failures.S98.push(`the audit directory held ${pendingLines.length} pending lines for the 2 writes sent`);
    const outcomeOf = (pending) => outcomeLines.find((line) => line.pendingId === pending.id)?.outcome;
    if (JSON.stringify(pendingLines.map(outcomeOf)) !== JSON.stringify(['committed', 'rolled-back-count-mismatch'])) {
      failures.S98.push(`the pending lines closed as ${JSON.stringify(pendingLines.map(outcomeOf))}`);
    }
    for (const pending of pendingLines) {
      if (!/^[0-9a-f]{64}$/.test(pending.statementDigest ?? '')) failures.S98.push(`pending ${pending.id} holds no statement digest`);
      if (Object.hasOwn(pending, 'statementText') || JSON.stringify(pending).includes('uno')) failures.S98.push(`pending ${pending.id} holds statement text`);
    }
    passes.S98 = `each of the 2 writes sent left one pending line, synced before the write, closed by its outcome (committed, rolled-back-count-mismatch), ` +
      `in ${audited.files} owner-only file(s); every line parsed, and each pending line held a SHA-256 digest and no statement text`;

    if (local) {
      const problems = failures['S88/S99'];
      const boundState = async () => Object.fromEntries(Object.entries(rowObjects(await batch(admin, tedious, WRITE_BOUND_STATE))[0]));
      await startClient(boundRegistration, `serving ${WRITE_BOUND_DATABASE} with --write`);
      const bounded = async (sql, expectedRows) => call('write', { sql, expectedRows });
      const expectOutcome = (what, outcome, code, rowCount) => {
        const actual = outcome.isError ? outcome.data?.code : outcome.data?.outcome;
        if (actual !== code || (rowCount !== undefined && outcome.data?.rowCount !== rowCount)) problems.push(`${what}: expected ${code}${rowCount === undefined ? '' : ` of ${rowCount} rows`}, got ${outcome.text}`);
      };
      const expectState = (what, state, fields) => {
        for (const [key, value] of Object.entries(fields)) if (state[key] !== value) problems.push(`${what}: ${key} is ${state[key]}, not ${value}`);
      };

      const start = await boundState();
      expectOutcome('an UPDATE on a table with an AFTER trigger, expectedRows 2', await bounded("UPDATE dbo.tracked SET name = N'x' WHERE id <= 2", 2), 'committed', 2);
      expectState('after the AFTER-trigger UPDATE', await boundState(), { trackedChanged: 2, changeRows: start.changeRows + 4 });
      const afterTrigger = await boundState();
      expectOutcome('the same UPDATE shape on 1 row against expectedRows 2', await bounded("UPDATE dbo.tracked SET name = N'x' WHERE id = 3", 2), 'rolled-back-count-mismatch');
      expectState('after the rolled-back AFTER-trigger UPDATE', await boundState(), { trackedChanged: 2, changeRows: afterTrigger.changeRows, trackedChecksum: afterTrigger.trackedChecksum });

      expectOutcome('a DELETE whose foreign key cascades, expectedRows 1', await bounded('DELETE FROM dbo.parent WHERE id = 1', 1), 'committed', 1);
      expectState('after the cascading DELETE', await boundState(), { parentRows: 2, childRows: 4 });
      expectOutcome('a cascading DELETE of 1 row against expectedRows 2', await bounded('DELETE FROM dbo.parent WHERE id = 2', 2), 'rolled-back-count-mismatch');
      expectState('after the rolled-back cascading DELETE', await boundState(), { parentRows: 2, childRows: 4 });

      const merge = "MERGE INTO dbo.merged AS t USING (VALUES (1, N'x'), (9, N'n9')) AS s (id, name) ON t.id = s.id WHEN MATCHED THEN UPDATE SET name = s.name WHEN NOT MATCHED THEN INSERT (id, name) VALUES (s.id, s.name);";
      const beforeMerge = await boundState();
      expectOutcome('a MERGE that updates 1 row and inserts 1 against expectedRows 1', await bounded(merge, 1), 'rolled-back-count-mismatch');
      expectState('after the rolled-back MERGE', await boundState(), { mergedRows: beforeMerge.mergedRows, mergedChecksum: beforeMerge.mergedChecksum });
      expectOutcome('the same MERGE against expectedRows 2, its actions counted together', await bounded(merge, 2), 'committed', 2);
      expectState('after the MERGE', await boundState(), { mergedRows: 3 });

      expectOutcome('an INSERT ... VALUES, the bound placed after INSERT, expectedRows 1', await bounded('INSERT INTO dbo.guarded (id) VALUES (5)', 1), 'committed', 1);
      await batch(admin, tedious, `USE [${WRITE_BOUND_DATABASE}];`);
      await batch(admin, tedious, 'CREATE TRIGGER dbo.guarded_instead ON dbo.guarded INSTEAD OF INSERT AS SET NOCOUNT ON;');
      await batch(admin, tedious, 'USE [master];');
      expectOutcome('an INSERT while the database holds an enabled INSTEAD OF INSERT trigger', await bounded('INSERT INTO dbo.guarded (id) VALUES (1)', 1), 'refused');
      expectState('after the refused INSERT', await boundState(), { guardedRows: 1 });
      await batch(admin, tedious, `USE [${WRITE_BOUND_DATABASE}];`);
      await batch(admin, tedious, 'DROP TRIGGER dbo.guarded_instead;');
      await batch(admin, tedious, 'USE [master];');

      const killed = bounded("UPDATE dbo.slow SET name = N'k' WHERE id = 1", 1);
      const writer = await poll(
        async () => rowObjects(await batch(admin, tedious, `SELECT r.session_id AS spid FROM sys.dm_exec_requests AS r JOIN sys.dm_exec_sessions AS s ON s.session_id = r.session_id WHERE s.login_name = N'${WRITER}' AND r.wait_type = N'WAITFOR';`))[0]?.spid,
        (spid) => spid !== undefined,
        { timeoutMs: 15_000 },
      );
      if (writer === undefined) problems.push('the write held in its trigger never showed in the server request list');
      else await batch(admin, tedious, `KILL ${Number(writer)};`);
      expectOutcome('a write whose session is killed while its batch runs', await killed, 'unknown');
      expectState('after the killed write', await boundState(), { slowName: 's1' });
      await checkNoOpenTransaction(problems, 'the write-bound checks');
      await stopClient();

      const boundAudit = auditLines(auditDir).lines;
      const killedPending = boundAudit.filter((line) => line.type === 'pending' && line.environment === WRITE_BOUND_DATABASE).at(-1);
      const killedOutcome = boundAudit.find((line) => line.type === 'outcome' && line.pendingId === killedPending?.id)?.outcome;
      if (killedOutcome !== 'unknown') problems.push(`the killed write's audit outcome is ${killedOutcome}, not unknown`);

      await startClient(unapprovedRegistration, `serving ${WRITE_BOUND_DATABASE} with --write --no-approval`);
      const beforeUnapproved = await boundState();
      const unapproved = await client.request('tools/call', { name: 'write', arguments: { sql: "UPDATE dbo.tracked SET name = N'u' WHERE id = 3", expectedRows: 1 } });
      const unapprovedText = unapproved.result?.content?.[0]?.text ?? '';
      if (unapproved.result?.structuredContent?.code !== 'refused' || !/linked server/.test(unapprovedText)) {
        problems.push(`a write without approval while the server has the linked server lnk: expected refused, got ${unapprovedText || JSON.stringify(unapproved.error)}`);
      }
      expectState('after the refused write without approval', await boundState(), { trackedChanged: beforeUnapproved.trackedChanged, trackedChecksum: beforeUnapproved.trackedChecksum });
      await checkNoOpenTransaction(problems, 'the write without approval');
      await stopClient();
      passes['S88/S99'] ='on a table with an AFTER trigger, a parent whose foreign key cascades, and a two-action MERGE, each write committed with a count ' +
        'equal to the rows its target changed (trigger and cascade rows uncounted), and each wrong expectedRows rolled back with the tables unchanged; ' +
        'an INSERT ... VALUES committed with the bound after INSERT; an INSERT while an INSTEAD OF INSERT trigger was enabled was refused with nothing inserted; a write whose session was killed in its trigger ' +
        'returned unknown, its audit outcome was unknown, and the row was unchanged; a write from a --no-approval registration while the linked server lnk exists was refused with the table unchanged';
    }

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

    if (local) {
      const state = async () => JSON.stringify(rowObjects(await batch(admin, tedious, SCRIPTS_STATE))[0]);
      const on = (environment) => (scriptText) => ({ scriptText, environment, database: SCRIPTS_DATABASE });
      const [a, b] = [on(SCRIPTS_A), on(SCRIPTS_B)];
      const outcomeOf = (result) => (result.isError ? result.data?.code : result.data?.outcome);
      await startClient(scriptRegistration, `serving ${SCRIPTS_A} and ${SCRIPTS_B} with --write`);
      if (JSON.parse(await state()).brokerEnabled !== 1) failures.S101.push('Service Broker is off in the script database, so the SEND cases prove nothing');
      /** A dry run, with the script database's state read as sa before and after it. */
      const dryUnchanged = async (problems, label, scriptText) => {
        const before = await state();
        const result = await call('script_dry_run', a(scriptText));
        const after = await state();
        if (after !== before) problems.push(`${label}: the database changed across the dry run: ${before} -> ${after}`);
        await checkNoOpenTransaction(problems, label);
        return result;
      };
      const HANDLE = 'DECLARE @h uniqueidentifier = (SELECT TOP (1) conversation_handle FROM sys.conversation_endpoints);';
      const refusedShapes = [
        ['top level: SEND after ROLLBACK', `${HANDLE} BEGIN TRAN; ROLLBACK; SEND ON CONVERSATION @h (N'x');`],
        ['nested: SEND after ROLLBACK inside IF ... BEGIN ... END', `${HANDLE} IF 1 = 1 BEGIN BEGIN TRAN; ROLLBACK; SEND ON CONVERSATION @h (N'x'); END`],
        ['widening END: a write after END CATCH', "BEGIN TRY BEGIN TRAN; UPDATE dbo.sx SET name = N'w' WHERE id = 1; COMMIT; END TRY BEGIN CATCH ROLLBACK; END CATCH; UPDATE dbo.sx SET name = N'after' WHERE id = 2;"],
        ['widening BEGIN: a write in a bare block after ROLLBACK', "BEGIN TRAN; ROLLBACK; BEGIN UPDATE dbo.sx SET name = N'b' WHERE id = 2; END"],
        ['widening ELSE: a write in the ELSE branch of COMMIT', "BEGIN TRAN; IF @@ERROR = 0 COMMIT ELSE UPDATE dbo.sx SET name = N'e' WHERE id = 2;"],
        ['widening IF: a write an IF wraps after ROLLBACK', "BEGIN TRAN; ROLLBACK; IF 1 = 1 UPDATE dbo.sx SET name = N'i' WHERE id = 2;"],
      ];
      for (const [label, text] of refusedShapes) {
        const result = await dryUnchanged(failures.S101, label, text);
        if (result.data?.code !== 'script-refused') failures.S101.push(`${label}: not refused before it ran: ${result.text}`);
      }
      const moduleCase = await dryUnchanged(failures.S101, 'a call to a procedure holding COMMIT', "UPDATE dbo.sx SET name = N'm' WHERE id = 2;\nEXEC dbo.sx_commits;");
      if (moduleCase.data?.code !== 'refused' || !/holds its own transaction control/.test(moduleCase.text)) failures.S101.push(`a call to a procedure holding COMMIT was not refused by the module check: ${moduleCase.text}`);
      const inDatabase = (sql) => batch(admin, tedious, `EXEC [${SCRIPTS_DATABASE}].sys.sp_executesql N'${sql.replaceAll("'", "''")}';`);
      const disabledTrigger = [
        "CREATE TRIGGER dbo.sx_parent_guard ON dbo.sx_parent AFTER UPDATE AS ROLLBACK; INSERT dbo.sx_log (sx_id) VALUES (99);",
        'DISABLE TRIGGER dbo.sx_parent_guard ON dbo.sx_parent;',
      ];
      const calleeShapes = [
        ['a synonym for a procedure that commits twice', 'EXEC dbo.sx_alias;', []],
        ['a procedure that calls a procedure that commits twice', 'EXEC dbo.sx_outer;', []],
        ['a call to a procedure the database does not hold', 'EXEC dbo.sx_missing;', []],
        ['a procedure that calls a procedure in another database', 'EXEC dbo.sx_cross;', []],
        ['a disabled trigger the script enables, whose ROLLBACK precedes a write', 'ENABLE TRIGGER dbo.sx_parent_guard ON dbo.sx_parent;\nUPDATE dbo.sx_parent SET id = id WHERE id = 1;', disabledTrigger],
      ];
      for (const [label, text, setup] of calleeShapes) {
        for (const sql of setup) await inDatabase(sql);
        const result = await dryUnchanged(failures.S101, label, text);
        if (result.data?.code !== 'refused' || !/module check refused the script before it ran/.test(result.text)) failures.S101.push(`${label}: not refused by the module check before it ran: ${result.text}`);
        if (setup.length > 0) await inDatabase('DROP TRIGGER dbo.sx_parent_guard;');
      }
      const crossCall = await dryUnchanged(
        failures.S101,
        'a call into another database beside a same-named procedure the script creates',
        "CREATE PROCEDURE dbo.sx_shared AS RETURN 0;\nGO\nUPDATE dbo.sx SET name = N'x' WHERE id = 2;\nEXEC other.dbo.sx_shared;\n",
      );
      if (crossCall.data?.code !== 'script-refused' || !/cross-database-call/.test(crossCall.text)) failures.S101.push(`a call into another database was not refused before it ran: ${crossCall.text}`);
      await batch(admin, tedious, 'CREATE TRIGGER sx_server_guard ON ALL SERVER FOR CREATE_TABLE AS IF 1 = 0 ROLLBACK;');
      const serverTrigger = await dryUnchanged(failures.S101, 'a server-level trigger holding ROLLBACK', 'CREATE TABLE dbo.sx_server_case (id int NOT NULL);');
      await batch(admin, tedious, 'DROP TRIGGER sx_server_guard ON ALL SERVER;');
      if (serverTrigger.data?.code !== 'refused' || !/module check refused the script before it ran/.test(serverTrigger.text)) {
        failures.S101.push(`a server-level trigger holding ROLLBACK did not refuse the script before it ran: ${serverTrigger.text}`);
      }
      const identity = async () => rowObjects(await batch(admin, tedious, `SELECT CAST(IDENT_CURRENT(N'${SCRIPTS_DATABASE}.dbo.sx_log') AS bigint) AS seed;`))[0].seed;
      const seedBefore = await identity();
      const reseed = await dryUnchanged(failures.S101, 'DBCC CHECKIDENT RESEED', "DBCC CHECKIDENT ('dbo.sx_log', RESEED, 1000);");
      const seedAfter = await identity();
      if (outcomeOf(reseed) !== 'rolled-back' || seedAfter !== seedBefore) failures.S101.push(`DBCC CHECKIDENT RESEED: ended ${outcomeOf(reseed)}, identity ${seedBefore} -> ${seedAfter}: ${reseed.text}`);
      const runShapes = [
        ['the widened TRY and CATCH shape that commits', "BEGIN TRY BEGIN TRAN; UPDATE dbo.sx SET name = N'c' WHERE id = 1; COMMIT; END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; THROW; END CATCH", 'rolled-back'],
        ['the widened CATCH path, which rolls back to zero and rethrows', "BEGIN TRY BEGIN TRAN; UPDATE dbo.sx SET name = N'c' WHERE id = 1; SELECT 1 / 0; COMMIT; END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; THROW; END CATCH", 'unknown'],
        ['a COMMIT the script matches with its own BEGIN TRAN', "BEGIN TRAN; UPDATE dbo.sx SET name = N'k' WHERE id = 1; COMMIT;", 'rolled-back'],
        ['a ROLLBACK that ends a batch', "UPDATE dbo.sx SET name = N'r' WHERE id = 1; IF 1 = 1 ROLLBACK;", 'unknown'],
        ['an error in batch 2 of 3', "UPDATE dbo.sx SET name = N'x1' WHERE id = 1;\nGO\nUPDATE dbo.sx SET name = 1 / 0 WHERE id = 2;\nGO\nUPDATE dbo.sx SET name = N'x3' WHERE id = 3;\n", 'unknown'],
        ['DDL and DML', "CREATE TABLE dbo.sx_new (id int NOT NULL);\nGO\nINSERT INTO dbo.sx_new (id) VALUES (1);\nUPDATE dbo.sx SET name = N'd' WHERE id = 1;\n", 'rolled-back'],
        ['two BEGIN TRAN an IF skips, then two COMMIT', "IF 1 = 0 BEGIN TRAN; IF 1 = 0 BEGIN TRAN; UPDATE dbo.sx SET name = N'f1' WHERE id = 2; COMMIT; COMMIT;", 'unknown'],
        [
          'an error before two BEGIN TRAN in TRY, then two COMMIT in CATCH',
          "SET XACT_ABORT OFF; BEGIN TRY UPDATE dbo.sx SET name = N'f2' WHERE id = 2; SELECT 1 / 0; BEGIN TRAN; BEGIN TRAN; END TRY BEGIN CATCH COMMIT; COMMIT; END CATCH",
          'unknown',
        ],
      ];
      for (const [label, text, expected] of runShapes) {
        const result = await dryUnchanged(failures.S101, label, text);
        if (outcomeOf(result) !== expected) failures.S101.push(`${label}: ended ${outcomeOf(result)}, not ${expected}: ${result.text}`);
      }
      const laterWrite = `${HANDLE} UPDATE dbo.sx SET name = N'l2' WHERE id = 2; SEND ON CONVERSATION @h (N'x');\n`;
      const afterCommit = await dryUnchanged(
        failures.S101,
        'a write and a SEND in the batch after a committing batch',
        `BEGIN TRAN; UPDATE dbo.sx SET name = N'l1' WHERE id = 1; COMMIT;\nGO\nSET NOCOUNT ON; ${laterWrite}`,
      );
      const laterRecords = Object.values(afterCommit.data?.batches?.[1]?.records ?? {}).reduce((sum, n) => sum + n, 0);
      if (outcomeOf(afterCommit) !== 'rolled-back' || !(laterRecords > 0)) {
        failures.S101.push(`a write and a SEND after a committing batch: ended ${outcomeOf(afterCommit)} with ${laterRecords} log records in batch 2, not rolled-back with some: ${afterCommit.text}`);
      }
      const afterRollback = await dryUnchanged(failures.S101, 'a batch that rolls back to 0 before a write and a SEND', `UPDATE dbo.sx SET name = N'r1' WHERE id = 1; ROLLBACK;\nGO\n${laterWrite}`);
      if (outcomeOf(afterRollback) !== 'unknown' || !/batch 1 left @@TRANCOUNT at 0, below the runner's 2 levels/.test(afterRollback.text)) {
        failures.S101.push(`a batch that rolled back to 0 did not end the run before the next batch: ${afterRollback.text}`);
      }
      passes.S101 = `${refusedShapes.length} shapes with a state change after COMMIT or ROLLBACK (top level and nested SEND on a live dialog, one per widening) were refused before they ran, ` +
        `a script calling a procedure that holds COMMIT and ${calleeShapes.length} scripts reaching transaction control the one-level read missed (a synonym, a procedure two levels down, ` +
        'a disabled trigger the script enables, a procedure the database does not hold, a procedure calling into another database) and a server-level trigger holding ROLLBACK ' +
        'were refused by the module check before any batch, a call into another database beside a same-named procedure the script creates was refused before it ran, ' +
        `a dry run of DBCC CHECKIDENT RESEED rolled back with the identity seed unchanged (${seedAfter}), ` +
        `and ${runShapes.length} accepted scripts (the widened TRY and CATCH shape on both paths, a matched COMMIT, a ROLLBACK ending a batch, an error in batch 2 of 3, DDL and DML, ` +
        'two COMMIT past BEGIN TRAN an IF or an error skipped) ' +
        `and a write and a SEND in the batch after a committing batch (ran, ${laterRecords} log records in batch 2, rolled-back) and after a batch that rolled back to 0 ` +
        '(unknown, the run ended before batch 2 was sent) ' +
        'left the script database, its queue and the transmission queue as sa read them before each dry run, with no plugin transaction open after';

      const s100Text = "UPDATE dbo.sx SET name = N'a' WHERE id = 3;";
      const s100Before = await state();
      const dryA = await call('script_dry_run', a(s100Text));
      const crossed = await call('script_commit', { ...b(s100Text), token: dryA.data?.token ?? 'none' });
      if (crossed.data?.code !== 'script-token-mismatch') failures.S100.push(`a commit on ${SCRIPTS_B} with ${SCRIPTS_A}'s token was not refused as a mismatch: ${crossed.text}`);
      if ((await state()) !== s100Before) failures.S100.push('the database changed across the dry run on A and the refused commit on B');
      passes.S100 = `a dry run on ${SCRIPTS_A} issued a token that a commit naming ${SCRIPTS_B} was refused with script-token-mismatch, and the database stayed as it was`;

      const timed = async (text) => {
        const started = Date.now();
        const result = await call('script_dry_run', a(text));
        await checkNoOpenTransaction(failures.S102, text.split('\n')[0]);
        return { result, ms: Date.now() - started };
      };
      const overhead = (await timed('SELECT 1;')).ms;
      const slack = overhead + 500;
      const batchCase = await timed("WAITFOR DELAY '00:00:10';");
      if (outcomeOf(batchCase.result) !== 'unknown' || batchCase.result.data?.timedOut !== true && !/time limit/.test(batchCase.result.text)) {
        failures.S102.push(`a batch past batchTimeoutMs did not end by its time limit: ${batchCase.result.text}`);
      }
      if (batchCase.ms < SCRIPT_LIMITS.batchTimeoutMs || batchCase.ms > SCRIPT_LIMITS.batchTimeoutMs + slack) failures.S102.push(`the batch timeout call took ${batchCase.ms} ms`);
      const totalCase = await timed(Array(4).fill("WAITFOR DELAY '00:00:01.200';").join('\nGO\n'));
      if (outcomeOf(totalCase.result) !== 'unknown') failures.S102.push(`a run past totalMs did not end unknown: ${totalCase.result.text}`);
      if (totalCase.ms > SCRIPT_LIMITS.totalMs + slack) failures.S102.push(`the total bound call took ${totalCase.ms} ms`);
      await batch(admin, tedious, `BEGIN TRANSACTION; UPDATE ${SCRIPTS_DATABASE}.dbo.sx SET name = name WHERE id = 3;`);
      const lockCase = await timed("UPDATE dbo.sx SET name = N'l' WHERE id = 3;");
      await batch(admin, tedious, 'ROLLBACK TRANSACTION;');
      if (outcomeOf(lockCase.result) !== 'unknown' || !/Lock request time out/i.test(lockCase.result.text)) failures.S102.push(`a blocked lock wait did not end with error 1222: ${lockCase.result.text}`);
      passes.S102 = `limits ${JSON.stringify(SCRIPT_LIMITS)}, bounds checked with ${slack} ms of slack (a one-statement dry run took ${overhead} ms, plus 500): ` +
        `a WAITFOR batch ended by its batch timeout after ${batchCase.ms} ms (timeout plus cancel and probes ${batchCase.ms - SCRIPT_LIMITS.batchTimeoutMs} ms), ` +
        `four 1.2 s batches ended by the total bound after ${totalCase.ms} ms, a blocked UPDATE ended with error 1222 after ${lockCase.ms} ms, ` +
        'each unknown, with no plugin transaction open after any';

      for (const nocount of ['OFF', 'ON']) {
        const text = `SET NOCOUNT ${nocount}; UPDATE dbo.sx SET name = N'n${nocount}' WHERE id <= 2;`;
        const dry = await call('script_dry_run', a(text));
        await batch(admin, tedious, `INSERT INTO ${SCRIPTS_DATABASE}.dbo.sx (id, name) VALUES (0, N'z');`);
        const before = await state();
        const commit = await call('script_commit', { ...a(text), token: dry.data?.token ?? 'none' });
        if (commit.data?.code !== 'rolled-back-signature-mismatch' || !/"dry":\{"batches"/.test(commit.text) || !/"commit":\{"batches"/.test(commit.text)) {
          failures['P10 sanity'].push(`NOCOUNT ${nocount}: a row added between dry run and commit did not end rolled-back-signature-mismatch with both signatures: ${commit.text}`);
        }
        if ((await state()) !== before) failures['P10 sanity'].push(`NOCOUNT ${nocount}: the mismatched commit changed the database`);
        await batch(admin, tedious, `DELETE FROM ${SCRIPTS_DATABASE}.dbo.sx WHERE id = 0;`);
        await checkNoOpenTransaction(failures['P10 sanity'], `the NOCOUNT ${nocount} mismatch`);
      }
      passes['P10 sanity'] = 'every dry run above left the database unchanged, and a row added between a dry run and its commit made the commit roll back with ' +
        'rolled-back-signature-mismatch and both signatures, once under SET NOCOUNT OFF and once under ON';

      const d26 = [];
      let advisories = 0;
      const d26Cases = [
        ['triggers', "UPDATE dbo.sx SET name = N'trg' WHERE id = 1;", 'committed'],
        ['cascades', 'DELETE FROM dbo.sx_parent WHERE id = 1;', 'committed'],
        ['LOB values', "UPDATE dbo.sx_lob SET body = REPLICATE(CAST(N'x' AS nvarchar(max)), 100000) WHERE id = 1;", 'rolled-back-signature-mismatch'],
        ['minimally logged operations', 'SELECT TOP (500) o.object_id INTO dbo.sx_copy FROM sys.all_objects AS o;', 'committed'],
        ['result-set shapes', "SELECT id, name FROM dbo.sx ORDER BY id;\nUPDATE dbo.sx SET name = N'shape' WHERE id = 2;", 'committed'],
        ['error-free completion', "UPDATE dbo.sx SET name = N'e1' WHERE id = 3;\nGO\nUPDATE dbo.sx SET name = N'e2' WHERE id = 3;\n", 'committed'],
      ];
      for (const [label, text, expected] of d26Cases) {
        const dry = await call('script_dry_run', a(text));
        const commit = dry.isError ? dry : await call('script_commit', { ...a(text), token: dry.data.token });
        advisories += commit.data?.advisory?.length ?? 0;
        d26.push(`${label}=${dry.isError ? `dry run ${outcomeOf(dry)}` : outcomeOf(commit)}`);
        if (dry.isError || outcomeOf(commit) !== expected) failures.D26.push(`${label}: not ${expected}: ${commit.text}`);
        await checkNoOpenTransaction(failures.D26, label);
      }
      d26.push(`log bytes advisory=${advisories} advisory entries, none decided a match`);
      passes.D26 = `a dry run then its commit with no change between: ${d26.join('; ')}`;
      await stopClient();
    }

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
