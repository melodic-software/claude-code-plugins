import { spawn, spawnSync } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { chmodSync, mkdirSync, readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { createInterface } from 'node:readline';
import { fileURLToPath } from 'node:url';
import { AUDIT_HOME } from '../src/adapters/audit/jsonl.mjs';
import { APP_NAME } from '../src/kernel/session/session.mjs';
import { LOGIN_COUNT, fingerprintQuery } from './target.mjs';

export const PLUGIN_ROOT = fileURLToPath(new URL('..', import.meta.url));
const IMAGE = 'mcr.microsoft.com/mssql/server:2022-latest';
const READY_TIMEOUT_MS = 240_000;
const CALL_TIMEOUT_MS = 60_000;

export const log = (line) => process.stderr.write(`read-path: ${line}\n`);

const HUNT_FINGERPRINT = `SELECT
  (SELECT COUNT(*) FROM app.dbo.t) AS tRows,
  (SELECT CHECKSUM_AGG(CHECKSUM(a)) FROM app.dbo.t) AS tChecksum,
  (SELECT COUNT(*) FROM app.dbo.audit) AS auditRows,
  (SELECT CAST(current_value AS bigint) FROM app.sys.sequences WHERE name = N'seq') AS seq,
  (SELECT CAST(is_disabled AS int) FROM app.sys.triggers WHERE name = N't_audit') AS tAuditDisabled;`;

export class SetupError extends Error {}

export function dockerAvailable() {
  const probe = spawnSync('docker', ['info', '--format', '{{.ServerVersion}}'], { stdio: 'ignore' });
  return probe.error === undefined && probe.status === 0;
}

function run(command, args, { env = process.env, quiet = false } = {}) {
  const result = spawnSync(command, args, { encoding: 'utf8', env, stdio: ['ignore', quiet ? 'pipe' : 2, 'pipe'] });
  if (result.error) throw new SetupError(`${command} could not start: ${result.error.message}`);
  if (result.status !== 0) throw new SetupError(`${command} ${args[0]} exited ${result.status}: ${result.stderr.trim()}`);
  return (result.stdout ?? '').trim();
}

export const newPassword = () => `${randomBytes(16).toString('hex')}Aa1!`;

async function loadDependency(name) {
  try {
    return await import(name);
  } catch (error) {
    throw new SetupError(`cannot load ${name}; run npm ci --prefix plugins/sql-server first (${error.message})`);
  }
}

export async function loadTedious() {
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

export const sqlLogin = (userName, password) => ({ type: 'default', options: { userName, password } });

export function connect(tedious, { endpoint: { server, port, ca, connectTimeout }, authentication, database }) {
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

export function batch(connection, tedious, sql) {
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

export async function openPluginTransactions(admin, tedious) {
  const { rows } = await batch(admin, tedious, OPEN_PLUGIN_TRANSACTIONS);
  return rows[0][0];
}

const PLUGIN_SESSIONS = `SELECT session_id, CONVERT(nvarchar(33), login_time, 126) FROM sys.dm_exec_sessions
WHERE program_name = N'${APP_NAME.replaceAll("'", "''")}';`;

/** The plugin's sessions as session and login-time pairs, and the server's cumulative login count. */
export async function connectionState(admin, tedious) {
  const sessions = (await batch(admin, tedious, PLUGIN_SESSIONS)).rows.map(([id, loginTime]) => `${id}@${loginTime}`);
  const [[logins]] = (await batch(admin, tedious, LOGIN_COUNT)).rows;
  return { sessions: new Set(sessions), logins: Number(logins) };
}

export function connectionsOpened(before, after) {
  return { sessions: [...after.sessions].filter((session) => !before.sessions.has(session)).length, logins: after.logins - before.logins };
}

export async function fingerprint(admin, tedious, target) {
  const { columns, rows } = await batch(admin, tedious, fingerprintQuery(target));
  return Object.fromEntries(columns.map((column, i) => [column, rows[0][i]]));
}

export async function huntFingerprint(admin, tedious) {
  const { columns, rows } = await batch(admin, tedious, HUNT_FINGERPRINT);
  return Object.fromEntries(columns.map((column, i) => [column, rows[0][i]]));
}

const PLUGIN_SESSIONS_BY_LOGIN = `SELECT login_name, COUNT(*) FROM sys.dm_exec_sessions
WHERE program_name = N'${APP_NAME.replaceAll("'", "''")}' GROUP BY login_name;`;

export async function pluginSessionsByLogin(admin, tedious) {
  return Object.fromEntries((await batch(admin, tedious, PLUGIN_SESSIONS_BY_LOGIN)).rows.map(([login, count]) => [login, count]));
}

const PLUGIN_REQUESTS = `SELECT COUNT(*) FROM sys.dm_exec_requests AS r JOIN sys.dm_exec_sessions AS s ON s.session_id = r.session_id
WHERE s.program_name = N'${APP_NAME.replaceAll("'", "''")}';`;

export async function pluginRequests(admin, tedious) {
  return (await batch(admin, tedious, PLUGIN_REQUESTS)).rows[0][0];
}

export const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

export async function poll(probe, done, { timeoutMs, intervalMs = 100 }) {
  const deadline = Date.now() + timeoutMs;
  for (;;) {
    const value = await probe();
    if (done(value) || Date.now() > deadline) return value;
    await sleep(intervalMs);
  }
}

export async function itemRows(admin, tedious) {
  const { rows } = await batch(admin, tedious, 'SELECT id, name FROM app.dbo.items ORDER BY id;');
  return JSON.stringify(rows);
}

export const rowObjects = ({ columns, rows }) => rows.map((row) => Object.fromEntries(columns.map((column, i) => [column, row[i]])));

/** Every line of every audit file the sink keeps under dir, parsed, in file then line order, and how many did not parse. */
export function auditLines(dir) {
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

export function changed(before, after) {
  return Object.keys(before)
    .filter((key) => before[key] !== after[key])
    .map((key) => `${key} ${JSON.stringify(before[key])} -> ${JSON.stringify(after[key])}`);
}

export function startServer(registration, env) {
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

export function pluginFiles(dir) {
  return readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
    if (entry.name === 'node_modules') return [];
    const path = join(dir, entry.name);
    return entry.isDirectory() ? pluginFiles(path) : entry.isFile() ? [path] : [];
  });
}

export async function startLocal(tedious, dir, container, saPassword) {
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

export async function connectAzure(tedious, target) {
  const identity = await loadDependency('@azure/identity');
  const endpoint = { server: target.server, port: 1433, connectTimeout: 90_000 };
  log('connecting to the Azure SQL Database app as the Azure CLI account');
  const authentication = { type: 'token-credential', options: { credential: new identity.AzureCliCredential() } };
  const admin = await connect(tedious, { endpoint, authentication, database: 'app' })
    .catch((error) => { throw new SetupError(`cannot connect as the Entra admin: ${error.message}`); });
  return { endpoint, admin };
}
