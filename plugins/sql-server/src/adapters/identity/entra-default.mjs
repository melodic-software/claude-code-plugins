import { principalKey } from '../../kernel/config/merge.mjs';

async function defaultAzureCredential(clientId, tenantId) {
  let identity;
  try {
    identity = await import('@azure/identity');
  } catch (error) {
    throw new Error(`cannot load @azure/identity; install the plugin's dependencies: ${error.message}`);
  }
  const options = { ...(clientId === undefined ? {} : { managedIdentityClientId: clientId }), ...(tenantId === undefined ? {} : { tenantId }) };
  return new identity.DefaultAzureCredential(Object.keys(options).length === 0 ? undefined : options);
}

/**
 * One token credential per identity (client id and tenant, case-blind) for the process, built on
 * first use and shared by every environment and connection with that identity. A failed build is
 * forgotten, so the next call builds again.
 *
 * @param {{ createCredential?: (clientId?: string, tenantId?: string) => object | Promise<object> }} [options]
 * @returns {import('../../kernel/ports/ports.mjs').IdentityProvider & { invalidate: () => boolean }}
 */
export function createEntraDefaultIdentity({ createCredential = defaultAzureCredential } = {}) {
  const credentials = new Map();
  return {
    async authFor(environment, auth) {
      const key = principalKey(auth);
      let credential = credentials.get(key);
      if (credential === undefined) {
        credential = Promise.resolve()
          .then(() => createCredential(auth.clientId, auth.tenantId))
          .catch((error) => {
            credentials.delete(key);
            throw error;
          });
        credentials.set(key, credential);
      }
      return { type: 'token-credential', options: { credential: await credential } };
    },
    principalKey,
    /** A token credential refreshes itself, so a refused sign-in has nothing to re-fetch. */
    invalidate: () => false,
  };
}
