const MARK = '[redacted]';
const ESCAPE_LEVELS = 3;
// A shorter base64 run would match ordinary text often enough to mangle output.
const MIN_BASE64_RUN = 8;
const BASE64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

// A registered value shorter than this is removed only where a whole message or a whole JSON
// string equals it: as a substring, a one to three character value would rewrite ordinary text
// everywhere. Basis: judgment.
export const MIN_SUBSTRING_LENGTH = 4;

// Each quoted or braced value also ends at the end of the text, so an unterminated one is
// consumed whole in one pass instead of being rescanned from every later key.
const PAIR_VALUE = String.raw`(?:\{[^}]*(?:\}\}[^}]*)*(?:\}|$)|"[^"]*(?:""[^"]*)*(?:"|$)|'[^']*(?:''[^']*)*(?:'|$)|[^;\r\n]*)`;
// A password key: password, passwd, pwd or passphrase in any case, not followed by a letter or
// digit, and preceded by the start, any character that is not a letter or digit (`--password`,
// `db-password`, `SA_PASSWORD`, `"password`), a camelCase boundary (dbPassword, AdminPwd,
// DBPassword) or, written all in capitals, a capital letter (PGPASSWORD, ADMINPWD). So
// passwordHint, mypwd and compassword are not keys. The backstop errs toward redaction:
// over-matching ordinary text costs readability only, missing a key leaks a password.
const PASSWORD_WORD = '[Pp](?:[Aa][Ss][Ss](?:[Ww](?:[Oo][Rr][Dd]|[Dd])|[Pp][Hh][Rr][Aa][Ss][Ee])|[Ww][Dd])';
const PASSWORD_KEY = String.raw`(?:(?:(?<![\p{L}\p{N}])|(?<=[\p{Ll}\p{N}])(?=P)|(?<=\p{L})(?=P\p{Ll}))${PASSWORD_WORD}|(?<=\p{Lu})(?:PASSWORD|PASSWD|PASSPHRASE|PWD))(?![\p{L}\p{N}])`;
// A quoted value: `\"…\"` inside a JSON string, `"…"` or `'…'`. A raw quote closes on its line
// before whitespace, punctuation, a quote or the end, so a JSON string boundary after the key
// (`"password: ","x":1`) is never taken for a value; none of them is closed by the text's end.
const QUOTED_VALUE = String.raw`\\"(?:[^"\\\r\n]|\\[^"\r\n])*\\"|"(?:[^"\\\r\n]|\\.)*"(?![^\s;,.!?)\]}"'\\])|'[^'\r\n]*'(?![^\s;,.!?)\]}"'\\])`;
// A `key=value` pair anywhere. A `key: value` pair with any value up to `;` or the line end where
// its key is the line's first word; anywhere else, a quoted value or the next run with no
// whitespace, `;`, `"` or `\`, whatever follows, so "your password: open the link" loses "open".
const PASSWORD_PAIR = new RegExp(String.raw`(${PASSWORD_KEY})(\s*=\s*)${PAIR_VALUE}`, 'gu');
const PASSWORD_LINE = new RegExp(String.raw`^([ \t]*[^\s:=]*?${PASSWORD_KEY})([ \t]*:[ \t]*)${PAIR_VALUE}`, 'gmu');
const PASSWORD_COLON = new RegExp(String.raw`(${PASSWORD_KEY})([ \t]*:[ \t]*)(${QUOTED_VALUE}|[^\s;"\\]+)`, 'gu');
// A JSON member whose key ends in a password key: "password", "dbPassword", "db_password".
const JSON_PASSWORD = new RegExp(String.raw`("[^"\\]*?${PASSWORD_KEY}"\s*:\s*)"[^"\\]*(?:\\.[^"\\]*)*(?:"|$)`, 'gu');
// A quote between the key and its colon (`"password": x`, `'password': 'x'`, an escaped
// `\"password\":\"x\"`): a quoted value or a bare scalar such as a number, never an object or array.
const QUOTED_KEY = new RegExp(String.raw`(${PASSWORD_KEY}(\\?["']))(\s*:\s*)(${QUOTED_VALUE}|[^\s,;{}\[\]"'\\]+)`, 'gu');
// A dash flag followed by blanks and a value not starting with `-`: `--password x`, `-pwd x`.
const DASH_FLAG = new RegExp(String.raw`((?<![\p{L}\p{N}_-])--?[\p{L}\p{N}_-]*?${PASSWORD_KEY})([ \t]+)(?!-)(${QUOTED_VALUE}|[^\s;"\\]+)`, 'gu');
// The authority's userinfo up to its last `@`, since a raw `@` may sit inside the password.
const URL_USERINFO = /\b([a-z][a-z0-9+.-]{0,31}:\/\/[^\s:/@]{0,256}:)[^\s/]*(?=@)/giu;
// A known client's short password flag, from the client's name to the end of its line:
// sqlcmd, bcp and osql take `-P` attached or after blanks; the MySQL and MariaDB clients take
// `-p` attached only, since a bare `-p` prompts.
const SQL_CLIENT_LINE = /(?<![\w-])(?:sqlcmd|bcp|osql)(?![\w-])[^\r\n]*/giu;
const SQL_CLIENT_FLAG = new RegExp(String.raw`(?<!\S)(-P)([ \t]*)(?!-)(${QUOTED_VALUE}|[^\s;"\\]+)`, 'gu');
const MYSQL_CLIENT_LINE = /(?<![\w-])(?:mysql(?:dump|admin|sh|import|check)?|mariadb(?:-dump|-admin)?)(?![\w-])[^\r\n]*/giu;
const MYSQL_CLIENT_FLAG = new RegExp(String.raw`(?<!\S)(-p)()(?!-)(${QUOTED_VALUE}|[^\s;"\\]+)`, 'gu');

/**
 * The marker for a replaced value: a quoted value keeps its quotes, and a bare one takes the
 * key's quote so a JSON number becomes a JSON string.
 *
 * @param {string} value @param {string} [bareQuote]
 */
const markValue = (value, bareQuote = '') => {
  const open = value.startsWith('\\"') ? '\\"' : /^["']/.test(value) ? value[0] : '';
  return open !== '' && value.length >= 2 * open.length && value.endsWith(open) ? `${open}${MARK}${open}` : `${bareQuote}${MARK}${bareQuote}`;
};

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
 * A short value as a whole JSON string at each escape level, each with its quoted marker.
 *
 * @param {string} value
 * @returns {[string, string][]}
 */
function quotedForms(value) {
  const forms = [];
  let quote = '"';
  let content = escapeForJson(value);
  for (let level = 0; level < ESCAPE_LEVELS; level += 1) {
    forms.push([`${quote}${content}${quote}`, `${quote}${MARK}${quote}`]);
    quote = escapeForJson(quote);
    content = escapeForJson(content);
  }
  return forms;
}

/**
 * One left-to-right pass, so a marker already written is never matched again.
 *
 * @param {string} text
 * @param {[string, string][]} variants each form and what replaces it, longest first
 */
function replaceVariants(text, variants) {
  let out = '';
  let last = 0;
  let index = 0;
  while (index < text.length) {
    const hit = variants.find(([variant]) => text.startsWith(variant, index));
    if (hit === undefined) {
      index += 1;
    } else {
      out += text.slice(last, index) + hit[1];
      index += hit[0].length;
      last = index;
    }
  }
  return last === 0 ? text : out + text.slice(last);
}

/**
 * The redactor for every outgoing text sink. redactValues removes each registered value in its
 * raw, JSON, \u, URL, form, base64 and base64url (whole and embedded at any alignment), T-SQL,
 * connection-string and XML forms; a value under MIN_SUBSTRING_LENGTH characters is removed only
 * where a whole message or a whole JSON string equals it. redact does that, then applies the
 * pattern backstop: the value of any password in connection-string, JSON, command-line flag or
 * URL userinfo text. Database data takes redactValues only, so a result cell is never rewritten
 * for its shape; everything else takes redact. It scrubs only what it is given: callers register
 * password-class values, never a login name.
 *
 * It works on whole messages only. A value split across two writes is not seen, so every sink
 * redacts its complete buffered message before writing any of it.
 *
 * @returns {{ register: (value: unknown) => void, redactValues: (text: string) => string, redact: (text: string) => string }}
 */
export function createRedactor() {
  /** @type {Map<string, string>} */
  const registered = new Map();
  const whole = new Set();
  /** @type {[string, string][]} */
  let variants = [];
  const redactValues = (text) => {
    if (whole.has(text)) return MARK;
    return variants.length === 0 ? text : replaceVariants(text, variants);
  };
  return {
    register(value) {
      if (typeof value !== 'string' || value === '') return;
      if (value.length < MIN_SUBSTRING_LENGTH) {
        whole.add(value);
        for (const [form, replacement] of quotedForms(value)) registered.set(form, replacement);
      } else {
        for (const variant of variantsOf(value)) registered.set(variant, MARK);
      }
      variants = [...registered].sort(([a], [b]) => b.length - a.length);
    },
    redactValues,
    redact(text) {
      return redactValues(text)
        .replace(JSON_PASSWORD, (_match, key) => `${key}"${MARK}"`)
        .replace(URL_USERINFO, (_match, prefix) => `${prefix}${MARK}`)
        .replace(PASSWORD_PAIR, (_match, key, separator) => `${key}${separator}${MARK}`)
        .replace(PASSWORD_LINE, (_match, key, separator) => `${key}${separator}${MARK}`)
        .replace(PASSWORD_COLON, (_match, key, separator, value) => `${key}${separator}${markValue(value)}`)
        .replace(QUOTED_KEY, (_match, key, quote, separator, value) => `${key}${separator}${markValue(value, quote)}`)
        .replace(DASH_FLAG, (_match, key, separator, value) => `${key}${separator}${markValue(value)}`)
        .replace(SQL_CLIENT_LINE, (line) => line.replace(SQL_CLIENT_FLAG, (_match, flag, separator, value) => `${flag}${separator}${markValue(value)}`))
        .replace(MYSQL_CLIENT_LINE, (line) => line.replace(MYSQL_CLIENT_FLAG, (_match, flag, separator, value) => `${flag}${separator}${markValue(value)}`));
    },
  };
}
