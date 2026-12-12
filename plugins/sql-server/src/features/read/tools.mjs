import { effectiveSettings } from '../../kernel/config/defaults.mjs';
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
    handler: async ({ executor, binding, database, args, signal, startedAt }) => {
      let { sql } = args;
      const { maxStatementChars } = binding.limits;
      if (maxStatementChars !== undefined && sql.length > maxStatementChars) {
        throw new ToolInputError(`the statement holds ${sql.length} characters, more than limits.maxStatementChars (${maxStatementChars})`, {
          code: 'statement-too-long',
          environment: binding.environment,
        });
      }
      if (binding.read.validate) {
        const verdict = checkStatement(sql);
        if (!verdict.ok) {
          throw new ToolInputError(`the reject list refused the statement: ${verdict.reason}`, {
            code: 'statement-refused',
            environment: binding.environment,
          });
        }
        sql = appendQueryHints(sql, binding.limits);
      }
      const { maxResultChars } = effectiveSettings(binding).limits;
      const result = await executor.query({ database, sql }, { signal, startedAt, maxChars: maxResultChars });
      return result.truncated && result.truncatedBy === undefined ? { ...result, truncatedBy: 'rows' } : result;
    },
  },
];

/** The offset just past the last character of code that is not a semicolon: comments and trailing blanks fall after it. */
function codeEnd(sql) {
  let end = 0;
  let i = 0;
  while (i < sql.length) {
    const c = sql[i];
    if (c === '-' && sql[i + 1] === '-') {
      const stop = sql.slice(i).search(/[\r\n]/u);
      i = stop === -1 ? sql.length : i + stop;
    } else if (c === '/' && sql[i + 1] === '*') {
      let depth = 1;
      i += 2;
      while (i < sql.length && depth > 0) {
        if (sql.startsWith('/*', i)) {
          depth += 1;
          i += 2;
        } else if (sql.startsWith('*/', i)) {
          depth -= 1;
          i += 2;
        } else i += 1;
      }
    } else if (c === "'" || c === '[' || c === '"') {
      const close = c === '[' ? ']' : c;
      let j = i + 1;
      while (j < sql.length && !(sql[j] === close && sql[j + 1] !== close)) j += sql[j] === close ? 2 : 1;
      i = j + 1;
      end = i;
    } else {
      if (!/[\s;]/u.test(c)) end = i + 1;
      i += 1;
    }
  }
  return end;
}

/**
 * The statement with the environment's limits.maxDop and limits.maxGrantPercent appended as an
 * OPTION clause on a line of its own, after any trailing semicolons and comments are cut;
 * unchanged when neither is set.
 */
export function appendQueryHints(sql, { maxDop, maxGrantPercent } = {}) {
  const hints = [
    ...(maxDop === undefined ? [] : [`MAXDOP ${maxDop}`]),
    ...(maxGrantPercent === undefined ? [] : [`MAX_GRANT_PERCENT = ${maxGrantPercent}`]),
  ];
  if (hints.length === 0) return sql;
  return `${sql.slice(0, codeEnd(sql))}\nOPTION (${hints.join(', ')})`;
}

const MAX_ROW_COUNT_DIGITS = '9'.repeat(16);

/** @param {import('../../kernel/session/session.mjs').Session} session */
export const readOperations = (session) => ({
  async query({ database, sql }, { signal, startedAt, maxChars } = {}) {
    const charBound =
      maxChars === undefined
        ? undefined
        : {
            max: maxChars,
            envelope: (columns) =>
              JSON.stringify({ columns, rows: [], rowCount: Number(MAX_ROW_COUNT_DIGITS), truncated: true, truncatedBy: 'chars' }).length,
          };
    const [result] = await session.run(database, [{ sql }], { signal, startedAt, charBound });
    return {
      columns: result.columns,
      rows: result.rows,
      rowCount: result.rows.length,
      truncated: result.truncated,
      ...(result.truncatedBy === 'chars' ? { truncatedBy: 'chars' } : {}),
    };
  },
});
