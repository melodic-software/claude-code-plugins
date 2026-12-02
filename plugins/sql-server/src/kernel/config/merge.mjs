const LIMIT_KEYS = Object.freeze([
  'requestTimeoutMs',
  'wallClockMs',
  'lockTimeoutMs',
  'rowCap',
  'deadlockPriority',
  'maxDop',
  'maxGrantPercent',
  'maxQueue',
  'maxResultChars',
]);

export const DEFAULT_READ_MODE = 'read-only-principal';

const pick = (source, keys) => Object.fromEntries(keys.filter((key) => Object.hasOwn(source ?? {}, key)).map((key) => [key, source[key]]));

/**
 * The one place an environment takes the config's defaults: its own value wins over
 * defaults.limits, which wins over a limit written straight under defaults. Only what the
 * config holds is merged; the server's own defaults are filled at use.
 *
 * @param {object | undefined} defaults The config's defaults block.
 * @param {object} entry One environment of the config.
 * @returns {{ limits: object, readMode: string, read: { validate: boolean, reader?: string }, connection: object, retry?: object, breaker?: object }}
 */
export function mergeDefaults(defaults, entry) {
  const reader = entry.read?.reader ?? defaults?.read?.reader;
  const retry = defaults?.retry === undefined && entry.retry === undefined ? undefined : { ...defaults?.retry, ...entry.retry };
  const breaker = defaults?.breaker === undefined && entry.breaker === undefined ? undefined : { ...defaults?.breaker, ...entry.breaker };
  return {
    limits: { ...pick(defaults, LIMIT_KEYS), ...defaults?.limits, ...entry.limits },
    readMode: entry.readMode ?? defaults?.readMode ?? DEFAULT_READ_MODE,
    read: { validate: entry.read?.validate ?? defaults?.read?.validate ?? true, ...(reader === undefined ? {} : { reader }) },
    connection: { ...defaults?.connection, ...entry.connection },
    ...(retry === undefined ? {} : { retry }),
    ...(breaker === undefined ? {} : { breaker }),
  };
}

export const samePrincipal = (a, b) =>
  a.type === b.type && a.user?.env === b.user?.env && a.clientId?.toLowerCase() === b.clientId?.toLowerCase();
