import { PassThrough } from 'node:stream';
import { createFakeAuditSink } from '../../src/adapters/audit/fake.mjs';
import { systemClock } from '../../src/adapters/clock/system.mjs';
import { createFakeDriver } from '../../src/adapters/driver/fake.mjs';
import { principalKey } from '../../src/kernel/config/merge.mjs';
import { bindRegistration } from '../../src/kernel/config/registration.mjs';
import { createPoolRegistry, poolKey } from '../../src/kernel/session/pool-registry.mjs';
import { formatEvent } from '../../src/kernel/session/session.mjs';
import { createServer, createTediousExecutor } from '../../src/main.mjs';
import { serveStdio } from '../../src/mcp/server.mjs';

export const ENV = { ALPHA_USER: 'reader', ALPHA_PASSWORD: 'reader-password', ALPHA_WRITE_USER: 'writer', ALPHA_WRITE_PASSWORD: 'writer-password' };

/** The stats key of alpha's read pool. */
export const ALPHA_READ = poolKey('alpha', principalKey({ type: 'sql-login', user: { env: 'ALPHA_USER' } }));

const environment = (name, fields) => ({
  server: `${name}-db.example.test`,
  port: 1433,
  databases: ['app', 'reporting'],
  auth: { type: 'sql-login', user: { env: 'ALPHA_USER' }, password: { env: 'ALPHA_PASSWORD' } },
  write: { auth: { type: 'sql-login', user: { env: 'ALPHA_WRITE_USER' }, password: { env: 'ALPHA_WRITE_PASSWORD' } } },
  ...fields,
});

/**
 * The server over the fake driver, one PoolRegistry for every environment, the system clock, and
 * an in-memory audit sink (audit: null serves none). lines holds every stderr line.
 */
export function stack({ driver = {}, environments = { alpha: {} }, write = true, clock = systemClock, audit = createFakeAuditSink(), registry: tools, stats } = {}) {
  const fake = createFakeDriver(driver);
  const lines = [];
  const log = (line) => lines.push(line);
  const registry = createPoolRegistry({ driver: fake, clock, log: (fields) => log(formatEvent(fields)) });
  const config = { schemaVersion: 1, environments: Object.fromEntries(Object.entries(environments).map(([name, fields]) => [name, environment(name, fields)])) };
  const served = new Map(
    Object.keys(environments).map((name) => {
      const binding = bindRegistration(config, name, { write });
      const options = { driverAdapter: fake, registry, env: ENV, clock, log };
      return [
        name,
        {
          binding,
          executor: createTediousExecutor(binding, { ...options, role: 'read' }),
          writeExecutor: write ? createTediousExecutor({ ...binding, auth: binding.write.auth }, { ...options, role: 'write' }) : undefined,
          ...(audit === null ? {} : { audit }),
        },
      ];
    }),
  );
  const server = createServer({ state: { write, environments: served }, log, clock, ...(tools === undefined ? {} : { registry: tools }), ...(stats === undefined ? {} : { stats }) });
  return { fake, lines, registry, server, served };
}

/** An environment that takes scripts, local so it needs no audit sink. */
export const SCRIPTS_ON = Object.freeze({ local: true, expect: { serverName: 'ALPHA' }, scripts: { mode: 'approve' } });

/**
 * The stack over a fake server that runs scripts: BEGIN, COMMIT and ROLLBACK move @@TRANCOUNT,
 * every probe reads the log records the batches built in database 5, and onBatch(text, server)
 * answers each script batch (an Error fails it; server.records counts log records).
 */
export function scriptStack({ onBatch = (text, server) => void (server.records += 3), environments = { alpha: SCRIPTS_ON }, driver = {}, ...rest } = {}) {
  const server = { records: 10, batches: [] };
  let s;
  const answer = (sql) => {
    const state = s.fake.state;
    if (/^(BEGIN TRANSACTION; ?)+$/.test(sql)) state.trancount = sql.match(/BEGIN/g).length;
    else if (sql === 'IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;' || /^(COMMIT TRANSACTION; ?)+$/.test(sql)) state.trancount = 0;
    else if (sql.includes('dm_tran_database_transactions')) return state.trancount > 0 ? [{ database_id: 5, records: server.records, bytes: server.records * 100 }] : [];
    else if (!sql.startsWith('IF @@TRANCOUNT > 0 ROLLBACK;') && !sql.includes('sys.sql_modules')) {
      server.batches.push(sql);
      return onBatch(sql, server);
    }
    return undefined;
  };
  s = stack({ driver: { ...driver, answer }, environments, ...rest });
  s.fake.state.trancount = 0;
  return { ...s, script: server };
}

export const call = (id, name, args, extra = {}) => ({ jsonrpc: '2.0', id, method: 'tools/call', params: { name, arguments: args, ...extra } });
export const cancel = (requestId) => ({ jsonrpc: '2.0', method: 'notifications/cancelled', params: { requestId, reason: 'the user stopped it' } });

/** serveStdio over in-memory streams: send(message) writes a line; messages() parses what was written. */
export function stdio(server) {
  const input = new PassThrough();
  const output = new PassThrough();
  const chunks = [];
  output.on('data', (chunk) => chunks.push(chunk));
  const done = serveStdio(server, { input, output });
  return {
    send: (message) => input.write(`${JSON.stringify(message)}\n`),
    end: () => input.end(),
    done,
    messages: () =>
      Buffer.concat(chunks)
        .toString('utf8')
        .split('\n')
        .filter((line) => line !== '')
        .map((line) => JSON.parse(line)),
  };
}

export async function until(predicate, what, ms = 2_000) {
  const deadline = performance.now() + ms;
  while (!predicate()) {
    if (performance.now() > deadline) throw new Error(`timed out waiting for ${what}`);
    await new Promise((resolve) => setImmediate(resolve));
  }
}
