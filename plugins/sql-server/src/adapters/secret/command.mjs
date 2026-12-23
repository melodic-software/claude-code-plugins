import { execFile as nodeExecFile, spawn as nodeSpawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import path from 'node:path';

/** @param {string} value a path that is absolute and names its own drive or share */
const isFullWindowsPath = (value) => path.win32.isAbsolute(value) && !/^[\\/](?![\\/])/.test(value);

const sha256 = (text) => createHash('sha256').update(text, 'utf8').digest('hex');

/** The exit code a helper uses for a temporary failure (EX_TEMPFAIL in sysexits). */
export const SOFT_EXIT_CODE = 75;

const SOFT = new Set(['secret-command-timeout', 'secret-command-soft-exit']);

/** Every code a SecretCommandError can carry. */
export const SECRET_COMMAND_CODES = Object.freeze([
  'secret-command-invalid',
  'secret-command-relative',
  'secret-command-batch',
  'secret-command-spawn-failed',
  'secret-command-timeout',
  'secret-command-timeout-unclean',
  'secret-command-soft-exit',
  'secret-command-exit',
  'secret-command-signal',
  'secret-command-output-too-large',
  'secret-command-output-empty',
  'secret-command-output-lines',
  'secret-command-abandoned',
  'secret-command-closed',
]);

const HINTS = {
  'secret-command-batch': 'point the command at an executable, or at a script run by an absolute node or pwsh path',
  'secret-command-relative': 'make the first command element an absolute path',
};

const BASE_ENV_NAMES = [
  'PATH',
  'PATHEXT',
  'SystemRoot',
  'SystemDrive',
  'windir',
  'TEMP',
  'TMP',
  'USERPROFILE',
  'APPDATA',
  'LOCALAPPDATA',
  'HOMEDRIVE',
  'HOMEPATH',
  'USERNAME',
  'HOME',
  'USER',
  'LOGNAME',
  'TMPDIR',
  'LANG',
];

/**
 * A secret command failure. The message and every property name the reference, the code, the
 * exit code or signal and the timeout flag only: never an argv element or any helper output.
 */
export class SecretCommandError extends Error {
  /**
   * @param {string} code one of SECRET_COMMAND_CODES
   * @param {{ label?: string, exitCode?: number | null, signal?: string | null, timedOut?: boolean }} [details]
   */
  constructor(code, { label, exitCode = null, signal = null, timedOut = false } = {}) {
    const reference = typeof label === 'string' && label !== '' ? label : 'an unnamed reference';
    const facts = `exit code ${exitCode ?? 'none'}, signal ${signal ?? 'none'}, timed out ${timedOut ? 'yes' : 'no'}`;
    const hint = HINTS[code] === undefined ? '' : `; ${HINTS[code]}`;
    super(`the secret command for ${reference} failed: ${code} (${facts})${hint}`);
    this.name = 'SecretCommandError';
    this.code = code;
    this.soft = SOFT.has(code);
    this.exitCode = exitCode;
    this.signal = signal;
    this.timedOut = timedOut;
    this.label = reference;
  }
}

const required = (value, name, valid) => {
  if (!valid(value)) throw new TypeError(`createCommandSecretProvider needs ${name}`);
  return value;
};

/**
 * A batch target, or any NTFS stream suffix (a `:` past the drive or UNC root), since
 * `x.cmd::$DATA` runs the batch file it names.
 *
 * @param {string} target
 */
const isBatch = (target) => target.slice(path.win32.parse(target).root.length).includes(':') || /\.(bat|cmd)$/i.test(target.replace(/[. ]+$/, ''));

/**
 * @param {unknown} command
 * @param {string} platform
 * @returns {string | undefined} the refusal code, if any
 */
function argvRefusal(command, platform) {
  if (!Array.isArray(command) || command.length === 0) return 'secret-command-invalid';
  if (!command.every((element) => typeof element === 'string' && element !== '')) return 'secret-command-invalid';
  const [target] = command;
  if (platform === 'win32') {
    if (!isFullWindowsPath(target)) return 'secret-command-relative';
    if (isBatch(target)) return 'secret-command-batch';
    return undefined;
  }
  return path.posix.isAbsolute(target) ? undefined : 'secret-command-relative';
}

/** @param {string} platform */
const nameFold = (platform) => (platform === 'win32' ? (name) => name.toUpperCase() : (name) => name);

/**
 * @param {Record<string, string | undefined>} env
 * @param {string[]} allowedEnv
 * @param {string} platform
 */
function childEnvironment(env, allowedEnv, platform) {
  const fold = nameFold(platform);
  const allowed = new Set([...BASE_ENV_NAMES, ...allowedEnv].map(fold));
  /** @type {Record<string, string>} */
  const childEnv = {};
  for (const [name, value] of Object.entries(env)) {
    if (typeof value === 'string' && allowed.has(fold(name))) childEnv[name] = value;
  }
  return childEnv;
}

/**
 * What a reference's listed names contribute to its last-known-good key: the names, sorted, and a
 * SHA-256 of the values a helper receives for them (read as the helper's environment is built;
 * unset as null), so a helper whose input changed misses the entry an earlier input wrote. The
 * values themselves never join the key.
 *
 * @param {Record<string, string | undefined>} env
 * @param {string[]} allowedEnv
 * @param {string} platform
 * @returns {[string[], string]}
 */
export function allowedEnvTag(env, allowedEnv, platform) {
  const childEnv = childEnvironment(env, allowedEnv, platform);
  const fold = nameFold(platform);
  const names = [...allowedEnv].sort();
  const values = names.map((name) => Object.entries(childEnv).find(([key]) => fold(key) === fold(name))?.[1] ?? null);
  return [names, sha256(JSON.stringify(values))];
}

/**
 * @param {Record<string, string | undefined>} env
 * @returns {string | undefined}
 */
function taskkillPath(env) {
  const name = Object.keys(env).find((key) => key.toUpperCase() === 'SYSTEMROOT');
  const root = name === undefined ? undefined : env[name];
  return typeof root === 'string' && isFullWindowsPath(root) ? path.win32.join(root, 'System32', 'taskkill.exe') : undefined;
}

/**
 * A command reference by program shape only; runs nothing and needs no provider.
 *
 * @param {{ command?: unknown, cacheLastKnownGood?: boolean }} ref
 */
export function describeCommandRef(ref) {
  const command = Array.isArray(ref?.command) ? ref.command : [];
  return { kind: 'command', argumentCount: Math.max(command.length - 1, 0), cacheLastKnownGood: Boolean(ref?.cacheLastKnownGood) };
}

const defaultKill = (pid, signal) => process.kill(pid, signal);
const noop = () => {};

/**
 * The `command` secret provider: runs a configured helper with no shell, a minimal environment, its
 * own timeout that ends the whole process tree and a stdout cap, under the exit-code contract.
 * One fetch per key is in flight at a time, and a settled value is kept for the process.
 *
 * Residual risk on both systems: a descendant that leaves the tree escapes the kill. On POSIX one
 * that calls setsid or setpgid leaves the process group; on Windows one that breaks away from the
 * job or is orphaned before taskkill walks the tree is not found. When the kill cannot reach the
 * tree at all, the streams are destroyed and a timeout ends as the hard
 * `secret-command-timeout-unclean`, which the cache never serves.
 *
 * @param {{
 *   spawn?: typeof nodeSpawn,
 *   execFile?: typeof nodeExecFile,
 *   kill?: (pid: number, signal: string) => void,
 *   platform?: string,
 *   env?: Record<string, string | undefined>,
 *   allowedEnv?: string[],
 *   cwd: string,
 *   timeoutMs: number,
 *   maxStdoutBytes: number,
 *   clock: import('../../kernel/ports/ports.mjs').Clock,
 *   cache?: { read: (key: string) => Promise<{ hit: boolean, value?: string }>, write: (key: string, value: string) => Promise<void>, remove: (key: string) => Promise<void> },
 *   log?: (fields: object) => void,
 * }} options
 *   log: hears an entry the provider could not delete, by the SHA-256 of its key only.
 */
export function createCommandSecretProvider({
  spawn = nodeSpawn,
  execFile = nodeExecFile,
  kill = defaultKill,
  platform = process.platform,
  env = process.env,
  allowedEnv = [],
  cwd,
  timeoutMs,
  maxStdoutBytes,
  clock,
  cache,
  log = noop,
} = /** @type {any} */ ({})) {
  required(cwd, 'cwd, a working directory outside the project, or a function preparing one', (value) => (typeof value === 'string' && value !== '') || typeof value === 'function');
  required(timeoutMs, 'timeoutMs, a positive number', (value) => typeof value === 'number' && value > 0);
  required(maxStdoutBytes, 'maxStdoutBytes, a positive integer', (value) => Number.isSafeInteger(value) && value > 0);
  required(clock, 'clock, with setTimeout and clearTimeout', (value) => typeof value?.setTimeout === 'function' && typeof value?.clearTimeout === 'function');
  required(allowedEnv, 'allowedEnv, a list of names', (value) => Array.isArray(value) && value.every((name) => typeof name === 'string'));

  const childEnv = childEnvironment(env, allowedEnv, platform);
  /** @type {Map<string, string>} */
  const memo = new Map();
  /** @type {Map<string, { promise: Promise<string>, stop: () => void }>} */
  const inFlight = new Map();
  /** @type {Set<Promise<void>>} */
  const pendingWrites = new Set();
  /** @type {Map<string, string>} each key's last-known-good entry */
  const cacheKeys = new Map();
  /** @type {Set<string>} entries whose value the server refused, never served again by this process */
  const rejected = new Set();
  let closed = false;

  /**
   * Ends the child's whole tree. Resolves true only when the kill reached it: the POSIX group
   * signal was delivered, or taskkill /T succeeded before the child's 'exit'. After 'exit' a
   * Windows PID may name another process, so no taskkill runs and a descendant still holding
   * stdout makes the timeout unclean. A POSIX group id is not reused while a member lives.
   *
   * @param {() => boolean} exited
   * @returns {Promise<boolean>}
   */
  function treeKill(child, exited) {
    const pid = child?.pid;
    if (!Number.isSafeInteger(pid) || pid <= 0) return Promise.resolve(false);
    if (platform !== 'win32') {
      try {
        kill(-pid, 'SIGKILL');
        return Promise.resolve(true);
      } catch {
        return Promise.resolve(false);
      }
    }
    if (exited()) return Promise.resolve(false);
    const fallback = () => {
      try {
        child.kill();
      } catch {
        return false;
      }
      return false;
    };
    const taskkill = taskkillPath(env);
    if (taskkill === undefined) return Promise.resolve(fallback());
    return new Promise((resolve) => {
      try {
        execFile(taskkill, ['/pid', String(pid), '/T', '/F'], { windowsHide: true, timeout: timeoutMs }, (error) => {
          resolve(error ? fallback() : true);
        });
      } catch {
        resolve(fallback());
      }
    });
  }

  /**
   * Runs the helper once the working directory is ready: at once for a fixed directory, after
   * the preparing function settles otherwise. A directory that cannot be prepared fails as a spawn.
   *
   * @param {string[]} command
   * @param {string} label
   */
  function start(command, label) {
    if (typeof cwd === 'string') return run(command, label, cwd);
    let stopped = false;
    let attempt;
    const promise = Promise.resolve()
      .then(() => cwd())
      .then(
        (dir) => {
          if (stopped) throw new SecretCommandError('secret-command-closed', { label });
          attempt = run(command, label, dir);
          return attempt.promise;
        },
        () => {
          throw new SecretCommandError(stopped ? 'secret-command-closed' : 'secret-command-spawn-failed', { label });
        },
      );
    return {
      promise,
      stop: () => {
        stopped = true;
        attempt?.stop();
      },
    };
  }

  /**
   * @param {string[]} command
   * @param {string} label
   * @param {string} dir
   */
  function run(command, label, dir) {
    let stop = () => {};
    const promise = new Promise((resolve, reject) => {
      let settled = false;
      let ending = false;
      let exited = false;
      let timer;
      let child;
      const destroyStreams = () => {
        child?.stdout?.destroy?.();
        child?.stderr?.destroy?.();
      };
      const fail = (code, details = {}) => {
        if (settled) return;
        settled = true;
        clock.clearTimeout(timer);
        destroyStreams();
        reject(new SecretCommandError(code, { label, ...details }));
      };
      const endTree = (code, details) => {
        if (settled || ending) return;
        ending = true;
        clock.clearTimeout(timer);
        treeKill(child, () => exited).then((reached) => {
          const unclean = !reached && code === 'secret-command-timeout';
          fail(unclean ? 'secret-command-timeout-unclean' : code, details);
        });
      };
      stop = () => endTree('secret-command-closed');

      try {
        child = spawn(command[0], command.slice(1), {
          shell: false,
          windowsHide: true,
          stdio: ['ignore', 'pipe', 'ignore'],
          cwd: dir,
          env: childEnv,
          detached: platform !== 'win32',
        });
      } catch {
        fail('secret-command-spawn-failed');
        return;
      }
      timer = clock.setTimeout(() => endTree('secret-command-timeout', { timedOut: true }), timeoutMs);

      /** @type {Buffer[]} */
      const chunks = [];
      let bytes = 0;
      child.stdout?.on('data', (chunk) => {
        if (settled || ending) return;
        bytes += chunk.length;
        if (bytes > maxStdoutBytes) endTree('secret-command-output-too-large');
        else chunks.push(Buffer.from(chunk));
      });
      child.stdout?.on('error', () => {});
      child.stderr?.on('error', () => {});
      child.on('error', () => {
        if (!ending) fail('secret-command-spawn-failed');
      });
      child.on('exit', () => {
        exited = true;
      });
      child.on('close', (exitCode, signal) => {
        exited = true;
        if (settled || ending) return;
        if (signal) return fail('secret-command-signal', { signal });
        if (exitCode === SOFT_EXIT_CODE) return fail('secret-command-soft-exit', { exitCode });
        if (exitCode !== 0) return fail('secret-command-exit', { exitCode });
        const text = Buffer.concat(chunks).toString('utf8').replace(/\r?\n$/, '');
        if (text === '') return fail('secret-command-output-empty', { exitCode });
        if (/[\r\n]/.test(text)) return fail('secret-command-output-lines', { exitCode });
        settled = true;
        clock.clearTimeout(timer);
        resolve(text);
      });
    });
    return { promise, stop: () => stop() };
  }

  /** @param {Promise<unknown>} work kept until it settles, so close waits for it */
  function track(work) {
    const settled = work.catch(() => {}).finally(() => pendingWrites.delete(settled));
    pendingWrites.add(settled);
    return settled;
  }

  /**
   * A value the helper printed is kept for the process; one served from the cache is not, so the
   * next resolve runs the helper again and an age limit keeps applying.
   *
   * @param {{ command: string[], cacheLastKnownGood?: boolean }} ref
   * @param {string} key
   * @param {string} label
   * @param {string} cacheKey
   */
  function fetch(ref, key, label, cacheKey) {
    const attempt = start(ref.command, label);
    const useCache = Boolean(ref.cacheLastKnownGood) && cache !== undefined;
    if (useCache) cacheKeys.set(key, cacheKey);
    const promise = attempt.promise
      .then(
        (value) => {
          if (useCache) {
            rejected.delete(cacheKey);
            track(Promise.resolve().then(() => cache.write(cacheKey, value)));
          }
          if (!closed) memo.set(key, value);
          return value;
        },
        async (error) => {
          if (!useCache || !error.soft || closed || rejected.has(cacheKey)) throw error;
          const cached = await Promise.resolve()
            .then(() => cache.read(cacheKey))
            .catch(() => ({ hit: false }));
          if (closed || rejected.has(cacheKey)) throw error;
          if (cached?.hit && typeof cached.value === 'string') return cached.value;
          throw error;
        },
      )
      .finally(() => inFlight.delete(key));
    promise.catch(() => {});
    const entry = { promise, stop: attempt.stop };
    inFlight.set(key, entry);
    return entry;
  }

  /**
   * @param {Promise<string>} promise
   * @param {AbortSignal | undefined} signal
   * @param {string} label
   */
  function waitFor(promise, signal, label) {
    if (signal === undefined) return promise;
    return new Promise((resolve, reject) => {
      const abandon = () => reject(new SecretCommandError('secret-command-abandoned', { label }));
      signal.addEventListener('abort', abandon, { once: true });
      promise.then(
        (value) => {
          signal.removeEventListener('abort', abandon);
          resolve(value);
        },
        (error) => {
          signal.removeEventListener('abort', abandon);
          reject(error);
        },
      );
    });
  }

  return {
    /**
     * @param {{ command: string[], cacheLastKnownGood?: boolean }} ref
     * @param {{ key: string, label: string, signal?: AbortSignal, cacheKey?: string }} options
     *   key: the memo and single-flight key. cacheKey: names the last-known-good entry; key when unset.
     */
    async resolve(ref, { key, label, signal, cacheKey = key } = /** @type {any} */ ({})) {
      if (closed) throw new SecretCommandError('secret-command-closed', { label });
      const refusal = argvRefusal(ref?.command, platform);
      if (refusal !== undefined) throw new SecretCommandError(refusal, { label });
      if (typeof key !== 'string' || key === '') throw new TypeError('resolve needs a key');
      if (signal?.aborted) throw new SecretCommandError('secret-command-abandoned', { label });
      if (memo.has(key)) return /** @type {string} */ (memo.get(key));
      const entry = inFlight.get(key) ?? fetch(ref, key, label, cacheKey);
      return waitFor(entry.promise, signal, label);
    },

    describe: describeCommandRef,

    /**
     * After a refused sign-in: drops a settled value so the next resolve fetches again (a no-op
     * while that key is in flight). This process serves the key's last-known-good entry no more
     * until a fresh value replaces it, and the entry is deleted once the writes already started
     * settle, so a later process does not serve it either.
     */
    invalidate(key) {
      if (!inFlight.has(key)) memo.delete(key);
      const entryKey = cacheKeys.get(key);
      if (entryKey === undefined) return;
      rejected.add(entryKey);
      const earlier = [...pendingWrites];
      track(
        Promise.allSettled(earlier)
          .then(() => cache.remove(entryKey))
          .catch(() => log({ event: 'last-known-good-not-deleted', reason: 'cache entry not deleted', entry: sha256(entryKey) })),
      );
    },

    /** Ends every in-flight process tree, forgets every value and waits for pending cache writes. */
    async close() {
      closed = true;
      for (const entry of inFlight.values()) entry.stop();
      memo.clear();
      await Promise.allSettled([...pendingWrites]);
    },
  };
}
