/**
 * The fields a StatsSink line may carry, by `typeof`; never SQL text. The sink stamps `time` and
 * `pid`. A number must be finite.
 */
export const STATS_FIELDS = Object.freeze({
  client: 'string',
  tool: 'string',
  environment: 'string',
  outcome: 'string',
  durationMs: 'number',
  rows: 'number',
  truncated: 'boolean',
  inFlight: 'number',
  poolsOpen: 'number',
});

const allowed = (type, value) => typeof value === type && (type !== 'number' || Number.isFinite(value));

/** Keeps the allow-listed fields of the allowed type and drops everything else; never throws. */
export function statsRecord(fields) {
  const record = {};
  if (typeof fields === 'object' && fields !== null && !Array.isArray(fields)) {
    for (const [key, type] of Object.entries(STATS_FIELDS)) {
      if (Object.hasOwn(fields, key) && allowed(type, fields[key])) record[key] = fields[key];
    }
  }
  return Object.freeze(record);
}
