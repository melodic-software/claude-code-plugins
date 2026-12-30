import { type CheckedView, checked, DEFAULT_LIMITS, list, type Value, type Vars } from "../ir.ts";

type Json = boolean | number | string | Json[] | { [key: string]: Json };

const projected = new WeakMap<object, Json>();

let intervalMax = DEFAULT_LIMITS.intervalMax;

export const setIntervalMax = (n: number) => {
  intervalMax = n;
};

const intervalJson = (lo: number, hi: number): Json =>
  hi - lo + 1 > intervalMax ? { lo, hi } : Array.from({ length: hi - lo + 1 }, (_, k) => lo + k);

const functionJson = (keys: Value[], values: Value[]): Json => {
  const fields: [string, Json][] = [];
  for (const [i, key] of keys.entries()) {
    const k = json(key);
    fields.push([typeof k === "object" ? JSON.stringify(k) : String(k), json(values[i])]);
  }
  return Object.fromEntries(fields);
};

const project = (v: Exclude<Value, boolean | number | string>): Json => {
  switch (v.kind) {
    case "model":
      return v.name;
    case "interval":
      return intervalJson(v.lo, v.hi);
    case "set":
      return v.members.map(json);
    case "function":
      return functionJson(v.keys, v.values);
  }
};

export const json = (v: Value): Json => {
  if (typeof v !== "object") return v;
  let j = projected.get(v);
  if (j === undefined) {
    j = project(v);
    projected.set(v, j);
  }
  return j;
};

const projectedVars = new WeakMap<Vars, { [name: string]: Json }>();

const jsonVars = (vars: Vars) => {
  let j = projectedVars.get(vars);
  if (j === undefined) {
    const fields: [string, Json][] = [];
    for (const [name, v] of Object.entries(vars)) fields.push([name, json(v)]);
    j = Object.fromEntries(fields);
    projectedVars.set(vars, j);
  }
  return j;
};

const THEME_COLORS = ["blue", "orange", "purple", "yellow", "teal", "tan", "pink"];

const isFunction = (v: unknown): v is (...args: unknown[]) => unknown => typeof v === "function";

const isPlainObject = (v: unknown): v is { [key: string]: unknown } => {
  if (typeof v !== "object" || v === null) return false;
  const proto = Object.getPrototypeOf(v);
  return proto === Object.prototype || proto === null;
};

const isString = (v: unknown) => typeof v === "string";

const VIEW_EXPORTS = ["state", "step", "group", "colors", "title"];

type Inspect = (value: unknown, options: { breakLength: number }) => string;

const readColors = (
  exported: { [name: string]: unknown } | undefined,
  literal: (v: unknown) => string,
) => {
  const colors: { [group: string]: string } = Object.create(null);
  const bad: string[] = [];
  for (const [name, color] of Object.entries(exported ?? {})) {
    if (typeof color === "string" && THEME_COLORS.includes(color)) colors[name] = color;
    else bad.push(`${JSON.stringify(name)} the color ${literal(color)}`);
  }
  if (bad.length)
    throw new Error(
      `The view's colors give ${list(bad)}. Give each group ${list(THEME_COLORS, "or")}.`,
    );
  return colors;
};

const checkGroup =
  (
    group: (vars: unknown) => unknown,
    colors: { [group: string]: string },
    literal: (v: unknown) => string,
  ) =>
  (vars: Vars) => {
    const g = group(jsonVars(vars));
    if (g !== undefined && !Object.hasOwn(colors, typeof g === "symbol" ? g : String(g)))
      throw new Error(
        `The view's group() returned ${literal(g)}, which colors does not name. Give each group a color in colors.`,
      );
    return g;
  };

export function checkView(
  view: { readonly [name: string]: unknown },
  inspect: Inspect,
): CheckedView {
  const literal = (v: unknown) =>
    typeof v === "string"
      ? JSON.stringify(v)
      : inspect(v, { breakLength: Number.POSITIVE_INFINITY });
  const extra: string[] = [];
  for (const name of Object.keys(view)) if (!VIEW_EXPORTS.includes(name)) extra.push(name);
  if (extra.length)
    throw new Error(
      `The view exports ${list(extra)}, which the command does not read. Export only ${list(VIEW_EXPORTS)}.`,
    );
  const wrong: string[] = [];
  const pick = <T>(name: string, kind: string, fits: (v: unknown) => v is T) => {
    const v = view[name];
    if (v === undefined || fits(v)) return v;
    wrong.push(`${name} must be ${kind}`);
    return undefined;
  };
  const state = pick("state", "a function", isFunction);
  const step = pick("step", "a function", isFunction);
  const group = pick("group", "a function", isFunction);
  const exported = pick("colors", "a plain object", isPlainObject);
  const title = pick("title", "a string", isString);
  if (wrong.length) throw new Error(`The view's ${list(wrong)}.`);
  if (group !== undefined && exported === undefined)
    throw new Error("The view exports group() but no colors. Give each group a color in colors.");
  const colors = readColors(exported, literal);
  return {
    state: state && ((vars: Vars) => state(jsonVars(vars))),
    step:
      step &&
      ((action: string, from: Vars, to: Vars) => step(action, jsonVars(from), jsonVars(to))),
    group: group && checkGroup(group, colors, literal),
    colors,
    title,
    [checked]: true,
  };
}
