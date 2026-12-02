import assert from 'node:assert/strict';
import { existsSync, lstatSync, realpathSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname } from 'node:path';
import { describe, it } from 'node:test';
import { systemClock } from '../../../src/adapters/clock/system.mjs';
import { createHelperDirectory, createSecretProviders } from '../../../src/main.mjs';

const WIN = process.platform === 'win32';
const canonical = (dir) => (WIN ? realpathSync.native(dir).toLowerCase() : realpathSync.native(dir));
const REPORT = [process.execPath, '-e', 'process.stdout.write(process.cwd())'];
const LABEL = 'environments.alpha.auth.password';

describe('the helper working directory', () => {
  it('a helper runs in a directory of its own, never the shared temporary root, and close removes it', async () => {
    const secrets = createSecretProviders({ env: process.env, clock: systemClock });
    const cwd = await secrets.resolve({ command: REPORT }, { key: 'alpha', label: LABEL });
    try {
      assert.notEqual(canonical(cwd), canonical(tmpdir()), 'not the shared temporary root');
      assert.notEqual(canonical(cwd), canonical(process.cwd()), 'not the server working directory');
      assert.equal(canonical(dirname(cwd)), canonical(tmpdir()), 'a fresh directory under it');
      const stat = lstatSync(cwd);
      assert.ok(stat.isDirectory());
      if (!WIN) {
        assert.equal(stat.mode & 0o777, 0o700, 'only the owner can reach it');
        assert.equal(stat.uid, process.getuid());
      }
    } finally {
      await secrets.close();
    }
    assert.equal(existsSync(cwd), false, 'close removed the directory');
  });

  describe('re-checked before each spawn', () => {
    const UID = 1000;
    // An in-memory file system: each path maps to its stat fields, and mkdtemp hands out numbered paths.
    const fakeFs = () => {
      const entries = new Map();
      let made = 0;
      const calls = { mkdtemp: 0, rm: [] };
      const fs = {
        async lstat(path) {
          const entry = entries.get(path);
          if (entry === undefined) throw Object.assign(new Error('missing'), { code: 'ENOENT' });
          return { isDirectory: () => entry.dir, isSymbolicLink: () => entry.link, uid: entry.uid, mode: entry.mode };
        },
        async mkdtemp(prefix) {
          calls.mkdtemp += 1;
          made += 1;
          const path = `${prefix}${made}`;
          entries.set(path, { dir: true, link: false, uid: UID, mode: 0o40700 });
          return path;
        },
        async rm(path) {
          calls.rm.push(path);
          entries.delete(path);
        },
      };
      return { fs, entries, calls };
    };
    const directory = (fs, platform = 'linux') => createHelperDirectory({ fs, platform, uid: UID, root: '/tmp' });

    it('keeps an unchanged directory across spawns', async () => {
      const { fs, calls } = fakeFs();
      const dir = directory(fs);
      assert.equal(await dir.get(), await dir.get());
      assert.equal(calls.mkdtemp, 1);
    });

    it('a directory removed between spawns is recreated', async () => {
      const { fs, entries, calls } = fakeFs();
      const dir = directory(fs);
      const first = await dir.get();
      entries.delete(first);
      const second = await dir.get();
      assert.notEqual(second, first);
      assert.equal(calls.mkdtemp, 2);
    });

    for (const [label, swap] of [
      ['replaced by another owner', (entry) => ({ ...entry, uid: UID + 1 })],
      ['opened to the group', (entry) => ({ ...entry, mode: 0o40770 })],
      ['replaced by a link', (entry) => ({ ...entry, link: true })],
      ['replaced by a file', (entry) => ({ ...entry, dir: false })],
    ]) {
      it(`a directory ${label} between spawns is not used, a fresh one is, and close leaves the swapped one alone`, async () => {
        const { fs, entries, calls } = fakeFs();
        const dir = directory(fs);
        const first = await dir.get();
        entries.set(first, swap(entries.get(first)));
        const second = await dir.get();
        assert.notEqual(second, first);
        await dir.clear();
        assert.deepEqual(calls.rm, [second]);
      });
    }

    it('on Windows the owner and mode fields are not read, the type checks are', async () => {
      const { fs, entries, calls } = fakeFs();
      const dir = directory(fs, 'win32');
      const first = await dir.get();
      entries.set(first, { ...entries.get(first), uid: 0, mode: 0o40777 });
      assert.equal(await dir.get(), first);
      entries.set(first, { ...entries.get(first), link: true });
      assert.notEqual(await dir.get(), first);
      assert.equal(calls.mkdtemp, 2);
    });

    it('the providers ask for the directory before every spawn and clear it at close', async () => {
      let gets = 0;
      let cleared = 0;
      const helperDirectory = { get: async () => ((gets += 1), tmpdir()), clear: async () => void (cleared += 1) };
      const secrets = createSecretProviders({ env: process.env, clock: systemClock, helperDirectory });
      try {
        await secrets.resolve({ command: REPORT }, { key: 'alpha', label: LABEL });
        secrets.invalidate('alpha');
        await secrets.resolve({ command: REPORT }, { key: 'alpha', label: LABEL });
      } finally {
        await secrets.close();
      }
      assert.equal(gets, 2);
      assert.equal(cleared, 1);
    });

    it('a fresh directory that is not private fails the spawn', async () => {
      const { fs } = fakeFs();
      const made = fs.mkdtemp;
      fs.mkdtemp = async (prefix) => {
        const path = await made(prefix);
        return path.replace(/\d+$/, (n) => `${n}-missing`);
      };
      await assert.rejects(directory(fs).get(), /not private to this user/);
    });
  });

  it('two references share the one directory', async () => {
    const secrets = createSecretProviders({ env: process.env, clock: systemClock });
    try {
      const first = await secrets.resolve({ command: REPORT }, { key: 'alpha', label: LABEL });
      const second = await secrets.resolve({ command: REPORT, timeoutMs: 15_000 }, { key: 'beta', label: LABEL });
      assert.equal(second, first);
    } finally {
      await secrets.close();
    }
  });
});
