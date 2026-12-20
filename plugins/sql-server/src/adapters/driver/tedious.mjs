import { readFileSync } from 'node:fs';
import { DriverError } from '../../kernel/session/driver-error.mjs';

/** How long close() and reset() wait for the driver before giving up on the connection. */
const ADAPTER_DEADLINE_MS = 5_000;

const ENCRYPT = Object.freeze({ strict: 'strict', mandatory: true, optional: false });

const TLS_CODE = /CERT|SELF_SIGNED|UNABLE_TO_VERIFY|UNABLE_TO_GET_ISSUER|ERR_TLS|ERR_SSL|EPROTO/;
const UNREACHABLE_CODE = new Set(['ECONNREFUSED', 'ENOTFOUND', 'EAI_AGAIN', 'EHOSTUNREACH', 'ENETUNREACH', 'EADDRNOTAVAIL', 'ECONNRESET', 'EPIPE']);
const LOGIN_FAILED = 18456;

/**
 * Picks the server error number for a failed sign-in, preferring a specific error (such as 4060
 * or 40613) over the generic 18456 wrapper regardless of TDS errorMessage event order.
 */
export function selectLoginErrorNumber(current, incoming) {
  if (typeof incoming !== 'number') return current;
  if (current === undefined) return incoming;
  if (current === LOGIN_FAILED && incoming !== LOGIN_FAILED) return incoming;
  return current;
}

const causeCodes = (error) => {
  const cause = error?.cause;
  if (cause === undefined || cause === null) return [];
  if (Array.isArray(cause.errors)) return cause.errors.map((inner) => inner?.code).filter(Boolean);
  return cause.code === undefined ? [] : [cause.code];
};

/**
 * The connection error classified. loginNumber is the server error number the driver reported
 * during sign-in, since the sign-in error itself carries none.
 */
export function classifyConnectError(error, loginNumber) {
  const codes = causeCodes(error);
  const message = error?.message ?? 'the connection failed';
  if (error?.code === 'EENCRYPT' || codes.some((code) => TLS_CODE.test(code))) {
    return new DriverError(message, { kind: 'tls', code: error?.code });
  }
  if (error?.code === 'ELOGIN') return new DriverError(message, { kind: 'login', number: selectLoginErrorNumber(loginNumber, error?.number), code: 'ELOGIN' });
  if (error?.code === 'ETIMEOUT') return new DriverError(message, { kind: 'timeout', code: 'ETIMEOUT' });
  if (error?.code === 'ESOCKET' || error?.code === 'EINSTLOOKUP' || codes.some((code) => UNREACHABLE_CODE.has(code))) {
    return new DriverError(message, { kind: 'unreachable', code: error?.code, transient: codes.includes('ECONNRESET') });
  }
  return new DriverError(message, { kind: 'unreachable', code: error?.code, number: loginNumber });
}

const LOST_CODE = new Set(['ECLOSE', 'EINVALIDSTATE', 'ESOCKET', 'ETIMEDOUT', 'ECONNABORTED', 'ENETDOWN', 'EHOSTDOWN', ...UNREACHABLE_CODE]);

/** A socket, TLS or Node system error reaching a request, as against an error the server returned. */
const isConnectionLoss = (error) =>
  typeof error?.code === 'string' && (LOST_CODE.has(error.code) || TLS_CODE.test(error.code) || typeof error.syscall === 'string');

export function classifyRequestError(error) {
  const message = error?.message ?? 'the request failed';
  if (error?.code === 'ECANCEL' || error?.code === 'ABORT_ERR') return new DriverError(message, { kind: 'cancel', code: 'ECANCEL' });
  if (error?.code === 'ETIMEOUT') return new DriverError(message, { kind: 'timeout', code: 'ETIMEOUT' });
  if (isConnectionLoss(error)) return new DriverError(message, { kind: 'closed', code: error.code });
  return new DriverError(message, { kind: 'server', number: error?.number, code: error?.code });
}

/**
 * The tedious connection config for one target. caFile is read here, at each open, into a
 * fresh CA list that replaces the default one.
 *
 * @param {import('../../kernel/ports/ports.mjs').DriverTarget} target
 * @param {{ readFile?: (path: string) => Buffer }} [io]
 */
export function tediousConfig(target, { readFile = readFileSync } = {}) {
  const { tls } = target;
  let ca;
  if (tls.caFile !== undefined) {
    try {
      ca = readFile(tls.caFile);
    } catch {
      throw new DriverError('connection.caFile cannot be read', { kind: 'config' });
    }
  }
  return {
    server: target.server,
    authentication: target.authentication,
    options: {
      database: target.database,
      appName: target.appName,
      encrypt: ENCRYPT[tls.encrypt],
      ...(tls.trustServerCertificate === true ? { trustServerCertificate: true } : {}),
      ...(tls.hostNameInCertificate === undefined ? {} : { serverName: tls.hostNameInCertificate }),
      ...(ca === undefined ? {} : { cryptoCredentialsDetails: { ca } }),
      connectTimeout: Math.max(1, Math.ceil(target.connectTimeoutMs)),
      requestTimeout: 0,
      maxRetriesOnTransientErrors: 0,
      enableImplicitTransactions: false,
      abortTransactionOnError: true,
      rowCollectionOnRequestCompletion: false,
      useColumnNames: false,
      ...(target.port === undefined ? {} : { port: target.port }),
      ...(target.instanceName === undefined ? {} : { instanceName: target.instanceName }),
    },
  };
}

const toJson = (value) => {
  if (Buffer.isBuffer(value)) return `0x${value.toString('hex')}`;
  if (typeof value === 'bigint') return value.toString();
  return value;
};

function deadline(promise, ms, onExpire) {
  let timer;
  return Promise.race([
    promise,
    new Promise((resolve, reject) => {
      timer = setTimeout(() => onExpire(resolve, reject), ms);
      timer.unref?.();
    }),
  ]).finally(() => clearTimeout(timer));
}

/** Watches a connection from construction, so an end the driver reports during connect is not missed. */
function track(connection) {
  const state = { broken: false };
  state.ended = new Promise((resolve) =>
    connection.once('end', () => {
      state.broken = true;
      resolve();
    }),
  );
  connection.on('error', () => {
    state.broken = true;
  });
  return state;
}

function wrap(module, connection, state) {
  const { ended } = state;
  return {
    broken: () => state.broken,

    runBatch(sql, { statement = false, params = {}, onColumns, onRow } = {}) {
      return new Promise((resolve, reject) => {
        const request = new module.Request(sql, (error) => (error ? reject(classifyRequestError(error)) : resolve()));
        for (const [name, value] of Object.entries(params)) request.addParameter(name, module.TYPES.NVarChar, value ?? null);
        if (onColumns) request.on('columnMetadata', (columns) => onColumns(columns.map((column) => column.colName)));
        if (onRow) request.on('row', (row) => onRow(row.map((column) => toJson(column.value))));
        if (statement) connection.execSql(request);
        else connection.execSqlBatch(request);
      });
    },

    cancel() {
      try {
        connection.cancel();
      } catch {
        state.broken = true;
      }
    },

    reset() {
      return deadline(
        new Promise((resolve, reject) => connection.reset((error) => (error ? reject(classifyRequestError(error)) : resolve()))),
        ADAPTER_DEADLINE_MS,
        (resolve, reject) => reject(new DriverError('the session reset did not finish', { kind: 'closed' })),
      );
    },

    close() {
      state.broken = true;
      try {
        connection.close();
      } catch {
        return Promise.resolve();
      }
      return deadline(ended, ADAPTER_DEADLINE_MS, (resolve) => resolve());
    },
  };
}

/**
 * The Driver port over a tedious-shaped module: { Connection, Request, TYPES }.
 *
 * @param {{ load?: () => Promise<object>, readFile?: (path: string) => Buffer }} [options]
 *   load defaults to importing tedious on the first open.
 * @returns {import('../../kernel/ports/ports.mjs').Driver}
 */
export function createTediousDriver({ load = loadTedious, readFile } = {}) {
  let loaded;
  const module = () => {
    loaded ??= Promise.resolve()
      .then(load)
      .catch((error) => {
        loaded = undefined;
        throw error;
      });
    return loaded;
  };

  return Object.freeze({
    async open(target, { signal } = {}) {
      const tedious = await module();
      const config = tediousConfig(target, { readFile });
      let connection;
      try {
        connection = new tedious.Connection(config);
      } catch {
        throw new DriverError('the driver refused the connection settings', { kind: 'config' });
      }
      const state = track(connection);
      let loginNumber;
      connection.on('errorMessage', (message) => {
        loginNumber = selectLoginErrorNumber(loginNumber, message?.number);
      });
      return new Promise((resolve, reject) => {
        let settled = false;
        const onAbort = () => {
          if (settled) return;
          settled = true;
          reject(new DriverError('the connection attempt was abandoned', { kind: 'aborted', closed: wrap(tedious, connection, state).close() }));
        };
        if (signal?.aborted) {
          onAbort();
          return;
        }
        signal?.addEventListener('abort', onAbort, { once: true });
        connection.connect((error) => {
          signal?.removeEventListener('abort', onAbort);
          if (settled) return;
          settled = true;
          if (error) {
            const classified = classifyConnectError(error, loginNumber);
            classified.closed = wrap(tedious, connection, state).close();
            reject(classified);
          } else {
            resolve(wrap(tedious, connection, state));
          }
        });
      });
    },
  });
}

async function loadTedious() {
  try {
    const module = await import('tedious');
    return module.default ?? module;
  } catch (error) {
    throw new DriverError(`cannot load the tedious driver; install the plugin's dependencies: ${error.message}`, { kind: 'config' });
  }
}

export const tediousDriver = createTediousDriver();
