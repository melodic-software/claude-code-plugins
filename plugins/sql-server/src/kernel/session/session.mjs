import { createHash } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { DEADLOCK_PRIORITY, ISOLATION_LEVEL, effectiveSettings, writeSettings } from '../config/defaults.mjs';
import { OutcomeError } from '../policy/outcomes.mjs';
import { CallCancelled, createPoolRegistry } from './pool-registry.mjs';

export const APP_NAME = 'sql-server-plugin (agent session)';

export const TRANCOUNT_CHECK = 'SELECT @@TRANCOUNT AS trancount;';

/** The server error numbers the guard batch raises when a connection is not the one expected. */
const IDENTITY_DRIFT = 51000;
const EXPECT_MISMATCH = 51001;
const LOCK_TIMEOUT = 1222;

const DEADLOCK_PRIORITIES = /^(LOW|NORMAL|HIGH|-?(10|[0-9]))$/;

const LOGIN_FAILED = 18456;

/** Whether the server refused a request as a failed sign-in. */
const refusedSignIn = (error) => error?.kind === 'login' || (error?.kind === 'server' && error.number === LOGIN_FAILED);

/** A reused connection refused the call's first batch as a failed sign-in; the cause is the driver's error. */
class StaleSignIn extends Error {
  constructor(cause) {
    super('a reused connection refused the sign-in', { cause });
    this.name = 'StaleSignIn';
  }
}

const nString = (value) => `N'${String(value).replaceAll("'", "''")}'`;
const bracketed = (name) => `[${String(name).replaceAll(']', ']]')}]`;

/** First 16 hex digits of the statement's SHA-256: names a statement in a log line without its text. */
export const queryHash = (sql) => createHash('sha256').update(sql).digest('hex').slice(0, 16);

/**
 * The batch every call opens with: rolls back a transaction left open, sets the session state
 * a read relies on, and, when expect is set, refuses a server that is not the expected one.
 * It also reports the engine edition, so the TargetProfile costs no extra round trip.
 *
 * @param {number} lockTimeoutMs
 * @param {{ deadlockPriority?: string, expect?: { serverName?: string, engineEdition?: number } }} [options]
 */
export function guardBatch(lockTimeoutMs, { deadlockPriority = DEADLOCK_PRIORITY, expect } = {}) {
  if (!Number.isInteger(lockTimeoutMs) || lockTimeoutMs < -1) throw new Error(`lockTimeoutMs must be an integer, not ${lockTimeoutMs}`);
  if (!DEADLOCK_PRIORITIES.test(String(deadlockPriority))) throw new Error('deadlockPriority must be LOW, NORMAL, HIGH or -10 to 10');
  const lines = [
    'IF @@TRANCOUNT > 0 ROLLBACK;',
    'SET IMPLICIT_TRANSACTIONS OFF;',
    'SET XACT_ABORT ON;',
    `SET TRANSACTION ISOLATION LEVEL ${ISOLATION_LEVEL};`,
    `SET LOCK_TIMEOUT ${lockTimeoutMs};`,
    `SET DEADLOCK_PRIORITY ${deadlockPriority};`,
    `IF ORIGINAL_LOGIN() <> SUSER_SNAME() THROW ${IDENTITY_DRIFT}, N'the connection is not signed in as its own login', 1;`,
  ];
  if (expect !== undefined) {
    const checks = [
      ...(expect.serverName === undefined ? [] : [`ISNULL(@@SERVERNAME, N'') <> ${nString(expect.serverName)}`]),
      ...(expect.engineEdition === undefined ? [] : [`ISNULL(CAST(SERVERPROPERTY('EngineEdition') AS int), 0) <> ${Number(expect.engineEdition)}`]),
    ];
    if (checks.length === 0) throw new Error('expect names neither serverName nor engineEdition');
    lines.push(`IF ${checks.join(' OR ')} THROW ${EXPECT_MISMATCH}, N'the server is not the one expect names', 1;`);
  }
  lines.push("SELECT CAST(SERVERPROPERTY('EngineEdition') AS int) AS engineEdition;");
  return lines.join('\n');
}

/** Request 1 of an impersonated read: switches to the reader user and hands the plugin the cookie. */
export const impersonateBatch = (reader) =>
  `DECLARE @c varbinary(100);\nEXECUTE AS USER = ${nString(reader)} WITH COOKIE INTO @c;\nSELECT @c AS cookie;`;

/** Request 3 of an impersonated read: back to the connection's login, from the database the read ran in. */
export const revertBatch = (database, cookie) =>
  `USE ${bracketed(database)};\nREVERT WITH COOKIE = ${cookie};\nSELECT CASE WHEN SUSER_SNAME() = ORIGINAL_LOGIN() THEN 1 ELSE 0 END AS reverted;`;

/**
 * @typedef {{ columns: string[], rows: unknown[][], truncated: boolean, truncatedBy?: 'rows' | 'chars', sets?: { columns: string[], rows: unknown[][] }[] }} ResultSet
 * @typedef {{ sql?: string, hashText?: string, params?: Record<string, string | undefined>, batch?: boolean, multiSet?: boolean, keepSet?: (columns: string[]) => boolean, rowLimit?: number, trackSent?: boolean, resolve?: (previous: (ResultSet | null)[]) => Promise<Statement | null> | Statement | null }} Statement
 *   batch sends the text as a plain batch rather than a parameterized statement, so a transaction it opens
 *   may stay open into the next statement.
 * @typedef {object} RunOptions
 * @property {AbortSignal} [signal] Aborting cancels the call, unless holdAfterSend and the statement was sent.
 * @property {number} [startedAt] When the call's budget started, on the clock's monotonic scale; now when left out.
 * @property {boolean} [holdAfterSend] Once a statement is sent, a cancel no longer interrupts it.
 * @property {{ max: number, envelope: (columns: string[]) => number }} [charBound]
 *   Stops the first statement before the JSON text of its rows, plus envelope(columns), passes max.
 * @property {boolean} [refusalExpected] The login may lack access to the database, so a new connection's refused
 *   sign-in fails the call without invalidating the credential, retrying or counting against the circuit breaker.
 * @typedef {object} Session
 * @property {(database: string, statements: Statement[], options?: RunOptions) => Promise<ResultSet[]>} run
 *   Runs the statements on one connection inside the per-call guards; stops after a result a bound truncated.
 * @property {(database: string, options?: RunOptions) => Promise<object>} lease
 * @property {() => Promise<void>} close
 */

const toJson = (value) => {
  if (Buffer.isBuffer(value)) return `0x${value.toString('hex')}`;
  if (typeof value === 'bigint') return value.toString();
  return value;
};

const formatValue = (value) => {
  if (typeof value === 'number' || typeof value === 'boolean') return String(value);
  return typeof value === 'string' && /^[\w.:/-]+$/.test(value) ? value : JSON.stringify(String(value));
};

const SOURCE_ROOT = fileURLToPath(new URL('../../', import.meta.url)).replaceAll('\\', '/');

const stackFrames = (error) =>
  String(error?.stack ?? '')
    .split('\n')
    .filter((line) => /^\s+at /.test(line))
    .map((line) => line.trim());

/** A path or file URL as a decoded path with forward slashes, compared case-blind on a Windows drive. */
function normalizedPath(location) {
  let path = location;
  if (path.startsWith('file:')) {
    try {
      path = decodeURIComponent(new URL(path).pathname).replace(/^\/([A-Za-z]:)/, '$1');
    } catch {
      return '';
    }
  }
  path = path.replaceAll('\\', '/');
  return /^[A-Za-z]:/.test(path) ? path.toLowerCase() : path;
}

/** Whether one stack frame lies in the plugin's source directory, wherever it is installed. */
export function isPluginFrame(frame, root = SOURCE_ROOT) {
  const match = /^\s*at (?:.*? \()?(.+?)(?::\d+){1,2}\)?$/.exec(frame ?? '');
  if (match === null) return false;
  const base = normalizedPath(root).replace(/\/?$/, '/');
  return normalizedPath(match[1]).startsWith(base);
}

const thrownByPlugin = (frames) => isPluginFrame(frames[0]);

/** An error's class and frames, plus its message when its first frame is plugin source. */
export function describeError(error) {
  if (!(error instanceof Error)) return JSON.stringify(typeof error);
  const frames = stackFrames(error);
  const message = thrownByPlugin(frames) && error.name !== 'DriverError' ? `: ${error.message}` : '';
  return JSON.stringify(`${error.name || 'Error'}${message} | ${frames.join(' | ')}`);
}

/**
 * One stderr line per event: names, numbers and plugin constants only. An error is logged as
 * its class and stack frames; its message only when plugin code threw it.
 */
export function formatEvent({ error, ...fields }) {
  const parts = Object.entries(fields)
    .filter(([, value]) => value !== undefined)
    .map(([key, value]) => `${key}=${formatValue(value)}`);
  if (error !== undefined) parts.push(`error=${describeError(error)}`);
  return `sql-server: ${parts.join(' ')}`;
}

/**
 * The per-call guard and outcome layer over a PoolRegistry: budget from call entry,
 * execution timer min(requestTimeoutMs, budget left), discard rule, row and character bounds,
 * cancellation and typed outcomes.
 *
 * @param {import('../config/registration.mjs').BoundEnvironment} binding
 * @param {object} ports
 * @param {ReturnType<typeof createPoolRegistry>} [ports.registry] Shared by every environment of one process.
 * @param {import('../ports/ports.mjs').Driver} [ports.driver] Builds a private registry when no registry is given.
 * @param {import('../ports/ports.mjs').IdentityProvider} ports.identity
 * @param {import('../ports/ports.mjs').Clock} ports.clock
 * @param {'read' | 'write'} [ports.role] A write session runs under write.limits over the read limits. Script runs lease
 *   a write session too, so write.limits.wallClockMs bounds their connection wait and write.limits.lockTimeoutMs is the
 *   lock timeout their session starts under, before scripts.limits governs each batch.
 * @param {(line: string) => void} [ports.log]
 * @param {number} [ports.maxConnections] Overrides connection.poolMax.
 * @param {number} [ports.idleTimeoutMs] Overrides connection.idleTimeoutMs.
 * @returns {Session}
 */
export function createSession(binding, { registry, driver, identity, clock, role = 'read', log = () => {}, maxConnections, idleTimeoutMs }) {
  const base = role === 'write' ? writeSettings(binding) : effectiveSettings(binding);
  const settings = Object.freeze({
    ...base,
    connection: Object.freeze({
      ...base.connection,
      ...(maxConnections === undefined ? {} : { poolMax: maxConnections }),
      ...(idleTimeoutMs === undefined ? {} : { idleTimeoutMs }),
    }),
  });
  const emit = (fields) => log(formatEvent(fields));
  const pools = registry ?? createPoolRegistry({ driver, clock, log: emit });
  const environment = binding.environment;
  const auth = binding.auth;
  const impersonate = role === 'read' && binding.readMode === 'impersonated-reader' ? binding.read.reader : undefined;
  const appName = settings.connection.appName ?? APP_NAME;

  const checkout = (database, { signal, startedAt, retried = false, refusalExpected = false } = {}) => {
    const start = startedAt ?? clock.monotonic();
    const deadline = start + settings.limits.wallClockMs;
    return {
      deadline,
      lease: pools.checkout({ binding, role, settings, identity, auth, database, appName, deadline, signal, retried, refusalExpected }),
    };
  };

  function classify(error, { timedOut, timerMs, sent, hash }) {
    if (error instanceof OutcomeError || error instanceof CallCancelled) return error;
    if (timedOut) {
      const what = timerMs === settings.limits.requestTimeoutMs ? `${timerMs} ms request timeout` : `${timerMs} ms left of its time budget`;
      return new OutcomeError(`the call ran past the ${what} and was cancelled`, { code: 'timeout', phase: 'execute', environment, sent, timedOut: sent });
    }
    if (error?.kind === 'server' && error.number === IDENTITY_DRIFT) {
      return new OutcomeError(`${environment}: the connection is not signed in as its own login, so nothing was sent`, { code: 'identity-drift', environment });
    }
    if (error?.kind === 'server' && error.number === EXPECT_MISMATCH) {
      return new OutcomeError(`${environment}: the server is not the one the environment's expect block names, so nothing was sent`, {
        code: 'refused-identity',
        environment,
      });
    }
    if (error?.kind === 'server' && error.number === LOCK_TIMEOUT) {
      return new OutcomeError(`${environment}: ${error.message}`, { code: 'lock-timeout', environment, sent });
    }
    if (error?.kind === 'closed') {
      emit({ event: 'connection-lost', environment, role, hash });
      return new OutcomeError(`${environment}: the connection ended during the call: ${error.message}`, { code: 'unreachable', phase: 'execute', environment, sent });
    }
    if (error instanceof Error && error.name === 'DriverError') {
      error.outcome = 'server-error';
      error.environment = environment;
      error.sent = sent;
      return error;
    }
    emit({ event: 'internal-error', environment, role, hash, error });
    return new OutcomeError(`${environment}: the call failed inside the server`, { code: 'internal', environment, sent, cause: error });
  }

  /** Runs one request; an exception thrown before the driver returns its promise becomes a rejection. */
  const send = (connection, sql, options) => Promise.resolve().then(() => connection.runBatch(sql, options));

  /**
   * One call. When a reused connection refuses the call's first batch as a failed sign-in (a
   * rotated password, an expired token), that connection is discarded and the credential fetched
   * again; a read then runs once more on a fresh connection, inside the same budget and as its
   * one retry. A write never runs again.
   */
  async function run(database, statements, options = {}) {
    const startedAt = options.startedAt ?? clock.monotonic();
    try {
      return await runOnce(database, statements, { ...options, startedAt });
    } catch (error) {
      if (!(error instanceof StaleSignIn)) throw error;
      const refetched = await pools.authFailed({ environment, role, auth, identity });
      if (refetched && role === 'read' && settings.retry.maxRetries > 0) return runOnce(database, statements, { ...options, startedAt }, true);
      throw new OutcomeError(`${environment}: ${error.cause?.message ?? 'the server refused the sign-in'}`, { code: 'auth-failed', phase: 'execute', environment });
    }
  }

  async function runOnce(database, statements, { signal, startedAt, holdAfterSend = false, charBound, refusalExpected } = {}, retried = false) {
    const hash = queryHash(statements.map((statement) => statement.sql ?? statement.hashText ?? '').join('\n'));
    const { deadline, lease: pending } = checkout(database, { signal, startedAt, retried, refusalExpected });
    const lease = await pending.catch((error) => {
      if (error instanceof CallCancelled) emit({ event: 'cancelled', environment, role, phase: 'before-send', hash });
      else if (error instanceof OutcomeError) emit({ event: error.code, environment, role, phase: error.phase, hash });
      throw error;
    });
    const { connection } = lease;
    const state = { timedOut: false, cancelled: false, sent: false, capped: false };
    const timerMs = Math.max(0, Math.min(settings.limits.requestTimeoutMs, deadline - clock.monotonic()));
    const cancel = () => {
      try {
        connection.cancel();
      } catch (error) {
        emit({ event: 'cancel-failed', environment, role, hash, error });
      }
    };
    const timer = clock.setTimeout(() => {
      if (state.capped) return;
      state.timedOut = true;
      cancel();
    }, timerMs);
    const onAbort = () => {
      if (holdAfterSend && state.sent) {
        emit({ event: 'cancelled', environment, role, held: 'sent', hash });
        return;
      }
      state.cancelled = true;
      cancel();
    };
    if (signal?.aborted) onAbort();
    else signal?.addEventListener('abort', onAbort, { once: true });
    let reusable = false;
    let reason = 'unclean';
    try {
      if (state.cancelled) throw new CallCancelled();
      await send(connection, guardBatch(settings.limits.lockTimeoutMs, { deadlockPriority: settings.limits.deadlockPriority, expect: binding.expect }), {
        onRow: (values) => {
          lease.entry.engineEdition ??= values[0];
        },
      });
      let cookie;
      if (impersonate !== undefined) {
        await send(connection, impersonateBatch(impersonate), {
          onRow: (values) => {
            cookie = values[0];
          },
        });
        if (typeof cookie !== 'string' || !/^0x[0-9a-f]+$/i.test(cookie)) {
          throw new OutcomeError(`${environment}: the server returned no impersonation cookie`, { code: 'internal', environment });
        }
      }
      const results = [];
      for (const [index, entry] of statements.entries()) {
        const resolved = typeof entry.resolve === 'function' ? await entry.resolve(results) : entry;
        if (resolved === null || resolved === undefined) {
          results.push(null);
          continue;
        }
        const { sql, params, batch = false, multiSet = false, keepSet, rowLimit = settings.limits.rowCap, trackSent = true } = resolved;
        const result = { columns: [], rows: [], truncated: false, ...(multiSet ? { sets: [] } : {}) };
        results.push(result);
        let currentSet;
        let keeping = !multiSet || keepSet === undefined;
        let used = 0;
        let limit = Number.POSITIVE_INFINITY;
        if (trackSent) state.sent = true;
        state.statement = index;
        try {
          await send(connection, sql, {
            statement: !batch,
            params,
            onColumns: (columns) => {
              if (multiSet) {
                keeping = keepSet === undefined || keepSet(columns);
                if (keeping) {
                  result.columns = columns;
                  currentSet = { columns, rows: [] };
                  result.sets.push(currentSet);
                } else {
                  currentSet = undefined;
                }
              } else {
                result.columns = columns;
              }
              if (index === 0 && charBound !== undefined) limit = charBound.max - charBound.envelope(columns);
              if (limit < 0 && !state.rowError) {
                state.rowError = new OutcomeError(
                  `${environment}: the result's column names alone take more than limits.maxResultChars (${charBound.max}), so no row was read`,
                  { code: 'result-too-wide', phase: 'execute', environment, sent: true },
                );
                state.capped = true;
                cancel();
              }
            },
            onRow: (values) => {
              if (result.truncated || state.rowError) return;
              if (multiSet && !keeping) return;
              if (result.rows.length >= rowLimit) {
                Object.assign(result, { truncated: true, truncatedBy: 'rows' });
                state.capped = true;
                cancel();
                return;
              }
              try {
                const row = values.map(toJson);
                const chars = JSON.stringify(row).length + (result.rows.length > 0 ? 1 : 0);
                if (used + chars > limit) {
                  Object.assign(result, { truncated: true, truncatedBy: 'chars' });
                  state.capped = true;
                  cancel();
                  return;
                }
                used += chars;
                if (multiSet) {
                  if (currentSet === undefined) {
                    currentSet = { columns: [], rows: [] };
                    result.sets.push(currentSet);
                  }
                  currentSet.rows.push(row);
                }
                result.rows.push(row);
              } catch (error) {
                state.rowError = error;
                state.capped = true;
                cancel();
              }
            },
          });
        } catch (error) {
          if (state.rowError) throw state.rowError;
          if (!(result.truncated && !state.timedOut && !state.cancelled && error?.kind === 'cancel')) throw error;
        }
        if (state.rowError) throw state.rowError;
        if (result.truncated) {
          reason = 'truncated';
          return results;
        }
      }
      if (cookie !== undefined) {
        let reverted;
        await send(connection, revertBatch(database, cookie), {
          onRow: (values) => {
            reverted = values[0];
          },
        });
        if (reverted !== 1) {
          reason = 'revert-failed';
          emit({ event: 'impersonation-not-reverted', environment, role, hash });
          return results;
        }
      }
      let trancount;
      await send(connection, TRANCOUNT_CHECK, {
        onRow: (values) => {
          trancount = values[0];
        },
      });
      reusable = trancount === 0 && !state.timedOut && !state.cancelled;
      if (!reusable) reason = trancount === 0 ? 'interrupted' : 'open-transaction';
      if (reusable && cookie !== undefined) {
        try {
          await connection.reset();
        } catch {
          reusable = false;
          reason = 'reset-failed';
        }
      }
      return results;
    } catch (error) {
      if (state.cancelled) {
        reason = 'cancelled';
        emit({ event: 'cancelled', environment, role, hash });
        throw new CallCancelled();
      }
      if (refusedSignIn(error) && !lease.fresh && !state.sent && !state.timedOut) {
        reason = 'auth-failed';
        emit({ event: 'auth-failed', environment, role, phase: 'execute', hash });
        throw new StaleSignIn(error);
      }
      const outcome = classify(error, { timedOut: state.timedOut, timerMs, sent: state.sent, hash });
      if (state.sent && !Object.isFrozen(outcome)) outcome.statement = state.statement;
      reason = state.timedOut ? 'timeout' : outcome.outcome ?? 'error';
      if (state.timedOut) emit({ event: 'timeout', environment, role, phase: 'execute', hash });
      else if (outcome.outcome === 'server-error') emit({ event: 'statement-failed', environment, role, hash, number: error.number });
      throw outcome;
    } finally {
      clock.clearTimeout(timer);
      signal?.removeEventListener('abort', onAbort);
      lease.release({ reusable, reason }).catch((error) => emit({ event: 'release-failed', environment, role, error }));
    }
  }

  /**
   * One connection across several requests, for a caller that runs its own transaction: each
   * request is one round trip with its own timer, which cancels it when it runs out, and the
   * connection is discarded at the end whatever happened. No request is ever retried.
   */
  async function lease(database, { signal, startedAt } = {}) {
    const { lease: pending } = checkout(database, { signal, startedAt });
    const held = await pending;
    const { connection } = held;
    let sent = false;
    let ended = false;
    const end = () => {
      if (ended) return Promise.resolve();
      ended = true;
      signal?.removeEventListener('abort', onAbort);
      return held.release({ reusable: false, reason: 'lease-ended' });
    };
    const cancel = () => {
      try {
        connection.cancel();
      } catch (error) {
        emit({ event: 'cancel-failed', environment, role, error });
      }
    };
    const onAbort = () => {
      if (ended) return;
      cancel();
      end();
    };
    signal?.addEventListener('abort', onAbort, { once: true });
    try {
      await send(connection, guardBatch(settings.limits.lockTimeoutMs, { deadlockPriority: settings.limits.deadlockPriority, expect: binding.expect }));
    } catch (error) {
      await end();
      throw classify(error, { timedOut: false, sent: false });
    }
    return {
      sent: () => sent,
      /**
       * One round trip. With timeoutMs, a timer cancels the request when it runs out, and the
       * rejection carries timedOut: true.
       * @param {string} sql
       * @param {{ onColumns?: (columns: string[]) => void, onRow?: (values: unknown[]) => void, statement?: boolean,
       *   params?: Record<string, string | undefined>, timeoutMs?: number }} [options]
       */
      async request(sql, { onColumns, onRow, statement, params, timeoutMs } = {}) {
        if (ended) throw new Error('the lease has ended');
        sent = true;
        let timedOut = false;
        const timer =
          timeoutMs === undefined
            ? undefined
            : clock.setTimeout(() => {
                timedOut = true;
                cancel();
              }, Math.max(0, timeoutMs));
        try {
          await send(connection, sql, { onColumns, onRow: onRow && ((values) => onRow(values.map(toJson))), statement, params });
        } catch (error) {
          throw timedOut ? Object.assign(error instanceof Error ? error : new Error(String(error)), { timedOut: true }) : error;
        } finally {
          if (timer !== undefined) clock.clearTimeout(timer);
        }
        if (timedOut) throw Object.assign(new Error('the request ran past its time limit and was cancelled'), { timedOut: true });
      },
      abort() {
        cancel();
        return end();
      },
      release: end,
    };
  }

  return { run, lease, settings, close: async () => (registry === undefined ? pools.close() : undefined) };
}
