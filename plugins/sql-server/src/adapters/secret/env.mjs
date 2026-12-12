const UNEXPANDED = /^\$\{[^}]*\}$/u;

/**
 * Reads secrets from environment variables. A variable left unset, set empty, or set to
 * its own unexpanded reference (a registration line that passed ${NAME} through a shell or
 * client that did not expand it) is refused before any login, naming the variable only.
 *
 * @param {Record<string, string | undefined>} [env]
 * @returns {import('../../kernel/ports/ports.mjs').SecretProvider}
 */
export const createEnvSecretProvider = (env = process.env) => ({
  async resolve(ref) {
    const name = ref.env;
    const value = env[name];
    if (typeof value !== 'string' || value === '' || UNEXPANDED.test(value)) {
      throw new Error(`variable ${name} is not set in the server environment`);
    }
    return value;
  },
  describe: (ref) => ({ kind: 'env', variable: ref.env }),
});
