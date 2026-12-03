/**
 * Values by variable name for env refs, and by the argv joined with spaces for command refs.
 *
 * @param {Record<string, string>} [values]
 * @returns {import('../../kernel/ports/ports.mjs').SecretProvider & { calls: object[] }}
 */
export function createFakeSecretProvider(values = {}) {
  const calls = [];
  return {
    calls,
    async resolve(ref, options = {}) {
      calls.push({ ref, key: options.key });
      const name = Array.isArray(ref.command) ? ref.command.join(' ') : ref.env;
      if (!Object.hasOwn(values, name)) throw new Error(`the secret ${options.label ?? 'reference'} is not set`);
      return values[name];
    },
    describe: (ref) => ({ kind: Array.isArray(ref.command) ? 'command' : 'env' }),
  };
}
