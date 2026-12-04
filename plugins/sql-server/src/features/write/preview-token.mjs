import { createHash, randomBytes } from 'node:crypto';

const digest = (sql) => createHash('sha256').update(sql).digest('hex');

/**
 * Preview tokens in memory: each is bound to one environment, database, statement text and
 * expectedRows, is good once, and is dropped by any lookup, a failed one included.
 */
export function createPreviewTokens() {
  const tokens = new Map();
  const sweep = (now) => {
    for (const [token, entry] of tokens) if (entry.expiresAt <= now) tokens.delete(token);
  };
  return {
    /** @param {{ environment: string, database: string, sql: string, expectedRows: number }} binding */
    issue({ environment, database, sql, expectedRows }, { now, lifetimeMs }) {
      sweep(now);
      const token = randomBytes(24).toString('base64url');
      tokens.set(token, { environment, database, digest: digest(sql), expectedRows, expiresAt: now + lifetimeMs });
      return token;
    },
    /** @returns {'ok' | 'expired' | 'mismatch'} mismatch also covers a token never issued or already used. */
    take(token, { environment, database, sql, expectedRows }, { now }) {
      const entry = tokens.get(token);
      tokens.delete(token);
      if (entry === undefined) return 'mismatch';
      if (entry.expiresAt <= now) return 'expired';
      const same = entry.environment === environment && entry.database === database && entry.digest === digest(sql) && entry.expectedRows === expectedRows;
      return same ? 'ok' : 'mismatch';
    },
  };
}
