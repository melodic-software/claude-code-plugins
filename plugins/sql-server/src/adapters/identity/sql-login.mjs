import { principalKey } from '../../kernel/config/merge.mjs';
import { OutcomeError } from '../../kernel/policy/outcomes.mjs';

const FIELDS = ['user', 'password'];

/** The config pointer of one secret reference; it also keys the provider's memo and single flight. */
const pointer = (environment, role, field) => `environments.${environment}.${role === 'write' ? 'write.auth' : 'auth'}.${field}`;

/** A secret command failure as a call outcome: a helper timeout is a timeout, any other failure a failed sign-in. */
function outcomeOf(error, environment) {
  if (error?.name !== 'SecretCommandError') return error;
  return new OutcomeError(`${environment}: ${error.message}`, {
    code: error.code === 'secret-command-timeout' ? 'timeout' : 'auth-failed',
    phase: 'secret',
    environment,
    timedOut: error.timedOut === true,
  });
}

/**
 * Resolves the user and password the config names each time a connection opens. Only the
 * password is handed to register, so the redactor scrubs it from every output and a login
 * name stays readable.
 *
 * @param {{ secrets: import('../../kernel/ports/ports.mjs').SecretProvider & { invalidate?: (key: string) => void }, register?: (value: string) => void }} options
 * @returns {import('../../kernel/ports/ports.mjs').IdentityProvider & { invalidate: (environment: string, auth: object, options?: { role?: string }) => boolean }}
 */
export function createSqlLoginIdentity({ secrets, register = () => {} }) {
  return {
    async authFor(environment, auth, { role = 'read', signal } = {}) {
      const resolve = (field) => {
        const at = pointer(environment, role, field);
        return secrets.resolve(auth[field], { key: at, label: at, signal });
      };
      try {
        const [userName, password] = await Promise.all(FIELDS.map(resolve));
        register(password);
        return { type: 'default', options: { userName, password } };
      } catch (error) {
        throw outcomeOf(error, environment);
      }
    },
    principalKey,
    /** Drops the remembered values of the principal's command refs; true when there was one to drop. */
    invalidate(environment, auth, { role = 'read' } = {}) {
      const commands = FIELDS.filter((field) => Array.isArray(auth?.[field]?.command));
      for (const field of commands) secrets.invalidate?.(pointer(environment, role, field));
      return commands.length > 0;
    },
  };
}
