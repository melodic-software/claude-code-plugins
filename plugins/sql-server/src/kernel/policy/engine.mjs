import { isPattern, unsafeNameReason } from './patterns.mjs';
import { ToolInputError, WRITE_NOT_OPTED_IN } from './refusals.mjs';

/**
 * @typedef {object} PolicyState
 * @property {string} [failure] Why no config is in force; every call refuses with it.
 * @property {boolean} [write] Whether the registration was started with --write.
 * @property {ReadonlyMap<string, import('../config/registration.mjs').BoundEnvironment>} environments
 *   The launch allow-list, each name bound to its environment.
 */

const listed = (names) => [...names].join(', ');

function resolveEnvironment(environments, requested) {
  if (requested === undefined) {
    if (environments.size === 1) return [...environments.keys()][0];
    throw new ToolInputError(`this registration serves more than one environment, so the call must name one: ${listed(environments.keys())}`, {
      code: 'environment-required',
    });
  }
  const unsafe = unsafeNameReason(requested);
  if (unsafe !== undefined || !environments.has(requested)) {
    throw new ToolInputError(
      `environment ${JSON.stringify(requested)} is not in this registration's allow-list${unsafe ? ` (${unsafe})` : ''}: ${listed(environments.keys())}`,
      { code: 'environment-not-allowed' },
    );
  }
  return requested;
}

function resolveDatabase(binding, statementClass, requested) {
  const { environment, databases } = binding;
  if (requested === undefined) {
    const several = databases.length > 1 || isPattern(databases[0]);
    if (binding.defaultDatabase !== undefined && !(statementClass === 'write' && several)) return binding.defaultDatabase;
    throw new ToolInputError(
      statementClass === 'write'
        ? `environment ${environment} allows more than one database, so a write must name it: ${listed(databases)}`
        : `environment ${environment} has no default database, so the call must name one: ${listed(databases)}`,
      { code: 'database-required', environment },
    );
  }
  const unsafe = unsafeNameReason(requested);
  if (unsafe !== undefined || !binding.allows(requested)) {
    throw new ToolInputError(
      `database ${JSON.stringify(requested)} is not in this registration's allow-list for environment ${environment}${unsafe ? ` (${unsafe})` : ''}: ${listed(databases)}`,
      { code: 'database-not-allowed', environment },
    );
  }
  return requested;
}

/**
 * Where a call runs, decided from the launch allow-list, the bound config and the
 * call's own arguments only, before any connection opens.
 *
 * @param {PolicyState} state
 * @param {'read' | 'write'} statementClass
 * @param {{ environment?: string, database?: string, expectedRows?: number }} args Arguments the tool schema accepted.
 * @returns {{ environment: string, database: string }}
 * @throws {ToolInputError} the refusal, when the call may not run.
 */
export function decide(state, statementClass, args) {
  if (state.failure !== undefined) throw new ToolInputError(state.failure, { code: 'config-invalid' });
  const environment = resolveEnvironment(state.environments, args.environment);
  const binding = state.environments.get(environment);
  if (statementClass === 'write' && binding.write === undefined) {
    const message = state.write
      ? `environment ${environment} has no write block naming a write login, so it takes no writes even on a registration started with --write`
      : WRITE_NOT_OPTED_IN;
    throw new ToolInputError(message, { code: 'write-not-opted-in', environment });
  }
  if (statementClass === 'write' && binding.write.mode === 'off') {
    throw new ToolInputError(`environment ${environment} has write.mode off, so it takes no writes`, { code: 'write-not-opted-in', environment });
  }
  const { maxRows } = binding.write ?? {};
  if (statementClass === 'write' && maxRows !== undefined && args.expectedRows > maxRows) {
    throw new ToolInputError(`environment ${environment} allows a write to expect at most ${maxRows} rows (write.maxRows)`, {
      code: 'expected-rows-above-max',
      environment,
    });
  }
  return { environment, database: resolveDatabase(binding, statementClass, args.database) };
}
