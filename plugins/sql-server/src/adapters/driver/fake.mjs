import { EventEmitter } from 'node:events';

/**
 * A driver whose connections answer every statement with the given rows and
 * every batch with none. With hang, a statement waits until it is cancelled.
 * log holds each request in the order it ran; connects() counts the connections opened.
 *
 * @param {{ rows?: Record<string, unknown>[], hang?: boolean }} [options]
 */
export function createFakeDriver({ rows = [], hang = false } = {}) {
  const log = [];
  let connects = 0;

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
      connects += 1;
      setImmediate(() => callback(null));
    }

    execSqlBatch(request) {
      log.push({ batch: true, sql: request.sql, parameters: request.parameters });
      setImmediate(() => request.callback(null));
    }

    execSql(request) {
      log.push({ batch: false, sql: request.sql, parameters: request.parameters });
      if (hang) {
        this.waiting = request;
        return;
      }
      setImmediate(() => {
        const names = Object.keys(rows[0] ?? {});
        request.emit('columnMetadata', names.map((colName) => ({ colName })));
        for (const row of rows) request.emit('row', names.map((name) => ({ value: row[name] })));
        request.callback(null);
      });
    }

    cancel() {
      const request = this.waiting;
      this.waiting = undefined;
      if (request) setImmediate(() => request.callback(Object.assign(new Error('Canceled.'), { code: 'ECANCEL' })));
      return request !== undefined;
    }

    close() {
      this.emit('end');
    }
  }

  const driver = { Connection, Request, TYPES: { NVarChar: 'NVarChar' } };
  return { log, connects: () => connects, load: async () => driver };
}
