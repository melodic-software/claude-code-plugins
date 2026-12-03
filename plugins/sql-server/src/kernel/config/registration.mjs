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
 * @property {{ failureThreshold?: number, breakMs?: number, maxBreakMs?: number }} [breaker]
 * @property {{ auth: object, mode?: string, maxRows?: number }} [write] Present only when bound with --write.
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
  const { limits, readMode, read, connection, retry, breaker } = mergeDefaults(config.defaults, entry);
  if (write && entry.write === undefined) {
    throw new ConfigError(`--write needs a write principal: environments.${environment}.write.auth is not in the config`);
  }
  if (write && readMode === DEFAULT_READ_MODE && maySharePrincipal(entry.auth, entry.write.auth)) {
    throw new ConfigError(
      `environments.${environment}.write.auth names the read principal; the write principal must be a separate login${separateLoginNote(entry.auth, entry.write.auth)}`,
    );
  }
  const defaultDatabase = entry.defaultDatabase ?? (isPattern(entry.databases[0]) ? undefined : entry.databases[0]);
  return Object.freeze({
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
    ...(write ? { write: Object.freeze({ auth: entry.write.auth, mode: entry.write.mode, maxRows: entry.write.maxRows }) } : {}),
  });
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
