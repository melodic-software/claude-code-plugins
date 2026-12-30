import {
  type Answers,
  type Bug,
  escapeText,
  type Graph,
  type Hidden,
  isRecord,
  key,
  type Labels,
  list,
  loopOf,
  must,
  type Rule,
  type Shape,
  type Step,
  type Story,
  sortBy,
  stateText,
  tupleKey,
  type Vars,
  type View,
  type Walk,
} from "../ir.ts";

const isText = (l: unknown): l is string => typeof l === "string" && l !== "";

const isViewLabel = (l: unknown): l is string =>
  isText(l) && l !== "undefined" && l !== "NaN" && l !== "[object Object]";

const shapeOf = (shape: unknown, vars: Vars, fromView: boolean): Shape => {
  const isLabel = fromView ? isViewLabel : isText;
  function fail(): never {
    throw new Error(
      `The view's state() returned ${JSON.stringify(shape) ?? "undefined"} for the state ${stateText(vars)}. Return a string, an array of strings, or an object of those.`,
    );
  }
  const path = (p: unknown) => {
    const labels: string[] = [];
    for (const l of [p].flat()) {
      if (!isLabel(l)) fail();
      labels.push(l);
    }
    if (!labels.length) fail();
    return labels;
  };
  const regions: [string, unknown][] = isRecord(shape) ? Object.entries(shape) : [["", shape]];
  const pairs: [string, string[]][] = [];
  for (const [k, v] of regions) pairs.push([k, path(v)]);
  return pairs.length ? Object.fromEntries(pairs) : fail();
};

const stepOf = (view: View) => (action: string, from: Vars, to: Vars) => {
  const label = (view.step ?? ((a: string) => a))(action, from, to);
  if (label === null || (view.step ? isViewLabel : isText)(label)) return label;
  throw new Error(
    `The view's step() returned ${JSON.stringify(label) ?? "undefined"} for the step ${action}.`,
  );
};

function unlabeled(
  action: string,
  before: Vars,
  after: Vars,
  bug: { rule: Rule; loop?: number },
): never {
  const changed: string[] = [];
  for (const k of Object.keys(after)) if (key(before[k]) !== key(after[k])) changed.push(k);
  throw new Error(
    `The view's step() returned null for the step ${action} that changes ${changed.join(", ") || "nothing"}. It is on the path to the ${bug.rule.name} bug${bug.loop === undefined ? "" : " or leaves its loop"}, so label it.`,
  );
}

export function ask(graph: Graph, { states: tla, nameOf, from, to }: Walk, view: View): Answers {
  const n = nameOf.length;
  const m = from.length;
  const state = view.state;
  const shapes = new Array<Shape>(n);
  for (let i = 0; i < n; i++)
    shapes[i] = shapeOf(state ? state(tla[i].vars) : nameOf[i], tla[i].vars, Boolean(state));
  const names = Object.keys(shapes[0] ?? { "": [] });
  const regionsKey = tupleKey(names);
  for (let i = 0; i < n; i++)
    if (tupleKey(Object.keys(shapes[i])) !== regionsKey)
      throw new Error(
        `The view's state() returned the regions ${names.join(", ")} for one state and ${Object.keys(shapes[i]).join(", ")} for the state ${stateText(tla[i].vars)}. Return the same regions for every state.`,
      );
  const step = stepOf(view);
  const labels = new Array<string | Hidden>(m);
  for (let j = 0; j < m; j++)
    labels[j] = step(graph.steps[j].action, tla[from[j]].vars, tla[to[j]].vars);
  const groups = new Array<unknown>(n);
  const asked = new Uint8Array(n);
  const group = (i: number) => {
    if (view.group && !asked[i]) {
      groups[i] = view.group(tla[i].vars);
      asked[i] = 1;
    }
    return groups[i];
  };
  return { names, shapes, labels, group };
}

export function asParents(
  { states: tla }: Walk,
  { names, shapes, labels, group }: Answers,
): Answers {
  const parents = new Array<Shape>(shapes.length);
  for (let i = 0; i < shapes.length; i++) {
    const path: string[] = [];
    for (const n of names) for (const p of shapes[i][n]) path.push(`${n} ${p}`);
    parents[i] = shapeOf(path, tla[i].vars, false);
  }
  return { names: [""], shapes: parents, labels, group };
}

const indexPathSteps = (steps: Step[], found: Bug[]) => {
  const onPath = new Set<Step>();
  for (const b of found) for (const p of b.path) onPath.add(p.step);
  const pathStepIndex = new Map<Step, number>();
  if (onPath.size)
    for (let j = 0; j < steps.length; j++) if (onPath.has(steps[j])) pathStepIndex.set(steps[j], j);
  return pathStepIndex;
};

const numberKinds = (shapes: Shape[], name: string) => {
  const key = new Array<string>(shapes.length);
  const kind = new Int32Array(shapes.length);
  const tops = new Map<string, number>();
  const nested = new Map<string, number>();
  const keyOf: string[] = [];
  for (let i = 0; i < shapes.length; i++) {
    const path = shapes[i][name];
    const top = path.length === 1;
    const seen = top ? tops : nested;
    const k = top ? path[0] : tupleKey(path);
    let c = seen.get(k);
    if (c === undefined) {
      c = keyOf.length;
      seen.set(k, c);
      keyOf.push(top ? tupleKey(path) : k);
    }
    key[i] = keyOf[c];
    kind[i] = c;
  }
  return { key, kind, size: keyOf.length };
};

const kindsOf = ({ names, shapes }: Answers) => {
  const keys: string[][] = [];
  const kinds: Int32Array[] = [];
  const sizes: number[] = [];
  for (const name of names) {
    const { key, kind, size } = numberKinds(shapes, name);
    keys.push(key);
    kinds.push(kind);
    sizes.push(size);
  }
  return { keys, kinds, sizes };
};

const unlabeledStep = (
  bug: Bug,
  { index, from, to }: Walk,
  stepLabels: Answers["labels"],
  pathStepIndex: Map<Step, number>,
) => {
  for (const p of bug.path) {
    const j = must(pathStepIndex, p.step);
    if (stepLabels[j] === null) return j;
  }
  const inLoop = loopOf(bug, index);
  if (!inLoop.size) return -1;
  return stepLabels.findIndex((l, j) => l === null && inLoop.has(from[j]) && !inLoop.has(to[j]));
};

const checkLabeled = (
  graph: Graph,
  walk: Walk,
  stepLabels: Answers["labels"],
  pathStepIndex: Map<Step, number>,
  found: Bug[],
) => {
  for (const b of found) {
    const j = unlabeledStep(b, walk, stepLabels, pathStepIndex);
    if (j < 0) continue;
    const t = graph.steps[j];
    unlabeled(t.action, must(graph.states, t.from).vars, must(graph.states, t.to).vars, b);
  }
};

const sortDrawn = (stepLabels: Answers["labels"], { from, to, action }: Walk, rank: Int32Array) => {
  const m = stepLabels.length;
  const drawn: number[] = [];
  const drawnLabels = new Array<string>(m);
  const fromRank = new Int32Array(m);
  const toRank = new Int32Array(m);
  for (let j = 0; j < m; j++) {
    fromRank[j] = rank[from[j]];
    toRank[j] = rank[to[j]];
    const label = stepLabels[j];
    if (label === null) continue;
    drawn.push(j);
    drawnLabels[j] = label;
  }
  return { drawnLabels, sorted: sortBy(Int32Array.from(drawn), [fromRank, toRank, action]) };
};

type Changes = { regions: Set<string>; sets: Set<string> };

const changesByLabel = (
  names: string[],
  kinds: Int32Array[],
  { from, to }: Walk,
  { drawnLabels, sorted }: { drawnLabels: string[]; sorted: Int32Array },
) => {
  const byLabel = new Map<string, Changes>();
  if (names.length < 2) return byLabel;
  for (const j of sorted) {
    let entry = byLabel.get(drawnLabels[j]);
    if (!entry) {
      entry = { regions: new Set(), sets: new Set() };
      byLabel.set(drawnLabels[j], entry);
    }
    const changed = names.filter((_, r) => kinds[r][from[j]] !== kinds[r][to[j]]);
    for (const name of changed) entry.regions.add(name);
    if (changed.length > 1) entry.sets.add(list(changed));
  }
  return byLabel;
};

const noteOf = (text: string, changed: string[], sets: string[]) => {
  if (!sets.length)
    return `The step ${escapeText(text)} changes only one of ${list(changed)} at a time.`;
  const together = sets.length > 1 ? `${sets.join(", or ")},` : sets[0];
  return `The step ${escapeText(text)} changes ${together} at the same time.`;
};

export function labelGraph(
  graph: Graph,
  walk: Walk,
  answers: Answers,
  rank: Int32Array,
  found: Bug[],
): Labels {
  const { names, labels: stepLabels } = answers;
  const pathStepIndex = indexPathSteps(graph.steps, found);
  const { keys, kinds, sizes } = kindsOf(answers);
  checkLabeled(graph, walk, stepLabels, pathStepIndex, found);
  const { drawnLabels, sorted } = sortDrawn(stepLabels, walk, rank);
  const pathSteps = new Uint8Array(stepLabels.length);
  for (const j of pathStepIndex.values()) pathSteps[j] = 1;
  const together = new Set<string>();
  const notes: string[] = [];
  for (const [text, { regions, sets }] of changesByLabel(names, kinds, walk, {
    drawnLabels,
    sorted,
  })) {
    if (sets.size) together.add(text);
    if (regions.size < 2) continue;
    const changed = names.filter((name) => regions.has(name)).map(escapeText);
    notes.push(noteOf(text, changed, [...sets].map(escapeText)));
  }
  return {
    ...answers,
    drawnLabels,
    keys,
    kinds,
    sizes,
    sorted,
    pathStepIndex,
    pathSteps,
    together,
    notes,
  };
}

export function storiesOf(
  found: Bug[],
  { index }: Walk,
  { shapes, drawnLabels, pathStepIndex }: Labels,
) {
  const shapeAt = (id: string) => shapes[must(index, id)];
  const stories = new Map<Bug, Story>();
  for (const bug of found) {
    const story: Story = [{ state: shapeAt(bug.start) }];
    for (const p of bug.path)
      story.push({ step: drawnLabels[must(pathStepIndex, p.step)], state: shapeAt(p.state) });
    stories.set(bug, story);
  }
  return stories;
}
