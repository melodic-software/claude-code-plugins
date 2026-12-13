import { effectiveSettings, scriptSettings, writeSettings } from './defaults.mjs';

/**
 * What describe_environments reports for one bound environment, and what setup's `check --effective`
 * prints: the config after the defaults merge, with caFile as set or not and no secret reference.
 *
 * @param {import('./registration.mjs').BoundEnvironment} binding
 */
export const describeEnvironment = (binding) => ({
  environment: binding.environment,
  databases: [...binding.databases],
  defaultDatabase: binding.defaultDatabase ?? null,
  readMode: binding.readMode,
  local: binding.local,
  expect: binding.expect === undefined ? null : { serverName: binding.expect.serverName ?? null, engineEdition: binding.expect.engineEdition ?? null },
  read: { validate: binding.read.validate, ...(binding.read.reader === undefined ? {} : { reader: binding.read.reader }) },
  write: {
    enabled: binding.write !== undefined && binding.write.mode !== 'off',
    mode: binding.write?.mode ?? null,
    maxRows: binding.write?.maxRows ?? null,
    ...(binding.write === undefined ? {} : { limits: writeLimits(binding) }),
  },
  scripts: describeScripts(binding),
  ...describeSettings(effectiveSettings(binding)),
});

/** The timeouts a write runs under: write.limits over the read limits. */
function writeLimits(binding) {
  const { requestTimeoutMs, lockTimeoutMs, wallClockMs } = writeSettings(binding).limits;
  return { requestTimeoutMs, lockTimeoutMs, wallClockMs };
}

/** The script mode in force, with the size cap and limits a script run gets when it is on. */
function describeScripts(binding) {
  const { mode, maxBytes, limits } = scriptSettings(binding);
  return mode === 'approve' ? { mode, maxBytes, limits: { ...limits } } : { mode };
}

/** The limits and connection settings in force; caFile is reported as set or not, never as a path. */
function describeSettings({ limits, connection }) {
  return {
    limits: {
      requestTimeoutMs: limits.requestTimeoutMs,
      wallClockMs: limits.wallClockMs,
      lockTimeoutMs: limits.lockTimeoutMs,
      rowCap: limits.rowCap,
      maxResultChars: limits.maxResultChars,
      deadlockPriority: limits.deadlockPriority,
      maxDop: limits.maxDop ?? null,
      maxGrantPercent: limits.maxGrantPercent ?? null,
      maxQueue: limits.maxQueue ?? null,
      maxInFlight: limits.maxInFlight ?? null,
      maxStatementChars: limits.maxStatementChars ?? null,
    },
    connection: {
      encrypt: connection.encrypt,
      trustServerCertificate: connection.trustServerCertificate,
      hostNameInCertificate: connection.hostNameInCertificate ?? null,
      caFile: connection.caFile !== undefined,
      connectTimeoutMs: connection.connectTimeoutMs,
      poolMax: connection.poolMax,
      idleTimeoutMs: connection.idleTimeoutMs,
      maxLifetimeMs: connection.maxLifetimeMs,
    },
  };
}
