/**
 * Reads the user and password named by the config each time a connection opens.
 *
 * @param {{ secrets: import('../../kernel/ports/ports.mjs').SecretProvider }} options
 * @returns {import('../../kernel/ports/ports.mjs').IdentityProvider}
 */
export const createSqlLoginIdentity = ({ secrets }) => ({
  async authentication(auth) {
    return { type: 'default', options: { userName: secrets.read(auth.user.env), password: secrets.read(auth.password.env) } };
  },
});
