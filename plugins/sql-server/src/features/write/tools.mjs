import { randomUUID } from 'node:crypto';
import { PREVIEW_TOKEN_LIFETIME_MS } from '../../kernel/config/defaults.mjs';
import { WRITE_MAX_ROWS_CEILING } from '../../kernel/config/semantics.mjs';
import { OutcomeError } from '../../kernel/policy/outcomes.mjs';
import { ToolInputError } from '../../kernel/policy/refusals.mjs';
import { REQUIRES_USER_INTERACTION, databaseProperty, environmentProperty, nonEmptyString, schemaProperty } from '../../kernel/policy/tool-registry.mjs';
import { createPreviewTokens } from './preview-token.mjs';
import {
  BEFORE_IMAGE_VAR,
  COMMIT_BATCH,
  DESCRIBE_TARGET_COLUMNS,
  GUARD_REFUSALS,
  MAX_DESCRIBE_COLUMNS,
  PREVIEW_CASCADES,
  PREVIEW_TRIGGERS,
  ROLLBACK_BATCH,
  VERDICT_MARKER_COLUMN,
  beforeImageColumns,
  beforeImageMarkerColumn,
  writeBatch,
  writeBatchWithBeforeImage,
} from './sql.mjs';
import { prepareBeforeImageCapture, prepareWrite } from './statement.mjs';

const expectedRowsProperty = (description) => ({ type: 'integer', minimum: 0, maximum: WRITE_MAX_ROWS_CEILING, description });

/** The process's preview tokens: preview_write issues them and write takes them. */
const PREVIEW_TOKENS = createPreviewTokens();

const nowOf = (clock) => clock?.now() ?? Date.now();

/** The checked statement with the server's row bound, or the refusal. */
function prepared(binding, sql, expectedRows) {
  const verdict = prepareWrite(sql, { expectedRows });
  if (!verdict.ok) {
    throw new ToolInputError(`the write reject list refused the statement: ${verdict.reason}`, { code: 'statement-refused', environment: binding.environment });
  }
  return verdict;
}

/** Whether a write of expectedRows rows needs a preview token on this binding. */
const needsToken = (binding, expectedRows) => binding.write?.confirmAbove !== undefined && expectedRows > binding.write.confirmAbove;

/** acceptedClients is a heuristic: the client reports its own name. */
function acceptClient({ environment, acceptedClients }, client) {
  if (acceptedClients === undefined || (client !== undefined && acceptedClients.includes(client))) return;
  throw new ToolInputError(
    `environment ${environment} takes writes only from the clients its acceptedClients lists, and this client ${client === undefined ? 'reported no name' : 'is not listed'}`,
    { code: 'client-not-accepted', environment },
  );
}

/** Refuses a write that needs a preview token and names none; spends nothing. */
function requireToken(binding, args) {
  if (!needsToken(binding, args.expectedRows) || args.previewToken !== undefined) return;
  throw new ToolInputError(`environment ${binding.environment} asks for a preview token for a write above ${binding.write.confirmAbove} rows (write.confirmAbove)`, {
    code: 'preview-token-required',
    environment: binding.environment,
  });
}

/** Spends the preview token; run only once every check before send has passed, so a refused write keeps it. */
function takeToken(binding, database, args, now) {
  const { environment } = binding;
  if (!needsToken(binding, args.expectedRows)) return;
  const verdict = PREVIEW_TOKENS.take(args.previewToken, { environment, database, sql: args.sql, expectedRows: args.expectedRows }, { now });
  if (verdict === 'expired') throw new ToolInputError('the preview token is past its lifetime', { code: 'preview-token-expired', environment });
  if (verdict !== 'ok') {
    throw new ToolInputError('the preview token is not one issued for this environment, database, sql and expectedRows, or it was used', {
      code: 'preview-token-mismatch',
      environment,
    });
  }
}

/** Writes the pending record before anything is sent; a sink that cannot record refuses the write. */
async function openRecord(audit, fields) {
  try {
    return (await audit.pending(fields)).id;
  } catch (error) {
    if (error?.pendingId !== undefined) await audit.outcome({ pendingId: error.pendingId, outcome: 'failed-before-send' }).catch(() => {});
    throw new ToolInputError(`the audit sink could not record the write, so nothing was sent: ${error?.message ?? 'unknown failure'}`, {
      code: 'audit-unavailable',
      environment: fields.environment,
    });
  }
}

/** @returns {Promise<boolean>} false when the sink could not record the outcome. */
async function closeRecord(audit, pendingId, fields) {
  if (audit === undefined) return true;
  try {
    await audit.outcome({ pendingId, ...fields });
    return true;
  } catch {
    return false;
  }
}

/** @type {import('../../kernel/policy/tool-registry.mjs').ToolEntry[]} */
export const WRITE_TOOLS = [
  {
    definition: {
      name: 'preview_write',
      title: 'Preview what a write to a table sets off',
      description:
        'Lists the triggers on one table and the foreign keys whose ON DELETE or ON UPDATE action cascades from it, ' +
        'with the triggers on each table a cascade reaches. Run it before write and show it to the person approving: ' +
        "the write's row-count check counts only the target table's rows. It lists only what this registration's read login can see. " +
        "Given the write's sql and expectedRows as well, it checks the statement and, when the environment's write.confirmAbove asks for one, " +
        'returns a previewToken that write takes once, for that environment, database, sql and expectedRows.',
      inputSchema: {
        type: 'object',
        additionalProperties: false,
        required: ['name'],
        properties: {
          environment: environmentProperty,
          database: databaseProperty,
          schema: schemaProperty,
          name: nonEmptyString('The table the write targets.'),
          sql: nonEmptyString('The write statement, exactly as write will be given it; with expectedRows.'),
          expectedRows: expectedRowsProperty('The expectedRows write will be given; with sql.'),
        },
      },
      annotations: { readOnlyHint: true },
    },
    statementClass: 'read',
    handler: async ({ executor, binding, database, args, signal, startedAt, clock }) => {
      if ((args.sql === undefined) !== (args.expectedRows === undefined)) throw new ToolInputError('preview_write takes sql and expectedRows together, or neither');
      if (args.sql !== undefined) prepared(binding, args.sql, args.expectedRows);
      const request = { database, name: args.name, ...(args.schema === undefined ? {} : { schema: args.schema }) };
      const preview = await executor.previewWrite(request, { signal, startedAt });
      const { maxRows, previewTokenLifetimeMs = PREVIEW_TOKEN_LIFETIME_MS } = binding.write ?? {};
      if (args.sql === undefined || !needsToken(binding, args.expectedRows) || (maxRows !== undefined && args.expectedRows > maxRows)) return preview;
      const { environment } = binding;
      const previewToken = PREVIEW_TOKENS.issue({ environment, database, sql: args.sql, expectedRows: args.expectedRows }, { now: nowOf(clock), lifetimeMs: previewTokenLifetimeMs });
      return { ...preview, previewToken };
    },
  },
  {
    definition: {
      name: 'write',
      title: 'Run one approved write',
      description:
        'Runs one INSERT, UPDATE, DELETE or MERGE, optionally led by WITH. The server bounds the statement to one target row more than expectedRows, ' +
        'runs it in a transaction, and commits only when it affected exactly expectedRows rows; a MERGE counts the rows of all its actions together. ' +
        'A person approves every call unless the registration opted out for local environments only. ' +
        'Refused unless this registration was started with --write and a write login. ' +
        'Returns outcome committed and rowCount, or an error whose code is the outcome: rolled-back-count-mismatch names both counts, ' +
        'unknown means the batch was sent and whether it committed is not known, so read the table before trying again. ' +
        'An OUTPUT clause, a TOP on the statement, a batch and SELECT ... INTO are refused, and so is any write while the database has an enabled ' +
        "INSTEAD OF trigger for the statement's action, and a write without approval while the server has a linked server. " +
        "A write to an environment that is not local needs the config's audit directory, " +
        'and any write is refused when its audit record cannot be written before it is sent. ' +
        "Rows that triggers and cascades change are not counted. Above the environment's write.confirmAbove it needs the previewToken from preview_write.",
      inputSchema: {
        type: 'object',
        additionalProperties: false,
        required: ['sql', 'expectedRows'],
        properties: {
          sql: nonEmptyString('The write statement to run.'),
          expectedRows: expectedRowsProperty('How many rows of the target table the statement must affect for the write to commit.'),
          environment: environmentProperty,
          database: databaseProperty,
          previewToken: nonEmptyString("The token preview_write returned for this sql and expectedRows, when the environment's write.confirmAbove asks for one."),
        },
      },
      annotations: { destructiveHint: true },
      _meta: { [REQUIRES_USER_INTERACTION]: true },
    },
    statementClass: 'write',
    handler: async ({ writeExecutor, binding, database, args, signal, startedAt, client, audit, clock, unapproved = false }) => {
      const { environment } = binding;
      const statement = prepared(binding, args.sql, args.expectedRows);
      acceptClient(binding, client);
      requireToken(binding, args);
      if (audit === undefined && !binding.local) {
        throw new ToolInputError(`environment ${environment} does not declare local true, so its writes need an audit directory (audit.dir), and the config names none`, {
          code: 'audit-unavailable',
          environment,
        });
      }
      const sql = statement.terminated ? statement.statement : `${statement.statement}\n;`;
      const capturePlan = audit?.beforeImage !== undefined ? prepareBeforeImageCapture(sql, statement.kind) : undefined;
      const callId = randomUUID();
      const pendingId =
        audit === undefined
          ? undefined
          : await openRecord(audit, {
              callId,
              environment,
              database,
              tool: 'write',
              statementKind: statement.kind,
              statementText: args.sql,
              keepText: Boolean(binding.audit?.keepText),
              expectedRows: args.expectedRows,
              ...(binding.expect === undefined ? {} : { serverIdentity: { ...binding.expect } }),
            });
      try {
        takeToken(binding, database, args, nowOf(clock));
      } catch (error) {
        await closeRecord(audit, pendingId, { outcome: 'failed-before-send' });
        throw error;
      }
      const beforeImage =
        capturePlan === undefined || pendingId === undefined
          ? undefined
          : {
              ...capturePlan,
              save: ({ columns, rows, actions }) =>
                audit.beforeImage({
                  pendingId,
                  callId,
                  environment,
                  database,
                  statementKind: statement.kind,
                  columns,
                  rows,
                  ...(actions === undefined ? {} : { actions }),
                }),
            };
      let result;
      try {
        result = await writeExecutor.write(
          { database, sql, expectedRows: args.expectedRows, kind: statement.kind, unapproved, ...(beforeImage === undefined ? {} : { beforeImage }) },
          { signal, startedAt },
        );
      } catch (error) {
        const cancelled = Boolean(error?.cancelled);
        await closeRecord(audit, pendingId, cancelled ? { outcome: 'failed-before-send', cancelled } : { outcome: 'unknown' });
        throw error;
      }
      const recorded = await closeRecord(audit, pendingId, {
        outcome: result.outcome,
        ...(result.rowCount === undefined ? {} : { actualRows: result.rowCount }),
        ...(result.beforeImage === undefined ? {} : { beforeImage: result.beforeImage, beforeImageRows: result.beforeImageRows }),
      });
      if (result.beforeImage !== undefined) void audit?.pruneBeforeImages?.({ daily: true }).catch(() => undefined);
      if (result.outcome === 'committed') return { committed: true, outcome: 'committed', rowCount: result.rowCount, ...(recorded ? {} : { auditFailed: true }) };
      if (!recorded) result.error.auditFailed = true;
      throw result.error;
    },
  },
];

const toObjects = ({ columns, rows }) => rows.map((row) => Object.fromEntries(columns.map((column, i) => [column, row[i]])));
const NO_ROWS = Object.freeze({ columns: [], rows: [], truncated: false });
const displayName = (schema, name) => (schema === undefined ? name : `${schema}.${name}`);

/** @param {import('../../kernel/session/session.mjs').Session} session */
export const previewOperations = (session) => ({
  async previewWrite({ database, schema, name }, { signal, startedAt } = {}) {
    const params = { schema, name };
    const sets = await session.run(database, [
      { sql: PREVIEW_CASCADES, params },
      { sql: PREVIEW_TRIGGERS, params },
    ], { signal, startedAt });
    const [reached, triggers] = [sets[0] ?? NO_ROWS, sets[1] ?? NO_ROWS];
    const tables = toObjects(reached);
    const target = tables.find((row) => row.depth === 0);
    if (target === undefined) {
      throw Object.assign(new Error(`${database} has no table named ${displayName(schema, name)} that this login can see`), { outcome: 'server-error' });
    }
    return {
      table: target.table,
      cascades: tables.filter((row) => row.depth > 0),
      triggers: toObjects(triggers),
      truncated: sets.some((set) => set.truncated),
    };
  },
});

const isTrue = (value) => value === 1 || (typeof value === 'boolean' && value);
const unknown = (message, cause) => new OutcomeError(`${message}, so whether the write committed is not known`, { code: 'unknown', sent: true, cause });
const isVerdictColumns = (columns) =>
  Array.isArray(columns) &&
  columns.length === 3 &&
  columns[0] === 'matched' &&
  columns[1] === 'affected' &&
  columns[2] === VERDICT_MARKER_COLUMN;

/** What each guard refusal tells the caller; the guards throw before BEGIN TRANSACTION, so nothing changed. */
const REFUSED = new Map([
  [GUARD_REFUSALS.insteadOf, "the database has an enabled INSTEAD OF trigger for the statement's action, which could run in place of it, so the server cannot bound the write; nothing changed"],
  [GUARD_REFUSALS.linkedServer, 'the server has a linked server, so a write that runs without approval is refused; nothing changed. Run it from a registration without --no-approval'],
]);

/** The guard refusal a write batch error is, matched by number and exact text, or undefined. */
const guardRefusal = (error, writeStatementIndex = 0) =>
  [...REFUSED].find(([{ number, text }]) => error.statement === writeStatementIndex && error.outcome === 'server-error' && error.number === number && error.message === text)?.[1];

/**
 * The outcome of a write that did not commit, from where it stopped: before the write batch was
 * sent, at one of the write batch's guards (refused), or anywhere after (unknown). A server error
 * inside the write batch stays unknown: a trigger can commit before the error ends the batch.
 */
function failed(error, { writeStatementIndex = 0, saved } = {}) {
  const imageFields = saved === undefined ? {} : { beforeImage: saved.file, beforeImageRows: saved.rowCount };
  if (!error?.sent) {
    if (error instanceof OutcomeError) return { outcome: error.code, error };
    return { outcome: 'failed-before-send', error: new OutcomeError(`nothing was sent: ${error?.message}`, { code: 'failed-before-send', cause: error }) };
  }
  const refused = guardRefusal(error, writeStatementIndex);
  if (refused !== undefined) return { outcome: 'refused', error: new OutcomeError(refused, { code: 'refused', sent: true }) };
  return { outcome: 'unknown', ...imageFields, error: unknown(`the write was sent and then failed: ${error.message}`, error) };
}

/** Extracts target columns, rows, and optional MERGE actions from the marker-tagged before-image set. */
function extractCapturedRows(capturedSet, fallbackColumns, withAction) {
  const unmarkedColumns = capturedSet.columns.slice(1);
  const unmarkedRows = capturedSet.rows.map((row) => row.slice(1));
  if (!withAction) {
    return {
      columns: unmarkedColumns.length ? unmarkedColumns : fallbackColumns.map(({ name }) => name),
      rows: unmarkedRows,
    };
  }
  const hasActionCol = unmarkedColumns.length > fallbackColumns.length;
  return {
    columns: hasActionCol ? unmarkedColumns.slice(1) : fallbackColumns.map(({ name }) => name),
    rows: hasActionCol ? unmarkedRows.map((row) => row.slice(1)) : unmarkedRows,
    actions: hasActionCol ? unmarkedRows.map((row) => row[0]) : [],
  };
}

/** @param {import('../../kernel/session/session.mjs').Session} session */
export const writeOperations = (session) => ({
  /**
   * Sends the write batch, then COMMIT as its own round trip, on one connection. When `beforeImage`
   * is supplied, describes the target columns first, captures pre-write rows into a table variable
   * inside the write batch, persists and fsyncs the before-image before COMMIT, and rolls back if
   * persistence fails. Resolves with the outcome, an OutcomeError beside every outcome but
   * committed; rejects only for a cancel before send.
   */
  async write({ database, sql, expectedRows, kind, unapproved = false, beforeImage }, { signal, startedAt } = {}) {
    if (beforeImage === undefined) {
      let sets;
      try {
        sets = await session.run(database, [{ sql: writeBatch(sql, expectedRows, kind, { unapproved }), batch: true }, { sql: COMMIT_BATCH, batch: true }], {
          signal,
          startedAt,
          holdAfterSend: true,
        });
      } catch (error) {
        if (error?.cancelled) throw error;
        return failed(error);
      }
      const [verdictSet, commitSet] = sets;
      if (verdictSet.truncated) return { outcome: 'unknown', error: unknown('the write batch returned more rows than the row cap, so its verdict was not read') };
      const verdict = verdictSet.rows.at(-1);
      const committed = commitSet?.rows.at(-1)?.[0];
      if (verdict?.length !== 2 || committed === undefined) return { outcome: 'unknown', error: unknown('the write batch returned no verdict') };
      const affected = Number(verdict[1]);
      if (isTrue(verdict[0]) && isTrue(committed)) return { outcome: 'committed', rowCount: affected };
      if (!isTrue(verdict[0]) && !isTrue(committed)) {
        const message = `rolled back: the statement affected ${affected} rows, not the expected ${expectedRows}`;
        return { outcome: 'rolled-back-count-mismatch', rowCount: affected, error: new OutcomeError(message, { code: 'rolled-back-count-mismatch', sent: true }) };
      }
      return { outcome: 'unknown', error: unknown('the verdict and the COMMIT round trip disagree') };
    }

    let describedColumns = [];
    let markerCol = '';
    /** @type {{ file: string, rowCount: number } | undefined} */
    let saved;
    /** @type {unknown} */
    let saveError;
    let rolledBackForSave = false;
    let captureMissing = false;
    let sets;
    try {
      sets = await session.run(
        database,
        [
          {
            sql: DESCRIBE_TARGET_COLUMNS,
            params: { tsql: beforeImage.probeSql },
            batch: false,
            rowLimit: MAX_DESCRIBE_COLUMNS,
            trackSent: false,
          },
          {
            hashText: sql,
            resolve(previous) {
              const described = beforeImageColumns(previous[0]?.rows);
              if (!described.ok) {
                throw new OutcomeError(described.reason, { code: described.outcome, sent: false });
              }
              describedColumns = described.columns;
              markerCol = beforeImageMarkerColumn(describedColumns);
              const statementWithOutput = beforeImage.outputSql(BEFORE_IMAGE_VAR);
              return {
                sql: writeBatchWithBeforeImage(statementWithOutput, expectedRows, kind, describedColumns, { unapproved }),
                batch: true,
                multiSet: true,
                keepSet: (columns) => columns[0] === markerCol || isVerdictColumns(columns),
                rowLimit: expectedRows + 2,
                trackSent: true,
              };
            },
          },
          {
            async resolve(previous) {
              const writeResult = previous[1];
              const resultSets = writeResult?.sets ?? [];
              const verdictIndex = resultSets.findLastIndex((set) => isVerdictColumns(set.columns));
              const verdict = verdictIndex >= 0 ? resultSets[verdictIndex].rows.at(-1) : undefined;
              if (verdict?.length !== 3) return { sql: ROLLBACK_BATCH, batch: true };
              if (!isTrue(verdict[0])) return { sql: COMMIT_BATCH, batch: true };
              const candidate = verdictIndex > 0 ? resultSets[verdictIndex - 1] : undefined;
              if (candidate?.columns[0] !== markerCol) {
                captureMissing = true;
                return { sql: ROLLBACK_BATCH, batch: true };
              }
              const captured = extractCapturedRows(candidate, describedColumns, beforeImage.withAction);
              try {
                saved = await beforeImage.save(captured);
              } catch (error) {
                saveError = error;
                rolledBackForSave = true;
                return { sql: ROLLBACK_BATCH, batch: true };
              }
              return { sql: COMMIT_BATCH, batch: true };
            },
          },
        ],
        { signal, startedAt, holdAfterSend: true },
      );
    } catch (error) {
      if (error?.cancelled) throw error;
      return failed(error, { writeStatementIndex: 1, saved });
    }

    if (sets[0]?.truncated) {
      return {
        outcome: 'refused',
        error: new OutcomeError(`cannot capture before-images: the target has more than ${MAX_DESCRIBE_COLUMNS} columns; nothing was sent`, {
          code: 'refused',
          sent: false,
        }),
      };
    }
    const writeResult = sets[1];
    const finalizeSet = sets[2];
    if (writeResult?.truncated) return { outcome: 'unknown', error: unknown('the write batch returned more rows than the row cap, so its verdict was not read') };
    const resultSets = writeResult?.sets ?? [];
    const verdictIndex = resultSets.findLastIndex((set) => isVerdictColumns(set.columns));
    const verdict = verdictIndex >= 0 ? resultSets[verdictIndex].rows.at(-1) : undefined;
    const finalized = finalizeSet?.rows.at(-1)?.[0];
    if (captureMissing) {
      if (isTrue(finalized)) {
        return {
          outcome: 'audit-unavailable',
          error: new ToolInputError('the write batch returned no before-image result set, so the write was rolled back', { code: 'audit-unavailable' }),
        };
      }
      return { outcome: 'unknown', error: unknown('the write batch returned no before-image result set and whether the rollback finished is not known') };
    }
    if (rolledBackForSave) {
      if (isTrue(finalized)) {
        return {
          outcome: 'audit-unavailable',
          error: new ToolInputError(`the before-image could not be saved, so the write was rolled back: ${saveError?.message ?? 'unknown failure'}`, {
            code: 'audit-unavailable',
          }),
        };
      }
      return { outcome: 'unknown', error: unknown('saving the before-image failed and whether the rollback finished is not known', saveError) };
    }
    if (verdict?.length !== 3 || finalized === undefined) return { outcome: 'unknown', ...(saved ? { beforeImage: saved.file, beforeImageRows: saved.rowCount } : {}), error: unknown('the write batch returned no verdict') };
    const affected = Number(verdict[1]);
    if (isTrue(verdict[0]) && isTrue(finalized)) {
      return { outcome: 'committed', rowCount: affected, ...(saved ? { beforeImage: saved.file, beforeImageRows: saved.rowCount } : {}) };
    }
    if (!isTrue(verdict[0]) && !isTrue(finalized)) {
      const message = `rolled back: the statement affected ${affected} rows, not the expected ${expectedRows}`;
      return { outcome: 'rolled-back-count-mismatch', rowCount: affected, error: new OutcomeError(message, { code: 'rolled-back-count-mismatch', sent: true }) };
    }
    return { outcome: 'unknown', ...(saved ? { beforeImage: saved.file, beforeImageRows: saved.rowCount } : {}), error: unknown('the verdict and the COMMIT round trip disagree') };
  },
});
