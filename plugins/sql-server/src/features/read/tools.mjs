import { ToolInputError } from '../../kernel/policy/refusals.mjs';
import { databaseProperty, nonEmptyString } from '../../kernel/policy/tool-registry.mjs';
import { checkStatement } from './statement.mjs';

/** @type {import('../../kernel/policy/tool-registry.mjs').ToolEntry[]} */
export const READ_TOOLS = [
  {
    definition: {
      name: 'query',
      title: 'Run one read query',
      description:
        'Runs one read statement: a single SELECT, optionally led by WITH. Any other statement, a batch, ' +
        'SELECT ... INTO, an OPTION clause, OPENROWSET, OPENQUERY, OPENDATASOURCE and lock-holding table hints are refused. ' +
        'Returns columns, rows, rowCount and truncated: rows stop at the registration row cap (1,000 by default) with truncated true, ' +
        'and a call that runs past the request timeout (30 seconds by default) is cancelled and returns an error.',
      inputSchema: {
        type: 'object',
        additionalProperties: false,
        required: ['sql'],
        properties: {
          sql: nonEmptyString('The SELECT statement to run.'),
          database: databaseProperty,
        },
      },
    },
    statementClass: 'read',
    handler: async ({ executor, database, args }) => {
      const verdict = checkStatement(args.sql);
      if (!verdict.ok) throw new ToolInputError(`the reject list refused the statement: ${verdict.reason}`);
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
