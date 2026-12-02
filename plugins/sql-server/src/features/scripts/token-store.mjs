import { createHash, randomBytes } from 'node:crypto';

export const BINDING_FIELDS = Object.freeze([
  'digest',
  'environment',
  'database',
  'serverIdentity',
  'principalKey',
  'configFingerprint',
]);

export const REDEEM_KINDS = Object.freeze(['unknown', 'reused', 'expired', 'incomplete', 'mismatch']);

export const COMPLETE_KINDS = Object.freeze(['unknown', 'reused', 'expired', 'already-completed']);

/**
 * SHA-256 of the exact UTF-8 bytes of the script, lowercase hex. Line ends, a byte order mark
 * and whitespace are hashed as written.
 * @param {string} text
 * @returns {string}
 */
export function scriptDigest(text) {
  if (typeof text !== 'string') throw new TypeError('scriptDigest needs the script text as a string');
  if (!text.isWellFormed()) throw new TypeError('scriptDigest needs text that has a UTF-8 form');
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
  /**
   * @type {Map<string, { binding: ScriptBinding, expiresAt: number, consumed: boolean,
   *   dryRunCompleted: boolean, signature: unknown }>}
   */
  const entries = new Map();

  const prune = (now) => {
    for (const [token, entry] of entries) if (now >= entry.expiresAt) entries.delete(token);
  };

  /** @param {unknown} token */
  const live = (token) => {
    const entry = typeof token === 'string' ? entries.get(token) : undefined;
    if (entry === undefined) return { refusal: { ok: false, kind: 'unknown' } };
    if (monotonicNow() >= entry.expiresAt) {
      entries.delete(/** @type {string} */ (token));
      return { refusal: { ok: false, kind: 'expired' } };
    }
    if (entry.consumed) return { refusal: { ok: false, kind: 'reused' } };
    return { entry };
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
        dryRunCompleted: false,
        signature: undefined,
      });
      return { token, expiresAt };
    },

    /**
     * Records the finished dry run's effect signature; a token redeems only after this step.
     * @param {unknown} token
     * @param {object} signature
     * @returns {{ ok: true } | { ok: false, kind: string }}
     */
    complete(token, signature) {
      if (signature === null || typeof signature !== 'object') throw new TypeError('complete needs the dry-run signature as an object');
      const { entry, refusal } = live(token);
      if (refusal) return refusal;
      if (entry.dryRunCompleted) return { ok: false, kind: 'already-completed' };
      entry.signature = structuredClone(signature);
      entry.dryRunCompleted = true;
      return { ok: true };
    },

    /**
     * Returns the stored dry-run signature on success, so a commit compares against what the
     * dry run recorded and never against a signature its caller supplies.
     * @param {unknown} token
     * @param {ScriptBinding} binding
     * @returns {{ ok: true, signature: object } | { ok: false, kind: string, field?: string }}
     */
    redeem(token, binding) {
      checkBinding(binding);
      const { entry, refusal } = live(token);
      if (refusal) return refusal;
      entry.consumed = true;
      if (!entry.dryRunCompleted) return { ok: false, kind: 'incomplete' };
      const field = BINDING_FIELDS.find((name) => entry.binding[name] !== binding[name]);
      return field === undefined ? { ok: true, signature: structuredClone(entry.signature) } : { ok: false, kind: 'mismatch', field };
    },
  };
}
