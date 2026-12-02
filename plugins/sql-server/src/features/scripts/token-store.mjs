import { createHash, randomBytes } from 'node:crypto';

export const BINDING_FIELDS = Object.freeze([
  'digest',
  'environment',
  'database',
  'serverIdentity',
  'principalKey',
  'configFingerprint',
]);

export const REDEEM_KINDS = Object.freeze(['unknown', 'reused', 'expired', 'mismatch']);

/**
 * SHA-256 of the exact UTF-8 bytes of the script, lowercase hex. Line ends, a byte order mark
 * and whitespace are hashed as written.
 * @param {string} text
 * @returns {string}
 */
export function scriptDigest(text) {
  if (typeof text !== 'string') throw new TypeError('scriptDigest needs the script text as a string');
  return createHash('sha256').update(text, 'utf8').digest('hex');
}

/**
 * @typedef {{ digest: string, environment: string, database: string, serverIdentity: string,
 *   principalKey: string, configFingerprint: string }} ScriptBinding
 */

/** @param {unknown} binding @returns {ScriptBinding} */
function checkBinding(binding) {
  if (binding === null || typeof binding !== 'object') throw new TypeError('a script binding must be an object');
  for (const field of BINDING_FIELDS) {
    const value = /** @type {Record<string, unknown>} */ (binding)[field];
    if (typeof value !== 'string' || value === '') throw new TypeError(`script binding field ${field} must be a non-empty string`);
  }
  return /** @type {ScriptBinding} */ (binding);
}

/**
 * Single-use script tokens held in memory: a new store knows no earlier token. Every presentation
 * consumes the token, whatever the result.
 * @param {{ monotonicNow: () => number, lifetimeMs: number }} options
 */
export function createTokenStore(options) {
  const { monotonicNow, lifetimeMs } = options ?? {};
  if (typeof monotonicNow !== 'function') throw new TypeError('createTokenStore needs monotonicNow as a function');
  if (!Number.isSafeInteger(lifetimeMs) || lifetimeMs <= 0) {
    throw new TypeError('createTokenStore needs lifetimeMs as a positive integer');
  }
  /** @type {Map<string, { binding: ScriptBinding, expiresAt: number, consumed: boolean }>} */
  const entries = new Map();

  const prune = (now) => {
    for (const [token, entry] of entries) if (now >= entry.expiresAt) entries.delete(token);
  };

  return {
    /** @param {ScriptBinding} binding @returns {{ token: string, expiresAt: number }} */
    issue(binding) {
      const { digest, environment, database, serverIdentity, principalKey, configFingerprint } = checkBinding(binding);
      const now = monotonicNow();
      prune(now);
      const token = randomBytes(16).toString('base64url');
      const expiresAt = now + lifetimeMs;
      entries.set(token, {
        binding: { digest, environment, database, serverIdentity, principalKey, configFingerprint },
        expiresAt,
        consumed: false,
      });
      return { token, expiresAt };
    },

    /**
     * @param {unknown} token
     * @param {ScriptBinding} binding
     * @returns {{ ok: true } | { ok: false, kind: string, field?: string }}
     */
    redeem(token, binding) {
      checkBinding(binding);
      const entry = typeof token === 'string' ? entries.get(token) : undefined;
      if (entry === undefined) return { ok: false, kind: 'unknown' };
      const now = monotonicNow();
      if (now >= entry.expiresAt) {
        entries.delete(/** @type {string} */ (token));
        return { ok: false, kind: 'expired' };
      }
      if (entry.consumed) return { ok: false, kind: 'reused' };
      entry.consumed = true;
      const field = BINDING_FIELDS.find((name) => entry.binding[name] !== binding[name]);
      return field === undefined ? { ok: true } : { ok: false, kind: 'mismatch', field };
    },
  };
}
