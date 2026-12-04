import { randomBytes } from 'node:crypto';
import { existsSync, readFileSync, realpathSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { basename, dirname, isAbsolute, join, relative, resolve, sep } from 'node:path';
import { parseConfigBytes } from '../../../src/adapters/config/file.mjs';
import { approvalOptOutProblems } from '../../../src/kernel/config/registration.mjs';
import { ConfigError } from '../../../src/kernel/config/model.mjs';
import { classifyConfigDiff } from '../../../src/kernel/policy/config-diff.mjs';
import { fileFingerprint } from '../../../src/kernel/session/config-fingerprint.mjs';
import { serverLaunchPath } from './install.mjs';
import { registrationArgv } from './launch-command.mjs';

/** The one retained copy of the config a direct write replaces (D13). */
export const previousConfigPath = (configPath) => `${configPath}.previous`;

/**
 * The config text parsed by the server's own parser: literal-secret scan, schema and cross-key
 * rules. Throws the parser's ConfigError, which names a path and rule, never a value.
 *
 * @param {string | Uint8Array} text
 * @param {string} source
 */
export const parseText = (text, source) => parseConfigBytes(typeof text === 'string' ? Buffer.from(text, 'utf8') : text, source);

/** The config as JSON text the way setup writes it. */
export const configText = (config) => `${JSON.stringify(config, null, 2)}\n`;

/**
 * The next config after an environment action, as plain JSON (not the frozen parsed model).
 *
 * @param {object} current The current config as plain JSON.
 * @param {{ action: 'add-environment' | 'edit-environment' | 'remove-environment', environment: string, entry?: object }} change
 */
export function nextConfig(current, { action, environment, entry }) {
  const environments = { ...(current.environments ?? {}) };
  const present = Object.hasOwn(environments, environment);
  if (action === 'add-environment' && present) throw new ConfigError(`environment ${environment} is already in the config; use edit-environment`);
  if (action !== 'add-environment' && !present) throw new ConfigError(`environment ${environment} is not in the config`);
  if (action === 'remove-environment') delete environments[environment];
  else environments[environment] = entry;
  return { ...current, environments };
}

/** Each change in a diff as one line: direction, JSON pointer, kind and rule; never a value. */
export function diffLines(previous, next) {
  const { narrowing, widening } = classifyConfigDiff(previous, next);
  return [
    ...widening.map(({ pointer, kind, rule }) => `widening ${pointer || '/'} ${kind} (${rule})`),
    ...narrowing.map(({ pointer, kind, rule }) => `narrowing ${pointer || '/'} ${kind} (${rule})`),
  ];
}

/** Whether any key of the change widens, which apply_config refuses. */
export const widens = (previous, next) => classifyConfigDiff(previous, next).widening.length > 0;

/** What setup prints in place of apply_config arguments for a widening change. */
export const handEditLine = (configPath) => `This change widens the config, so apply_config refuses it; edit ${configPath} by hand, then restart the server (an /mcp reconnect).`;

/**
 * The apply_config arguments for a running registration: the new text and the fingerprint of the
 * file as it is now, so the server refuses the write if the file changed since (B12).
 *
 * @param {string} configPath
 * @param {string} text
 */
export const applyRequest = (configPath, text) => ({ configText: text, expectedFingerprint: fileFingerprint(readFileSync(configPath)) });

const isInside = (child, dir) => {
  const rel = relative(dir, child);
  return rel === '' || (rel !== '..' && !rel.startsWith(`..${sep}`) && !isAbsolute(rel));
};

/**
 * Writes the config directly (D13), only after the parser accepts the text: the replaced text is
 * kept as `<config>.previous`, each file goes in by temporary file and rename in its own directory
 * with mode 0600, and a config whose directory resolves inside the project directory is refused.
 *
 * @param {{ configPath: string, text: string, projectDir: string }} input
 * @returns {{ ok: true, kept?: string } | { ok: false, reason: string }}
 */
export function writeConfig({ configPath, text, projectDir }) {
  try {
    parseText(text, `the new text for ${configPath}`);
  } catch (error) {
    if (error instanceof ConfigError) return { ok: false, reason: error.message };
    throw error;
  }
  const file = resolve(configPath);
  let directory;
  try {
    directory = realpathSync.native(dirname(file));
    if (isInside(directory, realpathSync.native(projectDir))) {
      return { ok: false, reason: `${configPath} is inside the project directory, which the agent can write; keep the config outside it` };
    }
  } catch (error) {
    return { ok: false, reason: `cannot resolve ${dirname(file)} or the project directory: ${error.code ?? error.message}` };
  }
  const target = join(directory, basename(file));
  const place = (path, bytes) => {
    const temp = join(directory, `.${basename(path)}.${randomBytes(6).toString('hex')}.tmp`);
    writeFileSync(temp, bytes, { flag: 'wx', mode: 0o600 });
    try {
      renameSync(temp, path);
    } catch (error) {
      rmSync(temp, { force: true });
      throw error;
    }
  };
  const kept = existsSync(target) ? previousConfigPath(target) : undefined;
  if (kept !== undefined) place(kept, readFileSync(target));
  place(target, text);
  return { ok: true, ...(kept === undefined ? {} : { kept }) };
}

const refsOf = (auth) => (auth?.type === 'sql-login' ? [auth.user, auth.password] : []);

/** The variables the server reads for these environments' read and write principals, in first-seen order (Gap 19). */
export function forwardedNames(config, environments) {
  const names = [];
  for (const name of environments) {
    const entry = config.environments[name];
    if (entry === undefined) continue;
    for (const ref of [...refsOf(entry.auth), ...refsOf(entry.write?.auth)]) {
      for (const variable of Array.isArray(ref?.command) ? ref.allowedEnv ?? [] : [ref?.env]) {
        if (typeof variable === 'string' && !names.includes(variable)) names.push(variable);
      }
    }
  }
  return names;
}

/** Whether an environment takes writes or scripts, so the registration needs --write. */
const takesWrites = (entry) => (entry.write !== undefined && entry.write.mode !== 'off') || (entry.scripts?.mode !== undefined && entry.scripts.mode !== 'off');

/**
 * The registration for a config: every environment by default, --write when any takes writes or
 * scripts, --no-approval only when asked for and valid by the server's own rule.
 *
 * @param {{ config: object, configPath: string, dataDir: string, name?: string, environments?: string[], approvalOptOut?: boolean, nodePath?: string }} input
 * @returns {{ ok: true, argv: string[], environments: string[], write: boolean, approvalOptOut: boolean, envNames: string[], notes: string[] }
 *   | { ok: false, reason: string }}
 */
export function registrationPlan({ config, configPath, dataDir, name = 'sql-server', environments, approvalOptOut = false, nodePath = process.execPath }) {
  const allowed = environments?.length ? environments : Object.keys(config.environments);
  const missing = allowed.find((environment) => !Object.hasOwn(config.environments, environment));
  if (missing !== undefined) return { ok: false, reason: `environment ${missing} is not in the config` };
  const write = allowed.some((environment) => takesWrites(config.environments[environment]));
  const notes = [];
  let optOut = false;
  if (approvalOptOut) {
    const problems = approvalOptOutProblems(config, allowed, { write });
    if (problems.length === 0) optOut = true;
    else notes.push(...problems.map((problem) => `--no-approval left out: ${problem}`));
  }
  const envNames = forwardedNames(config, allowed);
  const built = registrationArgv({ name, envNames, nodePath, launchPath: serverLaunchPath(dataDir), configPath: resolve(configPath), dataDir, environments: allowed, write, approvalOptOut: optOut });
  if (!built.ok) return built;
  return { ok: true, argv: built.argv, environments: allowed, write, approvalOptOut: optOut, envNames, notes };
}

/**
 * The path as the file system resolves it, so a symlink, junction or 8.3 alias of a file matches the
 * file: its real path when it exists, else its directory's real path plus its name, else the path.
 */
const canonical = (path) => {
  const file = resolve(path);
  try {
    return realpathSync.native(file);
  } catch {}
  try {
    return join(realpathSync.native(dirname(file)), basename(file));
  } catch {}
  return file;
};

const configArgsOf = (args) =>
  args
    .flatMap((arg, i) => (arg === '--config' ? [args[i + 1]] : typeof arg === 'string' && arg.startsWith('--config=') ? [arg.slice('--config='.length)] : []))
    .filter((path) => typeof path === 'string' && path !== '');

/**
 * Whether a stored registration names this config: any `--config <path>` or `--config=<path>` in
 * its arguments is the same file, compared by real path (Gap 3), or is relative, which the server
 * resolves against a working directory setup cannot know. Any rather than the first, since the
 * server keeps the last of a repeated --config. A config a registration names changes only
 * through apply_config (B12).
 *
 * @param {{ args?: string[] } | undefined} entry
 * @param {string} configPath
 */
export function namesConfig(entry, configPath, platform = process.platform) {
  const norm = (path) => canonical(path).replaceAll('\\', '/');
  const same = (path) => (platform === 'win32' ? norm(path).toLowerCase() === norm(configPath).toLowerCase() : norm(path) === norm(configPath));
  return configArgsOf(Array.isArray(entry?.args) ? entry.args : []).some((path) => !isAbsolute(path) || same(path));
}
