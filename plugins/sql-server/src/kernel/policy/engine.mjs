import { isPattern, unsafeNameReason } from './patterns.mjs';
import { ToolInputError, WRITE_NOT_OPTED_IN } from './refusals.mjs';

/**
 * @typedef {object} PolicyState
 * @property {string} [failure] Why no config is in force; every call refuses with it.
 * @property {boolean} [write] Whether the registration was started with --write.
 * @property {ReadonlyMap<string, import('../config/registration.mjs').BoundEnvironment>} environments
 *   The launch allow-list, each name bound to its environment.
 * @property {ReadonlyMap<string, string>} [closed] The allow-list names closed until the next start, each with its reason.
 */

const listed = (names) => [...names].join(', ');
const UNTIL_RESTART = 'until the next server start (an /mcp reconnect)';

function resolveEnvironment({ environments, closed = new Map() }, requested) {
  const names = [...environments.keys(), ...closed.keys()];
  let name = requested;
  if (name === undefined) {
    if (names.length !== 1) {
      throw new ToolInputError(`this registration serves more than one environment, so the call must name one: ${listed(names)}`, { code: 'environment-required' });
    }
    [name] = names;
  }
  const unsafe = unsafeNameReason(name);
  if (unsafe !== undefined || !names.includes(name)) {
    throw new ToolInputError(`environment ${JSON.stringify(name)} is not in this registration's allow-list${unsafe ? ` (${unsafe})` : ''}: ${listed(names)}`, {
      code: 'environment-not-allowed',
    });
  }
  if (closed.has(name)) {
    throw new ToolInputError(`environment ${name} refuses every call ${UNTIL_RESTART}: ${closed.get(name)}`, { code: 'environment-closed', environment: name });
  }
  return name;
}

const several = (databases) => databases.length > 1 || isPattern(databases[0]);

/**
 * Whether a write that names no database is refused: the list allows more than one, or it did when
 * the server started (a reload that leaves one name keeps the rule until the next start).
 *
 * @param {import('../config/registration.mjs').BoundEnvironment} binding
 */
export const writeMustNameDatabase = (binding) => binding.writeNeedsDatabase === true || several(binding.databases);

function databaseRequired({ environment, databases, defaultDatabaseRemoved }, write) {
  if (write && several(databases)) return `environment ${environment} allows more than one database, so a write must name it`;
  if (defaultDatabaseRemoved) return `environment ${environment}'s default database was removed from the config, so ${UNTIL_RESTART} a call must name its database`;
  if (write) return `environment ${environment} allowed more than one database when the server started, so ${UNTIL_RESTART} a write must name its database`;
  return `environment ${environment} has no default database, so the call must name one`;
}

function resolveDatabase(binding, statementClass, requested) {
  const { environment, databases } = binding;
  if (requested === undefined) {
    const write = statementClass === 'write';
    if (binding.defaultDatabase !== undefined && !(write && writeMustNameDatabase(binding))) return binding.defaultDatabase;
    throw new ToolInputError(`${databaseRequired(binding, write)}: ${listed(databases)}`, { code: 'database-required', environment });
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
 * @param {{ environment?: string, database?: string, expectedRows?: number, scriptText?: string }} args Arguments the tool
 *   schema accepted; a write-class call with scriptText is a script, which also needs scripts.mode approve.
 * @returns {{ environment: string, database: string }}
 * @throws {ToolInputError} the refusal, when the call may not run.
 */
export function decide(state, statementClass, args) {
  if (state.failure !== undefined) throw new ToolInputError(state.failure, { code: 'config-invalid' });
  const environment = resolveEnvironment(state, args.environment);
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
  if (statementClass === 'write' && args.scriptText !== undefined && binding.scripts?.mode !== 'approve') {
    throw new ToolInputError(`environment ${environment} does not set scripts.mode approve, so it takes no scripts`, { code: 'scripts-not-opted-in', environment });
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
