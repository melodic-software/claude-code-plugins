const NO_ROWS = Object.freeze({ columns: [], rows: [], truncated: false });

export const toObjects = ({ columns, rows }) => rows.map((row) => Object.fromEntries(columns.map((column, i) => [column, row[i]])));
export const padSets = (sets, count) => Array.from({ length: count }, (_, i) => sets[i] ?? NO_ROWS);
export const anyTruncated = (sets) => sets.some((set) => set.truncated);
/** The server answered, and its answer holds no such object. */
export const notVisible = (message) => Object.assign(new Error(message), { outcome: 'server-error' });
export const displayName = (schema, name) => (schema === undefined ? name : `${schema}.${name}`);
