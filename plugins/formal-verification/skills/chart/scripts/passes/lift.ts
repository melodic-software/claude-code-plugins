import {
  append,
  type Chart,
  type ChartState,
  type ChartStep,
  type Region,
  tupleKey,
  unkey,
} from "../ir.ts";

type Parent = { depth: number; leaves: number };

const parentsOf = (states: ChartState[]) => {
  const parents = new Map<string, Parent>();
  for (const s of states)
    for (let depth = 1; depth < s.path.length; depth++) {
      const prefix = tupleKey(s.path.slice(0, depth));
      const parent = parents.get(prefix);
      if (parent) parent.leaves++;
      else parents.set(prefix, { depth, leaves: 1 });
    }
  return parents;
};

const stepsLeaving = (steps: ChartStep[], parents: Map<string, Parent>) => {
  const leaving = new Map<string, ChartStep[]>();
  for (const s of steps) {
    let same = 0;
    while (same < s.from.length && s.from[same] === s.to[same]) same++;
    for (let i = 1; i < s.from.length; i++) {
      if (i <= same && i < s.to.length) continue;
      const prefix = tupleKey(s.from.slice(0, i));
      if (parents.has(prefix)) append(leaving, prefix, s);
    }
  }
  return leaving;
};

const groupSteps = (steps: ChartStep[]) => {
  const groups = new Map<string, ChartStep[]>();
  for (const s of steps) append(groups, tupleKey([s.label, s.when, s.to]), s);
  return groups.values();
};

const liftToParents = (states: ChartState[], steps: ChartStep[]) => {
  const parents = parentsOf(states);
  if (!parents.size) return steps;
  const leaving = stepsLeaving(steps, parents);
  const removed = new Set<ChartStep>();
  const lifted: ChartStep[] = [];
  for (const [prefix, { leaves }] of [...parents].sort((a, b) => a[1].depth - b[1].depth)) {
    if (leaves < 2) continue;
    const left = (leaving.get(prefix) ?? []).filter((s) => !removed.has(s));
    for (const group of groupSteps(left)) {
      if (group.length < leaves) continue;
      for (const s of group) removed.add(s);
      lifted.push({ ...group[0], from: unkey(prefix) });
    }
  }
  return [...steps.filter((s) => !removed.has(s)), ...lifted];
};

const pathNumbers = (states: ChartState[]) => {
  const known = new Map<string[], number>();
  for (const s of states) known.set(s.path, known.size);
  let numbers: Map<string, number> | undefined;
  const numberOf = (path: string[]) => {
    numbers ??= new Map(states.map((s, i) => [tupleKey(s.path), i]));
    const k = tupleKey(path);
    const i = numbers.get(k) ?? numbers.size;
    numbers.set(k, i);
    return i;
  };
  return (path: string[]) => {
    const i = known.get(path) ?? numberOf(path);
    known.set(path, i);
    return i;
  };
};

const mergeSteps = ({ states, steps }: Region) => {
  const pathIndex = pathNumbers(states);
  const merged = new Map<number | string, ChartStep>();
  for (const s of liftToParents(states, steps)) {
    const f = pathIndex(s.from);
    const t = pathIndex(s.to);
    const k =
      s.when === undefined && f < 2 ** 26 && t < 2 ** 26
        ? f * 2 ** 26 + t
        : `${f},${t}:${JSON.stringify(s.when ?? null)}`;
    const prior = merged.get(k);
    if (prior) prior.label += ` or ${s.label}`;
    else merged.set(k, { ...s });
  }
  return [...merged.values()];
};

export const lift = (chart: Chart): Chart => ({
  ...chart,
  regions: chart.regions.map((r) => ({ ...r, steps: mergeSteps(r) })),
});
