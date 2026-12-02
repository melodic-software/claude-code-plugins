import { allowListItemReason, compileAllowList } from '../policy/patterns.mjs';
import { withDefaultLimits } from './defaults.mjs';
import { DEFAULT_READ_MODE, mergeDefaults, samePrincipal } from './merge.mjs';

/** The largest expectedRows the write tool accepts, so the largest write.maxRows that means anything. */
export const WRITE_MAX_ROWS_CEILING = 2_147_483_647;

const LOOPBACK_HOST = /^(localhost|127(\.\d{1,3}){3})$/iu;

/** True when the server names this machine's loopback interface; an instance name after a backslash does not count. */
export const isLoopback = (server) => LOOPBACK_HOST.test(server.split('\\')[0]);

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
    const { limits, readMode, read } = mergeDefaults(config.defaults, entry);
    const effective = withDefaultLimits(limits);
    const local = entry.local === true;

    entry.databases.forEach((item, i) => {
      const reason = allowListItemReason(item);
      if (reason) errors.push(`${at}/databases/${i}: ${reason}`);
    });
    if (entry.defaultDatabase !== undefined) {
      const reason = allowListItemReason(entry.defaultDatabase);
      if (reason) errors.push(`${at}/defaultDatabase: ${reason}`);
      else if (!compileAllowList(entry.databases)(entry.defaultDatabase)) errors.push(`${at}/defaultDatabase: matches no item of databases`);
    }

    if (entry.connection?.trustServerCertificate === true && !local) {
      errors.push(`${at}/connection/trustServerCertificate: true is allowed only with local true`);
    }
    if (read.validate === false && !local) errors.push(`${at}/read/validate: false is allowed only with local true`);
    if (local && !isLoopback(entry.server)) errors.push(`${at}/local: true is allowed only on a loopback host`);
    if (local && entry.expect === undefined) errors.push(`${at}/local: true requires expect`);

    if (effective.lockTimeoutMs >= effective.requestTimeoutMs) errors.push(`${at}/limits/lockTimeoutMs: must be below requestTimeoutMs`);
    if (effective.wallClockMs !== undefined && effective.wallClockMs < effective.requestTimeoutMs) {
      errors.push(`${at}/limits/wallClockMs: must be at least requestTimeoutMs`);
    }

    const write = entry.write;
    if (write?.mode !== undefined) {
      if (write.mode !== 'off' && entry.expect === undefined) errors.push(`${at}/write/mode: turning it on requires expect`);
      if (readMode === DEFAULT_READ_MODE && samePrincipal(entry.auth, write.auth)) {
        errors.push(`${at}/write/auth: names the read principal; under read-only-principal the write principal must be a separate login`);
      }
    }
    if (write?.maxRows !== undefined && write.maxRows > WRITE_MAX_ROWS_CEILING) {
      errors.push(`${at}/write/maxRows: must be at most ${WRITE_MAX_ROWS_CEILING}`);
    }
  }
  return errors;
}
