export const STANDARD_MODULES = [
  "Naturals",
  "Integers",
  "Reals",
  "Sequences",
  "FiniteSets",
  "Bags",
  "TLC",
  "TLCExt",
  "Json",
  "Randomization",
  "RealTime",
  "Toolbox",
];

export const GENERATED_MODULES = ["ChartBound", "ChartRun"];

export const GENERATED_NAMES = [
  ...GENERATED_MODULES,
  "ChartTLC",
  "ChartNaturals",
  "ChartBudget",
  "ChartBroken",
  "ChartMark",
];

export const MAX_LINE_CHARS = 500;

export const MAX_BUG_LINES = 200;

export function fence(text: string) {
  let longest = 0;
  for (const run of text.matchAll(/`+/g)) longest = Math.max(longest, run[0].length);
  const ticks = "`".repeat(Math.max(3, longest + 1));
  return [ticks, text, ticks].join("\n");
}

export { escapeText as escapeMarkdown } from "./ir.ts";

export const capLine = (text: string, max = MAX_LINE_CHARS) =>
  text.length <= max ? text : `${text.slice(0, max)}… (${text.length - max} more characters)`;

export function colonsBeforeHash(s: string) {
  const hits: number[] = [];
  let hash = false;
  for (let i = s.length - 1; i >= 0; i--) {
    const c = s[i];
    if (c === "#") hash = true;
    else if (/\s/u.test(c)) hash = false;
    else if (c === ":" && hash) hits.push(i);
  }
  return hits.reverse();
}

function blockComment(tla: string, start: number) {
  const marks = /\(\*|\*\)|\n/g;
  marks.lastIndex = start;
  let depth = 0;
  let text = " ";
  for (let m = marks.exec(tla); m; m = marks.exec(tla)) {
    if (m[0] === "\n") text += "\n";
    else depth += m[0] === "(*" ? 1 : -1;
    if (!depth) return { text, end: marks.lastIndex };
  }
  return { text, end: tla.length };
}

export function stripComments(text: string) {
  const tla = text.slice(Math.max(0, text.search(/-{4,}[ \t]*MODULE\b/)));
  const special = /"(?:\\.|[^"\\\n])*"?|\(\*|\\\*[^\n]*/g;
  let out = "";
  let from = 0;
  for (let m = special.exec(tla); m; m = special.exec(tla)) {
    out += tla.slice(from, m.index);
    if (m[0] === "(*") {
      const comment = blockComment(tla, m.index);
      out += comment.text;
      special.lastIndex = comment.end;
    } else if (m[0].startsWith('"')) out += m[0];
    from = special.lastIndex;
  }
  return out + tla.slice(from);
}

export function moduleName(tla: string) {
  return /^-{4,}\s*MODULE\s+(\w+)\s*-{4,}/m.exec(stripComments(tla))?.[1];
}

export function referencedModules(tla: string) {
  const text = stripComments(tla);
  const found = new Set<string>();
  for (const [, names] of text.matchAll(/\bEXTENDS\s+(\w+(?:\s*,\s*\w+)*)/g))
    for (const name of names.split(",")) found.add(name.trim());
  for (const [, name] of text.matchAll(/\bINSTANCE\s+(\w+)/g)) found.add(name);
  return [...found];
}

export const usesGeneratedName = (tla: string) => {
  const text = stripComments(tla);
  return GENERATED_NAMES.find((name) => new RegExp(`\\b${name}\\b`).test(text));
};

export const shadowsStandard = (name: string) =>
  STANDARD_MODULES.includes(name) || GENERATED_MODULES.includes(name) || name.startsWith("_");
