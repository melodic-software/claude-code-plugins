export const DIFFERENCE_KINDS = Object.freeze(['batch-count', 'incomplete', 'records', 'result-sets']);

const TEMPDB = 2;

/**
 * @typedef {{ databaseId: number | string, records: number | string, bytes: number | string }} ReadingRow
 * @typedef {{ columns: string[], rowCount: number }} ResultSetShape
 * @typedef {{ completed: boolean, records: Record<string, number>, bytes: Record<string, number>,
 *   resultSets: ResultSetShape[] }} BatchSignature
 * @typedef {{ batches: BatchSignature[] }} Signature
 */

/** @param {unknown} value @param {string} name @returns {number} */
function count(value, name) {
  let number;
  if (typeof value === 'number') {
    if (!Number.isInteger(value)) throw new TypeError(`${name} must be an integer`);
    number = value;
  } else if (typeof value === 'string' && /^[0-9]+$/.test(value)) {
    number = Number(value);
  } else {
    throw new TypeError(`${name} must be a non-negative integer or a decimal integer string`);
  }
  if (number < 0 || !Number.isSafeInteger(number)) throw new RangeError(`${name} must be a non-negative safe integer`);
  return number;
}

/** @param {unknown} reading @returns {Map<number, { records: number, bytes: number }>} */
function readReading(reading) {
  if (!Array.isArray(reading)) throw new TypeError('a counter reading must be an array of rows');
  const rows = new Map();
  for (const row of reading) {
    if (row === null || typeof row !== 'object') throw new TypeError('a counter reading row must be an object');
    const databaseId = count(row.databaseId, 'databaseId');
    if (rows.has(databaseId)) throw new TypeError('a counter reading holds one row per databaseId');
    rows.set(databaseId, { records: count(row.records, 'records'), bytes: count(row.bytes, 'bytes') });
  }
  return rows;
}

/** @param {unknown} resultSets @returns {ResultSetShape[]} */
function readShapes(resultSets) {
  if (!Array.isArray(resultSets)) throw new TypeError('resultSets must be an array');
  return resultSets.map((set) => {
    const columns = set?.columns;
    if (!Array.isArray(columns) || !columns.every((column) => typeof column === 'string')) {
      throw new TypeError('a result set needs its column names as an array of strings');
    }
    return { columns: [...columns], rowCount: count(set.rowCount, 'rowCount') };
  });
}

/**
 * Effect signature of a script run: per batch, the log records each database gained (tempdb and
 * databases that gained none left out), the log bytes alongside them, whether the batch finished
 * without error, and the shape of each result set.
 * @param {{ baseline: ReadingRow[], batches: { after: ReadingRow[], completed: boolean, resultSets: ResultSetShape[] }[] }} run
 * @returns {Signature}
 */
export function buildSignature({ baseline, batches } = {}) {
  if (baseline === undefined) throw new TypeError('buildSignature needs the baseline reading taken right after BEGIN TRAN');
  if (!Array.isArray(batches)) throw new TypeError('buildSignature needs batches as an array');
  let previous = readReading(baseline);
  return {
    batches: batches.map((batch) => {
      if (typeof batch?.completed !== 'boolean') throw new TypeError('each batch needs completed as a boolean');
      const after = readReading(batch.after);
      /** @type {Record<string, number>} */
      const records = {};
      /** @type {Record<string, number>} */
      const bytes = {};
      const ids = [...new Set([...previous.keys(), ...after.keys()])].sort((a, b) => a - b);
      for (const id of ids) {
        if (id === TEMPDB) continue;
        const before = previous.get(id) ?? { records: 0, bytes: 0 };
        const now = after.get(id) ?? { records: 0, bytes: 0 };
        const delta = now.records - before.records;
        if (delta < 0) throw new RangeError('a log record count went down between two readings');
        if (delta === 0) continue;
        records[id] = delta;
        bytes[id] = now.bytes - before.bytes;
      }
      previous = after;
      return { completed: batch.completed, records, bytes, resultSets: readShapes(batch.resultSets) };
    }),
  };
}

/** @param {ResultSetShape[]} a @param {ResultSetShape[]} b */
const sameShapes = (a, b) =>
  a.length === b.length &&
  a.every(
    (set, i) =>
      set.rowCount === b[i].rowCount &&
      set.columns.length === b[i].columns.length &&
      set.columns.every((column, j) => column === b[i].columns[j]),
  );

/**
 * Exact comparison of a dry run's signature with a commit's. Log bytes never decide a match;
 * a bytes difference is listed in advisory only.
 * @param {Signature} dry
 * @param {Signature} commit
 */
export function compareSignatures(dry, commit) {
  const differences = [];
  const advisory = [];
  const shared = Math.min(dry.batches.length, commit.batches.length);
  for (let i = 0; i < shared; i += 1) {
    const batch = i + 1;
    const a = dry.batches[i];
    const b = commit.batches[i];
    if (!a.completed || !b.completed) differences.push({ batch, kind: 'incomplete', dry: a.completed, commit: b.completed });
    const ids = [...new Set([...Object.keys(a.records), ...Object.keys(b.records)])].sort((x, y) => Number(x) - Number(y));
    for (const id of ids) {
      const dryRecords = a.records[id] ?? 0;
      const commitRecords = b.records[id] ?? 0;
      if (dryRecords !== commitRecords) {
        differences.push({ batch, kind: 'records', databaseId: Number(id), dry: dryRecords, commit: commitRecords });
      } else if (a.bytes[id] !== b.bytes[id]) {
        advisory.push({ batch, databaseId: Number(id), dry: a.bytes[id], commit: b.bytes[id] });
      }
    }
    if (!sameShapes(a.resultSets, b.resultSets)) differences.push({ batch, kind: 'result-sets', dry: a.resultSets, commit: b.resultSets });
  }
  if (dry.batches.length !== commit.batches.length) {
    differences.push({ batch: shared + 1, kind: 'batch-count', dry: dry.batches.length, commit: commit.batches.length });
  }
  return differences.length === 0 ? { match: true, advisory } : { match: false, differences, dry, commit, advisory };
}
