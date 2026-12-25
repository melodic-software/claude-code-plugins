import { strict as assert } from "node:assert";
import { execFileSync } from "node:child_process";
import { readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import vm from "node:vm";

import { tempDir } from "../test-tmp.mjs";
import { decide, script } from "./relocate-note.mjs";

function world(counts, hidden = [], answer = () => undefined) {
  const calls = { evaluate: [], screenshot: [], closed: false, media: [], viewport: [], host: 0 };
  const L = (sel) => ({
    sel,
    locator: (s) => L(`${sel} >> ${s}`),
    getByTestId: (t) => L(`${sel} >> testid=${t}`),
    and: (o) => L(`(${sel}) & (${o.sel})`),
    nth: (i) => L(`${sel} >> nth=${i}`),
    count: async () => counts[sel] ?? 0,
    isVisible: async () => (counts[sel] ?? 0) === 1 && !hidden.includes(sel),
    scrollIntoViewIfNeeded: async () => {
      calls.shot = sel;
    },
    boundingBox: async () => ({ x: 100, y: 50, width: 200, height: 40 }),
  });
  const main = {},
    frame = {
      evaluate: async (fn, arg) => {
        calls.evaluate.push(arg);
        return answer(arg, fn);
      },
    };
  const p = {
    emulateMedia: async (o) => {
      calls.media.push(o);
    },
    setViewportSize: async (o) => {
      calls.viewport.push(o);
    },
    evaluate: async () => {
      calls.host++;
    },
    goto: async (url) => {
      calls.url = url;
    },
    waitForFunction: async () => {},
    frames: () => [main, frame],
    mainFrame: () => main,
    frameLocator: () => L("frame"),
    locator: () => ({ boundingBox: async () => ({ x: 0, y: 0, width: 960, height: 800 }) }),
    screenshot: async (o) => {
      calls.screenshot.push(o);
    },
    close: async () => {
      calls.closed = true;
    },
  };
  return { page: { context: () => ({ newPage: async () => p }) }, calls };
}

const ROOT = "frame >> :root";
const B = `${ROOT} >> [data-variant="B"]`;
const S = `${B} >> [data-screen-state="empty"]`;
const PATH = `${S} >> :scope > div:nth-of-type(1) > article:nth-of-type(2)`;
const CARDS = `${S} >> testid=shipments-parcel-card`;
const note = {
  kind: "element",
  variant: { key: "B" },
  state: { key: "empty" },
  content: "worst",
  anchor: {
    testid: "shipments-parcel-card",
    testidIndex: 1,
    tag: "article",
    cssPath: "div:nth-of-type(1) > article:nth-of-type(2)",
  },
  rect: { x: 10, y: 20, w: 30, h: 5 },
  text: "Make this card taller.",
};
const strongNote = {
  ...note,
  anchor: {
    ...note.anchor,
    tag: "strong",
    cssPath: "div:nth-of-type(1) > article:nth-of-type(2) > strong:nth-of-type(1)",
  },
};
const VIEWPORT = {
  w: 700,
  h: 500,
  dpr: 2,
  scrollX: 0,
  scrollY: 40,
  colorScheme: "dark",
  reducedMotion: true,
};
const input = (n = note) => ({
  seq: 3,
  url: "http://127.0.0.1:4100/",
  note: n,
  shot: "/run/shots/3.png",
});
const run = async (counts, n = note, hidden = [], answer = undefined) => {
  const w = world(counts, hidden, answer);
  return { out: JSON.parse(await vm.runInThisContext(script(input(n)))(w.page)), calls: w.calls };
};
const scoped = { [B]: 1, [S]: 1, [`${ROOT}[data-vs-content="worst"]`]: 1 };

test("decide: the first rung that hits matches", () => {
  assert.deepEqual(
    decide([
      { rung: "testid", hit: true },
      { rung: "cssPath", hit: true },
    ]),
    { matched: "testid", confirmed: true },
  );
});
test("decide: a weaker rung after a broken stronger one matches unconfirmed", () => {
  assert.deepEqual(
    decide([
      { rung: "testid", hit: false, broken: true },
      { rung: "cssPath", hit: true },
    ]),
    { matched: "cssPath", confirmed: false },
  );
});
test("decide: an ambiguous stronger rung does not demote a weaker match", () => {
  assert.deepEqual(
    decide([
      { rung: "role", hit: false, broken: false },
      { rung: "cssPath", hit: true },
    ]),
    { matched: "cssPath", confirmed: true },
  );
});
test("decide: no rung hits", () => {
  assert.deepEqual(
    decide([
      { rung: "testid", hit: false, broken: true },
      { rung: "cssPath", hit: false, broken: true },
    ]),
    { matched: null, confirmed: false },
  );
});

test("restores the view, matches the test id's nth element in the scope and shoots it inside the frame", async () => {
  const { out, calls } = await run({
    ...scoped,
    [CARDS]: 2,
    [`${CARDS} >> nth=1`]: 1,
    [`(${CARDS} >> nth=1) & (frame >> article)`]: 1,
    [PATH]: 1,
  });
  assert.deepEqual(calls.evaluate[0], { variant: "B", state: "empty", content: "worst" });
  assert.equal(calls.url, "http://127.0.0.1:4100/");
  assert.deepEqual(out.restored, { variant: true, state: true, content: true });
  assert.deepEqual(
    out.rungs.map((r) => [r.rung, r.candidates, r.hit]),
    [
      ["testid", 2, true],
      ["cssPath", 1, true],
    ],
  );
  assert.equal(out.matched, "testid");
  assert.equal(out.confirmed, true);
  assert.equal(out.positionOnly, false);
  assert.equal(calls.screenshot.length, 1);
  assert.equal(calls.screenshot[0].path, "/run/shots/3.png");
  assert.match(calls.screenshot[0].style, /\.vs \{ visibility: hidden/);
  assert.match(
    calls.screenshot[0].style,
    /\[data-ui-feedback-layer\] \{ visibility: hidden/,
    "the run's note markers stay out of the shot",
  );
  assert.deepEqual(calls.screenshot[0].clip, { x: 100, y: 50, width: 200, height: 40 });
  assert.equal(calls.closed, true);
});

test("the scope itself carrying the test id is its first match", async () => {
  const self = `(${S}) & (frame >> testid=shipments-parcel-card)`;
  const n = { ...note, anchor: { ...note.anchor, testidIndex: 0, tag: "div", cssPath: "" } };
  const { out } = await run(
    { ...scoped, [self]: 1, [CARDS]: 2, [`(${S}) & (frame >> div)`]: 1 },
    n,
  );
  assert.deepEqual(out.rungs[0], { rung: "testid", candidates: 3, hit: true, broken: false });
  assert.equal(out.matched, "testid");
});

test("a test id on an ancestor: the path finds the noted element inside it", async () => {
  const path = `${S} >> :scope > ${strongNote.anchor.cssPath}`;
  const { out, calls } = await run(
    { ...scoped, [CARDS]: 2, [path]: 1, [`(${path}) & (${CARDS} >> nth=1 >> *)`]: 1 },
    strongNote,
  );
  assert.equal(out.matched, "testid");
  assert.equal(out.container, undefined);
  assert.equal(calls.shot, path);
});

test("a test id on an ancestor with the noted element's own tag: the path, not the ancestor, is shot", async () => {
  const n = {
    ...note,
    anchor: {
      ...note.anchor,
      tag: "div",
      cssPath: "div:nth-of-type(1) > div:nth-of-type(2) > div:nth-of-type(1)",
    },
  };
  const path = `${S} >> :scope > ${n.anchor.cssPath}`;
  const t = `${CARDS} >> nth=1`;
  const { out, calls } = await run(
    {
      ...scoped,
      [CARDS]: 2,
      [t]: 1,
      [`(${t}) & (frame >> div)`]: 1,
      [path]: 1,
      [`(${path}) & (${t} >> *)`]: 1,
    },
    n,
  );
  assert.equal(out.matched, "testid");
  assert.equal(out.confirmed, true);
  assert.equal(out.container, undefined);
  assert.equal(calls.shot, path);
});

test("a role attribute with several tokens is found by its first token", async () => {
  const n = { ...note, anchor: { tag: "a", role: "button", cssPath: "a:nth-of-type(9)" } };
  const r = `${S} >> a[role~="button"]`;
  const { out, calls } = await run({ ...scoped, [r]: 1 }, n);
  assert.deepEqual(out.rungs[0], { rung: "role", candidates: 1, hit: true, broken: false });
  assert.equal(out.matched, "role");
  assert.equal(calls.shot, r);
});

test("a test id on an ancestor whose path finds nothing: the ancestor stands in, unconfirmed", async () => {
  const t = `${CARDS} >> nth=1`;
  const { out, calls } = await run({ ...scoped, [CARDS]: 2, [t]: 1 }, strongNote);
  assert.equal(out.matched, "testid");
  assert.equal(out.container, true);
  assert.equal(out.confirmed, false);
  assert.equal(calls.screenshot.length, 1);
});

test("a test id that is gone: the path still matches, unconfirmed", async () => {
  const { out } = await run({ ...scoped, [PATH]: 1 });
  assert.deepEqual(
    out.rungs.map((r) => [r.rung, r.candidates, r.hit]),
    [
      ["testid", 0, false],
      ["cssPath", 1, true],
    ],
  );
  assert.equal(out.matched, "cssPath");
  assert.equal(out.confirmed, false);
});

test("an index past the last match is broken", async () => {
  const { out } = await run({ ...scoped, [CARDS]: 1 });
  assert.deepEqual(out.rungs[0], { rung: "testid", candidates: 1, hit: false, broken: true });
});

test("role runs between the test id and the path; an ambiguous role does not demote the path", async () => {
  const n = { ...note, anchor: { tag: "article", role: "listitem", cssPath: note.anchor.cssPath } };
  const { out } = await run({ ...scoped, [`${S} >> article[role~="listitem"]`]: 2, [PATH]: 1 }, n);
  assert.deepEqual(
    out.rungs.map((r) => r.rung),
    ["role", "cssPath"],
  );
  assert.equal(out.matched, "cssPath");
  assert.equal(out.confirmed, true);
});

test("nothing found: the stored box is shot, labeled position only", async () => {
  const { out, calls } = await run({ ...scoped, [`frame >> [data-relocate-position]`]: 1 });
  assert.equal(out.matched, null);
  assert.equal(out.positionOnly, true);
  assert.deepEqual(calls.evaluate[1], note.rect);
  assert.equal(calls.screenshot.length, 1);
});

test("nothing found and no stored box: no shot", async () => {
  const { rect: _r, ...n } = note;
  const { out, calls } = await run(scoped, n);
  assert.equal(out.positionOnly, false);
  assert.equal(calls.screenshot.length, 0);
});

test("a variant the page no longer has: nothing in it is searched", async () => {
  const { out } = await run({ [CARDS]: 2, [PATH]: 1 });
  assert.equal(out.restored.variant, false);
  assert.ok(out.rungs.every((r) => r.candidates === 0));
});

test("a matched element that is hidden is reported, not shot", async () => {
  const t = `${CARDS} >> nth=1`;
  const { out, calls } = await run(
    { ...scoped, [CARDS]: 2, [`(${t}) & (frame >> article)`]: 1, [t]: 1 },
    note,
    [t],
  );
  assert.equal(out.hidden, true);
  assert.equal(calls.screenshot.length, 0);
});

const QUOTE = { exact: "PT-1057", prefix: "Row 58 ", suffix: " Delayed" };
const textNote = { ...note, kind: "text", anchor: { ...note.anchor, textQuote: QUOTE } };
const QUOTED = "frame >> [data-relocate-quote]";
const helper =
  (quotes, missed = 0) =>
  (arg) =>
    arg?.quote ? quotes : Array.isArray(arg) ? missed : undefined;
const ON_CARD = `(${CARDS} >> nth=1) & (${QUOTED})`;
const hitAll = {
  ...scoped,
  [CARDS]: 2,
  [`${CARDS} >> nth=1`]: 1,
  [`(${CARDS} >> nth=1) & (frame >> article)`]: 1,
  [PATH]: 1,
  [QUOTED]: 1,
  [ON_CARD]: 1,
};

test("the text quote is the rung after the path, and reaches the frame only as an argument", async () => {
  const { out, calls } = await run(hitAll, textNote, [], helper(1));
  assert.deepEqual(
    out.rungs.map((r) => [r.rung, r.candidates, r.hit]),
    [
      ["testid", 2, true],
      ["cssPath", 1, true],
      ["textQuote", 1, true],
    ],
  );
  assert.deepEqual(calls.evaluate[1], { variant: "B", state: "empty", quote: QUOTE });
  assert.equal(out.matched, "testid");
  assert.equal(out.confirmed, true);
  assert.equal(out.quoteMissing, undefined);
});

test("a text note whose element is found but whose quote is not is unconfirmed", async () => {
  const { out } = await run(hitAll, textNote, [], helper(0));
  assert.equal(out.matched, "testid");
  assert.equal(out.quoteMissing, true);
  assert.equal(out.confirmed, false);
});

test("a quote found on another element than the one the test id chose is unconfirmed", async () => {
  const { [ON_CARD]: _on, ...elsewhere } = hitAll;
  const { out, calls } = await run(elsewhere, textNote, [], helper(1));
  assert.equal(out.matched, "testid");
  assert.equal(out.quoteElsewhere, true);
  assert.equal(out.confirmed, false);
  assert.equal(calls.shot, `${CARDS} >> nth=1`);
});

test("a quote inside the chosen element agrees with it", async () => {
  const { [ON_CARD]: _on, ...inside } = hitAll;
  const { out } = await run(
    { ...inside, [`${CARDS} >> nth=1 >> [data-relocate-quote]`]: 1 },
    textNote,
    [],
    helper(1),
  );
  assert.equal(out.quoteElsewhere, undefined);
  assert.equal(out.confirmed, true);
});

test("with the test id and path broken, the quote finds the text, unconfirmed", async () => {
  const { out, calls } = await run({ ...scoped, [QUOTED]: 1 }, textNote, [], helper(1));
  assert.equal(out.matched, "textQuote");
  assert.equal(out.confirmed, false);
  assert.equal(calls.shot, QUOTED);
});

test("a quote found twice is ambiguous: no hit, not broken", async () => {
  const { out } = await run(hitAll, textNote, [], helper(2));
  assert.deepEqual(out.rungs.at(-1), {
    rung: "textQuote",
    candidates: 2,
    hit: false,
    broken: false,
  });
  assert.equal(out.confirmed, true);
});

test("the data log replays after the view is shown, and a missed step is reported", async () => {
  const log = [
    { op: "seed", n: 100 },
    { op: "toggle", name: "filter" },
  ];
  const n = { ...note, data: { log } };
  let r = await run(hitAll, n, [], helper(0, 0));
  assert.deepEqual(r.calls.evaluate[0], { variant: "B", state: "empty", content: "worst" });
  assert.deepEqual(r.calls.evaluate[1], log);
  assert.equal(r.out.restored.data, true);
  r = await run(hitAll, n, [], helper(0, 1));
  assert.equal(r.out.restored.data, false, "a data control the page no longer has");
  assert.equal(r.out.unmarked, undefined);
  r = await run(hitAll, n, [], helper(0, null));
  assert.equal(r.out.restored.data, false, "no frame helper");
});

test("a page that marks no data control is reported apart from one whose control was removed", async () => {
  const n = { ...note, data: { log: [{ op: "toggle", name: "filter" }] } };
  const unmarked = await run(hitAll, n, [], helper(0, -1));
  assert.equal(unmarked.out.restored.data, undefined);
  assert.deepEqual(unmarked.out.unmarked, ["data"]);
  const removed = await run(hitAll, n, [], helper(0, 1));
  assert.deepEqual([removed.out.restored.data, removed.out.unmarked], [false, undefined]);
});

test("content flips in the log replay in order, and the note's content set is shown last", async () => {
  const log = [
    { op: "seed", n: 10 },
    { op: "content", name: "worst" },
    { op: "seed", n: 10 },
  ];
  const { calls } = await run(hitAll, { ...note, data: { log } }, [], helper(0, 0));
  assert.equal(calls.evaluate[0].content, undefined);
  assert.deepEqual(calls.evaluate[1], log);
  assert.deepEqual(calls.evaluate[2], { content: "worst" });
});

test("the note's controls are set after the data log and before the anchors run, and a control the page lacks is reported", async () => {
  const controls = { "card-gap": "24", accent: "#aa3300" };
  const log = [{ op: "seed", n: 10 }];
  const answer = (missed) => (arg) => (Array.isArray(arg) ? 0 : arg?.accent ? missed : undefined);
  let r = await run(hitAll, { ...note, data: { log }, controls }, [], answer(0));
  assert.deepEqual(
    r.calls.evaluate.slice(1, 3),
    [log, controls],
    "data log first, then the controls",
  );
  assert.equal(r.out.restored.controls, true);
  r = await run(hitAll, { ...note, controls }, [], answer(1));
  assert.equal(r.out.restored.controls, false, "one control the page no longer has");
  assert.equal(r.out.unmarked, undefined);
  r = await run(hitAll, { ...note, controls }, [], answer(null));
  assert.equal(r.out.restored.controls, false, "no frame helper");
  r = await run(hitAll, { ...note, controls }, [], answer(-1));
  assert.equal(
    r.out.restored.controls,
    undefined,
    "no controls runtime: the page marks no control",
  );
  assert.deepEqual(r.out.unmarked, ["controls"]);
  r = await run(hitAll, note, [], answer(0));
  assert.equal(r.out.restored.controls, undefined, "a note without controls sets none");
});

test("a page without the frame helper reports its data log and controls not restored, never unmarked", async () => {
  const controls = { accent: "#aa3300" };
  const bare = (arg, fn) => {
    if (!Array.isArray(arg) && !arg?.accent) return undefined;
    globalThis.window = {};
    try {
      return fn(arg);
    } finally {
      delete globalThis.window;
    }
  };
  const { out } = await run(
    hitAll,
    { ...note, data: { log: [{ op: "seed", n: 10 }] }, controls },
    [],
    bare,
  );
  assert.deepEqual(
    [out.restored.data, out.restored.controls, out.unmarked],
    [false, false, undefined],
  );
});

test("the note's viewport sets the page size, color scheme and motion before the page loads", async () => {
  const { out, calls } = await run(hitAll, { ...note, viewport: VIEWPORT });
  assert.deepEqual(calls.media, [{ colorScheme: "dark", reducedMotion: "reduce" }]);
  assert.deepEqual(calls.viewport, [{ width: 700, height: 500 }]);
  assert.equal(calls.host, 1);
  assert.equal(out.restored.viewport, true);
  const plain = await run(hitAll);
  assert.deepEqual([plain.calls.media, plain.calls.viewport, plain.calls.host], [[], [], 0]);
  assert.equal(plain.out.restored.viewport, undefined);
  assert.equal(plain.out.restored.scroll, undefined);
});

test("the frame is scrolled to the note's scroll position after the view is shown, and a page that cannot scroll there is reported", async () => {
  const scrolls = (reached) => (arg) => (arg && "scrollY" in arg ? reached : undefined);
  let r = await run(hitAll, { ...note, viewport: VIEWPORT }, [], scrolls(true));
  assert.deepEqual(r.calls.evaluate[0], { variant: "B", state: "empty", content: "worst" });
  assert.deepEqual(r.calls.evaluate[1], { scrollX: 0, scrollY: 40 });
  assert.equal(r.out.restored.scroll, true);
  r = await run(hitAll, { ...note, viewport: VIEWPORT }, [], scrolls(false));
  assert.equal(r.out.restored.scroll, false);
});

test("a region's shot is the box the person drew, position only when its anchor is gone", async () => {
  const region = { ...note, kind: "region", elements: [] };
  const box = `frame >> [data-relocate-position]`;
  let r = await run({ ...hitAll, [box]: 1 }, region);
  assert.equal(r.out.matched, "testid");
  assert.equal(r.out.region, true);
  assert.equal(r.out.positionOnly, false);
  assert.equal(r.calls.shot, box);
  assert.deepEqual(r.calls.evaluate.at(-1), note.rect);
  r = await run({ ...scoped, [box]: 1 }, region);
  assert.equal(r.out.matched, null);
  assert.equal(r.out.positionOnly, true);
});

const FILTER = `${S} >> testid=shipments-filter`;
const TO_PATH = `${S} >> :scope > div:nth-of-type(1) > button:nth-of-type(1)`;
const moveNote = {
  ...note,
  kind: "move",
  to: {
    anchor: {
      testid: "shipments-filter",
      tag: "button",
      cssPath: "div:nth-of-type(1) > button:nth-of-type(1)",
    },
    point: { x: 5, y: 8 },
  },
};
const toFound = {
  [FILTER]: 1,
  [`${FILTER} >> nth=0`]: 1,
  [`(${FILTER} >> nth=0) & (frame >> button)`]: 1,
  [TO_PATH]: 1,
};

test("a move arrow runs the anchor ladder on both ends and reports the destination under to", async () => {
  const { out, calls } = await run({ ...hitAll, ...toFound }, moveNote);
  assert.deepEqual([out.matched, out.confirmed], ["testid", true]);
  assert.equal(calls.shot, `${CARDS} >> nth=1`, "the shot is the element to move");
  assert.deepEqual(
    out.to.rungs.map((r) => [r.rung, r.candidates, r.hit]),
    [
      ["testid", 1, true],
      ["cssPath", 1, true],
    ],
  );
  assert.deepEqual(
    [out.to.matched, out.to.confirmed, out.to.positionOnly],
    ["testid", true, false],
  );
});

test("a move arrow's destination that is gone, or that is only a point, is position only", async () => {
  let { out } = await run(hitAll, moveNote);
  assert.deepEqual(
    [out.matched, out.to.matched, out.to.confirmed, out.to.positionOnly],
    ["testid", null, false, true],
  );
  ({ out } = await run(hitAll, { ...moveNote, to: { point: { x: 5, y: 8 } } }));
  assert.deepEqual(out.to, { rungs: [], matched: null, confirmed: false, positionOnly: true });
  const { to: _to, ...noEnd } = moveNote;
  ({ out } = await run(hitAll, noEnd));
  assert.deepEqual(
    out.to,
    { rungs: [], matched: null, confirmed: false, positionOnly: true },
    "a hand-written move with no to",
  );
});

test("the script carries its input as one JSON literal, whatever the note's text holds", async () => {
  const text = "x\"); process.exit(1); //${1}$&$'` </script>";
  const i = input({ ...note, text });
  const src = script(i);
  assert.ok(src.includes(JSON.stringify(i)));
  const fn = vm.runInNewContext(src);
  const w = world({ ...scoped, [PATH]: 1 });
  const out = JSON.parse(await fn(w.page));
  assert.equal(out.seq, 3);
  assert.equal(
    JSON.stringify(w.calls.evaluate[0]),
    JSON.stringify({ variant: "B", state: "empty", content: "worst" }),
  );
});

const cli = fileURLToPath(new URL("./relocate-note.mjs", import.meta.url));
const runCli = (args) => {
  try {
    return {
      code: 0,
      out: execFileSync(process.execPath, [cli, ...args], { encoding: "utf8", stdio: "pipe" }),
    };
  } catch (e) {
    return { code: e.status, out: String(e.stderr) };
  }
};
const runDir = (seq, event) => {
  const d = tempDir("relocate-");
  writeFileSync(join(d, "actions.json"), JSON.stringify({ seq, events: [event] }));
  return d;
};

test("the command takes both host urls the bridge prints and refuses another host", () => {
  const d = runDir(3, { seq: 3, ...note });
  const code = (host) => runCli(["--dir", d, "--seq", "3", "--url", `http://${host}:4100/`]).code;
  assert.deepEqual(["127.0.0.1", "localhost", "localhost.example.com"].map(code), [0, 0, 2]);
});

test("the command writes the script and names the shot from the seq alone", () => {
  const d = runDir(3, { seq: 3, at: "2026-11-13T00:00:00Z", deliveredAt: "x", ...note });
  const r = runCli(["--dir", d, "--seq", "3", "--url", "http://127.0.0.1:4100/"]);
  assert.equal(r.code, 0, r.out);
  const out = JSON.parse(r.out);
  assert.equal(out.shot, join(d, "shots", "3.png"));
  assert.ok(readFileSync(out.script, "utf8").includes(JSON.stringify(note)));
});

test("the command refuses a bad seq, a foreign url, a missing note and a note outside the contract", () => {
  const d = runDir(1, { seq: 1, ...note, label: "Export" });
  const url = "http://127.0.0.1:4100/";
  assert.equal(runCli(["--dir", d, "--seq", "../1", "--url", url]).code, 2);
  assert.equal(runCli(["--dir", d, "--seq", "1", "--url", "https://example.com/"]).code, 2);
  assert.equal(runCli(["--dir", d, "--seq", "2", "--url", url]).code, 2);
  assert.match(runCli(["--dir", d, "--seq", "1", "--url", url]).out, /outside the note contract/);
});
