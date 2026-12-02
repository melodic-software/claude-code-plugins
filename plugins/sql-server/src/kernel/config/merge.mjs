const LIMIT_KEYS = Object.freeze(['requestTimeoutMs', 'wallClockMs', 'lockTimeoutMs', 'rowCap']);

export const DEFAULT_READ_MODE = 'read-only-principal';

const pick = (source, keys) => Object.fromEntries(keys.filter((key) => Object.hasOwn(source ?? {}, key)).map((key) => [key, source[key]]));

/**
 * The one place an environment takes the config's defaults: its own value wins over
 * defaults.limits, which wins over a limit written straight under defaults.
 *
 * @param {object | undefined} defaults The config's defaults block.
 * @param {object} entry One environment of the config.
 * @returns {{ limits: object, readMode: string, read: { validate: boolean } }}
 */
export function mergeDefaults(defaults, entry) {
  return {
    limits: { ...pick(defaults, LIMIT_KEYS), ...defaults?.limits, ...entry.limits },
    readMode: entry.readMode ?? defaults?.readMode ?? DEFAULT_READ_MODE,
    read: { validate: entry.read?.validate ?? defaults?.read?.validate ?? true },
  };
}

export const samePrincipal = (a, b) =>
  a.type === b.type && a.user?.env === b.user?.env && a.clientId?.toLowerCase() === b.clientId?.toLowerCase();
