import {
  type Bug,
  byText,
  count,
  defaultState,
  type Graph,
  must,
  type PathStep,
  type Rule,
  ruleKey,
  type Step,
  sortBy,
  type Walk,
} from "../ir.ts";

type Edges = { from: Int32Array; to: Int32Array; action: Int32Array };

const rankNames = (nameOf: string[]) => {
  const rankOf = new Map<string, number>();
  for (const name of Array.from(new Set(nameOf)).sort(byText)) rankOf.set(name, rankOf.size);
  return Int32Array.from(nameOf, (name) => must(rankOf, name));
};

const edgesOf = (steps: Step[], index: Map<string, number>): Edges => {
  const m = steps.length;
  const from = new Int32Array(m);
  const to = new Int32Array(m);
  const actions = new Array<string>(m);
  for (let j = 0; j < m; j++) {
    const t = steps[j];
    from[j] = must(index, t.from);
    to[j] = must(index, t.to);
    actions[j] = t.action;
  }
  return { from, to, action: rankNames(actions) };
};

const stepsByState = ({ from, to, action }: Edges, nameRank: Int32Array) => {
  const n = nameRank.length;
  const m = from.length;
  const toName = new Int32Array(m);
  for (let j = 0; j < m; j++) toName[j] = nameRank[to[j]];
  const first = new Int32Array(n + 1);
  for (let j = 0; j < m; j++) first[from[j] + 1]++;
  for (let i = 0; i < n; i++) first[i + 1] += first[i];
  const fill = first.slice(0, n);
  const next = new Int32Array(m);
  for (const j of sortBy(count(m), [action, toName])) next[fill[from[j]]++] = j;
  return { first, next };
};

const shortestPaths = (starts: number[], edges: Edges, nameRank: Int32Array) => {
  const n = nameRank.length;
  const { to } = edges;
  const { first, next } = stepsByState(edges, nameRank);
  const depth = new Int32Array(n).fill(-1);
  const via = new Int32Array(n).fill(-1);
  const reached = new Int32Array(n);
  let size = 0;
  for (const s of starts) {
    depth[s] = 0;
    reached[size++] = s;
  }
  for (let q = 0; q < size; q++) {
    const s = reached[q];
    for (let e = first[s]; e < first[s + 1]; e++) {
      const t = to[next[e]];
      if (depth[t] >= 0) continue;
      depth[t] = depth[s] + 1;
      via[t] = next[e];
      reached[size++] = t;
    }
  }
  return { depth, via, reached: reached.subarray(0, size) };
};

export function walk(graph: Graph): Walk {
  const ids = [...graph.states.keys()];
  const states = [...graph.states.values()];
  const nameOf = states.map((s) => defaultState(s.vars));
  const nameRank = rankNames(nameOf);
  const index = new Map(ids.map((id, i) => [id, i]));
  const edges = edgesOf(graph.steps, index);
  const starts = [...states.keys()].filter((i) => states[i].start);
  starts.sort((a, b) => nameRank[a] - nameRank[b]);
  return {
    ids,
    states,
    index,
    nameOf,
    nameRank,
    ...edges,
    ...shortestPaths(starts, edges, nameRank),
    starts,
  };
}

export function drawOrder({ depth, nameRank }: Walk) {
  const n = depth.length;
  let deepest = 0;
  for (let i = 0; i < n; i++) if (depth[i] > deepest) deepest = depth[i];
  const level = new Int32Array(n);
  for (let i = 0; i < n; i++) level[i] = depth[i] < 0 ? deepest + 1 : depth[i];
  const order = sortBy(count(n), [level, nameRank]);
  const rank = new Int32Array(n);
  for (let p = 0; p < n; p++) rank[order[p]] = p;
  return { order, rank };
}

const firstBreaks = (graph: Graph, { ids, reached }: Walk) => {
  const ends = new Map<string, string>();
  for (const [id, s] of graph.states) for (const rule of s.ends ?? []) ends.set(ruleKey(rule), id);
  const first = new Map<string, { rule: Rule; i: number }>();
  for (const i of reached) {
    const s = must(graph.states, ids[i]);
    for (const rule of s.past ? s.ends : s.breaks) {
      const k = ruleKey(rule);
      if (!first.has(k) && (ends.get(k) ?? ids[i]) === ids[i]) first.set(k, { rule, i });
    }
  }
  return first.values();
};

export function bugs(graph: Graph, walked: Walk = walk(graph)) {
  const { ids, from, via } = walked;
  const found: Bug[] = [];
  for (const { rule, i } of firstBreaks(graph, walked)) {
    const path: PathStep[] = [];
    let start = i;
    for (let j = via[start]; j >= 0; j = via[start]) {
      const step = graph.steps[j];
      path.unshift({ action: step.action, state: step.to, step });
      start = from[j];
    }
    found.push({ rule, start: ids[start], path });
  }
  return found;
}
