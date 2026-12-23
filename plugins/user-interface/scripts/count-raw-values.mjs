#!/usr/bin/env node
import { readFileSync, realpathSync, statSync } from "node:fs";
import { extname } from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";
import { walkFiles } from "./lib/walk.mjs";

/**
 * Counts the colors, lengths, durations, easing curves and shadows written as literals in interface
 * source, each with the names it is assigned to. It reads text, so it needs no parser for the
 * project's stack, and it counts only a value some name takes: a property, an attribute, a variable
 * or a utility class, whose values `_` joins. A number with no unit and a named color are not counted.
 *
 *   count-raw-values.mjs [PATH...]    a folder is searched for interface source, a file is always read
 */
const SOURCE = new Set([
  ".css", ".scss", ".sass", ".less", ".pcss", ".html", ".vue", ".svelte", ".astro", ".js", ".jsx", ".mjs", ".ts", ".tsx",
  ".razor", ".cshtml", ".xaml", ".axaml", ".xml", ".swift", ".kt", ".dart",
]);
const ALPHA_FIRST = new Set([".xaml", ".axaml", ".xml"]);
const MAX_BYTES = 1024 * 1024;
const NAME = /(?<![\w.$-])(-{0,2}[A-Za-z_$@][\w$-]*)["'\]]?\s*[:=]/g;
const LINKS = /^(?:href|src|id|for|to|action)$/i;
const COLOR_FUNCTION = /(?<![A-Za-z0-9])(?:rgba?|hsla?|hwb|oklch|oklab|lch|lab|color)\((?:[^()]|\([^()]*\))*\)/gi;
const HEX = /(?<![A-Za-z0-9&])#(?:[0-9a-f]{8}|[0-9a-f]{6}|[0-9a-f]{3,4})(?![A-Za-z0-9-])(?![^;{}"'`]{0,500}(?<![$#])\{)/gi;
const EASING = /cubic-bezier\([^()]*\)/gi;
const NUMBER = String.raw`(?:\d+(?:\.\d*)?|\.\d+)`;
const DURATION = new RegExp(String.raw`(?<![A-Za-z0-9.#$-])(${NUMBER})(m?s)(?![A-Za-z0-9])`, "gi");
const LENGTH = new RegExp(String.raw`(?<![A-Za-z0-9.#$-])-?(${NUMBER})(px|rem|em|pt|dp|sp)(?![A-Za-z0-9])`, "gi");
const SHADOW = /((?<![\w-])[\w-]*shadow[\w-]*["'\]]?\s*[:=]\s*["'`]?)((?:[^;{}"'`\n]*,\s*\n)*[^;{}"'`\n]*)/gi;

const UTILITY_SHADOW = /(?<![A-Za-z0-9])((?:inset-|drop-|text-)?shadow)-\[([^\]\s]*)\]/gi;

const number = (text) => Number(Number(text).toFixed(6));
const tidy = (text) => text.replace(/[\s_]+/g, " ").trim();
const blank = (text) => text.replace(/[^\n]/g, " ");
const comparing = (a, b) => (a < b ? -1 : a > b ? 1 : 0);

/** The name the value at `index` is assigned to, or null: the utility class it sits in, else the
 * nearest `name:` or `name=` before it in the same declaration. */
function useAt(text, index) {
  const before = text.slice(Math.max(0, index - 400), index);
  const utility = before.match(/([\w-]+)-\[[^\]\s]*$/);
  if (utility) return utility[1].replace(/^-+/, "");
  if (/url\(\s*["']?$/i.test(before)) return null;
  const declaration = before.split(/[;}]|(?<!=)\{/).at(-1);
  return [...declaration.matchAll(NAME)].at(-1)?.[1] ?? null;
}

/** Every literal in one source text, as {kind, value, use}. */
function literals(source) {
  const found = [];
  let text = source
    .replace(/<!--[\s\S]*?-->/g, blank)
    .replace(/\/\*[\s\S]*?\*\//g, blank)
    .replace(/(^|\s)\/\/.*$/gm, blank);
  const take = (kind, pattern, valueOf) => {
    const at = text;
    text = at.replace(pattern, (match, ...rest) => {
      const value = valueOf(match, ...rest);
      const use = value && useAt(at, rest.find((r) => typeof r === "number"));
      if (use && !LINKS.test(use)) found.push({ kind, value, use });
      return value ? blank(match) : match;
    });
  };
  text = text.replace(SHADOW, (match, name, value) => {
    if (!/\d(?:px|rem|em)\b/i.test(value) || /var\(/i.test(value)) return match;
    found.push({ kind: "shadow", value: tidy(value), use: name.match(/[\w-]+/)[0] });
    return name + blank(value);
  });
  text = text.replace(UTILITY_SHADOW, (match, name, value) => {
    if (!/\d(?:px|rem|em)(?![A-Za-z0-9])/i.test(value) || /var\(/i.test(value)) return match;
    found.push({ kind: "shadow", value: tidy(value), use: name });
    return blank(match);
  });
  take("color", COLOR_FUNCTION, (m) => (/^[\w-]+\([\w\s.,%/+-]*\d[\w\s.,%/+-]*\)$/.test(m) ? tidy(m.toLowerCase()) : null));
  take("color", HEX, (m) => {
    const hex = m.toLowerCase();
    return hex.length < 7 ? `#${[...hex.slice(1)].map((c) => c + c).join("")}` : hex;
  });
  take("easing", EASING, (m) => tidy(m.toLowerCase()));
  take("duration", DURATION, (_, n, unit) => (Number(n) ? `${number(unit.toLowerCase() === "s" ? n * 1000 : n)}ms` : null));
  take("length", LENGTH, (_, n, unit) => (Number(n) ? `${number(n)}${unit.toLowerCase()}` : null));
  return found;
}

function hslToRgb(h, s, l) {
  const f = (n) => {
    const k = (n + h / 30) % 12;
    return l - s * Math.min(l, 1 - l) * Math.max(-1, Math.min(k - 3, 9 - k, 1));
  };
  return [f(0), f(8), f(4)];
}

/** The OKLab position of sRGB channels from 0 to 1: https://www.w3.org/TR/css-color-4/#color-conversion-code */
function rgbToOklab(rgb) {
  const [r, g, b] = rgb.map((c) => (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4));
  const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
  const m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  const s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  return [
    0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s,
    1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s,
    0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s,
  ];
}

/** Where a color sits in OKLab, or null for a notation this script does not convert. */
function oklab(value) {
  if (value[0] === "#") return rgbToOklab([1, 3, 5].map((i) => Number.parseInt(value.slice(i, i + 2), 16) / 255));
  const [, name, body] = value.match(/^([a-z]+)\((.*)\)$/) ?? [];
  const parts = body?.split(/[\s,/]+/).filter(Boolean).slice(0, 3) ?? [];
  const at = (i, whole) => (parts[i] === "none" ? 0 : parts[i].endsWith("%") ? (Number(parts[i].slice(0, -1)) / 100) * whole : Number(parts[i].replace(/deg$/, "")));
  if (parts.length < 3) return null;
  let place = null;
  if (name.startsWith("rgb")) place = rgbToOklab([0, 1, 2].map((i) => at(i, 255) / 255));
  else if (name.startsWith("hsl")) place = rgbToOklab(hslToRgb(at(0, 360), at(1, 1), at(2, 1)));
  else if (name === "oklab") place = [at(0, 1), at(1, 0.4), at(2, 0.4)];
  else if (name === "oklch") {
    const hue = (at(2, 360) * Math.PI) / 180;
    place = [at(0, 1), at(1, 0.4) * Math.cos(hue), at(1, 0.4) * Math.sin(hue)];
  }
  return place?.every(Number.isFinite) ? place : null;
}

/** Colors from the darkest, each followed by the nearest one left; the ones with no place come last. */
function nearestFirst(values) {
  const left = values.map((value) => ({ value, place: oklab(value) })).sort((a, b) => comparing(a.value, b.value));
  const placed = left.filter((c) => c.place);
  const out = [];
  while (placed.length) {
    const from = out.at(-1)?.place;
    let best = 0;
    let bestScore = Infinity;
    for (const [i, { place: [l, a, b] }] of placed.entries()) {
      const score = from ? Math.hypot(l - from[0], a - from[1], b - from[2]) : l;
      if (score < bestScore) [best, bestScore] = [i, score];
    }
    out.push(placed.splice(best, 1)[0]);
  }
  return [...out, ...left.filter((c) => !c.place)].map((c) => c.value);
}

const unitOf = (value) => value.replace(/^[\d.]+/, "");
const bySize = (values) => values.sort((a, b) => comparing(unitOf(a), unitOf(b)) || Number.parseFloat(a) - Number.parseFloat(b));
const byText = (values) => values.sort(comparing);
const KINDS = { color: nearestFirst, length: bySize, duration: bySize, easing: byText, shadow: byText };

/** Per kind: the total, the number of distinct values, and each value with its count and its uses.
 * Near values are neighbors in the list; nothing is merged and no distance is called close. A source is
 * its text, or {text, alphaFirst} for a format that writes the alpha of a hex color first, whose
 * eight-digit hex colors are reported in CSS order (#rrggbbaa). */
export function countRawValues(sources) {
  const tallies = Object.fromEntries(Object.keys(KINDS).map((kind) => [kind, new Map()]));
  const all = sources.flatMap((source) => {
    const found = literals(source.text ?? source);
    if (!source.alphaFirst) return found;
    return found.map((f) => (/^#[0-9a-f]{8}$/.test(f.value) ? { ...f, value: `#${f.value.slice(3)}${f.value.slice(1, 3)}` } : f));
  });
  for (const { kind, value, use } of all) {
    const uses = tallies[kind].get(value) ?? new Map();
    tallies[kind].set(value, uses.set(use, (uses.get(use) ?? 0) + 1));
  }
  return Object.fromEntries(
    Object.entries(KINDS).map(([kind, order]) => {
      const values = order([...tallies[kind].keys()]).map((value) => {
        const uses = [...tallies[kind].get(value)].sort((a, b) => b[1] - a[1] || comparing(a[0], b[0]));
        return { value, count: uses.reduce((n, [, times]) => n + times, 0), uses: Object.fromEntries(uses) };
      });
      return [kind, { total: values.reduce((n, v) => n + v.count, 0), unique: values.length, values }];
    }),
  );
}

function main() {
  const { positionals } = parseArgs({ allowPositionals: true, options: {} });
  let truncated = false;
  const onLimit = () => {
    truncated = true;
  };
  const files = (positionals.length ? positionals : [process.cwd()]).flatMap((path) =>
    statSync(path).isDirectory() ? [...walkFiles(path, { onLimit })].filter((f) => SOURCE.has(extname(f).toLowerCase()) && !/\.min\.\w+$/i.test(f)) : [path],
  );
  const skipped = files.filter((f) => statSync(f).size > MAX_BYTES);
  const read = files.filter((f) => !skipped.includes(f));
  const sources = read.map((f) => ({ text: readFileSync(f, "utf8"), alphaFirst: ALPHA_FIRST.has(extname(f).toLowerCase()) }));
  console.log(JSON.stringify({ files: read.length, skipped, truncated, ...countRawValues(sources) }));
}

if (process.argv[1] && realpathSync(process.argv[1]) === realpathSync(fileURLToPath(import.meta.url))) {
  try {
    main();
  } catch (error) {
    console.error(`count-raw-values: ${error.message}`);
    process.exit(2);
  }
}
