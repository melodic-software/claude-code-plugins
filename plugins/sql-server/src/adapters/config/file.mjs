import { randomBytes } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, realpathSync, renameSync, rmSync, statSync, watch as watchDirectory, writeFileSync } from 'node:fs';
import { basename, dirname, isAbsolute, join, relative, resolve, sep } from 'node:path';
import { ConfigError, createConfigParser, parseConfigText } from '../../kernel/config/model.mjs';

const parseConfig = createConfigParser(
  JSON.parse(readFileSync(new URL('../../../schemas/config.v1.schema.json', import.meta.url), 'utf8')),
);

/** How long the watcher waits after the last event before it reports a change, and how often the poll fallback stats the file. */
const WATCH_DEBOUNCE_MS = 100;
const WATCH_POLL_MS = 2_000;

function isInside(child, dir) {
  const rel = relative(dir, child);
  return rel === '' || (rel !== '..' && !rel.startsWith(`..${sep}`) && !isAbsolute(rel));
}

function realpath(path, failure) {
  try {
    return realpathSync.native(path);
  } catch (error) {
    throw new ConfigError(`${failure}: ${error.code ?? error.message}`);
  }
}

/** The config's real path, refused when it resolves inside the project directory the agent can write. */
function resolveConfig(configPath, projectDir) {
  if (typeof configPath !== 'string' || configPath === '') throw new ConfigError('--config <path> is required');
  const file = realpath(configPath, `cannot read --config ${configPath}`);
  const project = realpath(projectDir, `cannot resolve the project directory ${projectDir}`);
  if (isInside(file, project)) {
    throw new ConfigError(`--config ${configPath} is inside the project directory, which the agent can write; keep the config outside it`);
  }
  return file;
}

/**
 * Config bytes to a parsed config: text decoding, the literal-secret scan, the schema and the
 * cross-key rules, each failure a ConfigError that quotes no value.
 *
 * @param {Uint8Array} bytes
 * @param {string} source How a message names the text.
 */
export const parseConfigBytes = (bytes, source) => parseConfig(parseConfigText(Buffer.from(bytes).toString('utf8'), source));

/**
 * The project directory the config may not lie inside, the same for the server and setup:
 * CLAUDE_PROJECT_DIR when set, else the working directory.
 *
 * @param {Record<string, string | undefined>} [env]
 * @param {string} [cwd]
 */
export const projectDirOf = (env = process.env, cwd = process.cwd()) => env.CLAUDE_PROJECT_DIR || cwd;

const realOrUndefined = (path) => {
  try {
    return realpathSync.native(path);
  } catch {
    return undefined;
  }
};

/**
 * An allowedProjectRoots entry as a config in force compares it, read once per config: its real
 * path through links, junctions and short names, or, when it does not resolve, its normalized
 * text (real: false), so a directory created there later holds what lies under that text.
 * Undefined when it is relative.
 *
 * @param {string} root
 * @returns {{ path: string, real: boolean } | undefined}
 */
export function resolveProjectRoot(root) {
  if (!isAbsolute(root)) return undefined;
  const real = realOrUndefined(root);
  return real === undefined ? { path: resolve(root), real: false } : { path: real, real: true };
}

/**
 * Whether the project directory, resolved through its links on this call, lies inside one of the
 * root paths resolveProjectRoot returned, without regard to case on Windows. A project directory
 * that does not resolve is outside every root.
 *
 * @param {string} projectDir
 * @param {readonly string[]} roots
 * @returns {{ allowed: boolean, projectDir: string }} projectDir: the resolved path, or the given one when it does not resolve.
 */
export function projectInsideRoots(projectDir, roots) {
  const project = realOrUndefined(projectDir);
  if (project === undefined) return { allowed: false, projectDir };
  return { allowed: roots.some((root) => isInside(project, root)), projectDir: project };
}

export function loadConfig(configPath, { projectDir = projectDirOf() } = {}) {
  const file = resolveConfig(configPath, projectDir);
  let text;
  try {
    text = readFileSync(file, 'utf8');
  } catch (error) {
    throw new ConfigError(`cannot read --config ${configPath}: ${error.code ?? error.message}`);
  }
  return parseConfig(parseConfigText(text, `--config ${configPath}`));
}

/**
 * The config file as a ConfigSource. Every read re-resolves the real path and repeats the
 * outside-the-project check. The watcher watches the file's directory (an atomic-rename save
 * replaces the file's inode) with a debounce, and a poll compares the file's markers for paths
 * where directory events do not arrive; both only call onChange, so a missed event costs nothing
 * beyond the stat each call makes. replace writes a temporary file beside the real file, then
 * renames it over, keeping the file's mode.
 *
 * @param {string} configPath The --config value.
 * @param {{ projectDir?: string }} [options]
 * @returns {import('../../kernel/ports/ports.mjs').ConfigSource}
 */
export function createFileConfigSource(configPath, { projectDir = projectDirOf() } = {}) {
  const markers = (path) => {
    const stat = statSync(path);
    return { mtimeMs: stat.mtimeMs, ctimeMs: stat.ctimeMs, size: stat.size };
  };
  return {
    path: configPath,
    read() {
      const file = resolveConfig(configPath, projectDir);
      try {
        return readFileSync(file);
      } catch (error) {
        throw new ConfigError(`cannot read --config ${configPath}: ${error.code ?? error.message}`);
      }
    },
    stat: () => markers(configPath),
    watch(onChange) {
      let debounce;
      let last;
      const changed = () => {
        clearTimeout(debounce);
        debounce = setTimeout(onChange, WATCH_DEBOUNCE_MS);
        debounce.unref?.();
      };
      let watcher;
      try {
        const file = realpathSync.native(configPath);
        const names = new Set([basename(file), basename(configPath)]);
        const dir = dirname(file);
        watcher = watchDirectory(dir, { persistent: false }, (_event, name) => {
          // On Windows a deleted watched directory fires events nonstop without an error event; the poll covers it from here.
          if (!existsSync(dir)) {
            watcher.close();
            changed();
            return;
          }
          if (name === null || names.has(String(name))) changed();
        });
        watcher.on('error', () => watcher?.close());
      } catch {
        watcher = undefined;
      }
      const poll = setInterval(() => {
        let now;
        try {
          now = JSON.stringify(markers(configPath));
        } catch {
          now = 'missing';
        }
        if (last !== undefined && now !== last) changed();
        last = now;
      }, WATCH_POLL_MS);
      poll.unref?.();
      return () => {
        clearTimeout(debounce);
        clearInterval(poll);
        watcher?.close();
      };
    },
    replace(bytes) {
      const file = resolveConfig(configPath, projectDir);
      const temp = join(dirname(file), `.${basename(file)}.${randomBytes(6).toString('hex')}.tmp`);
      writeFileSync(temp, bytes, { flag: 'wx', mode: statSync(file).mode & 0o777 });
      try {
        renameSync(temp, file);
      } catch (error) {
        rmSync(temp, { force: true });
        throw error;
      }
    },
  };
}

/** The file another process reads to learn the running server's held widening and closed environments (G3). */
export const RELOAD_STATE_FILE = 'reload-state.json';

/**
 * Writes the held-widening and closed-environment state under dir by temporary file and rename,
 * owner-only on POSIX, or removes it when state is undefined. It names config pointers, environment
 * names and fingerprints, never a value.
 *
 * @param {string} dir An absolute data directory.
 * @param {{ fingerprint?: string, pending: string[], narrowingHeld?: string[], closed?: string[], since: string } | undefined} state
 */
export function writeReloadState(dir, state) {
  const file = join(dir, RELOAD_STATE_FILE);
  if (state === undefined) {
    rmSync(file, { force: true });
    return;
  }
  mkdirSync(dir, { recursive: true, mode: 0o700 });
  const temp = `${file}.${randomBytes(6).toString('hex')}.tmp`;
  writeFileSync(temp, `${JSON.stringify(state)}\n`, { flag: 'wx', mode: 0o600 });
  renameSync(temp, file);
}
