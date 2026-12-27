// test-scope: .github/scripts/pr-merge/rule-bundle.json .github/scripts/pr-merge/merge-holds.mjs .github/scripts/pr-merge/merge-holds/*.mjs .github/scripts/pr-merge/hold-path-classes.json scripts/plugin-bundles.d/*.txt plugins/source-control/lib/hold-path-classes.json scripts/plugin-bundles/bundle-manifest.ts scripts/plugin-bundles/manifest-files.ts scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { join, posix } from "node:path";
import { test } from "node:test";
import { pathToFileURL } from "node:url";

import { REPO_ROOT, repoPath } from "../lib/github-repo-root.mjs";
import { tempDir } from "../lib/github-test-helpers.mjs";
import { CARRY_REFUSES, HOLD_PATH_CLASSES, matchesHoldPath } from "./merge-holds.mjs";
import {
  copyRuleBundle,
  RULE_BUNDLE_DIR,
  RULE_BUNDLE_FILES,
  RULE_BUNDLE_MANIFEST,
} from "./rule-bundle.fixture.mjs";

const importScript = (file) => import(pathToFileURL(repoPath("scripts/plugin-bundles", file)).href);
const { parseBundleManifest } = await importScript("bundle-manifest.ts");
const { listAllBundleManifestFiles } = await importScript("manifest-files.ts");

const ENTRYPOINT = "merge-holds.mjs";
const PLUGIN_LIB = "plugins/source-control/lib";
const RELATIVE_LOAD = /(?:\bfrom\s*|\bimport\s*\(?\s*|\bnew\s+URL\(\s*)["'](\.{1,2}\/[^"']+)["']/g;

const readRule = (file) => readFileSync(repoPath(`${RULE_BUNDLE_DIR}/${file}`), "utf8");

function loadedBy(entrypoint, read) {
  const loaded = new Set([entrypoint]);
  for (const file of loaded) {
    if (!file.endsWith(".mjs")) continue;
    for (const [, specifier] of read(file).matchAll(RELATIVE_LOAD)) {
      loaded.add(posix.join(posix.dirname(file), specifier));
    }
  }
  return [...loaded];
}

const omitted = (loaded, held) => loaded.filter((file) => !held(file));

const LOADED = loadedBy(ENTRYPOINT, readRule);
const BUNDLED = new Map(
  listAllBundleManifestFiles(REPO_ROOT).flatMap((path) =>
    parseBundleManifest(readFileSync(repoPath(path), "utf8"), path).entries.map((entry) => [
      entry.destination,
      entry.canonical,
    ]),
  ),
);
const inPlugin = (file) =>
  file.endsWith(".mjs")
    ? BUNDLED.get(`${PLUGIN_LIB}/${file}`) === `${RULE_BUNDLE_DIR}/${file}`
    : existsSync(repoPath(`${PLUGIN_LIB}/${file}`));

test("the load scan follows every relative module, however deep and however it is loaded", () => {
  const files = {
    "a.mjs": 'export { b } from "./rules/b.mjs";\nimport "node:fs";\n',
    "rules/b.mjs": 'import {\n  c,\n} from "./c.mjs";\nnew URL("../data.json", import.meta.url);\n',
    "rules/c.mjs": 'import "./d.mjs";\nawait import("../e.mjs");\n',
    "rules/d.mjs": "",
    "e.mjs": 'import { b } from "./rules/b.mjs";\n',
  };
  const loaded = loadedBy("a.mjs", (file) => files[file]);
  assert.deepEqual(loaded, [
    "a.mjs",
    "rules/b.mjs",
    "rules/c.mjs",
    "data.json",
    "rules/d.mjs",
    "e.mjs",
  ]);
  assert.deepEqual(
    omitted(loaded, (file) => file !== "rules/d.mjs"),
    ["rules/d.mjs"],
  );
});

test("the rule-bundle manifest lists exactly what merge-holds.mjs loads", () => {
  assert.deepEqual(
    omitted(LOADED, (file) => RULE_BUNDLE_FILES.includes(file)),
    [],
    `add each file to ${RULE_BUNDLE_MANIFEST}: a base-commit copy without it cannot run`,
  );
  assert.deepEqual(
    omitted(RULE_BUNDLE_FILES, (file) => LOADED.includes(file)),
    [],
    `drop each file from ${RULE_BUNDLE_MANIFEST}: merge-holds.mjs does not load it`,
  );
});

test("the source-control plugin carries every file merge-holds.mjs loads", () => {
  assert.deepEqual(
    omitted(LOADED, inPlugin),
    [],
    `map each file into ${PLUGIN_LIB} in scripts/plugin-bundles.d/cross-plugin.txt`,
  );
});

test("every rule file, its manifest and its plugin copy is as strictly held as merge-holds.mjs", () => {
  const classesOf = (path) =>
    HOLD_PATH_CLASSES.filter(([glob]) => matchesHoldPath(path, glob)).map(([, kind]) => kind);
  const entrypointClasses = classesOf(`${RULE_BUNDLE_DIR}/${ENTRYPOINT}`);
  assert.deepEqual(entrypointClasses, ["trust"]);
  for (const path of [
    RULE_BUNDLE_MANIFEST,
    ...RULE_BUNDLE_FILES.flatMap((file) => [`${RULE_BUNDLE_DIR}/${file}`, `${PLUGIN_LIB}/${file}`]),
  ]) {
    assert.deepEqual(classesOf(path), entrypointClasses, path);
    assert.ok(
      CARRY_REFUSES.some((glob) => matchesHoldPath(path, glob)),
      `an approval must not carry over a change to ${path}`,
    );
  }
});

test("a copy of the listed files alone exports what the repository's module does", async () => {
  const dir = tempDir("rule-bundle-");
  copyRuleBundle(dir);
  const copied = await import(join(dir, ENTRYPOINT));
  const live = await import("./merge-holds.mjs");
  assert.deepEqual(Object.keys(copied), Object.keys(live));
});
