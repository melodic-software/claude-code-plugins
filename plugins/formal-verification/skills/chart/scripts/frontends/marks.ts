import { isStrings, type Mark, memo, type Part, type TraceState, type Value } from "../ir.ts";
import { traceStateOf } from "./messages.ts";
import { BRACKET, isSpace, parseValue, tokenEnd, unreadable } from "./value.ts";

const COMMA = 44;

const markTexts = (chunk: string, top: number[], inner: number[]) => {
  if (top.length !== 2) return undefined;
  const [a, b] = top;
  const open = chunk.indexOf("<<", a);
  const close = chunk.lastIndexOf(">>", b);
  const end = chunk.trimEnd().length - 2;
  if (open < 0 || chunk.slice(a + 1, open).trim() || chunk.slice(close + 2, b).trim())
    return undefined;
  if (!chunk.startsWith(">>", end)) return undefined;
  const cuts = [open + 1];
  for (const k of inner) if (k > open && k < close) cuts.push(k);
  cuts.push(close);
  const texts: string[] = [];
  for (let k = 1; k < cuts.length; k++) texts.push(chunk.slice(cuts[k - 1] + 1, cuts[k]));
  return { values: texts, rules: chunk.slice(b + 1, end) };
};

const ruleNames = (v: Value) =>
  typeof v === "object" && v.kind === "set" && isStrings(v.members) ? v.members : undefined;

type Commas = { depth: number; top: number[]; inner: number[] };

const scanLine = (line: string, base: number, commas: Commas) => {
  let last = 0;
  for (let i = 0; i < line.length; ) {
    const c = line.charCodeAt(i);
    if (isSpace(c)) {
      i++;
      continue;
    }
    const j = tokenEnd(line, i);
    if (j === -1) throw unreadable(line + "\n", last);
    if (c === COMMA && commas.depth === 1) commas.top.push(base + i);
    else if (c === COMMA && commas.depth === 2) commas.inner.push(base + i);
    commas.depth += BRACKET[c];
    i = last = j;
  }
};

const readMark = (chunk: string, { top, inner }: Commas, read: (text: string) => Value): Mark => {
  const texts = markTexts(chunk, top, inner);
  const values = texts?.values.map(read) ?? [];
  const broken = texts && ruleNames(read(texts.rules));
  if (!broken)
    throw new Error(`TLC printed a mark that the command cannot read:\n${chunk.slice(0, 2000)}`);
  return { values, broken };
};

export function* readMarks(messages: Iterable<Part>, tag: string): Generator<Mark> {
  const read = memo(parseValue);
  const start = `"${tag}",`;
  const starts = (line: string) =>
    line.startsWith("<<") && line.slice(2).trimStart().startsWith(start);
  let chunk = "";
  let commas: Commas = { depth: 0, top: [], inner: [] };
  for (const line of messages) {
    if (typeof line !== "string" || !(chunk || starts(line))) continue;
    const base = chunk.length;
    chunk += line + "\n";
    scanLine(line, base, commas);
    if (commas.depth > 0) continue;
    const mark = readMark(chunk, commas, read);
    chunk = "";
    commas = { depth: 0, top: [], inner: [] };
    yield mark;
  }
  if (chunk)
    throw new Error(
      `TLC's output ends inside a marked state, so the command cannot tell which rules it breaks:\n${chunk.slice(0, 2000)}`,
    );
}

export function readCounterexample(messages: Iterable<Part>) {
  const trace: TraceState[] = [];
  for (const m of messages) {
    if (typeof m === "string") continue;
    const state = traceStateOf(m);
    if (state) trace.push(state);
  }
  return trace;
}
