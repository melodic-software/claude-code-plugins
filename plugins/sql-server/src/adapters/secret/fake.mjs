/**
 * @param {Record<string, string>} [values]
 * @returns {import('../../kernel/ports/ports.mjs').SecretProvider}
 */
export const createFakeSecretProvider = (values = {}) => ({
  read(name) {
    if (!Object.hasOwn(values, name)) throw new Error(`the secret ${name} is not set`);
    return values[name];
  },
});
