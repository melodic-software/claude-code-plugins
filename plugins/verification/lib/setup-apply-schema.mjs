// GENERATED from lib/setup-apply-schema.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
import { parse, YamlSubsetError } from "./yaml-subset.mjs";

const isObject = (spec) => spec.type === "object";
export const isCollection = (spec) => spec.type === "object" || spec.type === "array";
const isNull = (raw) => /^(null|Null|NULL|~)$/.test(raw);
const plainNonString = (raw) =>
  isNull(raw) ||
  /^(true|True|TRUE|false|False|FALSE|[-+]?(\.[0-9]+|[0-9]+(\.[0-9]*)?)([eE][-+]?[0-9]+)?|0x[0-9a-fA-F]+|0o[0-7]+|[-+]?\.(inf|Inf|INF)|\.(nan|NaN|NAN))$/.test(
    raw,
  );
const compiled = new WeakMap();
function patternOf(spec) {
  if (!compiled.has(spec)) {
    let re = null;
    try {
      re = new RegExp(spec.pattern, "u");
    } catch {}
    compiled.set(spec, re);
  }
  return compiled.get(spec);
}
const badPattern = (spec) =>
  spec.type === "string" &&
  !Array.isArray(spec.enum) &&
  spec.pattern !== undefined &&
  !patternOf(spec);
function allowedStringText(spec) {
  const rules = [];
  if (spec.minLength)
    rules.push(`at least ${spec.minLength} character${spec.minLength === 1 ? "" : "s"}`);
  if (spec.maxLength !== undefined) rules.push(`at most ${spec.maxLength} characters`);
  if (spec.pattern !== undefined) rules.push(`matching ${spec.pattern}`);
  return rules.length ? `a string of ${rules.join(", ")}` : "a string";
}
function allowedIntegerText(spec) {
  const min = spec.minimum ?? 0;
  return spec.maximum === undefined
    ? `a whole number of at least ${min}`
    : `a whole number from ${min} to ${spec.maximum}`;
}
function allowedArrayText(spec) {
  const item =
    spec.items === undefined
      ? null
      : spec.items.type === "object"
        ? "maps"
        : allowedText(spec.items);
  return item ? `a block list of ${item}` : "a block list";
}
export function allowedText(spec) {
  if (badPattern(spec)) return null;
  if (Array.isArray(spec.enum)) return `one of ${spec.enum.join(", ")}`;
  if (spec.type === "boolean") return "one of true, false";
  if (spec.type === "integer") return allowedIntegerText(spec);
  if (spec.type === "string") return allowedStringText(spec);
  if (isObject(spec)) return "a block map";
  if (spec.type === "array" && checksData(spec)) return allowedArrayText(spec);
  return null;
}

const DATA_KEYWORDS = new Set([
  "type",
  "items",
  "properties",
  "additionalProperties",
  "required",
  "enum",
  "pattern",
  "minLength",
  "maxLength",
  "minimum",
  "maximum",
  "minItems",
  "maxItems",
  "minProperties",
  "propertyNames",
]);
const ANNOTATIONS = new Set([
  "description",
  "default",
  "title",
  "examples",
  "$comment",
  "markdownDescription",
  "deprecated",
]);
const DATA_TYPES = new Set(["string", "integer", "number", "boolean", "object", "array", "null"]);
const plainMap = (v) => v !== null && typeof v === "object" && !Array.isArray(v);
function checksDataKeyword(spec, k, v) {
  if (ANNOTATIONS.has(k)) return true;
  if (!DATA_KEYWORDS.has(k)) return false;
  if (k === "items" || k === "propertyNames" || k === "additionalProperties") return checksData(v);
  if (k === "properties") return plainMap(v) && Object.values(v).every(checksData);
  if (k === "pattern") return typeof v === "string" && patternOf(spec) !== null;
  return true;
}
export function checksData(spec) {
  if (typeof spec === "boolean") return true;
  if (!plainMap(spec)) return false;
  if (spec.type !== undefined && !DATA_TYPES.has(spec.type)) return false;
  return Object.entries(spec).every(([k, v]) => checksDataKeyword(spec, k, v));
}
const dataType = (v) =>
  v === null
    ? "null"
    : Array.isArray(v)
      ? "a list"
      : plainMap(v)
        ? "a map"
        : Number.isInteger(v)
          ? "a whole number"
          : typeof v === "number"
            ? "a number"
            : `a ${typeof v}`;
const fitsType = (type, v) =>
  type === "null"
    ? v === null
    : type === "array"
      ? Array.isArray(v)
      : type === "object"
        ? plainMap(v)
        : type === "integer"
          ? Number.isInteger(v)
          : typeof v === type;
const TYPE_WORDS = {
  string: "a string",
  integer: "a whole number",
  number: "a number",
  boolean: "true or false",
  object: "a map",
  array: "a list",
  null: "null",
};
function validateStringValue(s, v, p, out) {
  const length = [...v].length;
  if (length < (s.minLength ?? 0))
    out.push(`${p} is shorter than ${s.minLength} character${s.minLength === 1 ? "" : "s"}`);
  if (s.maxLength !== undefined && length > s.maxLength)
    out.push(`${p} is longer than ${s.maxLength} characters`);
  if (s.pattern !== undefined && !patternOf(s)?.test(v))
    out.push(`${p}=${JSON.stringify(v)} does not match ${s.pattern}`);
}
function validateNumberValue(s, v, p, out) {
  if (s.minimum !== undefined && v < s.minimum) out.push(`${p}=${v} is below ${s.minimum}`);
  if (s.maximum !== undefined && v > s.maximum) out.push(`${p}=${v} is above ${s.maximum}`);
}
function validateArrayValue(s, v, p, out) {
  if (v.length < (s.minItems ?? 0))
    out.push(
      `${p} holds ${v.length} item${v.length === 1 ? "" : "s"}; it takes at least ${s.minItems}`,
    );
  if (s.maxItems !== undefined && v.length > s.maxItems)
    out.push(`${p} holds ${v.length} items; it takes at most ${s.maxItems}`);
  if (s.items !== undefined)
    for (const [i, item] of v.entries()) walkData(s.items, item, `${p}.${i}`, out);
}
const subSchema = (spec, k) =>
  Object.hasOwn(spec.properties ?? {}, k)
    ? spec.properties[k]
    : (spec.additionalProperties ?? true);
function validateObjectValue(s, v, p, out) {
  const keys = Object.keys(v);
  if (keys.length < (s.minProperties ?? 0))
    out.push(
      `${p} holds ${keys.length} key${keys.length === 1 ? "" : "s"}; it takes at least ${s.minProperties}`,
    );
  for (const k of s.required ?? []) if (!Object.hasOwn(v, k)) out.push(`${p}.${k} is required`);
  for (const k of keys) {
    if (s.propertyNames !== undefined)
      walkData(s.propertyNames, k, `${p} key ${JSON.stringify(k)}`, out);
    walkData(subSchema(s, k), v[k], `${p}.${k}`, out);
  }
}
function walkData(s, v, p, out) {
  if (Object.is(s, true)) return;
  if (Object.is(s, false)) {
    out.push(`${p} is not in the schema`);
    return;
  }
  if (s.type !== undefined && !fitsType(s.type, v)) {
    out.push(`${p} is ${dataType(v)}; it takes ${TYPE_WORDS[s.type]}`);
    return;
  }
  if (Array.isArray(s.enum) && !s.enum.includes(v)) {
    out.push(`${p}=${JSON.stringify(v)} is not one of ${s.enum.join(", ")}`);
    return;
  }
  if (typeof v === "string") validateStringValue(s, v, p, out);
  else if (typeof v === "number") validateNumberValue(s, v, p, out);
  else if (Array.isArray(v)) validateArrayValue(s, v, p, out);
  else if (plainMap(v)) validateObjectValue(s, v, p, out);
}
export function validateData(spec, value, path) {
  const out = [];
  walkData(spec, value, path, out);
  return out;
}
export function allows(spec, raw, value) {
  if (Array.isArray(spec.enum)) return spec.enum.includes(raw.replace(/^(["'])(.*)\1$/, "$2"));
  if (spec.type === "boolean") return raw === "true" || raw === "false";
  if (spec.type === "integer") {
    const n = Number(raw);
    return (
      /^(0|[1-9][0-9]*)$/.test(raw) &&
      n >= (spec.minimum ?? 0) &&
      (spec.maximum === undefined || n <= spec.maximum)
    );
  }
  if (spec.type === "string") {
    if (!/^(["']).*\1$/.test(raw) && plainNonString(raw)) return false;
    const broken = [];
    validateStringValue(spec, value, "", broken);
    return broken.length === 0;
  }
  return false;
}

export function written(spec, value) {
  if (spec.type !== "string" || Array.isArray(spec.enum)) return value;
  return /^[A-Za-z0-9_./-]+$/.test(value) && !plainNonString(value) ? value : JSON.stringify(value);
}

export const AGAINST = "written_against";
export const PROVENANCE = "provenance";
export const META_KEYS = new Set(["$schema", AGAINST, PROVENANCE]);
export const defaultText = (spec) =>
  ["string", "number", "boolean"].includes(typeof spec.default) ? String(spec.default) : null;
export function parseSource(value) {
  if (value === "default") return { source: "default", seen: null };
  const m = /^chosen(?: \(default (.*)\))?$/.exec(value);
  return m ? { source: "chosen", seen: m[1] ?? null } : null;
}
export function sourceText(source, seen) {
  const text = source === "chosen" && seen !== null ? `chosen (default ${seen})` : source;
  return /^[a-z]+(?: \(default [A-Za-z0-9_./@+-]+\))?$/.test(text) ? text : JSON.stringify(text);
}

export const contentLine = (line) => {
  const t = trimWs(line);
  return t !== "" && t[0] !== "#" && !/^(---|\.\.\.|%)/.test(line);
};
const makeBlockNode = (raw) => ({ raw, keys: new Map(), dup: new Set(), list: false });
function adoptSameIndentItem(stack, indent, item) {
  const same = stack.at(-1);
  if (same.indent !== indent) return false;
  const owner = same.seq ?? (same.at && same.at.raw === "" && !same.at.keys.size ? same.at : null);
  if (item && owner) {
    owner.list = true;
    stack[stack.length - 1] = { indent, at: null, seq: owner };
    return true;
  }
  stack.pop();
  return false;
}
function insertBlockLine(line, stack) {
  const indent = indentOf(line);
  const t = trimWs(line);
  const item = t === "-" || t.startsWith("- ");
  while (stack.at(-1).indent > indent) stack.pop();
  if (adoptSameIndentItem(stack, indent, item)) return;
  const parent = stack.at(-1).at;
  if (parent === null) return;
  const m = item ? null : splitKeyLine(t);
  if (!m) {
    if (item) parent.list = true;
    stack.push({ indent, at: null, seq: item ? parent : undefined });
    return;
  }
  const key = trimWs(m.written);
  const child = makeBlockNode(trimWs(stripComment(m.rest ?? "")));
  if (parent.keys.has(key)) parent.dup.add(key);
  else parent.keys.set(key, child);
  stack.push({ indent, at: child });
}
function blockTree(text) {
  const root = makeBlockNode("");
  const stack = [{ indent: -1, at: root }];
  for (const l of text.replace(/^\ufeff/, "").split("\n")) {
    const line = l.replace(/\r$/, "");
    if (contentLine(line)) insertBlockLine(line, stack);
  }
  return root;
}

function checkObjectEntry(path, spec, k, child, ctx) {
  if (spec.propertyNames !== undefined) {
    for (const msg of validateData(spec.propertyNames, k, `${path} key ${JSON.stringify(k)}`))
      ctx.report(msg);
  }
  const sub = subSchema(spec, k);
  if (Object.is(sub, false)) ctx.report(`${path}.${k} is not in the schema`);
  else if (!Object.is(sub, true)) checkValue(`${path}.${k}`, sub, child, ctx);
}

function checkObjectNode(path, spec, node, values, ctx) {
  const { raw } = node;
  if (node.list || raw.startsWith("[")) {
    ctx.report(`${path} holds a list; it takes ${values}`);
    return;
  }
  if (isNull(raw)) {
    ctx.report(`${path} is null; it takes ${values}`);
    return;
  }
  if (raw !== "") {
    ctx.report(`${path}=${raw} is not a map; it takes ${values}`);
    return;
  }
  if (!node.keys.size) {
    ctx.report(`${path} is empty; it takes ${values}`);
    return;
  }
  for (const k of node.dup) ctx.report(`${path}.${k} is set more than once`);
  for (const k of spec.required ?? [])
    if (!node.keys.has(k)) ctx.report(`${path}.${k} is required`);
  for (const [k, child] of node.keys) checkObjectEntry(path, spec, k, child, ctx);
}

function checkScalarNode(path, spec, node, values, ctx) {
  const { raw } = node;
  if (node.keys.size || node.list || isFlow(raw)) {
    ctx.report(
      `${path} holds a map or a list${raw ? ` (${path}=${raw})` : ""}; it takes ${values}`,
    );
  } else if ((raw === '""' || raw === "''") && !allows(spec, raw, "")) {
    ctx.report(`${path} is an empty string (${path}=${raw}); it takes ${values}`);
  } else if (raw === "") {
    ctx.report(`${path} is empty; it takes ${values}`, true);
  } else if (isNull(raw)) {
    ctx.report(`${path} is null; ${path}=${raw} is not ${values}`, true);
  } else if (!allows(spec, raw, ctx.valueAt(path))) {
    ctx.report(`${path}=${raw} is not ${values}`, true);
  }
}

function checkValue(path, spec, node, ctx) {
  if (spec.type === "array" && checksData(spec)) {
    const value = ctx.dataAt(path);
    if (value === undefined)
      ctx.report(`${path} could not be read as typed data; check its quoting and indentation`);
    else for (const msg of validateData(spec, value, path)) ctx.report(msg);
    return;
  }
  const values = allowedText(spec);
  if (values === null) {
    const shape = badPattern(spec)
      ? `pattern ${spec.pattern} does not compile as a JavaScript u-flag regular expression`
      : `type ${spec.type ?? "unset"}`;
    ctx.report(
      `${path} uses a schema shape setup-apply does not check (${shape}); edit it by hand`,
    );
    return;
  }
  if (isObject(spec)) checkObjectNode(path, spec, node, values, ctx);
  else checkScalarNode(path, spec, node, values, ctx);
}

export function topLevelLines(text) {
  const content = text
    .replace(/^\ufeff/, "")
    .split("\n")
    .map((line, at) => ({ line: line.replace(/\r$/, ""), at }))
    .filter(({ line }) => contentLine(line));
  const base = content.length ? indentOf(content[0].line) : 0;
  return content
    .filter(({ line }) => indentOf(line) === base)
    .map(({ line, at }) => ({ at, m: splitKeyLine(trimWs(line)) }))
    .filter(({ m }) => m)
    .map(({ at, m: { written, rest } }) => ({
      at,
      written,
      key: trimWs(written),
      raw: trimWs(stripComment(rest ?? "")),
    }));
}

const isFlow = (raw) => /^[[{]/.test(raw);
const holdsCollection = (records, key, raw) =>
  isFlow(raw) || records.some((r) => r.top === key && r.nested);
const isWs = (c) => c === " " || c === "\t";
export function trimWs(s) {
  let a = 0;
  let b = s.length;
  while (a < b && isWs(s[a])) a++;
  while (b > a && isWs(s[b - 1])) b--;
  return s.slice(a, b);
}
export const indentOf = (line) => line.length - line.replace(/^ +/, "").length;

function unescapeDoubleQuote(e, c) {
  if (e === '"' || e === "\\" || e === "/") return e;
  return e === "t" ? "\t" : c + e;
}

function quotedKey(s) {
  const q = s[0];
  let value = "";
  for (let i = 1; i < s.length; i++) {
    const c = s[i];
    if (c === q) {
      if (q === "'" && s[i + 1] === "'") {
        value += "'";
        i++;
        continue;
      }
      return { value, end: i + 1 };
    }
    if (q === '"' && c === "\\" && i < s.length - 1) {
      value += unescapeDoubleQuote(s[++i], c);
      continue;
    }
    value += c;
  }
  return null;
}

function readKeyHead(s) {
  if (s[0] === '"' || s[0] === "'") {
    const q = quotedKey(s);
    if (!q) return null;
    let colon = q.end;
    while (colon < s.length && isWs(s[colon])) colon++;
    return s[colon] === ":" ? { written: q.value, colon } : null;
  }
  const colon = s.search(/["':]/);
  if (colon < 1 || s[colon] !== ":") return null;
  let end = colon;
  while (end > 1 && isWs(s[end - 1])) end--;
  return { written: s.slice(0, end), colon };
}

function splitKeyLine(s) {
  const head = readKeyHead(s);
  if (!head) return null;
  let at = head.colon + 1;
  if (at === s.length) return { written: head.written, rest: undefined };
  if (!isWs(s[at])) return null;
  while (at < s.length && isWs(s[at])) at++;
  return { written: head.written, rest: s.slice(at) };
}

function stripComment(s) {
  if (s[0] === "#") return "";
  for (let i = 0; i < s.length; ) {
    if (!isWs(s[i])) {
      i++;
      continue;
    }
    let end = i;
    while (end < s.length && isWs(s[end])) end++;
    if (s[end] === "#") return s.slice(0, i);
    i = end;
  }
  return s;
}

export function flatten(text) {
  let doc;
  try {
    doc = parse(text, { source: true });
  } catch (e) {
    if (e instanceof YamlSubsetError) return { error: e.message };
    throw e;
  }
  const records = [];
  const walk = (node, path) => {
    if (node === null) return;
    if (typeof node === "string") {
      const dot = path.indexOf(".");
      records.push({
        path,
        top: trimWs(dot === -1 ? path : path.slice(0, dot)),
        nested: dot !== -1,
        value: node,
      });
      return;
    }
    const entries = Array.isArray(node) ? node.entries() : node;
    for (const [k, v] of entries) walk(v, path === null ? String(k) : `${path}.${k}`);
  };
  walk(doc, null);
  return { records };
}

function longestTreeKey(node, rest) {
  let hit = null;
  for (const k of node.keys.keys()) {
    if ((rest === k || rest.startsWith(`${k}.`)) && (hit === null || k.length > hit.length))
      hit = k;
  }
  return hit;
}

function unread(records, tree) {
  const missed = [];
  for (const { path } of records) {
    let node = tree;
    let rest = path.split(".").map(trimWs).join(".");
    while (rest !== "" && !node.list && !isFlow(node.raw)) {
      const hit = longestTreeKey(node, rest);
      if (hit === null) {
        missed.push(path);
        break;
      }
      node = node.keys.get(hit);
      rest = rest.slice(hit.length + 1);
    }
  }
  return missed;
}

function reportUnknownTopKeys({ tops, records, keys, twice, add }) {
  const known = (k) => META_KEYS.has(k) || Object.hasOwn(keys, k);
  for (const key of new Set([...tops.map((t) => t.key), ...records.map((r) => r.top)])) {
    if (known(key) || twice.has(key)) continue;
    const raw = tops.find((t) => t.key === key)?.raw ?? "";
    if (holdsCollection(records, key, raw))
      add("file", `key ${key} is not in the schema and holds a map or a list`);
    else add("unknown", `key ${key} is not in the schema`);
  }
}

function validateTopKeys({ tops, records, keys, exactKeyNames, add }) {
  const count = new Map();
  for (const { key, written } of tops) {
    count.set(key, (count.get(key) ?? 0) + 1);
    if (exactKeyNames && written !== key)
      add("file", `key "${written}" has spaces around its name`);
  }
  const twice = new Set([...count].filter(([, n]) => n > 1).map(([k]) => k));
  for (const key of twice) {
    const own = Object.hasOwn(keys, key);
    add(
      own ? "value" : "file",
      `key ${key} is set more than once (it appears ${count.get(key)} times)`,
      own ? key : null,
    );
  }
  reportUnknownTopKeys({ tops, records, keys, twice, add });
  return twice;
}

function validateAgainstMeta({ tops, records, twice, scalarKind, add }) {
  const against = tops.find((t) => t.key === AGAINST);
  if (!against || twice.has(AGAINST)) return;
  if (holdsCollection(records, AGAINST, against.raw))
    add("file", `${AGAINST} holds a map or a list; it takes <plugin>@<version>`);
  else if (against.raw === "" || isNull(against.raw))
    add(scalarKind, `${AGAINST} is empty or null; it takes <plugin>@<version>`);
}

function validateProvenanceMeta({ tree, keys, twice, scalarKind, valueAt, problems, add }) {
  const recorded = tree.keys.get(PROVENANCE);
  if (!recorded || twice.has(PROVENANCE)) return;
  const form = "default, chosen or chosen (default <value>)";
  if (recorded.list || isFlow(recorded.raw))
    add("file", `${PROVENANCE} holds a list; it takes a block map of <key>: ${form}`);
  else if (recorded.raw !== "")
    add(
      scalarKind,
      `${PROVENANCE}=${recorded.raw} is not a map; it takes a block map of <key>: ${form}`,
    );
  for (const [k, entry] of recorded.list ? [] : recorded.keys) {
    const at = `${PROVENANCE}.${k}`;
    if (entry.keys.size || entry.list || isFlow(entry.raw))
      add("file", `${at} holds a map or a list; it takes ${form}`);
    else if (!parseSource(valueAt(at))) add("file", `${at}=${entry.raw} is not ${form}`);
    else if (!Object.hasOwn(keys, k))
      problems.push({
        kind: "unknown",
        key: null,
        msg: `${at} names a key outside the schema`,
        fixable: false,
        entry: true,
      });
  }
}

function validateSchemaMeta({ tops, records, schemaKey, add }) {
  const schemaLine = schemaKey && tops.find((t) => t.key === "$schema");
  if (!schemaLine) return;
  const scalar = records.find((r) => r.top === "$schema" && !r.nested);
  if (holdsCollection(records, "$schema", schemaLine.raw))
    add("file", "$schema holds a map or a list; it takes one schema URL string");
  else if (!scalar || scalar.value === "" || isNull(schemaLine.raw))
    add("file", "$schema is empty or null; it takes one schema URL string");
}

function validateMetaEntries(ctx) {
  validateAgainstMeta(ctx);
  validateProvenanceMeta(ctx);
}

export function validate(
  text,
  { keys, exactKeyNames = false, schemaKey = false, recording = false },
) {
  const parsed = flatten(text);
  if (parsed.error) return [{ kind: "parse", key: null, msg: parsed.error, fixable: false }];
  const { records } = parsed;
  const parsedValues = new Map(records.map((r) => [r.path, r.value]));
  const valueAt = (path) => parsedValues.get(path) ?? "";
  let data;
  try {
    data = parse(text);
  } catch {
    data = undefined;
  }
  const dataAt = (path) => {
    let v = data;
    for (const step of path.split(".")) {
      if (!plainMap(v) && !Array.isArray(v)) return undefined;
      v = Object.hasOwn(v, step) ? v[step] : undefined;
    }
    return v;
  };
  const tree = blockTree(text);
  const tops = topLevelLines(text);
  const problems = [];
  const add = (kind, msg, key = null, fixable = false) =>
    problems.push({ kind, key, msg, fixable });
  const twice = validateTopKeys({ tops, records, keys, exactKeyNames, add });
  for (const [k, spec] of Object.entries(keys)) {
    const node = tree.keys.get(k);
    if (!node) continue;
    checkValue(k, spec, node, {
      valueAt,
      dataAt,
      report: (msg, fixable = false) => add("value", msg, k, fixable && !isCollection(spec)),
    });
  }
  validateMetaEntries({
    tops,
    records,
    tree,
    keys,
    twice,
    scalarKind: recording ? "file" : "unknown",
    valueAt,
    problems,
    add,
  });
  for (const path of unread(records, tree)) {
    const top = trimWs(path.split(".")[0]);
    const own = Object.hasOwn(keys, top);
    add(
      own ? "value" : "file",
      `${path} is read differently by the YAML parser; check its quoting and indentation`,
      own ? top : null,
    );
  }
  validateSchemaMeta({ tops, records, schemaKey, add });
  return [...new Map(problems.map((p) => [p.msg, p])).values()];
}
