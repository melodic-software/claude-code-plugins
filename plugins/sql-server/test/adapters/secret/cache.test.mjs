import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
import { chmodSync, mkdtempSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { PassThrough } from 'node:stream';
import { after, describe, it } from 'node:test';
import { createFakeClock } from '../../../src/adapters/clock/fake.mjs';
import { SOFT_EXIT_CODE, createCommandSecretProvider } from '../../../src/adapters/secret/command.mjs';
import { createSecretCache } from '../../../src/adapters/secret/cache.mjs';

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
function commandOver(cache, exits) {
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

  it('CACHE-SOFTHARD a value served from the cache is kept, so the next resolve spawns nothing', async () => {
    const { cache } = newCache();
    await cache.write(KEY, 'sentinel-7c-cached');
    const command = commandOver(cache, [[SOFT_EXIT_CODE, '']]);
    assert.equal(await command.provider.resolve(ref(true), { key: KEY, label: LABEL }), 'sentinel-7c-cached');
    assert.equal(await command.provider.resolve(ref(true), { key: KEY, label: LABEL }), 'sentinel-7c-cached');
    assert.equal(command.spawns(), 1);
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

describe('the cache on POSIX', () => {
  const posixOnly = { skip: WIN && 'POSIX only' };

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
