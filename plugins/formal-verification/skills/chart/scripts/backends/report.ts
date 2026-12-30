import { capLine, escapeMarkdown, fence, MAX_BUG_LINES } from "../guard.ts";
import {
  append,
  type Bug,
  type Chart,
  type CheckResult,
  DEFAULT_BOUNDS,
  type Graph,
  hasSection,
  list,
  must,
  type Property,
  type Rule,
  ruleKey,
  type Spec,
  type Story,
  type Verdict,
} from "../ir.ts";

const stepsOf = (story: Story) => {
  const path: { step?: string; state: string }[] = [];
  for (const { step, state } of story) {
    const parts: string[] = [];
    for (const [name, names] of Object.entries(state))
      parts.push((name ? `${name} ` : "") + names.join(" / "));
    path.push({ step, state: parts.join(", ") });
  }
  return path;
};

const forever = (loop: { state: string }[], stutters: boolean | undefined) => {
  const quoted = new Set<string>();
  for (const p of loop) quoted.add(`"${escapeMarkdown(capLine(p.state))}"`);
  const runs = [...quoted];
  if (stutters) return `The run stops in ${runs[0]} forever.`;
  return runs.length === 1
    ? `The run stays in ${runs[0]} forever.`
    : `The run loops through ${list(runs)} forever.`;
};

const VIEW_BREAK =
  "The cfg has a VIEW. A VIEW can make TLC report a liveness path that the spec does not allow, so check this rule again without the VIEW before you treat it as a bug.";

const MISSES: { [why: string]: string } = {
  VIEW: "a VIEW can make it miss a violation of a liveness property. Check these rules again without the VIEW.",
  SYMMETRY:
    "it warns that SYMMETRY can make it miss a violation of a liveness property. Check these rules again without SYMMETRY.",
  "VIEW and SYMMETRY":
    "it warns that SYMMETRY can make it miss a violation of a liveness property, and a VIEW can too. Check these rules again without the VIEW and SYMMETRY.",
};

const pathBlock = (path: { step?: string; state: string }[], full: string) => {
  const lines: string[] = [];
  for (const [i, p] of path.entries()) {
    if (lines.length === MAX_BUG_LINES) {
      lines.push(`... ${path.length - MAX_BUG_LINES} more steps; the full path is in ${full}`);
      break;
    }
    lines.push(capLine(`${i}. ${p.step ? `${p.step}: ` : ""}${p.state}`));
  }
  return fence(lines.join("\n"));
};

type Reported = Omit<CheckResult, "spec" | "exit" | "messages"> & { spec: Spec };

const plural = (n: number, one: string, many: string) => (n === 1 ? one : many);

const chartSize = (chart: Chart | undefined) => {
  let size = 0;
  let arrows = 0;
  for (const r of chart?.regions ?? []) {
    size += r.states.length;
    arrows += r.steps.length;
  }
  return `${size} states and ${arrows} arrows`;
};

const outsideOf = ({ states, steps }: Graph) => {
  let past = 0;
  let excluded = 0;
  for (const s of states.values()) {
    if (s.excluded) excluded++;
    else if (s.past) past++;
  }
  const pastSteps = steps.filter((t) => must(states, t.to).past).length;
  return { past, excluded, pastSteps };
};

type Outside = ReturnType<typeof outsideOf>;

const overBudget = ({ states, bounds = DEFAULT_BOUNDS }: Reported, chart: Chart | undefined) => {
  const known = states.complete && !states.cut && states.distinct > bounds.chartStates;
  const reached = known
    ? `${states.distinct.toLocaleString("en-US")} states, more than`
    : "more states than";
  const drawn = chart
    ? `the chart draws only the bug paths: ${chartSize(chart)}`
    : "the command wrote no chart.mmd";
  return `TLC reached ${reached} the chart budget of ${bounds.chartStates}, so ${drawn}.`;
};

const reachLine = (result: Reported, chart: Chart | undefined, outside: Outside) => {
  if (result.paths) return overBudget(result, chart);
  const { states, steps } = result.graph;
  const { past, excluded, pastSteps } = outside;
  return `TLC reached ${states.size - past - excluded} states and ${steps.length - pastSteps} steps. The chart draws ${chartSize(chart)}.`;
};

const runLines = (
  { graph, paths, drawing, states }: Reported,
  chart: Chart | undefined,
  { past, excluded }: Outside,
) => {
  const out: string[] = [];
  const includes = (n: number) =>
    chart ? `, and the chart includes ${plural(n, "it", "them")}` : "";
  if (drawing)
    out.push(
      `TLC stopped the drawing run with exit ${drawing.status}, so the chart draws only the states that it reached before it stopped.`,
    );
  if (!paths && !drawing && graph.states.size === past + excluded)
    out.push(
      states.initial
        ? "Every initial state is outside the constraints, so TLC explores none of them."
        : "TLC found no state that satisfies Init, so no state can break a rule.",
    );
  if (past)
    out.push(
      `${plural(past, "1 state outside the constraints ends", `${past} states outside the constraints each end`)} a rule's path${includes(past)}. TLC checks the rules in a state outside the constraints, but it does not explore past it.`,
    );
  if (excluded)
    out.push(
      `${plural(excluded, "1 step that the constraints exclude ends", `${excluded} steps that the constraints exclude each end`)} a rule's path${includes(excluded)}. TLC checks the rules after such a step, but it does not take the step.`,
    );
  return out;
};

const deadlockLines = ({ spec, paths, rules, drawing }: Reported) => {
  if (paths || !(drawing || hasSection(spec, "CONSTRAINT", "ACTION_CONSTRAINT"))) return [];
  return rules
    .filter(({ rule, outcome }) => rule.kind === "deadlock" && outcome === "broken")
    .map(() =>
      drawing
        ? "The chart marks only the deadlock that TLC reports, because the drawing run stopped before it reached every state."
        : "The chart marks only the deadlock that TLC reports. Under a CONSTRAINT or an ACTION_CONSTRAINT, a state with no step in the chart can still have steps that the constraints leave out, and TLC does not count it as a deadlock.",
    );
};

const hiddenLines = ({ inside, quiet }: Chart) => {
  const out: string[] = [];
  if (inside) out.push(`The chart does not draw ${inside} steps that stay in one chart state.`);
  if (quiet) out.push(`The view hides ${quiet} steps, so the chart does not draw them.`);
  return out;
};

const chartLines = ({ lie, notes }: Chart, spec: Spec) => {
  const out: string[] = [];
  if (lie) out.push(`${capLine(lie)} So the chart draws parent states in place of regions.`);
  for (const note of notes) out.push(capLine(note));
  const merged = ["VIEW", "SYMMETRY"].filter((k) => hasSection(spec, k));
  if (merged.length)
    out.push(
      `With ${list(merged)}, TLC keeps one representative for each group of states that it counts as the same. An arrow can lead to the representative rather than to the state that the step reaches.`,
    );
  return out;
};

const viewWarning = (spec: Spec, rule: Rule) =>
  hasSection(spec, "VIEW") && rule.kind === "property" ? [VIEW_BREAK] : [];

const bugLines = (bug: Bug, spec: Spec, story: Story) => {
  const { rule, loop, stutters } = bug;
  const steps = `${bug.path.length} ${plural(bug.path.length, "step", "steps")}`;
  const path = stepsOf(story);
  const out = [
    "",
    `## ${rule.name} breaks`,
    ...viewWarning(spec, rule),
    rule.kind === "property"
      ? `TLC's counterexample is in tlc-${rule.name}.out. It has ${steps}:`
      : `The shortest path has ${steps}:`,
    pathBlock(path, `tlc-${rule.name}.out`),
  ];
  if (loop !== undefined) out.push(forever(path.slice(loop), stutters));
  return out;
};

const caveatOf = (v: Verdict | Property, spec: Spec) => {
  const why: string[] = [];
  if (hasSection(spec, "VIEW") && v.rule.kind === "property") why.push("VIEW");
  if ("symmetry" in v && v.symmetry) why.push("SYMMETRY");
  return list(why);
};

const holdingLines = ({ spec, rules, properties }: Reported) => {
  const byCaveat = new Map<string, string[]>([["", []]]);
  for (const v of [...rules, ...properties])
    if (v.outcome === "holds") append(byCaveat, caveatOf(v, spec), v.rule.name);
  const out: string[] = [];
  for (const [why, names] of byCaveat) {
    if (why)
      out.push(
        "",
        `## Rules checked under ${why}`,
        names.join(", "),
        `TLC found no violation, but ${MISSES[why]}`,
      );
    else if (names.length) out.push("", "## Rules that hold", names.join(", "));
  }
  return out;
};

const tracedLines = ({ spec, rules, properties }: Reported, found: Bug[]) => {
  const drawn = new Set(found.map((b) => ruleKey(b.rule)));
  return [...rules, ...properties]
    .filter((v) => v.outcome === "broken" && v.messages && !drawn.has(ruleKey(v.rule)))
    .flatMap(({ rule }) => [
      "",
      `## ${rule.name} breaks`,
      ...viewWarning(spec, rule),
      `TLC found a counterexample. It is in tlc-${rule.name}.out.`,
    ]);
};

const uncheckedLines = ({ rules, properties, states, stop, bounds = DEFAULT_BOUNDS }: Reported) => {
  const out: string[] = [];
  const unchecked = [...rules, ...properties].filter((v) => v.outcome === "not checked");
  const these = plural(unchecked.length, "this rule", "these rules");
  if (unchecked.length)
    out.push("", "## Rules not checked", unchecked.map((v) => v.rule.name).join(", "));
  if (unchecked.length && states.cut)
    out.push(
      `After the first break, each TLC run stops at ${bounds.rerunStates.toLocaleString("en-US")} distinct states. A run reached that bound before it checked ${these} in every state.`,
    );
  if (!stop) return out;
  if (unchecked.length)
    out.push(`TLC stopped with exit ${stop.status} before it checked ${these}:`);
  else out.push("", "## TLC stopped", `TLC stopped with exit ${stop.status}:`);
  out.push(fence(stop.message));
  return out;
};

const initialOnlyLines = (properties: Property[]) =>
  properties
    .filter((p) => p.outcome === "holds" && p.initialOnly)
    .map(
      (p) =>
        `TLC checked ${p.rule.name} only in the initial states, because it has no [], <>, or ~>. List it as an INVARIANT to check every state.`,
    );

export function report(
  result: Reported,
  found: Bug[],
  chart: Chart | undefined,
  stories: Map<Bug, Story>,
) {
  const { spec, graph, properties } = result;
  const outside = outsideOf(graph);
  return [
    `# ${spec.module}`,
    "",
    reachLine(result, chart, outside),
    ...runLines(result, chart, outside),
    ...(chart ? hiddenLines(chart) : []),
    ...deadlockLines(result),
    ...(chart ? chartLines(chart, spec) : []),
    ...found.flatMap((bug) => bugLines(bug, spec, must(stories, bug))),
    ...tracedLines(result, found),
    ...holdingLines(result),
    ...uncheckedLines(result),
    ...initialOnlyLines(properties),
  ].join("\n");
}
