#!/usr/bin/env node
import { execFileSync, spawn } from 'node:child_process';
import { randomBytes, randomInt } from 'node:crypto';
import { mkdtempSync, readFileSync, rmSync, mkdirSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:net';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { parseArgs } from 'node:util';
import { systemClock } from '../src/adapters/clock/system.mjs';
import { createTediousDriver } from '../src/adapters/driver/tedious.mjs';
import { DEFAULT_LIMITS, IDLE_TIMEOUT_MS, POOL_MAX } from '../src/kernel/config/defaults.mjs';
import { APP_NAME } from '../src/kernel/session/session.mjs';
import { createTediousExecutor } from '../src/main.mjs';

const PLUGIN_ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const SELF = fileURLToPath(import.meta.url);
const GIT_REF = /^[A-Za-z0-9][A-Za-z0-9._/~^-]*$/;
const OLD_ARM_PATHS = [
  'plugins/sql-server/src',
  'plugins/sql-server/package.json',
  'plugins/sql-server/package-lock.json',
  'plugins/sql-server/.claude-plugin/plugin.json',
  'plugins/sql-server/schemas',
];
const ENVIRONMENT_NAMES = ['alpha', 'beta', 'gamma', 'delta'];
const HINTS = Object.freeze({ maxDop: 1, maxGrantPercent: 5 });
const ARM_CALLS = 50;
const ARM_BLOCK = 10;
const MICRO_CALLS = 20_000;
const DEFAULT_IMAGE = 'mcr.microsoft.com/mssql/server:2025-CU10-ubuntu-24.04';
const DEFAULT_DOC = join(PLUGIN_ROOT, 'reference', 'read-safety-measurement.md');
const START = '<!-- BEGIN GENERATED: measure-read-safety-results. Run node plugins/sql-server/scripts/measure-read-safety.mjs -->';
const END = '<!-- END GENERATED: measure-read-safety-results -->';
const RETIRED = ['<!-- measure-read-safety:results:start -->', '<!-- measure-read-safety:results:end -->'];
const DB = 'measure';
const ROWS = 200_000;
const LOCKED_ID = 150_000;
const READER_USER = 'measure_reader';
const BASELINE_APP = 'measure-baseline';
const WRITER_APP = 'measure-writer';
const READER_AUTH = { type: 'sql-login', user: { env: 'MEASURE_SQL_USER' }, password: { env: 'MEASURE_SQL_PASSWORD' } };
const SCAN = 'SELECT MAX(LEN(payload)) AS longest FROM dbo.items;';

const sleep = (ms) => new Promise((done) => setTimeout(done, ms));
const now = () => performance.now();
const password = () => `Aa1!${randomBytes(18).toString('base64url')}`;
const hasMarkers = (text) => text.includes(START) && text.includes(END);

async function failureOf(fn) {
  try {
    await fn();
  } catch (error) {
    return error;
  }
}

const role = (program) => (program === APP_NAME ? 'agent' : program === WRITER_APP ? 'writer' : program ? 'other' : 'system');
const blockerOf = (session, blocking, program) =>
  blocking < 0 ? `unidentified (${blocking})` : blocking === session ? 'same session' : role(program);
const waitClass = (type) => (type?.startsWith('LCK_') ? 'lock' : 'other');

async function tediousModule() {
  const module = await import('tedious');
  return module.default ?? module;
}

async function trustingDriver() {
  const tedious = await tediousModule();
  class Connection extends tedious.Connection {
    constructor(config) {
      super({ ...config, options: { ...config.options, trustServerCertificate: true } });
    }
  }
  return { ...tedious, Connection };
}

/** The S137 old arm: the plugin's source at the --old-ref commit with its own dependencies, never a second worktree. */
function prepareOldArm(root, ref) {
  console.error(`extracting ${ref} into ${root}`);
  const top = execFileSync('git', ['-C', PLUGIN_ROOT, 'rev-parse', '--show-toplevel'], { encoding: 'utf8' }).trim();
  const commit = execFileSync('git', ['-C', top, 'rev-parse', '--verify', `${ref}^{commit}`], { encoding: 'utf8' }).trim();
  const archive = execFileSync('git', ['-C', top, 'archive', commit, ...OLD_ARM_PATHS], { maxBuffer: 256 * 1024 * 1024 });
  execFileSync('tar', ['-x', '-f', '-', '-C', root], { input: archive, stdio: ['pipe', 'ignore', 'pipe'] });
  const prefix = join(root, 'plugins', 'sql-server');
  // npm is a .cmd shim on Windows: https://nodejs.org/api/child_process.html#spawning-bat-and-cmd-files-on-windows
  const windows = process.platform === 'win32';
  execFileSync(windows ? `npm ci --prefix "${prefix}"` : 'npm', windows ? [] : ['ci', '--prefix', prefix],
    { shell: windows, timeout: 600_000, stdio: ['ignore', 'ignore', 'pipe'] });
}

async function loadOldArm(root) {
  const src = join(root, 'plugins', 'sql-server', 'src');
  const load = (path) => import(pathToFileURL(join(src, ...path.split('/'))).href);
  const [main, registration] = await Promise.all([load('main.mjs'), load('kernel/config/registration.mjs')]);
  return { createTediousExecutor: main.createTediousExecutor, createServer: main.createServer, bindAllowList: registration.bindAllowList };
}

function docker(args, env = process.env) {
  return execFileSync('docker', args, { encoding: 'utf8', env, stdio: ['ignore', 'pipe', 'pipe'] }).trim();
}

function freePort() {
  return new Promise((done, fail) => {
    const server = createServer();
    server.once('error', fail);
    server.listen(0, '127.0.0.1', () => {
      const { port } = server.address();
      server.close(() => done(port));
    });
  });
}

async function measure() {
  const { values } = parseArgs({
    options: { image: { type: 'string' }, doc: { type: 'string' }, runs: { type: 'string' }, 'old-ref': { type: 'string' }, 'old-root': { type: 'string' } },
  });
  const image = values.image ?? DEFAULT_IMAGE;
  const docPath = resolve(values.doc ?? DEFAULT_DOC);
  const runs = Number(values.runs ?? 3);
  if (!Number.isInteger(runs) || runs < 1) throw new Error('--runs takes a whole number of at least 1');
  const doc = readFileSync(docPath, 'utf8');
  if (!hasMarkers(doc)) {
    const retired = RETIRED.filter((marker) => doc.includes(marker));
    if (retired.length > 0) {
      throw new Error(`${docPath} carries the retired results markers ${retired.join(' and ')}; replace them with ${START} and ${END}`);
    }
    throw new Error(`${docPath} has no results markers`);
  }
  const oldRef = values['old-ref'];
  if (oldRef === undefined || !GIT_REF.test(oldRef)) {
    throw new Error('--old-ref is required: the commit whose server the per-call overhead row compares against, such as the one before the per-environment pools');
  }

  const name = `sql-server-measure-${randomBytes(4).toString('hex')}`;
  const work = mkdtempSync(join(tmpdir(), 'sql-server-measure-'));
  const ownsOldRoot = values['old-root'] === undefined;
  const oldRoot = ownsOldRoot ? mkdtempSync(join(tmpdir(), 'sql-server-measure-old-')) : resolve(values['old-root']);
  let started = false;
  const cleanup = () => {
    if (started) {
      try {
        docker(['rm', '-f', name]);
      } catch {}
      started = false;
    }
    rmSync(work, { recursive: true, force: true });
    if (ownsOldRoot) rmSync(oldRoot, { recursive: true, force: true });
  };
  for (const signal of ['SIGINT', 'SIGTERM']) {
    process.once(signal, () => {
      cleanup();
      process.exit(130);
    });
  }

  try {
    if (ownsOldRoot) prepareOldArm(oldRoot, oldRef);
    const old = { ...(await loadOldArm(oldRoot)), ref: oldRef };
    const sa = password();
    const reader = password();
    const port = await freePort();
    console.log(`container: ${name}`);
    console.error(`starting ${name} from ${image} on 127.0.0.1:${port}`);
    started = true;
    docker(
      ['run', '-d', '--name', name, '--memory', '2g', '-e', 'ACCEPT_EULA=Y', '-e', 'MSSQL_SA_PASSWORD', '-e', 'MSSQL_MEMORY_LIMIT_MB=1536',
        '-p', `127.0.0.1:${port}:1433`, image],
      { ...process.env, MSSQL_SA_PASSWORD: sa },
    );
    const digest = docker(['image', 'inspect', '--format', '{{index .RepoDigests 0}}', image]);
    const lab = await Lab.open({ port, sa, reader });
    const lines = await runAll(lab, { image, digest, port, reader, work, runs, old });
    await lab.close();

    const current = readFileSync(docPath, 'utf8');
    if (!hasMarkers(current)) throw new Error(`${docPath} lost its results markers during the run`);
    const block = `${START}\n${lines.join('\n')}\n${END}`;
    const updated = current.slice(0, current.indexOf(START)) + block + current.slice(current.indexOf(END) + END.length);
    writeFileSync(docPath, updated);
    console.log(lines.join('\n'));
    console.error(`wrote the results to ${docPath}`);
    return 0;
  } catch (error) {
    console.error(`measure-read-safety: ${error.stack ?? error}`);
    return 1;
  } finally {
    cleanup();
  }
}

class Lab {
  static async open({ port, sa, reader }) {
    const lab = new Lab(await tediousModule(), port, sa, reader);
    const deadline = Date.now() + 180_000;
    for (;;) {
      try {
        lab.admin = await lab.connect({ appName: 'measure-admin' });
        break;
      } catch (error) {
        if (Date.now() > deadline) throw new Error(`SQL Server did not accept a login within 180 s: ${error.message}`);
        await sleep(2_000);
      }
    }
    return lab;
  }

  constructor(tedious, port, sa, reader) {
    Object.assign(this, { tedious, port, sa, reader });
  }

  connect({ appName, database = 'master', user = 'sa', pass = this.sa } = {}) {
    const connection = new this.tedious.Connection({
      server: '127.0.0.1',
      authentication: { type: 'default', options: { userName: user, password: pass } },
      options: { port: this.port, database, appName, encrypt: true, trustServerCertificate: true, requestTimeout: 0,
        rowCollectionOnRequestCompletion: false, useColumnNames: false },
    });
    return new Promise((done, fail) => connection.connect((error) => (error ? fail(error) : done(connection))));
  }

  connectReader() {
    return this.connect({ appName: BASELINE_APP, database: DB, user: READER_USER, pass: this.reader });
  }

  run(connection, sql) {
    return new Promise((done, fail) => {
      const rows = [];
      const request = new this.tedious.Request(sql, (error) => (error ? fail(error) : done(rows)));
      request.on('row', (columns) => rows.push(columns.map((column) => column.value)));
      connection.execSqlBatch(request);
    });
  }

  sql(sql) {
    return this.run(this.admin, sql);
  }

  async openTransactions(program) {
    let count;
    for (let i = 0; i < 20; i += 1) {
      [[count]] = await this.sql(`SELECT COUNT(*) FROM sys.dm_tran_session_transactions AS t
        JOIN sys.dm_exec_sessions AS s ON s.session_id = t.session_id WHERE s.program_name = N'${program}';`);
      if (count === 0) break;
      await sleep(100);
    }
    return count;
  }

  async holdRowLock(id = LOCKED_ID) {
    const writer = await this.connect({ appName: WRITER_APP, database: DB });
    await this.run(writer, `BEGIN TRAN; UPDATE dbo.items SET payload = REPLICATE(N'y', 100) WHERE id = ${id};`);
    let released = false;
    return async () => {
      if (released) return;
      released = true;
      await this.run(writer, 'ROLLBACK;');
      writer.close();
    };
  }

  sampler(programs, intervalMs = 100) {
    const list = programs.map((program) => `N'${program}'`).join(', ');
    const samples = [];
    const pairs = new Map();
    let stop = false;
    const done = (async () => {
      const connection = await this.connect({ appName: 'measure-sampler' });
      while (!stop) {
        const [[sessions, lockWaits, tableLocks]] = await this.run(connection, `SELECT
          (SELECT COUNT(*) FROM sys.dm_exec_sessions WHERE program_name = N'${APP_NAME}'),
          (SELECT COUNT(*) FROM sys.dm_exec_requests AS r JOIN sys.dm_exec_sessions AS s ON s.session_id = r.session_id
             WHERE s.program_name IN (${list}) AND r.wait_type LIKE N'LCK%'),
          (SELECT COUNT(*) FROM sys.dm_tran_locks AS l JOIN sys.dm_exec_sessions AS s ON s.session_id = l.request_session_id
             WHERE s.program_name = N'${APP_NAME}' AND l.resource_type = N'OBJECT' AND l.request_mode IN (N'S', N'X')
               AND l.request_status = N'GRANT' AND l.resource_database_id = DB_ID(N'${DB}'));`);
        const waits = await this.run(connection, `SELECT ws.program_name, w.session_id, w.blocking_session_id,
            bs.program_name, w.wait_type, w.wait_duration_ms,
            CASE WHEN EXISTS (SELECT 1 FROM sys.dm_os_waiting_tasks AS b
              WHERE b.session_id = w.blocking_session_id AND b.blocking_session_id > 0
                AND b.blocking_session_id <> b.session_id) THEN 1 ELSE 0 END
          FROM sys.dm_os_waiting_tasks AS w
          JOIN sys.dm_exec_sessions AS ws ON ws.session_id = w.session_id
          LEFT JOIN sys.dm_exec_sessions AS bs ON bs.session_id = w.blocking_session_id
          WHERE ws.program_name IN (${list}) AND w.blocking_session_id IS NOT NULL AND w.blocking_session_id <> 0;`);
        const seen = new Map();
        for (const [waiterProgram, session, blocking, blockerProgram, waitType, waitMs, blockerWaiting] of waits) {
          const key = [role(waiterProgram), blockerOf(session, blocking, blockerProgram), waitClass(waitType), blockerWaiting ? 'yes' : 'no'].join('|');
          seen.set(key, (seen.get(key) ?? 0) + 1);
          const pair = pairs.get(key) ?? { peak: 0, longestMs: 0, types: new Set() };
          pair.longestMs = Math.max(pair.longestMs, Number(waitMs));
          pair.types.add(waitType);
          pairs.set(key, pair);
        }
        for (const [key, count] of seen) pairs.get(key).peak = Math.max(pairs.get(key).peak, count);
        samples.push({ sessions, lockWaits, tableLocks });
        await sleep(intervalMs);
      }
      connection.close();
    })().catch((error) => error);
    return async () => {
      stop = true;
      const failure = await done;
      if (failure) throw failure;
      return {
        sessions: Math.max(0, ...samples.map((s) => s.sessions)),
        lockWaits: samples.filter((s) => s.lockWaits > 0).length,
        tableLocks: Math.max(0, ...samples.map((s) => s.tableLocks)),
        pairs: [...pairs].map(([key, pair]) => {
          const [waiter, blocker, wait, blockerWaiting] = key.split('|');
          return { waiter, blocker, wait, blockerWaiting, peak: pair.peak, longestMs: pair.longestMs, types: [...pair.types].sort() };
        }),
      };
    };
  }

  close() {
    this.admin.close();
  }
}

function registration(lab, limits) {
  return {
    environment: 'local',
    server: '127.0.0.1',
    port: lab.port,
    databases: [DB],
    auth: READER_AUTH,
    limits,
  };
}

async function executorFor(lab, limits, options = {}) {
  return createTediousExecutor(registration(lab, limits), {
    driver: await trustingDriver(),
    env: { MEASURE_SQL_USER: READER_USER, MEASURE_SQL_PASSWORD: lab.reader },
    ...options,
  });
}

const outcome = (error) => {
  if (!error) return 'returned';
  if (error.number === 1222 || error.code === 'lock-timeout') return 'lock timeout (error 1222)';
  if (/request timeout/.test(error.message)) return 'request timeout';
  if (error.code === 'ECANCEL') return 'cancelled';
  return `error: ${String(error.message).split('\n')[0]}`;
};

async function blockedRead(lab, limits, holdMs) {
  const release = await lab.holdRowLock();
  const stopSampler = lab.sampler([APP_NAME]);
  const releaser = setTimeout(release, holdMs);
  const executor = await executorFor(lab, limits);
  const began = now();
  const error = await failureOf(() => executor.query({ database: DB, sql: SCAN }));
  const blockedMs = Math.round(now() - began);
  clearTimeout(releaser);
  await release();
  const open = await lab.openTransactions(APP_NAME);
  await executor.close();
  const sample = await stopSampler();
  return { blockedMs, outcome: outcome(error), lockWaits: sample.lockWaits, open };
}

async function keptOpenAfterCancel(lab, xactAbort) {
  const release = await lab.holdRowLock();
  const connection = await lab.connectReader();
  const cancel = setTimeout(() => connection.cancel(), 2_000);
  const began = now();
  const error = await failureOf(() => lab.run(connection, `SET XACT_ABORT ${xactAbort ? 'ON' : 'OFF'}; BEGIN TRAN; ${SCAN}`));
  const blockedMs = Math.round(now() - began);
  clearTimeout(cancel);
  await release();
  const open = await lab.openTransactions(BASELINE_APP);
  connection.close();
  return { blockedMs, outcome: outcome(error), open };
}

async function openedTransaction(lab, viaExecutor) {
  const sql = 'BEGIN TRAN; SELECT TOP (1) id FROM dbo.items;';
  if (!viaExecutor) {
    const connection = await lab.connectReader();
    const error = await failureOf(() => lab.run(connection, sql));
    const open = await lab.openTransactions(BASELINE_APP);
    connection.close();
    await lab.openTransactions(BASELINE_APP);
    return { outcome: outcome(error), open };
  }
  const executor = await executorFor(lab, DEFAULT_LIMITS);
  const error = await failureOf(() => executor.query({ database: DB, sql }));
  const open = await lab.openTransactions(APP_NAME);
  await executor.close();
  return { outcome: outcome(error), open };
}

async function writerWaitUnder(lab, level, holdMs) {
  const reader = await lab.connectReader();
  await lab.run(reader, `SET TRANSACTION ISOLATION LEVEL ${level}; BEGIN TRAN; SELECT COUNT(*) FROM dbo.items WHERE id <= 1000;`);
  const writer = await lab.connect({ appName: WRITER_APP, database: DB });
  let committed;
  const commit = setTimeout(() => {
    committed = lab.run(reader, 'COMMIT;');
  }, holdMs);
  const began = now();
  await lab.run(writer, `SET LOCK_TIMEOUT -1; UPDATE dbo.items SET payload = payload + N'' WHERE id = 500;`);
  const waitedMs = Math.round(now() - began);
  clearTimeout(commit);
  await (committed ?? lab.run(reader, 'COMMIT;'));
  reader.close();
  writer.close();
  return waitedMs;
}

async function cappedRead(lab, rowCap) {
  const executor = await executorFor(lab, { ...DEFAULT_LIMITS, requestTimeoutMs: 600_000, rowCap });
  const began = now();
  const result = await executor.query({ database: DB, sql: 'SELECT id, payload FROM dbo.items ORDER BY id;' });
  const ms = Math.round(now() - began);
  const open = await lab.openTransactions(APP_NAME);
  await executor.close();
  return { ms, rows: result.rowCount, truncated: result.truncated, open };
}

async function guardOverhead(lab) {
  const executor = await executorFor(lab, DEFAULT_LIMITS);
  const raw = await lab.connectReader();
  const time = async (fn, n = 50) => {
    await fn();
    const began = now();
    for (let i = 0; i < n; i += 1) await fn();
    return (now() - began) / n;
  };
  const viaExecutor = await time(() => executor.query({ database: DB, sql: 'SELECT 1 AS one;' }));
  const viaRaw = await time(() => lab.run(raw, 'SELECT 1 AS one;'));
  await executor.close();
  raw.close();
  return { viaExecutor: viaExecutor.toFixed(2), viaRaw: viaRaw.toFixed(2) };
}

function serverProcess({ config, cwd, reader, calls, sql, children, environments = ['local'] }) {
  const launch = environments.flatMap((environment) => ['--environment', environment]);
  const child = spawn(process.execPath, [SELF, '--serve', '--config', config, ...launch], {
    cwd,
    env: { ...process.env, MEASURE_SQL_USER: READER_USER, MEASURE_SQL_PASSWORD: reader },
    stdio: ['pipe', 'pipe', 'pipe'],
  });
  children.push(child);
  let stderr = '';
  child.stderr.on('data', (chunk) => {
    stderr += chunk;
  });
  const pending = new Map();
  let buffer = '';
  child.stdout.on('data', (chunk) => {
    buffer += chunk;
    let newline;
    while ((newline = buffer.indexOf('\n')) >= 0) {
      const message = JSON.parse(buffer.slice(0, newline));
      buffer = buffer.slice(newline + 1);
      pending.get(message.id)?.(message);
    }
  });
  const exited = new Promise((done) => child.once('exit', done));
  const send = (id, method, params) =>
    new Promise((done) => {
      pending.set(id, done);
      child.stdin.write(`${JSON.stringify({ jsonrpc: '2.0', id, method, params })}\n`);
    });
  return (async () => {
    await send(0, 'initialize', { protocolVersion: '2025-06-18', capabilities: {}, clientInfo: { name: 'measure', version: '1' } });
    const targets = environments.flatMap((environment) => Array.from({ length: calls }, () => environment));
    const latencies = await Promise.all(
      targets.map(async (environment, i) => {
        const began = now();
        const args = environments.length > 1 ? { sql, environment } : { sql };
        const response = await send(i + 1, 'tools/call', { name: 'query', arguments: args });
        if (response.error || response.result?.isError) {
          throw new Error(`a query call failed: ${JSON.stringify(response.error ?? response.result.content)} ${stderr}`);
        }
        return now() - began;
      }),
    );
    child.stdin.end();
    await exited;
    return latencies;
  })();
}

function writeConfig(lab, work, environments, limits) {
  const cwd = join(work, 'cwd');
  const configDir = join(work, 'config');
  mkdirSync(cwd, { recursive: true });
  mkdirSync(configDir, { recursive: true });
  const config = join(configDir, 'config.json');
  const entry = { server: '127.0.0.1', port: lab.port, databases: [DB], auth: READER_AUTH, ...(limits ? { limits } : {}) };
  writeFileSync(config, JSON.stringify({
    schemaVersion: 1,
    environments: Object.fromEntries(environments.map((environment) => [environment, entry])),
  }));
  return { cwd, config };
}

async function topology(lab, { work, reader }, { processes, environments = ['local'] }) {
  const { cwd, config } = writeConfig(lab, work, environments);
  const sql = 'SELECT COUNT_BIG(*) AS n FROM dbo.items AS a CROSS JOIN (SELECT TOP (40) id FROM dbo.items) AS b WHERE (a.id + b.id) % 7 = 0;';

  const writer = await lab.connect({ appName: WRITER_APP, database: DB });
  let writing = true;
  const writes = [];
  let writerError;
  const writerLoop = (async () => {
    while (writing) {
      const began = now();
      await lab.run(writer, `UPDATE dbo.items SET payload = payload + N'' WHERE id = ${randomInt(1, ROWS + 1)};`);
      writes.push(now() - began);
      await sleep(20);
    }
  })().catch((error) => {
    writerError = error;
  });
  const stopSampler = lab.sampler([APP_NAME, WRITER_APP], 50);
  const children = [];
  const began = now();
  let latencies;
  let wallMs;
  let sample;
  try {
    latencies = (
      await Promise.all(Array.from({ length: processes }, () => serverProcess({ config, cwd, reader, calls: 4, sql, children, environments })))
    ).flat();
    wallMs = Math.round(now() - began);
  } finally {
    for (const child of children) if (child.exitCode === null && child.signalCode === null) child.kill();
    writing = false;
    sample = await stopSampler();
    await writerLoop;
    writer.close();
  }
  if (writerError) throw writerError;
  latencies.sort((a, b) => a - b);
  return {
    processes,
    environments: environments.length,
    calls: latencies.length,
    peakSessions: sample.sessions,
    pairs: sample.pairs,
    tableLocks: sample.tableLocks,
    open: await lab.openTransactions(APP_NAME),
    medianMs: Math.round(latencies[Math.floor(latencies.length / 2)]),
    maxMs: Math.round(latencies.at(-1)),
    wallMs,
    writerMaxMs: Math.round(Math.max(...writes)),
  };
}

const SHOWPLAN = 'http://schemas.microsoft.com/sqlserver/2004/07/showplan';
const GRANT_SAMPLE = `SELECT g.session_id, g.dop, g.requested_memory_kb, g.granted_memory_kb, g.required_memory_kb, g.ideal_memory_kb,
    p.max_memory_kb,
    x.query_plan.value('declare namespace sp="${SHOWPLAN}"; (//sp:MemoryGrantInfo/@MaxQueryMemory)[1]', 'bigint')
  FROM sys.dm_exec_query_memory_grants AS g
  JOIN sys.dm_exec_sessions AS s ON s.session_id = g.session_id
  LEFT JOIN sys.dm_resource_governor_resource_pools AS p ON p.pool_id = g.pool_id
  OUTER APPLY sys.dm_exec_query_statistics_xml(g.session_id) AS x
  WHERE s.program_name = N'${APP_NAME}';`;

/** A parallel sort whose grant runs past the hinted cap; the alias makes each arm and run its own statement text. */
const grantQuery = (alias) => `SELECT COUNT(*) AS ${alias} FROM (SELECT ROW_NUMBER() OVER (ORDER BY a.payload DESC, a.id, v.n) AS rn
  FROM dbo.items AS a CROSS JOIN (VALUES (1), (2), (3), (4)) AS v(n)) AS x WHERE x.rn % 2 = 0;`;

const grantCap = (poolMaxKb) => Math.ceil((HINTS.maxGrantPercent / 100) * poolMaxKb);

/** Every in-flight memory grant of the agent sessions while one query call runs through a server process. */
async function grantsDuring(lab, { work, reader }, { limits, sql }) {
  const { cwd, config } = writeConfig(lab, work, ['local'], limits);
  const connection = await lab.connect({ appName: 'measure-grants' });
  const samples = [];
  let stop = false;
  const sampling = (async () => {
    while (!stop) {
      samples.push(...(await lab.run(connection, GRANT_SAMPLE)));
      await sleep(20);
    }
  })().catch((error) => error);
  const children = [];
  try {
    await serverProcess({ config, cwd, reader, calls: 1, sql, children });
  } finally {
    for (const child of children) if (child.exitCode === null && child.signalCode === null) child.kill();
    stop = true;
  }
  const failure = await sampling;
  connection.close();
  if (failure) throw failure;
  const n = (value) => (value === null || value === undefined ? null : Number(value));
  return samples.map(([, dop, requested, granted, required, ideal, poolMaxKb, maxQueryMemory]) => ({
    dop: n(dop), requested: n(requested), granted: n(granted), required: n(required), ideal: n(ideal),
    poolMaxKb: n(poolMaxKb), maxQueryMemory: n(maxQueryMemory),
  }));
}

function grantRow(run, arm, samples) {
  const max = (key) => (samples.length === 0 ? null : Math.max(...samples.map((s) => s[key] ?? 0)));
  const poolMaxKb = max('poolMaxKb');
  const maxQueryMemory = samples.find((s) => s.maxQueryMemory !== null)?.maxQueryMemory ?? null;
  return {
    run, arm, samples: samples.length, dop: max('dop'), requested: max('requested'), granted: max('granted'),
    required: max('required'), ideal: max('ideal'), poolMaxKb, cap: poolMaxKb === null ? null : grantCap(poolMaxKb), maxQueryMemory,
  };
}

const withinHints = (s) => s.dop <= HINTS.maxDop && s.requested <= Math.max(s.required, grantCap(s.poolMaxKb));
const pastHints = (s) => s.dop > 1 && s.requested > grantCap(s.poolMaxKb);

const mean = (values) => values.reduce((sum, value) => sum + value, 0) / values.length;

/** S137 live arms: SELECT 1 through the old executor and through the new server's tools/call, each on its own pooled connection. */
async function overheadArms(lab, old) {
  const sql = 'SELECT 1 AS one;';
  const driver = await trustingDriver();
  const env = { MEASURE_SQL_USER: READER_USER, MEASURE_SQL_PASSWORD: lab.reader };
  const oldExecutor = old.createTediousExecutor(registration(lab, DEFAULT_LIMITS), { driver, env });
  const { createServer: createMcpServer } = await import('../src/main.mjs');
  const { bindAllowList } = await import('../src/kernel/config/registration.mjs');
  const config = { schemaVersion: 1, environments: { local: { server: '127.0.0.1', port: lab.port, databases: [DB], auth: READER_AUTH } } };
  const binding = bindAllowList(config, ['local']).get('local');
  const newExecutor = createTediousExecutor(binding, { driver, env });
  const server = createMcpServer({ state: { write: false, environments: new Map([['local', { binding, executor: newExecutor }]]) }, clock: systemClock });
  let id = 0;
  const arms = {
    old: async () => {
      await oldExecutor.query({ database: DB, sql });
    },
    new: async () => {
      id += 1;
      const response = await server.handle({ jsonrpc: '2.0', id, method: 'tools/call', params: { name: 'query', arguments: { sql } } });
      if (response.error || response.result?.isError) throw new Error(`the new arm's call failed: ${JSON.stringify(response.error ?? response.result.content)}`);
    },
  };
  await arms.old();
  await arms.new();
  return {
    async run(index) {
      const elapsed = { old: [], new: [] };
      for (let block = 0; block < ARM_CALLS / ARM_BLOCK; block += 1) {
        const order = (block + index) % 2 === 0 ? ['old', 'new'] : ['new', 'old'];
        for (const arm of order) {
          for (let i = 0; i < ARM_BLOCK; i += 1) {
            const began = now();
            await arms[arm]();
            elapsed[arm].push(now() - began);
          }
        }
      }
      return { old: mean(elapsed.old), new: mean(elapsed.new) };
    },
    async close() {
      await oldExecutor.close();
      await newExecutor.close();
    },
  };
}

/** S137 pure-module arm: each tree's tools/call path over an executor that does no I/O, in microseconds per call. */
async function microbenchmark(old) {
  const { createServer: createMcpServer } = await import('../src/main.mjs');
  const { bindAllowList } = await import('../src/kernel/config/registration.mjs');
  const config = { schemaVersion: 1, environments: { local: { server: '127.0.0.1', port: 1433, databases: [DB], auth: READER_AUTH } } };
  const executor = { query: async () => ({ columns: ['one'], rows: [[1]], rowCount: 1, truncated: false }) };
  const serverOf = (create, bind) => {
    const binding = bind(config, ['local']).get('local');
    return create({ state: { write: false, environments: new Map([['local', { binding, executor }]]) }, clock: systemClock });
  };
  const servers = { old: serverOf(old.createServer, old.bindAllowList), new: serverOf(createMcpServer, bindAllowList) };
  const message = (id) => ({ jsonrpc: '2.0', id, method: 'tools/call', params: { name: 'query', arguments: { sql: 'SELECT 1 AS one;' } } });
  const time = async (server) => {
    for (let i = 0; i < 1_000; i += 1) await server.handle(message(i));
    const began = now();
    for (let i = 0; i < MICRO_CALLS; i += 1) {
      const response = await server.handle(message(i));
      if (response.result?.isError) throw new Error(`a microbenchmark call failed: ${JSON.stringify(response.result.content)}`);
    }
    return ((now() - began) * 1_000) / MICRO_CALLS;
  };
  const results = { old: [], new: [] };
  for (let round = 0; round < 4; round += 1) {
    for (const arm of round % 2 === 0 ? ['old', 'new'] : ['new', 'old']) results[arm].push(await time(servers[arm]));
  }
  return { old: mean(results.old), new: mean(results.new), rounds: results };
}

async function setup(lab) {
  await lab.sql(`CREATE DATABASE ${DB};`);
  await lab.sql(`CREATE LOGIN ${READER_USER} WITH PASSWORD = N'${lab.reader}', CHECK_POLICY = OFF;`);
  await lab.sql(`USE ${DB};
    CREATE TABLE dbo.items (id int NOT NULL PRIMARY KEY, payload nvarchar(400) NOT NULL);
    WITH n AS (SELECT TOP (${ROWS}) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS id FROM sys.all_objects AS a CROSS JOIN sys.all_objects AS b)
    INSERT dbo.items (id, payload) SELECT id, REPLICATE(N'x', 100) FROM n;
    CREATE USER ${READER_USER} FOR LOGIN ${READER_USER};
    ALTER ROLE db_datareader ADD MEMBER ${READER_USER};
    USE master;`);
  const [[version]] = await lab.sql("SELECT CAST(SERVERPROPERTY('ProductVersion') AS nvarchar(64)) + N' ' + CAST(SERVERPROPERTY('Edition') AS nvarchar(128));");
  const [[rcsi, adr, optimized]] = await lab.sql(`SELECT is_read_committed_snapshot_on, is_accelerated_database_recovery_on,
    CAST(DATABASEPROPERTYEX(N'${DB}', 'IsOptimizedLockingOn') AS int) FROM sys.databases WHERE name = N'${DB}';`);
  return { version, rcsi: Number(rcsi), adr: Number(adr), optimized: Number(optimized ?? 0) };
}

async function runAll(lab, { image, digest, reader, work, runs, old }) {
  const env = await setup(lab);
  const out = [];
  const date = new Date().toISOString().slice(0, 10);
  const row = (...cells) => out.push(`| ${cells.join(' | ')} |`);
  const NO_TIMEOUT = 600_000;
  const HOLD = 8_000;

  out.push(`Run on ${date} by \`scripts/measure-read-safety.mjs\` against \`${image}\``);
  out.push(`(\`${digest.split('@')[1] ?? digest}\`), SQL Server ${env.version}, in a container capped at 2 GB.`);
  out.push(`Database \`${DB}\`: ${ROWS} rows; READ_COMMITTED_SNAPSHOT ${env.rcsi ? 'on' : 'off'},`);
  out.push(`accelerated database recovery ${env.adr ? 'on' : 'off'}, optimized locking ${env.optimized ? 'on' : 'off'}.`);
  out.push(`Reads run as \`${READER_USER}\`, a member of \`db_datareader\` only.`);

  console.error('read controls under a held row lock');
  out.push('', `### Read controls while a writer holds a row lock for ${HOLD} ms`, '');
  row('Reader', 'Lock timeout (ms)', 'Request timeout (ms)', 'Outcome', 'Blocked (ms)', 'Lock-wait samples', 'Open transactions after');
  row('---', '---', '---', '---', '---', '---', '---');
  const none = await blockedRead(lab, { ...DEFAULT_LIMITS, lockTimeoutMs: -1, requestTimeoutMs: NO_TIMEOUT }, HOLD);
  row('executor, no lock or request timeout', '-1', 'none', none.outcome, none.blockedMs, none.lockWaits, none.open);
  for (const lockTimeoutMs of [500, 1_000, 2_000, 5_000]) {
    const r = await blockedRead(lab, { ...DEFAULT_LIMITS, lockTimeoutMs, requestTimeoutMs: NO_TIMEOUT }, HOLD);
    row('executor, lock timeout only', lockTimeoutMs, 'none', r.outcome, r.blockedMs, r.lockWaits, r.open);
  }
  for (const requestTimeoutMs of [1_000, 3_000]) {
    const r = await blockedRead(lab, { ...DEFAULT_LIMITS, lockTimeoutMs: -1, requestTimeoutMs }, HOLD);
    row('executor, request timeout only', '-1', requestTimeoutMs, r.outcome, r.blockedMs, r.lockWaits, r.open);
  }
  for (const xactAbort of [false, true]) {
    const r = await keptOpenAfterCancel(lab, xactAbort);
    row(`raw session in BEGIN TRAN, XACT_ABORT ${xactAbort ? 'ON' : 'OFF'}, cancelled at 2000 ms, kept open`, '-1', '2000 (client cancel)', r.outcome, r.blockedMs, '-', r.open);
  }

  console.error('transaction left open by the statement');
  out.push('', '### A statement that opens a transaction (sent past the reject list)', '');
  row('Reader', 'Outcome', 'Open transactions after');
  row('---', '---', '---');
  const rawOpen = await openedTransaction(lab, false);
  row('raw session, connection kept', rawOpen.outcome, rawOpen.open);
  const execOpen = await openedTransaction(lab, true);
  row('executor (statement fails with error 266, connection discarded)', execOpen.outcome, execOpen.open);

  console.error('isolation');
  out.push('', '### Pinned isolation: writer wait on a reader transaction held 3000 ms', '');
  row('Reader isolation', 'Writer waited (ms)');
  row('---', '---');
  for (const level of ['READ COMMITTED', 'REPEATABLE READ', 'SERIALIZABLE']) row(level, await writerWaitUnder(lab, level, 3_000));

  console.error('row cap');
  out.push('', `### Row cap: \`SELECT id, payload\` over ${ROWS} rows, no contention`, '');
  row('Row cap', 'Rows returned', 'Truncated', 'Call (ms)', 'Open transactions after');
  row('---', '---', '---', '---', '---');
  for (const rowCap of [100, 1_000, 10_000, ROWS + 1]) {
    const r = await cappedRead(lab, rowCap);
    row(rowCap > ROWS ? 'none' : rowCap, r.rows, r.truncated, r.ms, r.open);
  }

  const overhead = await guardOverhead(lab);
  out.push('', `Guard overhead: a \`SELECT 1\` averages ${overhead.viaExecutor} ms through the executor (guard batch, statement,`);
  out.push(`\`@@TRANCOUNT\` check) and ${overhead.viaRaw} ms on a raw session, over 50 calls on a pooled connection.`);

  console.error('forced timeouts at the shipped defaults');
  const d = DEFAULT_LIMITS;
  out.push('', `### Forced timeouts at the shipped defaults (request ${d.requestTimeoutMs} ms, lock ${d.lockTimeoutMs} ms, row cap ${d.rowCap})`, '');
  const lockForced = await blockedRead(lab, d, d.lockTimeoutMs + 5_000);
  out.push(`- Writer holds a row lock ${d.lockTimeoutMs + 5_000} ms: ${lockForced.outcome} after ${lockForced.blockedMs} ms; open transactions after timeout: ${lockForced.open}`);
  const slow = await executorFor(lab, d);
  const began = now();
  const slowError = await failureOf(() =>
    slow.query({ database: DB, sql: 'SELECT COUNT_BIG(*) AS n FROM dbo.items AS a CROSS JOIN dbo.items AS b WHERE (a.id + b.id) % 7 = 0;' }));
  const slowMs = Math.round(now() - began);
  const slowOpen = await lab.openTransactions(APP_NAME);
  await slow.close();
  out.push(`- A cross join that runs past the request timeout: ${outcome(slowError)} after ${slowMs} ms; open transactions after timeout: ${slowOpen}`);

  console.error('process topology');
  out.push('', `### Process topology: N stdio server processes, 4 concurrent \`query\` calls each, pool max ${POOL_MAX}, idle close ${IDLE_TIMEOUT_MS} ms`, '');
  out.push(`A writer updates one random row in autocommit every 20 ms throughout. The whole table ran ${runs} times.`, '');
  row('Run', 'Processes', 'Calls', 'Peak agent sessions', 'Call median (ms)', 'Call max (ms)', 'Wall (ms)', 'Writer max (ms)', 'Open transactions after');
  row('---', '---', '---', '---', '---', '---', '---', '---', '---');
  const results = [];
  const shared = [];
  for (let run = 1; run <= runs; run += 1) {
    for (const processes of [1, 2, 4, 8]) {
      console.error(`topology run ${run}, ${processes} processes`);
      const t = { run, ...(await topology(lab, { work, reader }, { processes })) };
      results.push(t);
      row(t.run, t.processes, t.calls, t.peakSessions, t.medianMs, t.maxMs, t.wallMs, t.writerMaxMs, t.open);
    }
    for (const k of [1, 2, 4]) {
      console.error(`topology run ${run}, one process serving ${k} environments`);
      shared.push({ run, ...(await topology(lab, { work, reader }, { processes: 1, environments: ENVIRONMENT_NAMES.slice(0, k) })) });
    }
  }
  out.push(...attribution(results, runs));
  out.push(...environmentRows(shared, results, runs));

  console.error('query hints');
  out.push(...(await hintRows(lab, { work, reader }, runs)));

  console.error('per-call overhead, old and new');
  out.push(...(await overheadRows(lab, old, runs)));
  return out;
}

function environmentRows(shared, separate, runs) {
  const d = DEFAULT_LIMITS;
  const out = ['', `### One process serving K environments, 4 concurrent \`query\` calls each, pool max ${POOL_MAX} per environment`, ''];
  out.push('The same writer runs throughout. Each environment has its own pool; the rows ran in the same runs as the table above.', '');
  out.push('| Run | Environments (K) | Calls | Peak agent sessions | K x pool max | Call median (ms) | Call max (ms) | Wall (ms) | Writer max (ms) | Open transactions after |');
  out.push('| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |');
  for (const t of shared) {
    out.push(`| ${t.run} | ${t.environments} | ${t.calls} | ${t.peakSessions} | ${t.environments * POOL_MAX} | ${t.medianMs} | ${t.maxMs} | ${t.wallMs} | ${t.writerMaxMs} | ${t.open} |`);
  }
  const lockTimeouts = shared.flatMap((t) => t.pairs).filter((p) => p.waiter === 'agent' && p.wait === 'lock' && p.longestMs >= d.lockTimeoutMs);
  const wrongPeak = shared.filter((t) => t.peakSessions !== t.environments * POOL_MAX);
  const open = Math.max(0, ...shared.map((t) => t.open));
  out.push('', lockTimeouts.length === 0 && wrongPeak.length === 0 && open === 0
    ? `K-environment check: PASS. Every run's peak agent sessions equal K x pool max, no agent lock wait reached the lock timeout (${d.lockTimeoutMs} ms), every call returned within the request timeout (${d.requestTimeoutMs} ms), and no transaction was left open.`
    : `K-environment check: FAIL. ${wrongPeak.length} row(s) with peak sessions other than K x pool max, ${lockTimeouts.length} agent lock wait(s) at the lock timeout, ${open} open transaction(s).`);
  const median = (values) => [...values].sort((a, b) => a - b)[Math.floor(values.length / 2)];
  const verdicts = [1, 2, 4].map((k) => {
    const kMedian = median(shared.filter((t) => t.environments === k).map((t) => t.writerMaxMs));
    const processMax = Math.max(...separate.filter((t) => t.processes === k).map((t) => t.writerMaxMs));
    return { k, kMedian, processMax, holds: kMedian <= processMax };
  });
  out.push('', `Writer comparison over ${runs} runs (reported, not gated; the gate is a quiet-host rerun): ` +
    verdicts.map((v) => `K=${v.k} median writer max ${v.kMedian} ms against ${v.k} separate processes' largest ${v.processMax} ms (${v.holds ? 'holds' : 'exceeds'})`).join('; ') + '.');
  return out;
}

async function hintRows(lab, ctx, runs) {
  const out = ['', `### Query hints: \`maxDop\` ${HINTS.maxDop} and \`maxGrantPercent\` ${HINTS.maxGrantPercent} against a without-hints baseline`, ''];
  out.push('Each call runs a parallel sort through a server process; `sys.dm_exec_query_memory_grants` is sampled every 20 ms while it runs.');
  out.push('Each arm and run sends its own statement text, so memory-grant and DOP feedback on one cannot shrink another. Cap is');
  out.push('ceil(maxGrantPercent / 100 x the resource pool\'s `max_memory_kb`); `MaxQueryMemory` is read from the in-flight plan.', '');
  out.push('| Run | Arm | Samples | Max dop | Max requested (KB) | Required (KB) | Ideal (KB) | Max granted (KB) | Pool max_memory_kb | Cap (KB) | MaxQueryMemory (KB) |');
  out.push('| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |');
  const hinted = [];
  const baseline = [];
  for (let run = 1; run <= runs; run += 1) {
    const plain = await grantsDuring(lab, ctx, { sql: grantQuery(`baseline_rows_${run}`) });
    const capped = await grantsDuring(lab, ctx, { limits: HINTS, sql: grantQuery(`hinted_rows_${run}`) });
    baseline.push(...plain);
    hinted.push(...capped);
    for (const r of [grantRow(run, 'baseline', plain), grantRow(run, 'hinted', capped)]) {
      const cell = (value) => (value === null ? 'none' : value);
      out.push(`| ${r.run} | ${r.arm} | ${r.samples} | ${cell(r.dop)} | ${cell(r.requested)} | ${cell(r.required)} | ${cell(r.ideal)} | ` +
        `${cell(r.granted)} | ${cell(r.poolMaxKb)} | ${cell(r.cap)} | ${r.maxQueryMemory === null ? 'absent' : r.maxQueryMemory} |`);
    }
  }
  const hintedHold = hinted.length > 0 && hinted.every(withinHints);
  const baselinePast = baseline.some(pastHints);
  out.push('', hintedHold && baselinePast
    ? `Hints check: PASS. All ${hinted.length} hinted samples had dop at most ${HINTS.maxDop} and requested_memory_kb at most max(required_memory_kb, cap); the baseline reached dop above 1 with requested_memory_kb above the cap.`
    : `Hints check: FAIL. Hinted samples within the hints: ${hinted.filter(withinHints).length} of ${hinted.length}; baseline samples past the cap at dop above 1: ${baseline.filter(pastHints).length} of ${baseline.length}.`);
  return out;
}

async function overheadRows(lab, old, runs) {
  const out = ['', '### Per-call overhead: `SELECT 1` through the old executor and through the new server', ''];
  out.push(`Old arm: the executor at ${old.ref}, extracted with git archive into a temporary directory with its own dependencies.`);
  out.push(`New arm: this tree's server handling \`tools/call\` in process. ${ARM_CALLS} calls per arm per run on one pooled connection each, in`);
  out.push(`alternating blocks of ${ARM_BLOCK}. The microbenchmark row runs each tree's \`tools/call\` path over an executor with no I/O, ${MICRO_CALLS} calls a round.`, '');
  out.push('| Run | Old (ms per call) | New (ms per call) | New minus old (ms) |');
  out.push('| --- | --- | --- | --- |');
  const arms = await overheadArms(lab, old);
  const means = [];
  try {
    for (let run = 1; run <= runs; run += 1) {
      const m = await arms.run(run);
      means.push(m);
      out.push(`| ${run} | ${m.old.toFixed(3)} | ${m.new.toFixed(3)} | ${(m.new - m.old).toFixed(3)} |`);
    }
  } finally {
    await arms.close();
  }
  const micro = await microbenchmark(old);
  console.error(`microbenchmark (us per call): old ${micro.rounds.old.map((v) => v.toFixed(2)).join(', ')}; new ${micro.rounds.new.map((v) => v.toFixed(2)).join(', ')}`);
  out.push(`| microbenchmark (us per call, no I/O) | ${micro.old.toFixed(2)} | ${micro.new.toFixed(2)} | ${(micro.new - micro.old).toFixed(2)} |`);
  const olds = means.map((m) => m.old);
  const difference = mean(means.map((m) => m.new)) - mean(olds);
  const spread = Math.max(...olds) - Math.min(...olds);
  out.push('', `Overhead comparison over ${runs} runs (reported, not gated; the gate is a quiet-host rerun): new mean minus old mean ` +
    `${difference.toFixed(3)} ms; largest difference between two old-arm runs ${spread.toFixed(3)} ms (${difference <= spread ? 'within' : 'above'} it).`);
  return out;
}

function attribution(results, runs) {
  const out = ['', '### Waiting tasks in the topology runs, by waiter and blocker', ''];
  out.push(`Sampled every 50 ms from \`sys.dm_os_waiting_tasks\`, for the agent sessions and the writer. A task counts when its`);
  out.push('`blocking_session_id` is set and not 0. Longest wait is the largest `wait_duration_ms` a sample saw, so it can');
  out.push('trail the true wait by up to one sampling interval. Blocker waiting says whether the blocker was itself waiting on');
  out.push('another session at that sample: a request queued behind a waiting one names it as blocker, so such a wait is');
  out.push('not counted as caused by the blocker. A negative `blocking_session_id` (an owner SQL Server cannot name) and a');
  out.push("session's own parallel tasks are classed apart, not as blocking by another session.", '');
  const rows = results.flatMap((t) => t.pairs.map((p) => ({ run: t.run, processes: t.processes, ...p })));
  if (rows.length === 0) {
    out.push('No task of an agent session or the writer waited on another task in any run.');
  } else {
    out.push('| Run | Processes | Waiter | Blocker | Blocker waiting | Wait class | Wait types | Peak waiting tasks | Longest wait (ms) |');
    out.push('| --- | --- | --- | --- | --- | --- | --- | --- | --- |');
    for (const r of rows) {
      out.push(`| ${r.run} | ${r.processes} | ${r.waiter} | ${r.blocker} | ${r.blockerWaiting} | ${r.wait} | ${r.types.join(', ')} | ${r.peak} | ${r.longestMs} |`);
    }
  }

  const max = (values) => Math.max(0, ...values);
  const median = (values) => [...values].sort((a, b) => a - b)[Math.floor(values.length / 2)] ?? 0;
  const writerMax = max(results.map((t) => t.writerMaxMs));
  const tableLocks = max(results.map((t) => t.tableLocks));
  const agentCaused = rows.filter((r) => r.blocker === 'agent' && r.blockerWaiting === 'no');
  const onAgent = rows.filter((r) => r.blocker === 'agent');
  const agentCausedMs = max(agentCaused.map((r) => r.longestMs));
  const onAgentMs = max(onAgent.map((r) => r.longestMs));
  const writerOnAgentMs = max(onAgent.filter((r) => r.waiter === 'writer').map((r) => r.longestMs));
  const writerOnHeadMs = max(agentCaused.filter((r) => r.waiter === 'writer').map((r) => r.longestMs));
  const agentLockMs = max(rows.filter((r) => r.waiter === 'agent' && r.wait === 'lock').map((r) => r.longestMs));
  const open = max(results.map((t) => t.open));
  const d = DEFAULT_LIMITS;
  out.push('', `Worst case over ${runs} runs: writer max ${writerMax} ms; longest wait the writer spent on an agent session`);
  out.push(`${writerOnAgentMs} ms (${writerOnHeadMs} ms on one not itself waiting); longest wait any session spent on an agent`);
  out.push(`session ${onAgentMs} ms (${agentCausedMs} ms on one not itself waiting); longest agent lock wait ${agentLockMs} ms; open`);
  out.push(`transactions after a topology run ${open}; table-level locks an agent session held at once`);
  const counts = [...new Set(results.map((t) => t.processes))];
  const medians = counts.map((n) => `${n}: ${median(results.filter((t) => t.processes === n).map((t) => t.writerMaxMs))} ms`);
  out.push(`${tableLocks}. Median over the runs of the writer's slowest update, by process count: ${medians.join(', ')}.`);
  out.push(`${runs} runs show the worst case; they support no estimate of run-to-run spread.`);
  out.push('', open === 0
    ? `Topology check: PASS. No agent lock wait reached the lock timeout (${d.lockTimeoutMs} ms), every call returned within the request timeout (${d.requestTimeoutMs} ms), and no transaction was left open. How long anyone waited is the worst-case line above.`
    : `Topology check: FAIL. ${open} transaction(s) left open after a topology run.`);
  return out;
}

if (process.argv[2] === '--serve') {
  const { main } = await import('../src/main.mjs');
  const tedious = await trustingDriver();
  process.exitCode = await main({ argv: process.argv.slice(3), driver: createTediousDriver({ load: () => tedious }) });
} else {
  process.exitCode = await measure();
}
