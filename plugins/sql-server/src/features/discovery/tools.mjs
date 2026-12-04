import { effectiveSettings, scriptSettings } from '../../kernel/config/defaults.mjs';
import { MAX_RESULT_SIZE_CHARS, RESULT_SIZE_CHARS_LIMIT, databaseProperty, environmentProperty, nonEmptyString, schemaProperty } from '../../kernel/policy/tool-registry.mjs';
import { CallCancelled } from '../../kernel/session/pool-registry.mjs';
import { DATABASE_SCOPE, DESCRIBE_CANDIDATES, DESCRIBE_COLUMNS, DESCRIBE_INDEXES, DESCRIBE_KEYS, LIST_DATABASES, LIST_OBJECTS, LIST_SCHEMAS } from './sql.mjs';

const withSchema = (request, schema) => (schema === undefined ? request : { ...request, schema });

/** @param {import('../../kernel/config/registration.mjs').BoundEnvironment} binding */
const describeEnvironment = (binding) => ({
  environment: binding.environment,
  databases: [...binding.databases],
  defaultDatabase: binding.defaultDatabase ?? null,
  readMode: binding.readMode,
  local: binding.local,
  expect: binding.expect === undefined ? null : { serverName: binding.expect.serverName ?? null, engineEdition: binding.expect.engineEdition ?? null },
  read: { validate: binding.read.validate, ...(binding.read.reader === undefined ? {} : { reader: binding.read.reader }) },
  write: {
    enabled: binding.write !== undefined && binding.write.mode !== 'off',
    mode: binding.write?.mode ?? null,
    maxRows: binding.write?.maxRows ?? null,
  },
  scripts: describeScripts(binding),
  ...describeSettings(effectiveSettings(binding)),
});

/** The script mode in force, with the size cap and limits a script run gets when it is on. */
function describeScripts(binding) {
  const { mode, maxBytes, limits } = scriptSettings(binding);
  return mode === 'approve' ? { mode, maxBytes, limits: { ...limits } } : { mode };
}

/** The limits and connection settings in force; caFile is reported as set or not, never as a path. */
function describeSettings({ limits, connection }) {
  return {
    limits: {
      requestTimeoutMs: limits.requestTimeoutMs,
      wallClockMs: limits.wallClockMs,
      lockTimeoutMs: limits.lockTimeoutMs,
      rowCap: limits.rowCap,
      maxResultChars: limits.maxResultChars,
      deadlockPriority: limits.deadlockPriority,
      maxDop: limits.maxDop ?? null,
      maxGrantPercent: limits.maxGrantPercent ?? null,
      maxQueue: limits.maxQueue ?? null,
    },
    connection: {
      encrypt: connection.encrypt,
      trustServerCertificate: connection.trustServerCertificate,
      hostNameInCertificate: connection.hostNameInCertificate ?? null,
      caFile: connection.caFile !== undefined,
      connectTimeoutMs: connection.connectTimeoutMs,
      poolMax: connection.poolMax,
      idleTimeoutMs: connection.idleTimeoutMs,
      maxLifetimeMs: connection.maxLifetimeMs,
    },
  };
}

/** @type {import('../../kernel/policy/tool-registry.mjs').ToolEntry} */
export const DESCRIBE_ENVIRONMENTS = {
  definition: {
    name: 'describe_environments',
    title: 'Describe the environments this registration serves',
    description:
      'Lists each environment in this registration\'s allow-list with its database names and patterns, its default database, ' +
      'its read mode, whether it is local and its reads are checked by the reject list, its write and script modes, ' +
      'and the limits in force, with the fingerprint of the config in force, which apply_config takes unless a configHeld or configInvalid note names another. ' +
      'It reaches no database. Pass one of these names as environment to the other tools.',
    inputSchema: { type: 'object', additionalProperties: false, properties: {} },
    annotations: { readOnlyHint: true },
  },
  statementClass: 'registration',
  handler: async ({ environments, closed = new Map(), config }) => {
    const fingerprint = config?.fingerprint();
    return {
      environments: [...environments.values()].map(({ binding }) => describeEnvironment(binding)),
      ...(closed.size === 0 ? {} : { closed: [...closed].map(([environment, reason]) => ({ environment, reason })) }),
      ...(fingerprint === undefined ? {} : { fingerprint }),
    };
  },
};

/** @type {import('../../kernel/policy/tool-registry.mjs').ToolEntry[]} */
export const DISCOVERY_TOOLS = [
  {
    definition: {
      name: 'list_databases',
      title: 'List databases',
      description: 'Lists the allowed databases on its server.',
      inputSchema: { type: 'object', additionalProperties: false, properties: { environment: environmentProperty } },
      annotations: { readOnlyHint: true },
    },
    statementClass: 'read',
    handler: async ({ executor, binding, database, signal, startedAt }) => {
      const { names, complete, reason } = await executor.listDatabases({ database }, { signal, startedAt });
      return {
        databases: names.filter((name) => binding.allows(name)).sort(),
        complete,
        ...(reason === undefined ? {} : { reason }),
      };
    },
  },
  {
    definition: {
      name: 'list_objects',
      title: 'List schemas, tables and views',
      description:
        'Lists the schemas, tables and views in one database, or in one schema when schema is given, as far as this ' +
        "registration's read login can see. Returns schemas (names) and objects (schema, name, type), with truncated true " +
        'when a list stopped at the registration row cap. It returns no columns; describe_object gives those.',
      inputSchema: {
        type: 'object',
        additionalProperties: false,
        properties: {
          environment: environmentProperty,
          database: databaseProperty,
          schema: nonEmptyString('List only objects in this schema.'),
        },
      },
      annotations: { readOnlyHint: true },
      _meta: { [MAX_RESULT_SIZE_CHARS]: RESULT_SIZE_CHARS_LIMIT },
    },
    statementClass: 'read',
    handler: async ({ executor, database, args, signal, startedAt }) => executor.listObjects(withSchema({ database }, args.schema), { signal, startedAt }),
  },
  {
    definition: {
      name: 'describe_object',
      title: 'Describe a table or view',
      description:
        "Describes the columns, keys and indexes of one table or view. Without schema it looks in the login's default schema, " +
        'then in the one schema holding the name; a name in several schemas is an error naming them. ' +
        'Returns columns (name, type, maxLength, precision, scale, nullable, default), keys, indexes and truncated; ' +
        "a table or view this registration's read login cannot see is an error.",
      inputSchema: {
        type: 'object',
        additionalProperties: false,
        required: ['name'],
        properties: {
          environment: environmentProperty,
          database: databaseProperty,
          schema: schemaProperty,
          name: nonEmptyString('The table or view name.'),
        },
      },
      annotations: { readOnlyHint: true },
      _meta: { [MAX_RESULT_SIZE_CHARS]: RESULT_SIZE_CHARS_LIMIT },
    },
    statementClass: 'read',
    handler: async ({ executor, database, args, signal, startedAt }) =>
      executor.describeObject(withSchema({ database, name: args.name }, args.schema), { signal, startedAt }),
  },
];

const toObjects = ({ columns, rows }) => rows.map((row) => Object.fromEntries(columns.map((column, i) => [column, row[i]])));

const NO_ROWS = Object.freeze({ columns: [], rows: [], truncated: false });
const padSets = (sets, count) => Array.from({ length: count }, (_, i) => sets[i] ?? NO_ROWS);
const anyTruncated = (sets) => sets.some((set) => set.truncated);
/** The server answered, and its answer holds no such object. */
const notVisible = (message) => Object.assign(new Error(message), { outcome: 'server-error' });
const displayName = (schema, name) => (schema === undefined ? name : `${schema}.${name}`);

const AZURE_SQL_DATABASE = 5;
/**
 * Where an Azure SQL Database server lists its databases: a user database's sys.databases shows
 * only itself and master. A fixed name, never caller input, so the allow-list never needs to admit it.
 */
const SERVER_CATALOG = 'master';
const ROW_CAP_REASON = 'sys.databases holds more rows than limits.rowCap, so the list stops there';

/** @param {import('../../kernel/session/session.mjs').Session} session */
export const discoveryOperations = (session) => ({
  /**
   * Every database name sys.databases shows the read login, unfiltered: the caller applies the
   * allow-list. complete is false, with a reason, when the server may hold names it did not show.
   */
  async listDatabases({ database }, { signal, startedAt } = {}) {
    const [scope, local] = padSets(await session.run(database, [{ sql: DATABASE_SCOPE }, { sql: LIST_DATABASES }], { signal, startedAt }), 2);
    const [engineEdition, viewAnyDatabase] = scope.rows[0] ?? [];
    const shown = { names: toObjects(local).map((row) => row.name), truncated: anyTruncated([scope, local]) };
    const partial = (reason) => ({ names: shown.names, complete: false, reason });
    if (engineEdition !== AZURE_SQL_DATABASE) {
      if (shown.truncated) return partial(ROW_CAP_REASON);
      if (viewAnyDatabase !== 1) return partial('the read login lacks VIEW ANY DATABASE, so sys.databases shows only databases it owns or is in');
      return { names: shown.names, complete: true };
    }
    let server;
    try {
      [server] = padSets(await session.run(SERVER_CATALOG, [{ sql: LIST_DATABASES }], { signal, startedAt, refusalExpected: true }), 1);
    } catch (error) {
      if (error instanceof CallCancelled) throw error;
      const code = error?.outcome ?? error?.code ?? 'internal';
      return partial(`the read login cannot read master (${code}), so only what the default database shows is listed`);
    }
    const names = toObjects(server).map((row) => row.name);
    return server.truncated ? { names, complete: false, reason: ROW_CAP_REASON } : { names, complete: true };
  },

  async listObjects({ database, schema }, { signal, startedAt } = {}) {
    const params = { schema };
    const sets = await session.run(database, [
      { sql: LIST_SCHEMAS, params },
      { sql: LIST_OBJECTS, params },
    ], { signal, startedAt });
    const [schemas, objects] = padSets(sets, 2);
    return {
      schemas: toObjects(schemas).map((row) => row.schema),
      objects: toObjects(objects),
      truncated: anyTruncated(sets),
    };
  },

  async describeObject({ database, schema, name }, { signal, startedAt } = {}) {
    const params = { schema, name };
    const sets = await session.run(database, [
      { sql: DESCRIBE_COLUMNS, params },
      { sql: DESCRIBE_KEYS, params },
      { sql: DESCRIBE_INDEXES, params },
      { sql: DESCRIBE_CANDIDATES, params },
    ], { signal, startedAt });
    const [columns, keys, indexes, candidates] = padSets(sets, 4);
    if (columns.rows.length === 0) {
      const schemas = toObjects(candidates).map((row) => row.schema);
      if (schemas.length > 1) throw notVisible(`${database} has a table or view named ${name} in schemas ${schemas.join(', ')}; pass schema`);
      throw notVisible(`${database} has no table or view named ${displayName(schema, name)} that this login can see`);
    }
    return {
      columns: toObjects(columns),
      keys: toObjects(keys),
      indexes: toObjects(indexes),
      truncated: anyTruncated(sets),
    };
  },
});
