import { tokenize } from '../policy/statement.mjs';

/**
 * The records an AuditSink writes, shared by row writes and scripts. A record holds only the
 * allow-listed fields below; the sink stamps `time`, `pid` and the pending `id`, and stores the
 * digest of `statementShape(statementText)` in place of the text unless `keepText` is true.
 *
 * `expectedRows` and `actualRows` describe the statement's own target rows: the server's
 * `TOP (expectedRows + 1)` bounds only those. Rows a trigger or a cascading foreign key writes are
 * not bounded by it; the write path accounts for them through a catalog read of the target's
 * enabled triggers and cascading foreign keys before the write, which is not built here.
 */

const LITERAL_PLACEHOLDERS = { string: '?string', number: '?number' };

/**
 * The statement with every string, number and binary literal replaced by a fixed placeholder and
 * comments and spacing dropped, so its digest identifies the shape and cannot be searched back to
 * a literal value. Text the lexer cannot read becomes one fixed marker.
 */
export function statementShape(text) {
  let tokens;
  try {
    tokens = tokenize(String(text));
  } catch {
    return JSON.stringify(['unlexable']);
  }
  return JSON.stringify(tokens.map(({ kind, value }) => [kind, LITERAL_PLACEHOLDERS[kind] ?? value]));
}

const isString = (value) => typeof value === 'string';
const isNonEmptyString = (value) => isString(value) && value !== '';
const isCount = (value) => Number.isInteger(value) && value >= 0;
const isBoolean = (value) => typeof value === 'boolean';
const isPlainObject = (value) => typeof value === 'object' && value !== null && !Array.isArray(value);
const hasOnly = (value, keys) => Object.keys(value).every((key) => keys.includes(key));

const LOWER_NAME = /^[a-z][a-z0-9_]*$/u;
const UPPER_WORD = /^[A-Z][A-Z_]*$/u;
const KEBAB = /^[a-z][a-z0-9]*(?:-[a-z0-9]+)*$/u;

const isServerIdentity = (value) =>
  isPlainObject(value) &&
  hasOnly(value, ['serverName', 'engineEdition']) &&
  (value.serverName !== undefined || value.engineEdition !== undefined) &&
  (value.serverName === undefined || isString(value.serverName)) &&
  (value.engineEdition === undefined || Number.isInteger(value.engineEdition));

const isSqlError = (value) =>
  isPlainObject(value) &&
  hasOnly(value, ['number', 'state', 'class']) &&
  ['number', 'state', 'class'].every((key) => Number.isInteger(value[key]));

const PENDING_FIELDS = {
  callId: { test: isNonEmptyString, required: true },
  environment: { test: isString, required: true },
  database: { test: isString, required: true },
  tool: { test: (value) => isString(value) && LOWER_NAME.test(value), required: true },
  statementKind: { test: (value) => isString(value) && UPPER_WORD.test(value), required: true },
  statementText: { test: isString, required: true },
  keepText: { test: isBoolean, fallback: false },
  expectedRows: { test: isCount },
  serverIdentity: { test: isServerIdentity },
  dryRunId: { test: isNonEmptyString },
};

const OUTCOME_FIELDS = {
  pendingId: { test: isNonEmptyString, required: true },
  outcome: { test: (value) => isString(value) && KEBAB.test(value), required: true },
  actualRows: { test: isCount },
  sqlError: { test: isSqlError },
  cancelled: { test: isBoolean, fallback: false },
  beforeImage: { test: isNonEmptyString },
  beforeImageRows: { test: isCount },
};

const BEFORE_IMAGE_KINDS = new Set(['UPDATE', 'DELETE', 'MERGE']);
const BEFORE_IMAGE_ACTIONS = new Set(['UPDATE', 'DELETE']);
const SAFE_ID = /^[A-Za-z0-9_-]+$/u;
const isStringArray = (value) => Array.isArray(value) && value.every(isString);
const isRowMatrix = (value) => Array.isArray(value) && value.every(Array.isArray);
const isActionList = (value) => Array.isArray(value) && value.every((action) => BEFORE_IMAGE_ACTIONS.has(action));

const BEFORE_IMAGE_FIELDS = {
  pendingId: { test: (value) => isNonEmptyString(value) && SAFE_ID.test(value), required: true },
  callId: { test: isNonEmptyString, required: true },
  environment: { test: isString, required: true },
  database: { test: isString, required: true },
  statementKind: { test: (value) => isString(value) && BEFORE_IMAGE_KINDS.has(value), required: true },
  columns: { test: isStringArray, required: true },
  rows: { test: isRowMatrix, required: true },
  actions: { test: isActionList },
};

function build(kind, schema, fields) {
  if (!isPlainObject(fields)) throw new TypeError(`an audit ${kind} record must be an object`);
  for (const key of Object.keys(fields)) {
    if (!Object.hasOwn(schema, key)) throw new TypeError(`an audit ${kind} record has no field "${key}"`);
  }
  const record = {};
  for (const [key, { test, required, fallback }] of Object.entries(schema)) {
    const value = fields[key];
    if (value === undefined) {
      if (required) throw new TypeError(`an audit ${kind} record needs the field "${key}"`);
      if (fallback !== undefined) record[key] = fallback;
      continue;
    }
    if (!test(value)) throw new TypeError(`the audit ${kind} record field "${key}" has the wrong type or form`);
    record[key] = isPlainObject(value) ? Object.freeze({ ...value }) : value;
  }
  return Object.freeze(record);
}

/** The record written and synced before a statement is sent. */
export const pendingRecord = (fields) => build('pending', PENDING_FIELDS, fields);

/** The record that closes a pending record; `outcome` is a kebab-case outcome code. */
export const outcomeRecord = (fields) => build('outcome', OUTCOME_FIELDS, fields);

/** The pre-write rows captured for an UPDATE, DELETE or MERGE, linked to its pending record. */
export function beforeImageRecord(fields) {
  const record = build('before-image', BEFORE_IMAGE_FIELDS, fields);
  if (record.actions !== undefined && record.actions.length !== record.rows.length) {
    throw new TypeError('the audit before-image record field "actions" must match the row count');
  }
  return record;
}

const TEXT_DROPPED_FIELDS = {
  environment: { test: isString, required: true },
  flag: { test: (value) => value === 'keepText' || value === 'scripts.keepText', required: true },
  configFingerprint: { test: (value) => isString(value) && /^sha256:[0-9a-f]{64}$/u.test(value), required: true },
};

/** A config change in force that turned one of an environment's audit text flags off. */
export const textDroppedRecord = (fields) => build('text-dropped', TEXT_DROPPED_FIELDS, fields);

/**
 * The audit sink cannot record; the message names the cause class and the directory, never a
 * record value. `pendingId` is set when a pending line was written before the failure, so the
 * caller can close it with an outcome.
 */
export class AuditUnavailableError extends Error {
  /**
   * @param {'missing directory' | 'unresolvable path' | 'inside a refused root' | 'symbolic link' | 'protect failed' | 'write failed' | 'fsync failed' | 'read failed'} causeClass
   * @param {string} dir
   * @param {{ cause?: unknown, pendingId?: string }} [options]
   */
  constructor(causeClass, dir, { cause, pendingId } = {}) {
    super(`the audit directory ${dir} cannot record: ${causeClass}`, cause === undefined ? undefined : { cause });
    this.name = 'AuditUnavailableError';
    this.code = 'audit-unavailable';
    this.causeClass = causeClass;
    if (pendingId !== undefined) this.pendingId = pendingId;
  }
}
