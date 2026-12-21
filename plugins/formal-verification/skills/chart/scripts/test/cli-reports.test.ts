import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { plainText } from "../backends/plain-text.ts";
import { readMessages } from "../frontends/messages.ts";
import { copyCase, corpus, here, read, run, writeView } from "./cli-helpers.ts";
import { drawn } from "./drawn.ts";

test("a broken property is named in the report, and its TLC trace is in tlc-NAME.out", () => {
  const dir = path.join(corpus, "MediaPlayerProps");
  const r = run(dir);
  assert.equal(r.status, 1);
  for (const p of ["EventuallyPlays", "QuietWhenStopped"]) {
    assert.match(r.report, new RegExp(`^## ${p} breaks\n.*tlc-${p}\\.out`, "m"));
    const out = read(path.join(r.out, `tlc-${p}.out`));
    const from: string[] = [];
    for (const name of Object.keys(r.configs)) {
      const tool = name.startsWith("verdict-") && read(path.join(dir, `${name}.out`));
      if (tool && out === `${[...plainText(readMessages(tool))].join("")}\n`) from.push(name);
    }
    assert.equal(from.length, 1, p);
    assert.match(r.configs[from[0]], new RegExp(`^PROPERTY ${p}$`, "m"));
    assert.match(out, /^TLC2 Version /);
    assert.doesNotMatch(out, /@!@!@/);
  }
  assert.match(read(path.join(r.out, "tlc-QuietWhenStopped.out")), /^State 2: <YouTurnItUp /m);
  assert.match(r.report, /^## Rules that hold\n.*\bEventuallyStops\b.*\bStaysTyped\b/m);
});

test("TLC checks the rules and draws the chart with VIEW and SYMMETRY, and the report says an arrow can lead to a representative", () => {
  const dir = copyCase("MediaPlayer", (d) =>
    fs.appendFileSync(path.join(d, "MediaPlayer.cfg"), "\nVIEW vars\nSYMMETRY Perms\n"),
  );
  const r = run(dir);
  assert.equal(r.status, 1);
  const verdict = r.configs["verdict-1"];
  assert.match(verdict, /^PROPERTY EventuallyStops$/m);
  for (const config of [verdict, r.configs.ChartRun]) {
    assert.match(config, /^VIEW vars$/m);
    assert.match(config, /^SYMMETRY Perms$/m);
  }
  assert.match(
    r.report,
    /^With VIEW and SYMMETRY, TLC keeps one representative for each group of states that it counts as the same\. An arrow can lead to the representative rather than to the state that the step reaches\.$/m,
  );
  assert.doesNotMatch(run(path.join(corpus, "MediaPlayer")).report, /representative/);
});

const overBudget = (file: string) =>
  fs.writeFileSync(file, read(file).replace(/\b\d+( distinct states found)/g, "1234$1"));

test("a check above the chart budget skips the drawing run and draws only the bug paths", () => {
  const dir = copyCase("FirstRule", (d) => {
    for (const f of fs.readdirSync(d))
      if (/^verdict-\d+\.out$/.test(f)) overBudget(path.join(d, f));
  });
  const r = run(dir);
  assert.equal(r.status, 1);
  assert.equal(r.configs.ChartRun, undefined);
  assert.ok(r.files.includes("chart.mmd"));
  assert.match(
    r.report,
    /^TLC reached more states than the chart budget of 500, so the chart draws only the bug paths: 4 states and 3 arrows\.$/m,
  );
  for (const rule of ["NotOne", "NotOneOrThree", "AlsoNotOne", "NoDeadlock"])
    assert.match(r.report, new RegExp(`^## ${rule} breaks$`, "m"));
});

test("a passing check above the chart budget writes no chart.mmd and gives the state count", () => {
  const dir = copyCase("Login", (d) => overBudget(path.join(d, "verdict-1.out")));
  const r = run(dir);
  assert.equal(r.status, 0);
  assert.equal(r.configs.ChartRun, undefined);
  assert.deepEqual(r.files, ["report.md", "tlc.out"]);
  assert.match(
    r.report,
    /^TLC reached 1,234 states, more than the chart budget of 500, so the command wrote no chart\.mmd\.$/m,
  );
  assert.match(r.report, /^## Rules that hold\nTypeOK, NoDeadlock$/m);
});

test("a property that INSTANCE actions break above the chart budget draws their qualified names and the loop", () => {
  const dir = copyCase("CounterInstance", (d) => overBudget(path.join(d, "verdict-1.out")));
  const r = run(dir);
  assert.equal(r.status, 1);
  assert.equal(r.configs.ChartRun, undefined);
  assert.match(
    r.report,
    /^1\. C!Up: 1\n2\. C!Up: 2\n3\. C!Back: 1\n```\nThe run loops through "1" and "2" forever\.$/m,
  );
  assert.match(read(path.join(r.out, "chart.mmd")), /^  s\d+ --> s\d+: C!Back$/m);
});

test("a drawing run that counts more states than the chart budget gives only the bug paths", () => {
  const dir = copyCase("FirstRule", (d) => overBudget(path.join(d, "ChartRun.out")));
  const r = run(dir);
  assert.equal(r.status, 1);
  assert.match(r.configs.ChartRun, /^CONSTRAINT ChartBudget$/m);
  assert.match(
    r.report,
    /^TLC reached more states than the chart budget of 500, so the chart draws only the bug paths: 4 states and 3 arrows\.$/m,
  );
});

test("a property with no temporal operator says TLC checked it only in the initial states", () => {
  const r = run(path.join(corpus, "Counter"));
  assert.equal(r.status, 0);
  assert.match(r.report, /^## Rules that hold\nLow, StaysSmall\n/m);
  assert.match(
    r.report,
    /^TLC checked Low only in the initial states, because it has no \[\], <>, or ~>\. List it as an INVARIANT to check every state\.$/m,
  );
  assert.doesNotMatch(r.report, /TLC checked StaysSmall/);
});

test("a property that the config replaces with a state predicate gets the initial-states note", () => {
  const dir = copyCase("Counter", (d) =>
    fs.writeFileSync(
      path.join(d, "Counter.cfg"),
      "SPECIFICATION Spec\nCONSTANT StaysSmall <- Low\nPROPERTY StaysSmall\nCHECK_DEADLOCK FALSE\n",
    ),
  );
  const r = run(dir);
  assert.equal(r.status, 0);
  assert.match(r.report, /^TLC checked StaysSmall only in the initial states, /m);
});

test("a property that an extended module also defines as LOCAL takes the root definition's level", () => {
  const r = run(path.join(corpus, "Shadow"));
  assert.equal(r.status, 0);
  assert.doesNotMatch(r.report, /TLC checked Shadow/);
  assert.match(r.report, /^TLC checked Shade only in the initial states, /m);
  assert.match(r.report, /^TLC checked Hold only in the initial states, /m);
});

test("a property from an extended module gets the initial-states note too", () => {
  const dir = copyCase("MediaPlayerProps", (d) => {
    fs.appendFileSync(path.join(d, "MediaPlayerProps.cfg"), "\nPROPERTY TypeOK\n");
    fs.copyFileSync(path.join(d, "verdict-6.out"), path.join(d, "verdict-7.out"));
  });
  const r = run(dir);
  assert.match(r.report, /^TLC checked TypeOK only in the initial states, /m);
  assert.doesNotMatch(r.report, /TLC checked (EventuallyStops|StaysTyped)/);
});


test("a step hidden by the view is not drawn, and the report counts it", () => {
  const dir = path.join(corpus, "MediaPlayer");
  const hidden = new Set(read(path.join(dir, "graph.dot")).match(/^.* -> .*label="ACallComesIn"/gm))
    .size;
  const view = path.join(fs.mkdtempSync(path.join(os.tmpdir(), "statechart-view-")), "view.mjs");
  fs.writeFileSync(
    view,
    `export * from ${JSON.stringify(path.join(dir, "view.mjs"))};\n` +
      `import { step as words } from ${JSON.stringify(path.join(dir, "view.mjs"))};\n` +
      `export const step = (action, from, to) => action === "ACallComesIn" ? null : words(action, from, to);\n`,
  );
  const r = run(dir, { view });
  assert.equal(r.status, 1);
  assert.match(
    r.report,
    new RegExp(`^The view hides ${hidden} steps, so the chart does not draw them\\.$`, "m"),
  );
  assert.doesNotMatch(read(path.join(r.out, "chart.mmd")), /a call comes in/);
  assert.match(r.report, /^1\. you turn it up: Playback Stopped, Volume Loud$/m);
});

test("a view that hides a step of a bug path stops the command with exit 2", () => {
  const dir = path.join(corpus, "MediaPlayer");
  const view = path.join(fs.mkdtempSync(path.join(os.tmpdir(), "statechart-view-")), "view.mjs");
  fs.writeFileSync(
    view,
    `export * from ${JSON.stringify(path.join(dir, "view.mjs"))};\n` +
      `export const step = (action) => (action === "YouTurnItUp" ? null : action);\n`,
  );
  const r = run(dir, { view });
  assert.equal(r.status, 2);
  assert.match(r.stderr, /LoudWhenStopped/);
  assert.deepEqual(r.files, []);
});

for (const [what, body, words] of [
  ["state() returns a number", "export const state = (v) => 7;", /state\(\) returned 7/],
  ["state() reads a missing variable", "export const state = (v) => `${v.nope}`;", /undefined/],
  ["step() returns an empty label", 'export const step = () => "";', /step\(\) returned ""/],
  [
    "group() names no color",
    'export const group = () => "Busy";\nexport const colors = {};',
    /group\(\) returned "Busy"/,
  ],
] satisfies [string, string, RegExp][]) {
  test(`a view whose ${what} stops the command with exit 2`, () => {
    const view = path.join(fs.mkdtempSync(path.join(os.tmpdir(), "statechart-view-")), "view.mjs");
    fs.writeFileSync(view, body);
    const r = run(path.join(corpus, "Login"), { view });
    assert.equal(r.status, 2);
    assert.match(r.stderr, words);
  });
}


for (const [what, body, words] of [
  [
    "gives a group a mark class as its color",
    'export const group = () => "Working";\nexport const colors = { Working: "breaks" };',
    /\bWorking\b[\s\S]*"breaks"[\s\S]*\bblue\b[\s\S]*\bpink\b/,
  ],
  [
    "gives a group a color outside the theme",
    'export const group = () => "Lost";\nexport const colors = { Lost: "red" };',
    /^The view's colors give "Lost" the color "red"\. Give each group blue, orange, purple, yellow, teal, tan or pink\.\n$/,
  ],
  [
    "exports colors as a Map",
    'export const colors = new Map([["Busy", "blue"]]);',
    /^The view's colors must be a plain object\.\n$/,
  ],
  [
    "exports group() but no colors",
    'export const group = () => "Working";',
    /\bgroup\b[\s\S]*\bcolors\b/,
  ],
  [
    "misspells an export",
    "export const state = (v) => v.main;\nexport const steps = (a) => a;",
    /\bsteps\b[\s\S]*\bstep\b/,
  ],
  ["has a default export", "export default { state: (v) => v.main };", /\bdefault\b/],
  ["exports colors as a string", 'export const colors = "blue";', /\bcolors\b[\s\S]*\bobject\b/],
  ["exports a number as its title", "export const title = 7;", /\btitle\b[\s\S]*\bstring\b/],
] satisfies [string, string, RegExp][]) {
  test(`a view that ${what} stops the command with exit 2 before TLC runs`, () => {
    const r = run(path.join(corpus, "Login"), { view: writeView(body) });
    assert.equal(r.status, 2);
    assert.match(r.stderr, words);
    assert.deepEqual(r.files, []);
    assert.deepEqual(r.configs, {});
  });
}

test("a view module that throws null stops the command with exit 2 and no stack trace", () => {
  const r = run(path.join(corpus, "Login"), { view: writeView("throw null;\n") });
  assert.equal(r.status, 2);
  assert.equal(r.stderr, "null\n");
  assert.deepEqual(r.files, []);
  assert.deepEqual(r.configs, {});
});

test("a view module that throws an object with no prototype stops the command with exit 2", () => {
  const r = run(path.join(corpus, "Login"), {
    view: writeView("throw Object.create(null);\n"),
  });
  assert.equal(r.status, 2);
  assert.equal(r.stderr, "[Object: null prototype] {}\n");
  assert.deepEqual(r.files, []);
  assert.deepEqual(r.configs, {});
});

test("a view module that throws a plain object with a message prints the message", () => {
  const r = run(path.join(corpus, "Login"), {
    view: writeView('throw { message: "The view has no states." };\n'),
  });
  assert.equal(r.status, 2);
  assert.equal(r.stderr, "The view has no states.\n");
  assert.deepEqual(r.files, []);
  assert.deepEqual(r.configs, {});
});


test("a group that only a mixed chart state gets still needs a color", () => {
  const view = writeView(
    'export const state = (v) => v.main.split(".")[0];\n' +
      'export const group = (v) => v.main.includes("Checking") ? "Checking" : v.main.includes("Wrong") ? "Waiting" : undefined;\n' +
      'export const colors = { Waiting: "blue" };\n',
  );
  const r = run(path.join(corpus, "Login"), { view });
  assert.equal(r.status, 2);
  assert.match(r.stderr, /group\(\) returned "Checking"/);
  assert.deepEqual(r.files, []);
});

test("a view with a group in a theme color draws that color and names the group in the Legend", () => {
  const view = writeView(
    'export const state = (v) => v.main.split(".");\n' +
      'export const group = (v) => (v.main === "Signed in" ? "Done" : undefined);\n' +
      'export const colors = { Done: "teal" };\n' +
      'export const title = "Login";\n',
  );
  const r = run(path.join(corpus, "Login"), { view });
  assert.equal(r.stderr, "");
  assert.equal(r.status, 0);
  const chart = read(path.join(r.out, "chart.mmd"));
  assert.match(chart, /^title: "Login"$/m);
  const id = chart.match(/^ {2}(s\d+): Signed in$/m)?.[1];
  assert.match(chart, new RegExp(`^ {2}class ${id} teal$`, "m"));
  const legend = chart.match(/^ {4}(lg\d+): Done$/m)?.[1];
  assert.match(chart, new RegExp(`^ {2}class ${legend} teal$`, "m"));
});

const byX = (labels: unknown[]) => `export const state = (v) => ${JSON.stringify(labels)}[v.x];\n`;

const fanOut = (n: number) => {
  const lines = ["strict digraph DiskGraph {", '0 [label="x = 0",style = filled]'];
  for (let i = 1; i <= n; i++)
    lines.push(
      `${i} [label="x = ${i}"];`,
      `0 -> ${i} [label="Inc",color="black",fontcolor="black"];`,
    );
  return [...lines, "}"].join("\n");
};

test("a flat view names a label with U+0000 as written when a loop cannot take a step out of it", () => {
  const view = writeView(
    `export const state = (v) => (v.playback === "Stopped" || v.volume === "Muted" ? ${JSON.stringify("a\0b")} : v.playback);\n`,
  );
  const r = run(path.join(corpus, "MediaPlayerProps"), { view });
  assert.equal(r.status, 2);
  assert.equal(
    r.stderr,
    "The chart draws the step TheCallEnds out of a\0b, but the EventuallyPlays loop cannot take it there. Show in a label what stops it.\n",
  );
  assert.deepEqual(r.files, []);
});

for (const [what, c] of [
  [
    "a parent-state view keeps a label with U+0000 apart from the parent path it spells",
    {
      base: "Counter",
      view: byX([["a\0b"], ["a", "b"], ["c"], ["d"]]),
      status: 0,
      states: ["ab", "a", "b", "c", "d"],
      arrows: ["a start --> b", "ab --> a: Inc", "b --> c: Inc", "c --> d: Inc"],
      says: /^TLC reached 4 states and 3 steps\. The chart draws 4 states and 3 arrows\.$/m,
    },
  ],
  [
    "a regions view keeps a label with U+0000 apart from the parent path it spells, and the report names it as written",
    {
      base: "Counter",
      fanOut: 2,
      view: byX([
        { R: "f", S: "p" },
        { R: ["a\0b"], S: "q" },
        { R: ["a", "b"], S: "r" },
      ]),
      status: 0,
      states: ["R f", "S p", "R ab", "S q", "R a", "R b", "S r"],
      arrows: [
        "R f start --> S p",
        "R ab start --> S q",
        "R b start --> S r",
        "R a start --> R b",
        "S p --> R ab: Inc",
        "S p --> R a: Inc",
      ],
      says: /^The regions chart lets R f, S p go to R a\0b, S r by Inc, which the model never does\. So the chart draws parent states in place of regions\.$/m,
    },
  ],
  [
    "a flat view with U+0001 in a label draws each arrow between the states it joins",
    {
      base: "Counter",
      view: byX(["a\u0001b", "a", "b", "c"]),
      status: 0,
      states: ["a\u0001b", "a", "b", "c"],
      arrows: ["a\u0001b --> a: Inc", "a --> b: Inc", "b --> c: Inc"],
      says: /^TLC reached 4 states and 3 steps\. The chart draws 4 states and 3 arrows\.$/m,
    },
  ],
  [
    "a parent-state view with U+0001 in a label draws the chart",
    {
      base: "Counter",
      view: byX([["a\u0001b"], ["a", "b"], ["c"], ["d"]]),
      status: 0,
      states: ["a\u0001b", "a", "b", "c", "d"],
      arrows: ["a start --> b", "a\u0001b --> a: Inc", "b --> c: Inc", "c --> d: Inc"],
      says: /^TLC reached 4 states and 3 steps\. The chart draws 4 states and 3 arrows\.$/m,
    },
  ],
  [
    "a regions view with U+0001 in a label draws the chart",
    {
      base: "Counter",
      view: byX([
        { R: "a\u0001b", S: "p" },
        { R: "c", S: "p" },
        { R: "d", S: "p" },
        { R: "e", S: "p" },
      ]),
      status: 0,
      states: ["a\u0001b", "c", "d", "e", "p"],
      arrows: ["a\u0001b --> c: Inc", "c --> d: Inc", "d --> e: Inc"],
      says: /^TLC reached 4 states and 3 steps\. The chart draws 5 states and 3 arrows\.$/m,
    },
  ],
  [
    "a flat view reports a state with U+0002 in its label that breaks a rule",
    {
      base: "FirstRule",
      view: byX(["a", "b\u0002c", "d", "e"]),
      status: 1,
      states: ["a", "b\u0002c", "d", "e"],
      arrows: ["a --> b\u0002c: Next", "b\u0002c --> d: Next", "d --> e: Next"],
      says: /^## NotOne breaks\nThe shortest path has 1 step:\n```\n0\. a\n1\. Next: b\cBc\n```$/m,
    },
  ],
  [
    "a parent-state view reports a state with U+0002 in its label that breaks a rule",
    {
      base: "FirstRule",
      view: byX([["a"], ["P", "b\u0002c"], ["d"], ["e"]]),
      status: 1,
      states: ["a", "P", "b\u0002c", "d", "e"],
      arrows: ["P start --> b\u0002c", "a --> P: Next", "b\u0002c --> d: Next", "d --> e: Next"],
      says: /^## NotOne breaks\nThe shortest path has 1 step:\n```\n0\. a\n1\. Next: P \/ b\cBc\n```$/m,
    },
  ],
  [
    "a regions view reports a state with U+0002 in its label that breaks a rule",
    {
      base: "FirstRule",
      view: byX([
        { R: "a", S: "p" },
        { R: "b\u0002c", S: "p" },
        { R: "d", S: "p" },
        { R: "e", S: "p" },
      ]),
      status: 1,
      states: ["a", "b\u0002c", "d", "e", "p"],
      arrows: ["a --> b\u0002c: Next", "b\u0002c --> d: Next", "d --> e: Next"],
      says: /^## NotOne breaks\nThe shortest path has 1 step:\n```\n0\. R a, S p\n1\. Next: R b\cBc, S p\n```$/m,
    },
  ],
  [
    "a regions view with U+0003 in labels draws parent states when the regions chart would invent a move",
    {
      base: "Counter",
      fanOut: 4,
      view:
        byX([
          { R: "f", S: "p" },
          { R: "a", S: "r" },
          { R: "b", S: "q" },
          { R: "X\u0003a", S: "q" },
          { R: "X\u0003b", S: "r" },
        ]) +
        `export const step = (action, from, to) => (to.x <= 2 ? ${JSON.stringify("Go\u0003X")} : "Go");\n`,
      status: 0,
      states: ["R f", "S p", "R a", "S r", "R b", "S q", "R X\u0003a", "S q", "R X\u0003b", "S r"],
      arrows: [
        "R f start --> S p",
        "R a start --> S r",
        "R b start --> S q",
        "R X\u0003a start --> S q",
        "R X\u0003b start --> S r",
        "S p --> R a: Go\u0003X",
        "S p --> R b: Go\u0003X",
        "S p --> R X\u0003a: Go",
        "S p --> R X\u0003b: Go",
      ],
      says: /^The regions chart lets R f, S p go to R a, S q by Go\cCX, which the model never does\. So the chart draws parent states in place of regions\.$/m,
    },
  ],
] satisfies [
  string,
  {
    base: string;
    fanOut?: number;
    view: string;
    status: number;
    states: string[];
    arrows: string[];
    says: RegExp;
  },
][]) {
  test(what, () => {
    const width = c.fanOut;
    const dir = width
      ? copyCase(c.base, (d) => fs.writeFileSync(path.join(d, "graph.dot"), fanOut(width)))
      : path.join(corpus, c.base);
    const r = run(dir, { view: writeView(c.view) });
    assert.equal(r.stderr, "");
    assert.equal(r.status, c.status);
    assert.deepEqual(drawn(read(path.join(r.out, "chart.mmd"))), {
      states: c.states,
      arrows: c.arrows,
    });
    assert.match(r.report, c.says);
  });
}


for (const [what, config, words] of [
  [
    "a misspelled first keyword",
    "\\* The rules\nINVARIENT NeverLocked\nSPECIFICATION Spec\n",
    /^TLC refuses .*Login\.cfg at line 2\. It was expecting a keyword, but did not find it\.$/m,
  ],
  [
    "a CHECK_DEADLOCK value in lower case",
    "SPECIFICATION Spec\nINVARIANT TypeOK\nCHECK_DEADLOCK false\n",
    /Login\.cfg at line 3\. It was expecting TRUE or FALSE, but did not find it\./,
  ],
  [
    "an ALIAS line",
    "SPECIFICATION Spec\nINVARIANT TypeOK\nVIEW vars\nALIAS Pretty\n",
    /Login\.cfg at line 4\. It was expecting a keyword, but did not find it\./,
  ],
  [
    "a comma between invariants",
    "SPECIFICATION Spec\nINVARIANT TypeOK, NeverLocked\n",
    /Login\.cfg at line 2\. The invariant , specified in the configuration file is not defined in the specification\./,
  ],
  [
    "a keyword two times",
    "SPECIFICATION Spec\nINVARIANT TypeOK\nSPECIFICATION Spec\n",
    /Login\.cfg at line 3\. The keyword SPECIFICATION appeared twice\./,
  ],
  [
    "a constant value that TLC cannot read",
    "CONSTANT N = -1\nSPECIFICATION Spec\n",
    /Login\.cfg at line 1\..*"-"/,
  ],
  [
    "both SPECIFICATION and NEXT",
    "SPECIFICATION Spec\nNEXT Next\nINVARIANT TypeOK\n",
    /^TLC refuses the config .*Login\.cfg\. The configuration file cannot specify both INIT\/NEXT and SPECIFICATION fields\.$/m,
  ],
  [
    "no SPECIFICATION and no INIT",
    "\\* The rules\nINVARIANT TypeOK\n",
    /^TLC refuses the config .*Login\.cfg\. The configuration file did not specify the initial state predicate\.$/m,
  ],
  [
    "an operator constant with no arguments",
    "CONSTANT f() = 1\nSPECIFICATION Spec\n",
    /^TLC refuses .*Login\.cfg at line 1\. TLC gives no reason here\. An operator's arguments are one or more values in \( \), with commas between them\.$/m,
  ],
  [
    "operator arguments with no closing parenthesis",
    "SPECIFICATION Spec\n\nCONSTANT f(1, 2 = 3\n",
    /^TLC refuses .*Login\.cfg at line 3\. TLC gives no reason here\. An operator's arguments are one or more values in \( \), with commas between them\.$/m,
  ],
  [
    "a CONSTANT keyword on its own line before operator arguments with no closing parenthesis",
    "SPECIFICATION Spec\nCONSTANT\nf(1, 2\n= 3\n",
    /^TLC refuses .*Login\.cfg at line 2\. TLC gives no reason here\. An operator's arguments are one or more values in \( \), with commas between them\.$/m,
  ],
  [
    "a comma invariant before a CHECK_DEADLOCK value in lower case",
    "SPECIFICATION Spec\nINVARIANT ,\nCHECK_DEADLOCK false\n",
    /Login\.cfg at line 3\. It was expecting TRUE or FALSE, but did not find it\./,
  ],
  [
    "a comment that does not end",
    "SPECIFICATION Spec\nINVARIANT TypeOK\n(* The view\nVIEW vars\n",
    /Login\.cfg at line 3\..*\bcomment\b/,
  ],
  [
    "CHECK_DEADLOCK FALSE in a comment that does not end",
    "INVARIANT TypeOK\nSPECIFICATION Spec\n(* CHECK_DEADLOCK FALSE\n",
    /Login\.cfg at line 3\. A comment starts here and does not end\./,
  ],
  [
    "a no-break space before CHECK_DEADLOCK FALSE",
    "SPECIFICATION Spec\nINVARIANT TypeOK\n\u00a0CHECK_DEADLOCK FALSE\n",
    /Login\.cfg at line 3\. It cannot read the character "\u00a0" \(U\+00A0\) outside a string\./,
  ],
  [
    "a line separator before CHECK_DEADLOCK FALSE",
    "SPECIFICATION Spec\nINVARIANT TypeOK\u2028CHECK_DEADLOCK FALSE\n",
    /Login\.cfg at line 2\. It cannot read the character "\u2028" \(U\+2028\) outside a string\./,
  ],
  [
    "a byte order mark",
    "\uFEFFSPECIFICATION Spec\nINVARIANT TypeOK\n",
    /Login\.cfg at line 1\. The file starts with a byte order mark\. Save it as UTF-8 without one\.$/m,
  ],
] satisfies [string, string, RegExp][]) {
  test(`a config with ${what} stops the command with exit 2 before TLC runs`, () => {
    const dir = copyCase("Login", (d) => fs.writeFileSync(path.join(d, "Login.cfg"), config));
    const r = run(dir);
    assert.equal(r.status, 2);
    assert.match(r.stderr, words);
    assert.deepEqual(r.configs, {});
    assert.deepEqual(r.files, []);
  });
}

test("a nested comment hides all of its text, as in TLC", () => {
  const dir = copyCase("Login", (d) => {
    const file = path.join(d, "Login.cfg");
    fs.writeFileSync(file, `(* Off: (* old *) CHECK_DEADLOCK FALSE *)\n${read(file)}`);
  });
  const r = run(dir);
  assert.equal(r.status, 0);
  assert.equal(r.report, read(path.join(corpus, "Login", "report.md")));
});

test("a string constant keeps the keywords and comment markers in it", () => {
  const dir = copyCase("TwoPhase", (d) =>
    fs.writeFileSync(
      path.join(d, "TwoPhase.cfg"),
      'CONSTANT RM = {"INVARIANT (*", "\\\\* r2"}\nSPECIFICATION TPSpec\nINVARIANT TPTypeOK TCConsistent\n',
    ),
  );
  const r = run(dir);
  assert.equal(r.status, 1);
  assert.equal(r.report, read(path.join(corpus, "TwoPhase", "report.md")));
  assert.match(r.configs.ChartRun, /^CONSTANT RM = .*"INVARIANT \(\*".*"\\\\\* r2"/m);
  assert.deepEqual(r.configs.ChartRun.match(/^INVARIANT.*$/gm), ["INVARIANT ChartMark"]);
});

test("TYPE and TYPE_CONSTRAINT are config keywords, as in TLC", () => {
  const dir = copyCase("Login", (d) =>
    fs.writeFileSync(
      path.join(d, "Login.cfg"),
      "SPECIFICATION Spec\nINVARIANT TypeOK\nTYPE TypeOK\nTYPE_CONSTRAINT TypeOK\nVIEW vars\n",
    ),
  );
  const r = run(dir);
  assert.equal(r.status, 0);
  assert.equal(r.report, read(path.join(corpus, "Login", "report.md")));
  assert.match(r.configs.ChartRun, /^TYPE TypeOK$/m);
  assert.match(r.configs.ChartRun, /^TYPE_CONSTRAINT TypeOK$/m);
});
