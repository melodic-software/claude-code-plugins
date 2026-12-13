const LIMIT_KEYS = Object.freeze([
  'requestTimeoutMs',
  'wallClockMs',
  'lockTimeoutMs',
  'rowCap',
  'deadlockPriority',
  'maxDop',
  'maxGrantPercent',
  'maxQueue',
  'maxInFlight',
  'maxResultChars',
  'maxStatementChars',
]);

export const DEFAULT_READ_MODE = 'read-only-principal';

const pick = (source, keys) => Object.fromEntries(keys.filter((key) => Object.hasOwn(source ?? {}, key)).map((key) => [key, source[key]]));

/**
 * The tier block an environment must have of its own before the default at `path` (its segments
 * under defaults) reaches it: scripts and audit.scripts need a scripts block; write,
 * acceptedClients and audit.keepText need a write block.
 *
 * @param {readonly string[]} path
 * @returns {'write' | 'scripts'}
 */
const tierOf = ([key, child]) => (key === 'scripts' || (key === 'audit' && child === 'scripts') ? 'scripts' : 'write');

/** Whether the tier default at `path` reaches the environment; no default turns a tier on. */
export const tierDefaultReaches = (entry, path) => entry[tierOf(path)] !== undefined;

/** The environment's own tier block over the defaults' one, limits merged a level down; absent when the environment has no such block. */
function tierBlock(fromDefaults, own) {
  if (own === undefined) return undefined;
  const limits = fromDefaults?.limits === undefined && own.limits === undefined ? undefined : { ...fromDefaults?.limits, ...own.limits };
  return { ...fromDefaults, ...own, ...(limits === undefined ? {} : { limits }) };
}

/** Each audit text flag the environment takes from the defaults under the tier gate, its own value winning. */
function tierAudit(defaults, entry) {
  const keepText = tierDefaultReaches(entry, ['audit', 'keepText']) ? defaults?.audit?.keepText : undefined;
  const scriptsKeepText = tierDefaultReaches(entry, ['audit', 'scripts', 'keepText']) ? defaults?.audit?.scripts?.keepText : undefined;
  const scripts = scriptsKeepText === undefined ? entry.audit?.scripts : { keepText: scriptsKeepText, ...entry.audit?.scripts };
  if (keepText === undefined && scripts === entry.audit?.scripts) return entry.audit;
  return { ...(keepText === undefined ? {} : { keepText }), ...entry.audit, ...(scripts === undefined ? {} : { scripts }) };
}

/**
 * The one place an environment takes the config's defaults: its own value wins over
 * defaults.limits, which wins over a limit written straight under defaults. Only what the
 * config holds is merged; the server's own defaults are filled at use. A write or scripts
 * default reaches only an environment that has its own block for that tier, so no default
 * turns a tier on, and an environment without one is returned as it was.
 *
 * @param {object | undefined} defaults The config's defaults block.
 * @param {object} entry One environment of the config.
 * @returns {{ limits: object, readMode: string, read: { validate: boolean, reader?: string }, connection: object, retry?: object, breaker?: object,
 *   write?: object, scripts?: object, acceptedClients?: string[], audit?: { keepText?: boolean, scripts?: { keepText?: boolean } } }}
 */
export function mergeDefaults(defaults, entry) {
  const reader = entry.read?.reader ?? defaults?.read?.reader;
  const retry = defaults?.retry === undefined && entry.retry === undefined ? undefined : { ...defaults?.retry, ...entry.retry };
  const breaker = defaults?.breaker === undefined && entry.breaker === undefined ? undefined : { ...defaults?.breaker, ...entry.breaker };
  const write = tierBlock(defaults?.write, entry.write);
  const scripts = tierBlock(defaults?.scripts, entry.scripts);
  const acceptedClients = entry.acceptedClients ?? (tierDefaultReaches(entry, ['acceptedClients']) ? defaults?.acceptedClients : undefined);
  const audit = tierAudit(defaults, entry);
  return {
    limits: { ...pick(defaults, LIMIT_KEYS), ...defaults?.limits, ...entry.limits },
    readMode: entry.readMode ?? defaults?.readMode ?? DEFAULT_READ_MODE,
    read: { validate: entry.read?.validate ?? defaults?.read?.validate ?? true, ...(reader === undefined ? {} : { reader }) },
    connection: { ...defaults?.connection, ...entry.connection },
    ...(retry === undefined ? {} : { retry }),
    ...(breaker === undefined ? {} : { breaker }),
    ...(write === undefined ? {} : { write }),
    ...(scripts === undefined ? {} : { scripts }),
    ...(acceptedClients === undefined ? {} : { acceptedClients }),
    ...(audit === undefined ? {} : { audit }),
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

const sameOrUnset = (a, b) => a === undefined || b === undefined || a.toLowerCase() === b.toLowerCase();

/**
 * The separate-login rule's comparison: true when two auth blocks may sign in as one login. Two
 * entra-default blocks may unless both name a clientId and they differ, or both name a tenant and
 * they differ: a clientId selects only a managed or workload identity, and elsewhere
 * DefaultAzureCredential falls through to the same developer credential, as an unset tenant can
 * resolve to either. It compares references only: two references that happen to yield one login
 * are not detected.
 */
export const maySharePrincipal = (a, b) =>
  a?.type === 'entra-default' && b?.type === 'entra-default'
    ? sameOrUnset(a.clientId, b.clientId) && sameOrUnset(a.tenantId, b.tenantId)
    : samePrincipal(a, b);

/** The refusal's tail when both blocks are entra-default: what the comparison can and cannot tell apart. */
export const separateLoginNote = (a, b) =>
  a?.type === 'entra-default' && b?.type === 'entra-default'
    ? ' (the rule compares references, and distinct clientIds count as distinct logins only where a managed or workload identity serves them)'
    : '';
