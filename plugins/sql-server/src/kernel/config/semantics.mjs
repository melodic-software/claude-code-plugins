import { allowListItemReason, compileAllowList } from '../policy/patterns.mjs';
import { withDefaultLimits } from './defaults.mjs';
import { DEFAULT_READ_MODE, maySharePrincipal, mergeDefaults, separateLoginNote } from './merge.mjs';

/** The largest expectedRows the write tool accepts, so the largest write.maxRows that means anything. */
export const WRITE_MAX_ROWS_CEILING = 2_147_483_647;

const OCTET = '(25[0-5]|2[0-4]\\d|1\\d\\d|[1-9]?\\d)';
const LOOPBACK_HOST = new RegExp(`^(localhost|127(\\.${OCTET}){3}|::1)$`, 'iu');

/**
 * True when the server names this machine's loopback interface, read as written with no DNS
 * lookup: localhost, 127.0.0.0/8 or ::1. An instance name after a backslash does not count.
 */
export const isLoopback = (server) => LOOPBACK_HOST.test(server.split('\\')[0]);

/** A POSIX absolute path, a drive-qualified Windows path, or a UNC path; never one resolved against a directory. */
const ABSOLUTE_PATH = /^(\/|[A-Za-z]:[\\/]|\\\\)/u;

/** Each command secret reference of an auth block whose program is not named by an absolute path. */
function relativeCommands(auth, at) {
  if (auth?.type !== 'sql-login') return [];
  return ['user', 'password']
    .filter((field) => Array.isArray(auth[field]?.command) && !ABSOLUTE_PATH.test(auth[field].command[0]))
    .map((field) => `${at}/${field}/command/0: must be an absolute path, so the helper never resolves against the project or PATH`);
}

/**
 * Rules that span keys, checked after the schema passes. Each message is a JSON
 * pointer of property names and the rule it breaks, never a property value.
 * A write block without write.mode keeps the checks configs had before write.mode existed.
 *
 * @param {object} config A config the schema accepted.
 * @returns {string[]}
 */
export function validateSemantics(config) {
  const errors = [];
  for (const [name, entry] of Object.entries(config.environments)) {
    const at = `/environments/${name}`;
    const { limits, readMode, read, connection, retry, scripts, write: mergedWrite } = mergeDefaults(config.defaults, entry);
    const effective = withDefaultLimits(limits);
    const local = entry.local === true;
    errors.push(...relativeCommands(entry.auth, `${at}/auth`), ...relativeCommands(entry.write?.auth, `${at}/write/auth`));

    entry.databases.forEach((item, i) => {
      const reason = allowListItemReason(item);
      if (reason) errors.push(`${at}/databases/${i}: ${reason}`);
    });
    if (entry.defaultDatabase !== undefined) {
      const reason = allowListItemReason(entry.defaultDatabase);
      if (reason) errors.push(`${at}/defaultDatabase: ${reason}`);
      else if (!compileAllowList(entry.databases)(entry.defaultDatabase)) errors.push(`${at}/defaultDatabase: matches no item of databases`);
    }

    if (connection.trustServerCertificate === true && !isLoopback(entry.server)) {
      errors.push(`${at}/connection/trustServerCertificate: true is allowed only on a loopback host`);
    }
    if (connection.trustServerCertificate === true && connection.encrypt === 'strict') {
      errors.push(`${at}/connection/trustServerCertificate: true is ignored under encrypt strict, so it is refused there`);
    }
    if (connection.encrypt === 'optional' && !local) {
      errors.push(`${at}/connection/encrypt: optional sends the login without TLS, so it is allowed only with local true`);
    }
    if (readMode === 'impersonated-reader') {
      if (read.reader === undefined) errors.push(`${at}/read/reader: impersonated-reader requires the reader user`);
      else if (read.reader.toLowerCase() === 'dbo') errors.push(`${at}/read/reader: must name a user other than dbo`);
    }
    if (limits.maxGrantPercent !== undefined && limits.maxGrantPercent <= 0) {
      errors.push(`${at}/limits/maxGrantPercent: must be above 0`);
    }
    if (retry?.baseDelayMs !== undefined && retry.maxDelayMs !== undefined && retry.maxDelayMs < retry.baseDelayMs) {
      errors.push(`${at}/retry/maxDelayMs: must be at least baseDelayMs`);
    }
    if (read.validate === false && !local) errors.push(`${at}/read/validate: false is allowed only with local true`);
    if (local && !isLoopback(entry.server)) errors.push(`${at}/local: true is allowed only on a loopback host`);
    if (local && entry.expect === undefined) errors.push(`${at}/local: true requires expect`);

    if (limits?.lockTimeoutMs !== undefined && effective.lockTimeoutMs >= effective.requestTimeoutMs) errors.push(`${at}/limits/lockTimeoutMs: must be below requestTimeoutMs`);
    if (effective.wallClockMs !== undefined && effective.wallClockMs < effective.requestTimeoutMs) {
      errors.push(`${at}/limits/wallClockMs: must be at least requestTimeoutMs`);
    }

    if (mergedWrite?.limits !== undefined) errors.push(...timeoutRules({ ...limits, ...mergedWrite.limits }, mergedWrite.limits, `${at}/write/limits`));

    const write = entry.write;
    if (write?.mode !== undefined) {
      if (write.mode !== 'off' && entry.expect === undefined) errors.push(`${at}/write/mode: turning it on requires expect`);
      if (readMode === DEFAULT_READ_MODE && maySharePrincipal(entry.auth, write.auth)) {
        errors.push(`${at}/write/auth: names the read principal; under read-only-principal the write principal must be a separate login${separateLoginNote(entry.auth, write.auth)}`);
      }
    }
    const takesWrites = (write !== undefined && write.mode !== 'off') || entry.scripts?.mode === 'approve';
    if (local && takesWrites && entry.expect !== undefined && entry.expect.serverName === undefined) {
      errors.push(`${at}/expect/serverName: local true with writes or scripts on requires serverName, since engineEdition alone does not tell one local server from another`);
    }
    errors.push(...maxRowsAbove(write?.maxRows, `${at}/write/maxRows`));
    if (entry.scripts?.mode === 'approve') {
      if (entry.expect === undefined) errors.push(`${at}/scripts/mode: turning it on requires expect`);
      if (write === undefined || write.mode === 'off') errors.push(`${at}/scripts/mode: turning it on requires a write block whose mode is not off`);
    }
    if (entry.scripts?.limits?.batchTimeoutMs !== undefined || entry.scripts?.limits?.totalMs !== undefined) {
      errors.push(...batchAboveTotal(scripts?.limits, `${at}/scripts/limits/batchTimeoutMs`));
    }
  }
  errors.push(...maxRowsAbove(config.defaults?.write?.maxRows, '/defaults/write/maxRows'));
  errors.push(...batchAboveTotal(config.defaults?.scripts?.limits, '/defaults/scripts/limits/batchTimeoutMs'));
  return errors;
}

/** An environment's own value is checked at its own pointer and a default once at the defaults pointer. */
const maxRowsAbove = (maxRows, at) => (maxRows !== undefined && maxRows > WRITE_MAX_ROWS_CEILING ? [`${at}: must be at most ${WRITE_MAX_ROWS_CEILING}`] : []);

/**
 * The read timeout rules on the write tier's limits, checked only where a write key takes part,
 * since a broken read value is reported at its own pointer.
 */
function timeoutRules(limits, own, at) {
  const effective = withDefaultLimits(limits);
  const takesPart = (key) => own[key] !== undefined || own.requestTimeoutMs !== undefined;
  const errors = [];
  if (takesPart('lockTimeoutMs') && limits.lockTimeoutMs !== undefined && effective.lockTimeoutMs >= effective.requestTimeoutMs) {
    errors.push(`${at}/lockTimeoutMs: must be below requestTimeoutMs`);
  }
  if (takesPart('wallClockMs') && effective.wallClockMs !== undefined && effective.wallClockMs < effective.requestTimeoutMs) {
    errors.push(`${at}/wallClockMs: must be at least requestTimeoutMs`);
  }
  return errors;
}

const batchAboveTotal = (limits, at) =>
  limits?.batchTimeoutMs !== undefined && limits.totalMs !== undefined && limits.batchTimeoutMs > limits.totalMs ? [`${at}: must be at most totalMs`] : [];
