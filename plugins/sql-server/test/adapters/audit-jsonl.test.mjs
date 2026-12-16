import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { appendFileSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync } from 'node:fs';
import * as fsp from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, describe, it } from 'node:test';
import { AUDIT_HOME, BEFORE_IMAGES_DIR, createJsonlAuditSink } from '../../src/adapters/audit/jsonl.mjs';
import { createRedactor } from '../../src/kernel/policy/redactor.mjs';
import { AuditUnavailableError, beforeImageRecord, outcomeRecord, pendingRecord } from '../../src/kernel/ports/audit-record.mjs';

const AUDIT_URL = new URL('../../src/adapters/audit/jsonl.mjs', import.meta.url).href;
const RECORD_URL = new URL('../../src/kernel/ports/audit-record.mjs', import.meta.url).href;
const FIXED_NOW = Date.UTC(2026, 11, 1, 12, 0, 0);
const SENTINELS = ['zq-sentinel-7731', 'zq_sentinel_7731', 'ZQ_SENTINEL'];
const [SENTINEL] = SENTINELS;
const CASE_FOLDING = process.platform === 'win32' || process.platform === 'darwin';

const RECORD = {
  callId: 'call-1',
  environment: 'alpha',
  database: 'shop_main',
  tool: 'write',
  statementKind: 'UPDATE',
  statementText: 'UPDATE t SET a = 1 WHERE id = 2',
  expectedRows: 1,
};

/** Every string field but `environment` holds a sentinel, valid for its field's form. */
const SENTINEL_RECORD = {
  callId: SENTINEL,
  environment: 'alpha',
  database: SENTINEL,
  tool: 'zq_sentinel_7731',
  statementKind: 'ZQ_SENTINEL',
  statementText: `UPDATE t SET note = '${SENTINEL}'`,
  keepText: true,
  serverIdentity: { serverName: SENTINEL },
  dryRunId: SENTINEL,
};

const dirs = [];
after(() => {
  for (const dir of dirs) rmSync(dir, { recursive: true, force: true });
});

function tempDir(purpose) {
  const dir = mkdtempSync(join(tmpdir(), `sql-server-audit-${purpose}-`));
  dirs.push(dir);
  return dir;
}

const sinkFor = (dir, options = {}) => createJsonlAuditSink({ dir, pid: 4242, now: () => FIXED_NOW, ...options });
const linesOf = (file) => readFileSync(file, 'utf8').split('\n').filter(Boolean).map((line) => JSON.parse(line));
const homeOf = (dir) => join(dir, AUDIT_HOME);
const auditFiles = (dir) => readdirSync(homeOf(dir)).filter((name) => name.startsWith('audit-'));
function fileIn(dir) {
  const names = auditFiles(dir);
  assert.equal(names.length, 1, `one audit file in ${dir}`);
  return join(homeOf(dir), names[0]);
}
const holdsNoSentinel = (text, what) => {
  for (const sentinel of SENTINELS) assert.ok(!text.includes(sentinel), `${what} holds no record value`);
};
const namePattern = (pid) => new RegExp(`^audit-2026-12-01-${pid}-[0-9]+-[0-9a-f]{8}\\.jsonl$`, 'u');

/** node:fs/promises with a log of each file-handle write, fsync and close, and an optional fault at one call. */
function seamFs(fault, log = []) {
  return {
    ...fsp,
    async open(path, flags) {
      log.push('open');
      if (fault === 'open') throw new Error('EACCES: injected open failure');
      const handle = await fsp.open(path, flags);
      return {
        stat: (...args) => handle.stat(...args),
        read: (...args) => handle.read(...args),
        async write(...args) {
          log.push('write');
          if (fault === 'write') throw new Error('EIO: injected write failure');
          return handle.write(...args);
        },
        async sync() {
          log.push('fsync');
          if (fault === 'fsync') throw new Error('EIO: injected fsync failure');
          return handle.sync();
        },
        async close() {
          log.push('close');
          return handle.close();
        },
      };
    },
  };
}

async function rejectsUnavailable(promise, causeClass) {
  await assert.rejects(promise, (error) => {
    assert.ok(error instanceof AuditUnavailableError, `an AuditUnavailableError, not ${error}`);
    assert.equal(error.code, 'audit-unavailable');
    assert.equal(error.causeClass, causeClass);
    holdsNoSentinel(error.message, 'the error message');
    return true;
  });
}

/** Runs ESM code in a child node, with no shell; argv[1..] are the arguments. */
function runChild(code, args) {
  return new Promise((resolve, reject) => {
    const child = spawn(process.execPath, ['--input-type=module', '-e', code, ...args], { stdio: ['ignore', 'pipe', 'pipe'] });
    let stderr = '';
    child.stderr.on('data', (chunk) => {
      stderr += chunk;
    });
    child.stdout.resume();
    child.on('error', reject);
    child.on('close', (status) => resolve({ pid: child.pid, status, stderr }));
  });
}

const PAIRS_CHILD = `
const [dir, auditUrl, recordUrl, now] = process.argv.slice(1);
const { createJsonlAuditSink } = await import(auditUrl);
const { pendingRecord, outcomeRecord } = await import(recordUrl);
const sink = createJsonlAuditSink({ dir, pid: process.pid, now: () => Number(now) });
for (let k = 0; k < 200; k += 1) {
  const { id } = await sink.pending(pendingRecord({ callId: 'c' + k, environment: 'alpha', database: 'shop_main', tool: 'write', statementKind: 'DELETE', statementText: 'DELETE FROM t WHERE id = ' + k }));
  await sink.outcome(outcomeRecord({ pendingId: id, outcome: 'committed', actualRows: 1 }));
}
`;

const CRASH_CHILD = `
const [dir, auditUrl, recordUrl, now, record] = process.argv.slice(1);
const { createJsonlAuditSink } = await import(auditUrl);
const { pendingRecord } = await import(recordUrl);
const sink = createJsonlAuditSink({ dir, pid: process.pid, now: () => Number(now) });
await sink.pending(pendingRecord(JSON.parse(record)));
process.exit(1);
`;

describe('the JSONL audit sink refuses to record', () => {
  const record = pendingRecord({ ...SENTINEL_RECORD });

  it('S98 (1) when the directory does not exist', async () => {
    await rejectsUnavailable(sinkFor(join(tempDir('missing'), 'absent')).pending(record), 'missing directory');
  });

  it('S98 (1) when the directory is inside a refused root, writing nothing', async () => {
    const root = tempDir('inside');
    const dir = join(root, 'audit');
    mkdirSync(dir);
    await rejectsUnavailable(sinkFor(dir, { refuseInside: [root] }).pending(record), 'inside a refused root');
    assert.deepEqual(readdirSync(dir), []);
  });

  it('S98 (1) when a refused root differs only in case: inside where the platform folds case, unresolvable elsewhere', async () => {
    const root = tempDir('case');
    const dir = join(root, 'audit');
    mkdirSync(dir);
    const sink = sinkFor(dir, { refuseInside: [root.toUpperCase()] });
    await rejectsUnavailable(sink.pending(record), CASE_FOLDING ? 'inside a refused root' : 'unresolvable path');
    assert.deepEqual(readdirSync(dir), []);
  });

  it('REALPATH refuses when a refused root does not resolve, never falling back to the unresolved path', async () => {
    const dir = tempDir('realpath');
    await rejectsUnavailable(sinkFor(dir, { refuseInside: [join(dir, 'no-such-root')] }).pending(record), 'unresolvable path');
    assert.deepEqual(readdirSync(dir), []);
  });

  for (const [where, linked] of [['the file path', (path) => path.endsWith('.jsonl')], ['its own subdirectory', (path) => path.endsWith(AUDIT_HOME)]]) {
    it(`SYMLINK refuses to append through a symbolic link or junction at ${where}`, async () => {
      const dir = tempDir('symlink');
      const fs = { ...fsp, lstat: async (path) => (linked(String(path)) ? { isSymbolicLink: () => true } : fsp.lstat(path)) };
      await rejectsUnavailable(sinkFor(dir, { fs }).pending(record), 'symbolic link');
      assert.deepEqual(auditFiles(dir), []);
    });
  }

  it('S98 (1) when the write throws', async () => {
    await rejectsUnavailable(sinkFor(tempDir('write'), { fs: seamFs('write') }).pending(record), 'write failed');
  });

  it('S98 (1) when opening the file throws', async () => {
    await rejectsUnavailable(sinkFor(tempDir('open'), { fs: seamFs('open') }).pending(record), 'write failed');
  });

  it('S98 (1) when the fsync throws', async () => {
    await rejectsUnavailable(sinkFor(tempDir('fsync'), { fs: seamFs('fsync') }).pending(record), 'fsync failed');
  });
});

describe('the JSONL audit sink records', () => {
  it('S98 (2) a pending line opened, written and fsynced before pending resolves, then its outcome', async () => {
    const dir = tempDir('order');
    const log = [];
    const sink = sinkFor(dir, { fs: seamFs(undefined, log) });
    const { id } = await sink.pending(pendingRecord(RECORD));
    log.push('resolved');
    assert.deepEqual(log, ['open', 'write', 'fsync', 'close', 'resolved']);
    const [pending] = linesOf(fileIn(dir));
    assert.equal(pending.id, id);
    assert.match(id, /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/u);

    await sink.outcome(outcomeRecord({ pendingId: id, outcome: 'committed', actualRows: 1 }));
    const lines = linesOf(fileIn(dir));
    assert.equal(lines.length, 2);
    assert.deepEqual(lines[1], {
      type: 'outcome',
      time: '2026-12-01T12:00:00.000Z',
      pid: 4242,
      pendingId: id,
      outcome: 'committed',
      actualRows: 1,
      cancelled: false,
    });
    const { statementDigest, ...rest } = lines[0];
    assert.match(statementDigest, /^[0-9a-f]{64}$/u);
    assert.deepEqual(rest, {
      type: 'pending',
      id,
      time: '2026-12-01T12:00:00.000Z',
      pid: 4242,
      callId: 'call-1',
      environment: 'alpha',
      database: 'shop_main',
      tool: 'write',
      statementKind: 'UPDATE',
      expectedRows: 1,
    });
  });

  it('S98 (3) an outcome write failure rejects and leaves the pending line unchanged', async () => {
    const dir = tempDir('outcome');
    const { id } = await sinkFor(dir).pending(pendingRecord(RECORD));
    const file = fileIn(dir);
    const before = readFileSync(file, 'utf8');
    await rejectsUnavailable(sinkFor(dir, { fs: seamFs('write') }).outcome(outcomeRecord({ pendingId: id, outcome: 'committed' })), 'write failed');
    assert.equal(readFileSync(file, 'utf8'), before);
  });

  it('S98 (4) two processes writing 200 pairs each keep one file each, every line parsing', async () => {
    const dir = tempDir('two');
    const args = [dir, AUDIT_URL, RECORD_URL, String(FIXED_NOW)];
    const children = await Promise.all([runChild(PAIRS_CHILD, args), runChild(PAIRS_CHILD, args)]);
    for (const child of children) assert.equal(child.status, 0, child.stderr);
    const files = auditFiles(dir);
    assert.equal(files.length, 2);
    for (const { pid } of children) assert.equal(files.filter((name) => namePattern(pid).test(name)).length, 1, `one file names pid ${pid}`);
    for (const file of files) {
      const lines = linesOf(join(homeOf(dir), file));
      assert.equal(lines.length, 400, `${file} holds 200 pending and 200 outcome lines`);
    }
    assert.deepEqual(await sinkFor(dir).unresolved(), { records: [], corruptLines: 0 });
  });

  it('PIDREUSE two sinks with the same pid never share a file', async () => {
    const dir = tempDir('pidreuse');
    await sinkFor(dir).pending(pendingRecord(RECORD));
    await sinkFor(dir).pending(pendingRecord(RECORD));
    const files = auditFiles(dir);
    assert.equal(files.length, 2);
    for (const name of files) assert.match(name, namePattern(4242));
  });

  it('TORN a record appended after a torn fragment starts on its own line and parses', async () => {
    const dir = tempDir('tornappend');
    const sink = sinkFor(dir);
    const first = await sink.pending(pendingRecord(RECORD));
    appendFileSync(fileIn(dir), '{"type":"outcome","pendingId":"');
    const second = await sink.pending(pendingRecord(RECORD));
    const lines = readFileSync(fileIn(dir), 'utf8').split('\n').filter(Boolean);
    assert.equal(lines.length, 3);
    assert.equal(JSON.parse(lines[2]).id, second.id);
    assert.deepEqual(await sink.unresolved(), {
      records: [
        { environment: 'alpha', id: first.id, time: '2026-12-01T12:00:00.000Z' },
        { environment: 'alpha', id: second.id, time: '2026-12-01T12:00:00.000Z' },
      ],
      corruptLines: 1,
    });
  });

  it('S98 (5) a pending whose fsync failed is closed by failed-before-send', async () => {
    const dir = tempDir('close');
    let pendingId;
    await assert.rejects(sinkFor(dir, { fs: seamFs('fsync') }).pending(pendingRecord(RECORD)), (error) => {
      ({ pendingId } = error);
      return error instanceof AuditUnavailableError;
    });
    assert.equal(linesOf(fileIn(dir))[0].id, pendingId, 'the error names the id of the line it wrote');
    const sink = sinkFor(dir);
    assert.equal((await sink.unresolved()).records.length, 1);
    await sink.outcome(outcomeRecord({ pendingId, outcome: 'failed-before-send' }));
    assert.deepEqual(await sink.unresolved(), { records: [], corruptLines: 0 });
  });

  it('S98 (5) a pending that fails before writing leaves no line', async () => {
    const dir = tempDir('nowrite');
    await assert.rejects(sinkFor(dir, { fs: seamFs('write') }).pending(pendingRecord(RECORD)), AuditUnavailableError);
    const lines = auditFiles(dir).flatMap((file) => linesOf(join(homeOf(dir), file)));
    assert.deepEqual(lines, []);
    assert.deepEqual(await sinkFor(dir).unresolved(), { records: [], corruptLines: 0 });
  });
});

describe('the JSONL audit sink scan for unresolved records', () => {
  it('S98 (6) reports a pending line left by a killed process as environment, id and time only', async () => {
    const dir = tempDir('crash');
    const child = await runChild(CRASH_CHILD, [dir, AUDIT_URL, RECORD_URL, String(FIXED_NOW), JSON.stringify(SENTINEL_RECORD)]);
    assert.equal(child.status, 1, child.stderr);
    const file = fileIn(dir);
    assert.match(file, new RegExp(`audit-2026-12-01-${child.pid}-`, 'u'));
    assert.ok(readFileSync(file, 'utf8').includes(SENTINEL), 'the line itself kept the values');
    const [{ id }] = linesOf(file);
    const result = await sinkFor(dir).unresolved();
    assert.deepEqual(result, { records: [{ environment: 'alpha', id, time: '2026-12-01T12:00:00.000Z' }], corruptLines: 0 });
    assert.deepEqual(Object.keys(result.records[0]).sort(), ['environment', 'id', 'time']);
    holdsNoSentinel(JSON.stringify(result), 'the scan result');
  });

  it('S98 (6) counts a line cut mid-JSON and does not throw', async () => {
    const dir = tempDir('torn');
    const sink = sinkFor(dir);
    const { id } = await sink.pending(pendingRecord(RECORD));
    appendFileSync(fileIn(dir), '{"type":"outcome","pendingId":"');
    assert.deepEqual(await sink.unresolved(), { records: [{ environment: 'alpha', id, time: '2026-12-01T12:00:00.000Z' }], corruptLines: 1 });
  });
});

describe('the JSONL audit sink statement text', () => {
  const digestOf = async (statementText) => {
    const dir = tempDir('digest');
    await sinkFor(dir).pending(pendingRecord({ ...RECORD, statementText }));
    const text = readFileSync(fileIn(dir), 'utf8');
    return { text, digest: JSON.parse(text).statementDigest };
  };

  it('DIGEST is the same for statements that differ only in string, number and binary literals', async () => {
    const a = await digestOf(`UPDATE t SET note = N'${SENTINEL}', n = 42, b = 0xDEADBEEF WHERE id = 7`);
    const b = await digestOf("UPDATE t SET note = N'other', n = 1.5, b = 0x00 WHERE id = 8");
    assert.match(a.digest, /^[0-9a-f]{64}$/u);
    assert.equal(a.digest, b.digest);
    holdsNoSentinel(a.text, 'the audit file');
  });

  it('DIGEST differs when the statement shape differs', async () => {
    const a = await digestOf("UPDATE t SET note = 'x' WHERE id = 7");
    const b = await digestOf("UPDATE t SET memo = 'x' WHERE id = 7");
    const c = await digestOf("DELETE FROM t WHERE id = 7");
    assert.notEqual(a.digest, b.digest);
    assert.notEqual(a.digest, c.digest);
  });

  it('DIGEST keeps the text once when keepText is true', async () => {
    const dir = tempDir('keep');
    const statementText = `DELETE FROM t WHERE note = '${SENTINEL}'`;
    await sinkFor(dir).pending(pendingRecord({ ...RECORD, statementText, keepText: true }));
    const text = readFileSync(fileIn(dir), 'utf8');
    assert.equal(text.split(SENTINEL).length - 1, 1);
    assert.equal(JSON.parse(text).statementText, statementText);
    assert.equal('keepText' in JSON.parse(text), false);
  });
});

describe('the JSONL audit sink before-images and retention pruning', () => {
  const IMAGE = {
    pendingId: 'pending-img-1',
    callId: 'call-img-1',
    environment: 'alpha',
    database: 'shop_main',
    statementKind: 'UPDATE',
    columns: ['id', 'name', 'password', 'notes'],
    rows: [[1, 'old', 'raw-pw', 'Password=inline-secret']],
  };

  it('writes and fsyncs one owner-only redacted JSON file under before-images/ and protects dir and file', async () => {
    const dir = tempDir('before-img');
    const calls = [];
    const log = [];
    const redactor = createRedactor();
    redactor.register(SENTINEL);
    const sink = sinkFor(dir, {
      fs: seamFs(undefined, log),
      redact: redactor.redact,
      protectDirectory: async (target) => calls.push(['dir', target]),
      protectFile: async (target) => calls.push(['file', target]),
    });
    const saved = await sink.beforeImage(
      beforeImageRecord({ ...IMAGE, rows: [[1, `kept ${SENTINEL}`, 'raw-pw', 'Password=inline-secret']] }),
    );
    assert.deepEqual(saved, { file: `${BEFORE_IMAGES_DIR}/before-2026-12-01-pending-img-1.json`, rowCount: 1 });
    assert.deepEqual(log, ['open', 'write', 'fsync', 'close']);
    const full = join(homeOf(dir), saved.file);
    assert.deepEqual(calls, [
      ['dir', homeOf(dir)],
      ['dir', join(homeOf(dir), BEFORE_IMAGES_DIR)],
      ['file', full],
    ]);
    const parsed = JSON.parse(readFileSync(full, 'utf8'));
    assert.equal(parsed.pendingId, 'pending-img-1');
    assert.deepEqual(parsed.rows, [[1, 'kept [redacted]', '[redacted]', 'Password=[redacted]']]);
    holdsNoSentinel(readFileSync(full, 'utf8'), 'the before-image file');
  });

  it('removes a partial before-image file if fsync fails', async () => {
    const dir = tempDir('before-img-fsync');
    await rejectsUnavailable(sinkFor(dir, { fs: seamFs('fsync') }).beforeImage(IMAGE), 'fsync failed');
    assert.deepEqual(readdirSync(join(homeOf(dir), BEFORE_IMAGES_DIR)), []);
  });

  it('prunes before-image files strictly older than retentionDays while keeping newer and unrelated files', async () => {
    const dir = tempDir('before-img-prune');
    let clockMs = Date.UTC(2026, 9, 20, 12, 0, 0);
    const sink = createJsonlAuditSink({ dir, pid: 4242, now: () => clockMs, retentionDays: 30 });
    await sink.beforeImage({ ...IMAGE, pendingId: 'old-1' });
    clockMs = Date.UTC(2026, 10, 15, 12, 0, 0);
    await sink.beforeImage({ ...IMAGE, pendingId: 'recent-1' });
    appendFileSync(join(homeOf(dir), BEFORE_IMAGES_DIR, 'keep-notes.txt'), 'not a before-image\n');
    clockMs = Date.UTC(2026, 11, 1, 12, 0, 0);
    const { removed } = await sink.pruneBeforeImages();
    assert.equal(removed, 1);
    assert.deepEqual(readdirSync(join(homeOf(dir), BEFORE_IMAGES_DIR)).sort(), [
      'before-2026-11-15-recent-1.json',
      'keep-notes.txt',
    ]);
    clockMs = Date.UTC(2026, 11, 20, 12, 0, 0);
    await sink.beforeImage({ ...IMAGE, pendingId: 'fresh-1' });
    assert.deepEqual(readdirSync(join(homeOf(dir), BEFORE_IMAGES_DIR)).sort(), [
      'before-2026-11-15-recent-1.json',
      'before-2026-12-20-fresh-1.json',
      'keep-notes.txt',
    ]);
    const dailyFirst = await sink.pruneBeforeImages({ daily: true });
    assert.equal(dailyFirst.removed, 1);
    assert.deepEqual(readdirSync(join(homeOf(dir), BEFORE_IMAGES_DIR)).sort(), [
      'before-2026-12-20-fresh-1.json',
      'keep-notes.txt',
    ]);
    const dailySameDay = await sink.pruneBeforeImages({ daily: true });
    assert.equal(dailySameDay.removed, 0);
  });
});
