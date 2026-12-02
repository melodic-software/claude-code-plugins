import { ToolInputError } from '../../kernel/policy/refusals.mjs';
import { MAX_RESULT_SIZE_CHARS, RESULT_SIZE_CHARS_LIMIT, databaseProperty, environmentProperty, nonEmptyString } from '../../kernel/policy/tool-registry.mjs';
import { checkStatement } from './statement.mjs';

/** @type {import('../../kernel/policy/tool-registry.mjs').ToolEntry[]} */
export const READ_TOOLS = [
  {
    definition: {
      name: 'query',
      title: 'Run one read query',
      description:
        'Runs one read statement: a single SELECT, optionally led by WITH. Any other statement, a batch, ' +
        'SELECT ... INTO, an OPTION clause, OPENROWSET, OPENQUERY, OPENDATASOURCE, lock-holding table hints, ' +
        'character-conversion calls (CHAR, NCHAR and ASCII outside a type), the HOST_NAME and USER_NAME calls, ' +
        'and @@ globals other than @@SERVERNAME, @@VERSION and @@SPID are refused. ' +
        "Returns columns, rows, rowCount and truncated: rows stop at the environment's row cap with truncated true, " +
        "and a call that runs past the environment's request timeout is cancelled and returns an error. " +
        'describe_environments gives the limits in force.',
      inputSchema: {
        type: 'object',
        additionalProperties: false,
        required: ['sql'],
        properties: {
          sql: nonEmptyString('The SELECT statement to run.'),
          environment: environmentProperty,
          database: databaseProperty,
        },
      },
      annotations: { readOnlyHint: true },
      _meta: { [MAX_RESULT_SIZE_CHARS]: RESULT_SIZE_CHARS_LIMIT },
    },
    statementClass: 'read',
    handler: async ({ executor, binding, database, args }) => {
      if (binding.read.validate) {
        const verdict = checkStatement(args.sql);
        if (!verdict.ok) {
          throw new ToolInputError(`the reject list refused the statement: ${verdict.reason}`, {
            code: 'statement-refused',
            environment: binding.environment,
          });
        }
      }
      return executor.query({ database, sql: args.sql });
    },
  },
];

/** @param {import('../../kernel/session/session.mjs').Session} session */
export const readOperations = (session) => ({
  async query({ database, sql }) {
    const [result] = await session.run(database, [{ sql }]);
    return { columns: result.columns, rows: result.rows, rowCount: result.rows.length, truncated: result.truncated };
  },
});
