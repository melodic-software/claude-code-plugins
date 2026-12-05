import { describeEnvironment } from '../../kernel/config/describe.mjs';
import { MAX_RESULT_SIZE_CHARS, RESULT_SIZE_CHARS_LIMIT, databaseProperty, environmentProperty, nonEmptyString, schemaProperty } from '../../kernel/policy/tool-registry.mjs';
import { DATABASE_SCOPE, DESCRIBE_CANDIDATES, DESCRIBE_COLUMNS, DESCRIBE_INDEXES, DESCRIBE_KEYS, LIST_DATABASES, MASTER_SCOPE, listObjects, listSchemas } from './sql.mjs';

const withSchema = (request, schema) => (schema === undefined ? request : { ...request, schema });
const MAX_SCHEMAS = 50;
/** schema and schemas together, distinct, or undefined when neither is given. */
const schemaList = ({ schema, schemas }) => (schema === undefined && schemas === undefined ? undefined : [...new Set([...(schemas ?? []), ...(schema === undefined ? [] : [schema])])]);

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
        'Lists the schemas, tables and views the read login sees in one database, or in schema or schemas. ' +
        'Returns schemas and objects (schema, name, type), with truncated true when the row cap cut a list. ' +
        'No columns; describe_object gives those.',
      inputSchema: {
        type: 'object',
        additionalProperties: false,
        properties: {
          environment: environmentProperty,
          database: databaseProperty,
          schema: nonEmptyString('List only objects in this schema.'),
          schemas: {
            type: 'array',
            items: { type: 'string' },
            minItems: 1,
            maxItems: MAX_SCHEMAS,
          },
        },
      },
      annotations: { readOnlyHint: true },
      _meta: { [MAX_RESULT_SIZE_CHARS]: RESULT_SIZE_CHARS_LIMIT },
    },
    statementClass: 'read',
    handler: async ({ executor, database, args, signal, startedAt }) => {
      const schemas = schemaList(args);
      return executor.listObjects(schemas === undefined ? { database } : { database, schemas }, { signal, startedAt });
    },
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
const LACKS_VIEW_REASON =
  'the read login holds none of ALTER ANY DATABASE, VIEW ANY DATABASE or CREATE DATABASE in master, so sys.databases shows only databases it owns or is connected to';
const MASTER_GRANTS = ['createDatabase', 'dbo', 'dboSid', 'databaseManager', 'definitionReader'];
const LACKS_MASTER_REASON =
  'the read login is not dbo in master and holds neither CREATE DATABASE there nor ##MS_DatabaseManager## or ##MS_DefinitionReader## directly, so the list may leave some out';

/**
 * Who may see a database's row in sys.databases:
 * https://learn.microsoft.com/en-us/sql/relational-databases/system-catalog-views/sys-databases-transact-sql#permissions
 */
const judged = ({ names, truncated }, seesEvery, lacking) => {
  if (truncated) return { names, complete: false, reason: ROW_CAP_REASON };
  return seesEvery === 1 ? { names, complete: true } : { names, complete: false, reason: lacking };
};

/** The server refused the login to the database: a sign-in failure while connecting, as against any other failure. */
const refusedSignIn = (error) => error?.phase === 'connect' && error?.cause?.kind === 'login';

/** @param {import('../../kernel/session/session.mjs').Session} session */
export const discoveryOperations = (session) => ({
  /**
   * Every database name sys.databases shows the read login, unfiltered: the caller applies the
   * allow-list. complete is false, with a reason, when the server may hold names it did not show.
   */
  async listDatabases({ database }, { signal, startedAt } = {}) {
    const [scope, local] = padSets(await session.run(database, [{ sql: DATABASE_SCOPE }, { sql: LIST_DATABASES }], { signal, startedAt }), 2);
    const [engineEdition, seesEvery] = scope.rows[0] ?? [];
    const shown = { names: toObjects(local).map((row) => row.name), truncated: anyTruncated([scope, local]) };
    if (engineEdition !== AZURE_SQL_DATABASE) return judged(shown, seesEvery, LACKS_VIEW_REASON);
    let sets;
    try {
      sets = await session.run(SERVER_CATALOG, [{ sql: MASTER_SCOPE }, { sql: LIST_DATABASES }], { signal, startedAt, refusalExpected: true });
    } catch (error) {
      if (!refusedSignIn(error)) throw error;
      return { names: shown.names, complete: false, reason: 'the read login cannot sign in to master, so only what the default database shows is listed' };
    }
    const [masterScope, server] = padSets(sets, 2);
    const names = { names: toObjects(server).map((row) => row.name), truncated: anyTruncated([masterScope, server]) };
    const checks = toObjects(masterScope)[0] ?? {};
    const masterSeesEvery = MASTER_GRANTS.some((grant) => checks[grant] === 1) ? 1 : 0;
    const seen = Object.entries(checks).map(([check, value]) => `${check}=${value}`).join(', ');
    return judged(names, masterSeesEvery, `${LACKS_MASTER_REASON} (master checks: ${seen || 'no row'})`);
  },

  async listObjects({ database, schemas = [] }, { signal, startedAt } = {}) {
    const params = Object.fromEntries(schemas.map((name, i) => [`schema${i}`, name]));
    const sets = await session.run(database, [
      { sql: listSchemas(schemas.length), params },
      { sql: listObjects(schemas.length), params },
    ], { signal, startedAt });
    const [schemaSet, objects] = padSets(sets, 2);
    return {
      schemas: toObjects(schemaSet).map((row) => row.schema),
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
