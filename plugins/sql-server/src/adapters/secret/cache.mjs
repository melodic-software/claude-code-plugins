import { createHash, randomBytes } from 'node:crypto';
import nodeFs from 'node:fs/promises';
import path from 'node:path';

const RECORD_VERSION = 1;
const RENAME_RACE = new Set(['EPERM', 'EBUSY']);

/** @param {string} key */
const fileNameOf = (key) => createHash('sha256').update(key, 'utf8').digest('hex');

/** @param {unknown} record */
const isRecord = (record) =>
  typeof record === 'object' &&
  record !== null &&
  !Array.isArray(record) &&
  record.v === RECORD_VERSION &&
  typeof record.value === 'string' &&
  record.value !== '' &&
  Number.isFinite(record.writtenAt);

/**
 * @typedef {{ protectDirectory: (dir: string) => Promise<void>, protectFile: (file: string) => Promise<void>, verify: (target: string) => Promise<boolean> }} OwnerOnlyAcl
 * @typedef {{ hit: true, value: string } | { hit: false, reason: 'absent' | 'unreadable' | 'torn' | 'expired' | 'acl-refused' | 'mode-refused' | 'owner-refused' }} CacheRead
 */

/**
 * The last-known-good secret cache: one versioned JSON file per key, named by the key's SHA-256,
 * in a directory only the current user (and, on Windows, SYSTEM) can reach. Every read re-checks
 * that protection, and anything short of a well-formed, owner-only file is a miss. With
 * `maxAgeMs` set, an entry written longer ago than that is a miss too; unset, any age serves.
 *
 * @param {{ dir: string, platform?: string, acl?: OwnerOnlyAcl, fs?: typeof nodeFs, maxAgeMs?: number, now?: () => number, uid?: number }} options
 *   uid: the POSIX user the directory and files must belong to; this process's by default.
 */
export function createSecretCache({ dir, platform = process.platform, acl, fs = nodeFs, maxAgeMs, now = Date.now, uid = process.getuid?.() } = /** @type {any} */ ({})) {
  if (typeof dir !== 'string' || !path.isAbsolute(dir)) throw new TypeError('createSecretCache needs dir, an absolute directory');
  if (maxAgeMs !== undefined && !(typeof maxAgeMs === 'number' && maxAgeMs > 0)) throw new TypeError('createSecretCache needs maxAgeMs, when set, to be a positive number');
  const windows = platform === 'win32';
  if (windows && (typeof acl?.protectDirectory !== 'function' || typeof acl.protectFile !== 'function' || typeof acl.verify !== 'function')) {
    throw new TypeError('createSecretCache needs acl on Windows');
  }

  /** @type {Promise<void> | undefined} */
  let directoryReady;
  let directoryVerified = false;

  function ensureDirectory() {
    directoryReady ??= (async () => {
      await fs.mkdir(dir, { recursive: true, mode: 0o700 });
      if (windows) return /** @type {OwnerOnlyAcl} */ (acl).protectDirectory(dir);
      // mkdir leaves an existing directory's mode as it was.
      const stat = await fs.lstat(dir);
      if (!stat.isDirectory() || stat.uid !== uid) throw new Error('the cache directory is owned by another user, or is not a directory');
      if ((stat.mode & 0o077) !== 0) await fs.chmod(dir, 0o700);
    })().catch((error) => {
      directoryReady = undefined;
      throw error;
    });
    return directoryReady;
  }

  /** @returns {Promise<CacheRead['reason'] | undefined>} why the entry is refused, if it is */
  async function protectionRefusal(target) {
    if (windows) {
      const verifier = /** @type {OwnerOnlyAcl} */ (acl);
      if (!directoryVerified) {
        if (!(await verifier.verify(dir))) return 'acl-refused';
        directoryVerified = true;
      }
      return (await verifier.verify(target)) ? undefined : 'acl-refused';
    }
    for (const stat of [await fs.stat(dir), await fs.lstat(target)]) {
      if ((stat.mode & 0o077) !== 0) return 'mode-refused';
      if (stat.uid !== uid) return 'owner-refused';
    }
    return undefined;
  }

  return {
    /**
     * @param {string} key
     * @returns {Promise<CacheRead>}
     */
    async read(key) {
      const target = path.join(dir, fileNameOf(key));
      try {
        const stat = await fs.lstat(target);
        if (!stat.isFile()) return { hit: false, reason: 'unreadable' };
      } catch (error) {
        return { hit: false, reason: error?.code === 'ENOENT' ? 'absent' : 'unreadable' };
      }
      let text;
      try {
        const refusal = await protectionRefusal(target);
        if (refusal !== undefined) return { hit: false, reason: refusal };
        text = await fs.readFile(target, 'utf8');
      } catch {
        return { hit: false, reason: 'unreadable' };
      }
      let record;
      try {
        record = JSON.parse(text);
      } catch {
        return { hit: false, reason: 'torn' };
      }
      if (!isRecord(record)) return { hit: false, reason: 'torn' };
      if (maxAgeMs !== undefined && now() - record.writtenAt > maxAgeMs) return { hit: false, reason: 'expired' };
      return { hit: true, value: record.value };
    },

    /**
     * Deletes the key's entry, as after the server refused its value; an absent one is no error.
     *
     * @param {string} key
     */
    async remove(key) {
      await fs.rm(path.join(dir, fileNameOf(key)), { force: true });
    },

    /**
     * Writes a temp file beside the target, protects it, then renames it over the target. A writer
     * that loses a rename race to another writer leaves the other writer's file in place.
     *
     * @param {string} key
     * @param {string} value
     */
    async write(key, value) {
      await ensureDirectory();
      const name = fileNameOf(key);
      const target = path.join(dir, name);
      const temp = path.join(dir, `${name}.${randomBytes(8).toString('hex')}.tmp`);
      let renaming = false;
      try {
        await fs.writeFile(temp, JSON.stringify({ v: RECORD_VERSION, value, writtenAt: now() }), { flag: 'wx', mode: 0o600 });
        if (windows) await /** @type {OwnerOnlyAcl} */ (acl).protectFile(temp);
        renaming = true;
        await fs.rename(temp, target);
      } catch (error) {
        await fs.rm(temp, { force: true }).catch(() => {});
        if (renaming && windows && RENAME_RACE.has(error?.code)) return;
        throw error;
      }
    },
  };
}
