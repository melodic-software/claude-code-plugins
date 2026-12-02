import { constants } from 'node:fs';
import * as nodeFs from 'node:fs/promises';
import { isAbsolute, join, relative, sep } from 'node:path';
import { statsRecord } from '../../kernel/ports/stats-record.mjs';

const CASE_FOLDING_PLATFORMS = new Set(['win32', 'darwin']);
const APPEND_FLAGS = constants.O_WRONLY | constants.O_APPEND | constants.O_CREAT | (constants.O_NOFOLLOW ?? 0);

class StatsRefusal extends Error {
  constructor(causeClass, cause) {
    super(causeClass, cause === undefined ? undefined : { cause });
    this.causeClass = causeClass;
  }
}

/**
 * A best-effort StatsSink appending JSON lines to `stats-<UTC date>-<pid>.jsonl` in `dir`. `record`
 * queues the line and returns at once; a failed or refused append is reported to `onError` and the
 * line is dropped. `close` resolves once every queued append has settled.
 *
 * @param {{ dir: string, pid: number, now: () => number, refuseInside?: string[], fs?: object, onError?: (error: Error) => void }} options
 *   `now` is ms since the epoch; `refuseInside` lists roots the directory may not resolve inside,
 *   and each must resolve; `fs` is the subset of node:fs/promises this calls.
 */
export function createJsonlStatsSink({ dir, pid, now, refuseInside = [], fs = nodeFs, onError = () => {} }) {
  let queue = Promise.resolve();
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
    } catch {
      // A failing error reporter must not fail the call that is being counted.
    }
  };

  return {
    record(fields) {
      let file = dir;
      try {
        const time = new Date(now()).toISOString();
        file = join(dir, `stats-${time.slice(0, 10)}-${pid}.jsonl`);
        const line = `${JSON.stringify({ time, pid, ...statsRecord(fields) })}\n`;
        queue = queue
          .then(async () => {
            await assertWritable(file);
            await fs.appendFile(file, line, { flag: APPEND_FLAGS });
          })
          .catch((error) => report(file, error));
      } catch (error) {
        report(file, error);
      }
    },
    close: () => queue,
  };
}
