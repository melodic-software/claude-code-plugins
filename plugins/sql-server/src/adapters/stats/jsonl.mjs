import { constants } from 'node:fs';
import * as nodeFs from 'node:fs/promises';
import { isAbsolute, join, relative, sep } from 'node:path';
import { statsRecord } from '../../kernel/ports/stats-record.mjs';

const CASE_FOLDING_PLATFORMS = new Set(['win32', 'darwin']);
const APPEND_FLAGS = constants.O_WRONLY | constants.O_APPEND | constants.O_CREAT | (constants.O_NOFOLLOW ?? 0);
const OWNER_ONLY = 0o600;
const OWNER_ONLY_DIRECTORY = 0o700;
/** The sink's own subdirectory of the configured directory: the files live there, and only it is ever made owner-only. */
export const STATS_HOME = 'sql-server';

/** On POSIX, a directory the current user owns that grants no other user anything; Windows checks its ACL instead. */
const ownedPrivately = (stats) => process.platform === 'win32' || (stats.uid === process.getuid?.() && (stats.mode & 0o077) === 0);

class StatsRefusal extends Error {
  constructor(causeClass, cause) {
    super(causeClass, cause === undefined ? undefined : { cause });
    this.causeClass = causeClass;
  }
}

/**
 * A best-effort StatsSink appending JSON lines to `stats-<UTC date>-<pid>.jsonl` in the `sql-server`
 * subdirectory of `dir`. `record` queues the line and returns at once; a failed or refused append is
 * reported to `onError` and the line is dropped. `close` resolves once every queued append has settled.
 *
 * The subdirectory is made owner-only before any file is created in it (mode 0700, a POSIX one owned
 * by another user or open to others is refused, and `protectDirectory`, the Windows ACL helper, runs
 * on it); each file is created with mode 0600, and `protectFile` runs on it, still empty, before its
 * first line is written. `dir` itself is never changed.
 *
 * @param {{ dir: string, pid: number, now: () => number, refuseInside?: string[], fs?: object, onError?: (error: Error) => void,
 *   protectDirectory?: (dir: string) => Promise<void>, protectFile?: (file: string) => Promise<void> }} options
 *   `now` is ms since the epoch; `refuseInside` lists roots the directory may not resolve inside,
 *   and each must resolve; `fs` is the subset of node:fs/promises this calls.
 */
export function createJsonlStatsSink({ dir, pid, now, refuseInside = [], fs = nodeFs, onError = () => {}, protectDirectory, protectFile }) {
  let queue = Promise.resolve();
  const home = join(dir, STATS_HOME);
  const protectedFiles = new Set();
  let homeProtected = false;
  async function ownHome() {
    const created = await fs.mkdir(home, { mode: OWNER_ONLY_DIRECTORY }).then(
      () => true,
      (error) => {
        if (error?.code === 'EEXIST') return false;
        throw error;
      },
    );
    const stats = await fs.lstat(home);
    if (stats.isSymbolicLink()) throw new StatsRefusal('symbolic link');
    if (!stats.isDirectory() || !ownedPrivately(stats)) throw new StatsRefusal('protect failed');
    if (protectDirectory === undefined || (homeProtected && !created)) return;
    await protectDirectory(home).catch((error) => {
      throw new StatsRefusal('protect failed', error);
    });
    homeProtected = true;
  }
  async function protect(file) {
    if (protectFile === undefined || protectedFiles.has(file)) return;
    await fs.appendFile(file, '', { flag: APPEND_FLAGS, mode: OWNER_ONLY });
    await protectFile(file).catch((error) => {
      throw new StatsRefusal('protect failed', error);
    });
    protectedFiles.add(file);
  }
  const fold = (path) => (CASE_FOLDING_PLATFORMS.has(process.platform) ? path.toLowerCase() : path);
  const realpath = (path) =>
    fs.realpath(path).catch((error) => {
      throw new StatsRefusal('unresolvable path', error);
    });

  async function assertWritable(file) {
    if (refuseInside.length > 0) {
      const real = fold(await realpath(dir));
      for (const root of refuseInside) {
        const path = relative(fold(await realpath(root)), real);
        if (path === '' || !(path === '..' || path.startsWith(`..${sep}`) || isAbsolute(path))) throw new StatsRefusal('inside a refused root');
      }
    }
    await ownHome();
    const stats = await fs.lstat(file).catch((error) => {
      if (error?.code === 'ENOENT') return undefined;
      throw error;
    });
    if (stats?.isSymbolicLink()) throw new StatsRefusal('symbolic link');
  }

  const report = (file, error) => {
    const causeClass = error?.causeClass ?? (error?.code === 'ENOENT' ? 'missing directory' : 'write failed');
    try {
      onError(new Error(`stats line not written to ${file}: ${causeClass}`, { cause: error }));
    } catch {}
  };

  return {
    record(fields) {
      let file = dir;
      try {
        const time = new Date(now()).toISOString();
        file = join(home, `stats-${time.slice(0, 10)}-${pid}.jsonl`);
        const line = `${JSON.stringify({ time, pid, ...statsRecord(fields) })}\n`;
        queue = queue
          .then(async () => {
            await assertWritable(file);
            await protect(file);
            await fs.appendFile(file, line, { flag: APPEND_FLAGS, mode: OWNER_ONLY });
          })
          .catch((error) => report(file, error));
      } catch (error) {
        report(file, error);
      }
    },
    close: () => queue,
  };
}
