/**
 * @param {object} [authentication] What every connection signs in with.
 * @param {{ hang?: boolean, fail?: Error }} [options] hang: authentication never settles; fail: it rejects with this error.
 * @returns {import('../../kernel/ports/ports.mjs').IdentityProvider & { calls: object[] }}
 */
export function createFakeIdentity(authentication = { type: 'default', options: { userName: 'fake', password: 'fake' } }, { hang = false, fail } = {}) {
  const calls = [];
  return {
    calls,
    async authentication(auth) {
      calls.push(auth);
      if (hang) return new Promise(() => {});
      if (fail) throw fail;
      return authentication;
    },
  };
}
