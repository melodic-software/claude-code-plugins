import { ToolInputError } from '../../kernel/policy/refusals.mjs';
import { REQUIRES_USER_INTERACTION, databaseProperty, environmentProperty, nonEmptyString } from '../../kernel/policy/tool-registry.mjs';
import { checkWriteStatement } from './statement.mjs';

const MAX_INT = 2_147_483_647;

/** @type {import('../../kernel/policy/tool-registry.mjs').ToolEntry[]} */
export const WRITE_TOOLS = [
  {
    definition: {
      name: 'write',
      title: 'Run one approved write',
      description:
        'Runs one INSERT, UPDATE, DELETE or MERGE, optionally led by WITH, in one batch that commits only when the ' +
        'statement affects exactly expectedRows rows and rolls back otherwise. A person approves every call. ' +
        'Refused unless this registration was started with --write and a write login. ' +
        'Returns committed and rowCount; a rollback on a row-count mismatch is an error naming both counts. ' +
        'An OUTPUT clause, a batch and SELECT ... INTO are refused. After a timeout, or when a trigger returns more rows than the row cap, ' +
        'whether it committed is not known: read the table before trying again.',
      inputSchema: {
        type: 'object',
        additionalProperties: false,
        required: ['sql', 'expectedRows'],
        properties: {
          sql: nonEmptyString('The write statement to run.'),
          expectedRows: {
            type: 'integer',
            minimum: 0,
            maximum: MAX_INT,
            description: 'How many rows of the target table the statement must affect for the batch to commit.',
          },
          environment: environmentProperty,
          database: databaseProperty,
        },
      },
      annotations: { destructiveHint: true },
      _meta: { [REQUIRES_USER_INTERACTION]: true },
    },
    statementClass: 'write',
    handler: async ({ writeExecutor, binding, database, args, signal, startedAt }) => {
      const verdict = checkWriteStatement(args.sql);
      if (!verdict.ok) {
        throw new ToolInputError(`the write reject list refused the statement: ${verdict.reason}`, {
          code: 'statement-refused',
          environment: binding.environment,
        });
      }
      const sql = verdict.terminated ? args.sql : `${args.sql}\n;`;
      return writeExecutor.write({ database, sql, expectedRows: args.expectedRows }, { signal, startedAt });
    },
  },
];

export function writeBatch(statement, expectedRows) {
  if (!Number.isInteger(expectedRows) || expectedRows < 0 || expectedRows > MAX_INT) {
    throw new Error(`expectedRows must be a non-negative integer no larger than ${MAX_INT}, not ${expectedRows}`);
  }
  return [
    'DECLARE @affected int;',
    'BEGIN TRANSACTION;',
    statement,
    'SET @affected = @@ROWCOUNT;',
    `IF @affected = ${expectedRows}`,
    'BEGIN COMMIT TRANSACTION; SELECT CAST(1 AS bit) AS [committed], @affected AS [affected]; END',
    'ELSE',
    'BEGIN ROLLBACK TRANSACTION; SELECT CAST(0 AS bit) AS [committed], @affected AS [affected]; END',
  ].join('\n');
}

/** @param {import('../../kernel/session/session.mjs').Session} session */
export const writeOperations = (session) => ({
  async write({ database, sql, expectedRows }, { signal, startedAt } = {}) {
    const unknown = 'whether it committed is not known; read the table before trying again';
    const afterSend = (message) => Object.assign(new Error(message), { outcomePending: true });
    let result;
    try {
      [result] = await session.run(database, [{ sql: writeBatch(sql, expectedRows) }], { signal, startedAt, holdAfterSend: true });
    } catch (error) {
      if (!error.sent) throw error;
      if (error.timedOut) throw afterSend(`${error.message}, so ${unknown}`);
      throw afterSend(error.message);
    }
    const verdict = result.truncated ? undefined : result.rows.at(-1);
    if (verdict === undefined || verdict.length !== 2) throw afterSend(`the write batch returned no verdict, so ${unknown}`);
    const [committed, affected] = verdict;
    if (!committed) {
      throw afterSend(`rolled back: the statement affected ${affected} rows, not the expected ${expectedRows}`);
    }
    return { committed: true, rowCount: affected };
  },
});
