import { OutcomeError } from '../../kernel/policy/outcomes.mjs';
import { buildSignature, compareSignatures } from './signature.mjs';
import {
  calledProcedures,
  commitCount,
  createdProcedures,
  moduleTransactionControl,
  potentialServerTriggerEvents,
  validateServerTriggerEvents,
} from './statement.mjs';

/**
 * The transaction levels the runner keeps under a script beyond its COMMIT words: it opens this
 * many plus one per COMMIT, so no COMMIT the script runs, whichever BEGIN TRAN it skipped, can
 * end the runner's outermost transaction.
 */
export const RUNNER_LEVELS = 2;

/** Object types a called name may resolve to that hold no SQL definition the module check can read. */
const UNREADABLE_TYPES = ['PC', 'X', 'SN', 'RF', 'FS'];

/** The refusal the pre-check throws before any transaction opens, matched by number and exact text. */
export const LINKED_SERVER_REFUSAL = Object.freeze({
  number: 51011,
  text: 'the server has a linked server, and a script that runs without approval may not run where one could be reached',
});

/** The pre-check refuses a login that may not read every module definition, since a hidden module escapes the module check. */
export const VIEW_DEFINITION_REFUSAL = Object.freeze({
  number: 51012,
  text: 'the write login lacks VIEW DEFINITION on the database, so the module check cannot read every trigger and procedure',
});

/**
 * The pre-check refuses a login that may not read the server-level triggers, since one fires on the
 * script's DDL; Azure SQL Database (engine edition 5) has none.
 */
export const SERVER_TRIGGER_REFUSAL = Object.freeze({
  number: 51013,
  text: 'the write login lacks VIEW ANY DEFINITION on the server, so the module check cannot read every server-level trigger',
});

/** Server-level triggers and their subscribed events, read through sp_executesql so the batch still compiles where the views do not exist. */
const SERVER_TRIGGERS =
  "IF SERVERPROPERTY('EngineEdition') <> 5 EXEC sys.sp_executesql N'SELECT N''S'', t.name, t.type, m.definition, e.type_desc, e.event_group_type " +
  "FROM sys.server_triggers AS t LEFT JOIN sys.server_sql_modules AS m ON m.object_id = t.object_id LEFT JOIN sys.server_trigger_events AS e ON e.object_id = t.object_id';";

const DMV_READING =
  'SELECT dt.database_id, dt.database_transaction_log_record_count, dt.database_transaction_log_bytes_used ' +
  'FROM sys.dm_tran_session_transactions AS st JOIN sys.dm_tran_database_transactions AS dt ON dt.transaction_id = st.transaction_id ' +
  'WHERE st.session_id = @@SPID;';

/**
 * The request sent before the first script batch and after every one: it sets the session state
 * the runner relies on again (a script's own SET could have changed it), then reads @@TRANCOUNT
 * and this session's log record counts per database.
 * @param {number} lockTimeoutMs
 */
export const probeBatch = (lockTimeoutMs) =>
  `SET XACT_ABORT ON; SET IMPLICIT_TRANSACTIONS OFF; SET LOCK_TIMEOUT ${lockTimeoutMs};\nSELECT @@TRANCOUNT AS trancount;\n${DMV_READING}`;

/**
 * A module-check request: the first request of a run refuses a run without approval while the
 * server has a linked server, refuses a login without VIEW DEFINITION or, where the server has
 * server-level triggers, VIEW ANY DEFINITION, lists every server-level trigger and its subscribed
 * events (kind S), and lists every database trigger (kind T); every request lists each object of
 * a procedure-like type whose name matches one it is given, in any schema (kind C). A definition
 * with no row in sys.sql_modules (CLR, synonym, extended, or encrypted) comes back NULL.
 * @param {number} procedures How many upper-cased names the request takes, as @p0, @p1, ...
 * @param {{ unapproved?: boolean, first?: boolean }} [options]
 */
export function precheckBatch(procedures, { unapproved = false, first = true } = {}) {
  const { number, text } = LINKED_SERVER_REFUSAL;
  const names = Array.from({ length: procedures }, (_, i) => `@p${i}`);
  const called =
    "SELECT N'C', o.name, o.type, m.definition FROM sys.objects AS o LEFT JOIN sys.sql_modules AS m ON m.object_id = o.object_id " +
    `WHERE o.type IN ('P', 'FN', ${UNREADABLE_TYPES.map((type) => `'${type}'`).join(', ')}) AND UPPER(o.name) IN (${names.join(', ')})`;
  return [
    ...(first && unapproved ? [`IF EXISTS (SELECT 1 FROM sys.servers WHERE server_id <> 0) THROW ${number}, N'${text}', 1;`] : []),
    ...(first ? [`IF HAS_PERMS_BY_NAME(DB_NAME(), 'DATABASE', 'VIEW DEFINITION') <> 1 THROW ${VIEW_DEFINITION_REFUSAL.number}, N'${VIEW_DEFINITION_REFUSAL.text}', 1;`] : []),
    ...(first
      ? [
          `IF SERVERPROPERTY('EngineEdition') <> 5 AND HAS_PERMS_BY_NAME(NULL, NULL, 'VIEW ANY DEFINITION') <> 1 THROW ${SERVER_TRIGGER_REFUSAL.number}, N'${SERVER_TRIGGER_REFUSAL.text}', 1;`,
          SERVER_TRIGGERS,
        ]
      : []),
    ...(first ? ["SELECT N'T', t.name, t.type, m.definition FROM sys.triggers AS t LEFT JOIN sys.sql_modules AS m ON m.object_id = t.object_id"] : []),
    ...(names.length === 0 ? [] : [first ? `UNION ALL ${called}` : called]),
    ';',
  ].join('\n');
}

const moduleRefusal = (reason) =>
  new OutcomeError(`${reason}, so the module check refused the script before it ran`, {
    code: 'refused',
    sent: true,
  });

const isReadableDefinition = (definition) => typeof definition === 'string' && definition.trim() !== '';

const moduleLabel = (kind, name) => {
  const objectKind = kind === 'S' ? 'server trigger' : kind === 'T' ? 'trigger' : 'procedure';
  return name === null || name === undefined || String(name).trim() === '' ? objectKind : `${objectKind} ${name}`;
};

function groupServerTriggers(rows) {
  const triggers = new Map();
  for (const [kind, name, type, definition, typeDesc, eventGroupType] of rows) {
    if (kind !== 'S') continue;
    const key = String(name ?? '');
    let entry = triggers.get(key);
    if (entry === undefined) {
      entry = { name, type, definition, events: [] };
      triggers.set(key, entry);
    } else if (!isReadableDefinition(entry.definition) && isReadableDefinition(definition)) {
      entry.definition = definition;
    }
    entry.events.push({ typeDesc, eventGroupType });
  }
  return [...triggers.values()];
}

function checkUnreadableServerTriggers(unreadableTriggers, texts) {
  if (unreadableTriggers.length === 0) return;
  for (const text of texts) {
    const analysis = potentialServerTriggerEvents(text);
    if (analysis.unreadable) {
      const labels = unreadableTriggers.map((trigger) => moduleLabel('S', trigger.name)).join(', ');
      throw moduleRefusal(`${labels} have a definition this login cannot read and an unreadable batch or module could fire them`);
    }
    for (const trigger of unreadableTriggers) {
      const matched = trigger.events.filter((event) => analysis.events.has(event));
      if (matched.length > 0) {
        const label = moduleLabel('S', trigger.name);
        throw moduleRefusal(`${label} has a definition this login cannot read and may fire on ${matched.join(', ')}`);
      }
    }
  }
}

/**
 * The module check: reads every trigger and every procedure the script calls, then every
 * procedure those call, until no new name appears, and refuses the run when any holds
 * transaction control, when an unreadable server trigger subscribes to unmodeled events or an
 * event the script or a reachable module could fire, or when a called name is not a SQL module
 * in the database and the script does not create it.
 * @returns {Promise<void>}
 */
async function checkModules(lease, batches, { unapproved, timeoutMs }) {
  const created = new Set(createdProcedures(batches));
  let names = calledProcedures(batches);
  const seen = new Set(names);
  const unreadableServerTriggers = [];
  for (let first = true; first || names.length > 0; first = false) {
    const rows = [];
    await lease.request(precheckBatch(names.length, { unapproved, first }), {
      statement: true,
      params: Object.fromEntries(names.map((name, i) => [`p${i}`, name])),
      onRow: (values) => rows.push(values),
      timeoutMs,
    });
    const found = new Set();
    const next = new Set();
    const newDefinitions = [];
    const inspectReadable = (kind, name, definition) => {
      const control = moduleTransactionControl(definition);
      if (control !== undefined) throw moduleRefusal(`${moduleLabel(kind, name)} holds its own transaction control (${control})`);
      newDefinitions.push(definition);
      for (const called of calledProcedures([{ text: definition }], { strict: false })) if (!seen.has(called)) next.add(called);
    };
    for (const trigger of groupServerTriggers(rows)) {
      if (isReadableDefinition(trigger.definition)) {
        inspectReadable('S', trigger.name, trigger.definition);
      } else {
        const verdict = validateServerTriggerEvents(trigger.events);
        if (!verdict.ok) {
          throw moduleRefusal(`${moduleLabel('S', trigger.name)} has a definition this login cannot read (${verdict.reason})`);
        }
        unreadableServerTriggers.push({ name: trigger.name, events: verdict.events });
      }
    }
    for (const [kind, name, type, definition] of rows) {
      if (kind === 'S') continue;
      if (kind === 'C') found.add(String(name).toUpperCase());
      if (kind === 'C' && UNREADABLE_TYPES.includes(String(type).trim())) {
        throw moduleRefusal(`${moduleLabel(kind, name)} is a synonym, a CLR or extended procedure, or another module with no SQL definition to read`);
      }
      inspectReadable(kind, name, definition);
    }
    const missing = names.filter((name) => !found.has(name) && !created.has(name));
    if (missing.length > 0) {
      const label = missing.length === 1 ? `procedure ${missing[0]} is` : `procedures ${missing.join(', ')} are`;
      throw moduleRefusal(`${label} not a module in this database (a missing, system, temporary or other-database name) and the script does not create it`);
    }
    checkUnreadableServerTriggers(unreadableServerTriggers, first ? [...batches.map((batch) => batch.text), ...newDefinitions] : newDefinitions);
    names = [...next].sort();
    for (const name of names) seen.add(name);
  }
}

/** A failure once a script batch was sent: whatever happened, whether anything persisted is not known. */
const unknown = (message, cause) =>
  new OutcomeError(`${message}, so whether the script changed anything is not known; read the database before running it again`, {
    code: 'unknown',
    sent: true,
    cause,
    timedOut: cause?.timedOut === true,
  });

/**
 * A failure before any script batch was sent: the guard's linked-server refusal is `refused`,
 * any other is the session's own outcome or failed-before-send.
 */
function beforeSend(error) {
  if (error?.number === LINKED_SERVER_REFUSAL.number && error?.message === LINKED_SERVER_REFUSAL.text) {
    return new OutcomeError('the server has a linked server, so a script that runs without approval is refused; nothing was sent', { code: 'refused', sent: true });
  }
  for (const guard of [VIEW_DEFINITION_REFUSAL, SERVER_TRIGGER_REFUSAL]) {
    if (error?.number === guard.number && error?.message === guard.text) {
      return new OutcomeError(`${guard.text}; the script was refused and nothing was sent`, { code: 'refused', sent: true });
    }
  }
  if (error instanceof OutcomeError) return error;
  return new OutcomeError(`no script batch was sent: ${error?.message}`, { code: 'failed-before-send', cause: error });
}

/**
 * @typedef {{ batchTimeoutMs: number, totalMs: number, lockTimeoutMs: number }} ScriptLimits
 * @typedef {{ text: string }} ScriptBatch
 */

/** @param {import('../../kernel/session/session.mjs').Session} session */
export const scriptOperations = (session) => ({
  /**
   * Runs the script's batches on one connection inside RUNNER_LEVELS transaction levels plus one
   * per COMMIT word, each batch its own request, with a probe after each one. A dry run always rolls back; a commit
   * compares its signature with the dry run's and sends COMMIT as its own round trip only when
   * they match. The connection is discarded at the end, so no transaction outlives the call.
   *
   * @param {{ database: string, batches: ScriptBatch[], limits: ScriptLimits, clock: { monotonic: () => number },
   *   dry?: object, unapproved?: boolean }} run dry: the dry run's signature, for a commit.
   * @param {{ signal?: AbortSignal, startedAt?: number }} [options]
   * @returns {Promise<{ outcome: 'rolled-back' | 'committed', signature: object, advisory?: object[] }>}
   */
  async runScript({ database, batches, limits, clock, dry, unapproved = false }, { signal, startedAt } = {}) {
    const began = clock.monotonic();
    const remaining = () => limits.totalMs - (clock.monotonic() - began);
    let lease;
    try {
      lease = await session.lease(database, { signal, startedAt });
    } catch (error) {
      throw beforeSend(error);
    }
    let scriptSent = false;
    const levels = RUNNER_LEVELS + commitCount(batches);
    try {
      await checkModules(lease, batches, { unapproved, timeoutMs: limits.batchTimeoutMs });
      await lease.request(Array(levels).fill('BEGIN TRANSACTION;').join(' '), { timeoutMs: limits.batchTimeoutMs });
      const probe = async () => {
        const reading = { trancount: undefined, rows: [] };
        let set = 0;
        await lease.request(probeBatch(limits.lockTimeoutMs), {
          onColumns: () => {
            set += 1;
          },
          onRow: (values) => {
            if (set === 1) reading.trancount = Number(values[0]);
            else reading.rows.push({ databaseId: values[0], records: values[1], bytes: values[2] });
          },
          timeoutMs: Math.min(limits.batchTimeoutMs, Math.max(remaining(), 0)),
        });
        return reading;
      };
      const baseline = await probe();
      if (baseline.trancount !== levels) throw new Error(`the runner's transaction levels did not open (@@TRANCOUNT ${baseline.trancount})`);
      const observed = [];
      let last = baseline;
      for (const [index, { text }] of batches.entries()) {
        const left = remaining();
        if (left <= 0) throw Object.assign(new Error(`the script ran past scripts.limits.totalMs before batch ${index + 1}`), { timedOut: true });
        const resultSets = [];
        scriptSent = true;
        await lease.request(text, {
          onColumns: (columns) => resultSets.push({ columns: [...columns], rowCount: 0 }),
          onRow: () => {
            if (resultSets.length > 0) resultSets.at(-1).rowCount += 1;
          },
          timeoutMs: Math.min(limits.batchTimeoutMs, left),
        });
        last = await probe();
        if (!(last.trancount >= levels)) {
          throw new Error(`batch ${index + 1} left @@TRANCOUNT at ${last.trancount}, below the runner's ${levels} levels`);
        }
        observed.push({ after: last.rows, completed: true, resultSets });
      }
      if (last.trancount !== levels) throw new Error(`the script left @@TRANCOUNT at ${last.trancount}, not the runner's ${levels} levels`);
      const signature = buildSignature({ baseline: baseline.rows, batches: observed });
      const rollBack = async () => {
        await lease.request('IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;', { timeoutMs: limits.batchTimeoutMs });
        const done = await probe();
        if (done.trancount !== 0) throw new Error(`ROLLBACK left @@TRANCOUNT at ${done.trancount}`);
      };
      if (dry === undefined) {
        await rollBack();
        return { outcome: 'rolled-back', signature };
      }
      const verdict = compareSignatures(dry, signature);
      if (!verdict.match) {
        await rollBack();
        const both = JSON.stringify({ differences: verdict.differences, dry, commit: signature });
        throw new OutcomeError(`rolled back: the script's effect signature differs from its dry run's; run the dry run again. Signatures: ${both}`, {
          code: 'rolled-back-signature-mismatch',
          sent: true,
        });
      }
      await lease.request(Array(levels).fill('COMMIT TRANSACTION;').join(' '), { timeoutMs: limits.batchTimeoutMs });
      const committed = await probe();
      if (committed.trancount !== 0) throw new Error(`COMMIT left @@TRANCOUNT at ${committed.trancount}`);
      return { outcome: 'committed', signature, advisory: verdict.advisory };
    } catch (error) {
      await lease.abort();
      if (error instanceof OutcomeError && (error.code === 'rolled-back-signature-mismatch' || error.code === 'refused')) throw error;
      if (!scriptSent) throw beforeSend(error);
      const cause = error?.timedOut === true ? `a time limit ran out and the request was cancelled (${error?.message})` : error?.message;
      throw unknown(`the script failed after a batch was sent: ${cause}`, error);
    } finally {
      await lease.release();
    }
  },
});
