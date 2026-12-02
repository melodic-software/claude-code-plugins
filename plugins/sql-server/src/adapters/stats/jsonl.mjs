import * as nodeFs from 'node:fs/promises';
import { join } from 'node:path';
import { statsRecord } from '../../kernel/ports/stats-record.mjs';

/**
 * A best-effort StatsSink appending JSON lines to `stats-<UTC date>-<pid>.jsonl` in `dir`. `record`
 * queues the line and returns at once; a failed append is reported to `onError` and the line is
 * dropped. `close` resolves once every queued append has settled.
 *
 * @param {{ dir: string, pid: number, now: () => number, fs?: { appendFile: Function }, onError?: (error: Error) => void }} options
 *   `now` is ms since the epoch; `fs` is the subset of node:fs/promises this calls.
 */
export function createJsonlStatsSink({ dir, pid, now, fs = nodeFs, onError = () => {} }) {
  let queue = Promise.resolve();

  const report = (file, error) => {
    const causeClass = error?.code === 'ENOENT' ? 'missing directory' : 'write failed';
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
        queue = queue.then(() => fs.appendFile(file, line)).catch((error) => report(file, error));
      } catch (error) {
        report(file, error);
      }
    },
    close: () => queue,
  };
}
