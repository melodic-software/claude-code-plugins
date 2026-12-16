import { createHash, randomBytes, randomUUID } from 'node:crypto';
import { constants } from 'node:fs';
import * as nodeFs from 'node:fs/promises';
import { isAbsolute, join, relative, sep } from 'node:path';
import { performance } from 'node:perf_hooks';
import { BEFORE_IMAGE_RETENTION_DAYS } from '../../kernel/config/defaults.mjs';
import { redactBeforeImageRows } from '../../kernel/policy/redactor.mjs';
import { AuditUnavailableError, beforeImageRecord, outcomeRecord, pendingRecord, statementShape, textDroppedRecord } from '../../kernel/ports/audit-record.mjs';

const AUDIT_FILE = /^audit-.+\.jsonl$/u;
const BEFORE_IMAGE_FILE = /^before-(\d{4})-(\d{2})-(\d{2})-[A-Za-z0-9_-]+\.json$/u;
const CASE_FOLDING_PLATFORMS = new Set(['win32', 'darwin']);
const APPEND_FLAGS = constants.O_RDWR | constants.O_APPEND | constants.O_CREAT | (constants.O_NOFOLLOW ?? 0);
const CREATE_EXCLUSIVE_FLAGS = constants.O_WRONLY | constants.O_CREAT | constants.O_EXCL | (constants.O_NOFOLLOW ?? 0);
const NEWLINE = 0x0a;
const OWNER_ONLY = 0o600;
const OWNER_ONLY_DIRECTORY = 0o700;
const MS_PER_DAY = 86_400_000;
/** The sink's own subdirectory of the configured directory: the files live there, and only it is ever made owner-only. */
export const AUDIT_HOME = 'sql-server';
/** Subdirectory under AUDIT_HOME holding one owner-only JSON before-image file per write. */
export const BEFORE_IMAGES_DIR = 'before-images';

/** On POSIX, a directory the current user owns that grants no other user anything; Windows checks its ACL instead. */
const ownedPrivately = (stats) => process.platform === 'win32' || (stats.uid === process.getuid?.() && (stats.mode & 0o077) === 0);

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
 * An AuditSink appending JSON lines to `audit-<UTC date>-<pid>-<start ms>-<8 hex>.jsonl` in the
 * `sql-server` subdirectory of `dir`: one file per sink and day, so a reused pid never shares a
 * file; one write per line; never rewritten.
 *
 * The subdirectory is made owner-only before any file is opened in it (mode 0700, a POSIX one owned
 * by another user or open to others is refused, and `protectDirectory`, the Windows ACL helper, runs
 * on it); each file is created with mode 0600, and `protectFile` runs on it before its first line is
 * written. `dir` itself is never changed.
 *
 * @param {{ dir: string, pid: number, now: () => number, refuseInside?: string[], fs?: object,
 *   protectDirectory?: (dir: string) => Promise<void>, protectFile?: (file: string) => Promise<void>,
 *   retentionDays?: number | (() => number | undefined), redact?: (text: string) => string }} options
 *   `now` is ms since the epoch; `refuseInside` lists roots the directory may not resolve inside,
 *   and each must resolve; `fs` is the subset of node:fs/promises this calls; `retentionDays` sets
 *   how many days before-image files stay before pruning; `redact` scrubs credential values in
 *   before-image rows before writing.
 */
export function createJsonlAuditSink({
  dir,
  pid,
  now,
  refuseInside = [],
  fs = nodeFs,
  protectDirectory,
  protectFile,
  retentionDays = BEFORE_IMAGE_RETENTION_DAYS,
  redact = (text) => text,
}) {
  const instance = `${pid}-${Math.round(performance.timeOrigin)}-${randomBytes(4).toString('hex')}`;
  const home = join(dir, AUDIT_HOME);
  const imagesDir = join(home, BEFORE_IMAGES_DIR);
  const protectedFiles = new Set();
  /** @type {Map<string, Promise<void>>} */
  const protectedDirs = new Map();
  let lastPrunedDay;
  const fold = (path) => (CASE_FOLDING_PLATFORMS.has(process.platform) ? path.toLowerCase() : path);
  const realpath = (path) =>
    fs.realpath(path).catch((error) => {
      throw new AuditUnavailableError('unresolvable path', dir, { cause: error });
    });

  async function assertUsable() {
    const stats = await fs.stat(dir).catch((error) => {
      throw new AuditUnavailableError('missing directory', dir, { cause: error });
    });
    if (!stats.isDirectory()) throw new AuditUnavailableError('missing directory', dir);
    const real = fold(await realpath(dir));
    for (const root of refuseInside) {
      const path = relative(fold(await realpath(root)), real);
      if (path === '' || !(path === '..' || path.startsWith(`..${sep}`) || isAbsolute(path))) {
        throw new AuditUnavailableError('inside a refused root', dir);
      }
    }
    await ownPrivateDir(home);
  }

  async function ownPrivateDir(target) {
    const protectFailed = (error) => {
      throw new AuditUnavailableError('protect failed', dir, { cause: error });
    };
    const created = await fs.mkdir(target, { mode: OWNER_ONLY_DIRECTORY }).then(
      () => true,
      (error) => (error?.code === 'EEXIST' ? false : protectFailed(error)),
    );
    const stats = await fs.lstat(target).catch(protectFailed);
    if (stats.isSymbolicLink()) throw new AuditUnavailableError('symbolic link', dir);
    if (!stats.isDirectory() || !ownedPrivately(stats)) protectFailed(new Error(`${target} is not a directory only this user can reach`));
    if (protectDirectory === undefined) return;
    if (created || !protectedDirs.has(target)) {
      const pending = protectDirectory(target).catch((error) => {
        protectedDirs.delete(target);
        throw error;
      });
      protectedDirs.set(target, pending);
    }
    await protectedDirs.get(target).catch(protectFailed);
  }

  async function assertNotLink(file) {
    const stats = await fs.lstat(file).catch((error) => {
      if (error?.code === 'ENOENT') return undefined;
      throw new AuditUnavailableError('write failed', dir, { cause: error });
    });
    if (stats?.isSymbolicLink()) throw new AuditUnavailableError('symbolic link', dir);
  }

  /** True when the file holds bytes and its last byte is not a newline: a torn fragment to close first. */
  async function endsTorn(handle) {
    const { size } = await handle.stat();
    if (size === 0) return false;
    const { bytesRead, buffer } = await handle.read(Buffer.alloc(1), 0, 1, size - 1);
    return bytesRead === 1 && buffer[0] !== NEWLINE;
  }

  async function append(stamp, entry, pendingId) {
    await assertUsable();
    const file = join(home, `audit-${stamp.slice(0, 10)}-${instance}.jsonl`);
    await assertNotLink(file);
    let handle;
    let written = false;
    let causeClass = 'write failed';
    try {
      handle = await fs.open(file, APPEND_FLAGS, OWNER_ONLY);
      if (protectFile !== undefined && !protectedFiles.has(file)) {
        causeClass = 'protect failed';
        await protectFile(file);
        protectedFiles.add(file);
        causeClass = 'write failed';
      }
      const line = `${(await endsTorn(handle)) ? '\n' : ''}${JSON.stringify(entry)}\n`;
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

  async function pruneExpired({ daily = false } = {}) {
    const day = new Date(now()).toISOString().slice(0, 10);
    if (daily && lastPrunedDay === day) return { removed: 0 };
    const days = (typeof retentionDays === 'function' ? retentionDays() : retentionDays) ?? BEFORE_IMAGE_RETENTION_DAYS;
    let dirStats;
    try {
      dirStats = await fs.lstat(imagesDir);
    } catch (error) {
      if (error?.code === 'ENOENT') {
        lastPrunedDay = day;
        return { removed: 0 };
      }
      throw new AuditUnavailableError('read failed', dir, { cause: error });
    }
    if (dirStats.isSymbolicLink() || !dirStats.isDirectory() || !ownedPrivately(dirStats)) {
      throw new AuditUnavailableError('protect failed', dir);
    }
    const names = await fs.readdir(imagesDir).catch((error) => {
      throw new AuditUnavailableError('read failed', dir, { cause: error });
    });
    const cutoff = now() - days * MS_PER_DAY;
    let removed = 0;
    for (const name of names) {
      const match = BEFORE_IMAGE_FILE.exec(name);
      if (match === null) continue;
      const dayEnd = Date.UTC(Number(match[1]), Number(match[2]) - 1, Number(match[3]) + 1);
      if (dayEnd > cutoff) continue;
      const full = join(imagesDir, name);
      const stats = await fs.lstat(full).catch((error) => (error?.code === 'ENOENT' ? undefined : Promise.reject(error)));
      if (stats === undefined || stats.isSymbolicLink() || !stats.isFile()) continue;
      await fs.unlink(full).catch((error) => {
        if (error?.code !== 'ENOENT') throw error;
      });
      removed += 1;
    }
    lastPrunedDay = day;
    return { removed };
  }

  return {
    /** Resolves `{ id }` once the pending line is written and fsynced. */
    async pending(record) {
      const { statementText, keepText, ...fields } = pendingRecord(record);
      const id = randomUUID();
      const time = new Date(now()).toISOString();
      const statementDigest = createHash('sha256').update(statementShape(statementText)).digest('hex');
      const entry = { type: 'pending', id, time, pid, ...fields, statementDigest, ...(keepText ? { statementText } : {}) };
      await append(time, entry, id);
      return { id };
    },

    async outcome(record) {
      const fields = outcomeRecord(record);
      const time = new Date(now()).toISOString();
      await append(time, { type: 'outcome', time, pid, ...fields });
    },

    async textDropped(record) {
      const fields = textDroppedRecord(record);
      const time = new Date(now()).toISOString();
      await append(time, { type: 'text-dropped', time, pid, ...fields });
    },

    /** Writes and fsyncs one owner-only redacted JSON before-image file linked to pendingId. */
    async beforeImage(record) {
      const fields = beforeImageRecord(record);
      await assertUsable();
      await ownPrivateDir(imagesDir);
      const time = new Date(now()).toISOString();
      const day = time.slice(0, 10);
      const fileName = `before-${day}-${fields.pendingId}.json`;
      const file = join(imagesDir, fileName);
      await assertNotLink(file);
      const rows = redactBeforeImageRows(fields.columns, fields.rows, redact);
      const payload = `${JSON.stringify({
        schemaVersion: 1,
        pendingId: fields.pendingId,
        callId: fields.callId,
        time,
        pid,
        environment: fields.environment,
        database: fields.database,
        statementKind: fields.statementKind,
        columns: [...fields.columns],
        rows,
        rowCount: rows.length,
        ...(fields.actions === undefined ? {} : { actions: [...fields.actions] }),
      })}\n`;
      let handle;
      let created = false;
      let causeClass = 'write failed';
      try {
        handle = await fs.open(file, CREATE_EXCLUSIVE_FLAGS, OWNER_ONLY);
        created = true;
        if (protectFile !== undefined) {
          causeClass = 'protect failed';
          await protectFile(file);
          causeClass = 'write failed';
        }
        const { bytesWritten } = await handle.write(payload);
        if (bytesWritten !== Buffer.byteLength(payload)) throw new Error(`short write: ${bytesWritten} bytes`);
        causeClass = 'fsync failed';
        await handle.sync();
        causeClass = 'write failed';
        await handle.close();
        handle = undefined;
      } catch (error) {
        await handle?.close().catch(() => undefined);
        if (created) await fs.unlink(file).catch(() => undefined);
        throw new AuditUnavailableError(causeClass, dir, { cause: error });
      }
      return { file: `${BEFORE_IMAGES_DIR}/${fileName}`, rowCount: rows.length };
    },

    /** Removes before-image files whose UTC date is strictly older than retentionDays (at most once per UTC day when daily is true). */
    pruneBeforeImages: pruneExpired,

    /** Pending lines in any process's file with no outcome line, and the count of lines that do not parse. */
    async unresolved() {
      const readFailed = (error) => {
        throw new AuditUnavailableError('read failed', dir, { cause: error });
      };
      const names = await fs
        .readdir(home)
        .catch(async (error) => {
          if (error?.code !== 'ENOENT') throw error;
          await fs.readdir(dir);
          return [];
        })
        .catch(readFailed);
      const pending = new Map();
      const closed = new Set();
      let corruptLines = 0;
      for (const name of names.filter((n) => AUDIT_FILE.test(n)).sort()) {
        const text = await fs.readFile(join(home, name), 'utf8').catch(readFailed);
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
