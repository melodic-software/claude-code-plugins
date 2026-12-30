const MAX_PATTERN_LENGTH = 200;
const MAX_DEPTH = 64;
export const WINDOW = 1024;
const MAX_COST = 4 * WINDOW;
const QUANTIFIER_BRACE = /^\{(\d+)(?:(,)(\d*))?\}/;

const BUILTIN_SOURCES = [
  "(?<![\\p{L}\\p{M}\\p{N}._%+-])[\\p{L}\\p{M}\\p{N}._%+-]+@(?:[\\p{L}\\p{M}\\p{N}-]+(?:\\.[\\p{L}\\p{M}\\p{N}-]+)*\\.\\p{L}[\\p{L}\\p{M}]+|[\\p{L}\\p{M}\\p{N}-]*(?:\\.[\\p{L}\\p{M}\\p{N}-]*)*(?![\\s\\S]))",
  "(?<![A-Za-z0-9])sk-[\\w-]*",
  "(?<![A-Za-z0-9_])gh[pousr]\\\\?_(?:\\w|\\\\_)*",
  "(?<![A-Za-z0-9_])github\\\\?_pat\\\\?_(?:\\w|\\\\_)*",
  "(?<![A-Za-z0-9])xox[abprs]-[\\w-]*",
  "(?<![A-Za-z0-9])AKIA[0-9A-Z]*",
  "(?<![A-Za-z0-9_])eyJ[\\w-]*(?:\\.[\\w-]*){0,2}",
  "-----BEGIN [A-Z ]*PRIVATE KEY(?: BLOCK)?-----[\\s\\S]*?(?:-----END [A-Z ]*PRIVATE KEY(?: BLOCK)?-----|(?![\\s\\S]))",
];

const EXTRA = new WeakSet<RegExp>();

const ANSI = /\u001b(?:\[[0-?]*[ -/]*[@-~]|[@-Z\\^_])/g;

const NOREPLY = /^noreply@/i;
const GITHUB_NOREPLY = /^\d+\+[^@]+@users\.noreply\.github\.com$/i;

const isAllowed = (match: string, offset: number, text: string): boolean =>
  NOREPLY.test(match) ||
  GITHUB_NOREPLY.test(match) ||
  (/^git@/i.test(match) && text[offset + match.length] === ":");

type Group = { quantified: boolean; alternates: boolean };
type Quantifier = { range: number; length: number; repeats: boolean };

const quantifierAt = (source: string, i: number): Quantifier | undefined => {
  const c = source[i];
  let q: Quantifier | undefined;
  if (c === "*" || c === "+") q = { range: WINDOW, length: 1, repeats: true };
  else if (c === "?") q = { range: 2, length: 1, repeats: false };
  else if (c === "{") q = braceQuantifier(source.slice(i));
  if (q && source[i + q.length] === "?") q.length++;
  return q;
};

const braceQuantifier = (rest: string): Quantifier | undefined => {
  const m = QUANTIFIER_BRACE.exec(rest);
  if (!m) return undefined;
  const min = Number(m[1]);
  const max = m[2] === undefined ? min : Number(m[3] || Number.POSITIVE_INFINITY);
  return { range: Math.min(max - min + 1, WINDOW), length: m[0].length, repeats: true };
};

const classEnd = (source: string, start: number): number => {
  for (let i = start + 1; i < source.length; i++) {
    if (source[i] === "\\") i++;
    else if (source[i] === "]") return i;
  }
  return source.length;
};

type Scan = { groups: Group[]; cost: number };

const topOf = ({ groups }: Scan): Group => groups[groups.length - 1] as Group;

const closeGroup = (scan: Scan, q: Quantifier | undefined): boolean => {
  const inner = scan.groups.pop() ?? { quantified: false, alternates: false };
  if (q?.repeats && (inner.quantified || inner.alternates)) return false;
  const parent = topOf(scan) ?? inner;
  parent.quantified ||= inner.quantified || q !== undefined;
  parent.alternates ||= inner.alternates;
  scan.cost *= q?.range ?? 1;
  return true;
};

// Invariant: gives the last position it has read, or undefined where the pattern can backtrack without a bound.
const readAt = (scan: Scan, source: string, i: number): number | undefined => {
  const c = source[i];
  if (c === "\\") return /[1-9k]/.test(source[i + 1] ?? "") ? undefined : i + 1;
  if (c === "[") return classEnd(source, i);
  if (c === "(") {
    scan.groups.push({ quantified: false, alternates: false });
    return source[i + 1] === "?" ? i + 1 : i;
  }
  if (c === ")") {
    const q = quantifierAt(source, i + 1);
    return closeGroup(scan, q) ? i + (q?.length ?? 0) : undefined;
  }
  if (c === "|") {
    topOf(scan).alternates = true;
    return i;
  }
  const q = quantifierAt(source, i);
  if (q === undefined) return i;
  topOf(scan).quantified = true;
  scan.cost *= q.range;
  return i + q.length - 1;
};

const backtrackCost = (source: string): number => {
  const scan: Scan = { groups: [{ quantified: false, alternates: false }], cost: 1 };
  for (let i = 0; i < source.length; i++) {
    const last = readAt(scan, source, i);
    if (last === undefined) return Number.POSITIVE_INFINITY;
    i = last;
  }
  return scan.cost;
};

const compileExtra = (source: string): RegExp | undefined => {
  if (typeof source !== "string" || source.length === 0 || source.length > MAX_PATTERN_LENGTH)
    return undefined;
  if (backtrackCost(source) > MAX_COST) return undefined;
  try {
    const re = new RegExp(source, "g");
    if (re.test("")) return undefined;
    EXTRA.add(re);
    return re;
  } catch {
    return undefined;
  }
};

export function compilePatterns(extra: readonly string[]): {
  patterns: RegExp[];
  invalid: string[];
} {
  const patterns = BUILTIN_SOURCES.map((s) => new RegExp(s, "gu"));
  const invalid: string[] = [];
  for (const source of extra) {
    const re = compileExtra(source);
    if (re) patterns.push(re);
    else invalid.push(source);
  }
  return { patterns, invalid };
}

type Range = [number, number];

function findRanges(text: string, patterns: readonly RegExp[]): Range[] {
  const ranges: Range[] = [];
  const scan = (view: string, origin: (i: number) => number) => {
    const collect = (pattern: RegExp, from: number, to: number) => {
      for (const m of view.slice(from, to).matchAll(pattern)) {
        const at = from + m.index;
        if (m[0] !== "" && !isAllowed(m[0], at, view)) {
          ranges.push([origin(at), origin(at + m[0].length - 1) + 1]);
        }
      }
    };
    for (const pattern of patterns) {
      if (!EXTRA.has(pattern)) {
        collect(pattern, 0, view.length);
        continue;
      }
      for (let from = 0; ; from += WINDOW / 2) {
        collect(pattern, from, from + WINDOW);
        if (from + WINDOW >= view.length) break;
      }
    }
  };
  scan(
    text.replace(ANSI, (s) => "\u0000".repeat(s.length)),
    (i) => i,
  );
  const escapes = [...text.matchAll(ANSI)];
  if (escapes.length > 0) {
    const kept: number[] = [];
    let i = 0;
    for (const m of escapes) {
      for (; i < m.index; i++) kept.push(i);
      i = m.index + m[0].length;
    }
    for (; i < text.length; i++) kept.push(i);
    scan(kept.map((k) => text[k]).join(""), (k) => kept[k] as number);
  }
  ranges.sort((a, b) => a[0] - b[0]);
  const merged: Range[] = [];
  for (const [start, end] of ranges) {
    const last = merged[merged.length - 1];
    if (last && start <= last[1]) last[1] = Math.max(last[1], end);
    else merged.push([start, end]);
  }
  return merged;
}

type Escapes = { all: readonly Range[]; from: number };

// Why: the escape sequences inside a match stay, so that the colors of the text around it stay too.
function maskRange(text: string, [start, end]: Range, escapes: Escapes, mask: string): string {
  let out = "";
  let isMasked = false;
  let at = start;
  const maskTo = (to: number): void => {
    if (to > at && !isMasked) {
      out += mask;
      isMasked = true;
    }
  };
  for (let k = escapes.from; k < escapes.all.length; k++) {
    const [escStart, escEnd] = escapes.all[k] as Range;
    if (escStart >= end) break;
    const from = Math.max(escStart, start);
    maskTo(from);
    at = Math.min(escEnd, end);
    out += text.slice(from, at);
  }
  maskTo(end);
  return out;
}

export function maskText(text: string, patterns: readonly RegExp[], mask: string): string {
  const ranges = findRanges(text, patterns);
  if (ranges.length === 0) return text;
  const all = [...text.matchAll(ANSI)].map((m): Range => [m.index, m.index + m[0].length]);
  let out = "";
  let at = 0;
  let from = 0;
  for (const range of ranges) {
    while (from < all.length && (all[from] as Range)[1] <= range[0]) from++;
    out += text.slice(at, range[0]) + maskRange(text, range, { all, from }, mask);
    at = range[1];
  }
  return out + text.slice(at);
}

const cut = (text: string, ranges: readonly Range[]): { parts: string[]; hidden: string[] } => {
  const parts: string[] = [];
  let at = 0;
  for (const [start, end] of ranges) {
    parts.push(text.slice(at, start));
    at = end;
  }
  parts.push(text.slice(at));
  return { parts, hidden: ranges.map(([start, end]) => text.slice(start, end)) };
};

export function splitMatches(
  text: string,
  patterns: readonly RegExp[],
): { parts: string[]; hidden: string[] } {
  return cut(text, findRanges(text, patterns));
}

const FENCE = /^ {0,3}(```|~~~)/;
const BLANK = /^[ \t]*$/;

const fenceAfter = (fence: string | undefined, line: string): string | undefined => {
  const marker = FENCE.exec(line)?.[1];
  if (marker === undefined) return fence;
  if (fence === undefined) return marker;
  return fence === marker ? undefined : fence;
};

function blockSpans(text: string): Range[] {
  const out: Range[] = [];
  let start = -1;
  let end = 0;
  let at = 0;
  let fence: string | undefined;
  for (const line of text.split("\n")) {
    if (fence === undefined && BLANK.test(line)) {
      if (start >= 0) out.push([start, end]);
      start = -1;
    } else {
      fence = fenceAfter(fence, line);
      if (start < 0) start = at;
      end = at + line.length;
    }
    at += line.length + 1;
  }
  if (start >= 0) out.push([start, end]);
  return out;
}

export function blocks(text: string): string[] {
  return blockSpans(text).map(([start, end]) => text.slice(start, end));
}

export function splitBlocks(
  text: string,
  patterns: readonly RegExp[],
): { block: string; parts: string[]; hidden: string[] }[] {
  const ranges = findRanges(text, patterns);
  return blockSpans(text).map(([start, end]) => {
    const inside = ranges
      .filter(([s, e]) => s < end && e > start)
      .map(([s, e]): Range => [Math.max(s, start) - start, Math.min(e, end) - start]);
    const block = text.slice(start, end);
    return { block, ...cut(block, inside) };
  });
}

const isPlain = (value: object): boolean => {
  const proto = Object.getPrototypeOf(value);
  return proto === null || proto === Object.prototype;
};

const walk = (
  value: unknown,
  str: (s: string) => string,
  key: (k: string) => string,
  mask: string,
  depth: number,
): unknown => {
  if (typeof value === "string") return str(value);
  if (value === null || typeof value !== "object") return value;
  if (depth >= MAX_DEPTH) return mask;
  if (Array.isArray(value)) return value.map((v) => walk(v, str, key, mask, depth + 1));
  if (!isPlain(value)) return mask;
  const entries = Object.entries(value);
  const keys = distinct(
    entries.map(([k]) => key(k)),
    mask,
  );
  return Object.fromEntries(
    entries.map(([, v], i) => [keys[i], walk(v, str, key, mask, depth + 1)]),
  );
};

export function distinct(values: readonly string[], mask: string): string[] {
  const isDistinct = (list: readonly string[]) => new Set(list).size === list.length;
  if (isDistinct(values)) return [...values];
  const token = (n: number) => (mask.endsWith("]") ? `${mask.slice(0, -1)} ${n}]` : `${mask} ${n}`);
  const numbered = values.map((v, i) => v.split(mask).join(token(i + 1)));
  return isDistinct(numbered) ? numbered : numbered.map((v, i) => `${v} (${i + 1})`);
}

const mapProps = <P extends object>(
  props: P,
  keys: readonly (keyof P)[],
  str: (s: string) => string,
  mask: string,
  key: (k: string) => string = str,
): P => {
  const out = { ...props };
  for (const k of keys) {
    if (Object.prototype.hasOwnProperty.call(props, k)) {
      out[k] = walk(props[k], str, key, mask, 0) as P[keyof P];
    }
  }
  return out;
};

export function maskProps<P extends object>(
  props: P,
  keys: readonly (keyof P)[],
  patterns: readonly RegExp[],
  mask: string,
): P {
  return mapProps(props, keys, (s) => maskText(s, patterns, mask), mask);
}

const FIELD_NAME = /^[A-Za-z_][A-Za-z0-9_]{0,63}$/;

export function blankProps<P extends object>(
  props: P,
  keys: readonly (keyof P)[],
  patterns: readonly RegExp[],
  mask: string,
): P {
  const builtins = patterns.filter((p) => !EXTRA.has(p));
  return mapProps(
    props,
    keys,
    () => mask,
    mask,
    (k) => (FIELD_NAME.test(k) && findRanges(k, builtins).length === 0 ? k : mask),
  );
}
