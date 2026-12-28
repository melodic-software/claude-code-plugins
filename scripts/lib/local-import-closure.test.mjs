import assert from "node:assert/strict";
import { mkdirSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import test from "node:test";

import { tempDir } from "../../lib/test-tmp.mjs";
import {
  collectLocalImportClosure,
  fromImports,
  jsImportsAndUrls,
  runtimeImports,
} from "./local-import-closure.mjs";

function tree(files) {
  const root = tempDir("local-import-closure-");
  for (const [file, source] of Object.entries(files)) {
    const path = join(root, file);
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, source);
  }
  return root;
}

test("runtime imports resolve re-exports, cycles and duplicate paths relative to each file", () => {
  const root = tree({
    "src/main.mjs": `import {
  value,
} from './nested/index.ts';
import "./init.js";`,
    "src/nested/index.ts": `export { value } from "../../shared/value.mjs";
export * from "../init.js";`,
    "src/init.js": 'import "./main.mjs";',
    "shared/value.mjs": 'export * from "./more.ts";',
    "shared/more.ts": "",
  });
  assert.deepEqual(
    collectLocalImportClosure(root, "src/main.mjs", runtimeImports),
    new Set([
      "src/main.mjs",
      "src/nested/index.ts",
      "src/init.js",
      "shared/value.mjs",
      "shared/more.ts",
    ]),
  );
});

test("runtime imports skip types, packages, dynamic imports, exported strings and URLs", () => {
  const root = tree({
    "main.ts": `import type { Input } from "./input.ts";
export type { Output } from "./output.ts";
import fs from "node:fs";
export * from "pkg";
export const asset = "./asset.js";
import("./lazy.mjs");
new URL("./asset.js", import.meta.url);
import { type Input, run } from "./run.ts";`,
    "run.ts": "",
  });
  assert.deepEqual(
    collectLocalImportClosure(root, "main.ts", runtimeImports),
    new Set(["main.ts", "run.ts"]),
  );
});

test("an unfinished from clause in a comment cannot hide the next side-effect import", () => {
  const source = `// from "./
import "./init.js";
export const value = 1
import "./setup.js";`;
  assert.deepEqual([...runtimeImports(source)], ["./init.js", "./setup.js"]);
});

test("JS references include local .js and .mjs URLs and from clauses only", () => {
  const root = tree({
    "main.mjs": `import fs from "node:fs";
import "./side-effect.js";
export * from "./other.ts";
new URL("../", import.meta.url);
new URL("./data.json", import.meta.url);
new URL( './runtime.js', import.meta.url);
import { render } from "./render.mjs";`,
    "runtime.js": 'export * from "./shared.js";',
    "render.mjs": 'new URL("./worker.mjs", import.meta.url);',
    "shared.js": "",
    "worker.mjs": "",
  });
  assert.deepEqual(
    collectLocalImportClosure(root, "main.mjs", jsImportsAndUrls),
    new Set(["main.mjs", "runtime.js", "render.mjs", "shared.js", "worker.mjs"]),
  );
});

test("from clauses accept any local extension and ignore side effects and URLs", () => {
  const root = tree({
    "main.mjs": `import { config } from "./config.json";
export * from "./nested/format.mjs";
import "./init.js";
new URL("./asset.js", import.meta.url);
export * from "pkg";`,
    "config.json": "{}",
    "nested/format.mjs": 'export type { Format } from "../format.ts";',
    "format.ts": "",
  });
  assert.deepEqual(
    collectLocalImportClosure(root, "main.mjs", fromImports),
    new Set(["main.mjs", "config.json", "nested/format.mjs", "format.ts"]),
  );
});

test("a missing local dependency fails the walk", () => {
  const root = tree({ "main.mjs": 'import "./missing.js";' });
  assert.throws(() => collectLocalImportClosure(root, "main.mjs", runtimeImports), {
    code: "ENOENT",
  });
});
