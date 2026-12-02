import assert from 'node:assert/strict';
import { mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync } from 'node:fs';
import * as fsp from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, describe, it } from 'node:test';
import { createFakeStatsSink } from '../../src/adapters/stats/fake.mjs';
import { STATS_HOME, createJsonlStatsSink } from '../../src/adapters/stats/jsonl.mjs';
import { statsSinkContract } from './stats-sink-contract.mjs';

const FIXED_NOW = Date.UTC(2026, 11, 1, 12, 0, 0);
const FILE = 'stats-2026-12-01-4242.jsonl';
const fileIn = (dir) => join(dir, STATS_HOME, FILE);
const SENTINEL = 'zq_sentinel_7731';
const CALL = { client: 'claude-code', tool: 'query', environment: 'alpha', outcome: 'committed', durationMs: 9, rows: 3, truncated: false, inFlight: 1, poolsOpen: 1 };

const dirs = [];
const sinks = [];
after(async () => {
  await Promise.all(sinks.map((sink) => sink.close()));
  for (const dir of dirs) rmSync(dir, { recursive: true, force: true });
});

function tempDir(purpose) {
  const dir = mkdtempSync(join(tmpdir(), `sql-server-stats-${purpose}-`));
  dirs.push(dir);
  return dir;
}

function sinkFor(dir, options = {}) {
  const sink = createJsonlStatsSink({ dir, pid: 4242, now: () => FIXED_NOW, ...options });
  if (options.fs === undefined) sinks.push(sink);
  return sink;
}

const linesOf = (file) => readFileSync(file, 'utf8').split('\n').filter(Boolean).map((line) => JSON.parse(line));

describe('the StatsSink port contract', () => {
  statsSinkContract('jsonl', () => sinkFor(tempDir('contract')));
  statsSinkContract('fake', () => createFakeStatsSink());
});

describe('the JSONL stats sink', () => {
  it('STATS-SINK record returns undefined while the append never settles', () => {
    let appends = 0;
    const sink = sinkFor(tempDir('pending'), {
      fs: {
        appendFile: () => {
          appends += 1;
          return new Promise(() => {});
        },
      },
    });
    assert.equal(sink.record(CALL), undefined);
    assert.equal(appends, 0, 'no file operation started before record returned');
  });

  it('STATS-SINK writes each call as one parsing line in stats-<date>-<pid>.jsonl', async () => {
    const dir = tempDir('lines');
    const sink = sinkFor(dir);
    sink.record(CALL);
    sink.record({ ...CALL, tool: 'write', rows: 1 });
    await sink.close();
    assert.deepEqual(readdirSync(dir), [STATS_HOME]);
    assert.deepEqual(readdirSync(join(dir, STATS_HOME)), [FILE]);
    assert.deepEqual(linesOf(fileIn(dir)), [
      { time: '2026-12-01T12:00:00.000Z', pid: 4242, ...CALL },
      { time: '2026-12-01T12:00:00.000Z', pid: 4242, ...CALL, tool: 'write', rows: 1 },
    ]);
  });

  it('STATS-SINK never writes SQL passed under sql or statement', async () => {
    const dir = tempDir('sql');
    const sink = sinkFor(dir);
    sink.record({ ...CALL, sql: `SELECT ${SENTINEL}`, statement: `DELETE FROM ${SENTINEL}` });
    await sink.close();
    for (const file of readdirSync(join(dir, STATS_HOME))) assert.ok(!readFileSync(join(dir, STATS_HOME, file), 'utf8').includes(SENTINEL), `${file} holds no SQL`);
    assert.deepEqual(linesOf(fileIn(dir)), [{ time: '2026-12-01T12:00:00.000Z', pid: 4242, ...CALL }]);
  });

  it('STATS-SINK reports a missing directory once through onError and never throws', async () => {
    const dir = join(tempDir('missing'), 'absent');
    const errors = [];
    const sink = sinkFor(dir, { onError: (error) => errors.push(error) });
    assert.doesNotThrow(() => sink.record({ ...CALL, sql: SENTINEL }));
    await sink.close();
    assert.equal(errors.length, 1);
    assert.ok(errors[0].message.includes(fileIn(dir)), errors[0].message);
    assert.match(errors[0].message, /missing directory/);
    assert.ok(!errors[0].message.includes(SENTINEL));
  });

  it('STATS-SINK reports a throwing append once and drops the line', async () => {
    const errors = [];
    for (const appendFile of [
      () => {
        throw new Error('EIO: injected append failure');
      },
      () => Promise.reject(new Error('EIO: injected append failure')),
    ]) {
      const sink = sinkFor(tempDir('throws'), { fs: { ...fsp, appendFile }, onError: (error) => errors.push(error) });
      assert.doesNotThrow(() => sink.record(CALL));
      await sink.close();
    }
    assert.equal(errors.length, 2, 'one report per failed append');
    for (const error of errors) assert.match(error.message, /write failed/);
  });

  it('STATS-SINK swallows an onError that throws', async () => {
    const sink = sinkFor(join(tempDir('onerror'), 'absent'), {
      onError: () => {
        throw new Error('injected onError failure');
      },
    });
    assert.doesNotThrow(() => sink.record(CALL));
    await sink.close();
  });

  it('STATS-SINK close resolves only after every queued append has landed', async () => {
    const dir = tempDir('close');
    const landed = [];
    const sink = sinkFor(dir, {
      fs: {
        ...fsp,
        appendFile: (file, line) =>
          new Promise((resolve) => {
            setTimeout(() => {
              landed.push(line);
              resolve(fsp.appendFile(file, line));
            }, 20);
          }),
      },
    });
    sink.record(CALL);
    sink.record(CALL);
    sink.record(CALL);
    await sink.close();
    assert.equal(landed.length, 3);
    assert.equal(linesOf(fileIn(dir)).length, 3);
  });

  /** Records one call and returns what onError saw and which files the directory holds afterwards. */
  async function recordOnce(dir, options) {
    const errors = [];
    const sink = sinkFor(dir, { ...options, onError: (error) => errors.push(error) });
    assert.doesNotThrow(() => sink.record(CALL));
    await sink.close();
    return { errors, files: readdirSync(dir) };
  }

  it('STATS-SINK refuses a directory inside a refused root', async () => {
    const root = tempDir('inside');
    const dir = join(root, 'stats');
    mkdirSync(dir);
    const { errors, files } = await recordOnce(dir, { refuseInside: [root] });
    assert.equal(errors.length, 1);
    assert.match(errors[0].message, /inside a refused root/);
    assert.deepEqual(files, []);
  });

  it('STATS-SINK refuses when a refused root does not resolve', async () => {
    const dir = tempDir('realpath');
    const { errors, files } = await recordOnce(dir, { refuseInside: [join(dir, 'no-such-root')] });
    assert.equal(errors.length, 1);
    assert.match(errors[0].message, /unresolvable path/);
    assert.deepEqual(files, []);
  });

  for (const [where, linked] of [['the file path', (path) => path.endsWith('.jsonl')], ['its own subdirectory', (path) => path.endsWith(STATS_HOME)]]) {
    it(`STATS-SINK refuses to append through a symbolic link or junction at ${where}`, async () => {
      const dir = tempDir('symlink');
      const lstat = async (path) => (linked(String(path)) ? { isSymbolicLink: () => true } : fsp.lstat(path));
      const { errors } = await recordOnce(dir, { fs: { ...fsp, lstat } });
      assert.equal(errors.length, 1);
      assert.match(errors[0].message, /symbolic link/);
      assert.deepEqual(readdirSync(join(dir, STATS_HOME)), []);
    });
  }
});
