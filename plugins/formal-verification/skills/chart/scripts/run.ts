import { Buffer } from "node:buffer";
import { type ChildProcess, spawn } from "node:child_process";
import { randomBytes } from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";

import { boundRun, chartRun, configText } from "./backends/cfg.ts";
import { plainText } from "./backends/plain-text.ts";
import { readConfig } from "./frontends/config.ts";
import { parseDot, splitLines } from "./frontends/dot.ts";
import { readCounterexample, readMarks } from "./frontends/marks.ts";
import { readMessages } from "./frontends/messages.ts";
import {
  type Checks,
  initialOnlyProperties,
  readChecks,
  readSany,
  readSpec,
  type Sany,
} from "./frontends/spec.ts";
import { readTrace } from "./frontends/trace.ts";
import { type Break, readVerdict } from "./frontends/verdict.ts";
import {
  type Bounds,
  type Bug,
  type CheckResult,
  type ConfigSection,
  DEFAULT_BOUNDS,
  DEFAULT_LIMITS,
  hasSection,
  type Lasso,
  LEVEL,
  type Limits,
  type Mark,
  must,
  type Outcome,
  type Output,
  PART,
  type Part,
  type Property,
  type Rule,
  ruleKey,
  type Spec,
  type Stop,
  stateRules,
  type Trace,
  type Verdict,
} from "./ir.ts";
import { addPast, deadEnds, finder, lasso, mark } from "./passes/annotate.ts";
import { pathGraph } from "./passes/paths.ts";
import { childEnv, stageSpec } from "./stage.ts";

export function* fileLines(file: string) {
  const fd = fs.openSync(file, "r");
  try {
    let buf = Buffer.allocUnsafe(PART);
    let kept = 0;
    for (;;) {
      if (kept === buf.length) buf = Buffer.concat([buf], buf.length * 2);
      const n = fs.readSync(fd, buf, kept, buf.length - kept, null);
      if (!n) break;
      const end = kept + n;
      const cut = buf.lastIndexOf(10, end - 1);
      if (cut === -1) {
        kept = end;
        continue;
      }
      yield* splitLines(buf.toString("utf8", 0, cut));
      kept = buf.copy(buf, 0, cut + 1, end);
    }
    yield* splitLines(buf.toString("utf8", 0, kept));
  } finally {
    fs.closeSync(fd);
  }
}

export const PINNED_FLAGS = ["-workers", "1", "-fp", "0", "-lncheck", "final"];

export type Tlc = { jar: string; java: string };

type Held = Output & { settle(): void };

const joined = (files: string[]): Held => {
  const fds: number[] = [];
  const sizes: number[] = [];
  for (const f of files) {
    const fd = fs.openSync(f, "r");
    fds.push(fd);
    sizes.push(fs.fstatSync(fd).size);
  }
  let held: Uint8Array[] | undefined;
  function* read() {
    for (let f = 0; f < fds.length; f++)
      for (let pos = 0; pos < sizes[f]; ) {
        const buf = Buffer.allocUnsafe(Math.min(PART, sizes[f] - pos));
        const n = fs.readSync(fds[f], buf, 0, buf.length, pos);
        if (!n) break;
        pos += n;
        yield buf.subarray(0, n);
      }
  }
  return {
    *[Symbol.iterator]() {
      if (held) yield* held;
      else yield* read();
    },
    settle() {
      if (held) return;
      try {
        held = [...read()];
      } finally {
        for (const fd of fds) fs.closeSync(fd);
      }
    },
  };
};

const utf8 = new TextDecoder("utf-8", { ignoreBOM: true });

function* outputLines(output: Output) {
  let rest: Uint8Array = new Uint8Array(0);
  for (const part of output) {
    const buf = rest.length ? Buffer.concat([rest, part]) : part;
    const cut = buf.lastIndexOf(10);
    if (cut === -1) {
      rest = buf;
      continue;
    }
    yield* splitLines(utf8.decode(buf.subarray(0, cut)));
    rest = buf.subarray(cut + 1);
  }
  yield* splitLines(utf8.decode(rest));
}

const messagesOf = (output: Output): Iterable<Part> => ({
  [Symbol.iterator]: () => readMessages(outputLines(output)),
});

type FileResult = {
  status: number | null;
  stdout: string;
  output: Output;
  error: Error | undefined;
};

const runToFiles = (
  file: string,
  args: string[],
  {
    out,
    limits,
    opened,
    ...options
  }: {
    out: string;
    cwd: string;
    env: NodeJS.ProcessEnv;
    limits: Limits;
    opened: Held[];
  },
) =>
  new Promise<FileResult>((resolve) => {
    const files = [`${out}.stdout`, `${out}.stderr`];
    const fds: number[] = [];
    for (const f of files) fds.push(fs.openSync(f, "w"));
    let child: ChildProcess;
    try {
      child = spawn(file, args, { ...options, stdio: ["ignore", ...fds], windowsHide: true });
    } finally {
      for (const fd of fds) fs.closeSync(fd);
    }
    let error: Error | undefined;
    const stopRun = (e: Error) => {
      error ??= e;
      child.kill("SIGKILL");
    };
    const timer = setTimeout(
      () =>
        stopRun(
          new Error(`TLC ran past the ${limits.timeoutSeconds}-second limit, so it was stopped.`),
        ),
      limits.timeoutSeconds * 1000,
    );
    const watch = setInterval(() => {
      let size = 0;
      for (const f of files) size += fs.statSync(f, { throwIfNoEntry: false })?.size ?? 0;
      if (size > limits.outputBytes)
        stopRun(new Error(`TLC printed more than ${limits.outputBytes} bytes, so it was stopped.`));
    }, 500);
    const settle = (code: number | null) => {
      clearTimeout(timer);
      clearInterval(watch);
      const output = joined(files);
      opened.push(output);
      resolve({ status: error ? null : code, stdout: files[0], output, error });
    };
    child.on("error", (e) => {
      error = e;
      if (child.pid === undefined) settle(null);
    });
    child.on("close", (code) => {
      if (child.pid !== undefined) settle(code);
    });
  });

const exitClass = (status: number | null): CheckResult["exit"] =>
  status === 0 ? 0 : status === 11 || status === 12 || status === 13 ? 1 : 2;

const tail = (r: FileResult) => {
  if (r.error) return r.error.message;
  const kept: string[] = [];
  let size = 0;
  for (const chunk of plainText(messagesOf(r.output))) {
    kept.push(chunk);
    size += chunk.length;
    while (size - kept[0].length >= 1 << 20) size -= kept.shift()!.length;
  }
  return kept.join("").trim().split("\n").slice(-30).join("\n");
};

const firstLines = (text: string) => {
  const lines = text.trim().split("\n");
  if (lines.length > 40)
    lines.splice(40, Number.POSITIVE_INFINITY, `... ${lines.length - 40} more lines`);
  return lines.join("\n");
};

const SANY_ERRORS = /^\*\*\* ?(?:Errors|Abort messages|Parse Error)/m;

const sanyErrors = (r: FileResult) => {
  if (r.error) return undefined;
  const text = [...plainText(messagesOf(r.output))].join("");
  const at = text.search(SANY_ERRORS);
  return at === -1 ? undefined : firstLines(text.slice(at));
};

const stopOf = (r: FileResult): Stop => {
  const errors: Part[] = [];
  for (const m of r.error ? [] : messagesOf(r.output)) {
    if (errors.length >= 200) break;
    if (
      typeof m !== "string" &&
      (m.level === LEVEL.ERROR ||
        m.level === LEVEL.TLCBUG ||
        (errors.length && m.level === LEVEL.STATE))
    )
      errors.push(m);
  }
  if (!errors.length) return { status: r.status, message: tail(r) };
  return { status: r.status, message: firstLines([...plainText(errors)].join("")) };
};

const names = (rules: Rule[], kind: Rule["kind"]) => {
  const found: string[] = [];
  for (const rule of rules) if (rule.kind === kind) found.push(rule.name);
  return found;
};

const brokenRule = (rules: Rule[], broke: Break) => {
  if (broke.kind === "temporal") return undefined;
  for (const rule of rules)
    if (rule.kind === broke.kind && (broke.kind === "deadlock" || rule.name === broke.name))
      return rule;
  if (broke.kind === "invariant")
    for (const rule of rules) if (rule.kind === "property" && rule.name === broke.name) return rule;
  return undefined;
};

function* only(marks: Iterable<Mark>, rules: Set<string>) {
  for (const { values, broken } of marks) {
    const kept: string[] = [];
    for (const name of broken) if (rules.has(name)) kept.push(name);
    if (kept.length) yield { values, broken: kept };
  }
}

type Session = {
  specFile: string;
  staged: string;
  library: string;
  dir: string;
  config: (name: string, sections: ConfigSection[], extra: string[]) => string[];
  runJava: (name: string, main: string, args: string[], jvm?: string[]) => Promise<FileResult>;
};

const openSession = (
  specFile: string,
  dir: string,
  tlc: Tlc,
  limits: Limits,
  opened: Held[],
): Session => {
  const jar = path.resolve(tlc.jar);
  const java = /[\\/]/.test(tlc.java) ? path.resolve(tlc.java) : tlc.java;
  const library = path.join(dir, "spec");
  const staged = stageSpec(specFile, library, limits.modules);
  const home = path.join(dir, "home");
  fs.mkdirSync(home);
  const env = childEnv(home, process.platform === "darwin" ? {} : { LC_ALL: "C.UTF-8" });
  return {
    specFile,
    staged,
    library,
    dir,
    config: (name, sections, extra) => {
      fs.writeFileSync(path.join(dir, `${name}.cfg`), configText(sections, extra));
      return [`-metadir`, path.join(dir, `meta-${name}`), "-config", path.join(dir, `${name}.cfg`)];
    },
    runJava: (name, main, args, jvm = []) => {
      const tmp = path.join(dir, `tmp-${name}`);
      fs.mkdirSync(tmp);
      return runToFiles(
        java,
        [
          `-Xmx${limits.heap}`,
          `-Djava.io.tmpdir=${tmp}`,
          `-DTLA-Library=${library}`,
          "-Dstdout.encoding=UTF-8",
          "-Dstderr.encoding=UTF-8",
          "-Dtlc2.overrides.TLCOverrides=",
          ...jvm,
          "-cp",
          jar,
          main,
          ...args,
        ],
        { cwd: dir, out: path.join(dir, name), env, limits, opened },
      );
    },
  };
};

const runSany = async ({ specFile, staged, library, runJava }: Session) => {
  const quick = ["-XX:TieredStopAtLevel=1"];
  const xml = await runJava(
    "sany",
    "tla2sany.xml.XMLExporter",
    ["-o", "-I", library, staged],
    quick,
  );
  if (xml.status === 0) return readSany(fs.readFileSync(xml.stdout, "utf8"));
  const errors = xml.error
    ? undefined
    : sanyErrors(await runJava("sany-errors", "tla2sany.SANY", [staged], quick));
  throw new Error(`SANY could not read ${specFile} (exit ${xml.status}):\n${errors ?? tail(xml)}`);
};

type States = CheckResult["states"];

type Judged = {
  first: FileResult;
  stop: Stop | undefined;
  states: States;
  verdictOf: (rule: Rule) => Verdict;
  symmetric: Set<string>;
};

const runGroup = (
  { runJava, config }: Session,
  spec: Spec,
  name: string,
  group: Rule[],
  bounded: boolean,
) => {
  const extra: string[] = [];
  const invariants = names(group, "invariant");
  const properties = names(group, "property");
  if (invariants.length) extra.push(`INVARIANT ${invariants.join(" ")}`);
  if (properties.length) extra.push(`PROPERTY ${properties.join(" ")}`);
  if (bounded) extra.push("CONSTRAINT ChartBound");
  return runJava(name, "tlc2.TLC", [
    "-tool",
    ...PINNED_FLAGS,
    ...(names(group, "deadlock").length ? [] : ["-deadlock"]),
    ...config(name, spec.written, extra),
    bounded ? "ChartBound" : spec.module,
  ]);
};

const decisions = (specFile: string, states: States) => {
  const verdicts = new Map<string, Verdict>();
  const decide = (rule: Rule, outcome: Outcome, r?: FileResult) =>
    verdicts.set(ruleKey(rule), { rule, outcome, messages: r && messagesOf(r.output) });
  const decideAll = (rules: Rule[], outcome: Outcome) => {
    for (const rule of rules) decide(rule, outcome);
  };
  const undecided = (rules: Rule[]) => rules.filter((rule) => !verdicts.has(ruleKey(rule)));
  const splitProperties = (group: Rule[], broke: Break, r: FileResult) => {
    const properties = group.filter((rule) => rule.kind === "property");
    const others = group.filter((rule) => rule.kind !== "property");
    if (broke.kind === "temporal") {
      states.complete = true;
      decideAll(others, "holds");
    }
    if (properties.length > 1) return [undecided(others), ...properties.map((rule) => [rule])];
    decide(properties[0], "broken", r);
    return [group];
  };
  const settle = (group: Rule[], r: FileResult, broke: Break | undefined, cut: boolean) => {
    const rule = broke && brokenRule(group, broke);
    if (rule) decide(rule, "broken", r);
    else if (cut && (r.status === 0 || broke?.kind === "temporal")) {
      states.cut = true;
      decideAll(group, "not checked");
    } else if (r.status === 0) {
      states.complete = true;
      decideAll(group, "holds");
    } else if (broke && names(group, "property").length) return splitProperties(group, broke, r);
    else
      throw new Error(
        `TLC exited ${r.status} on ${specFile}, but its output names no rule that broke:\n${tail(r)}`,
      );
    return [group];
  };
  return {
    settle,
    undecided,
    decideAll,
    verdictOf: (rule: Rule) => must(verdicts, ruleKey(rule)),
  };
};

const judge = async (
  session: Session,
  spec: Spec,
  all: Rule[],
  rerunStates: number,
): Promise<Judged> => {
  const states: States = { distinct: 0, initial: 0, complete: false, cut: false };
  const { settle, undecided, decideAll, verdictOf } = decisions(session.specFile, states);
  const symmetric = new Set<string>();
  const groups = [all];
  let first: FileResult | undefined;
  let stop: Stop | undefined;
  for (let k = 1; groups.length && !stop; ) {
    const group = undecided(groups[0]);
    if (first && !group.length) {
      groups.shift();
      continue;
    }
    const bounded = first !== undefined && !states.complete;
    const r = await runGroup(session, spec, `verdict-${k++}`, group, bounded);
    first ??= r;
    const { broke, distinct, initial, symmetry } = readVerdict(messagesOf(r.output));
    if (symmetry) for (const name of names(group, "property")) symmetric.add(name);
    states.distinct = Math.max(states.distinct, distinct);
    states.initial = Math.max(states.initial, initial);
    if (exitClass(r.status) === 2) stop = stopOf(r);
    else groups.splice(0, 1, ...settle(group, r, broke, bounded && distinct >= rerunStates));
  }
  decideAll(undecided(all), "not checked");
  return { first: first!, stop, states, verdictOf, symmetric };
};

const failed = (specFile: string, r: FileResult) =>
  new Error(`TLC could not check ${specFile} (exit ${r.status}):\n${stopOf(r).message}`);

const propertiesWith = (
  spec: Spec,
  sany: Sany,
  { verdictOf, symmetric }: Judged,
  bugOf: (trace: Trace) => Lasso | undefined,
): Property[] => {
  const initialOnly = initialOnlyProperties(sany, spec);
  return spec.properties.map((name) => {
    const v = verdictOf({ kind: "property", name });
    return {
      ...v,
      bug: v.outcome === "broken" && v.messages ? bugOf(readTrace(v.messages)) : undefined,
      initialOnly: initialOnly.has(name),
      symmetry: symmetric.has(name),
    };
  });
};

const runDrawing = async (
  { dir, specFile, config, runJava }: Session,
  spec: Spec,
  limit: number,
) => {
  const tag = `chart-${randomBytes(16).toString("hex")}`;
  fs.writeFileSync(path.join(dir, "ChartRun.tla"), chartRun(spec, tag, limit));
  const run = await runJava("ChartRun", "tlc2.TLC", [
    "-tool",
    ...PINNED_FLAGS,
    "-deadlock",
    ...config("ChartRun", spec.written, ["INVARIANT ChartMark", "CONSTRAINT ChartBudget"]),
    "-dump",
    "dot,actionlabels",
    path.join(dir, "graph"),
    "ChartRun",
  ]);
  const file = path.join(dir, "graph.dot");
  if (!fs.existsSync(file)) throw failed(specFile, run);
  return { tag, run, file };
};

const drawGraph = async (
  session: Session,
  spec: Spec,
  rules: Rule[],
  { verdictOf }: Judged,
  chartStates: number,
) => {
  const { tag, run, file } = await runDrawing(session, spec, chartStates);
  if (readVerdict(messagesOf(run.output)).distinct > chartStates) return undefined;
  const graph = parseDot(fileLines(file));
  const find = finder(graph, spec.variables);
  const drawing = run.status === 0 ? undefined : { status: run.status };
  const brokenRules = rules.filter((rule) => verdictOf(rule).outcome === "broken");
  const marks = only(
    readMarks(readMessages(fileLines(run.stdout)), tag),
    new Set(names(brokenRules, "invariant")),
  );
  const past = mark(graph, marks, spec.variables, rules, find);
  const excludes = hasSection(spec, "ACTION_CONSTRAINT");
  const complete = !drawing && !hasSection(spec, "CONSTRAINT", "ACTION_CONSTRAINT");
  const bugOf = (trace: Trace) => lasso(graph, trace, spec.variables, find);
  for (const rule of brokenRules) {
    if (rule.kind === "deadlock" && complete) deadEnds(graph, rule);
    const { messages } = verdictOf(rule);
    if (!messages) continue;
    const counterexample = readCounterexample(messages);
    if (drawing && !bugOf({ seq: counterexample, loop: undefined })) continue;
    addPast(graph, { counterexample, names: spec.variables, rule, past, excludes, find });
  }
  return { graph, drawing, bugOf };
};

const drawPaths = (spec: Spec, rules: Rule[], { verdictOf }: Judged) => {
  const drawn = pathGraph(spec.variables);
  const paths: Bug[] = [];
  for (const rule of rules) {
    const { outcome, messages } = verdictOf(rule);
    if (outcome === "broken" && messages) paths.push(drawn.bug(rule, readCounterexample(messages)));
  }
  return { graph: drawn.graph, paths, bugOf: drawn.lasso };
};

const checkIn = async (session: Session, checks: Checks, bounds: Bounds): Promise<CheckResult> => {
  const { specFile, dir } = session;
  const sany = await runSany(session);
  const module = path.basename(specFile, ".tla");
  const folder = path.dirname(path.resolve(specFile));
  const spec = { ...readSpec({ module, sany, checks }), folder };
  const rules = stateRules(spec);
  const all: Rule[] = [
    ...rules,
    ...spec.properties.map((name) => ({ kind: "property" as const, name })),
  ];
  fs.writeFileSync(path.join(dir, "ChartBound.tla"), boundRun(spec.module, bounds.rerunStates));
  const judged = await judge(session, spec, all, bounds.rerunStates);
  const exit = exitClass(judged.first.status);
  if (exit === 2) throw failed(specFile, judged.first);
  const common = {
    spec,
    exit,
    stop: judged.stop,
    states: judged.states,
    messages: messagesOf(judged.first.output),
    rules: rules.map(judged.verdictOf),
    bounds,
  };
  const drawn =
    judged.states.distinct <= bounds.chartStates
      ? await drawGraph(session, spec, rules, judged, bounds.chartStates)
      : undefined;
  if (drawn) {
    const { graph, drawing, bugOf } = drawn;
    const properties = propertiesWith(spec, sany, judged, bugOf);
    return { ...common, graph, paths: undefined, properties, drawing };
  }
  const { graph, paths, bugOf } = drawPaths(spec, rules, judged);
  const properties = propertiesWith(spec, sany, judged, bugOf);
  return { ...common, graph, paths, properties, drawing: undefined };
};

export async function check(
  specFile: string,
  configFile: string,
  tlc: Tlc,
  bounds: Bounds = DEFAULT_BOUNDS,
  limits: Limits = DEFAULT_LIMITS,
): Promise<CheckResult> {
  const cfg = readConfig({ file: configFile, text: fs.readFileSync(configFile, "utf8") });
  const checks = readChecks({ configFile, config: cfg });
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "statechart-"));
  const opened: Held[] = [];
  try {
    return await checkIn(openSession(specFile, dir, tlc, limits, opened), checks, bounds);
  } finally {
    try {
      for (const output of opened) output.settle();
    } finally {
      fs.rmSync(dir, { recursive: true, force: true });
    }
  }
}
