/**
 * The fields a StatsSink line may carry, never SQL text. A `name` is an identifier or a string the
 * config's environment-name pattern admits, of at most 64 characters; a number must be finite. The
 * sink stamps `time` and `pid`.
 */
export const STATS_FIELDS = Object.freeze({
  client: 'name',
  tool: 'name',
  environment: 'name',
  outcome: 'name',
  durationMs: 'number',
  rows: 'number',
  truncated: 'boolean',
  inFlight: 'number',
  poolsOpen: 'number',
});

const NAME = /^(?:[A-Za-z_][A-Za-z0-9_]*|[a-z0-9][a-z0-9-]*)$/u;
const MAX_NAME_LENGTH = 64;

function allowed(type, value) {
  if (type === 'name') return typeof value === 'string' && value.length <= MAX_NAME_LENGTH && NAME.test(value);
  return typeof value === type && (type !== 'number' || Number.isFinite(value));
}

/** Keeps the allow-listed fields of the allowed form and drops everything else; never throws. */
export function statsRecord(fields) {
  const record = {};
  if (typeof fields === 'object' && fields !== null && !Array.isArray(fields)) {
    for (const [key, type] of Object.entries(STATS_FIELDS)) {
      if (Object.hasOwn(fields, key) && allowed(type, fields[key])) record[key] = fields[key];
    }
  }
  return Object.freeze(record);
}
