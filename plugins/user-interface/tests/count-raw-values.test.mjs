import { strict as assert } from "node:assert";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { after, test } from "node:test";
import { fileURLToPath } from "node:url";

import { countRawValues } from "../scripts/count-raw-values.mjs";
import { walkFiles } from "../scripts/lib/walk.mjs";

const SCRIPT = join(dirname(fileURLToPath(import.meta.url)), "../scripts/count-raw-values.mjs");
const scratch = mkdtempSync(join(tmpdir(), "ui-raw-values-"));
after(() => rmSync(scratch, { recursive: true, force: true }));
const run = (args) => spawnSync(process.execPath, [SCRIPT, ...args], { encoding: "utf8" });
const valuesOf = (kind) => kind.values.map((v) => v.value);

test("values are counted by kind, and an exact repeat is grouped by where it is used", () => {
  const { color, length, duration, easing } = countRawValues([
    ".card { color: #1a1c1e; padding: 12px 16px; border-radius: 12px; }",
    ".chip { background: #1a1c1e; padding: 12px; transition: opacity 200ms cubic-bezier(0.32, 0.72, 0, 1); }",
  ]);
  assert.deepEqual(color, {
    total: 2,
    unique: 1,
    values: [{ value: "#1a1c1e", count: 2, uses: { background: 1, color: 1 } }],
  });
  assert.deepEqual(length, {
    total: 4,
    unique: 2,
    values: [
      { value: "12px", count: 3, uses: { padding: 2, "border-radius": 1 } },
      { value: "16px", count: 1, uses: { padding: 1 } },
    ],
  });
  assert.deepEqual(duration, {
    total: 1,
    unique: 1,
    values: [{ value: "200ms", count: 1, uses: { transition: 1 } }],
  });
  assert.deepEqual(easing, {
    total: 1,
    unique: 1,
    values: [{ value: "cubic-bezier(0.32, 0.72, 0, 1)", count: 1, uses: { transition: 1 } }],
  });
});

test("one value written two ways is one value", () => {
  const { color, length, duration } = countRawValues([
    ".a { color: #FFF; gap: .5rem; transition-duration: 0.2s } .b { color: #ffffff; gap: 0.50rem; transition-duration: 200ms }",
  ]);
  assert.deepEqual(valuesOf(color), ["#ffffff"]);
  assert.deepEqual(valuesOf(length), ["0.5rem"]);
  assert.deepEqual(valuesOf(duration), ["200ms"]);
});

test("px and rem stay apart, and a negative length counts as its size", () => {
  const { length } = countRawValues([".a { margin: -8px 8px; gap: 1rem; padding: 16px }"]);
  assert.deepEqual(length.values, [
    { value: "8px", count: 2, uses: { margin: 2 } },
    { value: "16px", count: 1, uses: { padding: 1 } },
    { value: "1rem", count: 1, uses: { gap: 1 } },
  ]);
});

test("a shadow is one value, and its parts are not counted again", () => {
  const { shadow, length, color } = countRawValues([
    ".card {\n  box-shadow:\n    0 1px 3px rgb(0 0 0 / 0.1),\n    0 4px 10px -4px rgb(0 0 0 / 0.1);\n  padding: 4px;\n}",
    'const card = { boxShadow: "0 1px 3px rgb(0 0 0 / 0.1), 0 4px 10px -4px rgb(0 0 0 / 0.1)" };',
  ]);
  assert.deepEqual(shadow.values, [
    {
      value: "0 1px 3px rgb(0 0 0 / 0.1), 0 4px 10px -4px rgb(0 0 0 / 0.1)",
      count: 2,
      uses: { "box-shadow": 1, boxShadow: 1 },
    },
  ]);
  assert.deepEqual(length.values, [{ value: "4px", count: 1, uses: { padding: 1 } }]);
  assert.equal(color.total, 0);
});

test("near values sit side by side, with nothing merged", () => {
  const { color, length } = countRawValues([
    ".a { color: #1a1c1e; gap: 12px } .b { color: #b8422e; gap: 64px } .c { color: #1b1d1f; gap: 8px } .d { color: #b9432f; gap: 13px }",
  ]);
  assert.deepEqual(valuesOf(color), ["#1a1c1e", "#1b1d1f", "#b8422e", "#b9432f"]);
  assert.deepEqual(valuesOf(length), ["8px", "12px", "13px", "64px"]);
});

test("a color in any notation is sorted with the others, and one it cannot place comes last", () => {
  const { color } = countRawValues([
    ".a { color: lab(50% 0 0) } .b { color: oklch(0.99 0 0) } .c { color: hsl(0 0% 1%) } .d { color: rgb(250, 250, 250) } .e { color: #000 }",
  ]);
  assert.deepEqual(valuesOf(color), [
    "#000000",
    "hsl(0 0% 1%)",
    "rgb(250, 250, 250)",
    "oklch(0.99 0 0)",
    "lab(50% 0 0)",
  ]);
});

test("a style object, an attribute and a utility class each name the use", () => {
  const { color, length } = countRawValues([
    'const s = { fontSize: "13px", lineHeight: big ? "20px" : "18px" };\n<i className="hover:bg-[#b8422e] p-[13px]" /><path strokeWidth="2px" />',
  ]);
  assert.deepEqual(color.values, [{ value: "#b8422e", count: 1, uses: { bg: 1 } }]);
  assert.deepEqual(length.values, [
    { value: "2px", count: 1, uses: { strokeWidth: 1 } },
    { value: "13px", count: 2, uses: { fontSize: 1, p: 1 } },
    { value: "18px", count: 1, uses: { lineHeight: 1 } },
    { value: "20px", count: 1, uses: { lineHeight: 1 } },
  ]);
});

test("the values in one utility class are joined by underscores and each counts", () => {
  const { color, length, shadow } = countRawValues([
    '<i className="p-[4px_8px] bg-[linear-gradient(#fff_0%,rgb(1_2_3)_100%)] hover:shadow-[0_1px_2px_rgba(0,0,0,0.1)]" />',
  ]);
  assert.deepEqual(length.values, [
    { value: "4px", count: 1, uses: { p: 1 } },
    { value: "8px", count: 1, uses: { p: 1 } },
  ]);
  assert.deepEqual(color.values, [
    { value: "rgb(1 2 3)", count: 1, uses: { bg: 1 } },
    { value: "#ffffff", count: 1, uses: { bg: 1 } },
  ]);
  assert.deepEqual(shadow.values, [
    { value: "0 1px 2px rgba(0,0,0,0.1)", count: 1, uses: { shadow: 1 } },
  ]);
});

test("a hex color before an interpolation counts, and an id selector still does not", () => {
  const { color } = countRawValues([
    "const A = styled.div`background: linear-gradient(#fff, ${end});`;",
    "a { color: #abc #{$end}; }",
    "#add { gap: 0 }",
  ]);
  assert.deepEqual(valuesOf(color), ["#aabbcc", "#ffffff"]);
});

test("an eight-digit hex in XAML and Android files has its alpha first", () => {
  const xaml = { text: '<A Fill="#FF000000" B="#00FFFFFF" C="#FF010101" />', alphaFirst: true };
  assert.deepEqual(valuesOf(countRawValues([xaml]).color), ["#000000ff", "#010101ff", "#ffffff00"]);
});

test("the same eight digits in CSS and in XAML are two colors", () => {
  const { color } = countRawValues([
    ".a { color: #ff000000 }",
    { text: '<A Fill="#ff000000" />', alphaFirst: true },
  ]);
  assert.deepEqual(color.values, [
    { value: "#000000ff", count: 1, uses: { Fill: 1 } },
    { value: "#ff000000", count: 1, uses: { color: 1 } },
  ]);
});

test("a text shadow utility is named as one", () => {
  const { shadow } = countRawValues([
    '<i className="text-shadow-[0_1px_2px_#000] shadow-[0_2px_4px_#000]" />',
  ]);
  assert.deepEqual(shadow.values, [
    { value: "0 1px 2px #000", count: 1, uses: { "text-shadow": 1 } },
    { value: "0 2px 4px #000", count: 1, uses: { shadow: 1 } },
  ]);
});

test("comments, links, id selectors, zeros and token references are not raw values", () => {
  const counts = countRawValues([
    "/* was: 12px #abc */\n// gap: 3px\n#add { margin: 0px; color: rgb(var(--ink)); transition-duration: 0s }",
    '<!-- gap: 5px --><a href="#fed">Top</a><use href="#abc" /><rect fill="url(#bad)" />',
  ]);
  assert.deepEqual(
    Object.entries(counts).filter(([, kind]) => kind.total > 0),
    [],
  );
});

test("the CLI reads a project without its dependencies, and any file named on the command line", () => {
  const dir = join(scratch, "project");
  mkdirSync(join(dir, "node_modules/kit"), { recursive: true });
  mkdirSync(join(dir, "src"));
  writeFileSync(join(dir, "src/app.css"), ".a { gap: 12px }\n");
  writeFileSync(join(dir, "src/notes.md"), "gap: 99px\n");
  writeFileSync(join(dir, "node_modules/kit/kit.css"), ".k { gap: 77px }\n");
  const project = run([dir]);
  assert.equal(project.status, 0, project.stderr);
  const report = JSON.parse(project.stdout);
  assert.equal(report.files, 1);
  assert.deepEqual(valuesOf(report.length), ["12px"]);
  const named = run([join(dir, "src/notes.md"), join(dir, "src/app.css")]);
  assert.deepEqual(valuesOf(JSON.parse(named.stdout).length), ["12px", "99px"]);
});

test("the CLI exits 2 on a path that does not exist", () => {
  const r = run([join(scratch, "no-such-path")]);
  assert.equal(r.status, 2);
  assert.match(r.stderr, /no-such-path/);
});

test("a walk that reaches its limit says so, and one that ends exactly on it does not", () => {
  const dir = join(scratch, "limit");
  mkdirSync(dir);
  for (const name of ["a.css", "b.css", "c.css"]) writeFileSync(join(dir, name), "");
  const walk = (limit) => {
    let cut = false;
    const files = [...walkFiles(dir, { limit, onLimit: () => (cut = true) })];
    return [files.length, cut];
  };
  assert.deepEqual(walk(2), [2, true]);
  assert.deepEqual(walk(3), [3, false]);
});

test("the CLI marks a count that stopped early", () => {
  const dir = join(scratch, "large");
  mkdirSync(dir);
  writeFileSync(join(dir, "a.css"), ".a { gap: 12px }\n");
  assert.equal(JSON.parse(run([dir]).stdout).truncated, false);
  for (let i = 0; i < 20_000; i++) writeFileSync(join(dir, `${i}.txt`), "");
  assert.equal(JSON.parse(run([dir]).stdout).truncated, true);
});

test("the build output of a .NET project is not source, and another bin folder is", () => {
  const dir = join(scratch, "dotnet");
  for (const d of ["app/bin", "app/obj", "tool/bin"]) mkdirSync(join(dir, d), { recursive: true });
  writeFileSync(join(dir, "app/App.csproj"), "");
  for (const f of ["app/bin/a.css", "app/obj/b.css", "tool/bin/c.css"])
    writeFileSync(join(dir, f), ".a { gap: 1px }\n");
  assert.equal(JSON.parse(run([dir]).stdout).files, 1);
});
