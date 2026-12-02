import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import { appendFileSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync } from 'node:fs';
import * as fsp from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, describe, it } from 'node:test';
import { createJsonlAuditSink } from '../../src/adapters/audit/jsonl.mjs';
import { AuditUnavailableError, outcomeRecord, pendingRecord } from '../../src/kernel/ports/audit-record.mjs';

const AUDIT_URL = new URL('../../src/adapters/audit/jsonl.mjs', import.meta.url).href;
const RECORD_URL = new URL('../../src/kernel/ports/audit-record.mjs', import.meta.url).href;
const FIXED_NOW = Date.UTC(2026, 11, 1, 12, 0, 0);
const FILE = 'audit-2026-12-01-4242.jsonl';
const SENTINELS = ['zq-sentinel-7731', 'zq_sentinel_7731', 'ZQ_SENTINEL'];
const [SENTINEL] = SENTINELS;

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
const holdsNoSentinel = (text, what) => {
  for (const sentinel of SENTINELS) assert.ok(!text.includes(sentinel), `${what} holds no record value`);
};

/** node:fs/promises with a log of each file-handle call and an optional fault at one of them. */
function seamFs(fault, log = []) {
  return {
    ...fsp,
    async open(path, flags) {
      log.push('open');
      if (fault === 'open') throw new Error('EACCES: injected open failure');
      const handle = await fsp.open(path, flags);
      return {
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
    let stdout = '';
    let stderr = '';
    child.stdout.on('data', (chunk) => {
      stdout += chunk;
    });
    child.stderr.on('data', (chunk) => {
      stderr += chunk;
    });
    child.on('error', reject);
    child.on('close', (status) => resolve({ pid: child.pid, status, stdout, stderr }));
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

  it('S98 (1) when a refused root differs only in case: refused on win32, accepted elsewhere', async () => {
    const root = tempDir('case');
    const dir = join(root, 'audit');
    mkdirSync(dir);
    const sink = sinkFor(dir, { refuseInside: [root.toUpperCase()] });
    if (process.platform === 'win32') {
      await rejectsUnavailable(sink.pending(record), 'inside a refused root');
    } else {
      const { id } = await sink.pending(record);
      assert.equal(linesOf(join(dir, FILE))[0].id, id);
    }
  });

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
    const [pending] = linesOf(join(dir, FILE));
    assert.equal(pending.id, id);
    assert.match(id, /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/u);

    await sink.outcome(outcomeRecord({ pendingId: id, outcome: 'committed', actualRows: 1 }));
    const lines = linesOf(join(dir, FILE));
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
    assert.deepEqual(lines[0], {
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
      statementDigest: createHash('sha256').update(RECORD.statementText).digest('hex'),
    });
  });

  it('S98 (3) an outcome write failure rejects and leaves the pending line unchanged', async () => {
    const dir = tempDir('outcome');
    const { id } = await sinkFor(dir).pending(pendingRecord(RECORD));
    const before = readFileSync(join(dir, FILE), 'utf8');
    await rejectsUnavailable(sinkFor(dir, { fs: seamFs('write') }).outcome(outcomeRecord({ pendingId: id, outcome: 'committed' })), 'write failed');
    assert.equal(readFileSync(join(dir, FILE), 'utf8'), before);
  });

  it('S98 (4) two processes writing 200 pairs each keep one file each, every line parsing', async () => {
    const dir = tempDir('two');
    const args = [dir, AUDIT_URL, RECORD_URL, String(FIXED_NOW)];
    const children = await Promise.all([runChild(PAIRS_CHILD, args), runChild(PAIRS_CHILD, args)]);
    for (const child of children) assert.equal(child.status, 0, child.stderr);
    const files = readdirSync(dir).sort();
    assert.deepEqual(files, children.map(({ pid }) => `audit-2026-12-01-${pid}.jsonl`).sort());
    for (const file of files) {
      const lines = linesOf(join(dir, file));
      assert.equal(lines.length, 400, `${file} holds 200 pending and 200 outcome lines`);
    }
    assert.deepEqual(await sinkFor(dir).unresolved(), { records: [], corruptLines: 0 });
  });

  it('S98 (5) a pending whose fsync failed is closed by failed-before-send', async () => {
    const dir = tempDir('close');
    let pendingId;
    await assert.rejects(sinkFor(dir, { fs: seamFs('fsync') }).pending(pendingRecord(RECORD)), (error) => {
      ({ pendingId } = error);
      return error instanceof AuditUnavailableError;
    });
    assert.equal(linesOf(join(dir, FILE))[0].id, pendingId, 'the error names the id of the line it wrote');
    const sink = sinkFor(dir);
    assert.equal((await sink.unresolved()).records.length, 1);
    await sink.outcome(outcomeRecord({ pendingId, outcome: 'failed-before-send' }));
    assert.deepEqual(await sink.unresolved(), { records: [], corruptLines: 0 });
  });

  it('S98 (5) a pending that fails before writing leaves no line', async () => {
    const dir = tempDir('nowrite');
    await assert.rejects(sinkFor(dir, { fs: seamFs('write') }).pending(pendingRecord(RECORD)), AuditUnavailableError);
    const lines = readdirSync(dir).flatMap((file) => linesOf(join(dir, file)));
    assert.deepEqual(lines, []);
    assert.deepEqual(await sinkFor(dir).unresolved(), { records: [], corruptLines: 0 });
  });
});

describe('the JSONL audit sink scan for unresolved records', () => {
  it('S98 (6) reports a pending line left by a killed process as environment, id and time only', async () => {
    const dir = tempDir('crash');
    const child = await runChild(CRASH_CHILD, [dir, AUDIT_URL, RECORD_URL, String(FIXED_NOW), JSON.stringify(SENTINEL_RECORD)]);
    assert.equal(child.status, 1, child.stderr);
    const file = join(dir, `audit-2026-12-01-${child.pid}.jsonl`);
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
    appendFileSync(join(dir, FILE), '{"type":"outcome","pendingId":"');
    assert.deepEqual(await sink.unresolved(), { records: [{ environment: 'alpha', id, time: '2026-12-01T12:00:00.000Z' }], corruptLines: 1 });
  });
});

describe('the JSONL audit sink statement text', () => {
  it('DIGEST stores the SHA-256 of the statement and never its text by default', async () => {
    const dir = tempDir('digest');
    const statementText = `DELETE FROM t WHERE note = '${SENTINEL}'`;
    await sinkFor(dir).pending(pendingRecord({ ...RECORD, statementText }));
    const text = readFileSync(join(dir, FILE), 'utf8');
    holdsNoSentinel(text, 'the audit file');
    assert.equal(JSON.parse(text).statementDigest, createHash('sha256').update(statementText).digest('hex'));
  });

  it('DIGEST keeps the text once when keepText is true', async () => {
    const dir = tempDir('keep');
    const statementText = `DELETE FROM t WHERE note = '${SENTINEL}'`;
    await sinkFor(dir).pending(pendingRecord({ ...RECORD, statementText, keepText: true }));
    const text = readFileSync(join(dir, FILE), 'utf8');
    assert.equal(text.split(SENTINEL).length - 1, 1);
    assert.equal(JSON.parse(text).statementText, statementText);
    assert.equal('keepText' in JSON.parse(text), false);
  });
});
