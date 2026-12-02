const MARK = '[redacted]';
const ESCAPE_LEVELS = 3;
const PASSWORD_PAIR = /(password|pwd)(\s*=\s*)(?:\{(?:[^}]|\}\})*\}|"(?:[^"]|"")*"|'(?:[^']|'')*'|[^;\r\n]*)/giu;

const escapeForJson = (value) => JSON.stringify(value).slice(1, -1);

/** @param {string} value */
function variantsOf(value) {
  const variants = [value];
  let current = value;
  for (let level = 0; level < ESCAPE_LEVELS; level += 1) {
    const next = escapeForJson(current);
    if (next === current) break;
    variants.push(next);
    current = next;
  }
  return variants;
}

/**
 * One left-to-right pass, so a marker already written is never matched again.
 *
 * @param {string} text
 * @param {string[]} variants longest first
 */
function replaceVariants(text, variants) {
  let out = '';
  let last = 0;
  let index = 0;
  while (index < text.length) {
    const hit = variants.find((variant) => text.startsWith(variant, index));
    if (hit === undefined) {
      index += 1;
    } else {
      out += text.slice(last, index) + MARK;
      index += hit.length;
      last = index;
    }
  }
  return last === 0 ? text : out + text.slice(last);
}

/**
 * The backstop on every outgoing text sink: removes each registered value, raw and in its
 * JSON-escaped forms, and the value of any password pair in connection-string text. It scrubs
 * only what it is given; callers register password-class values, never a login name.
 *
 * @returns {{ register: (value: unknown) => void, redact: (text: string) => string }}
 */
export function createRedactor() {
  const registered = new Set();
  /** @type {string[]} */
  let variants = [];
  return {
    register(value) {
      if (typeof value !== 'string' || value === '') return;
      for (const variant of variantsOf(value)) registered.add(variant);
      variants = [...registered].sort((a, b) => b.length - a.length);
    },
    redact(text) {
      const scrubbed = variants.length === 0 ? text : replaceVariants(text, variants);
      return scrubbed.replace(PASSWORD_PAIR, (_match, key, separator) => `${key}${separator}${MARK}`);
    },
  };
}
