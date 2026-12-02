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

/** What a secret reference names: the variable for env, the exact argv for command. */
const secretRefKey = (ref) => (Array.isArray(ref?.command) ? ['command', ...ref.command] : ['env', ref?.env]);

/**
 * The login an auth block signs in as, as one comparable string. A sql-login principal is its
 * user reference, so a password change keeps the principal; an entra-default principal is its
 * client id and tenant, case-blind.
 */
export function principalKey(auth) {
  if (auth?.type === 'sql-login') return JSON.stringify([auth.type, ...secretRefKey(auth.user)]);
  if (auth?.type === 'entra-default') return JSON.stringify([auth.type, auth.clientId?.toLowerCase() ?? null, auth.tenantId?.toLowerCase() ?? null]);
  return JSON.stringify([auth?.type ?? null]);
}

export const samePrincipal = (a, b) => principalKey(a) === principalKey(b);
