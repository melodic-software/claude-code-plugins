import { withDefaultLimits } from '../../kernel/config/defaults.mjs';
import { MAX_RESULT_SIZE_CHARS, RESULT_SIZE_CHARS_LIMIT, databaseProperty, environmentProperty, nonEmptyString, schemaProperty } from '../../kernel/policy/tool-registry.mjs';
import {
  DESCRIBE_COLUMNS,
  DESCRIBE_INDEXES,
  DESCRIBE_KEYS,
  LIST_OBJECTS,
  LIST_SCHEMAS,
  PREVIEW_CASCADES,
  PREVIEW_TRIGGERS,
} from './sql.mjs';

const withSchema = (request, schema) => (schema === undefined ? request : { ...request, schema });

/** @param {import('../../kernel/config/registration.mjs').BoundEnvironment} binding */
const describeEnvironment = (binding) => ({
  environment: binding.environment,
  databases: [...binding.databases],
  defaultDatabase: binding.defaultDatabase ?? null,
  readMode: binding.readMode,
  local: binding.local,
  expect: binding.expect === undefined ? null : { serverName: binding.expect.serverName, engineEdition: binding.expect.engineEdition ?? null },
  read: { validate: binding.read.validate },
  write: {
    enabled: binding.write !== undefined && binding.write.mode !== 'off',
    mode: binding.write?.mode ?? null,
    maxRows: binding.write?.maxRows ?? null,
  },
  scripts: { mode: 'off' },
  limits: withDefaultLimits(binding.limits),
});

/** @type {import('../../kernel/policy/tool-registry.mjs').ToolEntry} */
export const DESCRIBE_ENVIRONMENTS = {
  definition: {
    name: 'describe_environments',
    title: 'Describe the environments this registration serves',
    description:
      'Lists each environment in this registration\'s allow-list with its database names and patterns, its default database, ' +
      'its read mode, whether it is local and its reads are checked by the reject list, its write and script modes, ' +
      'and the limits in force. It reaches no database. Pass one of these names as environment to the other tools.',
    inputSchema: { type: 'object', additionalProperties: false, properties: {} },
    annotations: { readOnlyHint: true },
  },
  statementClass: 'registration',
  handler: async ({ environments }) => ({
    environments: [...environments.values()].map(({ binding }) => describeEnvironment(binding)),
  }),
};

/** @type {import('../../kernel/policy/tool-registry.mjs').ToolEntry[]} */
export const DISCOVERY_TOOLS = [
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
    handler: async ({ executor, database, args }) => executor.listObjects(withSchema({ database }, args.schema)),
  },
  {
    definition: {
      name: 'describe_object',
      title: 'Describe a table or view',
      description:
        "Describes the columns, keys and indexes of one table or view. Without schema it looks in the login's default schema. " +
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
    handler: async ({ executor, database, args }) => executor.describeObject(withSchema({ database, name: args.name }, args.schema)),
  },
  {
    definition: {
      name: 'preview_write',
      title: 'Preview what a write to a table sets off',
      description:
        'Lists the triggers on one table and the foreign keys whose ON DELETE or ON UPDATE action cascades from it, ' +
        'with the triggers on each table a cascade reaches. Run it before write and show it to the person approving: ' +
        "the write's row-count check counts only the target table's rows. It lists only what this registration's read login can see.",
      inputSchema: {
        type: 'object',
        additionalProperties: false,
        required: ['name'],
        properties: {
          environment: environmentProperty,
          database: databaseProperty,
          schema: schemaProperty,
          name: nonEmptyString('The table the write targets.'),
        },
      },
      annotations: { readOnlyHint: true },
    },
    statementClass: 'read',
    handler: async ({ executor, database, args }) => executor.previewWrite(withSchema({ database, name: args.name }, args.schema)),
  },
];

const toObjects = ({ columns, rows }) => rows.map((row) => Object.fromEntries(columns.map((column, i) => [column, row[i]])));

const NO_ROWS = Object.freeze({ columns: [], rows: [], truncated: false });
const padSets = (sets, count) => Array.from({ length: count }, (_, i) => sets[i] ?? NO_ROWS);
const anyTruncated = (sets) => sets.some((set) => set.truncated);
const displayName = (schema, name) => (schema === undefined ? name : `${schema}.${name}`);

/** @param {import('../../kernel/session/session.mjs').Session} session */
export const discoveryOperations = (session) => ({
  async listObjects({ database, schema }) {
    const params = { schema };
    const sets = await session.run(database, [
      { sql: LIST_SCHEMAS, params },
      { sql: LIST_OBJECTS, params },
    ]);
    const [schemas, objects] = padSets(sets, 2);
    return {
      schemas: toObjects(schemas).map((row) => row.schema),
      objects: toObjects(objects),
      truncated: anyTruncated(sets),
    };
  },

  async describeObject({ database, schema, name }) {
    const params = { schema, name };
    const sets = await session.run(database, [
      { sql: DESCRIBE_COLUMNS, params },
      { sql: DESCRIBE_KEYS, params },
      { sql: DESCRIBE_INDEXES, params },
    ]);
    const [columns, keys, indexes] = padSets(sets, 3);
    if (columns.rows.length === 0) {
      throw new Error(`${database} has no table or view named ${displayName(schema, name)} that this login can see`);
    }
    return {
      columns: toObjects(columns),
      keys: toObjects(keys),
      indexes: toObjects(indexes),
      truncated: anyTruncated(sets),
    };
  },

  async previewWrite({ database, schema, name }) {
    const params = { schema, name };
    const sets = await session.run(database, [
      { sql: PREVIEW_CASCADES, params },
      { sql: PREVIEW_TRIGGERS, params },
    ]);
    const [reached, triggers] = padSets(sets, 2);
    const tables = toObjects(reached);
    const target = tables.find((row) => row.depth === 0);
    if (target === undefined) {
      throw new Error(`${database} has no table named ${displayName(schema, name)} that this login can see`);
    }
    return {
      table: target.table,
      cascades: tables.filter((row) => row.depth > 0),
      triggers: toObjects(triggers),
      truncated: anyTruncated(sets),
    };
  },
});
