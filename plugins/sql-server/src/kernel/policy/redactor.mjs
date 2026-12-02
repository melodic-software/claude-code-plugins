const MARK = '[redacted]';
const ESCAPE_LEVELS = 3;
// A shorter base64 run would match ordinary text often enough to mangle output.
const MIN_BASE64_RUN = 8;
const BASE64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

// Each quoted or braced value also ends at the end of the text, so an unterminated one is
// consumed whole in one pass instead of being rescanned from every later key.
const PASSWORD_PAIR =
  /(password|pwd)(\s*[=:]\s*)(?:\{[^}]*(?:\}\}[^}]*)*(?:\}|$)|"[^"]*(?:""[^"]*)*(?:"|$)|'[^']*(?:''[^']*)*(?:'|$)|[^;\r\n]*)/giu;
const JSON_PASSWORD = /("(?:password|pwd)"\s*:\s*)"[^"\\]*(?:\\.[^"\\]*)*(?:"|$)/giu;
const URL_USERINFO = /\b([a-z][a-z0-9+.-]{0,31}:\/\/[^\s:/@]{0,256}:)[^\s@/]*(?=@)/giu;

const escapeForJson = (value) => JSON.stringify(value).slice(1, -1);

/** @param {string} value @param {boolean} upper */
const escapeNonAscii = (value, upper) =>
  value.replace(/[\u0080-\uffff]/g, (unit) => {
    const hex = unit.charCodeAt(0).toString(16).padStart(4, '0');
    return `\\u${upper ? hex.toUpperCase() : hex}`;
  });

/** @param {Uint8Array} bytes */
function toBase64(bytes) {
  let out = '';
  for (let index = 0; index < bytes.length; index += 3) {
    const [a, b = 0, c = 0] = [bytes[index], bytes[index + 1], bytes[index + 2]];
    const chunk = (a << 16) | (b << 8) | c;
    out += BASE64[(chunk >> 18) & 63] + BASE64[(chunk >> 12) & 63];
    out += index + 1 < bytes.length ? BASE64[(chunk >> 6) & 63] : '=';
    out += index + 2 < bytes.length ? BASE64[chunk & 63] : '=';
  }
  return out;
}

const toBase64Url = (text) => text.replaceAll('+', '-').replaceAll('/', '_').replace(/=+$/, '');

/**
 * The whole encoding plus, for each of the three byte alignments the value can sit at inside a
 * larger blob, the run of characters that depends only on the value's own bytes.
 *
 * @param {string} value
 */
function base64Forms(value) {
  const bytes = new TextEncoder().encode(value);
  const forms = [toBase64(bytes)];
  for (let skip = 0; skip < 3; skip += 1) {
    const whole = Math.floor((bytes.length - skip) / 3) * 3;
    if (whole > 0) forms.push(toBase64(bytes.subarray(skip, skip + whole)));
  }
  return forms.filter((form) => form.replace(/=+$/, '').length >= MIN_BASE64_RUN).flatMap((form) => [form, toBase64Url(form)]);
}

/** @param {string} value */
function urlForms(value) {
  try {
    const encoded = encodeURIComponent(value);
    return [encoded, encoded.replaceAll('%20', '+')];
  } catch {
    return [];
  }
}

/** @param {string} value */
const xmlForms = (value) => {
  const base = value.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');
  return [base.replaceAll("'", '&apos;'), base.replaceAll("'", '&#39;')];
};

/** @param {string} value */
function variantsOf(value) {
  const jsonLevels = [value];
  let current = value;
  for (let level = 0; level < ESCAPE_LEVELS; level += 1) {
    const next = escapeForJson(current);
    if (next === current) break;
    jsonLevels.push(next);
    current = next;
  }
  const doubledQuotes = value.replaceAll('"', '""');
  return [
    ...jsonLevels,
    ...jsonLevels.flatMap((form) => [escapeNonAscii(form, false), escapeNonAscii(form, true)]),
    ...urlForms(value),
    ...base64Forms(value),
    value.replaceAll("'", "''"),
    value.replaceAll('}', '}}'),
    doubledQuotes,
    `"${doubledQuotes}"`,
    ...xmlForms(value),
  ].filter((variant) => variant !== '');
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
 * The backstop on every outgoing text sink. It removes each registered value in its raw, JSON,
 * \u, URL, form, base64 and base64url (whole and embedded at any alignment), T-SQL,
 * connection-string and XML forms, and the value of any password in connection-string, JSON or
 * URL userinfo text. It scrubs only what it is given: callers register password-class values,
 * never a login name.
 *
 * It works on whole messages only. A value split across two writes is not seen, so every sink
 * redacts its complete buffered message before writing any of it.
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
      return scrubbed
        .replace(JSON_PASSWORD, (_match, key) => `${key}"${MARK}"`)
        .replace(URL_USERINFO, (_match, prefix) => `${prefix}${MARK}`)
        .replace(PASSWORD_PAIR, (_match, key, separator) => `${key}${separator}${MARK}`);
    },
  };
}
