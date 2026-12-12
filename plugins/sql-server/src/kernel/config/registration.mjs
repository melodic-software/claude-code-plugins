import { writeMustNameDatabase } from '../policy/engine.mjs';
import { compileAllowList, isPattern } from '../policy/patterns.mjs';
import { DEFAULT_READ_MODE, maySharePrincipal, mergeDefaults, separateLoginNote } from './merge.mjs';
import { ConfigError } from './model.mjs';

/**
 * @typedef {object} BoundEnvironment
 * @property {string} environment
 * @property {string} server
 * @property {number} [port]
 * @property {readonly string[]} databases Names and patterns, as the config lists them.
 * @property {(name: string) => boolean} allows Whether a database name matches the list.
 * @property {string} [defaultDatabase] Where a call that names no database runs; absent when the list gives none.
 * @property {true} [defaultDatabaseRemoved] A reload removed the default database in force, so none applies until the next start.
 * @property {true} [writeNeedsDatabase] The list allowed more than one database at start, so a write names its database until the next start.
 * @property {object} auth The read principal.
 * @property {object} limits The config's limits after the defaults merge; the server's own defaults fill the rest.
 * @property {string} readMode
 * @property {{ validate: boolean, reader?: string }} read reader is present only when the config sets it.
 * @property {boolean} local
 * @property {object} [expect]
 * @property {{ encrypt?: string, trustServerCertificate?: boolean, hostNameInCertificate?: string, caFile?: string,
 *   connectTimeoutMs?: number, appName?: string, poolMax?: number, idleTimeoutMs?: number, maxLifetimeMs?: number }} connection
 *   What the config sets; the server's defaults fill the rest at use.
 * @property {{ maxRetries?: number, baseDelayMs?: number, maxDelayMs?: number }} [retry]
 * @property {{ enabled?: boolean, failureThreshold?: number, breakMs?: number, maxBreakMs?: number }} [breaker]
 * @property {{ auth: object, mode?: string, maxRows?: number, confirmAbove?: number, previewTokenLifetimeMs?: number,
 *   limits?: { requestTimeoutMs?: number, lockTimeoutMs?: number, wallClockMs?: number } }} [write]
 *   Present only when bound with --write.
 * @property {readonly string[]} [allowedProjectRoots] The roots a session's project directory must lie inside: the
 *   environment's own list, else the top-level one; absent when neither is set.
 * @property {readonly string[]} [acceptedClients] The client names a write is taken from; a heuristic.
 * @property {{ keepText: boolean, scripts?: { keepText: boolean } }} [audit] Present only when the environment sets its audit block
 *   or takes an audit default.
 * @property {{ mode?: string, maxBytes?: number, limits?: object }} [scripts] Present only when bound with --write and set.
 *   write, scripts, acceptedClients and audit hold the values after the defaults merge.
 */

/**
 * The server-wide caps of the config's top-level limits block; each is off when unset.
 *
 * @param {object} config A parsed config.
 * @returns {{ maxPools?: number, maxInFlightPerHost?: number }}
 */
export const processLimits = (config) => Object.freeze({ ...config.limits });

/** @returns {BoundEnvironment} */
export function bindRegistration(config, environment, { write = false } = {}) {
  if (!Object.hasOwn(config.environments, environment)) {
    throw new ConfigError(
      `--environment ${environment} is not in the config; it names: ${Object.keys(config.environments).join(', ')}`,
    );
  }
  const entry = config.environments[environment];
  const { limits, readMode, read, connection, retry, breaker, write: writeBlock, scripts, acceptedClients, audit } = mergeDefaults(config.defaults, entry);
  if (write && entry.write === undefined) {
    throw new ConfigError(`--write needs a write principal: environments.${environment}.write.auth is not in the config`);
  }
  if (write && readMode === DEFAULT_READ_MODE && maySharePrincipal(entry.auth, entry.write.auth)) {
    throw new ConfigError(
      `environments.${environment}.write.auth names the read principal; the write principal must be a separate login${separateLoginNote(entry.auth, entry.write.auth)}`,
    );
  }
  const defaultDatabase = entry.defaultDatabase ?? (isPattern(entry.databases[0]) ? undefined : entry.databases[0]);
  const roots = entry.allowedProjectRoots ?? config.allowedProjectRoots;
  return Object.freeze({
    ...(roots === undefined ? {} : { allowedProjectRoots: Object.freeze([...roots]) }),
    environment,
    server: entry.server,
    port: entry.port,
    databases: Object.freeze([...entry.databases]),
    allows: compileAllowList(entry.databases),
    ...(defaultDatabase === undefined ? {} : { defaultDatabase }),
    auth: entry.auth,
    limits: Object.freeze(limits),
    readMode,
    read: Object.freeze(read),
    local: entry.local === true,
    ...(entry.expect === undefined ? {} : { expect: Object.freeze({ ...entry.expect }) }),
    connection: Object.freeze(connection),
    ...(retry === undefined ? {} : { retry: Object.freeze(retry) }),
    ...(breaker === undefined ? {} : { breaker: Object.freeze(breaker) }),
    ...(acceptedClients === undefined ? {} : { acceptedClients: Object.freeze([...acceptedClients]) }),
    ...(audit === undefined
      ? {}
      : { audit: Object.freeze({ keepText: audit.keepText === true, ...(audit.scripts === undefined ? {} : { scripts: Object.freeze({ keepText: audit.scripts.keepText === true }) }) }) }),
    ...(write ? { write: Object.freeze(boundWrite(writeBlock)) } : {}),
    ...(write && scripts !== undefined ? { scripts: deepFrozen(scripts) } : {}),
  });
}

const deepFrozen = ({ limits, ...rest }) => Object.freeze({ ...rest, ...(limits === undefined ? {} : { limits: Object.freeze({ ...limits }) }) });

const boundWrite = ({ auth, mode, maxRows, confirmAbove, previewTokenLifetimeMs, limits }) => ({
  auth,
  mode,
  maxRows,
  ...(confirmAbove === undefined ? {} : { confirmAbove }),
  ...(previewTokenLifetimeMs === undefined ? {} : { previewTokenLifetimeMs }),
  ...(limits === undefined ? {} : { limits: Object.freeze({ ...limits }) }),
});

/**
 * Why a --no-approval opt-out is not valid for a launch, or an empty list when it is: the launch
 * opted in to writes, and every allowed environment a write can reach declares local true.
 *
 * @param {object | undefined} config The config in force at start; undefined when none is.
 * @param {readonly string[]} environments The --environment values.
 * @param {{ write?: boolean }} [options]
 * @returns {string[]}
 */
export function approvalOptOutProblems(config, environments, { write = false } = {}) {
  if (config === undefined) return ['no valid config is in force at start'];
  if (!write) return ['the registration was not started with --write'];
  return environments
    .filter((name) => Object.hasOwn(config.environments, name))
    .filter((name) => {
      const entry = config.environments[name];
      return entry.write !== undefined && entry.write.mode !== 'off' && entry.local !== true;
    })
    .map((name) => `environment ${name} takes writes and does not declare local true`);
}

/**
 * Binds each environment a registration's launch arguments name. Under --write an
 * environment with no write block binds for reads only, and its write calls refuse.
 *
 * @param {object} config A parsed config.
 * @param {readonly string[]} environments The --environment values, in launch order.
 * @param {{ write?: boolean }} [options]
 * @returns {ReadonlyMap<string, BoundEnvironment>}
 */
export function bindAllowList(config, environments, { write = false } = {}) {
  return new Map(
    environments.map((name) => {
      const entry = Object.hasOwn(config.environments, name) ? config.environments[name] : undefined;
      return [name, bindRegistration(config, name, { write: write && entry?.write !== undefined })];
    }),
  );
}

/** Whether an environment's write principal may sign in as its read principal under read-only-principal. */
function sharesReadPrincipal(config, entry) {
  return mergeDefaults(config.defaults, entry).readMode === DEFAULT_READ_MODE && maySharePrincipal(entry.auth, entry.write.auth);
}

/**
 * The separate-login rule a reloaded config must meet for the launch's --write environments: a
 * write principal that may be the read principal makes the whole file invalid, as it would at
 * start. Each message is a pointer and the rule, never a value.
 *
 * @returns {string[]}
 */
export function reloadProblems(config, environments, { write = false } = {}) {
  if (!write) return [];
  return environments
    .filter((name) => Object.hasOwn(config.environments, name) && config.environments[name].write !== undefined)
    .filter((name) => sharesReadPrincipal(config, config.environments[name]))
    .map((name) => `/environments/${name}/write/auth: names the read principal; under read-only-principal the write principal must be a separate login`);
}

/**
 * Where a call that names no database runs never moves before the next start: the default in
 * force stays while the new list allows it and is gone otherwise, and a write must name its
 * database while the binding in force required that. With no binding in force, there is no
 * default and a write names its database.
 *
 * @param {BoundEnvironment} bound
 * @param {BoundEnvironment | undefined} before
 * @returns {BoundEnvironment}
 */
function keepDatabaseTargets(bound, before) {
  const rest = { ...bound };
  delete rest.defaultDatabase;
  const kept = before?.defaultDatabase !== undefined && bound.allows(before.defaultDatabase) ? before.defaultDatabase : undefined;
  const removed = before?.defaultDatabaseRemoved === true || (before?.defaultDatabase !== undefined && kept === undefined);
  const named = before === undefined || writeMustNameDatabase(before);
  return Object.freeze({
    ...rest,
    ...(kept === undefined ? {} : { defaultDatabase: kept }),
    ...(removed ? { defaultDatabaseRemoved: true } : {}),
    ...(named && !writeMustNameDatabase(bound) ? { writeNeedsDatabase: true } : {}),
  });
}

/**
 * Binds a reloaded config against the launch allow-list. It never throws for a missing name: an
 * environment the config no longer names, or one closed until the next start, is left out, so its
 * calls refuse, and an environment whose write block is gone binds for reads only. Each keeps the
 * database targets of its binding in force (keepDatabaseTargets).
 *
 * @param {object} config A parsed config that passed reloadProblems.
 * @param {readonly string[]} environments The --environment values, in launch order.
 * @param {{ write?: boolean, previous?: ReadonlyMap<string, BoundEnvironment>, closed?: { has: (name: string) => boolean } }} [options]
 *   previous: the bindings in force; closed: the environments closed until the next start.
 * @returns {ReadonlyMap<string, BoundEnvironment>}
 */
export function bindReload(config, environments, { write = false, previous = new Map(), closed = new Set() } = {}) {
  return new Map(
    environments
      .filter((name) => Object.hasOwn(config.environments, name) && !closed.has(name))
      .map((name) => {
        const entry = config.environments[name];
        const bound = bindRegistration(config, name, { write: write && entry.write !== undefined && !sharesReadPrincipal(config, entry) });
        return [name, keepDatabaseTargets(bound, previous.get(name))];
      }),
  );
}
