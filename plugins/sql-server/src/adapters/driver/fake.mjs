import { EventEmitter } from 'node:events';
import { DriverError } from '../../kernel/session/driver-error.mjs';

const later = (fn) => setImmediate(fn);

/**
 * A Driver for tests, at the port. Every statement answers with rows (or what answer returns),
 * every batch with none except the @@TRANCOUNT probe, which reports trancount.
 *
 * - hang: a statement waits until it is cancelled.
 * - connectHang: open never finishes until aborted; closing the half-open connection reports
 *   its end only when closeEnds is true.
 * - connectError(attempt, target): a DriverError (or its { kind, number, transient } fields) to fail open with.
 * - answer(sql, context): rows, an Error to fail with, or 'hang', for a statement or a batch.
 * - lossAfterSend(sql): true ends the connection once the statement is sent.
 * - openThrows, closeThrows: an error open or close throws synchronously.
 *
 * log holds every open, request, cancel, reset and close in order; connects() counts opens
 * that reached the server, sends() counts statements sent.
 * load() gives the same behavior as a tedious-shaped module, for createTediousExecutor.
 *
 * @param {object} [options]
 */
export function createFakeDriver({
  rows = [],
  hang = false,
  connectHang = false,
  closeEnds = true,
  connectError,
  answer,
  lossAfterSend,
  trancount = 0,
  openThrows,
  closeThrows,
} = {}) {
  const log = [];
  let connects = 0;
  let attempts = 0;
  let sends = 0;
  let sequence = 0;
  const state = { trancount, open: 0, maxOpen: 0, connections: [] };

  function openCore(target, { signal } = {}) {
    if (openThrows) throw openThrows;
    attempts += 1;
    const id = ++sequence;
    log.push({ event: 'open', id, target });
    const failure = typeof connectError === 'function' ? connectError(attempts, target) : connectError;
    const hangs = typeof connectHang === 'function' ? connectHang(attempts, target) : connectHang;
    let ended = false;
    let endedResolve;
    const endedPromise = new Promise((resolve) => {
      endedResolve = resolve;
    });
    const end = () => {
      if (ended) return;
      ended = true;
      state.open -= 1;
      log.push({ event: 'closed', id });
      endedResolve();
    };
    state.open += 1;
    state.maxOpen = Math.max(state.maxOpen, state.open);
    const close = () => {
      log.push({ event: 'close', id });
      if (closeThrows) {
        later(end);
        throw closeThrows;
      }
      if (hangs && !closeEnds && !connected) return endedPromise;
      later(end);
      return endedPromise;
    };
    let connected = false;
    let current = null;
    let broken = false;

    const connection = {
      id,
      target,
      broken: () => broken || ended,
      runBatch(sql, { statement = false, params = {}, onColumns, onRow } = {}) {
        log.push({ event: 'request', id, batch: !statement, sql, parameters: params });
        return new Promise((resolve, reject) => {
          if (ended) {
            reject(new DriverError('Connection closed before request completed.', { kind: 'closed', code: 'ECLOSE' }));
            return;
          }
          const request = { resolve, reject, canceled: false };
          current = request;
          const finish = (error) => {
            if (current !== request) return;
            current = null;
            if (error) reject(error);
            else resolve();
          };
          request.finish = finish;
          if (!statement) {
            later(() => {
              if (/@@TRANCOUNT AS trancount/.test(sql)) {
                onColumns?.(['trancount']);
                onRow?.([state.trancount]);
              }
              const reply = answer?.(sql, { batch: true, connection });
              if (reply === 'hang') return;
              if (reply instanceof Error) finish(reply);
              else {
                if (Array.isArray(reply)) emitRows(reply, request, onColumns, onRow);
                else if (Array.isArray(reply?.sets)) {
                  for (const set of reply.sets) {
                    if (request.canceled) break;
                    emitRows(set, request, onColumns, onRow);
                  }
                }
                finish(request.canceled ? new DriverError('Canceled.', { kind: 'cancel', code: 'ECANCEL' }) : undefined);
              }
            });
            return;
          }
          sends += 1;
          if (lossAfterSend?.(sql)) {
            later(() => {
              broken = true;
              end();
              finish(new DriverError('Connection lost - read ECONNRESET', { kind: 'closed', code: 'ESOCKET' }));
            });
            return;
          }
          const reply = answer ? answer(sql, { batch: false, connection, params }) : rows;
          if (reply === 'hang' || (hang && answer === undefined)) return;
          later(() => {
            if (reply instanceof Error) {
              finish(reply);
              return;
            }
            emitRows(reply, request, onColumns, onRow);
            finish(request.canceled ? new DriverError('Canceled.', { kind: 'cancel', code: 'ECANCEL' }) : undefined);
          });
        });
      },
      cancel() {
        log.push({ event: 'cancel', id });
        const request = current;
        if (!request) return;
        request.canceled = true;
        later(() => request.finish(new DriverError('Canceled.', { kind: 'cancel', code: 'ECANCEL' })));
      },
      reset() {
        log.push({ event: 'reset', id });
        return new Promise((resolve) => later(resolve));
      },
      close,
      emitError() {
        broken = true;
      },
    };

    return new Promise((resolve, reject) => {
      const onAbort = () => {
        reject(new DriverError('the connection attempt was abandoned', { kind: 'aborted', closed: close() }));
      };
      if (signal?.aborted) {
        onAbort();
        return;
      }
      signal?.addEventListener('abort', onAbort, { once: true });
      if (hangs) return;
      later(() => {
        signal?.removeEventListener('abort', onAbort);
        if (signal?.aborted) return;
        if (failure) {
          const error = failure instanceof DriverError ? failure : new DriverError(failure.message ?? 'Login failed.', failure);
          error.closed = close();
          reject(error);
          return;
        }
        connects += 1;
        connected = true;
        state.connections.push(connection);
        resolve(connection);
      });
    });
  }

  function emitRows(reply, request, onColumns, onRow) {
    if (reply && !Array.isArray(reply) && Array.isArray(reply.columns) && Array.isArray(reply.rows)) {
      onColumns?.(reply.columns);
      for (const row of reply.rows) {
        if (request.canceled) return;
        onRow?.(row);
      }
      return;
    }
    const list = reply ?? [];
    const names = Object.keys(list[0] ?? {});
    onColumns?.(names);
    for (const row of list) {
      if (request.canceled) return;
      onRow?.(names.map((name) => row[name]));
    }
  }

  return {
    log,
    state,
    connects: () => connects,
    attempts: () => attempts,
    sends: () => sends,
    open: openCore,
    load: async () => tediousShaped(openCore),
  };
}

/** The same fake behind a tedious-shaped module, so createTediousExecutor can drive it. */
function tediousShaped(openCore) {
  class Request extends EventEmitter {
    constructor(sql, callback) {
      super();
      this.sql = sql;
      this.callback = callback;
      this.parameters = {};
    }

    addParameter(name, type, value) {
      this.parameters[name] = value;
    }
  }

  class Connection extends EventEmitter {
    constructor(config) {
      super();
      this.config = config;
    }

    connect(callback) {
      const { options } = this.config;
      openCore({ server: this.config.server, port: options.port, instanceName: options.instanceName, database: options.database }).then(
        (core) => {
          this.core = core;
          callback(null);
        },
        (error) => callback(Object.assign(new Error(error.message), { code: error.kind === 'login' ? 'ELOGIN' : 'ESOCKET' })),
      );
    }

    run(request, statement) {
      this.core
        .runBatch(request.sql, {
          statement,
          params: request.parameters,
          onColumns: (names) => request.emit('columnMetadata', names.map((colName) => ({ colName }))),
          onRow: (values) => request.emit('row', values.map((value) => ({ value }))),
        })
        .then(
          () => request.callback(null),
          (error) => request.callback(Object.assign(new Error(error.message), { code: error.code, number: error.number })),
        );
    }

    execSqlBatch(request) {
      this.run(request, false);
    }

    execSql(request) {
      this.run(request, true);
    }

    cancel() {
      this.core?.cancel();
      return true;
    }

    reset(callback) {
      this.core.reset().then(() => callback(null));
    }

    close() {
      if (!this.core) {
        this.emit('end');
        return;
      }
      this.core.close().then(() => this.emit('end'));
    }
  }

  return { Connection, Request, TYPES: { NVarChar: 'NVarChar' } };
}
