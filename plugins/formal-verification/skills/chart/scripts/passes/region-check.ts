import {
  type Arrow,
  append,
  escapeText,
  holds,
  keysAt,
  type Labels,
  type Region,
  tupleKey,
  unkey,
  type Walk,
} from "../ir.ts";

type Move = { from: string[]; text: string; to: string[] };
type Moves = Map<string, Move>;
type Enabled = { i: number; a: Arrow };

const place = (k: string) => escapeText(unkey(k).join(" / "));

const combinations = <T>(lists: Iterable<T[]>) => {
  let product: T[][] = [[]];
  for (const items of lists) {
    const next: T[][] = [];
    for (const c of product) for (const item of items) next.push([...c, item]);
    product = next;
  }
  return product;
};

const startCombos = (regions: Region[]) =>
  combinations(regions.map((r) => r.states.filter((s) => s.start).map((s) => tupleKey(s.path))));

const unsayableArrow = (regions: Region[], names: string[]) => {
  for (const [i, r] of regions.entries())
    for (const a of r.arrows)
      if (a.condition.kind === "tuples")
        return `In ${escapeText(names[i])}, ${escapeText(a.label)} from ${place(a.from)} depends on the other regions in a way that one "and" or "or" condition cannot say.`;
  return undefined;
};

const addMove = (moves: Moves, m: Move) => moves.set(tupleKey([m.from, m.text, m.to]), m);

const enabledAt = (c: string[], regions: Region[]) => {
  const enabled = new Map<string, Enabled[]>();
  for (const [i, r] of regions.entries()) {
    const rest = c.filter((_, k) => k !== i);
    for (const a of r.arrows)
      if (a.from === c[i] && holds(a.condition, rest)) append(enabled, a.label, { i, a });
  }
  return enabled;
};

const oneEachRegion = (list: Enabled[]) => {
  const byRegion = new Map<number, Enabled[]>();
  for (const m of list) append(byRegion, m.i, m);
  return combinations(byRegion.values());
};

const drawnMoves = (combos: Iterable<string[]>, regions: Region[], together: Set<string>) => {
  const drawn: Moves = new Map();
  for (const c of combos)
    for (const [text, list] of enabledAt(c, regions)) {
      const groups = together.has(text) ? oneEachRegion(list) : list.map((m) => [m]);
      for (const group of groups) {
        const to = [...c];
        for (const { i, a } of group) to[i] = a.to;
        addMove(drawn, { from: c, text, to });
      }
    }
  return drawn;
};

const firstMissing = (moves: Moves, others: Moves) => {
  for (const [k, m] of moves) if (!others.has(k)) return m;
  return undefined;
};

export function regionsLie(
  regions: Region[],
  { names, keys, sorted, drawnLabels, together }: Labels,
  { from, to, starts }: Walk,
  order: Int32Array,
) {
  if (names.length < 2) return undefined;
  const combo = (i: number) => keysAt(keys, i);
  const words = (c: string[]) => names.map((n, i) => `${escapeText(n)} ${place(c[i])}`).join(", ");
  const realStarts = new Set<string>();
  for (const i of starts) realStarts.add(tupleKey(combo(i)));
  const falseStart = startCombos(regions).find((c) => !realStarts.has(tupleKey(c)));
  if (falseStart)
    return `The regions chart starts at ${words(falseStart)}, where the model never starts.`;
  const unsayable = unsayableArrow(regions, names);
  if (unsayable) return unsayable;
  const real: Moves = new Map();
  for (const j of sorted) {
    const before = combo(from[j]);
    const after = combo(to[j]);
    if (tupleKey(before) !== tupleKey(after))
      addMove(real, { from: before, text: drawnLabels[j], to: after });
  }
  const combos = new Map<string, string[]>();
  for (const i of order) {
    const c = combo(i);
    combos.set(tupleKey(c), c);
  }
  const drawn = drawnMoves(combos.values(), regions, together);
  const extra = firstMissing(drawn, real);
  if (extra)
    return `The regions chart lets ${words(extra.from)} go to ${words(extra.to)} by ${escapeText(extra.text)}, which the model never does.`;
  const missing = firstMissing(real, drawn);
  if (missing)
    return `The model goes from ${words(missing.from)} to ${words(missing.to)} by ${escapeText(missing.text)}, which the regions chart cannot show.`;
  return undefined;
}
