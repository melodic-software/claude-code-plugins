import { ToolInputError, WRITE_NOT_OPTED_IN } from './refusals.mjs';

/**
 * The executor runs every call against the database. A tool handler never
 * builds SQL for it beyond passing the agent's checked statement through.
 *
 * @typedef {object} Executor
 * @property {(request: { database: string, sql: string }) => Promise<object>} query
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
 * @typedef {object} ToolCall
 * @property {Executor} executor The read principal's executor.
 * @property {Executor} [writeExecutor] The write principal's executor, only on a registration that opted in to writes.
 * @property {string} database The allow-listed database the call runs in.
 * @property {Record<string, unknown>} args The arguments, checked against the tool's input schema.
 */

/**
 * @typedef {object} ToolEntry
 * @property {object} definition What tools/list returns for the tool.
 * @property {'read' | 'write'} statementClass A write tool is refused before any other check unless the registration opted in to writes.
 * @property {(call: ToolCall) => Promise<object>} handler
 */

export const REQUIRES_USER_INTERACTION = 'anthropic/requiresUserInteraction';

const STATEMENT_CLASSES = Object.freeze(['read', 'write']);

function deepFreeze(value) {
  if (typeof value === 'object' && value !== null) {
    Object.values(value).forEach(deepFreeze);
    Object.freeze(value);
  }
  return value;
}

export const nonEmptyString = (description) => ({ type: 'string', minLength: 1, description });

export const databaseProperty = nonEmptyString("A database from this registration's allow-list. Defaults to the first one.");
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

export function resolveDatabase(databases, requested) {
  if (requested === undefined) return databases[0];
  if (!databases.includes(requested)) {
    throw new ToolInputError(
      `database ${JSON.stringify(requested)} is not in this registration's allow-list: ${databases.join(', ')}`,
    );
  }
  return requested;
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
    byName.set(name, Object.freeze({ definition: deepFreeze(definition), statementClass, handler }));
  }
  const tools = Object.freeze([...byName.values()].map((entry) => entry.definition));

  return Object.freeze({
    tools,
    has: (name) => byName.has(name),
    /** @param {{ databases: readonly string[], executor: Executor, writeExecutor?: Executor }} binding */
    async call({ databases, executor, writeExecutor }, name, args) {
      const entry = byName.get(name);
      if (!entry) throw new ToolInputError(`unknown tool ${name}`);
      if (entry.statementClass === 'write' && !writeExecutor) throw new ToolInputError(WRITE_NOT_OPTED_IN);
      const checked = checkArguments(entry.definition, args);
      const database = resolveDatabase(databases, checked.database);
      return entry.handler({ executor, writeExecutor, database, args: checked });
    },
  });
}
