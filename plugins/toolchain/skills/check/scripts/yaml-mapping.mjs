class MalformedYaml extends Error {}

const DOUBLE_QUOTED =
  /"(?:[^"\\]|\\(?:[0abtnvfre "/\\N_LP\t\r\n]|x[\da-fA-F]{2}|u[\da-fA-F]{4}|U[\da-fA-F]{8}))*"/y;
const SINGLE_QUOTED = /'(?:[^']|'')*'/y;
const FLOW_PLAIN =
  /(?:[^\s,[\]{}"'#&*!|>%@`:?-]|[:?-](?=[^\s,[\]{}]))(?:(?!\s#|:(?:[\s,[\]{}]|$))[^,[\]{}])*/y;
const FLOW_GAP = /(?:\s|(?<=\s)#[^\n]*)*/y;
const FLOW_CLOSE = { "[": "]", "{": "}" };
const QUOTED = { '"': DOUBLE_QUOTED, "'": SINGLE_QUOTED };

const DASHES = /^ *(?:- +|-$)*/;
const KEY =
  /^("(?:[^"\\]|\\.)*"|'(?:[^']|'')*'|(?:[^\s"'#&*!|>%@`[\]{},:?-]|[:?-](?=\S))(?:(?!\s#|:(?:\s|$)).)*?) *:(?: +|$)/;
const PROPERTIES = /^(?:[&!]\S*(?: +|$))+/;
const BLOCK_SCALAR = /^[|>](?:[+-]?[1-9]?|[1-9][+-])$/;
const PLAIN_START = /^(?:[^"'#&*!|>%@`[\]{},:?-]|[:?-]\S)/;
const KEY_MARK = /:(?:\s|$)/;
const COMMENT = /(?:^|\s)#.*$/;
const BLANK = /^\s*(?:#|$)/;
const DOCUMENT_START = /^---(?:\s+#.*)?\s*$/;
const DOCUMENT_END = /(?<=[\r\n])\.{3}\s*$/;

const NULL = /^(?:null|~)$/i;
const QUOTES = /^(["'])(.*)\1$/;

const indentOf = (line) => line.length - line.trimStart().length;

function endOf(pattern, text, at) {
  pattern.lastIndex = at;
  if (!pattern.test(text)) throw new MalformedYaml("unreadable value");
  return pattern.lastIndex;
}

const skipGap = (text, at) => endOf(FLOW_GAP, text, at);

function flowEntryEnd(text, at, close) {
  let end = skipGap(text, nodeEnd(text, at));
  if (text[end] === ":") {
    end = skipGap(text, end + 1);
    if (text[end] !== "," && text[end] !== close) end = skipGap(text, nodeEnd(text, end));
  }
  if (text[end] === ",") return skipGap(text, end + 1);
  if (text[end] === close) return end;
  throw new MalformedYaml("unterminated flow collection");
}

function nodeEnd(text, at) {
  const close = FLOW_CLOSE[text[at]];
  if (!close) return endOf(QUOTED[text[at]] ?? FLOW_PLAIN, text, at);
  let end = skipGap(text, at + 1);
  while (text[end] !== close) end = flowEntryEnd(text, end, close);
  return end + 1;
}

function countWhile(lines, test) {
  const stop = lines.findIndex((line) => !test(line));
  return stop === -1 ? lines.length : stop;
}

function continuationLines(value, following, parentIndent) {
  const isDeeper = (line) => !line.trim() || indentOf(line) > parentIndent;
  const uncommented = value.replace(COMMENT, "").trimEnd();
  if (BLOCK_SCALAR.test(uncommented)) return countWhile(following, isDeeper);
  if (/^["'[{]/.test(value)) {
    const text = [value, ...following].join("\n");
    const end = nodeEnd(text, 0);
    const [after] = text.slice(end).split("\n", 1);
    if (!/^\s*(?:$|(?<=\s)#)/.test(after)) throw new MalformedYaml("text after a value");
    return text.slice(0, end).split("\n").length - 1;
  }
  if (!PLAIN_START.test(value) || KEY_MARK.test(uncommented))
    throw new MalformedYaml("unreadable plain value");
  if (uncommented !== value.trimEnd()) return 0;
  return countWhile(
    following,
    (line) => isDeeper(line) && !KEY_MARK.test(line) && !COMMENT.test(line),
  );
}

function readNodes(text) {
  const lines = text
    .replace(/^\ufeff/, "")
    .replace(DOCUMENT_END, "")
    .split(/\r\n|\r|\n/);
  const opening = lines.findIndex((line) => !BLANK.test(line) && !line.startsWith("%"));
  const nodes = [];
  for (let i = DOCUMENT_START.test(lines[opening]) ? opening + 1 : 0; i < lines.length; i++) {
    if (BLANK.test(lines[i])) continue;
    const [dashes] = lines[i].match(DASHES);
    for (const { index } of dashes.matchAll(/-/g)) nodes.push({ indent: index });
    const content = lines[i].slice(dashes.length);
    const entry = content.match(KEY);
    if (entry) nodes.push({ indent: dashes.length, key: entry[1].replace(QUOTES, "$2") });
    const value = content.slice(entry?.[0].length ?? 0).replace(PROPERTIES, "");
    if (!value || value.startsWith("#")) continue;
    const parent = nodes.at(-1);
    if (!entry && !dashes.includes("-"))
      throw new MalformedYaml("not a mapping entry or list item");
    const continued = continuationLines(value, lines.slice(i + 1), parent.indent);
    parent.value = [value, ...lines.slice(i + 1, i + 1 + continued)].join("\n");
    i += continued;
  }
  return nodes;
}

function blockEnd(nodes, start) {
  const { indent, key: firstKey } = nodes[start];
  const isMapping = firstKey !== undefined;
  const keys = new Set();
  let at = start;
  while (nodes[at]?.indent === indent && (nodes[at].key !== undefined) === isMapping) {
    const { key, value } = nodes[at];
    if (isMapping && keys.has(key)) throw new MalformedYaml("duplicate key");
    keys.add(key);
    at++;
    const next = nodes[at];
    const isNested =
      next &&
      (next.indent > indent || (isMapping && next.indent === indent && next.key === undefined));
    if (isNested && value === undefined) at = blockEnd(nodes, at);
  }
  return at;
}

export function parsesAsMapping(text) {
  try {
    const nodes = readNodes(text);
    return nodes[0]?.key !== undefined && blockEnd(nodes, 0) === nodes.length;
  } catch (error) {
    if (error instanceof MalformedYaml) return false;
    throw error;
  }
}

export const isEmptyDocument = (text) =>
  text.split(/\r\n|\r|\n/).every((line) => BLANK.test(line) || DOCUMENT_START.test(line));

const uncomment = (value) => value.replace(COMMENT, "").trimEnd();

function scalarText(value) {
  const text = QUOTED[value[0]] ? value.slice(1, nodeEnd(value, 0) - 1) : uncomment(value);
  return text.replace(/\s*\n\s*/g, " ");
}

function isEmptyValue(value) {
  const close = FLOW_CLOSE[value[0]];
  return close ? value[skipGap(value, 1)] === close : NULL.test(uncomment(value));
}

function namesInBlock(nodes) {
  const isMapping = nodes[0]?.key !== undefined;
  if (isMapping) return [undefined];
  const names = [];
  let keyIndent;
  for (const { indent, key, value } of nodes) {
    if (key === undefined && indent === nodes[0].indent) {
      names.push(undefined);
      keyIndent = undefined;
      continue;
    }
    keyIndent ??= indent;
    if (key === "name" && indent === keyIndent && value)
      names[names.length - 1] = scalarText(value);
  }
  return names;
}

export function readItemNames(text, listKey) {
  const nodes = readNodes(text);
  const isTopLevel = ({ indent, key }) => key !== undefined && indent === nodes[0].indent;
  const at = nodes.findIndex((node) => isTopLevel(node) && node.key === listKey);
  if (at === -1) return [];
  const { value } = nodes[at];
  if (value !== undefined) return isEmptyValue(value) ? [] : [undefined];
  const following = nodes.slice(at + 1);
  return namesInBlock(
    following.slice(
      0,
      countWhile(following, (node) => !isTopLevel(node)),
    ),
  );
}
