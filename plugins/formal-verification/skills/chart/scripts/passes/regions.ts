import {
  type Arrow,
  type Bug,
  byText,
  type Chart,
  type ChartState,
  type ChartStep,
  type Condition,
  hasRule,
  holds,
  type Labels,
  loopOf,
  memo,
  type Region,
  type Rule,
  ruleKey,
  type State,
  seqOf,
  tupleKey,
  unkey,
  type View,
  type Walk,
} from "../ir.ts";

const anyRest: Condition = { kind: "and", otherKeys: [] };

type RegionMove = {
  f: number;
  t: number;
  text: string;
  group: number[];
  other: RegionMove | undefined;
};

type Flags = { clean: Uint8Array; lead: Uint8Array; looped: Uint8Array };

type Drawn = {
  states: ChartState[];
  objectOf: ChartState[];
  keyOf: string[];
  position: Int32Array;
};

type Others = {
  count: number;
  tuple: (i: number) => string[];
  is: (j: number, values: Set<string>) => string;
  isNot: (j: number, values: string[]) => string;
};

type Seen = { t: string[]; k: string }[];

type Drawing = { condition: Condition; when?: string };

const isLoop = ({ names, pathSteps }: Labels, j: number) =>
  names.length === 1 && pathSteps[j] === 1;

const countInside = (labels: Labels, { from, to }: Walk) => {
  const stays = (j: number) => labels.kinds.every((kind) => kind[from[j]] === kind[to[j]]);
  let inside = 0;
  for (const j of labels.sorted) if (!isLoop(labels, j) && stays(j)) inside++;
  return inside;
};

const comboReader = (kinds: Int32Array[]): ((i: number) => number | string) => {
  if (kinds.length === 1) return (i) => kinds[0][i];
  return (i) => {
    let c = "";
    for (let r = 0; r < kinds.length; r++) c += (r ? "," : "") + kinds[r][i];
    return c;
  };
};

const firstBroken = (
  { states: tla }: Walk,
  order: Int32Array,
  comboOf: (i: number) => number | string,
) => {
  const dirty = new Map<number | string, number>();
  for (const i of order) {
    if (!tla[i].breaks.length) continue;
    const c = comboOf(i);
    if (!dirty.has(c)) dirty.set(c, i);
  }
  return dirty;
};

const pathFlags = (found: Bug[], { states: tla, index }: Walk) => {
  const lead = new Uint8Array(tla.length);
  const looped = new Uint8Array(tla.length);
  for (const b of found) {
    for (const i of seqOf(b, index).slice(0, b.loop)) lead[i] = 1;
    for (const i of loopOf(b, index)) looped[i] = 1;
  }
  return { lead, looped };
};

const drawStates = (
  tla: State[],
  { names, shapes, keys, kinds, sizes }: Labels,
  order: Int32Array,
  { clean, lead, looped }: Flags,
  r: number,
): Drawn => {
  const kind = kinds[r];
  const states: ChartState[] = [];
  const objectOf = new Array<ChartState>(sizes[r]);
  const keyOf = new Array<string>(sizes[r]);
  const position = new Int32Array(sizes[r]);
  for (const i of order) {
    let o = objectOf[kind[i]];
    if (!o) {
      o = {
        path: shapes[i][names[r]],
        start: false,
        members: [],
        works: false,
        lead: false,
        repeats: false,
        breaks: [],
        group: undefined,
      };
      objectOf[kind[i]] = o;
      keyOf[kind[i]] = keys[r][i];
      position[kind[i]] = states.length;
      states.push(o);
    }
    o.start ||= tla[i].start;
    o.works ||= clean[i] === 1;
    o.lead ||= lead[i] === 1;
    o.repeats ||= looped[i] === 1;
    o.members.push(i);
  }
  return { states, objectOf, keyOf, position };
};

const checkParents = (states: ChartState[], name: string) => {
  const parents = new Set<string>();
  for (const { path } of states)
    for (let i = 1; i < path.length; i++) parents.add(tupleKey(path.slice(0, i)));
  if (!parents.size) return;
  for (const { path } of states)
    if (parents.has(tupleKey(path)))
      throw new Error(
        `The view's state() returned ${path.join(" / ")} both as a state and as a parent state${name ? ` in ${name}` : ""}. Give that state a child name of its own.`,
      );
};

const breaksOf = (members: number[], tla: State[]) => {
  const rules = new Map<string, Rule>();
  for (const i of members) for (const rule of tla[i].breaks) rules.set(ruleKey(rule), rule);
  return [...rules.values()]
    .sort((a, b) => byText(a.name, b.name) || byText(a.kind, b.kind))
    .map((rule) => ({ rule, always: members.every((i) => hasRule(tla[i].breaks, rule)) }));
};

const groupOf = (members: number[], group: Labels["group"]) => {
  const groups = new Set<unknown>();
  for (const i of members) groups.add(group(i));
  return groups.size === 1 ? [...groups][0] : undefined;
};

const movesOf = ({ from, to }: Walk, labels: Labels, position: Int32Array, r: number) => {
  const { drawnLabels, kinds, sizes, sorted } = labels;
  const kind = kinds[r];
  const moves: RegionMove[] = [];
  const pairs = new Map<number, RegionMove>();
  for (const j of sorted) {
    const f = kind[from[j]];
    const t = kind[to[j]];
    if (f === t && !isLoop(labels, j)) continue;
    const text = drawnLabels[j];
    const pair = position[f] * sizes[r] + position[t];
    let move = pairs.get(pair);
    while (move && move.text !== text) move = move.other;
    if (!move) {
      move = { f, t, text, group: [], other: pairs.get(pair) };
      pairs.set(pair, move);
      moves.push(move);
    }
    if (kinds.length > 1) move.group.push(j);
  }
  return moves;
};

const othersOf = ({ names, keys }: Labels, r: number): Others => {
  const others: number[] = [];
  for (let o = 0; o < names.length; o++) if (o !== r) others.push(o);
  const two = others.length === 1;
  const words = (vs: Iterable<string>) => {
    const texts: string[] = [];
    for (const v of vs) texts.push(unkey(v).join(" / "));
    return texts.sort(byText).join(two ? " or " : ", ");
  };
  const says = (j: number, relation: string, vs: Iterable<string>) =>
    `${names[others[j]]} is ${relation}${words(vs)}`;
  return {
    count: others.length,
    tuple: (i) => {
      const t: string[] = [];
      for (const o of others) t.push(keys[o][i]);
      return t;
    },
    is: (j, vs) => (two ? `when ${words(vs)}` : says(j, vs.size > 1 ? "one of " : "", vs)),
    isNot: (j, vs) =>
      two ? `unless ${words(vs)}` : says(j, vs.length > 1 ? "none of " : "not ", vs),
  };
};

const seenTuples = (members: number[], tuple: Others["tuple"]): Seen => {
  const seen: Seen = [];
  const seenKeys = new Set<string>();
  for (const i of members) {
    const t = tuple(i);
    const k = tupleKey(t);
    if (seenKeys.has(k)) continue;
    seenKeys.add(k);
    seen.push({ t, k });
  }
  return seen;
};

const sidesOf = (seen: Seen, ok: Set<string>, count: number) => {
  const all: Set<string>[] = [];
  const and: Set<string>[] = [];
  const or: Set<string>[] = [];
  for (let j = 0; j < count; j++) {
    const values = new Set<string>();
    const taken = new Set<string>();
    const untaken = new Set<string>();
    for (const { t, k } of seen) {
      values.add(t[j]);
      (ok.has(k) ? taken : untaken).add(t[j]);
    }
    const only = new Set<string>();
    for (const v of values) if (!untaken.has(v)) only.add(v);
    all.push(values);
    and.push(taken);
    or.push(only);
  }
  return { all, and, or };
};

const andText = (all: Set<string>[], and: Set<string>[], { count, is, isNot }: Others) => {
  const parts: string[] = [];
  for (const [j, taken] of and.entries()) {
    const no: string[] = [];
    for (const v of all[j]) if (!taken.has(v)) no.push(v);
    if (no.length) parts.push(taken.size <= no.length ? is(j, taken) : isNot(j, no));
  }
  if (!parts.length) return undefined;
  return count === 1 ? parts[0] : `when ${parts.join(" and ")}`;
};

const orText = (or: Set<string>[], { is }: Others) => {
  const parts: string[] = [];
  for (const [j, only] of or.entries()) if (only.size) parts.push(is(j, only));
  return `when ${parts.join(" or ")}`;
};

const drawingOf = (seen: Seen, ok: Set<string>, others: Others): Drawing => {
  const { all, and, or } = sidesOf(seen, ok, others.count);
  const fits = (condition: Condition) => {
    for (const { t, k } of seen) if (holds(condition, t) !== ok.has(k)) return false;
    return true;
  };
  const andHolds: Condition = { kind: "and", otherKeys: and };
  if (fits(andHolds)) return { condition: andHolds, when: andText(all, and, others) };
  const orHolds: Condition = { kind: "or", otherKeys: or };
  if (fits(orHolds)) return { condition: orHolds, when: orText(or, others) };
  return { condition: { kind: "tuples", otherTuples: ok } };
};

const drawMoves = (
  moves: RegionMove[],
  { objectOf, keyOf }: Drawn,
  { from }: Walk,
  others: Others,
) => {
  const seenAt = memo((f: number) => seenTuples(objectOf[f].members, others.tuple));
  const drawing = ({ f, group }: RegionMove): Drawing => {
    if (!others.count) return { condition: anyRest };
    const ok = new Set<string>();
    for (const j of group) ok.add(tupleKey(others.tuple(from[j])));
    return drawingOf(seenAt(f), ok, others);
  };
  const arrows: Arrow[] = [];
  const steps: ChartStep[] = [];
  for (const move of moves) {
    const { f, t, text: label } = move;
    const { condition, when } = drawing(move);
    arrows.push({ from: keyOf[f], to: keyOf[t], label, condition, when });
    steps.push({ from: objectOf[f].path, to: objectOf[t].path, label, when });
  }
  return { steps, arrows };
};

const hideBroken = (dirty: Iterable<number>, drawn: Drawn[], kinds: Int32Array[]) => {
  const hidden: ChartState[][] = [];
  for (const i of dirty) {
    const parts = drawn.map(({ objectOf }, r) => objectOf[kinds[r][i]]);
    if (parts.every((s) => s.works)) hidden.push(parts);
  }
  for (const s of hidden.flat()) s.works = false;
};

export function drawRegions(
  walk: Walk,
  labels: Labels,
  order: Int32Array,
  found: Bug[],
  view: View,
): Chart {
  const { states: tla } = walk;
  const { names, drawnLabels, kinds, sorted, notes } = labels;
  const comboOf = comboReader(kinds);
  const dirty = firstBroken(walk, order, comboOf);
  const clean = new Uint8Array(tla.length).fill(1);
  if (dirty.size) for (let i = 0; i < clean.length; i++) clean[i] = dirty.has(comboOf(i)) ? 0 : 1;
  const flags: Flags = { clean, ...pathFlags(found, walk) };
  const regions: Region[] = [];
  const objects: Drawn[] = [];
  for (const [r, name] of names.entries()) {
    const drawn = drawStates(tla, labels, order, flags, r);
    checkParents(drawn.states, name);
    for (const s of drawn.states) {
      s.breaks = breaksOf(s.members, tla);
      s.group = groupOf(s.members, labels.group);
    }
    const moves = movesOf(walk, labels, drawn.position, r);
    regions.push({
      name,
      states: drawn.states,
      ...drawMoves(moves, drawn, walk, othersOf(labels, r)),
    });
    objects.push(drawn);
  }
  hideBroken(dirty.values(), objects, kinds);
  const paths: string[] = [];
  const loops: string[] = [];
  for (const b of found) {
    if (b.loop !== 0) paths.push(b.rule.name);
    if (b.loop !== undefined) loops.push(b.rule.name);
  }
  return {
    title: view.title,
    regions,
    notes,
    inside: countInside(labels, walk),
    quiet: drawnLabels.length - sorted.length,
    colors: view.colors ?? {},
    paths,
    loops,
  };
}
