/**
 * @param {object} [authentication] What every connection signs in with.
 * @returns {import('../../kernel/ports/ports.mjs').IdentityProvider & { calls: object[] }}
 */
export function createFakeIdentity(authentication = { type: 'default', options: { userName: 'fake', password: 'fake' } }) {
  const calls = [];
  return {
    calls,
    async authentication(auth) {
      calls.push(auth);
      return authentication;
    },
  };
}
