import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { EventEmitter } from 'node:events';
import { chmodSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs';
import nodeFs from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { PassThrough } from 'node:stream';
import { after, describe, it } from 'node:test';
import { createFakeClock } from '../../../src/adapters/clock/fake.mjs';
import { SOFT_EXIT_CODE, createCommandSecretProvider } from '../../../src/adapters/secret/command.mjs';
import { createSecretCache } from '../../../src/adapters/secret/cache.mjs';
import { systemClock } from '../../../src/adapters/clock/system.mjs';
import { createSecretProviders } from '../../../src/main.mjs';

const WIN = process.platform === 'win32';
const LABEL = 'environments.alpha.auth.password';
const KEY = 'alpha/read';
const ref = (cacheLastKnownGood) => ({ command: [WIN ? 'C:\\tools\\secret.exe' : '/opt/helpers/secret'], cacheLastKnownGood });

/** Stands in for the Windows ACL helper in these unit tests; ACL-WIN covers the real one. */
const passingAcl = { protectDirectory: async () => {}, protectFile: async () => {}, verify: async () => true };

const dirs = [];
after(() => dirs.forEach((dir) => rmSync(dir, { recursive: true, force: true })));
const cacheDir = () => {
  const base = mkdtempSync(join(tmpdir(), 'sql-server-cache-'));
  dirs.push(base);
  return join(base, 'cache');
};
const newCache = (dir = cacheDir()) => ({ dir, cache: createSecretCache({ dir, platform: process.platform, acl: WIN ? passingAcl : undefined }) });

/** A command provider over fake children that finish as `exits` says, in spawn order. */
function commandOver(cache, exits, extra = {}) {
  const clock = createFakeClock();
  let spawned = 0;
  const spawn = () => {
    const child = new EventEmitter();
    child.pid = 515151;
    child.stdout = new PassThrough();
    child.kill = () => {};
    const [code, stdout] = exits[spawned] ?? [0, 'v\n'];
    spawned += 1;
    if (code === 'hang') return child;
    setImmediate(() => {
      if (stdout) child.stdout.write(stdout);
      child.stdout.end();
      child.emit('exit', code, null);
      child.emit('close', code, null);
    });
    return child;
  };
  const provider = createCommandSecretProvider({
    spawn,
    execFile: (file, args, options, callback) => setImmediate(() => callback(new Error('taskkill exited 128'))),
    kill: () => {
      throw Object.assign(new Error('kill ESRCH'), { code: 'ESRCH' });
    },
    platform: process.platform,
    env: { PATH: '/usr/bin', SystemRoot: 'C:\\Windows' },
    cwd: tmpdir(),
    timeoutMs: 1000,
    maxStdoutBytes: 64,
    clock,
    cache,
    ...extra,
  });
  return { provider, spawns: () => spawned, clock };
}

/** Counts reads through to a real cache. */
function spied(cache) {
  let reads = 0;
  return { cache: { read: (key) => ((reads += 1), cache.read(key)), write: (key, value) => cache.write(key, value) }, reads: () => reads };
}

describe('the last-known-good cache behind the command provider', () => {
  it('CACHE-SOFTHARD a soft exit with a cached value serves it', async () => {
    const { cache } = newCache();
    await cache.write(KEY, 'sentinel-7c-cached');
    const { provider } = commandOver(cache, [[SOFT_EXIT_CODE, '']]);
    assert.equal(await provider.resolve(ref(true), { key: KEY, label: LABEL }), 'sentinel-7c-cached');
  });

  it('CACHE-SOFTHARD a hard exit with a cached value throws hard and never reads the cache', async () => {
    const { cache } = newCache();
    await cache.write(KEY, 'sentinel-7c-cached');
    const spy = spied(cache);
    const { provider } = commandOver(spy.cache, [[1, '']]);
    await assert.rejects(provider.resolve(ref(true), { key: KEY, label: LABEL }), (error) => error.code === 'secret-command-exit' && error.soft === false);
    assert.equal(spy.reads(), 0);
  });

  it('CACHE-SOFTHARD a soft exit with no cache entry rethrows the soft error', async () => {
    const { cache } = newCache();
    const { provider } = commandOver(cache, [[SOFT_EXIT_CODE, '']]);
    await assert.rejects(provider.resolve(ref(true), { key: KEY, label: LABEL }), (error) => error.code === 'secret-command-soft-exit' && error.soft === true);
  });

  it('CACHE-SOFTHARD a soft exit on a reference that did not opt in never reads the cache', async () => {
    const { cache } = newCache();
    await cache.write(KEY, 'sentinel-7c-cached');
    const spy = spied(cache);
    const { provider } = commandOver(spy.cache, [[SOFT_EXIT_CODE, '']]);
    await assert.rejects(provider.resolve(ref(false), { key: KEY, label: LABEL }), { code: 'secret-command-soft-exit' });
    assert.equal(spy.reads(), 0);
  });

  it('CACHE-SOFTHARD a success writes the cache only when the reference opts in', async () => {
    const optedIn = newCache();
    const first = commandOver(optedIn.cache, [[0, 'sentinel-7c-live\n']]);
    assert.equal(await first.provider.resolve(ref(true), { key: KEY, label: LABEL }), 'sentinel-7c-live');
    await first.provider.close();
    assert.deepEqual(await optedIn.cache.read(KEY), { hit: true, value: 'sentinel-7c-live' });

    const optedOut = newCache();
    const second = commandOver(optedOut.cache, [[0, 'sentinel-7c-live\n']]);
    assert.equal(await second.provider.resolve(ref(false), { key: KEY, label: LABEL }), 'sentinel-7c-live');
    await second.provider.close();
    assert.deepEqual(await optedOut.cache.read(KEY), { hit: false, reason: 'absent' });
  });

  it('CACHE-SOFTHARD a value served from the cache is not kept, so the next resolve runs the helper again', async () => {
    const { cache } = newCache();
    await cache.write(KEY, 'sentinel-7c-cached');
    const command = commandOver(cache, [[SOFT_EXIT_CODE, ''], [0, 'sentinel-7c-fresh\n']]);
    assert.equal(await command.provider.resolve(ref(true), { key: KEY, label: LABEL }), 'sentinel-7c-cached');
    assert.equal(await command.provider.resolve(ref(true), { key: KEY, label: LABEL }), 'sentinel-7c-fresh');
    assert.equal(command.spawns(), 2);
  });

  it('CACHE-SOFTHARD a value served from the cache past maxAgeMs is not served on the next resolve', async () => {
    const dir = cacheDir();
    let now = 1_000;
    const aged = createSecretCache({ dir, platform: process.platform, acl: WIN ? passingAcl : undefined, now: () => now, maxAgeMs: 60_000 });
    await aged.write(KEY, 'sentinel-7c-aging');
    const command = commandOver(aged, [[SOFT_EXIT_CODE, ''], [SOFT_EXIT_CODE, '']]);
    now = 61_000;
    assert.equal(await command.provider.resolve(ref(true), { key: KEY, label: LABEL }), 'sentinel-7c-aging');
    now = 61_001;
    await assert.rejects(command.provider.resolve(ref(true), { key: KEY, label: LABEL }), { code: 'secret-command-soft-exit' });
  });

  it('CACHE-KEY the cache reads and writes under cacheKey, apart from the memo key', async () => {
    const { cache } = newCache();
    const first = commandOver(cache, [[0, 'sentinel-7c-keyed\n']]);
    assert.equal(await first.provider.resolve(ref(true), { key: KEY, label: LABEL, cacheKey: 'server-a' }), 'sentinel-7c-keyed');
    await first.provider.close();
    const other = commandOver(cache, [[SOFT_EXIT_CODE, '']]);
    await assert.rejects(other.provider.resolve(ref(true), { key: KEY, label: LABEL, cacheKey: 'server-b' }), { code: 'secret-command-soft-exit' });
    const same = commandOver(cache, [[SOFT_EXIT_CODE, '']]);
    assert.equal(await same.provider.resolve(ref(true), { key: KEY, label: LABEL, cacheKey: 'server-a' }), 'sentinel-7c-keyed');
  });

  it('CACHE-REJECT invalidate after a refused sign-in removes the entry, so a later soft failure serves nothing', async () => {
    const { cache } = newCache();
    const fetched = commandOver(cache, [[0, 'sentinel-7c-rejected\n'], [SOFT_EXIT_CODE, '']]);
    assert.equal(await fetched.provider.resolve(ref(true), { key: KEY, label: LABEL, cacheKey: 'server-a' }), 'sentinel-7c-rejected');
    fetched.provider.invalidate(KEY);
    await assert.rejects(fetched.provider.resolve(ref(true), { key: KEY, label: LABEL, cacheKey: 'server-a' }), { code: 'secret-command-soft-exit' });
    await fetched.provider.close();
    assert.deepEqual(await cache.read('server-a'), { hit: false, reason: 'absent' });
  });

  it('CACHE-REJECT when the entry cannot be removed, this process still never serves the refused value, until a fresh fetch replaces it', async () => {
    const { cache } = newCache();
    await cache.write(KEY, 'sentinel-7c-stuck');
    const stuck = { read: (key) => cache.read(key), write: (key, value) => cache.write(key, value), remove: async () => Promise.reject(new Error('EPERM')) };
    const command = commandOver(stuck, [[SOFT_EXIT_CODE, ''], [SOFT_EXIT_CODE, ''], [0, 'sentinel-7c-new\n'], [SOFT_EXIT_CODE, '']]);
    assert.equal(await command.provider.resolve(ref(true), { key: KEY, label: LABEL }), 'sentinel-7c-stuck');
    command.provider.invalidate(KEY);
    await assert.rejects(command.provider.resolve(ref(true), { key: KEY, label: LABEL }), { code: 'secret-command-soft-exit' });
    assert.equal(await command.provider.resolve(ref(true), { key: KEY, label: LABEL }), 'sentinel-7c-new');
    command.provider.invalidate(KEY);
    await command.provider.close();
    const reader = commandOver(cache, [[SOFT_EXIT_CODE, '']]);
    assert.equal(await reader.provider.resolve(ref(true), { key: KEY, label: LABEL }), 'sentinel-7c-new', 'a later process reads what is on disk');
  });

  it('CACHE-REJECT a sign-in refused while the cache read is pending: the read value is not served', async () => {
    const { cache } = newCache();
    await cache.write(KEY, 'sentinel-7c-raced');
    let readCalled;
    const called = new Promise((resolve) => (readCalled = resolve));
    let openGate;
    const gate = new Promise((resolve) => (openGate = resolve));
    const deferred = {
      read: async (key) => {
        readCalled();
        await gate;
        return cache.read(key);
      },
      write: (key, value) => cache.write(key, value),
      remove: (key) => cache.remove(key),
    };
    const command = commandOver(deferred, [[SOFT_EXIT_CODE, '']]);
    const resolving = command.provider.resolve(ref(true), { key: KEY, label: LABEL });
    await called;
    command.provider.invalidate(KEY);
    openGate();
    await assert.rejects(resolving, { code: 'secret-command-soft-exit' });
    await command.provider.close();
    assert.deepEqual(await cache.read(KEY), { hit: false, reason: 'absent' }, 'the refused entry is deleted too');
  });

  it('CACHE-REJECT an entry that cannot be deleted is reported once, by the hash of its key only', async () => {
    const { cache } = newCache();
    const events = [];
    const stuck = { read: (key) => cache.read(key), write: (key, value) => cache.write(key, value), remove: async () => Promise.reject(new Error('EPERM sentinel-7c-path')) };
    const command = commandOver(stuck, [[0, 'sentinel-7c-kept\n']], { log: (fields) => events.push(fields) });
    assert.equal(await command.provider.resolve(ref(true), { key: KEY, label: LABEL, cacheKey: 'server-a' }), 'sentinel-7c-kept');
    command.provider.invalidate(KEY);
    await command.provider.close();
    assert.deepEqual(events, [
      { event: 'last-known-good-not-deleted', reason: 'cache entry not deleted', entry: createHash('sha256').update('server-a', 'utf8').digest('hex') },
    ]);
    assert.equal(JSON.stringify(events).includes('sentinel-7c'), false);
    assert.equal(JSON.stringify(events).includes('server-a'), false);
  });

  it('CACHE-REJECT a cache-served value that is refused is removed too', async () => {
    const { cache } = newCache();
    await cache.write(KEY, 'sentinel-7c-stale');
    const command = commandOver(cache, [[SOFT_EXIT_CODE, ''], [SOFT_EXIT_CODE, '']]);
    assert.equal(await command.provider.resolve(ref(true), { key: KEY, label: LABEL }), 'sentinel-7c-stale');
    command.provider.invalidate(KEY);
    await assert.rejects(command.provider.resolve(ref(true), { key: KEY, label: LABEL }), { code: 'secret-command-soft-exit' });
    await command.provider.close();
    assert.deepEqual(await cache.read(KEY), { hit: false, reason: 'absent' });
  });
});

describe('the cache after a timeout', () => {
  it('CACHE-SOFTHARD an unclean timeout throws hard and never reads the cache', async () => {
    const { cache } = newCache();
    await cache.write(KEY, 'sentinel-7c-cached');
    const spy = spied(cache);
    const command = commandOver(spy.cache, [['hang']]);
    const pending = command.provider.resolve(ref(true), { key: KEY, label: LABEL });
    command.clock.advance(1000);
    await assert.rejects(pending, (error) => error.code === 'secret-command-timeout-unclean' && error.soft === false);
    assert.equal(spy.reads(), 0);
  });
});

describe('the cache age limit', () => {
  const at = (ms) => () => ms;
  const agedCache = (dir, now, maxAgeMs) => createSecretCache({ dir, platform: process.platform, acl: WIN ? passingAcl : undefined, now, maxAgeMs });

  it('CACHE-AGE with no maxAgeMs an entry of any age is a hit', async () => {
    const dir = cacheDir();
    await agedCache(dir, at(1_000)).write(KEY, 'sentinel-7c-old');
    assert.deepEqual(await agedCache(dir, at(1_000 + 400 * 24 * 3600 * 1000)).read(KEY), { hit: true, value: 'sentinel-7c-old' });
  });

  it('CACHE-AGE with maxAgeMs an entry at the limit is a hit and one past it is an expired miss', async () => {
    const dir = cacheDir();
    await agedCache(dir, at(1_000), 60_000).write(KEY, 'sentinel-7c-aged');
    assert.deepEqual(await agedCache(dir, at(61_000), 60_000).read(KEY), { hit: true, value: 'sentinel-7c-aged' });
    assert.deepEqual(await agedCache(dir, at(61_001), 60_000).read(KEY), { hit: false, reason: 'expired' });
  });

  it('CACHE-AGE refuses a maxAgeMs that is not a positive number', () => {
    assert.throws(() => agedCache(cacheDir(), at(0), 0), TypeError);
  });
});

describe('the cache file format', () => {
  async function corrupted(rewrite) {
    const { dir, cache } = newCache();
    await cache.write(KEY, 'sentinel-7c-torn');
    const [name] = readdirSync(dir);
    const file = join(dir, name);
    writeFileSync(file, rewrite(readFileSync(file, 'utf8')));
    return cache.read(KEY);
  }

  const torn = {
    'a truncated file': (text) => text.slice(0, Math.floor(text.length / 2)),
    'a non-JSON file': () => 'sentinel-7c-torn is not JSON',
    'valid JSON of the wrong shape': () => JSON.stringify({ v: 2, secret: 'sentinel-7c-torn' }),
  };
  for (const [name, rewrite] of Object.entries(torn)) {
    it(`CACHE-TORN ${name} reads as a torn miss that holds no file content`, async () => {
      const result = await corrupted(rewrite);
      assert.deepEqual(result, { hit: false, reason: 'torn' });
      assert.equal(JSON.stringify(result).includes('sentinel-7c'), false);
    });
  }

  it('CACHE-TORN an absent file reads as an absent miss', async () => {
    const { cache } = newCache();
    await cache.write(KEY, 'sentinel-7c-present');
    assert.deepEqual(await cache.read('beta/read'), { hit: false, reason: 'absent' });
  });

  it('CACHE-TORN the file name carries no key text', async () => {
    const { dir, cache } = newCache();
    await cache.write('alpha/shop_reader', 'sentinel-7c-name');
    const [name] = readdirSync(dir);
    assert.match(name, /^[0-9a-f]{64}$/);
  });
});

describe('concurrent cache writers', () => {
  it('CACHE-RACE two concurrent writes of one key leave one readable file and no temp file, 20 times over', async () => {
    const { dir, cache } = newCache();
    for (let round = 0; round < 20; round += 1) {
      const key = `alpha/read-${round}`;
      const values = [`sentinel-7c-a${round}`, `sentinel-7c-b${round}`];
      await Promise.all(values.map((value) => cache.write(key, value)));
      const result = await cache.read(key);
      assert.equal(result.hit, true, `round ${round}: ${JSON.stringify(result)}`);
      assert.ok(values.includes(result.value), `round ${round}`);
    }
    const names = readdirSync(dir);
    assert.equal(names.length, 20);
    assert.deepEqual(
      names.filter((name) => name.endsWith('.tmp')),
      [],
    );
  });
});

describe('the last-known-good key and the listed environment', () => {
  const TOKEN = 'p7-token-4b2e91';
  const listing = (script) => ({ command: [process.execPath, '-e', script], cacheLastKnownGood: true, allowedEnv: ['TEST_TOKEN'] });
  const PRINTS = listing('process.stdout.write("sentinel-7c-live")');
  const SOFT = listing(`process.exit(${SOFT_EXIT_CODE})`);
  // One cacheKey stands for one server, port, principal, argv and field, as sql-login builds it.
  const OPTIONS = { key: 'alpha', label: LABEL, cacheKey: JSON.stringify(['db.example.test', 1433, 'principal', ['/opt/helper'], 'password']) };
  const providersFor = (base, token) =>
    createSecretProviders({ env: { ...process.env, TEST_TOKEN: token }, clock: systemClock, dataDir: base, acl: WIN ? passingAcl : undefined });

  it('CACHE-KEY two references alike but for a listed env value miss each other\'s entry, and no value reaches the file name or file', async () => {
    const base = mkdtempSync(join(tmpdir(), 'sql-server-cache-env-'));
    dirs.push(base);
    const writer = providersFor(base, `${TOKEN}-one`);
    assert.equal(await writer.resolve(PRINTS, OPTIONS), 'sentinel-7c-live');
    await writer.close();

    const changed = providersFor(base, `${TOKEN}-two`);
    await assert.rejects(changed.resolve(SOFT, OPTIONS), { code: 'secret-command-soft-exit' });
    await changed.close();

    const unchanged = providersFor(base, `${TOKEN}-one`);
    assert.equal(await unchanged.resolve(SOFT, OPTIONS), 'sentinel-7c-live', 'the same listed value finds the entry');
    await unchanged.close();

    const dir = join(base, 'last-known-good');
    const files = readdirSync(dir);
    assert.equal(files.length, 1);
    for (const file of files) {
      assert.equal(file.includes(TOKEN), false);
      assert.equal(readFileSync(join(dir, file), 'utf8').includes(TOKEN), false);
    }
  });

  it('CACHE-REJECT the providers report an entry they cannot delete through log, naming its file only', async () => {
    const base = mkdtempSync(join(tmpdir(), 'sql-server-cache-stuck-'));
    dirs.push(base);
    const events = [];
    const secrets = createSecretProviders({
      env: { ...process.env, TEST_TOKEN: TOKEN },
      clock: systemClock,
      dataDir: base,
      acl: WIN ? passingAcl : undefined,
      log: (fields) => events.push(fields),
    });
    assert.equal(await secrets.resolve(PRINTS, OPTIONS), 'sentinel-7c-live');
    await secrets.close();
    const dir = join(base, 'last-known-good');
    const [file] = readdirSync(dir);
    // The entry becomes a non-empty directory, which the cache's file delete cannot remove.
    rmSync(join(dir, file));
    mkdirSync(join(dir, file));
    writeFileSync(join(dir, file, 'keep'), '');
    const again = createSecretProviders({
      env: { ...process.env, TEST_TOKEN: TOKEN },
      clock: systemClock,
      dataDir: base,
      acl: WIN ? passingAcl : undefined,
      log: (fields) => events.push(fields),
    });
    assert.equal(await again.resolve(PRINTS, OPTIONS), 'sentinel-7c-live');
    again.invalidate('alpha');
    await again.close();
    assert.deepEqual(events, [{ event: 'last-known-good-not-deleted', reason: 'cache entry not deleted', entry: file }]);
  });
});

describe('one cache directory per process', () => {
  it('CACHE-ONCE references with different settings protect the shared directory once', { skip: !WIN && 'Windows directory protection only' }, async () => {
    const protectedDirs = [];
    const acl = { ...passingAcl, protectDirectory: async (dir) => void protectedDirs.push(dir) };
    const base = mkdtempSync(join(tmpdir(), 'sql-server-cache-once-'));
    dirs.push(base);
    const secrets = createSecretProviders({ env: process.env, clock: systemClock, platform: 'win32', dataDir: base, acl });
    const printing = (extra) => ({ command: [process.execPath, '-e', 'process.stdout.write("sentinel-7c-once")'], cacheLastKnownGood: true, ...extra });
    await secrets.resolve(printing({}), { key: 'alpha', label: LABEL });
    await secrets.resolve(printing({ maxAgeMs: 60_000 }), { key: 'beta', label: LABEL });
    await secrets.resolve(printing({ timeoutMs: 15_000 }), { key: 'gamma', label: LABEL });
    await secrets.close();
    assert.deepEqual(protectedDirs, [join(base, 'last-known-good')]);
  });
});

describe('an existing cache directory on POSIX', () => {
  const UID = 1000;
  /**
   * The real file system, with the cache directory's mode and owner read from `state`, so the
   * POSIX branch runs on any host; chmod calls on it are recorded and update the mode.
   */
  function posixView(dir, state) {
    const chmods = [];
    const view = (stat) => Object.assign(Object.create(Object.getPrototypeOf(stat)), stat, { mode: 0o40000 | state.mode, uid: state.uid });
    const fs = {
      ...nodeFs,
      stat: async (target) => (target === dir ? view(await nodeFs.stat(target)) : nodeFs.stat(target)),
      lstat: async (target) => (target === dir ? view(await nodeFs.lstat(target)) : Object.assign(await nodeFs.lstat(target), { mode: 0o100600, uid: UID })),
      chmod: async (target, mode) => {
        chmods.push([target, mode]);
        if (target === dir) state.mode = mode;
      },
    };
    return { fs, chmods };
  }

  it('CACHE-POSIX a directory the user owns, opened wider than 0700, is narrowed to 0700 and then serves', async () => {
    const dir = cacheDir();
    const state = { mode: 0o755, uid: UID };
    const { fs, chmods } = posixView(dir, state);
    const cache = createSecretCache({ dir, platform: 'linux', fs, uid: UID });
    await cache.write(KEY, 'sentinel-7c-narrowed');
    assert.deepEqual(chmods, [[dir, 0o700]]);
    assert.deepEqual(await cache.read(KEY), { hit: true, value: 'sentinel-7c-narrowed' });
  });

  it('CACHE-POSIX a directory another user owns is refused, and nothing is written', async () => {
    const dir = cacheDir();
    const { fs, chmods } = posixView(dir, { mode: 0o700, uid: UID + 1 });
    const cache = createSecretCache({ dir, platform: 'linux', fs, uid: UID });
    await assert.rejects(cache.write(KEY, 'sentinel-7c-foreign'), /owned by another user/);
    assert.deepEqual(chmods, []);
    assert.deepEqual(readdirSync(dir), []);
  });
});

describe('the cache on POSIX', () => {
  const posixOnly = { skip: WIN && 'POSIX only' };

  it('CACHE-POSIX narrows an existing 0755 directory to 0700 on the first write', posixOnly, async () => {
    const dir = cacheDir();
    mkdirSync(dir, { mode: 0o755 });
    chmodSync(dir, 0o755);
    const { cache } = newCache(dir);
    await cache.write(KEY, 'sentinel-7c-narrow');
    assert.equal(statSync(dir).mode & 0o777, 0o700);
  });

  it('CACHE-POSIX writes the file 0600 in a 0700 directory', posixOnly, async () => {
    const { dir, cache } = newCache();
    await cache.write(KEY, 'sentinel-7c-mode');
    const [name] = readdirSync(dir);
    assert.equal(statSync(join(dir, name)).mode & 0o777, 0o600);
    assert.equal(statSync(dir).mode & 0o777, 0o700);
  });

  it('CACHE-POSIX refuses a file opened to the group', posixOnly, async () => {
    const { dir, cache } = newCache();
    await cache.write(KEY, 'sentinel-7c-mode');
    const [name] = readdirSync(dir);
    chmodSync(join(dir, name), 0o640);
    assert.deepEqual(await cache.read(KEY), { hit: false, reason: 'mode-refused' });
  });

  it('CACHE-POSIX refuses a directory opened to the group', posixOnly, async () => {
    const { dir, cache } = newCache();
    await cache.write(KEY, 'sentinel-7c-mode');
    chmodSync(dir, 0o750);
    assert.deepEqual(await cache.read(KEY), { hit: false, reason: 'mode-refused' });
  });
});
