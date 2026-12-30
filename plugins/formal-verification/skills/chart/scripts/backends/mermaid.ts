import { colonsBeforeHash } from "../guard.ts";
import { append, byText, type Chart, type ChartState, type Region, tupleKey } from "../ir.ts";

const BLANK = /\p{White_Space}/u;
const SAFE = /^[\p{L}\p{N} !'()+,\-./=?[\]"_|@{}:\\^%<>]$/u;
const HAZARD = /:(?=:|$)|\\(?=n)|%(?=%)|<(?=[\p{L}/!?])|_(?![\p{L}\p{N}])|(?<![\p{L}\p{N}])_/giu;
const DIRECTION = /(direction)\s+(?=LR|RL|TB|BT)/gi;
const DOUBLE_BRACKET = /\[(?=\[)/g;
const C4 = /C4(?=Container|Component|Dynamic|Deployment)/g;
const UNDRAWN = /[\0\x80-\x9f]/;
const REWRITTEN = ["ﬂ°", "¶ß"];
const MARKER = /(?<=marker-end=)"/g;
const firstOf = new Map<number, number>();
for (const pair of REWRITTEN) {
  const [first, second] = [...pair].map((c) => c.codePointAt(0) ?? 0);
  firstOf.set(second, first);
}
const KEPT = 0;
const BLANKED = 1;
const DROPPED = 2;
const CODED = 3;
const JOINS = 4;
const kindOf = (n: number) => {
  const c = String.fromCodePoint(n);
  const kind =
    c === " "
      ? KEPT
      : BLANK.test(c)
        ? BLANKED
        : UNDRAWN.test(c)
          ? DROPPED
          : SAFE.test(c)
            ? KEPT
            : CODED;
  return firstOf.has(n) ? kind | JOINS : kind;
};
const ASCII = Uint8Array.from({ length: 128 }, (_, n) => kindOf(n));
const wide = new Map<number, number>();
const kindAt = (n: number) => {
  if (n < 128) return ASCII[n];
  let kind = wide.get(n);
  if (kind === undefined) {
    kind = kindOf(n);
    wide.set(n, kind);
  }
  return kind;
};
const REPLACED: { [kind: number]: string } = { [BLANKED]: " ", [DROPPED]: "" };
const codePointAt = (s: string, i: number) => {
  const n = s.codePointAt(i) ?? 0;
  return n >= 0xd800 && n <= 0xdfff ? 0xfffd : n;
};
const encode = (s: string, ref: (n: number) => string) => {
  let out = "";
  let run = 0;
  let last = -1;
  const cut = (i: number, text: string, next: number) => {
    out += s.slice(run, i) + text;
    run = next;
  };
  for (let i = 0; i < s.length; ) {
    const n = codePointAt(s, i);
    const end = i + (n > 0xffff ? 2 : 1);
    const kind = kindAt(n) & ~JOINS;
    const joined = kindAt(n) >= JOINS && firstOf.get(n) === last;
    if (joined) cut(i, ref(0x2060), i);
    if (kind !== KEPT) cut(i, REPLACED[kind] ?? ref(n), end);
    if (kind !== DROPPED) last = n;
    i = end;
  }
  return out + s.slice(run);
};
const code = (s: string, ref: (n: number) => string) => {
  const t = encode(s, ref).replace(MARKER, `${ref(0x2060)}"`);
  let out = "";
  let from = 0;
  for (const i of colonsBeforeHash(t)) {
    out += t.slice(from, i) + ref(58);
    from = i + 1;
  }
  return (out + t.slice(from)).replace(HAZARD, (c) => ref(c.charCodeAt(0)));
};
const esc = (s: string, quoted = false) => {
  const plain = code(s, (n) => `#${n};`);
  const out = quoted ? plain.replaceAll('"', "#34;") : plain;
  if (!out.trim()) return "#32;";
  const turned = out.replace(DIRECTION, "$1#32;");
  const opened = turned.includes("[[") ? turned.replace(DOUBLE_BRACKET, "#91;") : turned;
  return opened.includes("C4") ? opened.replace(C4, "C#52;") : opened;
};

const or = (names: Iterable<string>) => [...names].sort(byText).join(" or ");

type Edge = { from: string[]; start: boolean; to: string[]; label: string | undefined };

const within = (parent: string[], path: string[]) =>
  path.length >= parent.length && parent.every((p, i) => path[i] === p);
const wayIn = (e: Edge) => tupleKey([e.start, e.from]);

const parentPaths = (states: ChartState[]) => {
  const parents = new Map<string, string[]>();
  for (const s of states)
    for (let i = 1; i < s.path.length; i++) {
      const prefix = s.path.slice(0, i);
      parents.set(tupleKey(prefix), prefix);
    }
  return [...parents.values()].sort((a, b) => a.length - b.length);
};

const enterThrough = (parent: string[], edges: Edge[]) => {
  const into = edges.filter(
    (e) => e.to.length > parent.length && within(parent, e.to) && !within(parent, e.from),
  );
  if (!into.length || into.some((e) => wayIn(e) !== wayIn(into[0]))) return edges;
  const one = into.length === 1;
  const at = edges.indexOf(into[0]);
  const out = edges.filter((e) => !into.includes(e));
  out.splice(
    at,
    0,
    { ...into[0], to: parent, label: one ? into[0].label : undefined },
    ...into.map((e) => ({
      from: parent,
      start: true,
      to: e.to,
      label: one ? undefined : e.label,
    })),
  );
  return out;
};

export function drawnEdges(r: Region): Edge[] {
  let out: Edge[] = [];
  for (const s of r.states)
    if (s.start) out.push({ from: [], start: true, to: s.path, label: undefined });
  for (const s of r.steps)
    out.push({
      from: s.from,
      start: false,
      to: s.to,
      label: s.label + (s.when ? ` [${s.when}]` : ""),
    });
  for (const parent of parentPaths(r.states)) out = enterThrough(parent, out);
  return out;
}

const MARK_STYLES = {
  blue: "fill:#c3e0ff",
  orange: "fill:#f0d3bf",
  purple: "fill:#e3d5ff",
  yellow: "fill:#f0dcbf",
  teal: "fill:#bfe3df",
  tan: "fill:#e5d9ce",
  pink: "fill:#ffcbe6",
  breaks: "fill:#ffecee,stroke:#e72e3b,stroke-width:2.5px,color:#cd2834",
  mayBreak: "fill:#fff3e6,stroke:#e8730c,stroke-width:2.5px,color:#b85a06",
  bugPath: "stroke:#1680f3,stroke-width:2.5px",
  repeats: "stroke:#9b35d6,stroke-width:2.5px,stroke-dasharray:6",
};

type Drawing = {
  colors: Chart["colors"];
  newId: () => string;
  marks: string[];
  used: Set<string>;
  rules: { breaks: Set<string>; mayBreak: Set<string> };
};

const markOf = ({ breaks, works }: ChartState) => {
  if (!breaks.length || works) return undefined;
  return breaks.some((b) => b.always) ? "breaks" : "mayBreak";
};

const markState = (leaf: ChartState, sid: string, { colors, marks, used, rules }: Drawing) => {
  const mark = markOf(leaf);
  if (mark) for (const b of leaf.breaks) rules[mark].add(b.rule.name);
  const color = leaf.group === undefined ? undefined : colors[String(leaf.group)];
  for (const cls of [color, mark, leaf.lead && "bugPath", leaf.repeats && "repeats"]) {
    if (!cls) continue;
    used.add(cls);
    marks.push(`  class ${sid} ${cls}`);
  }
};

const idsOf = (newId: () => string) => {
  const topIds = new Map<string, string>();
  const nestedIds = new Map<string, string>();
  const id = (path: string[]) => {
    const top = path.length === 1;
    const named = top ? topIds : nestedIds;
    const k = top ? path[0] : tupleKey(path);
    const s = named.get(k) ?? newId();
    named.set(k, s);
    return s;
  };
  const known = new Map<string[], string>();
  return (path: string[]) => {
    const s = known.get(path) ?? id(path);
    known.set(path, s);
    return s;
  };
};

const regionLines = (r: Region, drawing: Drawing) => {
  const out: string[] = [];
  const idOf = idsOf(drawing.newId);
  const drawn = drawnEdges(r);
  const line = (e: Edge, indent: string) =>
    `${indent}${e.start ? "[*]" : idOf(e.from)} --> ${idOf(e.to)}${e.label === undefined ? "" : `: ${esc(e.label)}`}`;
  const tree = (prefix: string[], indent: string, below: ChartState[]) => {
    const heads = new Map<string, ChartState[]>();
    for (const s of below) append(heads, s.path[prefix.length], s);
    for (const [head, under] of heads) {
      const path = [...prefix, head];
      const inner = under.filter((s) => s.path.length > path.length);
      if (inner.length) parent(path, indent, inner);
      else for (const leaf of under) state(leaf, head, indent);
    }
  };
  const parent = (path: string[], indent: string, inner: ChartState[]) => {
    out.push(`${indent}state "${esc(path[path.length - 1], true)}" as ${idOf(path)} {`);
    tree(path, `${indent}  `, inner);
    const key = tupleKey(path);
    for (const e of drawn)
      if (e.start && tupleKey(e.from) === key) out.push(line(e, `${indent}  `));
    out.push(`${indent}}`);
  };
  const state = (leaf: ChartState, head: string, indent: string) => {
    const sid = idOf(leaf.path);
    out.push(`${indent}${sid}: ${esc(head)}`);
    markState(leaf, sid, drawing);
  };
  tree([], "  ", r.states);
  for (const e of drawn) if (!e.start || !e.from.length) out.push(line(e, "  "));
  return out;
};

const bodyLines = (regions: Region[], drawing: Drawing) => {
  if (regions.length < 2) return regionLines(regions[0], drawing);
  const body = [`  state "At the same time" as all {`];
  for (const [i, r] of regions.entries()) {
    if (i) body.push("    --");
    body.push(`    state "${esc(r.name, true)}" as r${i} {`);
    for (const line of regionLines(r, drawing)) body.push(`    ${line}`);
    body.push("    }");
  }
  body.push("  }");
  return body;
};

const legendLines = ({ colors, paths, loops }: Chart, { rules, used }: Drawing) => {
  const legend = [
    ...Object.entries(colors),
    [`Breaks ${or(rules.breaks)}`, "breaks"],
    [`Breaks ${or(rules.mayBreak)} in some cases`, "mayBreak"],
    [`Path to the ${or(paths)} bug`, "bugPath"],
    [`Repeats forever, so ${or(loops)} breaks`, "repeats"],
  ].filter(([, cls]) => used.has(cls));
  if (!legend.length) return [];
  return [
    `  state "Legend" as legend {`,
    ...legend.map(([text], i) => `    lg${i}: ${esc(text)}`),
    "  }",
    ...legend.map(([, cls], i) => `  class lg${i} ${cls}`),
  ];
};

export function mermaidLines(chart: Chart) {
  let next = 0;
  const drawing: Drawing = {
    colors: chart.colors,
    newId: () => `s${next++}`,
    marks: [],
    used: new Set(),
    rules: { breaks: new Set(), mayBreak: new Set() },
  };
  const body = bodyLines(chart.regions, drawing);
  const lines: string[] = [];
  const title = chart.title && code(chart.title, (n) => `ﬂ°°${n}¶ß`).replaceAll("<", "ﬂ°°60¶ß");
  if (title) lines.push("---", `title: ${JSON.stringify(title)}`, "---");
  lines.push("stateDiagram-v2");
  if (chart.regions.length > 1) lines.push("  direction LR");
  for (const line of legendLines(chart, drawing)) lines.push(line);
  for (const line of body) lines.push(line);
  for (const [cls, style] of Object.entries(MARK_STYLES))
    if (drawing.used.has(cls)) lines.push(`  classDef ${cls} ${style}`);
  for (const line of drawing.marks) lines.push(line);
  return lines;
}

export const mermaid = (chart: Chart) => mermaidLines(chart).join("\n");
