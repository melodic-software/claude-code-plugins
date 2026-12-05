import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { after, test } from "node:test";
import { pathToFileURL } from "node:url";

import { tempDir } from "../../../lib/test-tmp.mjs";
import { stage as stageClosure } from "./stage-closure.mjs";

const root = tempDir("stage-closure-test-");
after(() => rmSync(root, { recursive: true, force: true }));

test("a data file a module loads from outside its directory is staged alone, and every file beside the module", () => {
  const base = mkdtempSync(path.join(root, "data-base-"));
  mkdirSync(path.join(base, ".github/scripts/entry"), { recursive: true });
  mkdirSync(path.join(base, ".github/workflows"), { recursive: true });
  writeFileSync(path.join(base, ".github/recurring-schedule.json"), "{}\n");
  writeFileSync(path.join(base, ".github/unrelated.json"), "{}\n");
  writeFileSync(path.join(base, ".github/workflows/ci.yml"), "name: ci\n");
  writeFileSync(
    path.join(base, ".github/scripts/entry/run.mjs"),
    'export const cfg = new URL("../../recurring-schedule.json", import.meta.url);\n',
  );
  writeFileSync(path.join(base, ".github/scripts/entry/helper.mjs"), "export const ok = true;\n");
  const dest = mkdtempSync(path.join(root, "data-dest-"));
  stageClosure(base, ".github/scripts/entry/run.mjs", dest);
  const github = path.join(dest, ".github");
  const top = readdirSync(github, { withFileTypes: true });
  assert.deepEqual(
    top.filter((e) => e.isFile()).map((e) => e.name),
    ["recurring-schedule.json"],
  );
  assert.ok(!top.some((e) => e.name === "workflows"), top.map((e) => e.name).join(", "));
  assert.ok(existsSync(path.join(dest, ".github/scripts/entry/helper.mjs")));
});

test("a module's directory is staged without its subdirectories nothing loads from", () => {
  const base = mkdtempSync(path.join(root, "subdir-base-"));
  mkdirSync(path.join(base, "a/unused"), { recursive: true });
  writeFileSync(path.join(base, "a/entry.mjs"), "export const x = 1;\n");
  writeFileSync(path.join(base, "a/unused/extra.json"), "{}\n");
  const dest = mkdtempSync(path.join(root, "subdir-dest-"));
  stageClosure(base, "a/entry.mjs", dest);
  assert.ok(existsSync(path.join(dest, "a/entry.mjs")));
  assert.ok(!existsSync(path.join(dest, "a/unused")));
});

test("a sibling beside the entry script brings its own loads from outside the entry directory", () => {
  const base = mkdtempSync(path.join(root, "sibling-base-"));
  mkdirSync(path.join(base, "a"));
  mkdirSync(path.join(base, "lib"));
  writeFileSync(path.join(base, "a", "entry.mjs"), "export const tool = process.argv[2];\n");
  writeFileSync(path.join(base, "a", "sibling.mjs"), 'import { x } from "../lib/x.mjs";\nexport { x };\n');
  writeFileSync(path.join(base, "lib", "x.mjs"), "export const x = 1;\n");
  writeFileSync(path.join(base, "lib", "unrelated.mjs"), "export const y = 2;\n");
  const dest = mkdtempSync(path.join(root, "sibling-dest-"));
  stageClosure(base, "a/entry.mjs", dest);
  assert.ok(existsSync(path.join(dest, "a", "sibling.mjs")));
  assert.ok(existsSync(path.join(dest, "lib", "x.mjs")), "the sibling's import is staged");
  assert.ok(!existsSync(path.join(dest, "lib", "unrelated.mjs")));
});

test("a file loaded outside the entry script's directory is staged alone, module or data", () => {
  const base = mkdtempSync(path.join(root, "outside-file-base-"));
  mkdirSync(path.join(base, "a"), { recursive: true });
  mkdirSync(path.join(base, "scripts"), { recursive: true });
  mkdirSync(path.join(base, "lib"), { recursive: true });
  writeFileSync(
    path.join(base, "a/entry.mjs"),
    'import { gate } from "../lib/publish-gate.mjs";\nexport const tool = new URL("../scripts/report.sh", import.meta.url);\nexport { gate };\n',
  );
  writeFileSync(path.join(base, "scripts/report.sh"), "#!/usr/bin/env bash\necho ok\n");
  writeFileSync(path.join(base, "scripts/other.sh"), "#!/usr/bin/env bash\necho no\n");
  writeFileSync(path.join(base, "lib/publish-gate.mjs"), "export const gate = 1;\n");
  writeFileSync(path.join(base, "lib/other.mjs"), "export const other = 2;\n");
  const dest = mkdtempSync(path.join(root, "outside-file-dest-"));
  stageClosure(base, "a/entry.mjs", dest);
  assert.deepEqual(readdirSync(path.join(dest, "scripts")), ["report.sh"]);
  assert.deepEqual(readdirSync(path.join(dest, "lib")), ["publish-gate.mjs"]);
});

test("a staged resolve-config module still loads packages from its copied node_modules", () => {
  const base = mkdtempSync(path.join(root, "pkg-base-"));
  const rcDir = path.join(base, ".github/actions/resolve-config");
  mkdirSync(path.join(rcDir, "node_modules/fake-dep"), { recursive: true });
  writeFileSync(path.join(rcDir, "package.json"), '{"type":"module"}\n');
  writeFileSync(path.join(rcDir, "node_modules/fake-dep/package.json"), '{"name":"fake-dep","type":"module","main":"index.mjs"}\n');
  writeFileSync(path.join(rcDir, "node_modules/fake-dep/index.mjs"), "export const value = 42;\n");
  writeFileSync(path.join(rcDir, "entry.mjs"), 'import { value } from "fake-dep";\nif (value !== 42) throw new Error("bad");\n');
  const dest = mkdtempSync(path.join(root, "pkg-dest-"));
  stageClosure(base, ".github/actions/resolve-config/entry.mjs", dest);
  assert.ok(existsSync(path.join(dest, ".github/actions/resolve-config/node_modules/fake-dep/package.json")));
  const staged = path.join(dest, ".github/actions/resolve-config/entry.mjs");
  const run = spawnSync(process.execPath, ["--input-type=module", "-e", `await import(${JSON.stringify(pathToFileURL(staged).href)});`], { cwd: dest, encoding: "utf8" });
  assert.equal(run.status, 0, run.stderr);
});

test("a script path outside the base is refused before anything is read or copied", () => {
  const base = mkdtempSync(path.join(root, "refuse-base-"));
  const dest = mkdtempSync(path.join(root, "refuse-dest-"));
  for (const script of ["../outside/run.sh", ".github/../../outside/run.sh", path.join(base, "run.sh")]) {
    assert.throws(() => stageClosure(base, script, dest), /outside the base/, script);
  }
  assert.deepEqual(readdirSync(dest), []);
});
