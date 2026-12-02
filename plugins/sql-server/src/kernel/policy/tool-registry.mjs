import { MAX_RESULT_CHARS } from '../config/defaults.mjs';
import { decide } from './engine.mjs';
import { ToolInputError, WRITE_NOT_OPTED_IN } from './refusals.mjs';

/**
 * The executor runs every call against the database. A tool handler never
 * builds SQL for it beyond passing the agent's checked statement through.
 * Each method takes the request and, second, the call context: { signal, startedAt },
 * plus maxChars on query.
 *
 * @typedef {object} Executor
 * @property {(request: { database: string, sql: string }, context?: object) => Promise<object>} query
 * @property {(request: { database: string, schema?: string }) => Promise<object>} listObjects
 *   Schemas, tables and views.
 * @property {(request: { database: string, schema?: string, name: string }) => Promise<object>} describeObject
 *   Columns, keys and indexes of one table or view.
 * @property {(request: { database: string, schema?: string, name: string }) => Promise<object>} previewWrite
 *   The triggers and cascading foreign keys a write to one table sets off.
 * @property {(request: { database: string, sql: string, expectedRows: number }) => Promise<object>} [write]
 *   One terminated write statement, committed only when it affects expectedRows rows.
 * @property {() => Promise<void>} [close]
 */

/**
 * One allowed environment as the server serves it.
 *
 * @typedef {object} ServedEnvironment
 * @property {import('../config/registration.mjs').BoundEnvironment} binding
 * @property {Executor} executor The read principal's executor.
 * @property {Executor} [writeExecutor] The write principal's executor, only when the environment is bound with --write.
 */

/**
 * @typedef {object} ServerState
 * @property {string} [failure] Why no config is in force; every call but a config one refuses with it.
 * @property {string} [invalid] Why the config file on disk is not valid while an earlier one stays in force; write calls refuse with it.
 * @property {boolean} [write] Whether the registration was started with --write.
 * @property {ReadonlyMap<string, ServedEnvironment>} environments
 * @property {ReadonlyMap<string, string>} [closed] The allow-list names a config change closed until the next start, each
 *   with its reason; every call naming one refuses.
 * @property {{ fingerprint: () => string | undefined, apply: (args: object) => object }} [config] The config file this
 *   state was read from, when the server reads one: what a config tool works on.
 */

/**
 * @typedef {object} ToolCall
 * @property {Executor} executor The read principal's executor.
 * @property {Executor} [writeExecutor] The write principal's executor, only on an environment bound with --write.
 * @property {import('../config/registration.mjs').BoundEnvironment} binding The environment the call runs in.
 * @property {string} database The allow-listed database the call runs in.
 * @property {Record<string, unknown>} args The arguments, checked against the tool's input schema.
 * @property {AbortSignal} [signal] Aborted when the client cancels the call.
 * @property {number} [startedAt] When the call arrived, on the server clock's monotonic scale: its budget starts here.
 */

/**
 * @typedef {object} ToolEntry
 * @property {object} definition What tools/list returns for the tool.
 * @property {'read' | 'write' | 'registration' | 'config'} statementClass A write tool is refused before any other check unless
 *   the registration opted in to writes; a registration tool reads the allow-list and reaches no database; a config
 *   tool changes the config file, runs while the file is invalid, and reaches no database.
 * @property {(call: ToolCall | { environments: ReadonlyMap<string, ServedEnvironment>, closed?: ReadonlyMap<string, string> } | { args: object, config: object }) => Promise<object>} handler
 */

export const REQUIRES_USER_INTERACTION = 'anthropic/requiresUserInteraction';

/** Raises the result size Claude Code keeps inline: https://code.claude.com/docs/en/mcp#raise-the-limit-for-a-specific-tool */
export const MAX_RESULT_SIZE_CHARS = 'anthropic/maxResultSizeChars';
/** The default bound on a query result's JSON text, so a result within it stays inline; fixed, never from config. */
export const RESULT_SIZE_CHARS_LIMIT = MAX_RESULT_CHARS;

const STATEMENT_CLASSES = Object.freeze(['read', 'write', 'registration', 'config']);

/**
 * Annotations are hints a client may ignore, so the approval flag stays the write control. A tool
 * that reaches no write says so, and a write or config tool declares itself destructive, never
 * claims to be read-only or safe to repeat, and carries the approval flag. Nothing removes the flag
 * from a config tool.
 */
function checkAnnotations(name, statementClass, { annotations, _meta }) {
  if (typeof annotations !== 'object' || annotations === null || Array.isArray(annotations)) {
    throw new TypeError(`the tool ${name} declares no annotations object`);
  }
  if (statementClass === 'write' || statementClass === 'config') {
    const what = statementClass === 'write' ? 'writes' : 'changes the config';
    if (annotations.readOnlyHint === true || annotations.idempotentHint === true) {
      throw new TypeError(`the tool ${name} ${what}, so its annotations must not declare readOnlyHint or idempotentHint true`);
    }
    if (annotations.destructiveHint !== true) {
      throw new TypeError(`the tool ${name} ${what}, so its annotations must declare destructiveHint true`);
    }
    if (_meta?.[REQUIRES_USER_INTERACTION] !== true) {
      throw new TypeError(`the tool ${name} ${what}, so its _meta must set ${REQUIRES_USER_INTERACTION} true`);
    }
  } else if (annotations.readOnlyHint !== true) {
    throw new TypeError(`the tool ${name} reaches no write, so its annotations must declare readOnlyHint true`);
  }
}

function deepFreeze(value) {
  if (typeof value === 'object' && value !== null) {
    Object.values(value).forEach(deepFreeze);
    Object.freeze(value);
  }
  return value;
}

export const nonEmptyString = (description) => ({ type: 'string', minLength: 1, description });

export const environmentProperty = nonEmptyString(
  "An environment from this registration's allow-list; describe_environments lists them. It may be left out only when the registration serves one environment.",
);
export const databaseProperty = nonEmptyString(
  "A database the environment allows; describe_environments lists its names and patterns. A read that names none runs in the environment's default database; a write must name it when the environment allows more than one.",
);
export const schemaProperty = nonEmptyString('A schema name, such as dbo.');

function checkArguments(tool, args) {
  const given = args ?? {};
  if (typeof given !== 'object' || Array.isArray(given)) throw new ToolInputError('arguments must be an object');
  const { properties, required = [] } = tool.inputSchema;
  for (const [key, value] of Object.entries(given)) {
    if (!Object.hasOwn(properties, key)) throw new ToolInputError(`${tool.name} takes no argument named ${key}`);
    const property = properties[key];
    if (property.type === 'integer') {
      if (!Number.isInteger(value) || value < property.minimum || value > property.maximum) {
        throw new ToolInputError(`${key} must be a non-negative integer no larger than ${property.maximum}`);
      }
    } else if (typeof value !== 'string' || value === '') {
      throw new ToolInputError(`${key} must be a non-empty string`);
    }
  }
  for (const key of required) {
    if (!Object.hasOwn(given, key)) throw new ToolInputError(`${tool.name} needs the ${key} argument`);
  }
  return given;
}

function policyDecision(state, statementClass, args) {
  const policy = {
    failure: state.failure,
    write: state.write,
    environments: new Map([...state.environments].map(([name, served]) => [name, served.binding])),
    closed: state.closed,
  };
  try {
    return decide(policy, statementClass, args);
  } catch (error) {
    if (error instanceof ToolInputError) throw error;
    throw Object.assign(new ToolInputError('the policy check failed, so the call was refused', { code: 'policy-error' }), { cause: error });
  }
}

/** @param {readonly ToolEntry[]} entries In tools/list order. */
export function createToolRegistry(entries) {
  const byName = new Map();
  for (const { definition, statementClass, handler } of entries) {
    const name = definition?.name;
    if (typeof name !== 'string' || name === '') throw new TypeError('a tool entry has no definition name');
    if (byName.has(name)) throw new TypeError(`the tool ${name} has two entries`);
    if (!STATEMENT_CLASSES.includes(statementClass)) throw new TypeError(`the tool ${name} has no statement class`);
    if (typeof handler !== 'function') throw new TypeError(`the tool ${name} has no handler`);
    checkAnnotations(name, statementClass, definition);
    byName.set(name, Object.freeze({ definition: deepFreeze(definition), statementClass, handler }));
  }
  const tools = Object.freeze([...byName.values()].map((entry) => entry.definition));

  return Object.freeze({
    tools,
    has: (name) => byName.has(name),
    /**
     * @param {ServerState} state
     * @param {{ signal?: AbortSignal, startedAt?: number }} [context]
     */
    async call(state, name, args, { signal, startedAt } = {}) {
      const entry = byName.get(name);
      if (!entry) throw new ToolInputError(`unknown tool ${name}`);
      if (entry.statementClass === 'config') {
        const checked = checkArguments(entry.definition, args);
        if (state.config === undefined) throw new ToolInputError('this server reads no config file, so there is none to change', { code: 'config-invalid' });
        return entry.handler({ args: checked, config: state.config });
      }
      if (state.failure !== undefined) throw new ToolInputError(state.failure, { code: 'config-invalid' });
      if (entry.statementClass === 'registration') return entry.handler({ environments: state.environments, closed: state.closed, config: state.config });
      if (entry.statementClass === 'write' && state.invalid !== undefined) throw new ToolInputError(state.invalid, { code: 'config-invalid' });
      if (entry.statementClass === 'write' && !state.write) {
        throw new ToolInputError(WRITE_NOT_OPTED_IN, { code: 'write-not-opted-in' });
      }
      const checked = checkArguments(entry.definition, args);
      const { environment, database } = policyDecision(state, entry.statementClass, checked);
      const { binding, executor, writeExecutor } = state.environments.get(environment);
      try {
        return await entry.handler({ executor, writeExecutor, binding, database, args: checked, signal, startedAt });
      } catch (error) {
        if (typeof error === 'object' && error !== null && error.environment === undefined && !Object.isFrozen(error)) error.environment = environment;
        throw error;
      }
    },
  });
}
