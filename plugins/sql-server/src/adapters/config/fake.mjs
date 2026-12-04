/**
 * @param {object} config
 * @returns {import('../../kernel/ports/ports.mjs').ConfigSource}
 */
export const createFakeConfigSource = (config) => ({ read: () => structuredClone(config) });
