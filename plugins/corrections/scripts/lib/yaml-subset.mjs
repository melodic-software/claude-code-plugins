// GENERATED from lib/yaml-subset.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
export class YamlSubsetError extends Error {
  constructor(line, message) {
    super(`line ${line}: ${message}`);
    this.name = "YamlSubsetError";
    this.line = line;
  }
}

const MAX_DEPTH = 64;
const INT = /^[-+]?\d+$/;
const FLOAT = /^[-+]?(\d+\.\d*|\.\d+|\d+)([eE][-+]?\d+)?$/;
const quote = (text) => JSON.stringify(text.length > 60 ? `${text.slice(0, 60)}...` : text);
const isItem = (content) => content === "-" || content.startsWith("- ");
const isQuote = (ch) => ch === "'" || ch === '"';
const put = (object, key, value) => Object.defineProperty(object, key, { value, enumerable: true, writable: true, configurable: true });

function stepQuoteChar(text, i, q) {
  const ch = text[i];
  if (q === '"' && ch === "\\") return { next: i + 1, q };
  if (q === "'" && ch === "'" && text[i + 1] === "'") return { next: i + 1, q };
  return { next: i, q: ch === q ? null : q };
}

/** The text before `#` as a comment ends it. A quote opens only where a value starts (line start,
 * after `: `, `- `, `[` or `,`), so an apostrophe inside a plain value is just a character. */
function stripComment(text) {
  let q = null;
  let last = -1;
  for (let i = 0; i < text.length; i++) {
    const ch = text[i];
    if (q) {
      ({ next: i, q } = stepQuoteChar(text, i, q));
    } else if (isQuote(ch) && valueStarts(text, last, i)) {
      q = ch;
    } else if (ch === "#" && (i === 0 || text[i - 1] === " " || text[i - 1] === "\t")) {
      return text.slice(0, i).trimEnd();
    }
    if (i < text.length && !/\s/.test(text[i])) last = i;
  }
  return text.trimEnd();
}

/** True when a value starts at i: only whitespace follows line start, `: `, `- `, `[` or `,`. */
function valueStarts(text, last, i) {
  if (last < 0) return true;
  const c = text[last];
  const spaced = i - last > 1;
  return c === "[" || c === "," || (spaced && c === ":") || (spaced && c === "-" && (last === 0 || /\s/.test(text[last - 1])));
}

const ESCAPES = { n: "\n", t: "\t", '"': '"', "\\": "\\", "/": "/" };
const SOURCE_ESCAPES = { ...ESCAPES, n: "\\n" };

function unquote(text, line, source) {
  const q = text[0];
  if (text.length < 2 || text.at(-1) !== q) throw new YamlSubsetError(line, "unterminated quoted string");
  const body = text.slice(1, -1);
  if (q === "'") return body.replaceAll("''", "'");
  let out = "";
  for (let i = 0; i < body.length; i++) {
    const ch = body[i];
    if (ch === "\\" && i + 1 < body.length) {
      const next = body[i + 1];
      if (!Object.hasOwn(ESCAPES, next)) throw new YamlSubsetError(line, `unsupported escape \\${next} in double-quoted string`);
      out += (source ? SOURCE_ESCAPES : ESCAPES)[next];
      i++;
      continue;
    }
    out += ch;
  }
  return out;
}

const BLOCK_SCALAR_MARKERS = new Set(["|", ">", "|-", ">-", "|+", ">+"]);
const YAML_NULLS = new Set(["null", "Null", "NULL", "~"]);
const YAML_TRUES = new Set(["true", "True", "TRUE"]);
const YAML_FALSES = new Set(["false", "False", "FALSE"]);

function checkUnsupportedScalarPrefix(text, line) {
  if (text[0] === "{") throw new YamlSubsetError(line, "flow mapping ({...}) is outside the subset; use block style");
  if (text[0] === "&" || text[0] === "*") throw new YamlSubsetError(line, "anchors and aliases are outside the subset");
  if (text[0] === "!") throw new YamlSubsetError(line, "tags are outside the subset");
  if (BLOCK_SCALAR_MARKERS.has(text)) throw new YamlSubsetError(line, "block scalars (| and >) are outside the subset");
}

function parsePlainScalar(text) {
  if (YAML_NULLS.has(text)) return null;
  if (YAML_TRUES.has(text)) return true;
  if (YAML_FALSES.has(text)) return false;
  if (INT.test(text) || FLOAT.test(text)) return Number(text);
  return text;
}

function scalar(raw, line, source) {
  const text = raw.trim();
  if (text === "") return null;
  if (isQuote(text[0])) {
    const close = source ? closingQuote(text) : -1;
    if (close !== -1 && close !== text.length - 1) throw new YamlSubsetError(line, "unexpected text after a value");
    return unquote(text, line, source);
  }
  checkUnsupportedScalarPrefix(text, line);
  if (text[0] === "[") return flowSequence(text, line, source);
  if (/:[ \t]/.test(text)) throw new YamlSubsetError(line, "a plain value may not hold `: `; quote it");
  return source ? text : parsePlainScalar(text);
}

function splitFlowItems(body) {
  const items = [];
  let current = "";
  let q = null;
  let depth = 0;
  for (let i = 0; i < body.length; i++) {
    const ch = body[i];
    if (q) {
      const stepped = stepQuoteChar(body, i, q);
      current += body.slice(i, stepped.next + 1);
      i = stepped.next;
      q = stepped.q;
      continue;
    }
    if (ch === "," && depth === 0) {
      items.push(current);
      current = "";
      continue;
    }
    if (isQuote(ch)) q = ch;
    else if (ch === "[") depth++;
    else if (ch === "]") depth--;
    current += ch;
  }
  items.push(current);
  return items;
}

function flowSequence(text, line, source) {
  if (!text.endsWith("]")) throw new YamlSubsetError(line, "unterminated flow sequence");
  const body = text.slice(1, -1).trim();
  if (body === "") return [];
  return splitFlowItems(body).map((raw) => {
    const item = raw.trim();
    if (item.startsWith("[")) throw new YamlSubsetError(line, "nested flow sequences are outside the subset");
    return scalar(item, line, source);
  });
}

/** The index of the quote closing the quoted text that opens at text[0], or -1. A doubled `''` in
 * single quotes and a backslash escape in double quotes stay inside, as in unquote(). */
function closingQuote(text) {
  const q = text[0];
  for (let i = 1; i < text.length; i++) {
    if (q === '"' && text[i] === "\\") i++;
    else if (text[i] === q) {
      if (q === "'" && text[i + 1] === "'") i++;
      else return i;
    }
  }
  return -1;
}

function splitQuotedKey(content, line, source) {
  const close = closingQuote(content);
  if (close === -1) throw new YamlSubsetError(line, "unterminated quoted key");
  const key = unquote(content.slice(0, close + 1), line, source);
  const rest = source ? content.slice(close + 1).replace(/^[ \t]+/, "") : content.slice(close + 1);
  if (!rest.startsWith(":") || (rest.length > 1 && rest[1] !== " " && rest[1] !== "\t")) return null;
  if (source && (key === "" || /[.\t]/.test(key))) throw new YamlSubsetError(line, "a key may not be empty or hold `.` or a tab");
  return [key, rest.slice(1).trim()];
}

/** [key, rest] when the content is a mapping entry, else null. */
function splitKey(content, line, source) {
  if (isQuote(content[0])) return splitQuotedKey(content, line, source);
  const split = plainKey(content) ?? (content.endsWith(":") ? [content.slice(0, -1).trim(), ""] : null);
  if (split && source && !/^[A-Za-z0-9_-]+$/.test(split[0])) return null;
  if (split && /[\s$.]/.test(split[0])) throw new YamlSubsetError(line, `a plain key may not hold a space, \`$\` or \`.\`; quote it: ${quote(split[0])}`);
  return split;
}

/** The Python grammar `^([^\s:[\]{}#][^:#]*?):(?:\s+(.*))?$` in one linear scan: the key runs to
 * the first `:`, holds no `#`, and the `:` ends the line or is followed by whitespace and a rest
 * with no line terminator after its leading whitespace. */
function plainKey(content) {
  if (content === "" || /[\s:[\]{}#]/.test(content[0])) return null;
  const colon = content.indexOf(":");
  if (colon === -1 || content.slice(0, colon).includes("#")) return null;
  const key = content.slice(0, colon).trim();
  const after = content.slice(colon + 1);
  if (after === "") return [key, ""];
  if (!/^\s/.test(after)) return null;
  const rest = after.trimStart();
  if (/[\n\r\u2028\u2029]/.test(rest)) return null;
  return [key, rest.trim()];
}

class Parser {
  constructor(text, source = false) {
    this.source = source;
    this.lines = [];
    text
      .replace(/^\ufeff/, "")
      .split(/\r\n|\r|\n/)
      .forEach((raw, i) => {
        const number = i + 1;
        if (raw.startsWith("---") || raw.startsWith("...")) throw new YamlSubsetError(number, "document markers are outside the subset");
        const stripped = stripComment(raw);
        if (!stripped.trim()) return;
        const indent = stripped.length - stripped.replace(/^ +/, "").length;
        if (stripped[indent] === "\t") throw new YamlSubsetError(number, "tab indentation is outside the subset");
        this.lines.push([indent, number, stripped.slice(indent)]);
      });
    this.pos = 0;
    this.depth = 0;
  }

  parse() {
    if (!this.lines.length) return null;
    if (this.source && isItem(this.lines[0][2])) throw new YamlSubsetError(this.lines[0][1], "a root sequence is not part of the subset");
    const value = this.block(this.lines[0][0]);
    if (this.pos < this.lines.length) {
      const [indent, number, content] = this.lines[this.pos];
      throw new YamlSubsetError(number, `unexpected content at indent ${indent}: ${quote(content)}`);
    }
    return value;
  }

  block(indent) {
    const [, number, content] = this.lines[this.pos];
    if (isItem(content)) return this.sequence(indent);
    if (splitKey(content, number, this.source) === null) throw new YamlSubsetError(number, `expected a mapping entry or sequence item, got ${quote(content)}`);
    return this.mapping(indent);
  }

  /** The block mapping at `indent`, its entries put into `result` (a sequence item's dash-line entry
   * arrives already in it, so a duplicate is reported on its own line). */
  mapping(indent, result = this.map()) {
    while (this.pos < this.lines.length) {
      const [lineIndent, number, content] = this.lines[this.pos];
      if (lineIndent < indent) break;
      if (lineIndent > indent) throw new YamlSubsetError(number, `unexpected indent ${lineIndent} (expected ${indent})`);
      const split = splitKey(content, number, this.source);
      if (split === null) throw new YamlSubsetError(number, `expected a mapping entry, got ${quote(content)}`);
      const [key, rest] = split;
      if (result instanceof Map ? result.has(key) : Object.hasOwn(result, key)) throw new YamlSubsetError(number, `duplicate key ${quote(key)}`);
      this.pos++;
      this.set(result, key, rest === "" ? this.nested(indent) : scalar(rest, number, this.source));
    }
    return result;
  }

  nested(parentIndent) {
    if (this.pos >= this.lines.length) return null;
    const [childIndent, number, content] = this.lines[this.pos];
    if (childIndent < parentIndent || (childIndent === parentIndent && !isItem(content))) return null;
    if (this.depth === MAX_DEPTH) throw new YamlSubsetError(number, `nesting deeper than ${MAX_DEPTH} levels is outside the subset`);
    this.depth++;
    try {
      return childIndent > parentIndent ? this.block(childIndent) : this.sequence(childIndent);
    } finally {
      this.depth--;
    }
  }

  sequenceItem(indent, number, item) {
    if (item === "") {
      const next = this.lines[this.pos];
      return next && next[0] > indent ? this.nested(indent) : null;
    }
    const split = isQuote(item[0]) && closingQuote(item) === -1 ? null : splitKey(item, number, this.source);
    if (split === null) return scalar(item, number, this.source);
    const itemIndent = indent + 2;
    const [key, rest] = split;
    const mapping = this.set(this.map(), key, rest === "" ? this.nested(itemIndent) : scalar(rest, number, this.source));
    if (this.pos < this.lines.length && this.lines[this.pos][0] === itemIndent) this.mapping(itemIndent, mapping);
    return mapping;
  }

  sequence(indent) {
    const result = [];
    while (this.pos < this.lines.length) {
      const [lineIndent, number, content] = this.lines[this.pos];
      if (lineIndent < indent || !isItem(content)) break;
      if (lineIndent > indent) throw new YamlSubsetError(number, `unexpected indent ${lineIndent} (expected ${indent})`);
      const item = content.slice(1).trim();
      if (this.source && isItem(item)) throw new YamlSubsetError(number, "a sequence nested on one line is not part of the subset");
      this.pos++;
      result.push(this.sequenceItem(indent, number, item));
    }
    return result;
  }

  map() {
    return this.source ? new Map() : {};
  }

  set(mapping, key, value) {
    return mapping instanceof Map ? mapping.set(key, value) : put(mapping, key, value);
  }
}

/** Parse a document written in the subset; throw YamlSubsetError otherwise. */
export const parse = (text, { source = false } = {}) => new Parser(text, source).parse();
