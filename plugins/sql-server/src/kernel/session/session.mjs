import { IDLE_TIMEOUT_MS, ISOLATION_LEVEL, POOL_MAX, withDefaultLimits } from '../config/defaults.mjs';
export const APP_NAME = 'sql-server-plugin (agent session)';

export const TRANCOUNT_CHECK = 'SELECT @@TRANCOUNT AS trancount;';

export function guardBatch(lockTimeoutMs) {
  if (!Number.isInteger(lockTimeoutMs) || lockTimeoutMs < -1) throw new Error(`lockTimeoutMs must be an integer, not ${lockTimeoutMs}`);
  return [
    'IF @@TRANCOUNT > 0 ROLLBACK;',
    'SET IMPLICIT_TRANSACTIONS OFF;',
    'SET XACT_ABORT ON;',
    `SET TRANSACTION ISOLATION LEVEL ${ISOLATION_LEVEL};`,
    `SET LOCK_TIMEOUT ${lockTimeoutMs};`,
  ].join('\n');
}

const toJson = (value) => {
  if (Buffer.isBuffer(value)) return `0x${value.toString('hex')}`;
  if (typeof value === 'bigint') return value.toString();
  return value;
};

/**
 * @typedef {{ columns: string[], rows: unknown[][], truncated: boolean }} ResultSet
 * @typedef {{ sql: string, params?: Record<string, string | undefined> }} Statement
 * @typedef {object} Session
 * @property {(database: string, statements: Statement[]) => Promise<ResultSet[]>} run
 *   Runs the statements on one connection inside the per-call guards; stops after a result the row cap truncated.
 * @property {() => Promise<void>} close
 */

/**
 * @param {ReturnType<typeof import('../config/registration.mjs').bindRegistration>} registration
 * @param {object} ports
 * @param {import('../ports/ports.mjs').Driver} ports.driver
 * @param {import('../ports/ports.mjs').IdentityProvider} ports.identity Signs in as registration.auth.
 * @param {import('../ports/ports.mjs').Clock} ports.clock
 * @param {number} [ports.maxConnections]
 * @param {number} [ports.idleTimeoutMs]
 * @returns {Session}
 */
export function createSession(registration, { driver, identity, clock, maxConnections = POOL_MAX, idleTimeoutMs = IDLE_TIMEOUT_MS }) {
  const limits = withDefaultLimits(registration.limits);
  let driverReady;
  const idle = [];
  const waiters = [];
  const broken = new WeakSet();
  let open = 0;
  let closed = false;

  const getDriver = () => {
    driverReady ??= driver.load().catch((error) => {
      driverReady = undefined;
      throw error;
    });
    return driverReady;
  };

  const [host, instanceName] = registration.server.split('\\');
  const endpoint =
    instanceName === undefined ? (registration.port === undefined ? {} : { port: registration.port }) : { instanceName };

  async function connect(database) {
    const { Connection } = await getDriver();
    const config = {
      server: host,
      authentication: await identity.authentication(registration.auth),
      options: {
        database,
        appName: APP_NAME,
        encrypt: true,
        requestTimeout: 0,
        enableImplicitTransactions: false,
        abortTransactionOnError: true,
        rowCollectionOnRequestCompletion: false,
        useColumnNames: false,
        ...(registration.connection?.trustServerCertificate === true ? { trustServerCertificate: true } : {}),
        ...endpoint,
      },
    };
    const connection = new Connection(config);
    connection.on('error', () => broken.add(connection));
    connection.on('end', () => broken.add(connection));
    await new Promise((resolve, reject) => {
      connection.connect((error) => (error ? reject(error) : resolve()));
    });
    return connection;
  }

  const wake = () => waiters.shift()?.();

  function discard(entry) {
    clock.clearTimeout(entry.timer);
    open -= 1;
    try {
      entry.connection.close();
    } finally {
      wake();
    }
  }

  function discardIdle(entry) {
    idle.splice(idle.indexOf(entry), 1);
    discard(entry);
  }

  function release(entry) {
    if (closed || broken.has(entry.connection)) {
      discard(entry);
      return;
    }
    entry.timer = clock.setTimeout(() => discardIdle(entry), idleTimeoutMs);
    entry.timer.unref?.();
    idle.push(entry);
    wake();
  }

  async function acquire(database) {
    for (;;) {
      if (closed) throw new Error('the executor is closed');
      idle.filter((entry) => broken.has(entry.connection)).forEach(discardIdle);
      const reusable = idle.findIndex((entry) => entry.database === database);
      if (reusable >= 0) {
        const [entry] = idle.splice(reusable, 1);
        clock.clearTimeout(entry.timer);
        return entry;
      }
      if (open >= maxConnections && idle.length > 0) discard(idle.shift());
      if (open < maxConnections) {
        open += 1;
        try {
          return { database, connection: await connect(database) };
        } catch (error) {
          open -= 1;
          wake();
          throw error;
        }
      }
      await new Promise((resolve) => waiters.push(resolve));
    }
  }

  function execute(connection, { Request, TYPES }, sql, { batch = false, params = {}, onColumns, onRow } = {}) {
    return new Promise((resolve, reject) => {
      const request = new Request(sql, (error) => (error ? reject(error) : resolve()));
      for (const [name, value] of Object.entries(params)) request.addParameter(name, TYPES.NVarChar, value ?? null);
      if (onColumns) request.on('columnMetadata', onColumns);
      if (onRow) request.on('row', onRow);
      if (batch) connection.execSqlBatch(request);
      else connection.execSql(request);
    });
  }

  async function run(database, statements) {
    const tedious = await getDriver();
    const entry = await acquire(database);
    const { connection } = entry;
    let timedOut = false;
    let capped = false;
    let reusable = false;
    const timer = clock.setTimeout(() => {
      if (capped) return;
      timedOut = true;
      connection.cancel();
    }, limits.requestTimeoutMs);
    try {
      await execute(connection, tedious, guardBatch(limits.lockTimeoutMs), { batch: true });
      const results = [];
      for (const { sql, params } of statements) {
        const result = { columns: [], rows: [], truncated: false };
        results.push(result);
        try {
          await execute(connection, tedious, sql, {
            params,
            onColumns: (columns) => {
              result.columns = columns.map((column) => column.colName);
            },
            onRow: (row) => {
              if (result.truncated) return;
              if (result.rows.length >= limits.rowCap) {
                result.truncated = true;
                capped = true;
                connection.cancel();
                return;
              }
              result.rows.push(row.map((column) => toJson(column.value)));
            },
          });
        } catch (error) {
          if (!(result.truncated && !timedOut && error?.code === 'ECANCEL')) throw error;
        }
        if (result.truncated) return results;
      }
      let trancount;
      await execute(connection, tedious, TRANCOUNT_CHECK, {
        batch: true,
        onRow: (row) => {
          trancount = row[0]?.value;
        },
      });
      reusable = trancount === 0 && !timedOut;
      return results;
    } catch (error) {
      if (timedOut) {
        throw Object.assign(new Error(`the call ran past the ${limits.requestTimeoutMs} ms request timeout and was cancelled`), { timedOut: true });
      }
      throw error;
    } finally {
      clock.clearTimeout(timer);
      if (reusable) release(entry);
      else discard(entry);
    }
  }

  return {
    run,

    async close() {
      closed = true;
      for (const entry of idle.splice(0)) discard(entry);
      for (const waiter of waiters.splice(0)) waiter();
    },
  };
}
