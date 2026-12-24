/** @type {Set<string>} */
const warnedLegacyNames = new Set();

/**
 * @param {string} newName
 * @param {string} oldName
 * @param {NodeJS.ProcessEnv} [env]
 * @returns {string|undefined}
 */
export function resolveEnvWithLegacy(newName, oldName, env = process.env) {
  const current = env[newName];
  if (current) return current;

  const legacy = env[oldName];
  if (legacy) {
    if (!warnedLegacyNames.has(oldName)) {
      warnedLegacyNames.add(oldName);
      process.stderr.write(`Warning: ${oldName} is deprecated; use ${newName} instead.\n`);
    }
    return legacy;
  }
  return undefined;
}

export function resetLegacyEnvWarnings() {
  warnedLegacyNames.clear();
}
