// test-scope: plugins/sql-server/.claude-plugin/plugin.json
// test-scope: plugins/sql-server/skills/**
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { existsSync, mkdtempSync, readdirSync, readFileSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { PassThrough } from 'node:stream';
import { after, describe, it } from 'node:test';
import { createFakeClock } from '../../src/adapters/clock/fake.mjs';
import { systemClock } from '../../src/adapters/clock/system.mjs';
import { createFakeConfigSource } from '../../src/adapters/config/fake.mjs';
import { createFakeDriver } from '../../src/adapters/driver/fake.mjs';
import { configFingerprint } from '../../src/kernel/session/config-fingerprint.mjs';
import { createTediousExecutor, main } from '../../src/main.mjs';

const projectDir = mkdtempSync(join(tmpdir(), 'sql-server-project-'));
const scratch = mkdtempSync(join(tmpdir(), 'sql-server-reload-'));
after(() => {
  rmSync(projectDir, { recursive: true, force: true });
  rmSync(scratch, { recursive: true, force: true });
});

const SENTINEL = 'sentinel-hot-reload-password-6c1f';
const ENV = { ALPHA_USER: 'reader', ALPHA_USER_2: 'reader-two', ALPHA_PASSWORD: SENTINEL, ALPHA_WRITE_USER: 'writer', ALPHA_WRITE_PASSWORD: 'writer-password', BETA_USER: 'beta' };
const HELPER = '/opt/secrets/print-secret';
const READER = { type: 'sql-login', user: { env: 'ALPHA_USER' }, password: { env: 'ALPHA_PASSWORD' } };
const WRITER = { type: 'sql-login', user: { env: 'ALPHA_WRITE_USER' }, password: { env: 'ALPHA_WRITE_PASSWORD' } };
const FIVE_ROWS = [1, 2, 3, 4, 5].map((n) => ({ n }));

const base = () => ({
  schemaVersion: 1,
  environments: {
    alpha: {
      server: 'alpha-db.example.test',
      port: 1433,
      databases: ['app', 'reporting', 'sales'],
      auth: structuredClone(READER),
      expect: { serverName: 'ALPHA' },
      write: { auth: structuredClone(WRITER), mode: 'off' },
      limits: { rowCap: 3, requestTimeoutMs: 20_000, lockTimeoutMs: 1_000 },
    },
    beta: { server: 'beta-db.example.test', databases: ['app'], auth: { type: 'sql-login', user: { env: 'BETA_USER' }, password: { command: [HELPER, 'beta'] } } },
  },
});
const edited = (edit, from = base()) => {
  const copy = structuredClone(from);
  edit(copy);
  return copy;
};
/** A narrowing change to alpha's connection identity: one database fewer, the default and the several-databases rule kept. */
const dropSales = (c) => (c.environments.alpha.databases = ['app', 'reporting']);

/** S75's widening set: a database pattern, a write mode on, a new write block, a raised limit and a changed command argv. */
const widen = (c) => {
  c.environments.alpha.databases.push('shop_*');
  c.environments.alpha.write.mode = 'approve';
  c.environments.alpha.limits.requestTimeoutMs = 25_000;
  c.environments.beta.write = { auth: structuredClone(WRITER) };
  c.environments.beta.auth.password.command = [HELPER, 'other'];
};
const WIDENING_KEYS = [
  '/environments/alpha/databases',
  '/environments/alpha/limits/requestTimeoutMs',
  '/environments/alpha/write/mode',
  '/environments/beta/auth/password/command',
  '/environments/beta/write',
];

const sha256 = (bytes) => `sha256:${createHash('sha256').update(bytes).digest('hex')}`;
const NOTES = ['pendingWidening', 'configHeld', 'configInvalid'];
/** A result's data with the reload notes removed: what "unchanged" compares. */
const unchanged = (result) => {
  const data = result.isError ? { ...result.structuredContent } : JSON.parse(result.content[0].text);
  for (const key of NOTES) delete data[key];
  return data;
};
const dataOf = (result) => (result.isError ? result.structuredContent : JSON.parse(result.content[0].text));
/** apply_config of a change holding a widening key: refused with config-widening naming each pointer and rule given, and the file unchanged. */
async function refusedAsWidening(s, next, expectedFingerprint, named) {
  const before = s.source.text();
  const refused = await s.call('apply_config', { configText: JSON.stringify(next), expectedFingerprint });
  assert.equal(refused.structuredContent?.code, 'config-widening', refused.content[0].text);
  for (const [pointer, rule] of named) assert.ok(refused.structuredContent.message.includes(`${pointer} (${rule})`), `the refusal names ${pointer} (${rule}): ${refused.structuredContent.message}`);
  assert.equal(s.source.text(), before, 'a widening change writes nothing');
  return refused;
}

/**
 * main over stdio with an in-memory config file (or a real one), a fake driver and a fake clock.
 * env counts how often a password variable is read: the env secret provider's fetches. A query from
 * `few` returns one row, so its connection goes back to the pool; any other returns five, past
 * the row cap, and its connection is discarded. executors() counts the executors made and not yet
 * closed; extraEnv joins the environment (a helper process needs the system variables).
 */
function start({ config = base(), source, environments = ['alpha', 'beta'], argv = ['--write'], driver = {}, dataDir, clock = createFakeClock(), extraEnv = {} } = {}) {
  const fake = createFakeDriver({ answer: (sql, { batch }) => (batch ? undefined : /FROM few/.test(sql) ? [{ n: 1 }] : FIVE_ROWS), ...driver });
  const configSource = source ?? createFakeConfigSource(config, { path: join(scratch, 'config.json') });
  const counts = { passwordReads: 0 };
  const live = new Set();
  const createExecutor = (binding, options) => {
    const executor = createTediousExecutor(binding, options);
    live.add(executor);
    return {
      ...executor,
      close: async () => {
        live.delete(executor);
        await executor.close();
      },
    };
  };
  const env = new Proxy({ ...extraEnv, ...ENV }, {
    get(target, key) {
      if (key === 'ALPHA_PASSWORD' || key === 'ALPHA_WRITE_PASSWORD') counts.passwordReads += 1;
      return target[key];
    },
  });
  const input = new PassThrough();
  const output = new PassThrough();
  const stderr = new PassThrough();
  const lines = [];
  const text = { out: '' };
  stderr.on('data', (chunk) => lines.push(...String(chunk).split('\n').filter((line) => line !== '')));
  const waiting = new Map();
  let buffer = '';
  output.on('data', (chunk) => {
    text.out += chunk;
    buffer += chunk;
    for (let at = buffer.indexOf('\n'); at >= 0; at = buffer.indexOf('\n')) {
      const message = JSON.parse(buffer.slice(0, at));
      buffer = buffer.slice(at + 1);
      waiting.get(message.id)?.(message);
      waiting.delete(message.id);
    }
  });
  const launch = ['--config', configSource.path, ...environments.flatMap((name) => ['--environment', name]), ...argv, ...(dataDir ? ['--data-dir', dataDir] : [])];
  const running = main({ argv: launch, configSource: source === undefined ? configSource : undefined, createExecutor, driver: fake, clock, env, input, output, stderr, projectDir, ownerOnly: { protectDirectory: async () => {}, protectFile: async () => {} } });
  let id = 0;
  const send = (method, params) =>
    new Promise((resolve) => {
      id += 1;
      waiting.set(id, resolve);
      input.write(`${JSON.stringify({ jsonrpc: '2.0', id, method, params })}\n`);
    });
  return {
    fake,
    clock,
    counts,
    lines,
    text,
    executors: () => live.size,
    source: configSource,
    call: async (name, args = {}) => (await send('tools/call', { name, arguments: args })).result,
    list: async () => (await send('tools/list', {})).result.tools,
    stop: async () => {
      input.end();
      assert.equal(await running, 0);
    },
  };
}

const reloadLines = (lines) => lines.filter((line) => line.includes('event=config-reload'));
// cant-fail-ok: each reason is the user-facing text an environment-closed refusal names (README "Config reload"), so its words are the contract.
const LIST_REPLACED = 'a config reload replaced its databases list with one that keeps no database already listed, so removing the old names would leave none';
const ENVIRONMENTS_REPLACED = 'a config reload names no environment already served, so removing the old ones would leave none';
const requests = (fake) => fake.log.filter(({ event }) => event === 'request').map(({ sql }) => sql);

describe('hot reload', () => {
  it('an invalid file keeps reads on the last valid config with a note, refuses write with config-invalid, and still runs apply_config', async () => {
    const s = start();
    const fingerprint = dataOf(await s.call('describe_environments')).fingerprint;
    assert.equal(fingerprint, sha256(Buffer.from(JSON.stringify(base()))));
    s.source.set('{ "schemaVersion": 1, ');
    const read = await s.call('query', { sql: 'SELECT n FROM t', environment: 'alpha' });
    assert.equal(read.isError, false);
    assert.equal(dataOf(read).rows.length, 3);
    assert.deepEqual(dataOf(read).configInvalid, {
      path: s.source.path,
      error: `cannot parse --config ${s.source.path}: it is not valid JSON`,
      generation: 1,
      fingerprint: sha256(Buffer.from('{ "schemaVersion": 1, ')),
    });
    const write = await s.call('write', { sql: 'DELETE FROM t WHERE id = 1', expectedRows: 1, environment: 'alpha', database: 'app' });
    assert.equal(write.isError, true);
    assert.equal(write.structuredContent.code, 'config-invalid');
    const applied = await s.call('apply_config', { configText: JSON.stringify(base()), expectedFingerprint: sha256(Buffer.from('{ "schemaVersion": 1, ')) });
    assert.equal(applied.isError, false, applied.content[0].text);
    assert.equal(dataOf(applied).written, true);
    const after = await s.call('query', { sql: 'SELECT n FROM t', environment: 'alpha' });
    assert.equal(Object.hasOwn(dataOf(after), 'configInvalid'), false);
    await s.stop();
  });

  it('holds an added database pattern and an added environment: describe_environments stays unchanged until restart and pendingWidening names them', async () => {
    const s = start();
    const before = await s.call('describe_environments');
    s.source.set(edited((c) => {
      c.environments.alpha.databases.push('shop_*');
      c.environments.gamma = { server: 'gamma-db.example.test', databases: ['app'], auth: structuredClone(READER) };
    }));
    const held = await s.call('describe_environments');
    assert.deepEqual(unchanged(held), unchanged(before));
    assert.deepEqual(dataOf(held).pendingWidening, ['/environments/alpha/databases', '/environments/gamma']);
    const refused = await s.call('query', { sql: 'SELECT n FROM t', environment: 'alpha', database: 'shop_west' });
    assert.equal(refused.structuredContent.code, 'database-not-allowed');
    await s.stop();
  });

  it('holds a first valid config after an invalid start as widening, so every call still refuses until restart', async () => {
    const s = start({ config: '{ "schemaVersion": 1, ' });
    s.source.set(base());
    const result = await s.call('query', { sql: 'SELECT n FROM t', environment: 'alpha' });
    assert.equal(result.structuredContent.code, 'config-invalid');
    assert.deepEqual(result.structuredContent.pendingWidening, ['']);
    assert.equal(s.fake.connects(), 0);
    await s.stop();
  });

  it('S84: fetches a secret once per connection identity across reloads, and a held auth change fetches nothing', async () => {
    const s = start();
    const few = () => s.call('query', { sql: 'SELECT n FROM few', environment: 'alpha' });
    await few();
    assert.equal(s.counts.passwordReads, 1);
    for (let i = 0; i < 5; i += 1) {
      s.source.set(base());
      await few();
    }
    assert.equal(s.counts.passwordReads, 1, 'unchanged reloads reuse the pooled connection');
    s.source.set(edited((c) => (c.environments.alpha.auth.user = { env: 'ALPHA_USER_2' })));
    await few();
    assert.equal(s.counts.passwordReads, 1, 'an auth change is held, so nothing is fetched');
    s.source.set(edited(dropSales));
    await few();
    await few();
    assert.equal(s.counts.passwordReads, 2, 'the applied narrowing changed the connection identity: one fresh fetch, then the new pool');
    await s.stop();
  });

  it('keeps tools/list byte-identical across a narrowing reload, a held widening and an invalid file', async () => {
    const s = start();
    const first = JSON.stringify(await s.list());
    const seen = [];
    for (const next of [edited((c) => (c.environments.alpha.limits.rowCap = 2)), edited(widen), '{ broken']) {
      s.source.set(next);
      seen.push(dataOf(await s.call('describe_environments')));
      assert.equal(JSON.stringify(await s.list()), first);
    }
    assert.equal(seen[0].environments[0].limits.rowCap, 2, 'the narrowing applied');
    assert.ok(seen[1].pendingWidening.length > 0, 'the widening was held');
    assert.equal(seen[2].configInvalid.path, s.source.path, 'the broken file was seen');
    await s.stop();
  });
});

describe('S75 a shell rewrite between calls never widens a running process', () => {
  it('server test A, widening only: results, refusals, driver requests and describe_environments are unchanged, and pendingWidening names each key', async () => {
    const s = start();
    const sentBy = async (call) => {
      const mark = requests(s.fake).length;
      const result = await call();
      return { result, sent: requests(s.fake).slice(mark) };
    };
    const read = () => s.call('query', { sql: 'SELECT n FROM t', environment: 'alpha' });
    await read();
    const describeBefore = await s.call('describe_environments');
    const before = await sentBy(read);
    const refusedBefore = await s.call('query', { sql: 'SELECT n FROM t', environment: 'alpha', database: 'shop_west' });
    const writeBefore = await s.call('write', { sql: 'DELETE FROM t WHERE id = 1', expectedRows: 1, environment: 'alpha', database: 'app' });
    s.source.set(edited(widen));
    const describeAfter = await s.call('describe_environments');
    const after = await sentBy(read);
    const readAfter = after.result;
    const refusedAfter = await s.call('query', { sql: 'SELECT n FROM t', environment: 'alpha', database: 'shop_west' });
    const writeAfter = await s.call('write', { sql: 'DELETE FROM t WHERE id = 1', expectedRows: 1, environment: 'alpha', database: 'app' });
    assert.deepEqual(unchanged(describeAfter), unchanged(describeBefore));
    assert.deepEqual(unchanged(readAfter), unchanged(before.result));
    assert.ok(before.sent.length > 0);
    assert.deepEqual(after.sent, before.sent, 'the driver saw the same requests');
    assert.deepEqual(unchanged(refusedAfter), unchanged(refusedBefore));
    assert.deepEqual(unchanged(writeAfter), unchanged(writeBefore));
    assert.equal(writeAfter.structuredContent.code, 'write-not-opted-in');
    for (const result of [describeAfter, readAfter, refusedAfter, writeAfter]) {
      assert.deepEqual(dataOf(result).pendingWidening, WIDENING_KEYS);
      assert.deepEqual(dataOf(result).configHeld.widening, WIDENING_KEYS);
    }
    await s.stop();
  });

  it('server test B: a lowered rowCap in the same write applies on the next call while every widening key keeps its value, and the stderr line, the held note, pendingWidening and apply_config each name every widening key', async () => {
    const mixed = edited((c) => {
      widen(c);
      c.environments.alpha.limits.rowCap = 2;
    });
    const s = start();
    const describeBefore = await s.call('describe_environments');
    s.source.set(mixed);
    const readAfter = await s.call('query', { sql: 'SELECT n FROM t', environment: 'alpha' });
    const describeAfter = await s.call('describe_environments');
    assert.equal(dataOf(readAfter).rows.length, 2, 'the narrowed rowCap applied');
    const expected = unchanged(describeBefore);
    expected.environments[0].limits.rowCap = 2;
    const actual = unchanged(describeAfter);
    assert.notEqual(actual.fingerprint, expected.fingerprint, 'the config in force changed');
    assert.notEqual(actual.fingerprint, sha256(Buffer.from(JSON.stringify(mixed))), 'no file holds the config in force');
    assert.equal(actual.fingerprint, configFingerprint(edited((c) => (c.environments.alpha.limits.rowCap = 2))), 'the fingerprint in force is the canonical JSON of the config built');
    delete expected.fingerprint;
    delete actual.fingerprint;
    assert.deepEqual(actual, expected, 'every widening key kept its previous value');
    for (const result of [readAfter, describeAfter]) {
      assert.deepEqual(dataOf(result).pendingWidening, WIDENING_KEYS);
      assert.deepEqual(dataOf(result).configHeld.widening, WIDENING_KEYS);
      assert.equal(Object.hasOwn(dataOf(result).configHeld, 'narrowingHeld'), false);
    }
    const [line] = reloadLines(s.lines);
    for (const key of WIDENING_KEYS) assert.ok(line.includes(key), `the stderr line names ${key}: ${line}`);
    assert.match(line, /generation=2 outcome=partial/);
    assert.match(line, /narrowing=.*\/environments\/alpha\/limits\/rowCap/);
    await s.stop();

    const t = start();
    const fingerprint = dataOf(await t.call('describe_environments')).fingerprint;
    const refused = await refusedAsWidening(t, mixed, fingerprint, []);
    for (const key of WIDENING_KEYS) assert.ok(refused.structuredContent.message.includes(key), `the refusal names ${key}`);
    assert.equal(refused.structuredContent.message.includes('/environments/alpha/limits/rowCap'), false, 'the refusal names only widening keys');
    await refusedAsWidening(t, edited((c) => (c.environments.beta.auth.password.allowedEnv = ['HOME'])), fingerprint, [['/environments/beta/auth/password/allowedEnv', 'auth-changed']]);
    const sameCommand = edited((c) => (c.environments.beta.auth.password.command = [HELPER, 'beta']), mixed);
    await refusedAsWidening(t, sameCommand, fingerprint, []);
    assert.equal(dataOf(await t.call('query', { sql: 'SELECT n FROM t', environment: 'alpha' })).rows.length, 3, 'the narrowing of a refused change did not apply');
    await t.stop();
  });

  it('a mixed edit that revokes writes to an environment and adds a database applies the revocation on the next call and holds the database', async () => {
    const writable = edited((c) => (c.environments.alpha.write.mode = 'approve'));
    const s = start({ config: writable });
    const writeArgs = { sql: 'DELETE FROM t WHERE id = 1', expectedRows: 1, environment: 'alpha', database: 'app' };
    const before = await s.call('write', writeArgs);
    assert.notEqual(before.structuredContent?.code, 'write-not-opted-in', 'writes were open before the edit');
    s.source.set(edited((c) => {
      delete c.environments.alpha.write;
      c.environments.alpha.databases.push('shop_*');
    }, writable));
    const after = await s.call('write', writeArgs);
    assert.equal(after.structuredContent.code, 'write-not-opted-in');
    assert.match(after.content[0].text, /has no write block/);
    const described = dataOf(await s.call('describe_environments'));
    assert.equal(described.environments[0].write.enabled, false);
    assert.deepEqual(described.environments[0].databases, writable.environments.alpha.databases);
    const refused = await s.call('query', { sql: 'SELECT n FROM t', environment: 'alpha', database: 'shop_west' });
    assert.equal(refused.structuredContent.code, 'database-not-allowed');
    for (const result of [after, refused]) assert.deepEqual(dataOf(result).pendingWidening, ['/environments/alpha/databases']);
    assert.match(reloadLines(s.lines)[0], /outcome=partial .*\/environments\/alpha\/write/);
    await s.stop();
  });

  it('holds a narrowing that widens once a held key is left out, names it in narrowingHeld, and applies the rest', async () => {
    const timed = edited((c) => (c.environments.alpha.limits.wallClockMs = 30_000));
    const dataDir = mkdtempSync(join(scratch, 'data-'));
    const s = start({ config: timed, dataDir });
    s.source.set(edited((c) => {
      delete c.environments.alpha.limits.wallClockMs;
      c.environments.alpha.limits.rowCap = 2;
      c.environments.alpha.connection = { connectTimeoutMs: 5_000 };
    }, timed));
    const described = dataOf(await s.call('describe_environments'));
    assert.equal(described.environments[0].limits.wallClockMs, 30_000);
    assert.equal(described.environments[0].limits.rowCap, 2);
    assert.deepEqual(described.pendingWidening, ['/environments/alpha/connection/connectTimeoutMs']);
    assert.deepEqual(described.configHeld.narrowingHeld, ['/environments/alpha/limits/wallClockMs']);
    assert.match(described.configHeld.reason, /each would widen/);
    const [line] = reloadLines(s.lines);
    assert.match(line, /outcome=partial .*narrowingHeld=.*\/environments\/alpha\/limits\/wallClockMs/);
    const state = JSON.parse(readFileSync(join(dataDir, 'reload-state.json'), 'utf8'));
    assert.deepEqual([state.fingerprint, state.pending, state.narrowingHeld], [described.fingerprint, described.pendingWidening, described.configHeld.narrowingHeld]);
    await s.stop();
  });

  it("lowers one environment's limits on the next call while another environment's raise in the same edit waits, and apply_config reports the same", async () => {
    const before = edited((c) => {
      c.environments.alpha.limits.lockTimeoutMs = 10_000;
      c.environments.beta.limits = { lockTimeoutMs: 1_000 };
    });
    const next = edited((c) => {
      c.environments.alpha.limits.requestTimeoutMs = 8_000;
      c.environments.alpha.limits.lockTimeoutMs = 5_000;
      c.environments.alpha.limits.rowCap = 2;
      c.environments.beta.limits.lockTimeoutMs = 2_000;
    }, before);
    const ALPHA = ['/environments/alpha/limits/lockTimeoutMs', '/environments/alpha/limits/requestTimeoutMs', '/environments/alpha/limits/rowCap'];
    const s = start({ config: before });
    s.source.set(next);
    const read = await s.call('query', { sql: 'SELECT n FROM t', environment: 'alpha' });
    assert.equal(dataOf(read).rows.length, 2, "alpha's lowered rowCap applied");
    const described = dataOf(await s.call('describe_environments'));
    const [alpha, beta] = described.environments;
    assert.deepEqual([alpha.limits.requestTimeoutMs, alpha.limits.lockTimeoutMs, beta.limits.lockTimeoutMs], [8_000, 5_000, 1_000]);
    assert.deepEqual(described.pendingWidening, ['/environments/beta/limits/lockTimeoutMs']);
    assert.equal(Object.hasOwn(described.configHeld, 'narrowingHeld'), false);
    assert.match(reloadLines(s.lines)[0], /generation=2 outcome=partial/);
    await s.stop();

    const t = start({ config: before });
    const fingerprint = dataOf(await t.call('describe_environments')).fingerprint;
    await refusedAsWidening(t, next, fingerprint, [['/environments/beta/limits/lockTimeoutMs', 'limit-raised']]);
    const alphaOnly = edited((c) => (c.environments.beta.limits.lockTimeoutMs = 1_000), next);
    const applied = dataOf(await t.call('apply_config', { configText: JSON.stringify(alphaOnly), expectedFingerprint: fingerprint }));
    assert.equal(applied.written, true);
    assert.deepEqual(applied.narrowing.map(({ pointer }) => pointer), ALPHA);
    assert.deepEqual(applied.widening, []);
    assert.equal(applied.generation, 2);
    await t.stop();
  });

  it('a default write ceiling every write environment inherits: raising it waits and apply_config refuses it, lowering it applies on the next call', async () => {
    const before = edited((c) => (c.defaults = { write: { maxRows: 50 } }));
    const s = start({ config: before });
    const maxRowsOf = async () => dataOf(await s.call('describe_environments')).environments.map(({ environment, write }) => [environment, write.maxRows]);
    assert.deepEqual(await maxRowsOf(), [['alpha', 50], ['beta', null]]);
    const fingerprint = dataOf(await s.call('describe_environments')).fingerprint;
    await refusedAsWidening(s, edited((c) => (c.defaults.write.maxRows = 100), before), fingerprint, [['/defaults/write/maxRows', 'max-rows-raised']]);
    s.source.set(edited((c) => (c.defaults.write.maxRows = 100), before));
    assert.deepEqual(await maxRowsOf(), [['alpha', 50], ['beta', null]]);
    assert.deepEqual(dataOf(await s.call('describe_environments')).pendingWidening, ['/defaults/write/maxRows']);
    s.source.set(edited((c) => (c.defaults.write.maxRows = 20), before));
    assert.deepEqual(await maxRowsOf(), [['alpha', 20], ['beta', null]]);
    await s.stop();
  });

  it('a reload that turns an audit text flag off writes one audit line per flag naming the environment and the config in force, and turning one on writes none', async () => {
    const auditDir = mkdtempSync(join(scratch, 'audit-'));
    const linesOf = () => {
      const home = join(auditDir, 'sql-server');
      if (!existsSync(home)) return [];
      return readdirSync(home).flatMap((name) => readFileSync(join(home, name), 'utf8').split('\n').filter(Boolean).map((line) => JSON.parse(line)));
    };
    const settled = async (count) => {
      for (let tries = 0; tries < 100 && linesOf().length < count; tries += 1) await new Promise((resolve) => setTimeout(resolve, 20));
      return linesOf();
    };
    const keeping = edited((c) => {
      c.audit = { dir: auditDir };
      c.environments.alpha.audit = { keepText: true, scripts: { keepText: true } };
    });
    const s = start({ config: keeping });
    s.source.set(edited((c) => (c.environments.alpha.audit = { keepText: false }), keeping));
    const { fingerprint } = dataOf(await s.call('describe_environments'));
    const lines = await settled(2);
    assert.deepEqual(
      lines.map(({ type, environment, flag, configFingerprint: inForce }) => ({ type, environment, flag, inForce })),
      [
        { type: 'text-dropped', environment: 'alpha', flag: 'keepText', inForce: fingerprint },
        { type: 'text-dropped', environment: 'alpha', flag: 'scripts.keepText', inForce: fingerprint },
      ],
    );
    assert.ok(lines.every((line) => !Object.hasOwn(line, 'statementText')));
    s.source.set(keeping);
    assert.deepEqual(dataOf(await s.call('describe_environments')).pendingWidening, ['/environments/alpha/audit/keepText', '/environments/alpha/audit/scripts/keepText']);
    assert.equal((await settled(3)).length, 2, 'turning keepText on writes no audit line');
    await s.stop();
  });

  it('holds the whole change when its narrowing keys alone break a cross-key rule, naming the problem, and apply_config reports the same', async () => {
    const before = edited((c) => {
      c.defaults = { limits: { requestTimeoutMs: 10_000 } };
      c.environments.alpha.limits.lockTimeoutMs = 12_000;
    });
    const next = edited((c) => {
      c.defaults.limits.requestTimeoutMs = 15_000;
      delete c.environments.alpha.limits.requestTimeoutMs;
    }, before);
    const PROBLEM = /^the narrowing keys applied alone do not make a valid config: .*\/environments\/alpha\/limits\/lockTimeoutMs: must be below requestTimeoutMs/;
    const s = start({ config: before });
    s.source.set(next);
    const described = dataOf(await s.call('describe_environments'));
    assert.deepEqual(described.environments.map(({ limits }) => limits.requestTimeoutMs), [20_000, 10_000]);
    assert.deepEqual(described.pendingWidening, ['/defaults/limits/requestTimeoutMs']);
    assert.deepEqual(described.configHeld.narrowingHeld, ['/environments/alpha/limits/requestTimeoutMs']);
    assert.match(described.configHeld.reason, PROBLEM);
    assert.match(reloadLines(s.lines)[0], /generation=1 outcome=held /);
    await s.stop();

    const t = start({ config: before });
    const fingerprint = dataOf(await t.call('describe_environments')).fingerprint;
    const refused = await refusedAsWidening(t, next, fingerprint, [['/defaults/limits/requestTimeoutMs', 'limit-raised']]);
    assert.equal(refused.structuredContent.message.includes('/environments/alpha/limits/requestTimeoutMs'), false, 'the refusal names only widening keys');
    await t.stop();
  });

  it('closes every environment an edit replaces, each refusing every call with the reason until restart, while the added one waits, and apply_config reports the same', async () => {
    const next = edited((c) => {
      c.defaults = { limits: { rowCap: 2 } };
      c.environments = { gamma: c.environments.beta };
    });
    const s = start();
    s.source.set(next);
    for (const environment of ['alpha', 'beta']) {
      const refused = await s.call('query', { sql: 'SELECT n FROM few', environment });
      assert.equal(refused.structuredContent.code, 'environment-closed', environment);
      assert.match(refused.content[0].text, new RegExp(`^environment ${environment} refuses every call until the next server start \\(an /mcp reconnect\\): ${ENVIRONMENTS_REPLACED}`));
    }
    assert.equal((await s.call('query', { sql: 'SELECT n FROM few', environment: 'gamma' })).structuredContent.code, 'environment-not-allowed');
    const described = dataOf(await s.call('describe_environments'));
    assert.deepEqual(described.environments, []);
    assert.deepEqual(described.closed.map(({ environment }) => environment), ['alpha', 'beta']);
    assert.deepEqual(described.pendingWidening, ['/environments/gamma']);
    assert.deepEqual(described.configHeld.closed.map(({ environment }) => environment), ['alpha', 'beta']);
    assert.match(reloadLines(s.lines)[0], /generation=2 outcome=partial narrowing=.*\/environments\/alpha.* closed="\[\\"alpha\\",\\"beta\\"\]"/);
    await s.stop();

    const t = start();
    const fingerprint = dataOf(await t.call('describe_environments')).fingerprint;
    await refusedAsWidening(t, next, fingerprint, [['/environments/gamma', 'environment-added']]);
    await t.stop();
  });

  it("closes the environment of a databases list that keeps no name already listed: every tool on it refuses with the reason until restart, while another environment's write revocation in the same edit applies, and apply_config reports the same", async () => {
    const writable = edited((c) => {
      c.environments.alpha.write.mode = 'approve';
      c.environments.beta.auth = { type: 'sql-login', user: { env: 'BETA_USER' }, password: { env: 'ALPHA_PASSWORD' } };
    });
    const next = edited((c) => {
      delete c.environments.alpha.write;
      c.environments.beta.databases = ['other'];
    }, writable);
    const BETA = ['/environments/beta/databases'];
    const writeArgs = { sql: 'DELETE FROM t WHERE id = 1', expectedRows: 1, environment: 'alpha', database: 'app' };
    const s = start({ config: writable });
    assert.notEqual((await s.call('write', writeArgs)).structuredContent?.code, 'write-not-opted-in', 'writes were open before the edit');
    assert.equal((await s.call('query', { sql: 'SELECT n FROM few', environment: 'beta' })).isError, false, 'beta served before the edit');
    s.source.set(next);
    const revoked = await s.call('write', writeArgs);
    assert.equal(revoked.structuredContent.code, 'write-not-opted-in');
    const opens = s.fake.connects();
    const tools = (await s.list()).filter(({ inputSchema }) => Object.hasOwn(inputSchema.properties, 'environment'));
    assert.ok(tools.length >= 5, tools.map(({ name }) => name).join());
    for (const { name, inputSchema } of tools) {
      const args = Object.fromEntries((inputSchema.required ?? []).map((key) => [key, inputSchema.properties[key].type === 'integer' ? 1 : 'SELECT n FROM few']));
      for (const database of Object.hasOwn(inputSchema.properties, 'database') ? [undefined, 'app', 'other'] : [undefined]) {
        const refused = await s.call(name, { ...args, environment: 'beta', ...(database === undefined ? {} : { database }) });
        assert.equal(refused.structuredContent?.code, 'environment-closed', `${name} ${database}: ${refused.content[0].text}`);
        assert.equal(refused.structuredContent.environment, 'beta');
        assert.match(refused.content[0].text, new RegExp(`^environment beta refuses every call until the next server start \\(an /mcp reconnect\\): ${LIST_REPLACED}`));
      }
    }
    assert.equal(s.fake.connects(), opens, 'no call to the closed environment reached the driver');
    const betaFirst = s.fake.log.find(({ event, target }) => event === 'open' && target.server === 'beta-db.example.test');
    assert.ok(s.fake.log.some(({ event, id }) => event === 'close' && id === betaFirst.id), "the closed environment's pooled connection closed");
    const kept = await s.call('query', { sql: 'SELECT n FROM few', environment: 'alpha' });
    assert.equal(kept.isError, false, kept.content[0].text);
    const described = dataOf(await s.call('describe_environments'));
    assert.deepEqual(described.environments.map(({ environment }) => environment), ['alpha']);
    assert.deepEqual(described.closed, [{ environment: 'beta', reason: LIST_REPLACED }]);
    assert.deepEqual(described.pendingWidening, BETA);
    assert.deepEqual(described.configHeld.widening, BETA);
    assert.deepEqual(described.configHeld.closed, [{ environment: 'beta', reason: LIST_REPLACED }]);
    assert.equal(Object.hasOwn(described.configHeld, 'narrowingHeld'), false);
    assert.match(described.configHeld.next, /each environment in closed refuses every call until the next server start/);
    assert.match(reloadLines(s.lines)[0], /generation=2 outcome=partial narrowing=.*\/environments\/alpha\/write.*\/environments\/beta\/databases.* closed="\[\\"beta\\"\]"/);
    await s.stop();

    const t = start({ config: writable });
    const fingerprint = dataOf(await t.call('describe_environments')).fingerprint;
    await refusedAsWidening(t, next, fingerprint, [['/environments/beta/databases', 'database-added']]);
    await t.stop();
  });

  it("closes each environment when an edit replaces every environment's databases list, a registration serving one environment included", async () => {
    const replaced = edited((c) => {
      c.environments.alpha.databases = ['extra'];
      c.environments.beta.databases = ['other'];
    });
    const s = start();
    s.source.set(replaced);
    for (const environment of ['alpha', 'beta']) {
      assert.equal((await s.call('query', { sql: 'SELECT n FROM few', environment })).structuredContent.code, 'environment-closed', environment);
    }
    assert.deepEqual(dataOf(await s.call('describe_environments')).closed.map(({ environment }) => environment), ['alpha', 'beta']);
    await s.stop();

    const one = start({ environments: ['alpha'] });
    one.source.set(replaced);
    const unnamed = await one.call('query', { sql: 'SELECT n FROM few' });
    assert.equal(unnamed.structuredContent.code, 'environment-closed', unnamed.content[0].text);
    assert.equal(unnamed.structuredContent.environment, 'alpha');
    await one.stop();
  });

  it('keeps a closed environment closed across later reloads, one restoring its list included, until the next start', async () => {
    const plain = edited((c) => (c.environments.beta.auth = { type: 'sql-login', user: { env: 'BETA_USER' }, password: { env: 'ALPHA_PASSWORD' } }));
    const s = start({ config: plain });
    s.source.set(edited((c) => (c.environments.alpha.databases = ['extra']), plain));
    assert.equal((await s.call('query', { sql: 'SELECT n FROM t', environment: 'alpha', database: 'app' })).structuredContent.code, 'environment-closed');
    s.source.set(edited((c) => (c.environments.beta.limits = { rowCap: 2 }), plain));
    const beta = await s.call('query', { sql: 'SELECT n FROM t', environment: 'beta' });
    assert.equal(dataOf(beta).rows.length, 2, "the restoring reload applied beta's lowered rowCap, so it rebound every environment");
    assert.match(reloadLines(s.lines).at(-1), /generation=3 outcome=applied .*closed="\[\\"alpha\\"\]"/);
    const refused = await s.call('query', { sql: 'SELECT n FROM t', environment: 'alpha', database: 'app' });
    assert.equal(refused.structuredContent.code, 'environment-closed', 'restoring the list does not reopen it');
    assert.equal(Object.hasOwn(dataOf(refused), 'pendingWidening'), false, 'nothing is held');
    assert.deepEqual(dataOf(refused).configHeld.closed.map(({ environment }) => environment), ['alpha']);
    assert.deepEqual(dataOf(refused).configHeld.widening, []);
    s.source.set(plain);
    assert.equal((await s.call('query', { sql: 'SELECT n FROM t', environment: 'alpha', database: 'app' })).structuredContent.code, 'environment-closed');
    assert.deepEqual(dataOf(await s.call('describe_environments')).closed.map(({ environment }) => environment), ['alpha']);
    await s.stop();

    const restarted = start({ config: plain });
    const served = await restarted.call('query', { sql: 'SELECT n FROM t', environment: 'alpha', database: 'app' });
    assert.equal(served.isError, false, 'a new start serves it from the file');
    await restarted.stop();
  });

  it('a removal that moves the default database applies on the next call: the removed database is refused, a call naming no database refuses with the reason until restart, and a named allowed database works', async () => {
    const s = start();
    assert.equal((await s.call('query', { sql: 'SELECT n FROM t', environment: 'alpha', database: 'app' })).isError, false);
    s.source.set(edited((c) => (c.environments.alpha.databases = ['reporting', 'sales'])));
    const removed = await s.call('query', { sql: 'SELECT n FROM t', environment: 'alpha', database: 'app' });
    assert.equal(removed.structuredContent.code, 'database-not-allowed');
    assert.equal(Object.hasOwn(removed.structuredContent, 'pendingWidening'), false, 'nothing is held');
    const opens = s.fake.connects();
    for (const edit of [(c) => (c.environments.alpha.databases = ['reporting', 'sales']), (c) => {
      c.environments.alpha.databases = ['reporting', 'sales'];
      c.environments.alpha.limits.rowCap = 2;
    }]) {
      s.source.set(edited(edit));
      const unnamed = await s.call('query', { sql: 'SELECT n FROM t', environment: 'alpha' });
      assert.equal(unnamed.structuredContent.code, 'database-required');
      assert.match(unnamed.content[0].text, /default database was removed from the config, so until the next server start \(an \/mcp reconnect\) a call must name its database: reporting, sales/);
    }
    assert.equal(s.fake.connects(), opens, 'no call naming no database reached the driver');
    const named = await s.call('query', { sql: 'SELECT n FROM t', environment: 'alpha', database: 'reporting' });
    assert.equal(named.isError, false, named.content[0].text);
    assert.equal(s.fake.log.filter(({ event }) => event === 'open').at(-1).target.database, 'reporting');
    const described = dataOf(await s.call('describe_environments'));
    assert.equal(described.environments[0].defaultDatabase, null);
    assert.match(reloadLines(s.lines).at(-1), /outcome=applied/);
    await s.stop();
  });

  it('a removal that leaves one of several databases applies on the next call, and a write naming no database still refuses until restart', async () => {
    const auditDir = mkdtempSync(join(tmpdir(), 'sql-server-reload-audit-'));
    after(() => rmSync(auditDir, { recursive: true, force: true }));
    const writable = edited((c) => {
      c.audit = { dir: auditDir };
      c.environments.alpha.databases = ['app', 'reporting'];
      c.environments.alpha.write.mode = 'approve';
    });
    const s = start({ config: writable });
    const write = { sql: 'DELETE FROM t WHERE id = 1', expectedRows: 1, environment: 'alpha' };
    s.source.set(edited((c) => (c.environments.alpha.databases = ['app']), writable));
    const removed = await s.call('query', { sql: 'SELECT n FROM t', environment: 'alpha', database: 'reporting' });
    assert.equal(removed.structuredContent.code, 'database-not-allowed');
    const opens = s.fake.connects();
    const unnamed = await s.call('write', write);
    assert.equal(unnamed.structuredContent.code, 'database-required');
    assert.match(unnamed.content[0].text, /allowed more than one database when the server started, so until the next server start \(an \/mcp reconnect\) a write must name its database: app/);
    assert.equal(s.fake.connects(), opens, 'the write naming no database reached no connection');
    const named = await s.call('write', { ...write, database: 'app' });
    assert.notEqual(named.structuredContent?.code, 'database-required', named.content[0].text);
    assert.equal(s.fake.log.filter(({ event }) => event === 'open').at(-1)?.target.database, 'app', named.content[0].text);
    const read = await s.call('query', { sql: 'SELECT n FROM t', environment: 'alpha' });
    assert.equal(read.isError, false, 'a read naming no database keeps the default in force');
    assert.equal(Object.hasOwn(dataOf(read), 'pendingWidening'), false);
    s.source.set(edited((c) => {
      c.environments.alpha.databases = ['app'];
      c.environments.alpha.limits.rowCap = 2;
    }, writable));
    const later = await s.call('write', write);
    assert.equal(later.structuredContent?.code, 'database-required', 'a later reload keeps the rule until restart');
    assert.match(reloadLines(s.lines).at(-1), /generation=3 outcome=applied/);
    await s.stop();
  });

  it('a list that drops a database and adds one applies the removal on the next call and holds the addition', async () => {
    const s = start();
    s.source.set(edited((c) => (c.environments.alpha.databases = ['app', 'reporting', 'extra'])));
    for (const database of ['sales', 'extra']) {
      const refused = await s.call('query', { sql: 'SELECT n FROM t', environment: 'alpha', database });
      assert.equal(refused.structuredContent.code, 'database-not-allowed', database);
      assert.deepEqual(refused.structuredContent.pendingWidening, ['/environments/alpha/databases']);
    }
    assert.deepEqual(dataOf(await s.call('describe_environments')).environments[0].databases, ['app', 'reporting']);
    assert.match(reloadLines(s.lines)[0], /outcome=partial narrowing=.*\/environments\/alpha\/databases.* widening=.*\/environments\/alpha\/databases/);
    await s.stop();
  });

  it('applies a narrowing-only change on the next call, with no reconnect', async () => {
    const s = start();
    s.source.set(edited((c) => (c.environments.alpha.limits.rowCap = 2)));
    const result = await s.call('query', { sql: 'SELECT n FROM t', environment: 'alpha' });
    assert.equal(dataOf(result).rows.length, 2);
    assert.equal(Object.hasOwn(dataOf(result), 'pendingWidening'), false);
    assert.match(reloadLines(s.lines)[0], /generation=2 outcome=applied/);
    await s.stop();
  });

  it('during a hold, apply_config with the configHeld fingerprint writing the file without its widening keys clears the hold', async () => {
    const s = start();
    const narrowed = edited((c) => (c.environments.alpha.limits.rowCap = 2));
    const mixed = edited(widen, narrowed);
    s.source.set(mixed);
    const held = dataOf(await s.call('describe_environments'));
    assert.equal(held.configHeld.fingerprint, sha256(Buffer.from(JSON.stringify(mixed))));
    const stale = await s.call('apply_config', { configText: JSON.stringify(narrowed), expectedFingerprint: held.fingerprint });
    assert.equal(stale.structuredContent.code, 'config-fingerprint-mismatch', 'the top-level fingerprint is the one in force, not the file on disk');
    assert.match(stale.structuredContent.next, /configHeld/);
    assert.equal(stale.structuredContent.configHeld.fingerprint, held.configHeld.fingerprint);
    const applied = await s.call('apply_config', { configText: JSON.stringify(narrowed), expectedFingerprint: held.configHeld.fingerprint });
    assert.equal(applied.isError, false, applied.content[0].text);
    assert.deepEqual([dataOf(applied).narrowing, dataOf(applied).widening, dataOf(applied).pendingWidening], [[], [], []], 'the narrowing was already in force');
    const read = await s.call('query', { sql: 'SELECT n FROM t', environment: 'alpha' });
    assert.equal(dataOf(read).rows.length, 2);
    assert.equal(Object.hasOwn(dataOf(read), 'pendingWidening'), false);
    const described = dataOf(await s.call('describe_environments'));
    assert.equal(described.fingerprint, sha256(Buffer.from(JSON.stringify(narrowed))), 'the file holds the config in force again');
    await s.stop();
  });

  it('after an invalid start, the refusal note carries the fingerprint of the file on disk, which apply_config takes', async () => {
    const broken = '{ "schemaVersion": 1, ';
    const s = start({ config: broken });
    const refused = await s.call('describe_environments');
    assert.equal(refused.structuredContent.code, 'config-invalid');
    assert.deepEqual(refused.structuredContent.configInvalid, {
      path: s.source.path,
      error: `cannot parse --config ${s.source.path}: it is not valid JSON`,
      generation: 0,
      fingerprint: sha256(Buffer.from(broken)),
    });
    const expectedFingerprint = refused.structuredContent.configInvalid.fingerprint;
    await refusedAsWidening(s, base(), expectedFingerprint, [['(whole config)', 'first-valid-config']]);
    const withoutCommand = edited((c) => (c.environments.beta.auth.password = { env: 'BETA_USER' }));
    await refusedAsWidening(s, withoutCommand, expectedFingerprint, [['(whole config)', 'first-valid-config']]);
    assert.equal(s.source.text(), broken, 'with no config in force, a first valid config is a hand edit');
    await s.stop();
  });
});

describe('apply_config writes only narrowing changes', () => {
  it('refuses a changed server with config-widening, naming the key and rule and no value, and leaves the file unchanged', async () => {
    const s = start();
    const fingerprint = dataOf(await s.call('describe_environments')).fingerprint;
    const refused = await refusedAsWidening(s, edited((c) => (c.environments.alpha.server = 'moved-db.example.test')), fingerprint, [['/environments/alpha/server', 'endpoint-changed']]);
    assert.equal(refused.content[0].text.includes('moved-db.example.test'), false, 'the refusal names no value');
    assert.equal(dataOf(await s.call('describe_environments')).fingerprint, fingerprint, 'the config in force is unchanged');
    await s.stop();
  });

  it('refuses a changed password env reference with config-widening and leaves the file unchanged', async () => {
    const s = start();
    const fingerprint = dataOf(await s.call('describe_environments')).fingerprint;
    await refusedAsWidening(s, edited((c) => (c.environments.alpha.auth.password.env = 'ALPHA_WRITE_PASSWORD')), fingerprint, [['/environments/alpha/auth/password/env', 'auth-changed']]);
    await s.stop();
  });

  it('applies a narrowing change that removes a database: the file holds it and the database refuses on the next call', async () => {
    const s = start();
    const fingerprint = dataOf(await s.call('describe_environments')).fingerprint;
    const next = edited(dropSales);
    const applied = await s.call('apply_config', { configText: JSON.stringify(next), expectedFingerprint: fingerprint });
    assert.equal(applied.isError, false, applied.content[0].text);
    assert.deepEqual(dataOf(applied).narrowing.map(({ pointer }) => pointer), ['/environments/alpha/databases']);
    assert.deepEqual(dataOf(applied).widening, []);
    assert.equal(s.source.text(), JSON.stringify(next));
    const refused = await s.call('query', { sql: 'SELECT n FROM t', environment: 'alpha', database: 'sales' });
    assert.equal(refused.structuredContent.code, 'database-not-allowed');
    await s.stop();
  });
});

describe('S76 a reload never mixes configs and never leaks', () => {
  it('(1) a call blocked across a narrowing reload finishes on its start generation', async () => {
    const s = start({ driver: { answer: (sql, { batch }) => (batch ? undefined : /AS hold/.test(sql) ? 'hang' : FIVE_ROWS) } });
    const held = s.call('query', { sql: 'SELECT 1 AS hold', environment: 'alpha' });
    for (let i = 0; i < 100 && s.fake.sends() < 1; i += 1) await new Promise((resolve) => setImmediate(resolve));
    s.source.set(edited((c) => (c.environments.alpha.limits.requestTimeoutMs = 10_000)));
    await s.call('describe_environments');
    let settled = false;
    held.then(() => {
      settled = true;
    });
    s.clock.advance(10_000);
    for (let i = 0; i < 20; i += 1) await new Promise((resolve) => setImmediate(resolve));
    assert.equal(settled, false, 'the narrowed request timeout does not reach a call already running');
    s.clock.advance(10_000);
    const result = await held;
    assert.equal(result.structuredContent.code, 'timeout');
    assert.match(result.structuredContent.message, /20000 ms request timeout/);
    const next = s.call('query', { sql: 'SELECT 2 AS hold', environment: 'alpha' });
    for (let i = 0; i < 100; i += 1) await new Promise((resolve) => setImmediate(resolve));
    s.clock.advance(10_000);
    const late = await next;
    assert.equal(late.structuredContent.code, 'timeout');
    assert.match(late.structuredContent.message, /10000 ms request timeout/, 'a call that starts after the reload runs on the narrowed timeout');
    await s.stop();
  });

  it('(2) after a narrowing change to the connection identity the next call opens a new connection, and the old one closes', async () => {
    const s = start();
    const few = () => s.call('query', { sql: 'SELECT n FROM few', environment: 'alpha' });
    await few();
    await few();
    const [first] = s.fake.log.filter(({ event }) => event === 'open');
    assert.equal(s.fake.connects(), 1, 'the second call reused the pooled connection');
    assert.equal(s.fake.log.some(({ event, id }) => event === 'close' && id === first.id), false);
    s.source.set(edited(dropSales));
    await few();
    const opens = s.fake.log.filter(({ event }) => event === 'open');
    assert.equal(opens.length, 2);
    assert.notEqual(opens[1].id, first.id);
    assert.ok(s.fake.log.some(({ event, id }) => event === 'close' && id === first.id), 'the retired connection closed');
    await s.stop();
  });

  it('(2) on a partial reload, the environment whose identity narrowed retires its pool and secret, and the one whose identity change is held keeps both', async () => {
    const config = edited((c) => (c.environments.beta.auth.password = { env: 'ALPHA_WRITE_PASSWORD' }));
    const s = start({ config });
    const few = async (environment) => {
      const result = await s.call('query', { sql: 'SELECT n FROM few', environment });
      assert.equal(result.isError, false, result.content[0].text);
    };
    const opensTo = (server) => s.fake.log.filter(({ event, target }) => event === 'open' && target.server === server);
    const closed = (connection) => s.fake.log.some(({ event, id }) => event === 'close' && id === connection.id);
    await few('alpha');
    await few('beta');
    const [alphaFirst] = opensTo('alpha-db.example.test');
    const [betaFirst] = opensTo('beta-db.example.test');
    assert.equal(s.counts.passwordReads, 2);
    s.source.set(edited((c) => {
      dropSales(c);
      c.environments.beta.server = 'beta-replica.example.test';
    }, config));
    await few('alpha');
    await few('beta');
    assert.match(reloadLines(s.lines)[0], /generation=2 outcome=partial narrowing=.*\/environments\/alpha\/databases.* widening=.*\/environments\/beta\/server/);
    assert.ok(closed(alphaFirst), "alpha's retired connection closed");
    assert.equal(opensTo('alpha-db.example.test').length, 2, 'alpha opened a new connection');
    assert.equal(closed(betaFirst), false, "beta's connection stays open");
    assert.deepEqual([opensTo('beta-db.example.test').length, opensTo('beta-replica.example.test').length], [1, 0], 'beta reused its pooled connection to the server in force');
    assert.equal(s.counts.passwordReads, 3, "alpha fetched its secret again and beta's stayed remembered");
    assert.deepEqual(dataOf(await s.call('describe_environments')).pendingWidening, ['/environments/beta/server']);
    await s.stop();
  });

  it('(3) a reload opens no connection and fetches no secret', async () => {
    const s = start();
    await s.call('query', { sql: 'SELECT n FROM few', environment: 'alpha' });
    const [connects, reads] = [s.fake.connects(), s.counts.passwordReads];
    const seen = [];
    for (const next of [edited((c) => (c.environments.alpha.limits.rowCap = 2)), edited(widen), '{ broken', base()]) {
      s.source.set(next);
      seen.push(dataOf(await s.call('describe_environments')));
    }
    assert.deepEqual([s.fake.connects(), s.counts.passwordReads], [connects, reads]);
    assert.equal(seen[0].environments[0].limits.rowCap, 2, 'the first reload applied');
    assert.ok(seen[1].pendingWidening.length > 0, 'the second was held');
    assert.equal(seen[2].configInvalid.path, s.source.path, 'the third was invalid');
    await s.stop();
  });

  it('(4) 100 calls on unchanged content read and parse the file once', async () => {
    const s = start();
    for (let i = 0; i < 100; i += 1) await s.call('describe_environments');
    assert.equal(s.source.counts.reads, 1);
    assert.equal(s.source.counts.stats, 101);
    await s.stop();
  });

  it('(5) 100 applied narrowings of the connection identity leave open connections, timers, helper processes, executors and watchers at their baseline', async () => {
    const pids = join(mkdtempSync(join(scratch, 'helper-')), 'pids.txt');
    writeFileSync(pids, '');
    const databases = ['app', ...Array.from({ length: 101 }, (_, i) => `db${String(i).padStart(3, '0')}`)];
    const first = edited((c) => {
      c.environments.alpha.databases = databases;
      c.environments.alpha.auth.password = {
        command: [process.execPath, '-e', "require('fs').appendFileSync(process.argv[1], process.pid + '\\n');process.stdout.write(process.env.ALPHA_PASSWORD)", pids],
        allowedEnv: ['ALPHA_PASSWORD'],
      };
    });
    const s = start({ config: first, extraEnv: process.env });
    const few = async () => {
      const result = await s.call('query', { sql: 'SELECT n FROM few', environment: 'alpha' });
      assert.equal(result.isError, false, result.content[0].text);
    };
    const helpers = () => process.getActiveResourcesInfo().filter((kind) => kind === 'ProcessWrap').length;
    const measure = () => ({ open: s.fake.state.open, timers: s.clock.pending(), helpers: helpers(), executors: s.executors(), watchers: s.source.watchers() });
    await few();
    const baseline = measure();
    assert.deepEqual([baseline.open, baseline.executors], [1, 3]);
    const connects = s.fake.connects();
    for (let i = 1; i <= 100; i += 1) {
      s.source.set(edited((c) => (c.environments.alpha.databases = databases.slice(0, databases.length - i)), first));
      await few();
    }
    const reloads = reloadLines(s.lines);
    assert.deepEqual(reloads.filter((line) => !line.includes('outcome=applied')), [], 'every change applied');
    assert.equal(reloads.length, 100);
    assert.match(reloads.at(-1), /generation=101 outcome=applied/);
    assert.equal(s.fake.connects() - connects, 100, 'each applied change opened one new connection');
    const spawned = readFileSync(pids, 'utf8').trim().split('\n').map(Number);
    assert.equal(spawned.length, 101, 'each applied change dropped the remembered password, so it was fetched again');
    assert.deepEqual(measure(), baseline);
    await s.stop();
    assert.equal(s.source.watchers(), 0, 'the watcher stops with the server');
  });

  it('a narrowing reload that drops an allowed environment refuses its next call before any connection', async () => {
    const s = start();
    s.source.set(edited((c) => delete c.environments.beta));
    const result = await s.call('query', { sql: 'SELECT n FROM t', environment: 'beta' });
    assert.equal(result.structuredContent.code, 'environment-not-allowed');
    assert.equal(s.fake.connects(), 0);
    await s.stop();
  });
});

describe('S77 a change is seen on the next call', () => {
  async function rowCapIs(s, rowCap) {
    assert.equal(dataOf(await s.call('query', { sql: 'SELECT n FROM t', environment: 'alpha' })).rows.length, rowCap);
  }

  it('applies an in-place rewrite and a rename-over rewrite (new ctime only), each on the next call', async () => {
    const s = start();
    s.source.set(edited((c) => (c.environments.alpha.limits.rowCap = 2)));
    await rowCapIs(s, 2);
    const { mtimeMs } = s.source.stat();
    s.source.set(edited((c) => (c.environments.alpha.limits.rowCap = 1)), { mtimeMs, ctimeMs: mtimeMs + 5 });
    await rowCapIs(s, 1);
    await s.stop();
  });

  it('applies two rewrites with equal markers inside one mtime tick, the second by the same-tick re-read', async () => {
    const s = start();
    const markers = { mtimeMs: s.clock.now(), ctimeMs: s.clock.now() };
    s.source.set(edited((c) => (c.environments.alpha.limits.rowCap = 2)), markers);
    await rowCapIs(s, 2);
    s.source.set(edited((c) => (c.environments.alpha.limits.rowCap = 1)), markers);
    await rowCapIs(s, 1);
    await s.stop();
  });

  it('keeps the last valid generation on a torn read and retries on the next call', async () => {
    const s = start();
    const whole = JSON.stringify(edited((c) => (c.environments.alpha.limits.rowCap = 2)));
    s.source.set(whole.slice(0, whole.length - 7));
    await rowCapIs(s, 3);
    s.source.set(whole);
    await rowCapIs(s, 2);
    await s.stop();
  });

  it('on a real file in a temporary directory: in-place, rename-over and same-tick rewrites, and a torn write', async () => {
    const dir = mkdtempSync(join(scratch, 'file-'));
    const path = join(dir, 'config.json');
    writeFileSync(path, JSON.stringify(base()));
    const s = start({ source: { path }, clock: systemClock });
    const withLock = (lockTimeoutMs) => JSON.stringify(edited((c) => (c.environments.alpha.limits.lockTimeoutMs = lockTimeoutMs)));
    const lockIs = async (value) => assert.equal(dataOf(await s.call('describe_environments')).environments[0].limits.lockTimeoutMs, value);
    writeFileSync(path, withLock(900));
    await lockIs(900);
    writeFileSync(join(dir, 'next.json'), withLock(800));
    renameSync(join(dir, 'next.json'), path);
    await lockIs(800);
    writeFileSync(path, withLock(700));
    await lockIs(700);
    writeFileSync(path, withLock(600));
    await lockIs(600);
    writeFileSync(path, withLock(500).slice(0, 20));
    await lockIs(600);
    assert.match(reloadLines(s.lines).at(-1), /outcome=invalid/);
    await s.stop();
  });
});

describe('S79 reload observability', () => {
  it('(1)-(4) one stderr line per reload attempt, a note on every read while invalid, generation N+1 after the fix, and no secret anywhere', async () => {
    const s = start();
    await s.call('query', { sql: 'SELECT n FROM t', environment: 'alpha' });
    s.source.set(edited((c) => (c.environments.alpha.limits.rowCap = 2)));
    await s.call('describe_environments');
    s.source.set(edited((c) => (c.environments.alpha.limits.rowCap = 'two')));
    const invalidResults = [
      await s.call('query', { sql: 'SELECT n FROM t', environment: 'alpha' }),
      await s.call('list_objects', { environment: 'alpha' }),
      await s.call('describe_object', { environment: 'alpha', name: 't' }),
      await s.call('preview_write', { environment: 'alpha', name: 't' }),
      await s.call('describe_environments'),
      await s.call('write', { sql: 'DELETE FROM t WHERE id = 1', expectedRows: 1, environment: 'alpha', database: 'app' }),
      await s.call('apply_config', { configText: JSON.stringify(edited((c) => (c.environments.alpha.limits.rowCap = 1))), expectedFingerprint: `sha256:${'0'.repeat(64)}` }),
    ];
    assert.equal(invalidResults[5].structuredContent.code, 'config-invalid');
    assert.equal(invalidResults[6].structuredContent.code, 'config-fingerprint-mismatch');
    for (const result of invalidResults) {
      const note = dataOf(result).configInvalid;
      assert.equal(note.path, s.source.path);
      assert.match(note.error, /\/environments\/alpha\/limits\/rowCap/);
      assert.equal(note.generation, 2);
    }
    s.source.set(edited((c) => (c.environments.alpha.limits.rowCap = 1)));
    await s.call('describe_environments');
    const reloads = reloadLines(s.lines);
    assert.equal(reloads.length, 3, reloads.join('\n'));
    assert.match(reloads[0], /generation=2 outcome=applied/);
    assert.match(reloads[1], /generation=2 outcome=invalid/);
    assert.match(reloads[2], /generation=3 outcome=applied/);
    await s.stop();
    assert.equal(s.lines.some((line) => line.includes(SENTINEL)), false);
    assert.equal(s.text.out.includes(SENTINEL), false);
  });

  it('G3: writes the held widening and each closed environment to reload-state.json in the data directory, and removes it only when nothing is held or closed', async () => {
    const dataDir = mkdtempSync(join(scratch, 'data-'));
    const statePath = join(dataDir, 'reload-state.json');
    const s = start({ dataDir });
    const fingerprint = dataOf(await s.call('describe_environments')).fingerprint;
    s.source.set(edited(widen));
    await s.call('describe_environments');
    const state = JSON.parse(readFileSync(statePath, 'utf8'));
    assert.deepEqual(Object.keys(state).sort(), ['fingerprint', 'pending', 'since']);
    assert.equal(state.fingerprint, fingerprint);
    assert.deepEqual(state.pending, WIDENING_KEYS);
    assert.equal(readFileSync(statePath, 'utf8').includes(HELPER), false);
    s.source.set(base());
    await s.call('describe_environments');
    assert.equal(existsSync(statePath), false);

    s.source.set(edited((c) => (c.environments.alpha.databases = ['extra'])));
    await s.call('describe_environments');
    const closing = JSON.parse(readFileSync(statePath, 'utf8'));
    assert.deepEqual([closing.pending, closing.closed], [['/environments/alpha/databases'], ['alpha']]);
    s.source.set(base());
    assert.equal(dataOf(await s.call('describe_environments')).configHeld.widening.length, 0, 'nothing is held');
    const closedOnly = JSON.parse(readFileSync(statePath, 'utf8'));
    assert.deepEqual(Object.keys(closedOnly).sort(), ['closed', 'fingerprint', 'pending', 'since']);
    assert.deepEqual([closedOnly.pending, closedOnly.closed], [[], ['alpha']]);
    await s.stop();
  });
});
