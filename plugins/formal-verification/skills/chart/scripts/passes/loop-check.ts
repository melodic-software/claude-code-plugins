import {
  type Arrow,
  append,
  type Bug,
  type Chart,
  holds,
  keysAt,
  type Labels,
  loopOf,
  type Region,
  tupleKey,
  unkey,
  type Walk,
} from "../ir.ts";

type Out = {
  keys: string[][];
  stepsFrom: Map<number, number[]>;
  arrowsFrom: Map<string, Arrow[]>[];
};

const outOf = (regions: Region[], { keys, sorted }: Labels, { from }: Walk): Out => {
  const stepsFrom = new Map<number, number[]>();
  for (const j of sorted) append(stepsFrom, from[j], j);
  const arrowsFrom = regions.map(({ arrows }) => {
    const out = new Map<string, Arrow[]>();
    for (const a of arrows) append(out, a.from, a);
    return out;
  });
  return { keys, stepsFrom, arrowsFrom };
};

const enabledAt = (i: number, { keys, arrowsFrom }: Out) =>
  arrowsFrom.flatMap((out, r) => {
    const rest = keysAt(keys, i).filter((_, o) => o !== r);
    const arrows = (out.get(keys[r][i]) ?? []).filter((a) => holds(a.condition, rest));
    return arrows.map((a) => ({ r, a }));
  });

const statesByCombo = (bug: Bug, keys: string[][], index: Walk["index"]) => {
  const twinsOf = new Map<string, number[]>();
  for (const i of loopOf(bug, index)) append(twinsOf, tupleKey(keysAt(keys, i)), i);
  return twinsOf;
};

export function loopCheck({ regions, loops }: Chart, labels: Labels, walk: Walk, found: Bug[]) {
  if (!loops.length) return;
  const { names, keys, drawnLabels } = labels;
  const out = outOf(regions, labels, walk);
  const takes = (r: number, a: Arrow) => (s: number) =>
    (out.stepsFrom.get(s) ?? []).some(
      (j) => drawnLabels[j] === a.label && keys[r][walk.to[j]] === a.to,
    );
  for (const b of found) {
    const twinsOf = statesByCombo(b, keys, walk.index);
    for (const [combo, twins] of twinsOf)
      for (const { r, a } of enabledAt(twins[0], out)) {
        const next = unkey(combo).with(r, a.to);
        if (twinsOf.has(tupleKey(next)) || twins.some(takes(r, a))) continue;
        const at = [names[r], unkey(a.from).join(" / ")].filter(Boolean).join(" ");
        throw new Error(
          `The chart draws the step ${a.label} out of ${at}, but the ${b.rule.name} loop cannot take it there. Show in a label what stops it.`,
        );
      }
  }
}
