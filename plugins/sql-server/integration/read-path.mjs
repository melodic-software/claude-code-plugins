import { spawn, spawnSync } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { chmodSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createInterface } from 'node:readline';
import { fileURLToPath } from 'node:url';
import { checkStatement } from '../src/features/read/statement.mjs';
import { WRITE_NOT_OPTED_IN } from '../src/kernel/policy/refusals.mjs';
import { REQUIRES_USER_INTERACTION } from '../src/kernel/policy/tool-registry.mjs';
import { APP_NAME } from '../src/kernel/session/session.mjs';
import {
  LOGIN_COUNT,
  OUT_OF_SCOPE_REFUSAL,
  SECOND_ENVIRONMENT_DATABASE,
  fingerprintQuery,
  fixtureBatches,
  parseTarget,
  secondEnvironmentBatches,
} from './target.mjs';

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

// The read reject list refuses @@OPTIONS and @@TRANCOUNT, and sys.dm_exec_sessions has no column for
// XACT_ABORT or IMPLICIT_TRANSACTIONS
// (https://learn.microsoft.com/en-us/sql/relational-databases/system-dynamic-management-views/sys-dm-exec-sessions-transact-sql),
// so this probe checks the settings that view holds, and OPTIONS_PROBE checks the other two through a
// local environment whose reads skip the reject list.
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

async function itemRows(admin, tedious) {
  const { rows } = await batch(admin, tedious, 'SELECT id, name FROM app.dbo.items ORDER BY id;');
  return JSON.stringify(rows);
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

  return { request, notify: (method, params = {}) => send({ method, params }), stop, transcript };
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
  const failures = { 'S1/S2': [], S4: [], S5: [], S6: [], S7: [], ...(local ? { 'B1/S140': [] } : {}) };
  const passes = {};
  const saPassword = newPassword();
  const readerPassword = newPassword();
  const writerPassword = newPassword();
  const container = `sql-server-read-path-${randomBytes(4).toString('hex')}`;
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
    for (const sql of [...fixtureBatches(target, principals), ...(local ? secondEnvironmentBatches(principals) : [])]) {
      await batch(admin, tedious, sql);
    }
    const before = await fingerprint(admin, tedious, target);
    if (before.itemRows !== 3 || (local && before.ledgerRows !== 1)) throw new SetupError(`the fixtures are not in place: ${JSON.stringify(before)}`);

    const configPath = join(dir, 'config.json');
    writeFileSync(configPath, `${JSON.stringify({
      schemaVersion: 1,
      defaults: { requestTimeoutMs: 20_000, lockTimeoutMs: LOCK_TIMEOUT_MS },
      environments: {
        [target.kind]: {
          server: endpoint.server,
          ...(local ? { port: endpoint.port } : {}),
          databases: ['app'],
          auth: { type: 'sql-login', user: { env: 'SQL_READ_PATH_USER' }, password: { env: 'SQL_READ_PATH_PASSWORD' } },
          write: {
            auth: { type: 'sql-login', user: { env: 'SQL_WRITE_PATH_USER' }, password: { env: 'SQL_WRITE_PATH_PASSWORD' } },
          },
        },
        ...(local ? {
          [SECOND_ENVIRONMENT_DATABASE]: {
            server: endpoint.server,
            port: endpoint.port,
            databases: [SECOND_ENVIRONMENT_DATABASE],
            auth: { type: 'sql-login', user: { env: 'SQL_READ_PATH_USER' }, password: { env: 'SQL_READ_PATH_PASSWORD' } },
          },
          [LAB_ENVIRONMENT]: {
            server: '127.0.0.1',
            port: endpoint.port,
            databases: ['app'],
            local: true,
            expect: { serverName: (await batch(admin, tedious, 'SELECT @@SERVERNAME;')).rows[0][0] },
            read: { validate: false },
            auth: { type: 'sql-login', user: { env: 'SQL_READ_PATH_USER' }, password: { env: 'SQL_READ_PATH_PASSWORD' } },
          },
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
    const labRegistration = { ...registration, args: [join(PLUGIN_ROOT, 'src', 'launch.mjs'), '--config', configPath, '--environment', LAB_ENVIRONMENT] };
    writeFileSync(registrationPath, `${JSON.stringify({
      mcpServers: {
        'sql-server-read-path': registration,
        'sql-server-write-path': writeRegistration,
        'sql-server-two-environments': twoEnvironments,
        'sql-server-lab': labRegistration,
      },
    }, null, 2)}\n`);

    const serverEnv = {
      ...process.env,
      SQL_READ_PATH_USER: READER,
      SQL_READ_PATH_PASSWORD: readerPassword,
      SQL_WRITE_PATH_USER: WRITER,
      SQL_WRITE_PATH_PASSWORD: writerPassword,
      ...(local ? { NODE_EXTRA_CA_CERTS: cert } : {}),
    };
    const transcripts = [];
    async function startClient(serverRegistration, label) {
      client = startServer(serverRegistration, serverEnv);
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
    for (const tool of firstList.result.tools) {
      if (tool.name === 'write' && flag(tool) !== true) failures.S4.push(`write does not carry _meta["${REQUIRES_USER_INTERACTION}"]: true`);
      if (tool.name !== 'write' && flag(tool) !== undefined) failures.S4.push(`${tool.name} carries _meta["${REQUIRES_USER_INTERACTION}"]`);
    }
    if (!firstList.result.tools.some((tool) => tool.name === 'write')) failures.S4.push('tools/list does not list write');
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
    if (!mismatch.isError || !mismatch.text.includes('rolled back: the statement affected 3 rows, not the expected 1')) {
      failures.S4.push(`the write affecting 3 rows against expectedRows 1 did not roll back with a tool error: ${mismatch.text}`);
    }
    const afterMismatch = await itemRows(admin, tedious);
    if (afterMismatch !== expectedItems) failures.S4.push(`after the rolled-back write dbo.items held ${afterMismatch}, not ${expectedItems}`);
    for (const change of changed(committedState, await fingerprint(admin, tedious, target))) failures.S4.push(`the rolled-back write changed the database: ${change}`);
    await checkNoOpenTransaction(failures.S4, 'the rolled-back write');
    passes.S4 = `write carries _meta["${REQUIRES_USER_INTERACTION}"]: true and the other tools do not; without --write it refused the call ` +
      `and the database stayed unchanged; with --write, query still ran as ${READER}, a write affecting the expected 1 row committed, ` +
      'a write affecting 3 rows against expectedRows 1 rolled back with a tool error and left the table unchanged, ' +
      'and no plugin session held a transaction after either';
    await stopClient();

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
    }

    const secrets = [...(local ? [saPassword] : []), readerPassword, writerPassword];
    const scanned = [configPath, registrationPath, ...(local ? [conf] : []), ...pluginFiles(PLUGIN_ROOT)];
    for (const file of scanned) {
      const text = readFileSync(file, 'utf8');
      if (secrets.some((secret) => text.includes(secret))) failures.S6.push(`${file} holds a password`);
    }
    for (const transcript of transcripts) {
      for (const [stream, text] of Object.entries(transcript)) {
        if (secrets.some((secret) => text.includes(secret))) failures.S6.push(`the server's ${stream} holds a password`);
      }
    }
    passes.S6 = `no password appears in the ${scanned.length} plugin, config and registration files or in either server's output`;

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
