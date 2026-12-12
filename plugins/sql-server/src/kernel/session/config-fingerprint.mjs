import { createHash } from 'node:crypto';
import { effectiveSettings } from '../config/defaults.mjs';
import { mergeDefaults } from '../config/merge.mjs';

/** A string is hashed as its UTF-8 bytes. */
const digest = (data) => `sha256:${createHash('sha256').update(data).digest('hex')}`;

/**
 * JSON with object keys sorted by UTF-16 code unit at every depth (RFC 8785 section 3.2.3 for
 * the values a config holds); arrays keep their order, and an undefined property is left out.
 */
function canonicalJson(value) {
  if (value === null || typeof value === 'string' || typeof value === 'boolean') return JSON.stringify(value);
  if (typeof value === 'number') {
    if (!Number.isFinite(value)) throw new TypeError('a config fingerprint cannot hold a non-finite number');
    return JSON.stringify(value);
  }
  if (Array.isArray(value)) return `[${value.map(canonicalJson).join(',')}]`;
  if (typeof value === 'object') {
    const members = Object.keys(value)
      .filter((key) => value[key] !== undefined)
      .sort()
      .map((key) => `${JSON.stringify(key)}:${canonicalJson(value[key])}`);
    return `{${members.join(',')}}`;
  }
  throw new TypeError(`a config fingerprint cannot hold a ${typeof value}`);
}

/**
 * The fingerprint of a config file's bytes exactly as read, before any BOM or line-end handling,
 * so a file that does not parse still has one.
 *
 * @param {Uint8Array} bytes
 * @returns {string} `sha256:` and the lowercase hex digest.
 */
export function fileFingerprint(bytes) {
  if (!(bytes instanceof Uint8Array)) throw new TypeError('fileFingerprint takes the bytes as read, not decoded text');
  return digest(bytes);
}

/**
 * The fingerprint of a parsed config as canonical JSON: the config in force when only the
 * narrowing keys of a change applied, which no file holds.
 *
 * @param {object} config
 * @returns {string} `sha256:` and the lowercase hex digest.
 */
export const configFingerprint = (config) => digest(canonicalJson(config));

/**
 * The fingerprint of one environment's whole config: every key of its entry with the config's
 * defaults merged in, plus `effective`, every setting it gets once the server's own defaults fill
 * the rest. A change to another environment, or to a default it overrides, leaves it equal.
 *
 * @param {{ defaults?: object, environments: Record<string, object> }} config
 * @param {string} name
 * @returns {string} `sha256:` and the lowercase hex digest.
 */
export function environmentFingerprint(config, name) {
  if (!Object.hasOwn(config.environments, name)) throw new RangeError('the config names no such environment');
  const entry = config.environments[name];
  const merged = mergeDefaults(config.defaults, entry);
  return digest(canonicalJson({ ...entry, ...merged, effective: effectiveSettings(merged) }));
}
