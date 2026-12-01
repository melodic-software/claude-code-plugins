async function defaultAzureCredential(clientId) {
  let identity;
  try {
    identity = await import('@azure/identity');
  } catch (error) {
    throw new Error(`cannot load @azure/identity; install the plugin's dependencies: ${error.message}`);
  }
  return new identity.DefaultAzureCredential(clientId === undefined ? undefined : { managedIdentityClientId: clientId });
}

/**
 * Builds one token credential on first use and passes it to every connection.
 *
 * @param {{ createCredential?: (clientId?: string) => object | Promise<object> }} [options]
 * @returns {import('../../kernel/ports/ports.mjs').IdentityProvider}
 */
export function createEntraDefaultIdentity({ createCredential = defaultAzureCredential } = {}) {
  let credential;
  return {
    async authentication(auth) {
      credential ??= Promise.resolve()
        .then(() => createCredential(auth.clientId))
        .catch((error) => {
          credential = undefined;
          throw error;
        });
      return { type: 'token-credential', options: { credential: await credential } };
    },
  };
}
