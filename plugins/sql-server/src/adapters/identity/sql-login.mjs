import { principalKey } from '../../kernel/config/merge.mjs';
import { OutcomeError } from '../../kernel/policy/outcomes.mjs';
import { MIN_SUBSTRING_LENGTH } from '../../kernel/policy/redactor.mjs';

const FIELDS = ['user', 'password'];

/** The config pointer of one secret reference; it also keys the provider's memo and single flight. */
const pointer = (environment, role, field) => `environments.${environment}.${role === 'write' ? 'write.auth' : 'auth'}.${field}`;

/** A secret command failure as a call outcome: a helper timeout, clean or not, is a timeout, any other failure a failed sign-in. */
function outcomeOf(error, environment) {
  if (error?.name !== 'SecretCommandError') return error;
  const timedOut = error.timedOut === true;
  return new OutcomeError(`${environment}: ${error.message}`, {
    code: timedOut ? 'timeout' : 'auth-failed',
    phase: 'secret',
    environment,
    timedOut,
  });
}

/**
 * Resolves the user and password the config names each time a connection opens. Only the
 * password is handed to register, so the redactor scrubs it from every output and a login
 * name stays readable. A password shorter than the redactor's substring minimum gets one warning
 * per principal through warn, naming its config pointer, never the value or its length. A
 * last-known-good entry is named by the server (case-blind), port, principal, the reference's
 * argv and the field (the secret providers add the listed env names and a hash of their values),
 * so repointing any of them misses the old entry.
 *
 * @param {{ secrets: import('../../kernel/ports/ports.mjs').SecretProvider & { invalidate?: (key: string) => void }, register?: (value: string) => void, warn?: (line: string) => void }} options
 * @returns {import('../../kernel/ports/ports.mjs').IdentityProvider & { invalidate: (environment: string, auth: object, options?: { role?: string }) => boolean }}
 */
export function createSqlLoginIdentity({ secrets, register = () => {}, warn = () => {} }) {
  const warned = new Set();
  return {
    async authFor(environment, auth, { role = 'read', signal, server, port } = {}) {
      const resolve = (field) => {
        const at = pointer(environment, role, field);
        const cacheKey = JSON.stringify([server?.toLowerCase() ?? null, port ?? null, principalKey(auth), auth[field]?.command ?? null, field]);
        return secrets.resolve(auth[field], { key: at, label: at, signal, cacheKey });
      };
      try {
        const [userName, password] = await Promise.all(FIELDS.map(resolve));
        register(password);
        const at = pointer(environment, role, 'password');
        if (typeof password === 'string' && password.length < MIN_SUBSTRING_LENGTH && !warned.has(at)) {
          warned.add(at);
          warn(
            `sql-server: the password at ${at} is shorter than ${MIN_SUBSTRING_LENGTH} characters, so output masks it only where it appears on its own (a whole message or a whole JSON string)`,
          );
        }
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
