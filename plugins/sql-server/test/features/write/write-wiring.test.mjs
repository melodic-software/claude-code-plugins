// test-scope: plugins/sql-server/.claude-plugin/plugin.json
// test-scope: plugins/sql-server/skills/**
import assert from 'node:assert/strict';
import { execFile } from 'node:child_process';
import { chmodSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { PassThrough } from 'node:stream';
import { after, describe, it } from 'node:test';
import { promisify } from 'node:util';
import { createFakeAuditSink } from '../../../src/adapters/audit/fake.mjs';
import { AUDIT_HOME, createJsonlAuditSink } from '../../../src/adapters/audit/jsonl.mjs';
import { createFakeDriver } from '../../../src/adapters/driver/fake.mjs';
import { createWindowsAcl } from '../../../src/adapters/secret/windows-acl.mjs';
import { STATS_HOME, createJsonlStatsSink } from '../../../src/adapters/stats/jsonl.mjs';
import { approvalOptOutProblems } from '../../../src/kernel/config/registration.mjs';
import { classifyConfigDiff } from '../../../src/kernel/policy/config-diff.mjs';
import { REQUIRES_USER_INTERACTION } from '../../../src/kernel/policy/tool-registry.mjs';
import { createTediousExecutor, main, registryFor } from '../../../src/main.mjs';
import { PROTOCOL_VERSION } from '../../../src/mcp/server.mjs';
import { call, stack } from '../../mcp/stack.mjs';

const dir = mkdtempSync(join(tmpdir(), 'sql-server-audit-wiring-'));
after(() => rmSync(dir, { recursive: true, force: true }));

const WRITE = { sql: 'DELETE FROM shop_orders WHERE id = 1', expectedRows: 1, database: 'app' };
const WRITER_AUTH = { type: 'sql-login', user: { env: 'ALPHA_WRITE_USER' }, password: { env: 'ALPHA_WRITE_PASSWORD' } };
const SENTINEL = 'wiring-marker-qz';

const verdicts = {
  answer: (sql) => {
    if (/BEGIN TRANSACTION;/.test(sql)) return [{ matched: true, affected: 1 }];
    if (/COMMIT TRANSACTION;/.test(sql)) return [{ committed: true }];
    if (/WITH reached AS/.test(sql)) return /sys\.triggers/.test(sql) ? [] : [{ depth: 0, table: 'dbo.shop_orders' }];
    return undefined;
  },
};
const writeBatches = (fake) => fake.log.filter((entry) => entry.event === 'request' && /BEGIN TRANSACTION;/.test(entry.sql)).length;
const resultOf = async (s, name, args, extra) => (await s.server.handle(call(1, name, args, extra))).result;
const dataOf = (result) => JSON.parse(result.content[0].text);
const flag = (tool) => tool._meta?.[REQUIRES_USER_INTERACTION];

describe('S98 the audit sink around a write', () => {
  for (const fault of ['write', 'fsync']) {
    it(`S98 (1) a pending record whose ${fault} fails refuses audit-unavailable and opens no connection`, async () => {
      const audit = createFakeAuditSink({ pendingFault: fault });
      const s = stack({ driver: verdicts, audit });
      const result = await resultOf(s, 'write', WRITE);
      assert.equal(result.structuredContent.code, 'audit-unavailable');
      assert.equal(s.fake.connects(), 0);
      if (fault === 'fsync') assert.deepEqual(audit.events.at(-1), { type: 'outcome', pendingId: 'pending-1', outcome: 'failed-before-send' }, 'S98 (5) the written line is closed at once');
      else assert.deepEqual(audit.events, [], 'S98 (5) a refusal before the line is written leaves none');
    });
  }

  it('S98 (1) an environment that is not local with no audit sink refuses audit-unavailable and opens no connection', async () => {
    const s = stack({ driver: verdicts, audit: null });
    const result = await resultOf(s, 'write', WRITE);
    assert.equal(result.structuredContent.code, 'audit-unavailable');
    assert.equal(s.fake.connects(), 0);
  });

  it('S98 (2) the pending record is written before the write batch is sent, and closed after', async () => {
    const order = [];
    const fake = createFakeAuditSink();
    const audit = {
      pending: async (record) => {
        order.push(`pending sends=${writeBatchesSeen()}`);
        return fake.pending(record);
      },
      outcome: async (record) => {
        order.push(`outcome sends=${writeBatchesSeen()}`);
        return fake.outcome(record);
      },
    };
    const s = stack({ driver: verdicts, audit });
    const writeBatchesSeen = () => writeBatches(s.fake);
    assert.equal(dataOf(await resultOf(s, 'write', WRITE)).outcome, 'committed');
    assert.deepEqual(order, ['pending sends=0', 'outcome sends=1']);
    assert.equal(fake.events[0].statementKind, 'DELETE');
    assert.equal(fake.events[0].statementText, WRITE.sql);
    assert.equal(fake.events[0].keepText, false);
  });

  it('S98 (3) an outcome record that cannot be written returns the true outcome with auditFailed, and leaves the pending record', async () => {
    const audit = createFakeAuditSink({ outcomeFault: true });
    const s = stack({ driver: verdicts, audit });
    assert.deepEqual(dataOf(await resultOf(s, 'write', WRITE)), { committed: true, outcome: 'committed', rowCount: 1, auditFailed: true });
    assert.deepEqual((await audit.unresolved()).records.map(({ id }) => id), ['pending-1']);
  });

  it('S98 (3) a failed outcome record beside an outcome other than committed is flagged on the error', async () => {
    const audit = createFakeAuditSink({ outcomeFault: true });
    const s = stack({ driver: { answer: (sql) => (/BEGIN TRANSACTION;/.test(sql) ? [{ matched: false, affected: 2 }] : /COMMIT/.test(sql) ? [{ committed: false }] : undefined) }, audit });
    const result = await resultOf(s, 'write', WRITE);
    assert.equal(result.structuredContent.code, 'rolled-back-count-mismatch');
    assert.equal(result.structuredContent.auditFailed, true);
  });

  it('S98 (7) a local environment with no audit sink writes as before, and reads never call the sink', async () => {
    const local = { server: 'localhost', local: true, expect: { serverName: 'ALPHA' } };
    const s = stack({ driver: verdicts, environments: { alpha: local }, audit: null });
    assert.equal(dataOf(await resultOf(s, 'write', WRITE)).outcome, 'committed');
    const audit = createFakeAuditSink();
    const reads = stack({ driver: { rows: [{ n: 1 }] }, audit });
    assert.equal((await resultOf(reads, 'query', { sql: 'SELECT 1 AS n' })).isError, false);
    assert.deepEqual(audit.events, []);
  });

  it('S98 keepText on the environment passes the text to the sink to keep', async () => {
    const audit = createFakeAuditSink();
    const s = stack({ driver: verdicts, environments: { alpha: { audit: { keepText: true } } }, audit });
    await resultOf(s, 'write', WRITE);
    assert.equal(audit.events[0].keepText, true);
  });
});

describe('the preview token, accepted clients and stats', () => {
  const confirming = { write: { auth: WRITER_AUTH, confirmAbove: 0 } };

  it('a token from preview_write lets the same write run once, and no other', async () => {
    const s = stack({ driver: verdicts, environments: { alpha: confirming } });
    const preview = dataOf(await resultOf(s, 'preview_write', { ...WRITE, name: 'shop_orders' }));
    assert.equal(typeof preview.previewToken, 'string');
    const other = await resultOf(s, 'write', { ...WRITE, sql: 'DELETE FROM shop_orders WHERE id = 2', previewToken: preview.previewToken });
    assert.equal(other.structuredContent.code, 'preview-token-mismatch', 'a lookup with another statement consumes the token');
    const fresh = dataOf(await resultOf(s, 'preview_write', { ...WRITE, name: 'shop_orders' })).previewToken;
    assert.equal(dataOf(await resultOf(s, 'write', { ...WRITE, previewToken: fresh })).outcome, 'committed');
    assert.equal((await resultOf(s, 'write', { ...WRITE, previewToken: fresh })).structuredContent.code, 'preview-token-mismatch', 'a token is good once');
  });

  it('a write the audit sink refuses before send leaves its token unspent, so the same token commits once the sink recovers', async () => {
    let failing = true;
    const fake = createFakeAuditSink();
    const audit = {
      pending: async (record) => {
        if (failing) throw new Error('disk full');
        return fake.pending(record);
      },
      outcome: (record) => fake.outcome(record),
    };
    const s = stack({ driver: verdicts, environments: { alpha: confirming }, audit });
    const { previewToken } = dataOf(await resultOf(s, 'preview_write', { ...WRITE, name: 'shop_orders' }));
    assert.equal((await resultOf(s, 'write', { ...WRITE, previewToken })).structuredContent.code, 'audit-unavailable');
    failing = false;
    assert.equal(dataOf(await resultOf(s, 'write', { ...WRITE, previewToken })).outcome, 'committed');
  });

  it('a token refused after the pending record opened closes that record as failed-before-send and sends nothing', async () => {
    const audit = createFakeAuditSink();
    const s = stack({ driver: verdicts, environments: { alpha: confirming }, audit });
    assert.equal((await resultOf(s, 'write', { ...WRITE, previewToken: 'never-issued' })).structuredContent.code, 'preview-token-mismatch');
    assert.deepEqual(audit.events.at(-1), { type: 'outcome', pendingId: 'pending-1', outcome: 'failed-before-send' });
    assert.deepEqual((await audit.unresolved()).records, []);
    assert.equal(writeBatches(s.fake), 0);
  });

  it('preview_write issues no token where write.confirmAbove does not ask for one, and refuses a statement the write tool refuses', async () => {
    const s = stack({ driver: verdicts });
    assert.equal(Object.hasOwn(dataOf(await resultOf(s, 'preview_write', { ...WRITE, name: 'shop_orders' })), 'previewToken'), false);
    const refused = await resultOf(s, 'preview_write', { ...WRITE, sql: 'DELETE TOP (1) FROM shop_orders', name: 'shop_orders' });
    assert.equal(refused.structuredContent.code, 'statement-refused');
  });

  for (const tool of ['write', 'preview_write']) {
    it(`${tool} refuses a write to a name with a database part before any connection`, async () => {
      const s = stack({ driver: verdicts });
      const named = tool === 'preview_write' ? { name: 'shop_orders' } : {};
      const refused = await resultOf(s, tool, { ...WRITE, sql: 'DELETE FROM other_db.dbo.shop_orders WHERE id = 1', ...named });
      assert.equal(refused.structuredContent.code, 'statement-refused');
      assert.match(refused.content[0].text, /cross-database-write/);
      assert.equal(s.fake.connects(), 0);
    });
  }

  it('acceptedClients takes the name from each 2026-07-28 request and from initialize on 2025-11-25, and refuses a missing one', async () => {
    const environments = { alpha: { acceptedClients: ['listed-client'] } };
    const s = stack({ driver: verdicts, environments });
    const meta = (clientInfo) => ({ _meta: { 'io.modelcontextprotocol/protocolVersion': PROTOCOL_VERSION, 'io.modelcontextprotocol/clientCapabilities': {}, ...(clientInfo ? { 'io.modelcontextprotocol/clientInfo': clientInfo } : {}) } });
    assert.equal(dataOf(await resultOf(s, 'write', WRITE, meta({ name: 'listed-client', version: '1' }))).outcome, 'committed');
    assert.equal((await resultOf(s, 'write', WRITE, meta({ name: 'other-client', version: '1' }))).structuredContent.code, 'client-not-accepted');
    assert.equal((await resultOf(s, 'write', WRITE, meta())).structuredContent.code, 'client-not-accepted');
    const legacy = stack({ driver: verdicts, environments });
    await legacy.server.handle({ jsonrpc: '2.0', id: 9, method: 'initialize', params: { protocolVersion: '2025-11-25', capabilities: {}, clientInfo: { name: 'listed-client', version: '1' } } });
    assert.equal(dataOf(await resultOf(legacy, 'write', WRITE)).outcome, 'committed');
    const preview = await resultOf(s, 'preview_write', { name: 'shop_orders', database: 'app' }, meta());
    assert.notEqual(preview.structuredContent?.code, 'client-not-accepted', 'preview_write is not gated');
  });

  it('stats hear one record per call, with no SQL text', async () => {
    const records = [];
    const s = stack({ driver: { rows: [{ n: 1 }] }, stats: { record: (fields) => records.push(fields) } });
    await resultOf(s, 'query', { sql: `SELECT N'${SENTINEL}' AS n` });
    await resultOf(s, 'query', { sql: 'DELETE FROM shop_orders' });
    assert.deepEqual(records.map(({ tool, environment, outcome }) => [tool, environment, outcome]), [['query', 'alpha', 'ok'], ['query', 'alpha', 'statement-refused']]);
    assert.equal(records[0].rows, 1);
    assert.equal(typeof records[0].durationMs, 'number');
    assert.ok(!JSON.stringify(records).includes(SENTINEL));
  });

  it('a stats sink that throws never fails the call', async () => {
    const s = stack({ driver: { rows: [{ n: 1 }] }, stats: { record: () => { throw new Error('stats down'); } } });
    assert.equal((await resultOf(s, 'query', { sql: 'SELECT 1 AS n' })).isError, false);
  });
});

describe('S104 the approval flag over the option space', () => {
  const entry = ({ local, mode, maxRows, confirmAbove, acceptedClients, keepText, write }) => ({
    server: 'localhost',
    databases: ['app'],
    auth: { type: 'sql-login', user: { env: 'R' }, password: { env: 'RP' } },
    ...(local ? { local: true, expect: { serverName: 'A' } } : {}),
    ...(acceptedClients ? { acceptedClients: ['listed-client'] } : {}),
    ...(keepText ? { audit: { keepText: true } } : {}),
    ...(write ? { write: { auth: WRITER_AUTH, ...(mode ? { mode } : {}), ...(maxRows ? { maxRows: 5 } : {}), ...(confirmAbove ? { confirmAbove: 1 } : {}) } } : {}),
  });
  const axes = { local: [false, true], mode: [undefined, 'off', 'approve'], maxRows: [false, true], confirmAbove: [false, true], acceptedClients: [false, true], keepText: [false, true], write: [false, true] };
  const space = Object.entries(axes).reduce((combos, [key, values]) => combos.flatMap((combo) => values.map((value) => ({ ...combo, [key]: value }))), [{}]);

  it('S104 write keeps the flag unless a valid --no-approval applies; apply_config always keeps it; read tools never carry it', () => {
    let optedOut = 0;
    for (const option of space) {
      for (const audit of [false, true]) {
        const config = { schemaVersion: 1, ...(audit ? { audit: { dir } } : {}), environments: { alpha: entry(option), beta: entry({ ...option, local: true }) } };
        for (const launchWrite of [false, true]) {
          for (const approvalOptOut of [false, true]) {
            const launch = { environments: ['alpha', 'beta'], write: launchWrite, ...(approvalOptOut ? { approvalOptOut } : {}) };
            const writeTakers = launchWrite ? Object.values(config.environments).filter((e) => e.write !== undefined && e.write.mode !== 'off') : [];
            const valid = approvalOptOut && launchWrite && writeTakers.every((e) => e.local === true);
            const tools = Object.fromEntries(registryFor(launch, config).tools.map((tool) => [tool.name, tool]));
            const at = JSON.stringify({ option, audit, launchWrite, approvalOptOut });
            assert.equal(flag(tools.apply_config), true, at);
            assert.equal(flag(tools.write), valid ? undefined : true, at);
            for (const name of ['describe_environments', 'query', 'list_objects', 'describe_object', 'preview_write']) assert.equal(flag(tools[name]), undefined, at);
            if (valid) optedOut += 1;
          }
        }
      }
    }
    assert.ok(optedOut > 0 && optedOut < space.length * 8, 'both sides of the rule are reached');
  });

  it('S104 with no valid config at start the opt-out is not valid, and the reason is one stderr line', () => {
    const lines = [];
    const tools = registryFor({ environments: ['alpha'], write: true, approvalOptOut: true }, undefined, (line) => lines.push(line));
    assert.equal(flag(tools.tools.find(({ name }) => name === 'write')), true);
    assert.deepEqual(approvalOptOutProblems(undefined, ['alpha'], { write: true }), ['no valid config is in force at start']);
    assert.match(lines[0], /event=no-approval-not-valid/);
  });

  it('a valid --no-approval registry refuses a write to an environment whose binding no longer declares local true', async () => {
    const config = { schemaVersion: 1, environments: { alpha: entry({ local: true, write: true }) } };
    const tools = registryFor({ environments: ['alpha'], write: true, approvalOptOut: true }, config);
    const s = stack({ driver: verdicts, registry: tools });
    const result = await resultOf(s, 'write', WRITE);
    assert.equal(result.structuredContent.code, 'write-not-opted-in');
    assert.equal(s.fake.connects(), 0);
  });

  it('a write without approval carries the linked-server refusal in its write batch, and an approved write does not', async () => {
    const config = { schemaVersion: 1, environments: { alpha: entry({ local: true, write: true }) } };
    const local = { server: 'localhost', local: true, expect: { serverName: 'ALPHA' } };
    const batchOf = async (approvalOptOut) => {
      const s = stack({ driver: verdicts, environments: { alpha: local }, audit: null, registry: registryFor({ environments: ['alpha'], write: true, approvalOptOut }, config) });
      assert.equal(dataOf(await resultOf(s, 'write', WRITE)).outcome, 'committed');
      return s.fake.log.find((entry) => entry.event === 'request' && /BEGIN TRANSACTION;/.test(entry.sql)).sql;
    };
    assert.match(await batchOf(true), /IF EXISTS \(SELECT 1 FROM sys\.servers WHERE server_id <> 0\)\n {2}THROW 51011,/);
    assert.doesNotMatch(await batchOf(false), /sys\.servers/);
  });
});

describe('config-diff rows for the write keys', () => {
  const base = { schemaVersion: 1, environments: { alpha: { server: 'localhost', databases: ['app'], auth: { type: 'entra-default' }, write: { auth: { type: 'entra-default', clientId: '00000000-0000-0000-0000-000000000001' } } } } };
  const edit = (change) => {
    const next = structuredClone(base);
    change(next);
    return next;
  };
  const rulesOf = (previous, next) => {
    const { narrowing, widening } = classifyConfigDiff(previous, next);
    return { narrowing: narrowing.map(({ rule }) => rule), widening: widening.map(({ rule }) => rule) };
  };

  for (const [what, before, after, expected] of [
    ['adding audit widens, since it lifts the audit-unavailable refusal of remote writes and scripts', base, edit((c) => { c.audit = { dir }; }), { narrowing: [], widening: ['audit-added'] }],
    ['removing audit widens', edit((c) => { c.audit = { dir }; }), base, { narrowing: [], widening: ['audit-removed'] }],
    ['moving audit widens', edit((c) => { c.audit = { dir }; }), edit((c) => { c.audit = { dir: join(dir, 'x') }; }), { narrowing: [], widening: ['audit-moved'] }],
    ['changing beforeImageRetentionDays widens', edit((c) => { c.audit = { dir }; }), edit((c) => { c.audit = { dir, beforeImageRetentionDays: 14 }; }), { narrowing: [], widening: ['widening-default'] }],
    ['turning keepText on widens', base, edit((c) => { c.environments.alpha.audit = { keepText: true }; }), { narrowing: [], widening: ['audit-text-changed'] }],
    ['turning keepText off narrows', edit((c) => { c.environments.alpha.audit = { keepText: true }; }), edit((c) => { c.environments.alpha.audit = { keepText: false }; }), { narrowing: ['audit-text-dropped'], widening: [] }],
    ['turning the script keepText off narrows', edit((c) => { c.environments.alpha.audit = { scripts: { keepText: true } }; }), base, { narrowing: ['audit-text-dropped'], widening: [] }],
    ['lowering confirmAbove narrows', edit((c) => { c.environments.alpha.write.confirmAbove = 5; }), edit((c) => { c.environments.alpha.write.confirmAbove = 2; }), { narrowing: ['confirm-above-lowered'], widening: [] }],
    ['removing confirmAbove widens', edit((c) => { c.environments.alpha.write.confirmAbove = 5; }), base, { narrowing: [], widening: ['confirm-above-raised'] }],
    ['adding acceptedClients narrows', base, edit((c) => { c.environments.alpha.acceptedClients = ['a']; }), { narrowing: ['accepted-clients-narrowed'], widening: [] }],
    ['adding a client widens', edit((c) => { c.environments.alpha.acceptedClients = ['a']; }), edit((c) => { c.environments.alpha.acceptedClients = ['a', 'b']; }), { narrowing: [], widening: ['accepted-clients-added'] }],
    ['removing acceptedClients widens', edit((c) => { c.environments.alpha.acceptedClients = ['a']; }), base, { narrowing: [], widening: ['accepted-clients-removed'] }],
    ['raising the token lifetime widens', base, edit((c) => { c.environments.alpha.write.previewTokenLifetimeMs = 999_999_999; }), { narrowing: [], widening: ['token-lifetime-raised'] }],
  ]) {
    it(`C13 ${what}`, () => assert.deepEqual(rulesOf(before, after), expected));
  }
});

const PENDING = { callId: 'c', environment: 'alpha', database: 'app', tool: 'write', statementKind: 'DELETE', statementText: 'DELETE FROM t' };

/** A protectDirectory and protectFile pair that records each call with what the target held at that moment. */
function recordingProtect({ failDirectory = 0 } = {}) {
  const calls = [];
  let failures = failDirectory;
  return {
    calls,
    protectDirectory: async (target) => {
      calls.push(['dir', target, readdirSync(target)]);
      if (failures > 0) {
        failures -= 1;
        throw new Error('acl');
      }
    },
    protectFile: async (target) => calls.push(['file', target, readFileSync(target, 'utf8')]),
  };
}

describe('owner-only audit and stats files', () => {
  it('S98 the audit sink protects its own subdirectory before opening a file there, then each new file while empty, and leaves the configured directory alone', async () => {
    const auditDir = mkdtempSync(join(dir, 'audit-'));
    const home = join(auditDir, AUDIT_HOME);
    const { calls, protectDirectory, protectFile } = recordingProtect();
    const sink = createJsonlAuditSink({ dir: auditDir, pid: 7, now: () => 0, protectDirectory, protectFile });
    const { id } = await sink.pending(PENDING);
    await sink.outcome({ pendingId: id, outcome: 'committed' });
    const [file] = readdirSync(home);
    assert.deepEqual(calls, [['dir', home, []], ['file', join(home, file), '']], 'the subdirectory once while empty, then the file once while empty');
    assert.deepEqual(readdirSync(auditDir), [AUDIT_HOME]);
    assert.equal(readFileSync(join(home, file), 'utf8').split('\n').filter(Boolean).length, 2);
    if (process.platform !== 'win32') {
      assert.equal(statSync(join(home, file)).mode & 0o777, 0o600);
      assert.equal(statSync(home).mode & 0o777, 0o700);
    }
  });

  it('S98 a file or subdirectory protect failure refuses the pending record; a failed subdirectory is tried again', async () => {
    const auditDir = mkdtempSync(join(dir, 'audit-'));
    const fileFails = createJsonlAuditSink({ dir: auditDir, pid: 7, now: () => 0, protectFile: async () => { throw new Error('acl'); } });
    await assert.rejects(fileFails.pending(PENDING), { code: 'audit-unavailable', causeClass: 'protect failed' });
    const otherDir = mkdtempSync(join(dir, 'audit-'));
    const { calls, protectDirectory, protectFile } = recordingProtect({ failDirectory: 1 });
    const sink = createJsonlAuditSink({ dir: otherDir, pid: 7, now: () => 0, protectDirectory, protectFile });
    await assert.rejects(sink.pending(PENDING), { code: 'audit-unavailable', causeClass: 'protect failed' });
    assert.deepEqual(readdirSync(join(otherDir, AUDIT_HOME)), [], 'no file is opened in a subdirectory that failed protection');
    await sink.pending(PENDING);
    assert.deepEqual(calls.map(([kind]) => kind), ['dir', 'dir', 'file']);
  });

  const posixOnly = { skip: process.platform === 'win32' && 'POSIX modes' };

  it('S98 on POSIX an existing subdirectory open to other users refuses the pending record and is left as it was', posixOnly, async () => {
    const auditDir = mkdtempSync(join(dir, 'audit-'));
    const home = join(auditDir, AUDIT_HOME);
    mkdirSync(home);
    chmodSync(home, 0o755);
    await assert.rejects(createJsonlAuditSink({ dir: auditDir, pid: 7, now: () => 0 }).pending(PENDING), { code: 'audit-unavailable', causeClass: 'protect failed' });
    assert.deepEqual(readdirSync(home), []);
    assert.equal(statSync(home).mode & 0o777, 0o755);
    const errors = [];
    const stats = createJsonlStatsSink({ dir: auditDir, pid: 7, now: () => 0, onError: (error) => errors.push(error.message) });
    stats.record({ tool: 'query' });
    await stats.close();
    assert.equal(errors.length, 1);
    assert.match(errors[0], /protect failed/);
    assert.deepEqual(readdirSync(home), [], 'the stats sink writes nothing into a subdirectory open to others');
  });

  it('STATS-SINK protects its own subdirectory and then a new stats file while empty, and a protect failure drops the line', async () => {
    const statsDir = mkdtempSync(join(dir, 'stats-'));
    const home = join(statsDir, STATS_HOME);
    const { calls, protectDirectory, protectFile } = recordingProtect();
    const sink = createJsonlStatsSink({ dir: statsDir, pid: 7, now: () => 0, protectDirectory, protectFile });
    sink.record({ tool: 'query' });
    sink.record({ tool: 'query' });
    await sink.close();
    const [file] = readdirSync(home);
    assert.deepEqual(calls, [['dir', home, []], ['file', join(home, file), '']]);
    assert.deepEqual(readdirSync(statsDir), [STATS_HOME]);
    const errors = [];
    for (const failing of [recordingProtect({ failDirectory: 1 }), { protectFile: async () => { throw new Error('acl'); } }]) {
      const sinkWith = createJsonlStatsSink({ dir: mkdtempSync(join(dir, 'stats-')), pid: 7, now: () => 0, ...failing, onError: (error) => errors.push(error.message) });
      sinkWith.record({ tool: 'query' });
      await sinkWith.close();
    }
    assert.equal(errors.length, 2);
    for (const message of errors) assert.match(message, /protect failed/);
  });
});

const WIN = process.platform === 'win32';
const icaclsOf = async (target) => (await promisify(execFile)(join(process.env.SystemRoot ?? '', 'System32', 'icacls.exe'), [target], { windowsHide: true })).stdout.replaceAll(target, '<target>');

describe('owner-only audit files on this Windows machine', { skip: !WIN && 'Windows only' }, () => {
  it('S98 an audit write under the system temp root leaves an owner-only subdirectory and file, and the configured directory keeps its ACL', async () => {
    const auditDir = mkdtempSync(join(tmpdir(), 'sql-server-audit-acl-'));
    try {
      const acl = createWindowsAcl({ env: process.env, timeoutMs: 20000 });
      const before = await icaclsOf(auditDir);
      const sink = createJsonlAuditSink({ dir: auditDir, pid: 7, now: () => 0, protectDirectory: acl.protectDirectory, protectFile: acl.protectFile });
      const { id } = await sink.pending(PENDING);
      await sink.outcome({ pendingId: id, outcome: 'committed' });
      const home = join(auditDir, AUDIT_HOME);
      const [file] = readdirSync(home);
      assert.equal(await acl.verify(home), true, 'the subdirectory is owner-only');
      assert.equal(await acl.verify(join(home, file)), true, 'the audit file is owner-only');
      assert.equal(await icaclsOf(auditDir), before, 'the configured directory ACL is unchanged');
    } finally {
      rmSync(auditDir, { recursive: true, force: true });
    }
  });
});

describe('S98 (6) unresolved pending records at start', () => {
  it('S98 (6) main writes one stderr line per pending record no outcome closes, naming environment, id and time only', async () => {
    const auditDir = mkdtempSync(join(dir, 'audit-'));
    const projectDir = mkdtempSync(join(dir, 'project-'));
    const left = { type: 'pending', id: 'left-1', time: '2026-01-01T00:00:00.000Z', pid: 1, environment: 'alpha', database: 'app', tool: 'write', statementKind: 'DELETE', statementDigest: SENTINEL };
    const closed = { ...left, id: 'closed-1' };
    mkdirSync(join(auditDir, AUDIT_HOME), { mode: 0o700 });
    writeFileSync(join(auditDir, AUDIT_HOME, 'audit-2026-01-01-1.jsonl'), `${[left, closed, { type: 'outcome', pendingId: 'closed-1', outcome: 'committed' }].map((line) => JSON.stringify(line)).join('\n')}\n`);
    const configPath = join(dir, `config-${Date.now()}.json`);
    writeFileSync(configPath, JSON.stringify({ schemaVersion: 1, audit: { dir: auditDir }, environments: { alpha: { server: 'localhost', databases: ['app'], auth: { type: 'entra-default' } } } }));
    const driver = await createFakeDriver().load();
    const input = new PassThrough();
    const stderr = new PassThrough();
    const chunks = [];
    stderr.on('data', (chunk) => chunks.push(chunk));
    input.end();
    const code = await main({ argv: ['--config', configPath, '--environment', 'alpha'], createExecutor: (binding) => createTediousExecutor(binding, { driver }), input, output: new PassThrough(), stderr, projectDir, ownerOnly: { protectDirectory: async () => {}, protectFile: async () => {} } });
    assert.equal(code, 0);
    const lines = Buffer.concat(chunks).toString('utf8').split('\n').filter((line) => /audit-unresolved/.test(line));
    assert.deepEqual(lines, ['sql-server: event=audit-unresolved environment=alpha id=left-1 time=2026-01-01T00:00:00.000Z']);
    assert.ok(!Buffer.concat(chunks).toString('utf8').includes(SENTINEL));
  });
});
