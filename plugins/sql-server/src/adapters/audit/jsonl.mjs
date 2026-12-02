import { createHash, randomUUID } from 'node:crypto';
import * as nodeFs from 'node:fs/promises';
import { isAbsolute, join, relative, resolve, sep } from 'node:path';
import { AuditUnavailableError, outcomeRecord, pendingRecord } from '../../kernel/ports/audit-record.mjs';

const AUDIT_FILE = /^audit-.+\.jsonl$/u;

const isString = (value) => typeof value === 'string';

/** The line's object, or undefined for a line that does not parse to one (a torn last line after a crash). */
function parseLine(line) {
  try {
    const entry = JSON.parse(line);
    return typeof entry === 'object' && entry !== null && !Array.isArray(entry) ? entry : undefined;
  } catch {
    return undefined;
  }
}

/**
 * An AuditSink appending JSON lines to `audit-<UTC date>-<pid>.jsonl` in `dir`: one file per
 * process and day, one write per line, never rewritten.
 *
 * @param {{ dir: string, pid: number, now: () => number, refuseInside?: string[], fs?: object }} options
 *   `now` is ms since the epoch; `refuseInside` lists roots the directory may not resolve inside;
 *   `fs` is the subset of node:fs/promises this calls.
 */
export function createJsonlAuditSink({ dir, pid, now, refuseInside = [], fs = nodeFs }) {
  const fold = (path) => (process.platform === 'win32' ? path.toLowerCase() : path);
  const realOrResolved = (path) => fs.realpath(path).catch(() => resolve(path));

  async function assertUsable() {
    const stats = await fs.stat(dir).catch((error) => {
      throw new AuditUnavailableError('missing directory', dir, { cause: error });
    });
    if (!stats.isDirectory()) throw new AuditUnavailableError('missing directory', dir);
    const real = fold(await realOrResolved(dir));
    for (const root of refuseInside) {
      const path = relative(fold(await realOrResolved(root)), real);
      if (path === '' || !(path === '..' || path.startsWith(`..${sep}`) || isAbsolute(path))) {
        throw new AuditUnavailableError('inside a refused root', dir);
      }
    }
  }

  async function append(stamp, entry, pendingId) {
    await assertUsable();
    const file = join(dir, `audit-${stamp.slice(0, 10)}-${pid}.jsonl`);
    const line = `${JSON.stringify(entry)}\n`;
    let handle;
    let written = false;
    let causeClass = 'write failed';
    try {
      handle = await fs.open(file, 'a');
      const { bytesWritten } = await handle.write(line);
      if (bytesWritten !== Buffer.byteLength(line)) throw new Error(`short write: ${bytesWritten} bytes`);
      written = true;
      causeClass = 'fsync failed';
      await handle.sync();
      causeClass = 'write failed';
      await handle.close();
      handle = undefined;
    } catch (error) {
      await handle?.close().catch(() => undefined);
      throw new AuditUnavailableError(causeClass, dir, { cause: error, pendingId: written ? pendingId : undefined });
    }
  }

  return {
    /** Resolves `{ id }` once the pending line is written and fsynced. */
    async pending(record) {
      const { statementText, keepText, ...fields } = pendingRecord(record);
      const id = randomUUID();
      const time = new Date(now()).toISOString();
      const statementDigest = createHash('sha256').update(statementText).digest('hex');
      const entry = { type: 'pending', id, time, pid, ...fields, statementDigest, ...(keepText ? { statementText } : {}) };
      await append(time, entry, id);
      return { id };
    },

    async outcome(record) {
      const fields = outcomeRecord(record);
      const time = new Date(now()).toISOString();
      await append(time, { type: 'outcome', time, pid, ...fields });
    },

    /** Pending lines in any process's file with no outcome line, and the count of lines that do not parse. */
    async unresolved() {
      const readFailed = (error) => {
        throw new AuditUnavailableError('read failed', dir, { cause: error });
      };
      const names = await fs.readdir(dir).catch(readFailed);
      const pending = new Map();
      const closed = new Set();
      let corruptLines = 0;
      for (const name of names.filter((n) => AUDIT_FILE.test(n)).sort()) {
        const text = await fs.readFile(join(dir, name), 'utf8').catch(readFailed);
        for (const line of text.split('\n')) {
          if (line === '') continue;
          const entry = parseLine(line);
          if (entry?.type === 'pending' && [entry.environment, entry.id, entry.time].every(isString)) {
            pending.set(entry.id, { environment: entry.environment, id: entry.id, time: entry.time });
          } else if (entry?.type === 'outcome' && isString(entry.pendingId)) {
            closed.add(entry.pendingId);
          } else if (entry === undefined || entry.type === 'pending' || entry.type === 'outcome') {
            corruptLines += 1;
          }
        }
      }
      return { records: [...pending.values()].filter(({ id }) => !closed.has(id)), corruptLines };
    },
  };
}
