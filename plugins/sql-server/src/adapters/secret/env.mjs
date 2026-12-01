/**
 * @param {Record<string, string | undefined>} [env]
 * @returns {import('../../kernel/ports/ports.mjs').SecretProvider}
 */
export const createEnvSecretProvider = (env = process.env) => ({
  read(name) {
    const value = env[name];
    if (typeof value !== 'string' || value === '') throw new Error(`the environment variable ${name} is not set`);
    return value;
  },
});
